import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

enum PowerStudioTab: String, CaseIterable, Hashable {
    case flowGuard
    case keepAwakeTriggers
    case diagnostics

    func label(lang: ResolvedLanguage) -> String {
        let isKo = lang == .ko
        switch self {
        case .flowGuard: return isKo ? "전력 흐름 · 충전 보호" : "Power Flow & Guard"
        case .keepAwakeTriggers: return isKo ? "스마트 잠자기 방지" : "Smart Keep Awake"
        case .diagnostics: return isKo ? "배터리 진단 · 보정" : "Battery Diagnostics"
        }
    }
}

/// `#8 배터리·전력 프로(modiv.power)` 메인 액터 뷰모델.
/// Zero-Residue: 모든 설정(charge_limit_pct, sailing_delta_pct, heat_limit_c, awake_triggers_json, drive_alive_paths)은
/// VaultStorage KV에만 저장한다.
@MainActor
final class PowerViewModel: ObservableObject {
    static let shared = PowerViewModel()

    @Published var snapshot: PowerSnapshot
    @Published var selectedTab: PowerStudioTab = .flowGuard
    @Published var chargeConfig: ChargeGuardConfig
    @Published var triggerRules: [KeepAwakeTriggerRule] = []
    @Published var allowDisplaySleepOnly: Bool = false
    @Published var mountedExternalVolumes: [String] = []
    @Published var driveAliveEnabled: Bool = false
    @Published var selectedDriveVolumes: Set<String> = []

    // Inline trigger builder form state
    @Published var newRuleKind: KeepAwakeTriggerKind = .appRunning
    @Published var newRuleAppBundleID: String = "com.apple.dt.Xcode"
    @Published var newRuleMinBattery: Double = 30
    @Published var newRuleAllowDisplaySleep: Bool = false

    private weak var boundHost: PluginHost?
    private let broker: PowerBroker
    private let scheduler: DemandDrivenScheduler
    private var isActivated = false
    private var cachedMenuBarSummary: String = "100%"

    private static let pluginID = FlagshipCatalog.powerID

    init(
        broker: PowerBroker = .shared,
        scheduler: DemandDrivenScheduler = .shared
    ) {
        self.broker = broker
        self.scheduler = scheduler
        self.chargeConfig = broker.currentChargeGuardConfig()
        let initial = broker.snapshot()
        self.snapshot = initial
        self.cachedMenuBarSummary = Self.formatSummary(initial)
    }

    // MARK: - Flagship Lifecycle

    func activate(host: PluginHost) {
        boundHost = host
        loadFromVault(host: host)

        guard !isActivated else { return }
        isActivated = true
        registerSchedulerJobs()
        refreshSnapshotAsync()
    }

    func suspend() {
        isActivated = false
        scheduler.unregister(owner: Self.pluginID)
    }

    func teardown() {
        isActivated = false
        scheduler.unregister(owner: Self.pluginID)
        broker.teardownAll()
        boundHost = nil
    }

    func onStudioAppear(host: PluginHost) {
        if !isActivated { activate(host: host) }
        else { boundHost = host }
        scheduler.setActiveForegroundOwner(Self.pluginID)
        mountedExternalVolumes = broker.listMountedExternalVolumes()
        refreshSnapshotAsync()
    }

    func onStudioDisappear() {
        if scheduler.currentForegroundOwner() == Self.pluginID {
            scheduler.setActiveForegroundOwner(nil)
        }
    }

    func liveMenuBarSummary() -> String {
        String(cachedMenuBarSummary.prefix(24))
    }

    func estimatedMemoryBytes() -> UInt64 {
        broker.estimatedCacheBytes() &+ 32_768
    }

    // MARK: - Refresh & Mutations

    func refreshSnapshotAsync() {
        let pBroker = broker
        Task { @MainActor [weak self] in
            let (snap, extVols) = await Task.detached(priority: .utility) {
                _ = pBroker.reconcileTriggersNow()
                return (pBroker.snapshot(), pBroker.listMountedExternalVolumes())
            }.value
            guard let self else { return }
            self.snapshot = snap
            self.mountedExternalVolumes = extVols
            self.cachedMenuBarSummary = Self.formatSummary(snap)
        }
    }

    func applyChargeConfig(_ updated: ChargeGuardConfig) {
        chargeConfig = updated
        _ = broker.updateChargeGuardConfig(updated)
        persistKV("charge_guard_enabled", updated.enabled ? "true" : "false")
        persistKV("charge_limit_pct", "\(updated.limitPercent)")
        persistKV("sailing_delta_pct", "\(updated.sailingDeltaPercent)")
        persistKV("heat_guard_enabled", updated.heatProtectionEnabled ? "true" : "false")
        persistKV("heat_limit_c", String(format: "%.1f", updated.heatLimitCelsius))
        refreshSnapshotAsync()
    }

    func toggleTopUp() {
        var next = chargeConfig
        next.enabled = true
        next.topUpActive.toggle()
        chargeConfig = next
        _ = broker.setTopUp(enabled: next.topUpActive)
        refreshSnapshotAsync()
    }

    func setKeepAwake(enabled: Bool, minutes: Int = 0) {
        _ = broker.setKeepAwake(enabled: enabled, durationMinutes: minutes, allowDisplaySleep: allowDisplaySleepOnly, persist: true)
        persistKV("keep_awake_enabled", enabled ? "true" : "false")
        persistKV("keep_awake_allow_display_sleep", allowDisplaySleepOnly ? "true" : "false")
        if enabled && minutes > 0 {
            let untilEpoch = Int(Date().addingTimeInterval(TimeInterval(minutes * 60)).timeIntervalSince1970)
            persistKV("keep_awake_until_epoch", "\(untilEpoch)")
        } else {
            persistKV("keep_awake_until_epoch", "0")
        }
        refreshSnapshotAsync()
    }

    func addTriggerRule(lang: ResolvedLanguage) {
        let isKo = lang == .ko
        let name: String
        switch newRuleKind {
        case .appRunning:
            let cleanID = newRuleAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanID.isEmpty else { return }
            let appLabel = NSRunningApplication.runningApplications(withBundleIdentifier: cleanID).first?.localizedName ?? cleanID
            name = isKo ? "\(appLabel) 실행 중" : "While \(appLabel) runs"
        case .onACPower:
            name = isKo ? "AC 어댑터 연결 시" : "On AC Power"
        case .batteryAbove:
            name = isKo ? "배터리 \(Int(newRuleMinBattery))% 이상" : "Battery >= \(Int(newRuleMinBattery))%"
        case .externalDisplayConnected:
            name = isKo ? "외장 모니터 연결 시" : "External Display Connected"
        }

        let rule = KeepAwakeTriggerRule(
            name: name,
            kind: newRuleKind,
            enabled: true,
            targetAppBundleID: newRuleKind == .appRunning ? newRuleAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            minBatteryPercent: Int(newRuleMinBattery),
            allowDisplaySleep: newRuleAllowDisplaySleep
        )
        triggerRules.append(rule)
        syncTriggerRulesToBrokerAndVault()
    }

    func toggleTriggerRule(_ id: UUID) {
        guard let idx = triggerRules.firstIndex(where: { $0.id == id }) else { return }
        triggerRules[idx].enabled.toggle()
        syncTriggerRulesToBrokerAndVault()
    }

    func deleteTriggerRule(_ id: UUID) {
        triggerRules.removeAll { $0.id == id }
        syncTriggerRulesToBrokerAndVault()
    }

    func updateDriveAlive(enabled: Bool, paths: Set<String>) {
        driveAliveEnabled = enabled
        selectedDriveVolumes = paths
        let sorted = paths.sorted()
        broker.configureDriveAlive(enabled: enabled, volumePaths: sorted)
        persistKV("drive_alive_enabled", enabled ? "true" : "false")
        persistKV("drive_alive_paths", sorted.joined(separator: "\n"))
        refreshSnapshotAsync()
    }

    func pingDriveAliveNow() -> Int {
        let count = broker.pingDriveAliveVolumes()
        refreshSnapshotAsync()
        return count
    }

    // MARK: - Vault KV Helpers

    private func loadFromVault(host: PluginHost) {
        var cfg = ChargeGuardConfig()
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "charge_guard_enabled") {
            cfg.enabled = (raw == "true")
        }
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "charge_limit_pct"), let v = Int(raw) {
            cfg.limitPercent = v
        }
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "sailing_delta_pct"), let v = Int(raw) {
            cfg.sailingDeltaPercent = v
        }
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "heat_guard_enabled") {
            cfg.heatProtectionEnabled = (raw != "false")
        }
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "heat_limit_c"), let v = Double(raw) {
            cfg.heatLimitCelsius = v
        }
        chargeConfig = cfg
        _ = broker.updateChargeGuardConfig(cfg)

        if let rawRules = try? host.vault.getKV(pluginID: Self.pluginID, key: "awake_triggers_json"),
           let data = rawRules.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([KeepAwakeTriggerRule].self, from: data) {
            triggerRules = decoded
            _ = broker.setTriggerRules(decoded)
        }

        if let rawDA = try? host.vault.getKV(pluginID: Self.pluginID, key: "drive_alive_enabled") {
            driveAliveEnabled = (rawDA == "true")
        }
        if let rawPaths = try? host.vault.getKV(pluginID: Self.pluginID, key: "drive_alive_paths"), !rawPaths.isEmpty {
            let paths = rawPaths.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            selectedDriveVolumes = Set(paths)
            broker.configureDriveAlive(enabled: driveAliveEnabled, volumePaths: paths)
        }

        // 수동 잠자기 방지(무제한 또는 잔여 타이머) 영속 상태 자동 복원 (_host + modiv.power 양쪽 호환)
        let rawDisp = (try? host.vault.getKV(pluginID: Self.pluginID, key: "keep_awake_allow_display_sleep"))
            ?? (try? host.vault.getKV(pluginID: "_host", key: "keep_awake_allow_display_sleep"))
        if let rawDisp {
            allowDisplaySleepOnly = (rawDisp == "true")
        }
        let rawKA = (try? host.vault.getKV(pluginID: Self.pluginID, key: "keep_awake_enabled"))
            ?? (try? host.vault.getKV(pluginID: "_host", key: "keep_awake_enabled"))
        if rawKA == "true" {
            let epochStr = (try? host.vault.getKV(pluginID: Self.pluginID, key: "keep_awake_until_epoch"))
                ?? (try? host.vault.getKV(pluginID: "_host", key: "keep_awake_until_epoch"))
            let untilEpoch = epochStr.flatMap(Int.init) ?? 0
            if untilEpoch == 0 {
                _ = broker.setKeepAwake(enabled: true, durationMinutes: 0, allowDisplaySleep: allowDisplaySleepOnly, persist: false)
            } else {
                let remainingSec = Double(untilEpoch) - Date().timeIntervalSince1970
                if remainingSec > 30 {
                    let remMin = max(1, Int(ceil(remainingSec / 60.0)))
                    _ = broker.setKeepAwake(enabled: true, durationMinutes: remMin, allowDisplaySleep: allowDisplaySleepOnly, persist: false)
                } else {
                    try? host.vault.setKV(pluginID: Self.pluginID, key: "keep_awake_enabled", value: "false")
                    try? host.vault.setKV(pluginID: "_host", key: "keep_awake_enabled", value: "false")
                    try? host.vault.setKV(pluginID: Self.pluginID, key: "keep_awake_until_epoch", value: "0")
                    try? host.vault.setKV(pluginID: "_host", key: "keep_awake_until_epoch", value: "0")
                }
            }
        }
    }

    private func syncTriggerRulesToBrokerAndVault() {
        _ = broker.setTriggerRules(triggerRules)
        if let data = try? JSONEncoder().encode(triggerRules),
           let json = String(data: data, encoding: .utf8) {
            persistKV("awake_triggers_json", json)
        }
        refreshSnapshotAsync()
    }

    private func persistKV(_ key: String, _ value: String) {
        guard let host = boundHost else { return }
        try? host.vault.setKV(pluginID: Self.pluginID, key: key, value: value)
    }

    private func registerSchedulerJobs() {
        scheduler.unregister(owner: Self.pluginID)

        scheduler.register(owner: Self.pluginID, tier: .foreground, interval: 1.5, tolerance: 0.2) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshSnapshotAsync()
            }
        }

        let pBroker = broker
        scheduler.register(owner: Self.pluginID, tier: .menuBar, interval: 5.0, tolerance: 0.8) { [weak self] in
            let snap = pBroker.snapshot()
            Task { @MainActor [weak self] in
                self?.cachedMenuBarSummary = Self.formatSummary(snap)
            }
        }
    }

    private static func formatSummary(_ snap: PowerSnapshot) -> String {
        if snap.keepAwakeActive {
            if snap.awakeRemainingMinutes > 0 {
                return "Awake \(snap.awakeRemainingMinutes)m"
            }
            return "Awake · \(snap.percentage)%"
        }
        return String(format: "%d%% %.0fW", snap.percentage, snap.powerFlow.systemLoadWatts)
    }
}

// MARK: - FlagshipStudioModule Conformance

public struct PowerFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.powerID

    public init() {}

    public func makeHubStudioView(
        host: PluginHost,
        appState: ModivAppState,
        availableWidth: CGFloat
    ) -> AnyView {
        AnyView(
            PowerStudioView(
                viewModel: .shared,
                host: host,
                appState: appState,
                availableWidth: availableWidth
            )
        )
    }

    public func makePopoverCompactView(
        host: PluginHost,
        appState: ModivAppState
    ) -> AnyView {
        AnyView(
            PowerPopoverCompactView(
                viewModel: .shared,
                host: host,
                appState: appState
            )
        )
    }

    public func liveMenuBarSummary() -> String {
        PowerViewModel.shared.liveMenuBarSummary()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        PowerViewModel.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        PowerViewModel.shared.activate(host: host)
    }

    public func suspend() {
        PowerViewModel.shared.suspend()
    }

    public func teardown() {
        PowerViewModel.shared.teardown()
    }
}

// MARK: - Main Power Studio View

struct PowerStudioView: View {
    @ObservedObject var viewModel: PowerViewModel
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    private var isKo: Bool { appState.lang == .ko }
    private var compact: Bool { availableWidth < 700 }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        FlagshipTabBar(items: PowerStudioTab.allCases, selection: $viewModel.selectedTab) { tab in
                            tab.label(lang: appState.lang)
                        }
                    }
                    Spacer(minLength: 4)
                    if viewModel.snapshot.keepAwakeActive {
                        StatusPill(
                            label: viewModel.snapshot.awakeRemainingMinutes > 0
                                ? (isKo ? "잠자기 방지 \(viewModel.snapshot.awakeRemainingMinutes)분" : "Awake \(viewModel.snapshot.awakeRemainingMinutes)m")
                                : (isKo ? "잠자기 방지 활성" : "Keep Awake On"),
                            icon: "cup.and.saucer.fill",
                            tone: .accent
                        )
                    }
                    Tool("arrow.clockwise", isKo ? "새로고침" : "Refresh", side: 28) {
                        viewModel.refreshSnapshotAsync()
                    }
                }

                switch viewModel.selectedTab {
                case .flowGuard:
                    powerFlowAndGuardTab
                case .keepAwakeTriggers:
                    keepAwakeAndTriggersTab
                case .diagnostics:
                    diagnosticsTab
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear { viewModel.onStudioAppear(host: host) }
        .onDisappear { viewModel.onStudioDisappear() }
    }

    // MARK: - Tab 1: Power Flow & Battery Charge Guard

    private var powerFlowAndGuardTab: some View {
        let snap = viewModel.snapshot
        let guardEval = snap.chargeGuard
        let twoCols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12, alignment: .top), count: compact ? 1 : 2)
        let kpiCols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: compact ? 2 : 4)

        return VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "실시간 전력 흐름 (Power Flow)" : "Live Power Flow",
                icon: "bolt.horizontal.circle.fill",
                tint: FlagshipPalette.primary,
                headerTrailing: {
                    HStack(spacing: 6) {
                        if snap.timeRemainingMinutes > 0 {
                            StatusPill(
                                label: formatMinutes(snap.timeRemainingMinutes),
                                icon: "clock",
                                tone: .neutral
                            )
                        }
                        StatusPill(
                            label: isKo ? guardEval.statusMessageKo : guardEval.statusMessageEn,
                            tone: guardEval.mode == .heatPaused ? .danger : (guardEval.shouldInhibitCharging ? .accent : .ok)
                        )
                    }
                }
            ) {
                PowerFlowCanvas(snapshot: snap, lang: appState.lang)
            }

            LazyVGrid(columns: kpiCols, spacing: 10) {
                FlagshipKPITile(
                    icon: "heart.fill",
                    tint: FlagshipPalette.secondary,
                    title: isKo ? "배터리 건강도" : "Battery Health",
                    value: "\(snap.healthPercent)%",
                    subtitle: "\(snap.cycleCount) \(isKo ? "사이클" : "cycles")",
                    progress: Double(snap.healthPercent)
                )
                FlagshipKPITile(
                    icon: "thermometer.medium",
                    tint: snap.temperatureC >= viewModel.chargeConfig.heatLimitCelsius ? M.danger : FlagshipPalette.amber,
                    title: isKo ? "배터리 온도" : "Battery Temp",
                    value: String(format: "%.1f°C", snap.temperatureC),
                    subtitle: String(format: "%@ %.0f°C", isKo ? "과열 한계" : "Limit", viewModel.chargeConfig.heatLimitCelsius)
                )
                FlagshipKPITile(
                    icon: "bolt.batteryblock.fill",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "전압 · 전류" : "Voltage & Current",
                    value: String(format: "%.2f V", Double(snap.voltageMv) / 1000.0),
                    subtitle: "\(snap.amperageMa) mA"
                )
                FlagshipKPITile(
                    icon: "battery.100percent",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "실측 최대 용량" : "Max Capacity",
                    value: snap.maxCapacityMah > 0 ? "\(snap.maxCapacityMah) mAh" : "--",
                    subtitle: snap.designCapacityMah > 0 ? "\(isKo ? "설계" : "Design") \(snap.designCapacityMah) mAh" : (isKo ? "AC 데스크톱" : "Desktop AC")
                )
            }

            // Charge Guard Control Panel (AlDente Pro)
            FlagshipSectionCard(
                title: isKo ? "충전 상한 · 세일링 · 과열 보호 제어판" : "Charge Limit · Sailing · Heat Protection",
                icon: "shield.lefthalf.filled.badge.checkmark",
                tint: FlagshipPalette.indigo,
                headerTrailing: {
                    StatusPill(
                        label: snap.smcCapability.canWrite
                            ? (isKo ? "SMC 하드웨어 쓰기 활성" : "SMC Write Active")
                            : (isKo ? "비특권 알림 폴백" : "Unprivileged Fallback"),
                        icon: snap.smcCapability.canWrite ? "cpu" : "bell.badge",
                        tone: snap.smcCapability.canWrite ? .ok : .neutral
                    )
                }
            ) {
                FlagshipToggleRow(
                    icon: "battery.75percent",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "배터리 수명 보호 가드 활성화" : "Enable Battery Charge Guard",
                    subtitle: isKo ? "클램쉘/상시 어댑터 사용 시 리튬이온 과충전 열화를 방지합니다."
                        : "Prevents Li-ion wear during continuous AC/clamshell operation.",
                    isOn: Binding(
                        get: { viewModel.chargeConfig.enabled },
                        set: { next in
                            var c = viewModel.chargeConfig
                            c.enabled = next
                            viewModel.applyChargeConfig(c)
                        }
                    )
                )

                FlagshipSliderRow(
                    icon: "gauge.with.needle.fill",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "충전 상한 (권장 80%)" : "Charge Limit (80% Recommended)",
                    valueLabel: "\(viewModel.chargeConfig.limitPercent)%",
                    value: Binding(
                        get: { Double(viewModel.chargeConfig.limitPercent) },
                        set: { val in
                            var c = viewModel.chargeConfig
                            c.limitPercent = Int(val.rounded())
                            viewModel.applyChargeConfig(c)
                        }
                    ),
                    range: 60...100,
                    step: 5
                )

                HStack(spacing: 10) {
                    Text(isKo ? "세일링 자연 방전 폭" : "Sailing Hysteresis")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                    Spacer()
                    let deltas = [3, 5, 8, 10]
                    FlagshipTabBar(
                        items: deltas,
                        selection: Binding(
                            get: { deltas.contains(viewModel.chargeConfig.sailingDeltaPercent) ? viewModel.chargeConfig.sailingDeltaPercent : 5 },
                            set: { val in
                                var c = viewModel.chargeConfig
                                c.sailingDeltaPercent = val
                                viewModel.applyChargeConfig(c)
                            }
                        )
                    ) { d in
                        "-\(d)% (\(max(50, viewModel.chargeConfig.limitPercent - d))%)"
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(M.over, in: M.shape(11))

                FlagshipToggleRow(
                    icon: "flame.fill",
                    tint: M.danger,
                    title: isKo ? "과열 충전 보호 (Heat Protection)" : "Heat Protection",
                    subtitle: isKo ? "배터리 온도가 임계치를 넘으면 충전을 자동 일시 중지합니다."
                        : "Automatically pauses charging if battery exceeds threshold temperature.",
                    isOn: Binding(
                        get: { viewModel.chargeConfig.heatProtectionEnabled },
                        set: { next in
                            var c = viewModel.chargeConfig
                            c.heatProtectionEnabled = next
                            viewModel.applyChargeConfig(c)
                        }
                    )
                )

                if viewModel.chargeConfig.heatProtectionEnabled {
                    FlagshipSliderRow(
                        icon: "thermometer.high",
                        tint: FlagshipPalette.amber,
                        title: isKo ? "과열 차단 임계 온도" : "Heat Cutoff Temperature",
                        valueLabel: String(format: "%.0f°C", viewModel.chargeConfig.heatLimitCelsius),
                        value: Binding(
                            get: { viewModel.chargeConfig.heatLimitCelsius },
                            set: { val in
                                var c = viewModel.chargeConfig
                                c.heatLimitCelsius = val.rounded()
                                viewModel.applyChargeConfig(c)
                            }
                        ),
                        range: 34...44,
                        step: 1
                    )
                }

                HStack(spacing: 8) {
                    Action(
                        "bolt.fill",
                        viewModel.chargeConfig.topUpActive
                            ? (isKo ? "Top Up 중지" : "Stop Top Up")
                            : (isKo ? "원클릭 Top Up (100%)" : "One-Click Top Up (100%)"),
                        kind: viewModel.chargeConfig.topUpActive ? .primary : .selected
                    ) {
                        viewModel.toggleTopUp()
                        appState.showToast(
                            viewModel.chargeConfig.topUpActive
                                ? (isKo ? "100% 급속 충전(Top Up) 시작" : "Top Up to 100% enabled")
                                : (isKo ? "충전 상한 \(viewModel.chargeConfig.limitPercent)% 복귀" : "Returned to \(viewModel.chargeConfig.limitPercent)% limit")
                        )
                    }

                    Spacer()

                    if !snap.smcCapability.canWrite {
                        Text(isKo ? "비특권 실행: 상한 도달 알림 + macOS 최적 충전 폴백"
                             : "Unprivileged: limit alert + macOS Optimized Charging fallback")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.quiet)
                    }
                }
            }

            LazyVGrid(columns: twoCols, spacing: 12) {
                FlagshipSectionCard(
                    title: isKo ? "시스템 소비전력 추이 (60샘플)" : "System Load History (60 samples)",
                    icon: "waveform.path.ecg",
                    tint: FlagshipPalette.primary,
                    headerTrailing: {
                        Text(String(format: "%.1f W", snap.powerFlow.systemLoadWatts))
                            .font(M.Fonts.metric)
                            .foregroundStyle(FlagshipPalette.primary)
                    }
                ) {
                    PowerTrendMiniCanvas(values: snap.powerHistoryWatts, color: FlagshipPalette.primary, minFloor: 0, unit: "W")
                        .frame(height: 76)
                }

                FlagshipSectionCard(
                    title: isKo ? "배터리 온도 추이 (60샘플)" : "Battery Temperature History",
                    icon: "thermometer.medium",
                    tint: FlagshipPalette.amber,
                    headerTrailing: {
                        Text(String(format: "%.1f°C", snap.temperatureC))
                            .font(M.Fonts.metric)
                            .foregroundStyle(FlagshipPalette.amber)
                    }
                ) {
                    PowerTrendMiniCanvas(values: snap.tempHistoryC, color: FlagshipPalette.amber, minFloor: 20, unit: "°C")
                        .frame(height: 76)
                }
            }
        }
    }

    // MARK: - Tab 2: Smart Keep Awake & Conditional Triggers & Drive Alive

    private var keepAwakeAndTriggersTab: some View {
        let snap = viewModel.snapshot
        let timers: [(String, Int)] = [
            (isKo ? "끄기" : "Off", -1),
            ("15m", 15),
            ("30m", 30),
            ("1h", 60),
            ("3h", 180),
            (isKo ? "무제한" : "Forever", 0)
        ]

        return VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "수동 잠자기 방지 타이머 (IOPMAssertion)" : "Quick Keep Awake Timer (IOPMAssertion)",
                icon: "cup.and.saucer.fill",
                tint: FlagshipPalette.primary,
                headerTrailing: {
                    StatusPill(
                        label: snap.keepAwakeActive ? (isKo ? "활성" : "Active") : (isKo ? "꺼짐" : "Off"),
                        tone: snap.keepAwakeActive ? .ok : .neutral
                    )
                }
            ) {
                FlowChipLayout(spacing: 8, rowSpacing: 8) {
                    ForEach(timers, id: \.0) { item in
                        let isOffBtn = item.1 == -1
                        Action(
                            isOffBtn ? "moon.zzz.fill" : "bolt.fill",
                            item.0,
                            kind: (!isOffBtn && snap.keepAwakeActive && snap.awakeRemainingMinutes == item.1) ? .primary : (isOffBtn && !snap.keepAwakeActive ? .selected : .soft)
                        ) {
                            if isOffBtn {
                                viewModel.setKeepAwake(enabled: false)
                            } else {
                                viewModel.setKeepAwake(enabled: true, minutes: item.1)
                            }
                        }
                    }
                }

                FlagshipToggleRow(
                    icon: "display",
                    tint: FlagshipPalette.secondary,
                    title: isKo ? "화면만 절전 · 시스템 작업 유지" : "Allow Display Sleep (Keep System Awake)",
                    subtitle: isKo ? "긴 Xcode 빌드·대용량 업로드 중 화면은 끄고 프로세스만 깨워둡니다."
                        : "Lets display turn off while keeping builds and uploads alive.",
                    isOn: $viewModel.allowDisplaySleepOnly
                ) { _ in
                    if viewModel.snapshot.keepAwakeActive {
                        viewModel.setKeepAwake(enabled: true, minutes: viewModel.snapshot.awakeRemainingMinutes)
                    }
                }
            }

            // Conditional Trigger Builder (Amphetamine)
            FlagshipSectionCard(
                title: isKo ? "조건부 스마트 잠자기 방지 트리거 빌더" : "Conditional Keep Awake Trigger Builder",
                icon: "bolt.badge.automatic",
                tint: FlagshipPalette.indigo,
                headerTrailing: {
                    if !snap.activeTriggerNames.isEmpty {
                        StatusPill(
                            label: isKo ? "트리거 \(snap.activeTriggerNames.count)개 동작 중" : "\(snap.activeTriggerNames.count) triggers active",
                            tone: .ok
                        )
                    }
                }
            ) {
                if viewModel.triggerRules.isEmpty {
                    Text(isKo ? "특정 앱 실행, AC 전원 연결, 배터리 잔량, 외장 모니터 연결 조건에 따라 자동으로 잠자기를 방지합니다."
                         : "Automatically keep your Mac awake when chosen apps run, on AC power, above a battery floor, or with external displays.")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                } else {
                    VStack(spacing: 6) {
                        ForEach(viewModel.triggerRules) { rule in
                            let isMatched = snap.activeTriggerNames.contains(rule.name)
                            HStack(spacing: 10) {
                                Glyph(iconForTrigger(rule.kind), 14)
                                    .foregroundStyle(isMatched ? M.ok : FlagshipPalette.indigo)
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 6) {
                                        Text(rule.name)
                                            .font(M.Fonts.body)
                                            .fontWeight(.medium)
                                            .foregroundStyle(M.ink)
                                        if isMatched {
                                            StatusPill(label: isKo ? "동작 중" : "Matched", tone: .ok)
                                        }
                                    }
                                    Text(rule.allowDisplaySleep ? (isKo ? "화면 절전 허용 · 시스템 유지" : "Display sleep allowed") : (isKo ? "화면+시스템 유지" : "Display + System awake"))
                                        .font(M.Fonts.caption)
                                        .foregroundStyle(M.quiet)
                                }
                                Spacer()
                                Button {
                                    viewModel.toggleTriggerRule(rule.id)
                                } label: {
                                    ModivSwitch(isOn: rule.enabled)
                                }
                                .buttonStyle(.plain)
                                Tool("trash", isKo ? "규칙 삭제" : "Delete Rule", side: 24) {
                                    viewModel.deleteTriggerRule(rule.id)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(M.over, in: M.shape(11))
                        }
                    }
                }

                // Inline Add Trigger Form
                VStack(alignment: .leading, spacing: 10) {
                    Text(isKo ? "새 자동 트리거 추가" : "Add Conditional Trigger")
                        .font(M.Fonts.label)
                        .fontWeight(.semibold)
                        .foregroundStyle(M.ink)

                    FlagshipTabBar(items: KeepAwakeTriggerKind.allCases, selection: $viewModel.newRuleKind) { kind in
                        labelForTrigger(kind)
                    }

                    if viewModel.newRuleKind == .appRunning {
                        Field(
                            hint: isKo ? "앱 번들 ID (예: com.apple.dt.Xcode)" : "App Bundle ID (e.g. com.apple.dt.Xcode)",
                            value: $viewModel.newRuleAppBundleID,
                            icon: "app.badge"
                        )
                        let quickApps = runningRegularApps().prefix(5)
                        if !quickApps.isEmpty {
                            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                                ForEach(Array(quickApps), id: \.bundleID) { app in
                                    Action("plus", app.name, kind: viewModel.newRuleAppBundleID == app.bundleID ? .selected : .soft) {
                                        viewModel.newRuleAppBundleID = app.bundleID
                                    }
                                }
                            }
                        }
                    } else if viewModel.newRuleKind == .batteryAbove {
                        FlagshipSliderRow(
                            icon: "battery.50percent",
                            tint: FlagshipPalette.secondary,
                            title: isKo ? "최소 배터리 잔량 조건" : "Minimum Battery Percent",
                            valueLabel: "\(Int(viewModel.newRuleMinBattery))%",
                            value: $viewModel.newRuleMinBattery,
                            range: 15...90,
                            step: 5
                        )
                    }

                    HStack(spacing: 10) {
                        Button {
                            viewModel.newRuleAllowDisplaySleep.toggle()
                        } label: {
                            HStack(spacing: 6) {
                                Glyph(viewModel.newRuleAllowDisplaySleep ? "checkmark.circle.fill" : "circle", 14)
                                    .foregroundStyle(viewModel.newRuleAllowDisplaySleep ? FlagshipPalette.primary : M.quiet)
                                Text(isKo ? "이 트리거에서 화면 절전 허용" : "Allow display sleep for this rule")
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.sub)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Primary(title: isKo ? "트리거 추가" : "Add Trigger", icon: "plus") {
                            viewModel.addTriggerRule(lang: appState.lang)
                            appState.showToast(isKo ? "자동 잠자기 방지 트리거가 추가되었습니다" : "Added Keep Awake trigger")
                        }
                    }
                }
                .padding(12)
                .background(M.over, in: M.shape(13))
            }

            // Drive Alive Panel
            FlagshipSectionCard(
                title: isKo ? "외장 디스크 Drive Alive (절전 스핀다운 방지)" : "Drive Alive (Prevent External Disk Spin-Down)",
                icon: "externaldrive.fill",
                tint: FlagshipPalette.cyan,
                headerTrailing: {
                    Action("wave.3.right", isKo ? "지금 핑" : "Ping Now", kind: .soft) {
                        let count = viewModel.pingDriveAliveNow()
                        appState.showToast(isKo ? "외장 볼륨 \(count)개 경량 핑 완료 (쓰기 0B)" : "Pinged \(count) external volumes (0B written)")
                    }
                }
            ) {
                FlagshipToggleRow(
                    icon: "externaldrive.badge.checkmark",
                    tint: FlagshipPalette.cyan,
                    title: isKo ? "외장 HDD/SSD 주기적 읽기 전용 핑 활성화" : "Enable Read-Only External Volume Keep-Alive",
                    subtitle: isKo ? "4분마다 statfs 경량 메타 조회로 외장 드라이브 절전 끊김을 방지합니다(쓰기 0)."
                        : "Runs lightweight read-only statfs every 4 min with zero disk writes.",
                    isOn: Binding(
                        get: { viewModel.driveAliveEnabled },
                        set: { viewModel.updateDriveAlive(enabled: $0, paths: viewModel.selectedDriveVolumes) }
                    )
                )

                if viewModel.mountedExternalVolumes.isEmpty {
                    Text(isKo ? "현재 연결된 외장 볼륨이 없습니다. USB/Thunderbolt 드라이브를 연결하면 여기에 표시됩니다."
                         : "No external volumes mounted. Connect a USB or Thunderbolt drive to select it here.")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                } else {
                    VStack(spacing: 6) {
                        ForEach(viewModel.mountedExternalVolumes, id: \.self) { path in
                            let selected = viewModel.selectedDriveVolumes.contains(path)
                            HStack(spacing: 8) {
                                Button {
                                    var next = viewModel.selectedDriveVolumes
                                    if selected { next.remove(path) } else { next.insert(path) }
                                    viewModel.updateDriveAlive(enabled: viewModel.driveAliveEnabled, paths: next)
                                } label: {
                                    Glyph(selected ? "checkmark.circle.fill" : "circle", 15)
                                        .foregroundStyle(selected ? FlagshipPalette.cyan : M.quiet)
                                }
                                .buttonStyle(.plain)
                                Text(path)
                                    .font(M.Fonts.label)
                                    .foregroundStyle(M.ink)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(M.over, in: M.shape(10))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Battery Diagnostics & Calibration Guide

    private var diagnosticsTab: some View {
        let snap = viewModel.snapshot
        let rows: [(String, String, String)] = [
            (isKo ? "충전량" : "Charge Level", "\(snap.percentage)%", "battery.100percent"),
            (isKo ? "배터리 건강도" : "Health", "\(snap.healthPercent)%", "heart.fill"),
            (isKo ? "충전 사이클 수" : "Cycle Count", "\(snap.cycleCount)", "arrow.triangle.2.circlepath"),
            (isKo ? "현재 실측 용량" : "Current Capacity", "\(snap.currentCapacityMah) mAh", "bolt.batteryblock"),
            (isKo ? "최대 충전 용량" : "Full Charge Capacity", "\(snap.maxCapacityMah) mAh", "battery.75percent"),
            (isKo ? "공장 설계 용량" : "Design Capacity", "\(snap.designCapacityMah) mAh", "wrench"),
            (isKo ? "실시간 전압" : "Voltage", "\(snap.voltageMv) mV", "bolt.fill"),
            (isKo ? "실시간 전류" : "Instant Amperage", "\(snap.amperageMa) mA", "waveform"),
            (isKo ? "배터리 온도" : "Battery Temperature", String(format: "%.1f°C", snap.temperatureC), "thermometer.medium"),
            (isKo ? "어댑터 정격 출력" : "Adapter Rating", snap.adapterWatts > 0 ? "\(snap.adapterWatts) W" : (isKo ? "미연결" : "Unplugged"), "powerplug.fill"),
            (isKo ? "AppleSMC 읽기 / 쓰기" : "AppleSMC Read / Write", "\(snap.smcCapability.canRead ? "OK" : "NO") / \(snap.smcCapability.canWrite ? "OK" : "Fallback")", "cpu"),
            (isKo ? "macOS 저전력 모드" : "Low Power Mode", snap.isLowPowerModeEnabled ? "ON" : "OFF", "leaf.arrow.circlepath")
        ]
        let cols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: compact ? 1 : 2)

        return VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "AppleSmartBattery 정밀 텔레메트리" : "AppleSmartBattery Precision Telemetry",
                icon: "list.clipboard.fill",
                tint: FlagshipPalette.primary
            ) {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        FlagshipMetricRow(label: row.0, value: row.1, icon: row.2, tint: FlagshipPalette.primary)
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "리튬이온 배터리 보정(Calibration) 가이드" : "Battery Calibration Guide",
                icon: "checkmark.seal.fill",
                tint: FlagshipPalette.secondary
            ) {
                let steps: [(String, String)] = isKo
                    ? [
                        ("1단계 · Top Up 100%", "월 1회 '원클릭 Top Up (100%)'을 눌러 100% 도달 후 1시간 유지합니다."),
                        ("2단계 · 자연 방전 15%", "어댑터를 분리하고 일상 작업으로 15~20% 구간까지 자연 방전합니다."),
                        ("3단계 · 상한 80% 복귀", "다시 100%까지 완충한 뒤 상한 가드(80% · 세일링 5%)로 되돌립니다.")
                    ]
                    : [
                        ("Step 1 · Top Up to 100%", "Once a month, enable Top Up to reach 100% and hold for 1 hour."),
                        ("Step 2 · Discharge to 15%", "Unplug AC power and discharge naturally down to 15-20%."),
                        ("Step 3 · Re-arm 80% Limit", "Charge back up and re-enable the 80% limit with 5% sailing delta.")
                    ]
                VStack(spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, st in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(M.Fonts.metric)
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(FlagshipPalette.secondary, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(st.0).font(M.Fonts.label).fontWeight(.semibold).foregroundStyle(M.ink)
                                Text(st.1).font(M.Fonts.caption).foregroundStyle(M.sub)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(M.over, in: M.shape(11))
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func iconForTrigger(_ kind: KeepAwakeTriggerKind) -> String {
        switch kind {
        case .appRunning: return "app.badge"
        case .onACPower: return "powerplug.fill"
        case .batteryAbove: return "battery.75percent"
        case .externalDisplayConnected: return "display.2"
        }
    }

    private func labelForTrigger(_ kind: KeepAwakeTriggerKind) -> String {
        switch kind {
        case .appRunning: return isKo ? "앱 실행" : "App Running"
        case .onACPower: return isKo ? "AC 전원" : "AC Power"
        case .batteryAbove: return isKo ? "배터리 %" : "Battery %"
        case .externalDisplayConnected: return isKo ? "외장 모니터" : "Ext Display"
        }
    }

    private func formatMinutes(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 { return isKo ? "\(h)시간 \(m)분 남음" : "\(h)h \(m)m left" }
        return isKo ? "\(m)분 남음" : "\(m)m left"
    }

    private func runningRegularApps() -> [(name: String, bundleID: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (String, String)? in
                guard let name = app.localizedName, let bid = app.bundleIdentifier, bid != Bundle.main.bundleIdentifier else {
                    return nil
                }
                return (name, bid)
            }
    }
}

// MARK: - Popover Compact View (376x590)

struct PowerPopoverCompactView: View {
    @ObservedObject var viewModel: PowerViewModel
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        let snap = viewModel.snapshot

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Glyph(snap.isCharging ? "battery.100percent.bolt" : "battery.75percent", 16)
                            .foregroundStyle(FlagshipPalette.primary)
                        Text("\(snap.percentage)%")
                            .font(.system(size: 20, weight: .bold).monospacedDigit())
                            .foregroundStyle(M.ink)
                        Spacer()
                        StatusPill(
                            label: String(format: "%.1f W · %.1f°C", snap.powerFlow.systemLoadWatts, snap.temperatureC),
                            tone: .accent
                        )
                    }
                    HStack(spacing: 10) {
                        Text(String(format: "AC %.1fW", snap.powerFlow.adapterInputWatts))
                        Text(String(format: "Bat %+.1fW", snap.powerFlow.batteryNetWatts))
                        Spacer()
                        Text("\(isKo ? "건강도" : "Health") \(snap.healthPercent)%")
                    }
                    .font(M.Fonts.caption.monospacedDigit())
                    .foregroundStyle(M.sub)
                }
                .padding(12)
                .background(M.cell, in: M.shape(14))

                FlagshipToggleRow(
                    icon: "shield.lefthalf.filled",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "충전 상한 \(viewModel.chargeConfig.limitPercent)% 가드" : "Charge Limit \(viewModel.chargeConfig.limitPercent)%",
                    subtitle: isKo ? snap.chargeGuard.statusMessageKo : snap.chargeGuard.statusMessageEn,
                    isOn: Binding(
                        get: { viewModel.chargeConfig.enabled },
                        set: { next in
                            var c = viewModel.chargeConfig
                            c.enabled = next
                            viewModel.applyChargeConfig(c)
                        }
                    )
                )

                Action(
                    "bolt.fill",
                    viewModel.chargeConfig.topUpActive ? (isKo ? "Top Up 중지" : "Stop Top Up") : (isKo ? "원클릭 Top Up (100%)" : "Top Up to 100%"),
                    kind: viewModel.chargeConfig.topUpActive ? .primary : .selected,
                    expand: true
                ) {
                    viewModel.toggleTopUp()
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(isKo ? "스마트 잠자기 방지" : "Keep Awake")
                            .font(M.Fonts.label).fontWeight(.semibold).foregroundStyle(M.ink)
                        Spacer()
                        StatusPill(
                            label: snap.keepAwakeActive ? (isKo ? "활성" : "Active") : (isKo ? "꺼짐" : "Off"),
                            tone: snap.keepAwakeActive ? .ok : .neutral
                        )
                    }
                    HStack(spacing: 6) {
                        Action("", isKo ? "끄기" : "Off", kind: snap.keepAwakeActive ? .soft : .selected, expand: true) {
                            viewModel.setKeepAwake(enabled: false)
                        }
                        Action("", "15m", kind: .soft, expand: true) {
                            viewModel.setKeepAwake(enabled: true, minutes: 15)
                        }
                        Action("", "1h", kind: .soft, expand: true) {
                            viewModel.setKeepAwake(enabled: true, minutes: 60)
                        }
                        Action("", isKo ? "계속" : "On", kind: .soft, expand: true) {
                            viewModel.setKeepAwake(enabled: true, minutes: 0)
                        }
                    }
                }
                .padding(11)
                .background(M.cell, in: M.shape(14))
            }
        }
        .onAppear { viewModel.onStudioAppear(host: host) }
        .onDisappear { viewModel.onStudioDisappear() }
    }
}
