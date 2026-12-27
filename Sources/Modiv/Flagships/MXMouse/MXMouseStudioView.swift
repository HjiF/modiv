import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - Live Hardware State Bridge (Real-Time Physical Button / Mode-Shift / Tilt Sync)

@MainActor
final class MXMouseLiveMonitor: ObservableObject {
    static let shared = MXMouseLiveMonitor()

    @Published var settings: MXMouseSettings = MXPointerScrollEngine.shared.currentSettings()
    @Published var battery: MXBatterySnapshot? = LogitechHIDPPBroker.shared.batterySnapshot
    @Published var pulsedHotspotID: String?
    @Published var lastSyncSummary: String = ""

    private var pulseResetTask: Task<Void, Never>?

    func bindEngine() {
        MXPointerScrollEngine.shared.onHardwareStateChanged = { [weak self] updated, hotspotTag in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.settings = updated
                if let tag = hotspotTag {
                    self.triggerPulse(tag)
                }
            }
        }
        LogitechHIDPPBroker.shared.onBatteryUpdated = { [weak self] snap in
            Task { @MainActor [weak self] in
                self?.battery = snap
            }
        }
    }

    func refreshFromEngine() {
        settings = MXPointerScrollEngine.shared.currentSettings()
        battery = LogitechHIDPPBroker.shared.batterySnapshot
    }

    func triggerPulse(_ hotspotID: String) {
        pulsedHotspotID = hotspotID
        pulseResetTask?.cancel()
        pulseResetTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            self?.pulsedHotspotID = nil
        }
    }
}

// MARK: - MXMouseFlagshipModule (FlagshipStudioModule Contract)

@MainActor
public struct MXMouseFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.mxMouseID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(MXMouseStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(MXMousePopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let cfg = MXPointerScrollEngine.shared.currentSettings()
        if let batt = LogitechHIDPPBroker.shared.batterySnapshot {
            return "MX · \(cfg.hardwareDPI) · \(batt.percentage)%"
        }
        return "MX · \(cfg.hardwareDPI) DPI"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        MXPointerScrollEngine.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        MXPointerScrollEngine.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "mx_mouse_settings_json", value: json)
        }
        let savedJSON = try? vault.getKV(pluginID: pid, key: "mx_mouse_settings_json")
        let migratedV5 = (try? vault.getKV(pluginID: pid, key: "mx_scroll_scale_v5")) == "1"
        if let json = savedJSON, !json.isEmpty {
            MXPointerScrollEngine.shared.importSettingsJSON(json)
        }
        MXMouseLiveMonitor.shared.bindEngine()
        MXPointerScrollEngine.shared.start()
        if !migratedV5 || savedJSON == nil || savedJSON?.isEmpty == true {
            // 50%(1.0x) 네이티브 직결 + HiRes 8x 폭주 방지(false) 1회 마이그레이션
            let cur = MXPointerScrollEngine.shared.currentSettings()
            MXPointerScrollEngine.shared.updateSettings({ s in
                s.hiResWheelEnabled = false
                if savedJSON == nil || savedJSON?.isEmpty == true || abs(cur.scrollSpeedMultiplier - 1.0) < 0.01 {
                    s.scrollEngineMode = .hiresRaw
                    s.scrollSpeedMultiplier = 0.50
                    s.pointerSpeedGain = 1.0
                }
            }, syncHardware: false, applySystemPointer: false)
            try? vault.setKV(pluginID: pid, key: "mx_scroll_scale_v5", value: "1")
        }
        MXMouseLiveMonitor.shared.refreshFromEngine()
    }

    public func suspend() {
        MXPointerScrollEngine.shared.stop()
        DemandDrivenScheduler.shared.unregister(owner: Self.pluginID)
    }

    public func teardown() {
        MXPointerScrollEngine.shared.teardown()
    }
}

// MARK: - Logi Options+ Style 4-Section Navigation Rail

private enum MXStudioSection: String, CaseIterable, Identifiable {
    case buttons
    case pointerScroll
    case easySwitchApps
    case settingsMigration

    var id: String { rawValue }

    func title(isKo: Bool) -> String {
        switch self {
        case .buttons: return isKo ? "버튼" : "Buttons"
        case .pointerScroll: return isKo ? "포인트 및 스크롤" : "Point & Scroll"
        case .easySwitchApps: return isKo ? "앱 프로필 · Flow" : "Apps & Flow"
        case .settingsMigration: return isKo ? "설정 · 동기화" : "Settings & Sync"
        }
    }

    var icon: String {
        switch self {
        case .buttons: return "slider.horizontal.3"
        case .pointerScroll: return "computermouse"
        case .easySwitchApps: return "app.badge.checkmark"
        case .settingsMigration: return "gearshape.2"
        }
    }
}

// MARK: - MXMouseStudioView (Photorealistic Pro Hardware Studio)

struct MXMouseStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @ObservedObject private var liveMonitor = MXMouseLiveMonitor.shared
    @State private var section: MXStudioSection = .buttons
    @State private var selectedHotspot: MXHotspot = .modeShift
    @State private var activeAppBundle: String = "__GLOBAL__"
    @State private var devices: [MXConnectedDevice] = LogitechHIDPPBroker.shared.discoverLogitechDevices()
    @State private var battery: MXBatterySnapshot? = LogitechHIDPPBroker.shared.batterySnapshot
    @State private var logiConflict: LogiConflictReport = LogitechHIDPPBroker.shared.detectLogiOptionsProcesses()
    @State private var diagnostics: [HIDPPDiagnosticEntry] = LogitechHIDPPBroker.shared.recentDiagnostics()
    @State private var hidConnected: Bool = LogitechHIDPPBroker.shared.isChannelOpen
    @State private var hidError: String? = LogitechHIDPPBroker.shared.lastErrorDescription
    @State private var inputTrusted: Bool = PermissionCenter.shared.isGranted(.inputMonitoring)
    @State private var axTrusted: Bool = PermissionCenter.shared.isGranted(.accessibility)
    @State private var selectedNewAppBundle: String = ""

    private var isKo: Bool { appState.lang == .ko }
    private var isCompact: Bool { availableWidth < 740 }
    private var primaryDevice: MXConnectedDevice? { devices.first }
    private var maxDPI: Int { primaryDevice?.maxDPI ?? 4000 }
    private var settings: MXMouseSettings { liveMonitor.settings }

    private var activeProfileIndex: Int? {
        guard activeAppBundle != "__GLOBAL__" else { return nil }
        return settings.appProfiles.firstIndex { $0.bundleID == activeAppBundle }
    }

    private var activeProfile: MXAppProfile? {
        guard let idx = activeProfileIndex, settings.appProfiles.indices.contains(idx) else { return nil }
        return settings.appProfiles[idx]
    }

    private var runningApps: [(bundleID: String, name: String)] {
        let myPID = ProcessInfo.processInfo.processIdentifier
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != myPID }
            .compactMap { app -> (String, String)? in
                guard let bid = app.bundleIdentifier, !bid.isEmpty, !seen.contains(bid) else { return nil }
                seen.insert(bid)
                return (bid, app.localizedName ?? bid)
            }
            .sorted { $0.1 < $1.1 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topActionRibbon

            if !inputTrusted {
                FlagshipPermissionBanner(kind: .inputMonitoring, lang: appState.lang) { refreshAll() }
            } else if !axTrusted {
                FlagshipPermissionBanner(kind: .accessibility, lang: appState.lang) { refreshAll() }
            }

            if isCompact {
                compactSectionStrip
                ScrollView(.vertical, showsIndicators: false) {
                    sectionContent
                        .padding(.bottom, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: 16) {
                    leftNavRail
                        .frame(width: 164)
                    ScrollView(.vertical, showsIndicators: false) {
                        sectionContent
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(.bottom, 18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            MXMouseLiveMonitor.shared.bindEngine()
            refreshAll()
        }
    }

    // MARK: - Top Control Ribbon (App Profile Selector + 1:1 Logi Sync + Hardware Apply)

    private var topActionRibbon: some View {
        HStack(spacing: 7) {
            StatusPill(
                label: hidConnected
                    ? "HID++ 2.0"
                    : (primaryDevice != nil ? (isKo ? "MX 감지됨" : "Detected") : "MX Ready"),
                tone: hidConnected ? .ok : .accent
            )

            if let dev = primaryDevice {
                Text(dev.productName)
                    .font(M.Fonts.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
            }

            // 현재 휠 물리 모드 실시간 배지 (마우스 물리 버튼 클릭 시 < 5ms 즉시 반전)
            Button {
                MXPointerScrollEngine.shared.executeAction(.toggleWheelMode)
            } label: {
                HStack(spacing: 4) {
                    Glyph(settings.wheelPhysicalMode == .freeSpin ? "wind" : "lines.measurement.horizontal", 10.5)
                    Text(settings.wheelPhysicalMode == .freeSpin
                         ? (isKo ? "프리 스핀" : "Free-Spin")
                         : (isKo ? "래칫" : "Ratchet"))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(M.accent)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(M.accent.opacity(0.13), in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(isKo ? "클릭 또는 마우스 맨 위 버튼으로 즉시 전환" : "Toggle Ratchet / Free-Spin")

            if logiConflict.isLogiOptionsRunning {
                StatusPill(label: isKo ? "Logi 공존" : "Coexisting", tone: .warn)
                    .help(isKo ? "Logi Options+ 실행 중에는 스크롤 이중 후킹을 자동 차단합니다. Options+ 종료 시 자동으로 Modiv 단독 모드로 전환됩니다." : "Logi Options+ coexistence guard active")
            } else {
                StatusPill(label: isKo ? "단독 구동" : "Standalone", tone: .ok)
                    .help(isKo ? "Logi Options+ 없이 Modiv가 HID++ 2.0과 스크롤을 단독 제어합니다." : "Modiv standalone mode")
            }

            Spacer(minLength: 4)

            // 앱별 프로필 스위처 (+ 애플리케이션 추가)
            Menu {
                Button {
                    activeAppBundle = "__GLOBAL__"
                } label: {
                    if activeAppBundle == "__GLOBAL__" {
                        Label(isKo ? "모든 애플리케이션 (전역)" : "All Applications", systemImage: "checkmark")
                    } else {
                        Text(isKo ? "모든 애플리케이션 (전역)" : "All Applications")
                    }
                }
                Divider()
                ForEach(settings.appProfiles) { prof in
                    Button {
                        activeAppBundle = prof.bundleID
                    } label: {
                        if activeAppBundle == prof.bundleID {
                            Label(prof.appName, systemImage: "checkmark")
                        } else {
                            Text(prof.appName)
                        }
                    }
                }
                Divider()
                Button(isKo ? "+ 애플리케이션 추가..." : "+ Add Application...") {
                    section = .easySwitchApps
                }
            } label: {
                HStack(spacing: 5) {
                    Glyph("app.badge", 11.5)
                    Text(activeProfile?.appName ?? (isKo ? "전역" : "All Apps"))
                        .font(M.Fonts.label)
                        .fontWeight(.medium)
                }
                .foregroundStyle(M.ink)
                .padding(.horizontal, 10)
                .frame(height: 29)
                .background(M.over, in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Action("arrow.triangle.2.circlepath", isKo ? "Logi 복제" : "Clone", kind: .soft) {
                cloneFromLogiOptionsPlus()
            }

            Action("bolt.horizontal.fill", isKo ? "재동기화" : "Resync", kind: .soft) {
                syncHardwareNow()
            }
            .help(isKo ? "모든 설정은 변경 즉시 실시간 자동 적용됩니다. 펌웨어 전체 재동기화가 필요할 때만 누르세요." : "All settings apply live automatically. Click only for full firmware resync.")
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .elevatedCard(14)
    }

    // MARK: - Left Logi-Style Navigation Rail

    private var leftNavRail: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(MXStudioSection.allCases) { item in
                let active = section == item
                Button {
                    withAnimation(.easeOut(duration: 0.14)) { section = item }
                } label: {
                    HStack(spacing: 9) {
                        Glyph(item.icon, 13.5)
                        Text(item.title(isKo: isKo))
                            .font(M.Fonts.label)
                            .fontWeight(active ? .semibold : .medium)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(active ? .white : M.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(active ? M.primaryFill : Color.clear, in: M.shape(11))
                    .contentShape(M.shape(11))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 16)

            // 좌하단 하드웨어 배터리 · 연결 · 메모리 요약 카드 (0x1000/0x1004 실측 배터리)
            let liveBattery = liveMonitor.battery ?? battery
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Glyph(liveBattery?.externalPower == true ? "bolt.fill" : "battery.75percent", 12)
                        .foregroundStyle((liveBattery?.percentage ?? 100) <= 20 ? M.warn : M.ok)
                    Text(liveBattery.map { "\($0.percentage)%" } ?? (isKo ? "측정 중" : "--"))
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.ink)
                    Spacer()
                    Glyph("wave.3.right", 11)
                        .foregroundStyle(M.accent)
                }
                Text(primaryDevice?.isBLE == true ? "Bluetooth LE" : "HID++ 2.0")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                Text(verbatim: "\(settings.hardwareDPI) DPI · 0.1 MB")
                    .font(M.Fonts.mono(10.5))
                    .foregroundStyle(M.accent)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(M.over, in: M.shape(13))
        }
        .padding(10)
        .elevatedCard(16)
    }

    private var compactSectionStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(MXStudioSection.allCases) { item in
                    let active = section == item
                    Button { section = item } label: {
                        HStack(spacing: 5) {
                            Glyph(item.icon, 11.5)
                            Text(item.title(isKo: isKo)).font(M.Fonts.label).fontWeight(.semibold)
                        }
                        .foregroundStyle(active ? .white : M.ink)
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(active ? M.primaryFill : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Section Router

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .buttons:
            buttonsHeroSection
        case .pointerScroll:
            pointerAndScrollSection
        case .easySwitchApps:
            easySwitchAndAppsSection
        case .settingsMigration:
            settingsAndMigrationSection
        }
    }

    // MARK: - 1. Buttons Hero Stage + Context Customizer Inspector

    private var buttonsHeroSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            MXMaster3HeroStageView(
                settings: settings,
                activeProfile: activeProfile,
                selectedHotspot: selectedHotspot,
                pulsedHotspotID: liveMonitor.pulsedHotspotID,
                isKo: isKo
            ) { spot in
                selectedHotspot = spot
            }

            // 선택한 버튼 전용 즉시 커스터마이저 인스펙터
            selectedHotspotInspector
        }
    }

    private var selectedHotspotInspector: some View {
        FlagshipSectionCard(
            title: "\(selectedHotspot.title(isKo: isKo)) · " + (activeProfile?.appName ?? (isKo ? "전역 커스터마이징" : "Global Customization")),
            icon: "wand.and.stars",
            tint: M.accent
        ) {
            switch selectedHotspot {
            case .middleWheel:
                VStack(spacing: 10) {
                    actionPickerRow(
                        icon: "computermouse",
                        title: isKo ? "가운데 휠 클릭" : "Middle Wheel Click",
                        selection: bindingForMiddleAction
                    )
                    HStack(spacing: 10) {
                        actionPickerRow(
                            icon: "arrow.left.circle",
                            title: isKo ? "휠 왼쪽 틸트" : "Wheel Tilt Left",
                            selection: Binding(
                                get: { settings.tiltLeftAction },
                                set: { v in commitSettings { $0.tiltLeftAction = v } }
                            )
                        )
                        actionPickerRow(
                            icon: "arrow.right.circle",
                            title: isKo ? "휠 오른쪽 틸트" : "Wheel Tilt Right",
                            selection: Binding(
                                get: { settings.tiltRightAction },
                                set: { v in commitSettings { $0.tiltRightAction = v } }
                            )
                        )
                    }
                }

            case .modeShift:
                VStack(alignment: .leading, spacing: 10) {
                    actionPickerRow(
                        icon: "switch.2",
                        title: isKo ? "맨 위 버튼 동작 (CID 0x00C4 · 양방향 동기화)" : "Top Button Action (2-Way Sync)",
                        selection: Binding(
                            get: { settings.modeShiftAction },
                            set: { v in commitSettings { $0.modeShiftAction = v } }
                        )
                    )
                    HStack(spacing: 8) {
                        ForEach(MXWheelPhysicalMode.allCases) { mode in
                            let selected = settings.wheelPhysicalMode == mode
                            Button {
                                commitSettings { $0.wheelPhysicalMode = mode }
                            } label: {
                                HStack(spacing: 6) {
                                    Glyph(mode == .ratchet ? "lines.measurement.horizontal" : "wind", 12)
                                    Text(isKo ? mode.titleKo : mode.titleEn)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                }
                                .foregroundStyle(selected ? .white : M.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(selected ? M.primaryFill : M.over, in: M.shape(10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

            case .thumbWheel:
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Glyph("arrow.left.and.right.circle", 14).foregroundStyle(M.accent)
                        Text(isKo ? "엄지 가로 휠 역할 (0x2150)" : "Thumb Wheel Action")
                            .font(M.Fonts.label)
                            .foregroundStyle(M.ink)
                        Spacer()
                        Picker("", selection: bindingForThumbRole) {
                            ForEach(MXThumbWheelRole.allCases) { role in
                                Text(isKo ? role.titleKo : role.titleEn).tag(role)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 210)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(M.over, in: M.shape(11))

                    sliderRow(
                        title: isKo ? "엄지 휠 속도 (Logi 0~100%)" : "Thumb Wheel Speed (Logi %)",
                        valueLabel: "\(Int((settings.thumbWheelSpeed * 100).rounded()))%",
                        value: Binding(
                            get: { settings.thumbWheelSpeed },
                            set: { v in commitSettings(syncHW: false) { $0.thumbWheelSpeed = v } }
                        ),
                        range: 0.05...1.00,
                        step: 0.05
                    )
                }

            case .forwardButton:
                actionPickerRow(
                    icon: "arrow.forward.circle",
                    title: isKo ? "앞으로 버튼 (Button 5)" : "Forward Button",
                    selection: bindingForForwardAction
                )

            case .backButton:
                actionPickerRow(
                    icon: "arrow.backward.circle",
                    title: isKo ? "뒤로 버튼 (Button 4)" : "Back Button",
                    selection: bindingForBackAction
                )

            case .thumbGesture:
                VStack(alignment: .leading, spacing: 10) {
                    FlagshipToggleRow(
                        icon: "hand.point.up.left.fill",
                        title: isKo ? "엄지손가락 제스처 버튼 활성화 (HID++ 0x1B04)" : "Enable Thumb Gesture Button",
                        subtitle: isKo ? "누른 채 상하좌우 드래그 · 창 탐색 / 데스크탑 전환" : "Hold & drag in 4 directions",
                        isOn: Binding(
                            get: { settings.divertThumbGesture },
                            set: { v in commitSettings { $0.divertThumbGesture = v } }
                        )
                    )
                    MXThumbGestureCompassView(
                        gestures: Binding(
                            get: { settings.thumbGestures },
                            set: { g in commitSettings(syncHW: false) { $0.thumbGestures = g } }
                        ),
                        isKo: isKo
                    ) {
                        commitSettings(syncHW: false) { _ in }
                    }
                }
            }
        }
    }

    // MARK: - 2. Point & Scroll (Exact Logi Options+ 1:1 Calibration)

    private var pointerAndScrollSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 포인터 속도 & 하드웨어 DPI
            FlagshipSectionCard(
                title: isKo ? "포인터 속도 · 하드웨어 DPI (Logi Options+ 1:1 정합)" : "Pointer Speed & Hardware DPI",
                icon: "scope",
                tint: M.accent
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    let logiPct = HIDPP20Codec.dpiToLogiPointerPercent(
                        dpi: settings.hardwareDPI,
                        minDPI: 200,
                        defaultDPI: 1000,
                        maxDPI: maxDPI
                    )
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: "\(settings.hardwareDPI)")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(M.ink)
                        Text("DPI")
                            .font(M.Fonts.title)
                            .foregroundStyle(M.accent)
                        StatusPill(label: "Logi \(logiPct)%", tone: .neutral)
                        Spacer()
                        Text(isKo ? "macOS 원본 가속 \(String(format: "%.2f", settings.macOSPointerScaling)) (무간섭)" : "macOS \(String(format: "%.2f", settings.macOSPointerScaling))")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                    }

                    Slider(
                        value: Binding(
                            get: { Double(settings.hardwareDPI) },
                            set: { v in
                                let stepped = max(200, min(maxDPI, Int((v / 50.0).rounded()) * 50))
                                commitSettings { $0.hardwareDPI = stepped }
                            }
                        ),
                        in: 200...Double(maxDPI),
                        step: 50
                    )
                    .tint(M.accent)

                    HStack(spacing: 6) {
                        ForEach([1000, 1200, 1500, 1600, 2000, 2400], id: \.self) { preset in
                            let selected = settings.hardwareDPI == preset
                            Button {
                                commitSettings { $0.hardwareDPI = preset }
                            } label: {
                                Text(verbatim: "\(preset)")
                                    .font(M.Fonts.mono(11))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(selected ? .white : M.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 28)
                                    .background(selected ? M.primaryFill : M.over, in: M.shape(8))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(MXPointerCurveMode.allCases) { mode in
                            let selected = settings.pointerCurveMode == mode
                            Button {
                                commitSettings(syncHW: false, applySystemPointer: true) { $0.pointerCurveMode = mode }
                            } label: {
                                Text(isKo ? mode.titleKo : mode.titleEn)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(selected ? .white : M.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                                    .background(selected ? M.primaryFill : M.over, in: M.shape(9))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    sliderRow(
                        title: isKo ? "macOS 시스템 포인터 가속 (기본 1.50)" : "macOS Tracking Speed",
                        valueLabel: String(format: "%.2f", settings.macOSPointerScaling),
                        value: Binding(
                            get: { settings.macOSPointerScaling },
                            set: { v in commitSettings(syncHW: false, applySystemPointer: true) { $0.macOSPointerScaling = v } }
                        ),
                        range: 0.125...3.0,
                        step: 0.125
                    )

                    MXPointerCurveGraphView(
                        mode: settings.pointerCurveMode,
                        baseGain: settings.pointerSpeedGain,
                        customSlope: settings.customAccelSlope,
                        customThreshold: settings.customAccelThreshold,
                        isKo: isKo
                    )
                }
            }

            // 스크롤 휠 · SmartShift · 부드러운 스크롤
            FlagshipSectionCard(
                title: isKo ? "스크롤 휠 · MagSpeed SmartShift" : "Scroll Wheel & MagSpeed SmartShift",
                icon: "scroll.fill",
                tint: FlagshipPalette.cyan
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        ForEach(MXScrollEngineMode.allCases) { mode in
                            let selected = settings.scrollEngineMode == mode
                            Button {
                                commitSettings(syncHW: false) { $0.scrollEngineMode = mode }
                            } label: {
                                Text(isKo ? mode.titleKo : mode.titleEn)
                                    .font(M.Fonts.label)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(selected ? .white : M.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(selected ? M.primaryFill : M.over, in: M.shape(10))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    let gainPreview = MXMagSpeedScrollState.logiScrollPercentToGain(settings.scrollSpeedMultiplier)
                    sliderRow(
                        title: isKo ? "스크롤 속도 (50% = macOS 기본 1.0x)" : "Scroll Speed (50% = 1.0x Native)",
                        valueLabel: "\(Int((settings.scrollSpeedMultiplier * 100).rounded()))% (\(String(format: "%.1fx", gainPreview)))",
                        value: Binding(
                            get: { settings.scrollSpeedMultiplier },
                            set: { v in commitSettings(syncHW: false) { $0.scrollSpeedMultiplier = v } }
                        ),
                        range: 0.05...1.00,
                        step: 0.05
                    )

                    sliderRow(
                        title: isKo ? "천천히 굴릴 때 이동량 (저속 부스트 · 고속 유지)" : "Low-Speed Scroll Boost (Preserves Fast Flick)",
                        valueLabel: settings.lowSpeedScrollBoost <= 1.02
                            ? (isKo ? "1.0x (기본)" : "1.0x (Default)")
                            : String(format: "%.1fx", settings.lowSpeedScrollBoost),
                        value: Binding(
                            get: { settings.lowSpeedScrollBoost },
                            set: { v in commitSettings(syncHW: false) { $0.lowSpeedScrollBoost = v } }
                        ),
                        range: 1.0...10.0,
                        step: 0.5
                    )

                    HStack(spacing: 10) {
                        FlagshipToggleRow(
                            icon: "bolt.circle.fill",
                            tint: FlagshipPalette.amber,
                            title: isKo ? "SmartShift 자동 프리 스핀" : "SmartShift",
                            subtitle: isKo ? "감도 \(settings.smartShiftSensitivity)% · 래칫 자동 전환" : "Sens \(settings.smartShiftSensitivity)%",
                            isOn: Binding(
                                get: { settings.smartShiftEnabled },
                                set: { v in
                                    commitSettings(syncHW: false) { s in
                                        s.smartShiftEnabled = v
                                        if v { s.wheelPhysicalMode = .ratchet }
                                    }
                                    let updated = MXPointerScrollEngine.shared.currentSettings()
                                    LogitechHIDPPBroker.shared.setSmartShiftAsync(
                                        wheelMode: updated.wheelPhysicalMode,
                                        enabled: updated.smartShiftEnabled,
                                        sensitivity: updated.smartShiftSensitivity,
                                        torque: updated.smartShiftTorque
                                    )
                                }
                            )
                        )
                        FlagshipToggleRow(
                            icon: "arrow.up.arrow.down",
                            title: isKo ? "스크롤 방향 반전" : "Invert Scroll",
                            subtitle: settings.invertVerticalWheel
                                ? (isKo ? "반전됨" : "Inverted")
                                : (isKo ? "표준 (Logi Standard)" : "Standard"),
                            isOn: Binding(
                                get: { settings.invertVerticalWheel },
                                set: { v in commitSettings(syncHW: false) { $0.invertVerticalWheel = v } }
                            )
                        )
                    }

                    if settings.smartShiftEnabled {
                        sliderRow(
                            title: isKo ? "SmartShift 전환 감도" : "SmartShift Sensitivity",
                            valueLabel: "\(settings.smartShiftSensitivity)%",
                            value: Binding(
                                get: { Double(settings.smartShiftSensitivity) },
                                set: { v in
                                    let sens = Int(v.rounded())
                                    commitSettings(syncHW: false) { s in
                                        s.smartShiftEnabled = true
                                        s.wheelPhysicalMode = .ratchet
                                        s.smartShiftSensitivity = sens
                                    }
                                    let updated = MXPointerScrollEngine.shared.currentSettings()
                                    LogitechHIDPPBroker.shared.setSmartShiftAsync(
                                        wheelMode: .ratchet,
                                        enabled: true,
                                        sensitivity: sens,
                                        torque: updated.smartShiftTorque
                                    )
                                }
                            ),
                            range: 10...100,
                            step: 1
                        )
                    }

                    MXScrollFeelTestPad(
                        isKo: isKo,
                        wheelMode: settings.scrollEngineMode,
                        speedMultiplier: settings.scrollSpeedMultiplier
                    )
                }
            }
        }
    }

    // MARK: - 3. Easy-Switch & Per-App Profiles

    private var easySwitchAndAppsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "Easy-Switch 멀티 호스트 즉시 전환 (HID++ 0x1814)" : "Easy-Switch Instant Host Switch",
                icon: "desktopcomputer",
                tint: FlagshipPalette.cyan
            ) {
                HStack(spacing: 10) {
                    ForEach([1, 2, 3], id: \.self) { slot in
                        Action("desktopcomputer", isKo ? "호스트 \(slot) 전환" : "Host \(slot)", kind: .soft, expand: true) {
                            let ok = LogitechHIDPPBroker.shared.switchEasySwitchHost(slot: slot)
                            appState.showToast(ok
                                ? (isKo ? "Easy-Switch 호스트 \(slot) 전환 명령 전송됨" : "Switched to Host \(slot)")
                                : (isKo ? "HID++ 채널 연결 후 다시 시도해 주세요" : "Connect HID++ first"))
                        }
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "애플리케이션별 전용 프로필" : "Application-Specific Profiles",
                icon: "app.badge.checkmark",
                tint: FlagshipPalette.indigo
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Picker("", selection: $selectedNewAppBundle) {
                            Text(isKo ? "실행 중인 앱 추가..." : "Select running app...").tag("")
                            ForEach(runningApps, id: \.bundleID) { app in
                                Text(app.name).tag(app.bundleID)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)

                        Action("plus", isKo ? "추가" : "Add", kind: .primary) {
                            guard !selectedNewAppBundle.isEmpty,
                                  let app = runningApps.first(where: { $0.bundleID == selectedNewAppBundle }),
                                  !settings.appProfiles.contains(where: { $0.bundleID == app.bundleID }) else { return }
                            commitSettings(syncHW: false) { s in
                                s.appProfiles.insert(MXAppProfile(bundleID: app.bundleID, appName: app.name), at: 0)
                            }
                            activeAppBundle = app.bundleID
                            selectedNewAppBundle = ""
                        }
                    }

                    ForEach(Array(settings.appProfiles.enumerated()), id: \.element.id) { idx, prof in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prof.appName).font(M.Fonts.title).foregroundStyle(M.ink)
                                Text(isKo ? prof.thumbWheelRole.titleKo : prof.thumbWheelRole.titleEn)
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.sub)
                            }
                            Spacer()
                            Action("slider.horizontal.3", isKo ? "편집" : "Edit", kind: .soft) {
                                activeAppBundle = prof.bundleID
                                section = .buttons
                            }
                            Button {
                                commitSettings(syncHW: false) { s in
                                    guard s.appProfiles.indices.contains(idx) else { return }
                                    s.appProfiles[idx].enabled.toggle()
                                }
                            } label: {
                                ModivSwitch(isOn: prof.enabled)
                            }
                            .buttonStyle(.plain)
                            Tool("trash", isKo ? "삭제" : "Remove", side: 26) {
                                let bid = prof.bundleID
                                if activeAppBundle == bid { activeAppBundle = "__GLOBAL__" }
                                commitSettings(syncHW: false) { s in
                                    s.appProfiles.removeAll { $0.bundleID == bid }
                                }
                            }
                        }
                        .padding(11)
                        .background(M.over, in: M.shape(12))
                    }
                }
            }
        }
    }

    // MARK: - 4. Settings, Logi 1:1 Sync & Live RAM Comparison

    private var settingsAndMigrationSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FlagshipKPITile(
                    icon: "memorychip",
                    tint: logiConflict.isLogiOptionsRunning ? M.danger : M.ok,
                    title: "Logi Options+ 실측 RAM",
                    value: logiConflict.isLogiOptionsRunning ? String(format: "%.0f MB", logiConflict.totalMemoryMB) : "0 MB",
                    subtitle: logiConflict.isLogiOptionsRunning
                        ? (isKo ? "\(logiConflict.processes.count)개 상주 데몬" : "\(logiConflict.processes.count) daemons")
                        : (isKo ? "완전 정리됨" : "Clean")
                )
                FlagshipKPITile(
                    icon: "bolt.shield.fill",
                    tint: M.accent,
                    title: isKo ? "Modiv MX 실측" : "Modiv MX Footprint",
                    value: String(format: "%.0f KB", Double(MXPointerScrollEngine.shared.estimatedMemoryBytes()) / 1024.0),
                    subtitle: isKo ? "상주 데몬 0개 · 유휴 CPU 0%" : "0 daemons · 0% idle CPU"
                )
            }

            FlagshipSectionCard(
                title: isKo ? "Logi Options+ 현재 설정 1:1 복제" : "Clone Current Logi Options+ Settings",
                icon: "arrow.triangle.2.circlepath.circle.fill",
                tint: M.accent
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(isKo
                         ? "현재 맥에 설치된 Logi Options+의 실제 포인터 DPI·스크롤 속도·SmartShift·방향·버튼 매핑을 1:1 그대로 불러와 전환 시 이질감을 0%로 맞춥니다."
                         : "Reads your exact DPI, scroll speed, SmartShift, direction & buttons directly from Logi Options+ for zero-friction switching.")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)

                    HStack(spacing: 8) {
                        Primary(title: isKo ? "Logi Options+ 설정 지금 1:1 가져오기" : "Import Exact Logi Settings", icon: "arrow.down.doc.fill") {
                            cloneFromLogiOptionsPlus()
                        }
                        Action("bolt.horizontal.fill", isKo ? "하드웨어에 즉시 기록" : "Write to Hardware", kind: .soft) {
                            syncHardwareNow()
                        }
                    }

                    if !liveMonitor.lastSyncSummary.isEmpty {
                        StatusPill(label: liveMonitor.lastSyncSummary, icon: "checkmark.circle.fill", tone: .ok)
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "HID++ 2.0 하드웨어 프로토콜 실시간 진단" : "HID++ 2.0 Live Diagnostics",
                icon: "terminal.fill",
                tint: M.sub
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    if let hidError {
                        Text(hidError)
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.warn)
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(M.warn.opacity(0.10), in: M.shape(9))
                    }
                    let fMap = LogitechHIDPPBroker.shared.resolvedFeatureMap()
                    FlagshipMetricRow(
                        label: isKo ? "탐색된 HID++ 기능" : "Probed Features",
                        value: fMap.isEmpty
                            ? (isKo ? "하드웨어 적용 시 탐색" : "Sync to probe")
                            : fMap.keys.map { $0.displayName }.sorted().joined(separator: " · "),
                        monospaced: false
                    )
                    ForEach(diagnostics.suffix(6).reversed()) { entry in
                        HStack(spacing: 8) {
                            Text(entry.direction)
                                .font(M.Fonts.mono(10))
                                .fontWeight(.bold)
                                .foregroundStyle(entry.direction == "ERR" ? M.danger : M.accent)
                                .frame(width: 38, alignment: .leading)
                            Text(entry.summary).font(M.Fonts.caption).foregroundStyle(M.ink).lineLimit(1)
                            Spacer()
                            Text(entry.hex).font(M.Fonts.mono(10)).foregroundStyle(M.sub).lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(M.over.opacity(0.55), in: M.shape(7))
                    }
                }
            }
        }
    }

    // MARK: - Profile-Aware Bindings & Actions

    private var bindingForMiddleAction: Binding<MXButtonAction> {
        Binding(
            get: { activeProfile?.middleAction ?? settings.middleAction },
            set: { val in
                commitSettings(syncHW: false) { s in
                    if let idx = activeProfileIndex, s.appProfiles.indices.contains(idx) {
                        s.appProfiles[idx].middleAction = val
                    } else {
                        s.middleAction = val
                    }
                }
            }
        )
    }

    private var bindingForBackAction: Binding<MXButtonAction> {
        Binding(
            get: { activeProfile?.backAction ?? settings.backAction },
            set: { val in
                commitSettings(syncHW: false) { s in
                    if let idx = activeProfileIndex, s.appProfiles.indices.contains(idx) {
                        s.appProfiles[idx].backAction = val
                    } else {
                        s.backAction = val
                    }
                }
            }
        )
    }

    private var bindingForForwardAction: Binding<MXButtonAction> {
        Binding(
            get: { activeProfile?.forwardAction ?? settings.forwardAction },
            set: { val in
                commitSettings(syncHW: false) { s in
                    if let idx = activeProfileIndex, s.appProfiles.indices.contains(idx) {
                        s.appProfiles[idx].forwardAction = val
                    } else {
                        s.forwardAction = val
                    }
                }
            }
        )
    }

    private var bindingForThumbRole: Binding<MXThumbWheelRole> {
        Binding(
            get: { activeProfile?.thumbWheelRole ?? settings.thumbWheelRole },
            set: { val in
                commitSettings { s in
                    if let idx = activeProfileIndex, s.appProfiles.indices.contains(idx) {
                        s.appProfiles[idx].thumbWheelRole = val
                    } else {
                        s.thumbWheelRole = val
                    }
                }
            }
        )
    }

    private func sliderRow(
        title: String,
        valueLabel: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(M.Fonts.label).foregroundStyle(M.ink)
                Spacer()
                Text(valueLabel).font(M.Fonts.metric).foregroundStyle(M.accent)
            }
            Slider(value: value, in: range, step: step).tint(M.accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(M.over, in: M.shape(11))
    }

    private func actionPickerRow(
        icon: String,
        title: String,
        selection: Binding<MXButtonAction>
    ) -> some View {
        HStack(spacing: 8) {
            Glyph(icon, 13.5).foregroundStyle(M.accent)
            Text(title).font(M.Fonts.label).foregroundStyle(M.ink).lineLimit(1)
            Spacer(minLength: 4)
            Picker("", selection: selection) {
                ForEach(MXButtonAction.allCases) { act in
                    Text(isKo ? act.titleKo : act.titleEn).tag(act)
                }
            }
            .labelsHidden()
            .frame(width: 175)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(M.over, in: M.shape(10))
    }

    private func commitSettings(syncHW: Bool = true, applySystemPointer: Bool = false, _ mutate: (inout MXMouseSettings) -> Void) {
        MXPointerScrollEngine.shared.updateSettings(mutate, syncHardware: syncHW, applySystemPointer: applySystemPointer)
        liveMonitor.refreshFromEngine()
        diagnostics = LogitechHIDPPBroker.shared.recentDiagnostics()
        hidError = LogitechHIDPPBroker.shared.lastErrorDescription
    }

    private func cloneFromLogiOptionsPlus() {
        if let snap = MXPointerScrollEngine.shared.importExactFromLogiOptionsPlus(forceRestoreHardwareDPI: true) {
            liveMonitor.refreshFromEngine()
            let logiPct = HIDPP20Codec.dpiToLogiPointerPercent(
                dpi: liveMonitor.settings.hardwareDPI,
                minDPI: 200,
                defaultDPI: 1000,
                maxDPI: maxDPI
            )
            let summary = isKo
                ? "1:1 복제 완료 · \(liveMonitor.settings.hardwareDPI) DPI (Logi \(logiPct)%) · 휠 \(Int((snap.scrollSpeedNormalized * 100).rounded()))% · 엄지 \(Int((snap.thumbWheelSpeedNormalized * 100).rounded()))% · \(snap.wheelPhysicalMode == .freeSpin ? "프리 스핀" : "래칫")"
                : "Cloned 1:1 · \(liveMonitor.settings.hardwareDPI) DPI (Logi \(logiPct)%) · Wheel \(Int((snap.scrollSpeedNormalized * 100).rounded()))%"
            liveMonitor.lastSyncSummary = summary
            appState.showToast(summary)
        } else {
            appState.showToast(isKo ? "Logi Options+ 설정 DB를 찾지 못했습니다" : "Logi Options+ settings DB not found")
        }
        refreshAll()
    }

    private func syncHardwareNow() {
        let ok = MXPointerScrollEngine.shared.syncToHardware(settings)
        refreshAll()
        appState.showToast(ok
            ? (isKo ? "MX Master 3 하드웨어 동기화 완료 (\(settings.hardwareDPI) DPI)" : "Synced to MX Master 3")
            : (isKo ? "입력 모니터링 권한 또는 블루투스 연결을 확인해 주세요" : "Check Input Monitoring permission"))
    }

    private func refreshAll() {
        MXPointerScrollEngine.shared.refreshCoexistenceState()
        devices = LogitechHIDPPBroker.shared.discoverLogitechDevices()
        logiConflict = LogitechHIDPPBroker.shared.detectLogiOptionsProcesses()
        hidConnected = LogitechHIDPPBroker.shared.isChannelOpen
        battery = LogitechHIDPPBroker.shared.batterySnapshot
        hidError = LogitechHIDPPBroker.shared.lastErrorDescription
        diagnostics = LogitechHIDPPBroker.shared.recentDiagnostics()
        inputTrusted = PermissionCenter.shared.isGranted(.inputMonitoring)
        axTrusted = PermissionCenter.shared.isGranted(.accessibility)
        liveMonitor.refreshFromEngine()
    }
}

// MARK: - Menu Bar Popover Compact View (376px)

struct MXMousePopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    @ObservedObject private var liveMonitor = MXMouseLiveMonitor.shared
    @State private var battery: MXBatterySnapshot? = LogitechHIDPPBroker.shared.batterySnapshot

    private var isKo: Bool { appState.lang == .ko }
    private var settings: MXMouseSettings { liveMonitor.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Glyph("computermouse.fill", 15).foregroundStyle(M.accent)
                Text(isKo ? "MX 마우스 프로" : "MX Mouse Pro")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)
                Spacer()
                if let battery {
                    Text(verbatim: "\(battery.percentage)%")
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.ok)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Hardware DPI").font(M.Fonts.caption).foregroundStyle(M.sub)
                    Spacer()
                    Text(verbatim: "\(settings.hardwareDPI) DPI").font(M.Fonts.metric).foregroundStyle(M.accent)
                }
                HStack(spacing: 6) {
                    ForEach([1000, 1350, 1600, 2400], id: \.self) { dpi in
                        let active = settings.hardwareDPI == dpi
                        Button {
                            MXPointerScrollEngine.shared.updateSettings { $0.hardwareDPI = dpi }
                            liveMonitor.refreshFromEngine()
                        } label: {
                            Text(verbatim: "\(dpi)")
                                .font(M.Fonts.mono(11))
                                .fontWeight(.semibold)
                                .foregroundStyle(active ? .white : M.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 28)
                                .background(active ? M.primaryFill : M.over, in: M.shape(8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .elevatedCard(13)

            HStack(spacing: 8) {
                Action("dial.high", settings.wheelPhysicalMode == .ratchet ? (isKo ? "래칫" : "Ratchet") : (isKo ? "프리 스핀" : "Free-Spin"), kind: .selected, expand: true) {
                    MXPointerScrollEngine.shared.updateSettings {
                        $0.wheelPhysicalMode = ($0.wheelPhysicalMode == .ratchet) ? .freeSpin : .ratchet
                    }
                    liveMonitor.refreshFromEngine()
                }
                Action("bolt.circle", settings.smartShiftEnabled ? "SmartShift ON" : "SmartShift OFF", kind: settings.smartShiftEnabled ? .primary : .soft, expand: true) {
                    MXPointerScrollEngine.shared.updateSettings { $0.smartShiftEnabled.toggle() }
                    liveMonitor.refreshFromEngine()
                }
            }

            HStack(spacing: 6) {
                ForEach([1, 2, 3], id: \.self) { slot in
                    Action("desktopcomputer", "Host \(slot)", kind: .soft, expand: true) {
                        _ = LogitechHIDPPBroker.shared.switchEasySwitchHost(slot: slot)
                    }
                }
            }
        }
        .padding(14)
        .onAppear {
            liveMonitor.refreshFromEngine()
            battery = LogitechHIDPPBroker.shared.batterySnapshot
        }
    }
}
