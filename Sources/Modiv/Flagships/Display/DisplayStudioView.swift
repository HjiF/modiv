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
        let keyRouting = (try? host.vault.getKV(pluginID: Self.pluginID, key: "keyboard_routing_enabled")) == "true"
        let syncB = (try? host.vault.getKV(pluginID: Self.pluginID, key: "sync_brightness")) == "true"
        let ddcAudio = (try? host.vault.getKV(pluginID: Self.pluginID, key: "route_ddc_audio_keys")) == "true"
        if keyRouting {
            DisplayBroker.shared.enableMediaKeyRouting(
                owner: Self.pluginID,
                syncBrightness: syncB,
                routeDDCAudioKeys: ddcAudio
            )
        }
    }

    public func suspend() {
        DisplayBroker.shared.disableMediaKeyRouting()
        DisplayBroker.shared.stopReconfigurationObserver()
    }

    public func teardown() {
        suspend()
        DisplayBroker.shared.destroyAllVirtualDisplays()
        DisplayDDCAdapter.shared.resetAllSoftwareGamma()
    }
}

private enum DisplayStudioTab: String, CaseIterable, Hashable {
    case controls
    case resolution
    case virtualAndProfiles

    func label(isKo: Bool) -> String {
        switch self {
        case .controls: return isKo ? "DDC 밝기 · 입력소스" : "DDC & Inputs"
        case .resolution: return isKo ? "HiDPI · 주사율" : "HiDPI & Hz"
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

    @State private var brightnessValue: Double = 80
    @State private var contrastValue: Double = 75
    @State private var speakerVolumeValue: Double = 50
    @State private var allowUltraLowDimming: Bool = true

    @State private var keyboardRoutingEnabled: Bool = false
    @State private var syncBrightness: Bool = false
    @State private var routeDDCAudioKeys: Bool = false
    @State private var autoRestoreProfile: Bool = true
    @State private var inputMonitoringGranted: Bool = PermissionCenter.shared.isGranted(.inputMonitoring)

    @State private var profiles: [DisplayEnvironmentProfile] = []
    @State private var newProfileName: String = ""
    @State private var virtualDisplays: [VirtualDisplayRecord] = []
    @State private var virtualDisplaySupported: Bool = DisplayBroker.shared.isVirtualDisplaySupported()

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
                    Tool("arrow.clockwise", isKo ? "디스플레이 새로고침" : "Refresh Displays", side: 30) {
                        DisplayDDCAdapter.shared.refreshAVServices()
                        refreshDisplays()
                    }
                }

                switch tab {
                case .controls:
                    ddcControlsTab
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
            refreshDisplays()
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
                }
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
            radius: 16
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
                                } label: {
                                    VStack(spacing: 4) {
                                        HStack(spacing: 4) {
                                            if node.isMain {
                                                Glyph("star.fill", 10)
                                                    .foregroundStyle(isSelected ? Color.white : FlagshipPalette.amber)
                                            }
                                            Text(node.name)
                                                .font(M.Fonts.small)
                                                .foregroundStyle(isSelected ? Color.white : M.ink)
                                                .lineLimit(1)
                                        }
                                        Text(verbatim: "\(node.width)×\(node.height) · \(Int(node.refreshRate.rounded()))Hz")
                                            .font(M.Fonts.mono(9.5))
                                            .foregroundStyle(isSelected ? Color.white.opacity(0.88) : M.sub)
                                            .lineLimit(1)
                                        HStack(spacing: 4) {
                                            Text("\(Int((node.brightness * 100).rounded()))%")
                                                .font(M.Fonts.mono(9.5))
                                                .foregroundStyle(isSelected ? Color.white : FlagshipPalette.cyan)
                                            if node.isHiDPI {
                                                Text("HiDPI")
                                                    .font(M.Fonts.caption)
                                                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : M.ok)
                                            }
                                        }
                                    }
                                    .padding(8)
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
                .frame(height: 156)

                if let sel = selectedNode {
                    HStack(spacing: 8) {
                        StatusPill(label: sel.name, icon: sel.isBuiltIn ? "laptopcomputer" : "display", tone: .accent)
                        StatusPill(label: methodBadgeLabel(sel.controlMethod), icon: "bolt.horizontal.fill", tone: sel.controlMethod == .ddcHardware || sel.controlMethod == .displayServices ? .ok : .warn)
                        if sel.isHiDPI {
                            StatusPill(label: "HiDPI \(sel.pixelWidth)×\(sel.pixelHeight)", tone: .neutral)
                        }
                        Spacer()
                        Text(verbatim: "ID \(sel.id)")
                            .font(M.Fonts.metric)
                            .foregroundStyle(M.sub)
                    }
                }
            }
        }
    }

    // MARK: - Tab 1: DDC Brightness / Contrast / Volume / Input Source

    private var ddcControlsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let sel = selectedNode {
                FlagshipSectionCard(
                    title: isKo ? "\(sel.name) 하드웨어 · 감마 제어" : "\(sel.name) Brightness & DDC Control",
                    icon: "sun.max.fill",
                    tint: FlagshipPalette.amber
                ) {
                    FlagshipSliderRow(
                        icon: "sun.max.fill",
                        tint: FlagshipPalette.amber,
                        title: isKo ? "밝기 (VCP 0x10 / DisplayServices)" : "Brightness (VCP 0x10 / Native)",
                        valueLabel: "\(Int(brightnessValue.rounded()))%",
                        value: $brightnessValue,
                        range: (allowUltraLowDimming ? 5 : 10)...100,
                        step: 1
                    )
                    .onChange(of: brightnessValue) { _, next in
                        let scalar = Float(next / 100.0)
                        _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: sel.id, allowUltraLow: allowUltraLowDimming)
                        if syncBrightness {
                            for other in nodes where other.id != sel.id {
                                _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: other.id, allowUltraLow: allowUltraLowDimming)
                            }
                        }
                        updateLocalBrightness(for: sel.id, level: scalar)
                    }

                    FlagshipToggleRow(
                        icon: "moon.stars.fill",
                        tint: FlagshipPalette.indigo,
                        title: isKo ? "야간 초저휘도 소프트웨어 디밍 (5%~12%)" : "Night Ultra-Low Software Dimming (5%~12%)",
                        subtitle: isKo
                            ? "하드웨어 최저 밝기 이하에서 CGSetDisplayTransferByFormula 감마 디밍을 부드럽게 적용합니다."
                            : "Extends dimming below hardware minimum via CGSetDisplayTransferByFormula.",
                        isOn: $allowUltraLowDimming
                    ) { next in
                        try? host.vault.setKV(pluginID: pluginID, key: "allow_ultra_low", value: next ? "true" : "false")
                        if !next && brightnessValue < 12 {
                            brightnessValue = 15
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
                            _ = DisplayBroker.shared.setContrast(Int(next.rounded()), for: sel.id)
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
                            _ = DisplayBroker.shared.setSpeakerVolume(Int(next.rounded()), for: sel.id)
                        }
                    }

                    HStack(spacing: 8) {
                        Action("arrow.counterclockwise", isKo ? "감마 초기화" : "Reset Gamma", kind: .soft) {
                            DisplayDDCAdapter.shared.resetSoftwareGamma(for: sel.id)
                            refreshDisplays()
                            appState.showToast(isKo ? "디스플레이 감마 테이블을 기본값으로 복원했습니다." : "Reset display gamma table.")
                        }
                        Spacer()
                        StatusPill(
                            label: sel.supportsDDC
                                ? (isKo ? "Apple Silicon IOAVService DDC 연결됨" : "IOAVService DDC Ready")
                                : (sel.isBuiltIn ? (isKo ? "내장 DisplayServices 활성" : "Native DisplayServices") : (isKo ? "감마 소프트웨어 폴백" : "Software Gamma Fallback")),
                            tone: sel.supportsDDC || sel.isBuiltIn ? .ok : .warn
                        )
                    }
                }

                FlagshipSectionCard(
                    title: isKo ? "원클릭 입력 소스 전환 (DDC VCP 0x60 · KVM 대체)" : "One-Click Input Source Switch (DDC VCP 0x60)",
                    icon: "cable.connector",
                    tint: FlagshipPalette.primary
                ) {
                    FlowChipLayout(spacing: 8, rowSpacing: 8) {
                        ForEach(DisplayInputSource.allCases) { source in
                            let isCurrent = sel.activeInput == source
                            Action(source.iconSymbol, source.shortLabel, kind: isCurrent ? .primary : .soft) {
                                let res = DisplayBroker.shared.switchInputSource(source, for: sel.id)
                                refreshDisplays()
                                if res.isHardware {
                                    appState.showToast(isKo ? "\(sel.name) 입력을 \(source.shortLabel)(으)로 전환했습니다." : "Switched \(sel.name) to \(source.shortLabel).")
                                } else {
                                    appState.showToast(isKo ? "\(source.shortLabel) 명령 전송됨 (모니터 DDC 미지원 시 무시될 수 있음)" : "Sent \(source.shortLabel) VCP 0x60 (monitor DDC required).")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: HiDPI & Refresh Rate Matrix

    private var hiDPIResolutionTab: some View {
        let filteredModes = hiDPIOnlyFilter ? modes.filter(\.isHiDPI) : modes
        let cols = availableWidth < 660
            ? [GridItem(.flexible(minimum: 0), spacing: 8), GridItem(.flexible(minimum: 0), spacing: 8)]
            : Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: 3)

        return FlagshipSectionCard(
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

    // MARK: - Tab 3: Virtual Display, Keyboard Routing & Environment Profiles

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
                    title: isKo ? "F1/F2 밝기 키를 커서 위치 모니터로 자동 라우팅" : "Route F1/F2 Brightness Keys to Cursor Display",
                    subtitle: isKo ? "단일 GlobalEventTapHub를 공유해 외장 모니터 밝기를 맥북 키보드로 제어합니다." : "Shares GlobalEventTapHub to control external monitors with Apple brightness keys.",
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
                    subtitle: isKo ? "슬라이더 및 F1/F2 키 조작 시 연결된 전체 모니터 밝기를 함께 맞춥니다." : "Keep internal and external display brightness levels synchronized.",
                    isOn: $syncBrightness
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "sync_brightness", value: next ? "true" : "false")
                    DisplayBroker.shared.updateMediaKeyOptions(syncBrightness: next, routeDDCAudioKeys: routeDDCAudioKeys)
                }

                FlagshipToggleRow(
                    icon: "speaker.wave.2",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "F10~F12 음량 키 DDC 외장 모니터 스피커 라우팅" : "Route F10-F12 Volume Keys to External DDC Monitor",
                    subtitle: isKo ? "커서가 DDC 지원 외장 모니터 위에 있을 때 모니터 내장 스피커 음량을 조절합니다." : "Adjusts external display speaker volume when cursor is on a DDC monitor.",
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
                HStack(spacing: 8) {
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
                        label: isKo ? "이 macOS 빌드에서는 CGVirtualDisplay 런타임이 제한되어 안전 폴백 상태입니다." : "CGVirtualDisplay unavailable on this macOS build (safe fallback).",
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
                title: isKo ? "환경 프로필 (사무실 · 집 · 카페 자동 복원)" : "Environment Profiles (Auto-Restore on Topology Change)",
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
                        appState.showToast(isKo ? "프로필 '\(finalName)'을 볼트에 저장했습니다." : "Saved profile '\(finalName)'.")
                    }
                }

                FlagshipToggleRow(
                    icon: "arrow.triangle.2.circlepath",
                    tint: FlagshipPalette.secondary,
                    title: isKo ? "모니터 연결 변경 시 일치 프로필 자동 복원" : "Auto-Restore Matching Profile on Reconfiguration",
                    subtitle: isKo ? "CGDisplayRegisterReconfigurationCallback으로 토폴로지 변경을 즉시 감지합니다." : "Detects monitor plug/unplug events automatically.",
                    isOn: $autoRestoreProfile
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "auto_restore_profile", value: next ? "true" : "false")
                }

                if profiles.isEmpty {
                    Text(isKo ? "현재 멀티모니터 밝기·해상도·입력소스 구성을 환경 프로필로 저장해 두십시오." : "Save your current monitor brightness, HiDPI mode, and input setup as a reusable profile.")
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

    // MARK: - Helpers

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
        brightnessValue = Double((sel.brightness * 100.0).rounded())
        contrastValue = Double(sel.contrast)
        speakerVolumeValue = Double(sel.speakerVolume)
        modes = DisplayBroker.shared.detailedModes(for: sel.id)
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
                activeInput: cur.activeInput, isVirtual: cur.isVirtual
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

        let pad: CGFloat = 14
        let availW = max(80, size.width - pad * 2)
        let availH = max(60, size.height - pad * 2)
        let scale = min(availW / totalW, availH / totalH)
        let usedW = totalW * scale
        let usedH = totalH * scale
        let offsetX = (size.width - usedW) / 2
        let offsetY = (size.height - usedH) / 2

        var map: [UInt32: CGRect] = [:]
        for node in list {
            let r = node.frame
            let x = offsetX + (r.minX - minX) * scale
            let y = offsetY + (r.minY - minY) * scale
            let w = max(92, r.width * scale - 6)
            let h = max(68, r.height * scale - 6)
            map[node.id] = CGRect(x: x + 3, y: y + 3, width: w, height: h)
        }
        return map
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(profiles), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: "profiles_json", value: str)
        }
    }

    private func loadPersistedState() {
        keyboardRoutingEnabled = (try? host.vault.getKV(pluginID: pluginID, key: "keyboard_routing_enabled")) == "true"
        syncBrightness = (try? host.vault.getKV(pluginID: pluginID, key: "sync_brightness")) == "true"
        routeDDCAudioKeys = (try? host.vault.getKV(pluginID: pluginID, key: "route_ddc_audio_keys")) == "true"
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
                    Text(isKo ? "\(nodes.count)대 연결됨" : "\(nodes.count) active")
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.sub)
                }
                Spacer()
                Tool("arrow.clockwise", isKo ? "새로고침" : "Refresh", side: 26) {
                    nodes = DisplayBroker.shared.topologySnapshot()
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 9) {
                    ForEach(nodes) { node in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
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
                                        _ = DisplayBroker.shared.setBrightnessDetailed(scalar, for: node.id, allowUltraLow: true)
                                        nodes = DisplayBroker.shared.topologySnapshot()
                                    }
                                ),
                                in: 5...100
                            )
                            .tint(FlagshipPalette.cyan)

                            if !node.isBuiltIn {
                                HStack(spacing: 5) {
                                    ForEach([DisplayInputSource.usbC, .displayPort1, .hdmi1], id: \.self) { src in
                                        Action("", src.shortLabel, kind: node.activeInput == src ? .selected : .soft) {
                                            _ = DisplayBroker.shared.switchInputSource(src, for: node.id)
                                            nodes = DisplayBroker.shared.topologySnapshot()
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
        }
    }
}
