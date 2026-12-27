import CoreGraphics
import ModivBrokers
import ModivCore
import SwiftUI

/// #6 디스플레이 프로 공식 네이티브 플래그십 모듈 계약 구현.
@MainActor
public struct DisplayFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.displayID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(DisplayStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(DisplayPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let mainB = Int((DisplayBroker.shared.brightness(for: CGMainDisplayID()) * 100).rounded())
        let count = DisplayBroker.shared.listDisplays().count
        if count > 1 {
            return "\(count) Disp · \(mainB)%"
        }
        return "Disp \(mainB)%"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        DisplayBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        DisplayDDCAdapter.shared.refreshAVServices()
        // 백그라운드에서 외장 모니터 실제 하드웨어 밝기·명암·음량·입력소스를 즉시 읽어 동기화
        DisplayBroker.shared.probeAllExternalDisplaysAsync(includeFineTuning: false)
        // 전원 재투입·절전 복귀 시 DDC 밝기 자동 복원 엔진 시작/핫리로드 (코어 데몬 24/7 무중단 동작)
        let restoreConfig = Self.loadAutoRestoreConfig(from: host.vault)
        let vaultRef = host.vault
        DisplayBrightnessRestoreEngine.shared.start(
            config: restoreConfig,
            onPersist: { updated in
                Self.saveAutoRestoreConfig(updated, to: vaultRef)
            }
        )
        // 설치 즉시 앱에 안 들어가도 외장 모니터 밝기/볼륨 키 라우팅 자동 활성화 (명시적으로 끈 경우만 제외)
        let keyRouting = (try? host.vault.getKV(pluginID: Self.pluginID, key: "keyboard_routing_enabled")) != "false"
        let syncB = (try? host.vault.getKV(pluginID: Self.pluginID, key: "sync_brightness")) == "true"
        let ddcAudio = (try? host.vault.getKV(pluginID: Self.pluginID, key: "route_ddc_audio_keys")) != "false"
        if keyRouting {
            DisplayBroker.shared.enableMediaKeyRouting(
                owner: Self.pluginID,
                syncBrightness: syncB,
                routeDDCAudioKeys: ddcAudio
            )
        }
    }

    public func suspend() {
        DisplayBrightnessRestoreEngine.shared.stop()
        DisplayBroker.shared.disableMediaKeyRouting()
        DisplayBroker.shared.stopReconfigurationObserver()
    }

    nonisolated static func loadAutoRestoreConfig(from vault: VaultStorage) -> DisplayAutoRestoreConfig {
        guard let raw = try? vault.getKV(pluginID: FlagshipCatalog.displayID, key: "auto_restore_targets_json"),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(DisplayAutoRestoreConfig.self, from: data) else {
            return .defaultConfig
        }
        return decoded
    }

    nonisolated static func saveAutoRestoreConfig(_ config: DisplayAutoRestoreConfig, to vault: VaultStorage) {
        guard let data = try? JSONEncoder().encode(config),
              let str = String(data: data, encoding: .utf8) else { return }
        try? vault.setKV(pluginID: FlagshipCatalog.displayID, key: "auto_restore_targets_json", value: str)
    }

    public func teardown() {
        suspend()
        DisplayBroker.shared.destroyAllVirtualDisplays()
        DisplayDDCAdapter.shared.resetAllSoftwareGamma()
    }
}

private enum DisplayStudioTab: String, CaseIterable, Hashable {
    case controls
    case colorAndPro
    case resolution
    case virtualAndProfiles

    func label(isKo: Bool) -> String {
        switch self {
        case .controls: return isKo ? "DDC 밝기 · 입력" : "DDC & Inputs"
        case .colorAndPro: return isKo ? "화질 · DDC Pro" : "Color & Pro"
        case .resolution: return isKo ? "해상도 · 회전" : "Scale & Rotate"
        case .virtualAndProfiles: return isKo ? "가상화면 · 프로필" : "Virtual & Profiles"
        }
    }
}

struct DisplayStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: DisplayStudioTab = .controls
    @State private var nodes: [DisplayTopologyNode] = []
    @State private var selectedDisplayID: CGDirectDisplayID = CGMainDisplayID()
    @State private var modes: [DisplayModeOption] = []
    @State private var hiDPIOnlyFilter: Bool = false

    @State private var brightnessValue: Double = 90
    @State private var contrastValue: Double = 75
    @State private var speakerVolumeValue: Double = 50
    @State private var isAudioMuted: Bool = false
    @State private var allowUltraLowDimming: Bool = true

    @State private var redGain: Double = 100
    @State private var greenGain: Double = 100
    @State private var blueGain: Double = 100
    @State private var sharpnessValue: Double = 50
    @State private var sharpnessMax: Int = 100
    @State private var activeColorPreset: UInt16?
    @State private var currentSnapshot: DDCHardwareSnapshot?
    @State private var isProbingHardware: Bool = false
    @State private var probeGeneration: Int = 0
    @State private var isSyncingFromHardware: Bool = false

    @State private var colorProfiles: [ColorSyncProfileInfo] = []
    @State private var currentProfileURL: URL?
    @State private var currentProfileName: String = "Default"

    @State private var keyboardRoutingEnabled: Bool = false
    @State private var syncBrightness: Bool = false
    @State private var routeDDCAudioKeys: Bool = false
    @State private var autoRestoreProfile: Bool = true
    @State private var inputMonitoringGranted: Bool = PermissionCenter.shared.isGranted(.inputMonitoring)

    @State private var profiles: [DisplayEnvironmentProfile] = []
    @State private var newProfileName: String = ""
    @State private var virtualDisplays: [VirtualDisplayRecord] = []
    @State private var virtualDisplaySupported: Bool = DisplayBroker.shared.isVirtualDisplaySupported()
    @State private var autoRestoreConfig: DisplayAutoRestoreConfig = .defaultConfig
    @State private var isRestoringNow: Bool = false
    @State private var restoreNotificationToken: NSObjectProtocol?

    @State private var pendingBrightnessWork: DispatchWorkItem?
    @State private var pendingContrastWork: DispatchWorkItem?
    @State private var pendingVolumeWork: DispatchWorkItem?
    @State private var pendingRGBWork: DispatchWorkItem?
    @State private var pendingSharpnessWork: DispatchWorkItem?

    private var isKo: Bool { appState.lang == .ko }
    private let pluginID = FlagshipCatalog.displayID

    private var selectedNode: DisplayTopologyNode? {
        nodes.first(where: { $0.id == selectedDisplayID }) ?? nodes.first
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if keyboardRoutingEnabled && !inputMonitoringGranted {
                    FlagshipPermissionBanner(kind: .inputMonitoring, lang: appState.lang) {
                        inputMonitoringGranted = PermissionCenter.shared.isGranted(.inputMonitoring)
                    }
                }

                topologyVisualCard

                HStack(spacing: 10) {
                    FlagshipTabBar(items: DisplayStudioTab.allCases, selection: $tab) { item in
                        item.label(isKo: isKo)
                    }
                    Spacer(minLength: 6)
                    StatusPill(
                        label: isKo ? "\(nodes.count)대 연결" : "\(nodes.count) Active",
                        icon: "display.2",
                        tone: .accent
                    )
                    Tool("arrow.clockwise", isKo ? "하드웨어 DDC 새로고침" : "Refresh & Sync DDC", side: 30) {
                        DisplayDDCAdapter.shared.refreshAVServices()
                        refreshDisplays()
                        probeAllExternalDisplays(includeFineTuning: true)
                    }
                }

                switch tab {
                case .controls:
                    ddcControlsTab
                case .colorAndPro:
                    colorAndProTab
                case .resolution:
                    hiDPIResolutionTab
                case .virtualAndProfiles:
                    virtualAndProfilesTab
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            loadPersistedState()
            colorProfiles = DisplayBroker.shared.listColorProfiles()
            refreshDisplays()
            probeAllExternalDisplays(includeFineTuning: true)
            DisplayBroker.shared.startReconfigurationObserver { updated in
                DispatchQueue.main.async {
                    nodes = updated
                    if autoRestoreProfile {
                        let sig = DisplayBroker.shared.topologySignature()
                        if let match = profiles.first(where: { $0.topologySignature == sig }) {
                            _ = DisplayBroker.shared.applyProfile(match)
                        }
                    }
                    syncSlidersWithSelected()
                    probeAllExternalDisplays(includeFineTuning: false)
                }
            }
            if restoreNotificationToken == nil {
                restoreNotificationToken = DistributedNotificationCenter.default().addObserver(
                    forName: DisplayBrightnessRestoreEngine.restoredDistributedNotification,
                    object: nil,
                    queue: .main
                ) { _ in
                    Task { @MainActor in
                        autoRestoreConfig = DisplayFlagshipModule.loadAutoRestoreConfig(from: host.vault)
                        if let sel = selectedNode, !sel.isBuiltIn {
                            probeSingleDisplay(sel.id, includeFineTuning: false)
                        }
                    }
                }
            }
        }
        .onDisappear {
            if let token = restoreNotificationToken {
                DistributedNotificationCenter.default().removeObserver(token)
                restoreNotificationToken = nil
            }
        }
    }

    // MARK: - Multi-Monitor Visual Topology Card

    private var topologyVisualCard: some View {
        FlagshipSectionCard(
            title: isKo ? "멀티모니터 비주얼 토폴로지" : "Multi-Monitor Visual Topology",
            icon: "rectangle.3.group",
            tint: FlagshipPalette.cyan,
            padding: 14,
            radius: 16,
            headerTrailing: {
                ZStack(alignment: .trailing) {
                    if isProbingHardware {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.72)
                                .frame(width: 12, height: 12)
                            Text(isKo ? "실측 DDC 읽는 중" : "Reading DDC")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(M.accent)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(M.accent.opacity(0.14), in: Capsule())
                    } else if let sel = selectedNode, sel.hardwareSynced && !sel.isBuiltIn {
                        StatusPill(label: isKo ? "실측 DDC 동기화됨" : "HW DDC Synced", icon: "checkmark.seal.fill", tone: .ok)
                            .frame(height: 24)
                    } else {
                        Color.clear.frame(width: 1, height: 24)
                    }
                }
                .frame(height: 24, alignment: .trailing)
                .transaction { $0.animation = nil }
            }
        ) {
            if nodes.isEmpty {
                FlagshipEmptyState(
                    icon: "display",
                    title: isKo ? "활성 디스플레이를 찾을 수 없습니다" : "No Active Displays Detected",
                    subtitle: isKo ? "디스플레이 목록을 새로고침해 주십시오." : "Refresh to detect attached displays."
                )
            } else {
                GeometryReader { geo in
                    let layoutRects = normalizedTopologyRects(for: nodes, in: geo.size)
                    ZStack(alignment: .topLeading) {
                        M.shape(14).fill(M.over)

                        ForEach(nodes) { node in
                            if let rect = layoutRects[node.id] {
                                let isSelected = node.id == selectedNode?.id
                                Button {
                                    selectedDisplayID = node.id
                                    syncSlidersWithSelected()
                                    if !node.isBuiltIn && node.supportsDDC {
                                        probeSingleDisplay(node.id, includeFineTuning: true)
                                    }
                                } label: {
                                    VStack(spacing: 3) {
                                        HStack(spacing: 4) {
                                            if node.isMain {
                                                Glyph("star.fill", 9.5)
                                                    .foregroundStyle(isSelected ? Color.white : FlagshipPalette.amber)
                                            }
                                            Text(node.name)
                                                .font(M.Fonts.small)
                                                .foregroundStyle(isSelected ? Color.white : M.ink)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                            if node.isProtected {
                                                Glyph("lock.shield.fill", 9)
                                                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : FlagshipPalette.indigo)
                                            }
                                        }
                                        Text(verbatim: "\(node.width)×\(node.height) · \(Int(node.refreshRate.rounded()))Hz")
                                            .font(M.Fonts.mono(9.5))
                                            .foregroundStyle(isSelected ? Color.white.opacity(0.88) : M.sub)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.82)
                                        HStack(spacing: 5) {
                                            Text("\(Int((node.brightness * 100).rounded()))%")
                                                .font(M.Fonts.mono(9.5))
                                                .fontWeight(.semibold)
                                                .foregroundStyle(isSelected ? Color.white : FlagshipPalette.cyan)
                                            if node.isHiDPI {
                                                Text("HiDPI")
                                                    .font(M.Fonts.caption)
                                                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : M.ok)
                                            }
                                            if node.isHDREnabled {
                                                Text("HDR")
                                                    .font(M.Fonts.caption)
                                                    .foregroundStyle(isSelected ? Color.white : FlagshipPalette.amber)
                                            }
                                            if node.isMirrored {
                                                Text(isKo ? "미러" : "Mirror")
                                                    .font(M.Fonts.caption)
                                                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : FlagshipPalette.indigo)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(width: rect.width, height: rect.height)
                                    .background(
                                        M.shape(12)
                                            .fill(isSelected ? M.primaryFill : M.card)
                                            .shadow(color: Color.black.opacity(isSelected ? 0.22 : 0.08), radius: isSelected ? 8 : 4, y: 2)
                                    )
                                }
                                .buttonStyle(.plain)
                                .offset(x: rect.minX, y: rect.minY)
                            }
                        }
                    }
                }
                .frame(height: 184)

                if let sel = selectedNode {
                    HStack(spacing: 8) {
                        StatusPill(label: sel.name, icon: sel.isBuiltIn ? "laptopcomputer" : "display", tone: .accent)
                        StatusPill(
                            label: methodBadgeLabel(sel.controlMethod),
                            icon: "bolt.horizontal.fill",
                            tone: sel.controlMethod == .ddcHardware || sel.controlMethod == .displayServices ? .ok : .warn
                        )
                        if sel.isHiDPI {
                            StatusPill(label: "HiDPI \(sel.pixelWidth)×\(sel.pixelHeight)", tone: .neutral)
                        }
                        if sel.rotationDegrees != 0 {
                            StatusPill(label: "\(sel.rotationDegrees)°", icon: "rotate.right", tone: .neutral)
                        }
                        Spacer()
                        Text(verbatim: "ID \(sel.id)")
                            .font(M.Fonts.metric)
                            .foregroundStyle(M.sub)
                    }
                    .frame(height: 26)
                }
            }
        }
    }

    // MARK: - Tab 1: Quick Actions + DDC Brightness / Contrast / Volume / Input Source

    private var ddcControlsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let sel = selectedNode {
                FlagshipSectionCard(
                    title: isKo ? "\(sel.name) 빠른 제어" : "\(sel.name) Quick Actions",
                    icon: "bolt.fill",
                    tint: FlagshipPalette.primary
                ) {
                    DisplayQuickActionsBar(
                        node: sel,
                        snapshot: currentSnapshot,
                        isMuted: isAudioMuted,
                        isProbing: isProbingHardware,
                        isKo: isKo,
                        onSetMain: {
                            let ok = DisplayBroker.shared.setAsMainDisplay(sel.id)
                            refreshDisplays()
                            appState.showToast(
                                ok
                                    ? (isKo ? "\(sel.name)을(를) 주 디스플레이로 지정했습니다." : "Set \(sel.name) as Main Display.")
                                    : (isKo ? "주 디스플레이 전환에 실패했습니다." : "Could not set Main Display.")
                            )
                        },
                        onToggleHDR: { enable in
                            let ok = DisplayBroker.shared.setHDREnabled(enable, for: sel.id)
                            refreshDisplays()
                            appState.showToast(
                                ok
                                    ? (isKo ? "\(sel.name) HDR \(enable ? "켬" : "끔")" : "\(sel.name) HDR \(enable ? "enabled" : "disabled")")
                                    : (isKo ? "HDR 모드를 변경할 수 없습니다." : "Could not toggle HDR mode.")
                            )
                        },
                        onToggleMute: { muted in
                            isAudioMuted = muted
                            DispatchQueue.global(qos: .userInitiated).async {
                                _ = DisplayBroker.shared.setAudioMute(muted, for: sel.id)
                            }
                            appState.showToast(isKo ? "\(sel.name) 스피커 \(muted ? "음소거" : "음소거 해제")" : "\(sel.name) \(muted ? "Muted" : "Unmuted")")
                        },
                        onStandby: {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let ok = DisplayBroker.shared.setMonitorStandby(true, for: sel.id)
                                DispatchQueue.main.async {
                                    appState.showToast(
                                        ok
                                            ? (isKo ? "\(sel.name)에 대기 모드(VCP 0xD6) 신호를 전송했습니다." : "Sent Standby signal (VCP 0xD6) to \(sel.name).")
                                            : (isKo ? "대기 모드 신호 전송에 실패했습니다." : "Failed sending standby signal.")
                                    )
                                }
                            }
                        },
                        onToggleProtection: { enable in
                            DisplayBroker.shared.setProtectionLock(enable, for: sel.id)
                            refreshDisplays()
                            appState.showToast(
                                enable
                                    ? (isKo ? "\(sel.name) 설정 보호 잠금 활성화됨 (재연결 시 자동 복원)" : "Settings Protection enabled for \(sel.name).")
                                    : (isKo ? "\(sel.name) 설정 보호 해제됨" : "Settings Protection disabled for \(sel.name).")
                            )
                        },
                        onResyncHardware: {
                            probeSingleDisplay(sel.id, includeFineTuning: true)
                        }
                    )
                }

                FlagshipSectionCard(
                    title: isKo ? "\(sel.name) 하드웨어 · 감마 제어" : "\(sel.name) Brightness & DDC Control",
                    icon: "sun.max.fill",
                    tint: FlagshipPalette.amber
                ) {
                    FlagshipSliderRow(
                        icon: "sun.max.fill",
                        tint: FlagshipPalette.amber,
                        title: isKo ? "밝기 (VCP 0x10 · 실측 동기화)" : "Brightness (VCP 0x10 · HW Synced)",
                        valueLabel: "\(Int(brightnessValue.rounded()))%",
                        value: $brightnessValue,
                        range: (allowUltraLowDimming ? 5 : 0)...100,
                        step: 1
                    )
                    .onChange(of: brightnessValue) { _, next in
                        guard !isSyncingFromHardware else { return }
                        let scalar = Float(next / 100.0)
                        let pct = Int(next.rounded())
                        updateLocalBrightness(for: sel.id, level: scalar)
                        scheduleCoalescedDDCWrite(&pendingBrightnessWork) {
                            _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: sel.id, allowUltraLow: allowUltraLowDimming)
                            if !sel.isBuiltIn {
                                DisplayBrightnessRestoreEngine.shared.recordUserBrightness(
                                    pct,
                                    for: sel.id,
                                    displayName: sel.name,
                                    isBuiltIn: false
                                )
                                DispatchQueue.main.async {
                                    syncAndPersistAutoRestoreConfig()
                                }
                            }
                            if syncBrightness {
                                for other in nodes where other.id != sel.id {
                                    _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: other.id, allowUltraLow: allowUltraLowDimming)
                                    if !other.isBuiltIn {
                                        DisplayBrightnessRestoreEngine.shared.recordUserBrightness(
                                            pct,
                                            for: other.id,
                                            displayName: other.name,
                                            isBuiltIn: false
                                        )
                                    }
                                }
                                DispatchQueue.main.async {
                                    syncAndPersistAutoRestoreConfig()
                                }
                            }
                        }
                    }

                    FlagshipToggleRow(
                        icon: "moon.stars.fill",
                        tint: FlagshipPalette.indigo,
                        title: isKo ? "야간 초저휘도 소프트웨어 디밍 (5%~12%)" : "Night Ultra-Low Software Dimming (5%~12%)",
                        subtitle: isKo
                            ? "하드웨어 최저 이하에서 부드러운 감마 디밍을 병행합니다."
                            : "Combines hardware minimum with smooth gamma dimming.",
                        isOn: $allowUltraLowDimming
                    ) { next in
                        try? host.vault.setKV(pluginID: pluginID, key: "allow_ultra_low", value: next ? "true" : "false")
                        if !next && brightnessValue < 12 {
                            DisplayDDCAdapter.shared.resetSoftwareGamma(for: sel.id)
                        }
                    }

                    if !sel.isBuiltIn {
                        FlagshipSliderRow(
                            icon: "circle.lefthalf.filled",
                            tint: FlagshipPalette.cyan,
                            title: isKo ? "명암 (DDC VCP 0x12)" : "Contrast (DDC VCP 0x12)",
                            valueLabel: "\(Int(contrastValue.rounded()))%",
                            value: $contrastValue,
                            range: 0...100,
                            step: 1
                        )
                        .onChange(of: contrastValue) { _, next in
                            guard !isSyncingFromHardware else { return }
                            let pct = Int(next.rounded())
                            scheduleCoalescedDDCWrite(&pendingContrastWork) {
                                _ = DisplayBroker.shared.setContrast(pct, for: sel.id)
                                DisplayBrightnessRestoreEngine.shared.recordUserPictureSettings(
                                    for: sel.id,
                                    displayName: sel.name,
                                    contrast: pct
                                )
                                DispatchQueue.main.async {
                                    syncAndPersistAutoRestoreConfig()
                                }
                            }
                        }

                        FlagshipSliderRow(
                            icon: "speaker.wave.2.fill",
                            tint: FlagshipPalette.primary,
                            title: isKo ? "모니터 내장 스피커 음량 (DDC VCP 0x62)" : "Monitor Speaker Volume (DDC VCP 0x62)",
                            valueLabel: "\(Int(speakerVolumeValue.rounded()))%",
                            value: $speakerVolumeValue,
                            range: 0...100,
                            step: 1
                        )
                        .onChange(of: speakerVolumeValue) { _, next in
                            guard !isSyncingFromHardware else { return }
                            let pct = Int(next.rounded())
                            scheduleCoalescedDDCWrite(&pendingVolumeWork) {
                                _ = DisplayBroker.shared.setSpeakerVolume(pct, for: sel.id)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Action("arrow.counterclockwise", isKo ? "감마 초기화" : "Reset Gamma", kind: .soft) {
                            DisplayDDCAdapter.shared.resetSoftwareGamma(for: sel.id)
                            refreshDisplays()
                            appState.showToast(isKo ? "디스플레이 감마 테이블을 복원했습니다." : "Reset display gamma table.")
                        }
                        Spacer()
                        StatusPill(
                            label: sel.supportsDDC
                                ? (isKo ? "IOAVService DDC 실측 연결됨" : "IOAVService DDC Connected")
                                : (sel.isBuiltIn ? (isKo ? "내장 DisplayServices 활성" : "Native DisplayServices") : (isKo ? "감마 소프트웨어 폴백" : "Software Gamma Fallback")),
                            tone: sel.supportsDDC || sel.isBuiltIn ? .ok : .warn
                        )
                    }
                }

                if !sel.isBuiltIn {
                    let displayKey = DisplayBrightnessRestoreEngine.persistentKey(for: sel.id, name: sel.name)
                    let currentTarget = DisplayRestoreDecisionEngine.matchTarget(
                        forKey: displayKey,
                        name: sel.name,
                        in: autoRestoreConfig.targets
                    )
                    DisplayAutoRestoreCard(
                        selected: sel,
                        config: autoRestoreConfig,
                        target: currentTarget,
                        currentSliderBrightness: Int(brightnessValue.rounded()),
                        isRestoring: isRestoringNow,
                        isKo: isKo,
                        onToggleDisplayRestore: { enable in
                            updateAutoRestoreConfig { cfg in
                                if enable {
                                    cfg.globalEnabled = true
                                }
                                if var existing = DisplayRestoreDecisionEngine.matchTarget(
                                    forKey: displayKey,
                                    name: sel.name,
                                    in: cfg.targets
                                ) {
                                    existing.enabled = enable
                                    cfg.targets[existing.displayKey] = existing
                                } else if enable {
                                    cfg.targets[displayKey] = DisplayAutoRestoreTarget(
                                        displayKey: displayKey,
                                        displayName: sel.name,
                                        enabled: true,
                                        targetBrightness: Int(brightnessValue.rounded()),
                                        restorePictureSettings: false,
                                        targetContrast: Int(contrastValue.rounded()),
                                        targetColorPreset: activeColorPreset,
                                        targetRedGain: Int(redGain.rounded()),
                                        targetGreenGain: Int(greenGain.rounded()),
                                        targetBlueGain: Int(blueGain.rounded())
                                    )
                                }
                            }
                            appState.showToast(
                                enable
                                    ? (isKo ? "\(sel.name) 전원·절전 복귀 시 밝기 자동 복원 켜짐 (목표 \(Int(brightnessValue.rounded()))%)" : "Auto-restore enabled for \(sel.name) (\(Int(brightnessValue.rounded()))%)")
                                    : (isKo ? "\(sel.name) 밝기 자동 복원 꺼짐" : "Auto-restore disabled for \(sel.name)")
                            )
                        },
                        onToggleWatchdog: { enable in
                            updateAutoRestoreConfig { cfg in
                                cfg.watchdogEnabled = enable
                            }
                        },
                        onTogglePictureRestore: { enable in
                            updateAutoRestoreConfig { cfg in
                                if var existing = DisplayRestoreDecisionEngine.matchTarget(
                                    forKey: displayKey,
                                    name: sel.name,
                                    in: cfg.targets
                                ) {
                                    existing.restorePictureSettings = enable
                                    if enable {
                                        existing.targetContrast = Int(contrastValue.rounded())
                                        existing.targetColorPreset = activeColorPreset
                                        existing.targetRedGain = Int(redGain.rounded())
                                        existing.targetGreenGain = Int(greenGain.rounded())
                                        existing.targetBlueGain = Int(blueGain.rounded())
                                    }
                                    cfg.targets[existing.displayKey] = existing
                                }
                            }
                        },
                        onSaveCurrentAsTarget: {
                            let pct = Int(brightnessValue.rounded())
                            updateAutoRestoreConfig { cfg in
                                cfg.globalEnabled = true
                                let prev = DisplayRestoreDecisionEngine.matchTarget(
                                    forKey: displayKey,
                                    name: sel.name,
                                    in: cfg.targets
                                )
                                cfg.targets[displayKey] = DisplayAutoRestoreTarget(
                                    displayKey: displayKey,
                                    displayName: sel.name,
                                    enabled: true,
                                    targetBrightness: pct,
                                    restorePictureSettings: prev?.restorePictureSettings ?? false,
                                    targetContrast: Int(contrastValue.rounded()),
                                    targetColorPreset: activeColorPreset,
                                    targetRedGain: Int(redGain.rounded()),
                                    targetGreenGain: Int(greenGain.rounded()),
                                    targetBlueGain: Int(blueGain.rounded()),
                                    lastRestoredAtEpoch: prev?.lastRestoredAtEpoch,
                                    lastObservedBeforeRestore: prev?.lastObservedBeforeRestore,
                                    lastRestoredValue: prev?.lastRestoredValue,
                                    lastRestoreReason: prev?.lastRestoreReason
                                )
                            }
                            appState.showToast(
                                isKo ? "\(sel.name) 복원 목표를 \(pct)%로 저장했습니다." : "Saved \(pct)% as restore target for \(sel.name)."
                            )
                        },
                        onRestoreNow: {
                            isRestoringNow = true
                            DisplayBrightnessRestoreEngine.shared.restoreNow(
                                displayID: sel.id,
                                reason: "manual",
                                forceWrite: true
                            ) { outcomes in
                                DispatchQueue.main.async {
                                    isRestoringNow = false
                                    autoRestoreConfig = DisplayFlagshipModule.loadAutoRestoreConfig(from: host.vault)
                                    if let first = outcomes.first {
                                        if first.restored {
                                            let beforeStr = first.observedBefore.map { "\($0)%" } ?? "?"
                                            let afterStr = "\(first.verifiedAfter ?? first.targetBrightness)%"
                                            appState.showToast(
                                                isKo
                                                    ? "\(first.displayName): \(beforeStr) → \(afterStr) 실측 복원 검증 완료"
                                                    : "\(first.displayName): Verified restore \(beforeStr) → \(afterStr)"
                                            )
                                            probeSingleDisplay(sel.id, includeFineTuning: false)
                                        } else {
                                            appState.showToast(
                                                isKo
                                                    ? "\(first.displayName) DDC 응답 대기 중이거나 복원에 실패했습니다."
                                                    : "Could not verify DDC restore for \(first.displayName)."
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    )

                    FlagshipSectionCard(
                        title: isKo ? "원클릭 입력 소스 전환 (DDC VCP 0x60 · KVM 대체)" : "One-Click Input Source Switch (DDC VCP 0x60)",
                        icon: "cable.connector",
                        tint: FlagshipPalette.primary
                    ) {
                        FlowChipLayout(spacing: 8, rowSpacing: 8) {
                            ForEach(DisplayInputSource.allCases) { source in
                                let isCurrent = sel.activeInput == source
                                Action(source.iconSymbol, source.shortLabel, kind: isCurrent ? .primary : .soft) {
                                    DispatchQueue.global(qos: .userInitiated).async {
                                        let res = DisplayBroker.shared.switchInputSource(source, for: sel.id)
                                        DispatchQueue.main.async {
                                            refreshDisplays()
                                            appState.showToast(
                                                res.isHardware
                                                    ? (isKo ? "\(sel.name) 입력을 \(source.shortLabel)(으)로 전환했습니다." : "Switched \(sel.name) to \(source.shortLabel).")
                                                    : (isKo ? "\(source.shortLabel) 명령 전송됨" : "Sent \(source.shortLabel) VCP 0x60.")
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: Color, ICC Profiles, Factory Reset & VCP Pro Console

    @ViewBuilder
    private var colorAndProTab: some View {
        if let sel = selectedNode {
            DisplayColorAndDDCProTab(
                selected: sel,
                snapshot: currentSnapshot,
                isKo: isKo,
                redGain: $redGain,
                greenGain: $greenGain,
                blueGain: $blueGain,
                sharpnessValue: $sharpnessValue,
                sharpnessMax: $sharpnessMax,
                activeColorPreset: $activeColorPreset,
                colorProfiles: colorProfiles,
                currentProfileURL: currentProfileURL,
                currentProfileName: currentProfileName,
                onRGBChange: {
                    guard !isSyncingFromHardware else { return }
                    let r = Int(redGain.rounded())
                    let g = Int(greenGain.rounded())
                    let b = Int(blueGain.rounded())
                    scheduleCoalescedDDCWrite(&pendingRGBWork) {
                        _ = DisplayBroker.shared.setRGBGain(r: r, g: g, b: b, for: sel.id)
                        DisplayBrightnessRestoreEngine.shared.recordUserPictureSettings(
                            for: sel.id,
                            displayName: sel.name,
                            rgb: (r, g, b)
                        )
                        DispatchQueue.main.async {
                            syncAndPersistAutoRestoreConfig()
                        }
                    }
                },
                onSharpnessChange: { val in
                    guard !isSyncingFromHardware else { return }
                    scheduleCoalescedDDCWrite(&pendingSharpnessWork) {
                        _ = DisplayBroker.shared.setSharpness(val, for: sel.id)
                    }
                },
                onSelectColorPreset: { preset in
                    activeColorPreset = preset.rawValue
                    DispatchQueue.global(qos: .userInitiated).async {
                        let ok = DisplayBroker.shared.setColorPreset(preset, for: sel.id)
                        if ok {
                            DisplayBrightnessRestoreEngine.shared.recordUserPictureSettings(
                                for: sel.id,
                                displayName: sel.name,
                                colorPreset: preset.rawValue
                            )
                        }
                        DispatchQueue.main.async {
                            if ok { syncAndPersistAutoRestoreConfig() }
                            appState.showToast(
                                ok
                                    ? (isKo ? "색온도를 \(preset.label)(으)로 전환했습니다." : "Switched color preset to \(preset.label).")
                                    : (isKo ? "이 모니터에서 \(preset.label) 프리셋이 적용되지 않았습니다." : "Preset \(preset.label) not accepted.")
                            )
                        }
                    }
                },
                onSelectColorProfile: { url in
                    let ok = DisplayBroker.shared.applyColorProfile(url: url, for: sel.id)
                    currentProfileURL = DisplayBroker.shared.currentColorProfileURL(for: sel.id)
                    currentProfileName = DisplayBroker.shared.currentColorProfileName(for: sel.id)
                    appState.showToast(
                        ok
                            ? (isKo ? "색 프로필 '\(currentProfileName)' 적용됨" : "Applied color profile '\(currentProfileName)'.")
                            : (isKo ? "색 프로필 적용에 실패했습니다." : "Could not apply color profile.")
                    )
                },
                onFactoryReset: { kind in
                    DispatchQueue.global(qos: .userInitiated).async {
                        let ok = DisplayBroker.shared.factoryReset(kind: kind, for: sel.id)
                        if ok {
                            usleep(600_000)
                        }
                        DispatchQueue.main.async {
                            appState.showToast(
                                ok
                                    ? (isKo ? "\(sel.name): \(kind.labelKo) 완료 — 실측값을 다시 읽습니다." : "\(sel.name): \(kind.labelEn) sent — re-syncing.")
                                    : (isKo ? "초기화 명령 전송에 실패했습니다." : "Failed sending reset command.")
                            )
                            if ok {
                                probeSingleDisplay(sel.id, includeFineTuning: true)
                            }
                        }
                    }
                },
                onResetGamma: {
                    DisplayDDCAdapter.shared.resetSoftwareGamma(for: sel.id)
                    refreshDisplays()
                    appState.showToast(isKo ? "macOS 감마 테이블을 초기화했습니다." : "Reset macOS gamma table.")
                },
                onToast: { msg in
                    appState.showToast(msg)
                }
            )
        }
    }

    // MARK: - Tab 3: Rotation, Mirroring & HiDPI / Refresh Rate Matrix

    private var hiDPIResolutionTab: some View {
        let filteredModes = hiDPIOnlyFilter ? modes.filter(\.isHiDPI) : modes
        let cols = availableWidth < 660
            ? [GridItem(.flexible(minimum: 0), spacing: 8), GridItem(.flexible(minimum: 0), spacing: 8)]
            : Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: 3)

        return VStack(alignment: .leading, spacing: 12) {
            if let sel = selectedNode {
                DisplayRotationAndMirrorSection(
                    selected: sel,
                    allNodes: nodes,
                    isKo: isKo,
                    onRotate: { deg in
                        let ok = DisplayBroker.shared.setRotation(deg, for: sel.id)
                        refreshDisplays()
                        appState.showToast(
                            ok
                                ? (isKo ? "\(sel.name) 화면을 \(deg)°로 회전했습니다." : "Rotated \(sel.name) to \(deg)°.")
                                : (isKo ? "이 디스플레이는 \(deg)° 회전을 지원하지 않습니다." : "Rotation to \(deg)° unsupported.")
                        )
                    },
                    onSetMirror: { masterID in
                        let ok = DisplayBroker.shared.setMirroring(displayID: sel.id, masterID: masterID)
                        refreshDisplays()
                        appState.showToast(
                            ok
                                ? (masterID == nil ? (isKo ? "확장 디스플레이 모드로 전환됨" : "Switched to Extended mode.") : (isKo ? "디스플레이 미러링 활성화됨" : "Mirroring enabled."))
                                : (isKo ? "미러링 구성 변경에 실패했습니다." : "Could not change mirroring.")
                        )
                    }
                )
            }

            FlagshipSectionCard(
                title: isKo ? "HiDPI 스케일링 · 주사율 매트릭스" : "HiDPI Scaling & Refresh Rate Matrix",
                icon: "sparkles.tv",
                tint: FlagshipPalette.cyan,
                headerTrailing: {
                    Button {
                        hiDPIOnlyFilter.toggle()
                    } label: {
                        StatusPill(
                            label: hiDPIOnlyFilter ? (isKo ? "HiDPI만 표시" : "HiDPI Only") : (isKo ? "전체 모드 (\(modes.count))" : "All (\(modes.count))"),
                            tone: hiDPIOnlyFilter ? .accent : .neutral
                        )
                    }
                    .buttonStyle(.plain)
                }
            ) {
                if filteredModes.isEmpty {
                    Text(isKo ? "선택한 디스플레이의 해상도 모드를 불러올 수 없습니다." : "No display modes available.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                } else {
                    LazyVGrid(columns: cols, spacing: 8) {
                        ForEach(filteredModes.prefix(24)) { mode in
                            Button {
                                guard let sel = selectedNode else { return }
                                let ok = DisplayBroker.shared.applyMode(
                                    width: mode.width,
                                    height: mode.height,
                                    isHiDPI: mode.isHiDPI,
                                    refreshRate: mode.refreshRate,
                                    for: sel.id
                                )
                                refreshDisplays()
                                appState.showToast(
                                    ok
                                        ? (isKo ? "해상도 \(mode.label) 적용됨" : "Applied \(mode.label)")
                                        : (isKo ? "해당 해상도 모드를 적용할 수 없습니다." : "Could not apply display mode.")
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(verbatim: "\(mode.width)×\(mode.height)")
                                            .font(M.Fonts.title.monospacedDigit())
                                            .foregroundStyle(mode.isCurrent ? .white : M.ink)
                                        Spacer()
                                        if mode.isHiDPI {
                                            Text("HiDPI")
                                                .font(M.Fonts.caption)
                                                .foregroundStyle(mode.isCurrent ? .white : M.ok)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(mode.isCurrent ? Color.white.opacity(0.20) : M.ok.opacity(0.14), in: Capsule())
                                        }
                                    }
                                    HStack {
                                        Text(verbatim: "\(Int(mode.refreshRate.rounded())) Hz")
                                            .font(M.Fonts.metric)
                                            .foregroundStyle(mode.isCurrent ? .white.opacity(0.88) : M.sub)
                                        Spacer()
                                        Text(verbatim: "\(mode.pixelWidth)×\(mode.pixelHeight)")
                                            .font(M.Fonts.mono(10))
                                            .foregroundStyle(mode.isCurrent ? .white.opacity(0.76) : M.quiet)
                                    }
                                }
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(mode.isCurrent ? M.primaryFill : M.over, in: M.shape(12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: Virtual Display, Keyboard Routing & Environment Profiles

    private var virtualAndProfilesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "키보드 미디어 키(F1/F2) 자동 라우팅" : "Keyboard Media Key (F1/F2) Routing",
                icon: "keyboard",
                tint: FlagshipPalette.primary
            ) {
                FlagshipToggleRow(
                    icon: "sun.max.circle",
                    tint: FlagshipPalette.amber,
                    title: isKo ? "F1/F2 밝기 키 커서 모니터 자동 라우팅" : "Route F1/F2 Brightness Keys to Cursor Display",
                    subtitle: isKo ? "외장 모니터 밝기를 맥북 키보드로 직접 제어합니다." : "Controls external monitors with Apple brightness keys.",
                    isOn: $keyboardRoutingEnabled
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "keyboard_routing_enabled", value: next ? "true" : "false")
                    if next {
                        DisplayBroker.shared.enableMediaKeyRouting(
                            owner: pluginID,
                            syncBrightness: syncBrightness,
                            routeDDCAudioKeys: routeDDCAudioKeys
                        )
                    } else {
                        DisplayBroker.shared.disableMediaKeyRouting()
                    }
                }

                FlagshipToggleRow(
                    icon: "rectangle.2.swap",
                    tint: FlagshipPalette.cyan,
                    title: isKo ? "모든 디스플레이 밝기 동시 동기화" : "Sync Brightness Across All Displays",
                    subtitle: isKo ? "연결된 전체 모니터 밝기를 함께 맞춥니다." : "Keep all display brightness levels synchronized.",
                    isOn: $syncBrightness
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "sync_brightness", value: next ? "true" : "false")
                    DisplayBroker.shared.updateMediaKeyOptions(syncBrightness: next, routeDDCAudioKeys: routeDDCAudioKeys)
                }

                FlagshipToggleRow(
                    icon: "speaker.wave.2",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "F10~F12 음량 키 DDC 스피커 라우팅" : "Route F10-F12 Volume Keys to External DDC",
                    subtitle: isKo ? "커서가 외장 모니터에 있을 때 내장 스피커 음량을 조절합니다." : "Adjusts external display speaker volume under cursor.",
                    isOn: $routeDDCAudioKeys
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "route_ddc_audio_keys", value: next ? "true" : "false")
                    DisplayBroker.shared.updateMediaKeyOptions(syncBrightness: syncBrightness, routeDDCAudioKeys: next)
                }
            }

            FlagshipSectionCard(
                title: isKo ? "가상 디스플레이 (화면 공유용 16:9 / HiDPI)" : "Virtual Display (16:9 Screen Share / HiDPI)",
                icon: "macwindow.badge.plus",
                tint: FlagshipPalette.indigo
            ) {
                FlowChipLayout(spacing: 8, rowSpacing: 8) {
                    ForEach(VirtualDisplayPreset.allCases) { preset in
                        Action("plus.rectangle.on.rectangle", isKo ? preset.labelKo : preset.labelEn, kind: .soft) {
                            let res = DisplayBroker.shared.createVirtualDisplay(preset: preset)
                            virtualDisplays = DisplayBroker.shared.activeVirtualDisplays()
                            refreshDisplays()
                            appState.showToast(res.message)
                        }
                    }
                }

                if !virtualDisplaySupported {
                    StatusPill(
                        label: isKo ? "CGVirtualDisplay 런타임 제한 환경 (안전 폴백)" : "CGVirtualDisplay unavailable (safe fallback).",
                        icon: "info.circle",
                        tone: .warn
                    )
                }

                if !virtualDisplays.isEmpty {
                    ForEach(virtualDisplays) { v in
                        HStack {
                            Glyph("display", 14).foregroundStyle(FlagshipPalette.indigo)
                            Text(v.name).font(M.Fonts.label).foregroundStyle(M.ink)
                            StatusPill(label: "\(v.width)×\(v.height)", tone: .accent)
                            Spacer()
                            Action("xmark", isKo ? "해제" : "Remove", kind: .destructive) {
                                _ = DisplayBroker.shared.destroyVirtualDisplay(id: v.id)
                                virtualDisplays = DisplayBroker.shared.activeVirtualDisplays()
                                refreshDisplays()
                            }
                        }
                        .padding(10)
                        .background(M.over, in: M.shape(11))
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "환경 프로필 (자동 복원)" : "Environment Profiles (Auto-Restore)",
                icon: "square.stack.3d.up.fill",
                tint: FlagshipPalette.secondary
            ) {
                HStack(spacing: 8) {
                    Field(hint: isKo ? "프로필 이름 (예: 사무실 듀얼)" : "Profile name (e.g. Office Dual)", value: $newProfileName, icon: "tag")
                    Primary(title: isKo ? "현재 배치 저장" : "Save Profile", icon: "plus") {
                        let title = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalName = title.isEmpty ? (isKo ? "프로필 \(profiles.count + 1)" : "Profile \(profiles.count + 1)") : title
                        let captured = DisplayBroker.shared.captureCurrentProfile(name: finalName)
                        profiles.insert(captured, at: 0)
                        newProfileName = ""
                        persistProfiles()
                        appState.showToast(isKo ? "프로필 '\(finalName)' 저장됨" : "Saved profile '\(finalName)'.")
                    }
                }

                FlagshipToggleRow(
                    icon: "arrow.triangle.2.circlepath",
                    tint: FlagshipPalette.secondary,
                    title: isKo ? "모니터 변경 시 프로필 자동 복원" : "Auto-Restore Profile on Reconnect",
                    subtitle: isKo ? "연결 토폴로지 변경을 감지해 밝기·해상도·입력을 자동 복원합니다." : "Restores brightness, HiDPI mode, and input automatically.",
                    isOn: $autoRestoreProfile
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "auto_restore_profile", value: next ? "true" : "false")
                }

                if profiles.isEmpty {
                    Text(isKo ? "현재 멀티모니터 구성을 프로필로 저장해 두십시오." : "Save your current monitor setup as a reusable profile.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                } else {
                    ForEach(profiles) { profile in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.name)
                                    .font(M.Fonts.title)
                                    .foregroundStyle(M.ink)
                                Text(isKo ? "디스플레이 \(profile.items.count)대 · \(profile.updatedAt.formatted(date: .abbreviated, time: .shortened))" : "\(profile.items.count) displays · \(profile.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(M.Fonts.caption.monospacedDigit())
                                    .foregroundStyle(M.sub)
                            }
                            Spacer()
                            Action("checkmark.circle", isKo ? "적용" : "Apply", kind: .selected) {
                                let applied = DisplayBroker.shared.applyProfile(profile)
                                refreshDisplays()
                                appState.showToast(isKo ? "\(applied)대 디스플레이에 프로필 적용됨" : "Applied profile to \(applied) display(s).")
                            }
                            Tool("trash", isKo ? "삭제" : "Delete", side: 28) {
                                profiles.removeAll { $0.id == profile.id }
                                persistProfiles()
                            }
                        }
                        .padding(11)
                        .background(M.over, in: M.shape(12))
                    }
                }
            }
        }
    }

    // MARK: - Hardware Sync & Helpers

    private func probeAllExternalDisplays(includeFineTuning: Bool) {
        probeGeneration += 1
        let gen = probeGeneration
        isProbingHardware = true
        DisplayBroker.shared.probeAllExternalDisplaysAsync(includeFineTuning: includeFineTuning) { _ in
            DispatchQueue.main.async {
                guard gen == probeGeneration else { return }
                isProbingHardware = false
                refreshDisplays()
            }
        }
    }

    private func probeSingleDisplay(_ displayID: CGDirectDisplayID, includeFineTuning: Bool) {
        probeGeneration += 1
        let gen = probeGeneration
        isProbingHardware = true
        DisplayBroker.shared.probeHardwareStateAsync(for: displayID, includeFineTuning: includeFineTuning) { _ in
            DispatchQueue.main.async {
                guard gen == probeGeneration else { return }
                isProbingHardware = false
                refreshDisplays()
            }
        }
    }

    private func scheduleCoalescedDDCWrite(_ workSlot: inout DispatchWorkItem?, delay: TimeInterval = 0.055, action: @escaping @Sendable () -> Void) {
        workSlot?.cancel()
        let item = DispatchWorkItem(block: action)
        workSlot = item
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func refreshDisplays() {
        nodes = DisplayBroker.shared.topologySnapshot()
        if !nodes.contains(where: { $0.id == selectedDisplayID }), let first = nodes.first {
            selectedDisplayID = first.id
        }
        virtualDisplays = DisplayBroker.shared.activeVirtualDisplays()
        syncSlidersWithSelected()
    }

    private func syncSlidersWithSelected() {
        guard let sel = selectedNode else { return }
        isSyncingFromHardware = true
        brightnessValue = Double((sel.brightness * 100.0).rounded())
        contrastValue = Double(sel.contrast)
        speakerVolumeValue = Double(sel.speakerVolume)
        isAudioMuted = DisplayBroker.shared.isAudioMuted(for: sel.id)

        let rgb = DisplayBroker.shared.rgbGain(for: sel.id)
        redGain = Double(rgb.r)
        greenGain = Double(rgb.g)
        blueGain = Double(rgb.b)

        let sharp = DisplayBroker.shared.sharpness(for: sel.id)
        sharpnessMax = sharp.maximum
        sharpnessValue = Double(sharp.current)
        activeColorPreset = DisplayBroker.shared.colorPreset(for: sel.id)
        currentSnapshot = DisplayBroker.shared.hardwareSnapshot(for: sel.id)

        currentProfileURL = DisplayBroker.shared.currentColorProfileURL(for: sel.id)
        currentProfileName = DisplayBroker.shared.currentColorProfileName(for: sel.id)
        modes = DisplayBroker.shared.detailedModes(for: sel.id)

        DispatchQueue.main.async {
            isSyncingFromHardware = false
        }
    }

    private func updateLocalBrightness(for id: CGDirectDisplayID, level: Float) {
        if let idx = nodes.firstIndex(where: { $0.id == id }) {
            let cur = nodes[idx]
            nodes[idx] = DisplayTopologyNode(
                id: cur.id, name: cur.name, originX: cur.originX, originY: cur.originY,
                width: cur.width, height: cur.height, pixelWidth: cur.pixelWidth, pixelHeight: cur.pixelHeight,
                isHiDPI: cur.isHiDPI, isBuiltIn: cur.isBuiltIn, isMain: cur.isMain,
                refreshRate: cur.refreshRate, brightness: level, contrast: cur.contrast,
                speakerVolume: cur.speakerVolume, supportsDDC: cur.supportsDDC,
                controlMethod: DisplayDDCAdapter.shared.controlMethod(for: id),
                activeInput: cur.activeInput, isVirtual: cur.isVirtual,
                rotationDegrees: cur.rotationDegrees, isMirrored: cur.isMirrored,
                mirrorMasterID: cur.mirrorMasterID, supportsHDR: cur.supportsHDR,
                isHDREnabled: cur.isHDREnabled, hardwareSynced: cur.hardwareSynced,
                isProtected: cur.isProtected
            )
        }
    }

    private func methodBadgeLabel(_ method: BrightnessControlMethod) -> String {
        switch method {
        case .displayServices: return "DisplayServices"
        case .ddcHardware: return "DDC/CI HW"
        case .softwareGamma: return isKo ? "감마 디밍" : "Gamma Dim"
        case .softwareUltraLow: return isKo ? "초저휘도" : "Ultra-Low"
        case .unsupported: return isKo ? "미지원" : "Fallback"
        }
    }

    private func normalizedTopologyRects(for list: [DisplayTopologyNode], in size: CGSize) -> [UInt32: CGRect] {
        guard !list.isEmpty else { return [:] }
        let minX = list.map(\.frame.minX).min() ?? 0
        let minY = list.map(\.frame.minY).min() ?? 0
        let maxX = list.map(\.frame.maxX).max() ?? 1440
        let maxY = list.map(\.frame.maxY).max() ?? 900
        let totalW = max(1, maxX - minX)
        let totalH = max(1, maxY - minY)

        let pad: CGFloat = 12
        let availW = max(140, size.width - pad * 2)
        let availH = max(84, size.height - pad * 2)
        let scale = min(availW / totalW, availH / totalH)
        let usedW = totalW * scale
        let usedH = totalH * scale
        let offsetX = (size.width - usedW) / 2
        let offsetY = (size.height - usedH) / 2

        let minCardW: CGFloat = 148
        let minCardH: CGFloat = 72
        var map: [UInt32: CGRect] = [:]
        for node in list {
            let r = node.frame
            let rawW = max(minCardW, r.width * scale - 6)
            let rawH = max(minCardH, r.height * scale - 6)
            let centerX = offsetX + (r.midX - minX) * scale
            let centerY = offsetY + (r.midY - minY) * scale
            let x = min(max(pad, centerX - rawW / 2), max(pad, size.width - pad - rawW))
            let y = min(max(pad, centerY - rawH / 2), max(pad, size.height - pad - rawH))
            map[node.id] = CGRect(x: x, y: y, width: rawW, height: rawH)
        }

        // 세로 배치(상·하) 듀얼 모니터에서 최소 카드 높이 확장으로 겹칠 경우 깔끔하게 수직 분리
        let ordered = list.sorted { $0.originY < $1.originY }
        for i in 1..<ordered.count {
            let prevID = ordered[i - 1].id
            let curID = ordered[i].id
            if let prevR = map[prevID], var curR = map[curID], prevR.intersects(curR) {
                let overlapY = prevR.maxY + 8 - curR.minY
                if overlapY > 0 && curR.maxY + overlapY <= size.height - 6 {
                    curR.origin.y += overlapY
                    map[curID] = curR
                } else if overlapY > 0 {
                    var shiftedPrev = prevR
                    shiftedPrev.origin.y = max(6, prevR.origin.y - overlapY / 2)
                    curR.origin.y = shiftedPrev.maxY + 8
                    map[prevID] = shiftedPrev
                    map[curID] = curR
                }
            }
        }
        return map
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(profiles), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: "profiles_json", value: str)
        }
    }

    private func syncAndPersistAutoRestoreConfig() {
        let latest = DisplayBrightnessRestoreEngine.shared.currentConfig()
        autoRestoreConfig = latest
        DisplayFlagshipModule.saveAutoRestoreConfig(latest, to: host.vault)
    }

    private func updateAutoRestoreConfig(_ mutate: (inout DisplayAutoRestoreConfig) -> Void) {
        var next = DisplayFlagshipModule.loadAutoRestoreConfig(from: host.vault)
        mutate(&next)
        autoRestoreConfig = next
        DisplayFlagshipModule.saveAutoRestoreConfig(next, to: host.vault)
        DisplayBrightnessRestoreEngine.shared.updateConfig({ cfg in cfg = next }, persist: false)
    }

    private func loadPersistedState() {
        keyboardRoutingEnabled = (try? host.vault.getKV(pluginID: pluginID, key: "keyboard_routing_enabled")) != "false"
        syncBrightness = (try? host.vault.getKV(pluginID: pluginID, key: "sync_brightness")) == "true"
        routeDDCAudioKeys = (try? host.vault.getKV(pluginID: pluginID, key: "route_ddc_audio_keys")) != "false"
        autoRestoreConfig = DisplayFlagshipModule.loadAutoRestoreConfig(from: host.vault)
        DisplayBrightnessRestoreEngine.shared.updateConfig({ cfg in cfg = autoRestoreConfig }, persist: false)
        if let auto = try? host.vault.getKV(pluginID: pluginID, key: "auto_restore_profile") {
            autoRestoreProfile = auto != "false"
        }
        if let ultra = try? host.vault.getKV(pluginID: pluginID, key: "allow_ultra_low") {
            allowUltraLowDimming = ultra != "false"
        }
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "profiles_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([DisplayEnvironmentProfile].self, from: data) {
            profiles = decoded
        }
    }
}

/// 메뉴바 팝오버(376x590) 전용 컴팩트 디스플레이 제어 뷰.
struct DisplayPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var nodes: [DisplayTopologyNode] = DisplayBroker.shared.topologySnapshot()
    @State private var routingOn: Bool = DisplayBroker.shared.isMediaKeyRoutingEnabled
    @State private var isProbing: Bool = false

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Glyph("display.2", 16)
                    .foregroundStyle(FlagshipPalette.cyan)
                    .frame(width: 30, height: 30)
                    .background(FlagshipPalette.cyan.opacity(0.14), in: M.shape(8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(isKo ? "디스플레이 DDC" : "Display DDC")
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    Text(isProbing ? (isKo ? "실측 동기화 중..." : "Syncing DDC...") : (isKo ? "\(nodes.count)대 연결됨" : "\(nodes.count) active"))
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.sub)
                }
                Spacer()
                Tool("arrow.clockwise", isKo ? "실측 DDC 새로고침" : "Sync Hardware DDC", side: 26) {
                    resyncPopover()
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 9) {
                    ForEach(nodes) { node in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                if node.isMain {
                                    Glyph("star.fill", 10).foregroundStyle(FlagshipPalette.amber)
                                }
                                Text(node.name)
                                    .font(M.Fonts.label)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(M.ink)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int((node.brightness * 100).rounded()))%")
                                    .font(M.Fonts.metric)
                                    .foregroundStyle(FlagshipPalette.cyan)
                            }
                            Slider(
                                value: Binding(
                                    get: { Double((node.brightness * 100).rounded()) },
                                    set: { val in
                                        let rounded = val.rounded()
                                        let scalar = Float(rounded / 100.0)
                                        let pct = Int(rounded)
                                        let vaultRef = host.vault
                                        DispatchQueue.global(qos: .userInteractive).async {
                                            _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: node.id, allowUltraLow: true)
                                            if !node.isBuiltIn {
                                                DisplayBrightnessRestoreEngine.shared.recordUserBrightness(
                                                    pct,
                                                    for: node.id,
                                                    displayName: node.name,
                                                    isBuiltIn: false
                                                )
                                                let latest = DisplayBrightnessRestoreEngine.shared.currentConfig()
                                                DispatchQueue.main.async {
                                                    DisplayFlagshipModule.saveAutoRestoreConfig(latest, to: vaultRef)
                                                }
                                            }
                                        }
                                        if let idx = nodes.firstIndex(where: { $0.id == node.id }) {
                                            let cur = nodes[idx]
                                            nodes[idx] = DisplayTopologyNode(
                                                id: cur.id, name: cur.name, originX: cur.originX, originY: cur.originY,
                                                width: cur.width, height: cur.height, pixelWidth: cur.pixelWidth, pixelHeight: cur.pixelHeight,
                                                isHiDPI: cur.isHiDPI, isBuiltIn: cur.isBuiltIn, isMain: cur.isMain,
                                                refreshRate: cur.refreshRate, brightness: scalar, contrast: cur.contrast,
                                                speakerVolume: cur.speakerVolume, supportsDDC: cur.supportsDDC,
                                                controlMethod: cur.controlMethod, activeInput: cur.activeInput,
                                                isVirtual: cur.isVirtual, rotationDegrees: cur.rotationDegrees,
                                                isMirrored: cur.isMirrored, mirrorMasterID: cur.mirrorMasterID,
                                                supportsHDR: cur.supportsHDR, isHDREnabled: cur.isHDREnabled,
                                                hardwareSynced: cur.hardwareSynced, isProtected: cur.isProtected
                                            )
                                        }
                                    }
                                ),
                                in: 5...100
                            )
                            .tint(FlagshipPalette.cyan)

                            if !node.isBuiltIn && node.supportsDDC {
                                HStack(spacing: 6) {
                                    Glyph("speaker.wave.2.fill", 11).foregroundStyle(M.sub)
                                    Slider(
                                        value: Binding(
                                            get: { Double(node.speakerVolume) },
                                            set: { val in
                                                let vol = Int(val.rounded())
                                                DispatchQueue.global(qos: .userInteractive).async {
                                                    _ = DisplayBroker.shared.setSpeakerVolume(vol, for: node.id)
                                                }
                                                if let idx = nodes.firstIndex(where: { $0.id == node.id }) {
                                                    let cur = nodes[idx]
                                                    nodes[idx] = DisplayTopologyNode(
                                                        id: cur.id, name: cur.name, originX: cur.originX, originY: cur.originY,
                                                        width: cur.width, height: cur.height, pixelWidth: cur.pixelWidth, pixelHeight: cur.pixelHeight,
                                                        isHiDPI: cur.isHiDPI, isBuiltIn: cur.isBuiltIn, isMain: cur.isMain,
                                                        refreshRate: cur.refreshRate, brightness: cur.brightness, contrast: cur.contrast,
                                                        speakerVolume: vol, supportsDDC: cur.supportsDDC,
                                                        controlMethod: cur.controlMethod, activeInput: cur.activeInput,
                                                        isVirtual: cur.isVirtual, rotationDegrees: cur.rotationDegrees,
                                                        isMirrored: cur.isMirrored, mirrorMasterID: cur.mirrorMasterID,
                                                        supportsHDR: cur.supportsHDR, isHDREnabled: cur.isHDREnabled,
                                                        hardwareSynced: cur.hardwareSynced, isProtected: cur.isProtected
                                                    )
                                                }
                                            }
                                        ),
                                        in: 0...100
                                    )
                                    .tint(FlagshipPalette.primary)
                                    Text("\(node.speakerVolume)%")
                                        .font(M.Fonts.mono(10))
                                        .foregroundStyle(M.sub)
                                        .frame(width: 34, alignment: .trailing)
                                }

                                HStack(spacing: 5) {
                                    ForEach([DisplayInputSource.usbC, .usbCAlt, .displayPort1, .hdmi1], id: \.self) { src in
                                        Action("", src.shortLabel, kind: node.activeInput == src ? .selected : .soft) {
                                            DispatchQueue.global(qos: .userInitiated).async {
                                                _ = DisplayBroker.shared.switchInputSource(src, for: node.id)
                                                DispatchQueue.main.async {
                                                    nodes = DisplayBroker.shared.topologySnapshot()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(11)
                        .background(M.over, in: M.shape(12))
                    }
                }
            }

            FlagshipToggleRow(
                icon: "keyboard",
                tint: FlagshipPalette.primary,
                title: isKo ? "F1/F2 키보드 라우팅" : "F1/F2 Key Routing",
                isOn: $routingOn
            ) { next in
                try? host.vault.setKV(pluginID: FlagshipCatalog.displayID, key: "keyboard_routing_enabled", value: next ? "true" : "false")
                if next {
                    DisplayBroker.shared.enableMediaKeyRouting(owner: FlagshipCatalog.displayID)
                } else {
                    DisplayBroker.shared.disableMediaKeyRouting()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(16))
        .onAppear {
            nodes = DisplayBroker.shared.topologySnapshot()
            routingOn = DisplayBroker.shared.isMediaKeyRoutingEnabled
            resyncPopover()
        }
    }

    private func resyncPopover() {
        isProbing = true
        DisplayBroker.shared.probeAllExternalDisplaysAsync(includeFineTuning: false) { _ in
            DispatchQueue.main.async {
                isProbing = false
                nodes = DisplayBroker.shared.topologySnapshot()
            }
        }
    }
}
