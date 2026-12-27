import AppKit
import AVFoundation
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - WellnessFlagshipModule (#18 Hand Mirror + LookAway + Klack Replacement)

@MainActor
public struct WellnessFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.wellnessID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(WellnessStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(WellnessPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let mins = max(1, WellnessStudioBroker.shared.currentSettings().eyeBreak.remainingWorkSeconds / 60)
        return "휴식 · \(mins)분"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        WellnessStudioBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        WellnessStudioBroker.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "wellness_settings_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "wellness_settings_json"), !json.isEmpty {
            WellnessStudioBroker.shared.importSettingsJSON(json)
        }
        WellnessStudioBroker.shared.start()
    }

    public func suspend() {
        WellnessStudioBroker.shared.stop()
    }

    public func teardown() {
        WellnessStudioBroker.shared.teardown()
    }
}

// MARK: - Live AVCaptureVideoPreviewLayer Mirror (Zero-Background LED Off on Dismantle)

private struct CameraMirrorPreviewView: NSViewRepresentable {
    let isRunning: Bool
    let deviceID: String
    let mirrored: Bool

    final class Coordinator {
        var session: AVCaptureSession?
        var previewLayer: AVCaptureVideoPreviewLayer?
        var activeDeviceID: String = ""

        func stop() {
            if let s = session, s.isRunning {
                s.stopRunning()
            }
            session = nil
            previewLayer?.session = nil
            activeDeviceID = ""
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer()
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(layer)
        context.coordinator.previewLayer = layer
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let layer = context.coordinator.previewLayer else { return }
        layer.frame = nsView.bounds
        layer.transform = mirrored ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity

        if !isRunning {
            context.coordinator.stop()
            return
        }

        if context.coordinator.session == nil || context.coordinator.activeDeviceID != deviceID {
            context.coordinator.stop()
            let session = AVCaptureSession()
            session.sessionPreset = .medium
            let device = AVCaptureDevice(uniqueID: deviceID) ?? AVCaptureDevice.default(for: .video)
            if let device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                layer.session = session
                context.coordinator.session = session
                context.coordinator.activeDeviceID = device.uniqueID
                DispatchQueue.global(qos: .userInitiated).async {
                    session.startRunning()
                }
            }
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }
}

// MARK: - WellnessStudioView

struct WellnessStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var settings: WellnessSettings = WellnessStudioBroker.shared.currentSettings()
    @State private var cameras: [CameraDeviceInfo] = WellnessStudioBroker.shared.availableCameraDevices()
    @State private var selectedCameraID: String = ""
    @State private var mirrorActive: Bool = false

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "eye.fill",
                        tint: M.accent,
                        title: isKo ? "20-20-20 눈 휴식" : "Eye Break Guard",
                        value: formatMMSS(settings.eyeBreak.remainingWorkSeconds),
                        subtitle: isKo ? "오늘 완료 \(settings.eyeBreak.completedBreaksToday)회" : "\(settings.eyeBreak.completedBreaksToday) breaks today"
                    )
                    FlagshipKPITile(
                        icon: "camera.viewfinder",
                        tint: M.ok,
                        title: isKo ? "감지된 웹캠" : "Cameras",
                        value: "\(cameras.count)",
                        subtitle: cameras.first?.name ?? (isKo ? "카메라 대기" : "Standby")
                    )
                }

                // 1. Hand Mirror 실시간 웹캠 거울 카드
                FlagshipSectionCard(
                    title: isKo ? "즉석 웹캠 미러 (Hand Mirror 대체)" : "Instant Webcam Mirror",
                    icon: "camera.fill",
                    tint: M.ok
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            if mirrorActive {
                                CameraMirrorPreviewView(
                                    isRunning: mirrorActive,
                                    deviceID: selectedCameraID,
                                    mirrored: settings.mirrorFlipped
                                )
                                .frame(height: 190)
                                .clipShape(M.shape(14))
                                .padding(settings.ringLightEnabled ? 10 : 0)
                                .background(
                                    settings.ringLightEnabled
                                        ? Color(red: 1.0, green: 0.96, blue: 0.88)
                                        : Color.clear,
                                    in: M.shape(16)
                                )
                            } else {
                                VStack(spacing: 8) {
                                    Glyph("camera.viewfinder", 28).foregroundStyle(M.sub)
                                    Text(isKo ? "거울 켜기를 누르면 웹캠이 즉시 활성화됩니다 (닫힘 시 0ms 소등)" : "Click Turn On Mirror for instant preview (0ms LED off on close)")
                                        .font(M.Fonts.caption)
                                        .foregroundStyle(M.sub)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 120)
                                .background(M.over, in: M.shape(14))
                            }
                        }

                        HStack(spacing: 8) {
                            Action(
                                mirrorActive ? "video.slash.fill" : "video.fill",
                                mirrorActive ? (isKo ? "거울 끄기 (즉시 소등)" : "Turn Off Mirror") : (isKo ? "거울 켜기" : "Turn On Mirror"),
                                kind: mirrorActive ? .soft : .primary
                            ) {
                                mirrorActive.toggle()
                                if !mirrorActive {
                                    WellnessStudioBroker.shared.stopCameraSession()
                                }
                            }
                            if cameras.count > 1 {
                                Picker("", selection: $selectedCameraID) {
                                    ForEach(cameras) { cam in
                                        Text(cam.name).tag(cam.id)
                                    }
                                }
                                .labelsHidden()
                                .frame(maxWidth: 220)
                            }
                            Spacer()
                        }

                        HStack(spacing: 10) {
                            FlagshipToggleRow(
                                icon: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                                title: isKo ? "거울 좌우 반전" : "Mirror Flip",
                                subtitle: isKo ? "창 닫으면 카메라 즉시 소등" : "Zero background camera use",
                                isOn: Binding(get: { settings.mirrorFlipped }, set: { v in update { $0.mirrorFlipped = v } })
                            )
                            FlagshipToggleRow(
                                icon: "sun.max.fill",
                                title: isKo ? "화면 링라이트 보정" : "Ring Light",
                                subtitle: isKo ? "어두운 환경 얼굴 조명" : "Soft screen fill light",
                                isOn: Binding(get: { settings.ringLightEnabled }, set: { v in update { $0.ringLightEnabled = v } })
                            )
                        }
                    }
                }

                // 2. LookAway 20-20-20 눈 휴식 가드
                FlagshipSectionCard(
                    title: isKo ? "20-20-20 눈 휴식 가드 (LookAway 대체)" : "20-20-20 Eye Break Guard",
                    icon: "timer",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        FlagshipToggleRow(
                            icon: "eye",
                            title: isKo ? "20분마다 20초 먼 곳 보기 알림" : "Enable 20-20-20 Reminder",
                            subtitle: isKo ? "3분 이상 자리 비움 시 자동 일시정지" : "Auto-pauses when idle",
                            isOn: Binding(get: { settings.eyeBreak.enabled }, set: { v in update { $0.eyeBreak.enabled = v } })
                        )
                        HStack(spacing: 8) {
                            Action("sparkles", isKo ? "지금 눈 휴식 화면 열기" : "Open Eye Break Screen", kind: .primary, expand: true) {
                                WellnessStudioBroker.shared.triggerEyeBreakOverlayNow()
                            }
                            Action("clock.arrow.circlepath", isKo ? "+5분 연기" : "Snooze 5m", kind: .soft, expand: true) {
                                update { $0.eyeBreak.snooze(minutes: 5) }
                                appState.showToast(isKo ? "눈 휴식을 5분 연기했습니다" : "Snoozed 5 min")
                            }
                            Action("checkmark.circle", isKo ? "휴식 완료 기록" : "Record Break", kind: .soft, expand: true) {
                                update {
                                    $0.eyeBreak.completedBreaksToday += 1
                                    $0.eyeBreak.elapsedWorkSeconds = 0
                                }
                                appState.showToast(isKo ? "눈 휴식 1회 기록 완료" : "Break recorded")
                            }
                        }
                    }
                }

                // 3. Klack 기계식 타건음 DSP 스튜디오
                FlagshipSectionCard(
                    title: isKo ? "온디바이스 기계식 타건음 DSP (Klack 대체)" : "Mechanical Key Sound DSP",
                    icon: "waveform.path",
                    tint: FlagshipPalette.amber
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        FlagshipToggleRow(
                            icon: "keyboard.fill",
                            title: isKo ? "기계식 타건음 활성화 (외부 음원 0 MB)" : "Enable Mechanical Sound",
                            subtitle: isKo ? "실시간 PCM 합성 · 비밀번호 입력 시 자동 음소거" : "Real-time PCM synth · Muted in passwords",
                            isOn: Binding(get: { settings.keySoundEnabled }, set: { v in update { $0.keySoundEnabled = v } })
                        )

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(MechanicalSwitchProfile.allCases) { profile in
                                let active = settings.keySoundProfile == profile
                                Button {
                                    update { $0.keySoundProfile = profile }
                                    WellnessStudioBroker.shared.playPreviewClick(profile: profile)
                                } label: {
                                    HStack {
                                        Text(profile.titleKo)
                                            .font(M.Fonts.label)
                                            .fontWeight(.semibold)
                                            .lineLimit(1)
                                        Spacer()
                                        Glyph("speaker.wave.2.fill", 11)
                                    }
                                    .foregroundStyle(active ? .white : M.ink)
                                    .padding(.horizontal, 12)
                                    .frame(height: 36)
                                    .background(active ? M.primaryFill : M.over, in: M.shape(10))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack {
                            Text(isKo ? "타건음 음량" : "Volume").font(M.Fonts.label).foregroundStyle(M.ink)
                            Spacer()
                            Text("\(Int((settings.keySoundVolume * 100).rounded()))%").font(M.Fonts.metric).foregroundStyle(M.accent)
                        }
                        Slider(value: Binding(get: { settings.keySoundVolume }, set: { v in update { $0.keySoundVolume = v } }), in: 0.1...1.0, step: 0.05)
                            .tint(M.accent)
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            settings = WellnessStudioBroker.shared.currentSettings()
            cameras = WellnessStudioBroker.shared.availableCameraDevices()
            if selectedCameraID.isEmpty, let first = cameras.first {
                selectedCameraID = first.id
            }
            WellnessStudioBroker.shared.onEyeBreakStateChanged = { eb, _ in
                DispatchQueue.main.async {
                    settings.eyeBreak = eb
                }
            }
        }
        .onDisappear {
            mirrorActive = false
            WellnessStudioBroker.shared.stopCameraSession()
        }
    }

    private func update(_ mutate: (inout WellnessSettings) -> Void) {
        WellnessStudioBroker.shared.updateSettings(mutate)
        settings = WellnessStudioBroker.shared.currentSettings()
    }

    private func formatMMSS(_ seconds: Int) -> String {
        let m = max(0, seconds) / 60
        let s = max(0, seconds) % 60
        return String(format: "%02d:%02d", m, s)
    }
}

struct WellnessPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var settings = WellnessStudioBroker.shared.currentSettings()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("camera.viewfinder", 15).foregroundStyle(M.accent)
                Text(isKo ? "미러 · 눈 휴식 · 타건음" : "Wellness Studio").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            FlagshipToggleRow(
                icon: "waveform",
                title: isKo ? "기계식 타건음" : "Key Sounds",
                subtitle: settings.keySoundProfile.titleKo,
                isOn: Binding(
                    get: { settings.keySoundEnabled },
                    set: { v in WellnessStudioBroker.shared.updateSettings { $0.keySoundEnabled = v }; settings = WellnessStudioBroker.shared.currentSettings() }
                )
            )
            HStack(spacing: 8) {
                Action("speaker.wave.2.fill", isKo ? "타건음 시음" : "Test Sound", kind: .soft, expand: true) {
                    WellnessStudioBroker.shared.playPreviewClick()
                }
                Action("eye", isKo ? "눈 휴식" : "Eye Break", kind: .primary, expand: true) {
                    WellnessStudioBroker.shared.triggerEyeBreakOverlayNow()
                }
            }
        }
        .padding(14)
        .onAppear { settings = WellnessStudioBroker.shared.currentSettings() }
    }
}
