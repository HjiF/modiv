import CoreAudio
import ModivBrokers
import ModivCore
import SwiftUI

/// #7 오디오 믹서·에어팟 가드 공식 네이티브 플래그십 모듈 계약 구현.
@MainActor
public struct AudioFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.audioID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(AudioStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(AudioPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        if AudioBroker.shared.isInputMuted() {
            return "Mic Off"
        }
        if AudioBroker.shared.isOutputMuted() {
            return "Muted"
        }
        let pct = Int((AudioBroker.shared.outputVolume() * 100).rounded())
        return "Vol \(pct)%"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        AudioProcessTapEngine.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        // 설치 즉시 블루투스 마이크 음질 저하(HFP 8kHz) 자동 방어 활성화 (명시적으로 끈 경우만 제외)
        let btGuard = (try? host.vault.getKV(pluginID: Self.pluginID, key: "bt_mic_guard_enabled")) != "false"
        let prefMic = try? host.vault.getKV(pluginID: Self.pluginID, key: "preferred_mic_uid")
        if let rawRules = try? host.vault.getKV(pluginID: Self.pluginID, key: "device_priority_json"),
           let data = rawRules.data(using: .utf8),
           let rules = try? JSONDecoder().decode([DevicePriorityRule].self, from: data) {
            AudioBroker.shared.setPriorityRules(rules)
        }
        AudioBroker.shared.setBluetoothMicGuard(enabled: btGuard, preferredMicUID: prefMic)

        if let rawMix = try? host.vault.getKV(pluginID: Self.pluginID, key: "app_mix_rules_json"),
           let data = rawMix.data(using: .utf8),
           let mix = try? JSONDecoder().decode([AppMixRule].self, from: data) {
            AudioProcessTapEngine.shared.importMixRules(mix)
        }
        if let rawPreset = try? host.vault.getKV(pluginID: Self.pluginID, key: "eq_preset"),
           let preset = EQPreset(rawValue: rawPreset) {
            if preset == .custom,
               let rawGains = try? host.vault.getKV(pluginID: Self.pluginID, key: "eq_gains_json"),
               let data = rawGains.data(using: .utf8),
               let gains = try? JSONDecoder().decode([Float].self, from: data) {
                AudioProcessTapEngine.shared.setEQGains(gains, preset: .custom)
            } else {
                AudioProcessTapEngine.shared.applyEQPreset(preset)
            }
        }
    }

    public func suspend() {
        DemandDrivenScheduler.shared.unregister(owner: Self.pluginID)
    }

    public func teardown() {
        suspend()
        AudioProcessTapEngine.shared.stopAllTaps()
        AudioBroker.shared.removeCoreAudioListeners()
    }
}

private enum AudioStudioTab: String, CaseIterable, Hashable {
    case mixer
    case equalizer
    case priority

    func label(isKo: Bool) -> String {
        switch self {
        case .mixer: return isKo ? "앱별 VU 믹서" : "App VU Mixer"
        case .equalizer: return isKo ? "10밴드 EQ" : "10-Band EQ"
        case .priority: return isKo ? "기기 우선순위" : "Device Priority"
        }
    }
}

struct AudioStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: AudioStudioTab = .mixer
    @State private var snapshot: AudioMasterSnapshot = AudioBroker.shared.masterSnapshot()
    @State private var outputVolume: Double = 60
    @State private var inputVolume: Double = 70
    @State private var btGuardEnabled: Bool = false
    @State private var preferredMicUID: String = ""

    @State private var appProcesses: [AppAudioProcess] = []
    @State private var tapCapability = AudioProcessTapEngine.shared.capability()

    @State private var eqPreset: EQPreset = .flat
    @State private var eqGains: [Float] = EQPreset.flat.defaultGains
    @State private var eqEnabled: Bool = true
    @State private var priorityRules: [DevicePriorityRule] = []
    @State private var vuTimerID: UUID?

    private var isKo: Bool { appState.lang == .ko }
    private let pluginID = FlagshipCatalog.audioID

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if !tapCapability.permissionGranted {
                    FlagshipPermissionBanner(kind: .audioCapture, lang: appState.lang) {
                        tapCapability = AudioProcessTapEngine.shared.capability()
                    }
                }

                masterControlSection
                bluetoothGuardSection

                HStack(spacing: 10) {
                    FlagshipTabBar(items: AudioStudioTab.allCases, selection: $tab) { item in
                        item.label(isKo: isKo)
                    }
                    Spacer(minLength: 6)
                    if snapshot.btGuard.enabled && availableWidth >= 760 {
                        StatusPill(label: isKo ? "BT 가드 활성" : "BT Guard On", icon: "airpodspro", tone: .ok)
                    }
                    Action(
                        snapshot.inputMuted ? "mic.slash.fill" : "mic.fill",
                        snapshot.inputMuted ? (isKo ? "마이크 켜기" : "Unmute Mic") : (isKo ? "전역 마이크 끄기" : "Mute Mic"),
                        kind: snapshot.inputMuted ? .destructive : .selected
                    ) {
                        _ = AudioBroker.shared.toggleInputMute()
                        refreshMaster()
                    }
                }

                switch tab {
                case .mixer:
                    appMixerTabView
                case .equalizer:
                    equalizerTabView
                case .priority:
                    devicePriorityTabView
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            loadPersistedState()
            refreshAll()
            startVUPolling()
        }
        .onDisappear {
            stopVUPolling()
        }
    }

    // MARK: - Master Output / Input Control Bar

    @ViewBuilder
    private var masterControlSection: some View {
        if availableWidth < 680 {
            VStack(spacing: 10) {
                masterOutputCard
                masterInputCard
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                masterOutputCard
                masterInputCard
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var masterOutputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Glyph(snapshot.outputMuted ? "speaker.slash.fill" : "speaker.wave.3.fill", 13.5)
                    .foregroundStyle(FlagshipPalette.amber)
                Text(isKo ? "마스터 출력" : "Master Output")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Tool(snapshot.outputMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", isKo ? "출력 음소거" : "Toggle Mute", selected: snapshot.outputMuted, side: 26) {
                    _ = AudioBroker.shared.toggleMute()
                    refreshMaster()
                }
            }

            FlagshipSliderRow(
                icon: "speaker.wave.2",
                tint: FlagshipPalette.amber,
                title: isKo ? "시스템 음량" : "Output Volume",
                valueLabel: snapshot.outputMuted ? (isKo ? "음소거" : "Muted") : "\(Int(outputVolume.rounded()))%",
                value: $outputVolume,
                range: 0...100,
                step: 1
            )
            .onChange(of: outputVolume) { _, next in
                _ = AudioBroker.shared.setOutputVolume(Float(next / 100.0))
            }

            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(snapshot.outputs) { dev in
                    Action(
                        dev.isBluetooth ? "airpodspro" : (dev.isBuiltIn ? "laptopcomputer" : "hifispeaker"),
                        dev.name,
                        kind: dev.isDefaultOutput ? .primary : .soft
                    ) {
                        _ = AudioBroker.shared.setDefaultDevice(dev.id, isInput: false)
                        if btGuardEnabled && dev.isBluetooth {
                            _ = AudioBroker.shared.enforceBluetoothMicGuard()
                        }
                        refreshMaster()
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .elevatedCard(15)
    }

    private var masterInputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Glyph(snapshot.inputMuted ? "mic.slash.fill" : "mic.fill", 13.5)
                    .foregroundStyle(snapshot.inputMuted ? M.danger : FlagshipPalette.secondary)
                Text(isKo ? "마스터 입력 · 전역 마이크" : "Master Input & Global Mic")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if snapshot.micActiveElsewhere {
                    StatusPill(label: isKo ? "마이크 사용 중" : "Mic In Use", icon: "waveform", tone: .warn)
                }
            }

            FlagshipSliderRow(
                icon: "mic",
                tint: snapshot.inputMuted ? M.danger : FlagshipPalette.secondary,
                title: isKo ? "마이크 게인" : "Input Gain",
                valueLabel: snapshot.inputMuted ? (isKo ? "음소거" : "Muted") : "\(Int(inputVolume.rounded()))%",
                value: $inputVolume,
                range: 0...100,
                step: 1
            )
            .onChange(of: inputVolume) { _, next in
                _ = AudioBroker.shared.setInputVolume(Float(next / 100.0))
            }

            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(snapshot.inputs) { dev in
                    Action(
                        dev.isBluetooth ? "airpodspro" : (dev.isBuiltIn ? "mic.fill" : "mic.badge.plus"),
                        dev.name,
                        kind: dev.isDefaultInput ? .primary : .soft
                    ) {
                        _ = AudioBroker.shared.setDefaultDevice(dev.id, isInput: true)
                        refreshMaster()
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .elevatedCard(15)
    }

    // MARK: - AirPods Output-Only 0ms Mic Guard

    private var bluetoothGuardSection: some View {
        let nonBTInputs = snapshot.inputs.filter { !$0.isBluetooth }
        return FlagshipSectionCard(
            title: isKo ? "에어팟 · 블루투스 Output Only 마이크 0ms 복구 가드" : "AirPods Output-Only 0ms Mic Recovery Guard",
            icon: "airpodspro",
            tint: FlagshipPalette.primary,
            padding: 14,
            radius: 15,
            headerTrailing: {
                StatusPill(
                    label: isKo ? "복구 \(snapshot.btGuard.interventionsCount)회" : "\(snapshot.btGuard.interventionsCount) Guards",
                    icon: "shield.checkered",
                    tone: snapshot.btGuard.enabled ? .ok : .neutral
                )
            }
        ) {
            FlagshipToggleRow(
                icon: "waveform.path.ecg",
                tint: FlagshipPalette.primary,
                title: isKo ? "HFP 16kHz 무전기 음질 추락 차단 (AAC 고음질 사수)" : "Lock Bluetooth Output-Only (Prevent HFP 16kHz Drop)",
                subtitle: isKo
                    ? "블루투스 마이크 전환 시 CoreAudio 리스너가 0ms 내 선호 내장/USB 마이크로 자동 복구합니다."
                    : "CoreAudio property listener restores preferred wired/built-in mic in 0ms.",
                isOn: $btGuardEnabled
            ) { next in
                try? host.vault.setKV(pluginID: pluginID, key: "bt_mic_guard_enabled", value: next ? "true" : "false")
                AudioBroker.shared.setBluetoothMicGuard(
                    enabled: next,
                    preferredMicUID: preferredMicUID.isEmpty ? nil : preferredMicUID
                ) { restoredName in
                    DispatchQueue.main.async {
                        refreshMaster()
                        appState.showToast(isKo ? "에어팟 마이크 차단 -> \(restoredName) 복구됨" : "Blocked BT mic -> restored \(restoredName)")
                    }
                }
                refreshMaster()
            }

            if !nonBTInputs.isEmpty {
                HStack(spacing: 8) {
                    Text(isKo ? "고정할 선호 마이크:" : "Preferred Mic:")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                    FlowChipLayout(spacing: 6, rowSpacing: 6) {
                        ForEach(nonBTInputs) { mic in
                            let selected = preferredMicUID == mic.uid || (preferredMicUID.isEmpty && mic.isBuiltIn)
                            Action("mic", mic.name, kind: selected ? .selected : .soft) {
                                preferredMicUID = mic.uid
                                try? host.vault.setKV(pluginID: pluginID, key: "preferred_mic_uid", value: mic.uid)
                                AudioBroker.shared.setBluetoothMicGuard(enabled: btGuardEnabled, preferredMicUID: mic.uid)
                                refreshMaster()
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 1: Per-App VU Mixer

    private var appMixerTabView: some View {
        FlagshipSectionCard(
            title: isKo ? "앱별 볼륨 믹서 (0~200% 부스트 · 개별 출력 · 실시간 VU)" : "Per-App Mixer (0-200% Boost, Routing & Live VU)",
            icon: "dial.medium.fill",
            tint: FlagshipPalette.amber,
            headerTrailing: {
                Tool("arrow.clockwise", isKo ? "앱 목록 갱신" : "Refresh Apps", side: 26) {
                    refreshProcesses()
                }
            }
        ) {
            if appProcesses.isEmpty {
                FlagshipEmptyState(
                    icon: "music.note.list",
                    title: isKo ? "감지된 오디오 앱이 없습니다" : "No Audio Apps Detected",
                    subtitle: isKo
                        ? "음악·브라우저·화상회의 앱을 실행하면 앱별 볼륨(0~200%)·뮤트·개별 출력 라우팅이 자동 표시됩니다."
                        : "Launch a media player, browser, or meeting app to mix per-app volume and output routing."
                )
            } else {
                VStack(spacing: 9) {
                    ForEach(appProcesses) { proc in
                        appMixerRow(proc)
                    }
                }
            }
        }
    }

    private func appMixerRow(_ proc: AppAudioProcess) -> some View {
        let volPct = Int((proc.volume * 100).rounded())
        let isBoost = volPct > 100
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                AppGlyph(bundle: proc.bundleID, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(proc.name)
                            .font(M.Fonts.title)
                            .foregroundStyle(M.ink)
                            .lineLimit(1)
                        if proc.isRunningOutput {
                            StatusPill(label: isKo ? "재생 중" : "Playing", tone: .ok)
                        }
                        if proc.isTapped {
                            StatusPill(label: "ProcessTap", tone: .accent)
                        }
                    }
                    Text(verbatim: "PID \(proc.pid) · \(proc.bundleID)")
                        .font(M.Fonts.mono(10))
                        .foregroundStyle(M.sub)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(proc.isMuted ? (isKo ? "음소거" : "Mute") : "\(volPct)%")
                    .font(M.Fonts.metric)
                    .foregroundStyle(proc.isMuted ? M.danger : (isBoost ? FlagshipPalette.amber : M.ink))
                    .frame(width: 48, alignment: .trailing)

                Tool(proc.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", isKo ? "앱 음소거" : "Mute App", selected: proc.isMuted, side: 26) {
                    AudioProcessTapEngine.shared.setAppMuted(pid: proc.pid, bundleID: proc.bundleID, muted: !proc.isMuted)
                    persistMixRules()
                    refreshProcesses()
                }

                Action(
                    proc.isTapped ? "stop.circle" : "waveform",
                    proc.isTapped ? (isKo ? "탭 중지" : "Stop Tap") : (isKo ? "탭 연결" : "Attach Tap"),
                    kind: proc.isTapped ? .destructive : .selected
                ) {
                    if proc.isTapped {
                        AudioProcessTapEngine.shared.stopTap(for: proc.pid)
                    } else {
                        let ok = AudioProcessTapEngine.shared.startTap(for: proc.pid, bundleID: proc.bundleID)
                        tapCapability = AudioProcessTapEngine.shared.capability()
                        if !ok, let reason = tapCapability.fallbackReason {
                            appState.showToast(reason)
                        }
                    }
                    refreshProcesses()
                }
            }

            HStack(spacing: 10) {
                Slider(
                    value: Binding(
                        get: { Double((proc.volume * 100).rounded()) },
                        set: { val in
                            let snapped = Float(val.rounded() / 100.0)
                            AudioProcessTapEngine.shared.setAppVolume(pid: proc.pid, bundleID: proc.bundleID, volume: snapped)
                            persistMixRules()
                            updateLocalProcessVolume(pid: proc.pid, volume: snapped)
                        }
                    ),
                    in: 0...200
                )
                .tint(isBoost ? FlagshipPalette.amber : FlagshipPalette.primary)

                Menu {
                    Button(isKo ? "시스템 기본 출력" : "System Default Output") {
                        AudioProcessTapEngine.shared.setAppOutputDevice(pid: proc.pid, bundleID: proc.bundleID, deviceUID: nil)
                        persistMixRules()
                        refreshProcesses()
                    }
                    ForEach(snapshot.outputs) { dev in
                        Button(dev.name) {
                            AudioProcessTapEngine.shared.setAppOutputDevice(pid: proc.pid, bundleID: proc.bundleID, deviceUID: dev.uid)
                            persistMixRules()
                            refreshProcesses()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Glyph("arrow.triangle.branch", 11)
                        Text(outputName(for: proc.targetOutputDeviceUID))
                            .font(M.Fonts.caption)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(M.raised, in: M.shape(8))
                    .foregroundStyle(M.ink)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            // Dual L/R Real-Time VU Meter Canvas (Zero-Green High-Contrast Palette)
            VUMeterBarCanvas(left: proc.rmsLeft, right: proc.rmsRight, peakLeft: proc.peakLeft, peakRight: proc.peakRight, muted: proc.isMuted)
                .frame(height: 12)
        }
        .padding(12)
        .background(M.over, in: M.shape(13))
    }

    // MARK: - Tab 2: Interactive 10-Band Parametric EQ Curve

    private var equalizerTabView: some View {
        FlagshipSectionCard(
            title: isKo ? "10밴드 파라메트릭 EQ (AVAudioUnitEQ)" : "10-Band Parametric EQ (AVAudioUnitEQ)",
            icon: "waveform.path",
            tint: FlagshipPalette.indigo,
            headerTrailing: {
                HStack(spacing: 8) {
                    Action("arrow.counterclockwise", isKo ? "플랫 초기화" : "Reset Flat", kind: .soft) {
                        applyEQPreset(.flat)
                    }
                    Button {
                        eqEnabled.toggle()
                        AudioProcessTapEngine.shared.setEQEnabled(eqEnabled)
                        try? host.vault.setKV(pluginID: pluginID, key: "eq_enabled", value: eqEnabled ? "true" : "false")
                    } label: {
                        ModivSwitch(isOn: eqEnabled)
                    }
                    .buttonStyle(.plain)
                }
            }
        ) {
            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(EQPreset.allCases.filter { $0 != .custom }) { preset in
                    Action("", preset.title(isKo: isKo), kind: eqPreset == preset ? .primary : .soft) {
                        applyEQPreset(preset)
                    }
                }
                if eqPreset == .custom {
                    StatusPill(label: EQPreset.custom.title(isKo: isKo), tone: .accent)
                }
            }

            // Interactive Frequency Response Curve Canvas
            eqCurveCanvas
                .frame(height: 138)
                .padding(.vertical, 4)

            // 10-Band Controls Grid
            let bandCols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6), count: availableWidth < 680 ? 5 : 10)
            LazyVGrid(columns: bandCols, spacing: 8) {
                ForEach(0..<EQPreset.centerFrequencies.count, id: \.self) { idx in
                    let gain = idx < eqGains.count ? eqGains[idx] : 0
                    VStack(spacing: 5) {
                        Text(String(format: "%+.1f", gain))
                            .font(M.Fonts.mono(9.5))
                            .foregroundStyle(abs(gain) < 0.1 ? M.sub : (gain > 0 ? FlagshipPalette.primary : FlagshipPalette.rose))
                        Slider(
                            value: Binding(
                                get: { Double(idx < eqGains.count ? eqGains[idx] : 0) },
                                set: { next in
                                    let val = Float((next * 2.0).rounded() / 2.0)
                                    if idx < eqGains.count {
                                        eqGains[idx] = val
                                    }
                                    eqPreset = .custom
                                    AudioProcessTapEngine.shared.setEQBand(index: idx, gainDB: val)
                                    persistEQState()
                                }
                            ),
                            in: -12...12
                        )
                        .tint(FlagshipPalette.indigo)
                        Text(EQPreset.frequencyLabels[idx])
                            .font(M.Fonts.mono(10))
                            .foregroundStyle(M.sub)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 6)
                    .background(M.over, in: M.shape(10))
                }
            }
        }
    }

    private var eqCurveCanvas: some View {
        let curve = AudioProcessTapEngine.frequencyResponseCurve(gains: eqGains, sampleCount: 64)
        let activeTint = eqEnabled ? FlagshipPalette.indigo : M.quiet

        return Canvas { ctx, size in
            let padX: CGFloat = 10
            let padY: CGFloat = 12
            let w = max(20, size.width - padX * 2)
            let h = max(20, size.height - padY * 2)
            let midY = padY + h / 2

            // Zero dB and +/-6 dB subtle functional reference guides
            for frac in [0.25, 0.5, 0.75] {
                let y = padY + h * frac
                var ref = Path()
                ref.move(to: CGPoint(x: padX, y: y))
                ref.addLine(to: CGPoint(x: padX + w, y: y))
                ctx.stroke(ref, with: .color(Color.primary.opacity(frac == 0.5 ? 0.14 : 0.06)), lineWidth: 1)
            }

            guard curve.count >= 2 else { return }
            let pts: [CGPoint] = curve.enumerated().map { i, db in
                let x = padX + w * CGFloat(i) / CGFloat(curve.count - 1)
                let norm = CGFloat(db) / 14.0
                let y = midY - norm * (h / 2)
                return CGPoint(x: x, y: min(padY + h, max(padY, y)))
            }

            var line = Path()
            line.move(to: pts[0])
            for i in 1..<pts.count {
                let prev = pts[i - 1]
                let cur = pts[i]
                let midX = (prev.x + cur.x) / 2
                line.addCurve(to: cur, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: cur.y))
            }

            var fillPath = line
            fillPath.addLine(to: CGPoint(x: pts.last!.x, y: midY))
            fillPath.addLine(to: CGPoint(x: pts[0].x, y: midY))
            fillPath.closeSubpath()

            ctx.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [activeTint.opacity(0.32), activeTint.opacity(0.04)]),
                    startPoint: CGPoint(x: 0, y: padY),
                    endPoint: CGPoint(x: 0, y: padY + h)
                )
            )
            ctx.stroke(line, with: .color(activeTint), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))

            // 10 Band control point markers
            let logMin = log10(20.0)
            let logMax = log10(20_000.0)
            for (idx, freq) in EQPreset.centerFrequencies.enumerated() where idx < eqGains.count {
                let t = (log10(Double(freq)) - logMin) / (logMax - logMin)
                let bx = padX + w * CGFloat(t)
                let by = midY - (CGFloat(eqGains[idx]) / 14.0) * (h / 2)
                let dot = CGRect(x: bx - 4, y: by - 4, width: 8, height: 8)
                ctx.fill(Path(ellipseIn: dot), with: .color(activeTint))
            }
        }
        .background(M.over, in: M.shape(13))
    }

    // MARK: - Tab 3: Device Connection Priority Rules

    private var devicePriorityTabView: some View {
        FlagshipSectionCard(
            title: isKo ? "기기 연결 우선순위 자동 전환 규칙" : "Auto-Switch Device Priority Rules",
            icon: "list.number",
            tint: FlagshipPalette.secondary,
            headerTrailing: {
                HStack(spacing: 6) {
                    Action("plus", isKo ? "현재 기기 동기화" : "Sync Connected", kind: .soft) {
                        syncRulesFromConnectedDevices()
                    }
                    Action("play.fill", isKo ? "지금 적용" : "Apply Now", kind: .selected) {
                        let applied = AudioBroker.shared.applyDevicePriorityRules()
                        refreshMaster()
                        let msg = [applied.outputSwitched, applied.inputSwitched].compactMap { $0 }.joined(separator: " · ")
                        appState.showToast(msg.isEmpty ? (isKo ? "이미 최우선 기기가 선택되어 있습니다." : "Highest-priority devices already active.") : msg)
                    }
                }
            }
        ) {
            if priorityRules.isEmpty {
                FlagshipEmptyState(
                    icon: "hifispeaker.2",
                    title: isKo ? "우선순위 규칙이 비어 있습니다" : "No Priority Rules Configured",
                    subtitle: isKo
                        ? "USB DAC·에어팟·내장 스피커의 자동 전환 순서를 저장하면 기기 연결 시 즉시 전환됩니다."
                        : "Save an ordered priority list so newly connected DACs or AirPods switch automatically.",
                    actionTitle: isKo ? "연결 기기로 규칙 생성" : "Import Connected Devices",
                    actionIcon: "plus"
                ) {
                    syncRulesFromConnectedDevices()
                }
            } else {
                VStack(spacing: 7) {
                    ForEach(Array(priorityRules.enumerated()), id: \.element.id) { idx, rule in
                        HStack(spacing: 10) {
                            Text("#\(idx + 1)")
                                .font(M.Fonts.metric)
                                .foregroundStyle(FlagshipPalette.secondary)
                                .frame(width: 26)
                            StatusPill(
                                label: rule.isInput ? (isKo ? "입력" : "In") : (isKo ? "출력" : "Out"),
                                tone: rule.isInput ? .accent : .neutral
                            )
                            Text(rule.deviceName)
                                .font(M.Fonts.label)
                                .foregroundStyle(rule.enabled ? M.ink : M.quiet)
                                .lineLimit(1)
                            Spacer()
                            Tool("chevron.up", isKo ? "위로" : "Move Up", side: 24) {
                                moveRule(at: idx, delta: -1)
                            }
                            .disabled(idx == 0)
                            Tool("chevron.down", isKo ? "아래로" : "Move Down", side: 24) {
                                moveRule(at: idx, delta: 1)
                            }
                            .disabled(idx == priorityRules.count - 1)
                            Button {
                                priorityRules[idx].enabled.toggle()
                                persistPriorityRules()
                            } label: {
                                ModivSwitch(isOn: rule.enabled)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(M.over, in: M.shape(11))
                    }
                }
            }
        }
    }

    // MARK: - Helpers & Vault Persistence

    private func refreshAll() {
        refreshMaster()
        refreshProcesses()
    }

    private func refreshMaster() {
        snapshot = AudioBroker.shared.masterSnapshot()
        outputVolume = Double((snapshot.outputVolume * 100).rounded())
        inputVolume = Double((snapshot.inputVolume * 100).rounded())
        btGuardEnabled = snapshot.btGuard.enabled
        if preferredMicUID.isEmpty, let uid = snapshot.btGuard.preferredMicUID {
            preferredMicUID = uid
        }
    }

    private func refreshProcesses() {
        appProcesses = AudioProcessTapEngine.shared.discoverAudioProcesses()
        tapCapability = AudioProcessTapEngine.shared.capability()
    }

    private func updateLocalProcessVolume(pid: pid_t, volume: Float) {
        if let idx = appProcesses.firstIndex(where: { $0.pid == pid }) {
            appProcesses[idx].volume = volume
        }
    }

    private func outputName(for uid: String?) -> String {
        guard let uid, !uid.isEmpty else { return isKo ? "기본 출력" : "Default" }
        return snapshot.outputs.first(where: { $0.uid == uid })?.name ?? uid
    }

    private func applyEQPreset(_ preset: EQPreset) {
        eqPreset = preset
        eqGains = preset.defaultGains
        AudioProcessTapEngine.shared.applyEQPreset(preset)
        persistEQState()
    }

    private func syncRulesFromConnectedDevices() {
        var next = priorityRules
        var existingKeys = Set(next.map { "\($0.deviceUID)|\($0.isInput)" })
        for dev in snapshot.outputs where existingKeys.insert("\(dev.uid)|false").inserted {
            next.append(DevicePriorityRule(deviceUID: dev.uid, deviceName: dev.name, isInput: false, priority: next.count))
        }
        for dev in snapshot.inputs where existingKeys.insert("\(dev.uid)|true").inserted {
            next.append(DevicePriorityRule(deviceUID: dev.uid, deviceName: dev.name, isInput: true, priority: next.count))
        }
        priorityRules = next
        persistPriorityRules()
    }

    private func moveRule(at idx: Int, delta: Int) {
        let target = idx + delta
        guard target >= 0 && target < priorityRules.count else { return }
        priorityRules.swapAt(idx, target)
        for i in 0..<priorityRules.count {
            priorityRules[i].priority = i
        }
        persistPriorityRules()
    }

    private func startVUPolling() {
        stopVUPolling()
        DemandDrivenScheduler.shared.setActiveForegroundOwner(pluginID)
        vuTimerID = DemandDrivenScheduler.shared.register(
            owner: pluginID,
            tier: .foreground,
            interval: 0.25,
            tolerance: 0.08
        ) {
            DispatchQueue.main.async {
                for idx in appProcesses.indices {
                    let m = AudioProcessTapEngine.shared.meterLevels(for: appProcesses[idx].pid)
                    appProcesses[idx].peakLeft = m.peakLeft
                    appProcesses[idx].peakRight = m.peakRight
                    appProcesses[idx].rmsLeft = m.rmsLeft
                    appProcesses[idx].rmsRight = m.rmsRight
                }
            }
        }
    }

    private func stopVUPolling() {
        if let id = vuTimerID {
            DemandDrivenScheduler.shared.unregister(id: id)
            vuTimerID = nil
        }
    }

    private func persistMixRules() {
        let rules = AudioProcessTapEngine.shared.exportMixRules()
        if let data = try? JSONEncoder().encode(rules), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: "app_mix_rules_json", value: str)
        }
    }

    private func persistEQState() {
        try? host.vault.setKV(pluginID: pluginID, key: "eq_preset", value: eqPreset.rawValue)
        try? host.vault.setKV(pluginID: pluginID, key: "eq_enabled", value: eqEnabled ? "true" : "false")
        if let data = try? JSONEncoder().encode(eqGains), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: "eq_gains_json", value: str)
        }
    }

    private func persistPriorityRules() {
        AudioBroker.shared.setPriorityRules(priorityRules)
        if let data = try? JSONEncoder().encode(priorityRules), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: "device_priority_json", value: str)
        }
    }

    private func loadPersistedState() {
        let eqState = AudioProcessTapEngine.shared.currentEQState()
        eqPreset = eqState.preset
        eqGains = eqState.gains
        eqEnabled = eqState.enabled

        btGuardEnabled = (try? host.vault.getKV(pluginID: pluginID, key: "bt_mic_guard_enabled")) != "false"
        preferredMicUID = (try? host.vault.getKV(pluginID: pluginID, key: "preferred_mic_uid")) ?? ""
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "device_priority_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([DevicePriorityRule].self, from: data) {
            priorityRules = decoded
            AudioBroker.shared.setPriorityRules(decoded)
        }
    }
}

/// 무녹색 고대비 실시간 L/R VU 미터 캔버스 (Cyan/Sky -> Amber -> Danger).
private struct VUMeterBarCanvas: View {
    let left: Float
    let right: Float
    let peakLeft: Float
    let peakRight: Float
    let muted: Bool

    var body: some View {
        Canvas { ctx, size in
            let rowH = max(3, (size.height - 2) / 2)
            let channels: [(y: CGFloat, rms: Float, peak: Float)] = [
                (0, muted ? 0 : left, muted ? 0 : peakLeft),
                (rowH + 2, muted ? 0 : right, muted ? 0 : peakRight)
            ]

            let gradient = Gradient(colors: [
                FlagshipPalette.secondary,
                FlagshipPalette.primary,
                FlagshipPalette.amber,
                M.danger
            ])

            for ch in channels {
                let bg = CGRect(x: 0, y: ch.y, width: size.width, height: rowH)
                ctx.fill(Path(roundedRect: bg, cornerRadius: rowH / 2), with: .color(Color.primary.opacity(0.08)))

                let fillW = size.width * CGFloat(min(1, max(0, ch.rms)))
                if fillW > 1 {
                    let fg = CGRect(x: 0, y: ch.y, width: fillW, height: rowH)
                    ctx.fill(
                        Path(roundedRect: fg, cornerRadius: rowH / 2),
                        with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
                    )
                }

                let peakX = size.width * CGFloat(min(1, max(0, ch.peak)))
                if peakX > 2 {
                    let marker = CGRect(x: min(size.width - 2, peakX), y: ch.y, width: 2, height: rowH)
                    ctx.fill(Path(roundedRect: marker, cornerRadius: 1), with: .color(M.ink.opacity(0.75)))
                }
            }
        }
    }
}

/// 메뉴바 팝오버(376x590) 전용 컴팩트 오디오 믹서·에어팟 가드 뷰.
struct AudioPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    @State private var snap = AudioBroker.shared.masterSnapshot()
    @State private var volume: Double = Double((AudioBroker.shared.outputVolume() * 100).rounded())
    @State private var btGuard: Bool = AudioBroker.shared.bluetoothGuardStatus().enabled
    @State private var apps: [AppAudioProcess] = AudioProcessTapEngine.shared.discoverAudioProcesses()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Glyph("slider.vertical.3", 16)
                    .foregroundStyle(FlagshipPalette.amber)
                    .frame(width: 30, height: 30)
                    .background(FlagshipPalette.amber.opacity(0.14), in: M.shape(8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(isKo ? "오디오 믹서" : "Audio Mixer")
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    Text(snap.outputs.first(where: \.isDefaultOutput)?.name ?? "-")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                        .lineLimit(1)
                }
                Spacer()
                Action(
                    snap.inputMuted ? "mic.slash.fill" : "mic.fill",
                    snap.inputMuted ? (isKo ? "마이크 꺼짐" : "Mic Off") : (isKo ? "마이크 켜짐" : "Mic On"),
                    kind: snap.inputMuted ? .destructive : .soft
                ) {
                    _ = AudioBroker.shared.toggleInputMute()
                    snap = AudioBroker.shared.masterSnapshot()
                }
            }

            FlagshipSliderRow(
                icon: snap.outputMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                tint: FlagshipPalette.amber,
                title: isKo ? "마스터 음량" : "Master",
                valueLabel: snap.outputMuted ? (isKo ? "음소거" : "Mute") : "\(Int(volume.rounded()))%",
                value: $volume,
                range: 0...100,
                step: 1
            )
            .onChange(of: volume) { _, next in
                _ = AudioBroker.shared.setOutputVolume(Float(next / 100.0))
            }

            FlagshipToggleRow(
                icon: "airpodspro",
                tint: FlagshipPalette.primary,
                title: isKo ? "에어팟 마이크 0ms 고정" : "AirPods Mic Guard",
                isOn: $btGuard
            ) { next in
                try? host.vault.setKV(pluginID: FlagshipCatalog.audioID, key: "bt_mic_guard_enabled", value: next ? "true" : "false")
                AudioBroker.shared.setBluetoothMicGuard(enabled: next)
                snap = AudioBroker.shared.masterSnapshot()
            }

            if !apps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isKo ? "실행 중인 앱" : "Active Apps")
                        .font(M.Fonts.small)
                        .foregroundStyle(M.sub)
                    ForEach(apps.prefix(4)) { proc in
                        HStack(spacing: 8) {
                            AppGlyph(bundle: proc.bundleID, size: 16)
                            Text(proc.name)
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.ink)
                                .lineLimit(1)
                                .frame(width: 78, alignment: .leading)
                            Slider(
                                value: Binding(
                                    get: { Double((proc.volume * 100).rounded()) },
                                    set: { val in
                                        let snapped = Float((val / 2.0).rounded() * 2.0 / 100.0)
                                        AudioProcessTapEngine.shared.setAppVolume(pid: proc.pid, bundleID: proc.bundleID, volume: snapped)
                                        apps = AudioProcessTapEngine.shared.discoverAudioProcesses()
                                    }
                                ),
                                in: 0...200
                            )
                            .tint(FlagshipPalette.amber)
                            Text("\(Int((proc.volume * 100).rounded()))%")
                                .font(M.Fonts.mono(10))
                                .foregroundStyle(M.sub)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
                .padding(10)
                .background(M.over, in: M.shape(12))
            }

            Spacer(minLength: 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(16))
        .onAppear {
            snap = AudioBroker.shared.masterSnapshot()
            volume = Double((snap.outputVolume * 100).rounded())
            btGuard = snap.btGuard.enabled
            apps = AudioProcessTapEngine.shared.discoverAudioProcesses()
        }
    }
}
