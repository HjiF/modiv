import AppKit
import Foundation
import ModivBrokers
import ModivCore
import SwiftUI

enum StatsStudioTab: String, CaseIterable, Hashable {
    case overview
    case coresPower
    case networkDisk
    case processesSpecs

    func label(lang: ResolvedLanguage) -> String {
        let isKo = lang == .ko
        switch self {
        case .overview: return isKo ? "대시보드" : "Overview"
        case .coresPower: return isKo ? "코어 · 전력" : "Cores & Power"
        case .networkDisk: return isKo ? "네트워크 · SSD" : "Network & SSD"
        case .processesSpecs: return isKo ? "프로세스 · 스펙" : "Processes & Specs"
        }
    }
}

enum StatsProcessSort: String, CaseIterable, Hashable {
    case memory
    case cpu
    case energy

    func label(lang: ResolvedLanguage) -> String {
        let isKo = lang == .ko
        switch self {
        case .memory: return isKo ? "메모리순" : "Memory"
        case .cpu: return isKo ? "CPU순" : "CPU"
        case .energy: return isKo ? "에너지순" : "Energy"
        }
    }
}

enum StatsMenuBarMetric: String, CaseIterable, Hashable {
    case cpuMem = "cpu_mem"
    case cpuOnly = "cpu_only"
    case powerTemp = "power_temp"
    case netSpeed = "net_speed"

    func label(lang: ResolvedLanguage) -> String {
        let isKo = lang == .ko
        switch self {
        case .cpuMem: return isKo ? "CPU + 메모리" : "CPU + RAM"
        case .cpuOnly: return isKo ? "CPU + P/E" : "CPU + P/E"
        case .powerTemp: return isKo ? "전력 + 온도" : "Power + Temp"
        case .netSpeed: return isKo ? "네트워크 속도" : "Network I/O"
        }
    }
}

/// `#2 시스템 모니터 프로(modiv.stats)` 메인 액터 뷰모델.
/// DemandDrivenScheduler 3계층(foreground 1Hz, menuBar 3s, idle 0-Polling) 및
/// HardwarePrivacyMonitor(0-Polling 리스너)를 통합 관리하고 설정은 VaultStorage KV에만 저장한다.
@MainActor
final class StatsViewModel: ObservableObject {
    static let shared = StatsViewModel()

    @Published var snapshot: MachTelemetrySnapshot
    @Published var privacy: HardwarePrivacySnapshot
    @Published var selectedTab: StatsStudioTab = .overview
    @Published var processSort: StatsProcessSort = .memory
    @Published var processSearch: String = ""
    @Published var menuBarMetric: StatsMenuBarMetric = .cpuMem
    @Published var privacyAlertEnabled: Bool = true
    @Published var sampleIntervalSec: Double = 1.0
    @Published var privacyBannerDismissed: Bool = false

    private weak var boundHost: PluginHost?
    private let telemetry: MachTelemetryBroker
    private let privacyMonitor: HardwarePrivacyMonitor
    private let scheduler: DemandDrivenScheduler
    private var isActivated = false
    private var cachedMenuBarSummary: String = "CPU --%"

    private static let pluginID = FlagshipCatalog.statsID

    init(
        telemetry: MachTelemetryBroker = .shared,
        privacyMonitor: HardwarePrivacyMonitor = .shared,
        scheduler: DemandDrivenScheduler = .shared
    ) {
        self.telemetry = telemetry
        self.privacyMonitor = privacyMonitor
        self.scheduler = scheduler
        let initial = telemetry.snapshot()
        self.snapshot = initial
        self.privacy = privacyMonitor.snapshot()
        self.cachedMenuBarSummary = Self.formatSummary(
            snap: initial,
            privacy: self.privacy,
            metric: .cpuMem
        )
    }

    // MARK: - Flagship Lifecycle

    func activate(host: PluginHost) {
        boundHost = host
        loadSettingsFromVault(host: host)

        guard !isActivated else { return }
        isActivated = true
        registerSchedulerJobs()
        if privacyAlertEnabled {
            startPrivacyListener()
        }
        refreshFullSnapshotAsync()
    }

    func suspend() {
        isActivated = false
        scheduler.unregister(owner: Self.pluginID)
        privacyMonitor.stopMonitoring()
    }

    func teardown() {
        isActivated = false
        scheduler.unregister(owner: Self.pluginID)
        privacyMonitor.stopMonitoring()
        privacyMonitor.clearEventHistory()
        telemetry.resetHistories()
        boundHost = nil
    }

    func onStudioAppear(host: PluginHost) {
        if !isActivated {
            activate(host: host)
        } else {
            boundHost = host
        }
        scheduler.setActiveForegroundOwner(Self.pluginID)
        refreshFullSnapshotAsync()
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
        telemetry.estimatedCacheBytes() &+ 65_536
    }

    // MARK: - Actions & Vault KV Persistence

    func refreshFullSnapshotAsync() {
        let broker = telemetry
        let privMon = privacyMonitor
        Task { @MainActor [weak self] in
            let (snap, priv) = await Task.detached(priority: .utility) {
                (broker.snapshot(), privMon.snapshot())
            }.value
            guard let self else { return }
            self.snapshot = snap
            self.privacy = priv
            if !priv.isAnyActive {
                self.privacyBannerDismissed = false
            }
            self.cachedMenuBarSummary = Self.formatSummary(
                snap: snap,
                privacy: priv,
                metric: self.menuBarMetric
            )
        }
    }

    func setMenuBarMetric(_ next: StatsMenuBarMetric) {
        menuBarMetric = next
        persistKV(key: "menubar_metrics", value: next.rawValue)
        cachedMenuBarSummary = Self.formatSummary(snap: snapshot, privacy: privacy, metric: next)
    }

    func setPrivacyAlertEnabled(_ enabled: Bool) {
        privacyAlertEnabled = enabled
        persistKV(key: "privacy_alert_enabled", value: enabled ? "true" : "false")
        if enabled {
            startPrivacyListener()
        } else {
            privacyMonitor.stopMonitoring()
        }
    }

    func setSampleInterval(_ seconds: Double) {
        let clamped = min(5.0, max(0.5, seconds))
        sampleIntervalSec = clamped
        persistKV(key: "sample_interval_sec", value: String(format: "%.1f", clamped))
        if isActivated {
            registerSchedulerJobs()
        }
    }

    func terminateProcess(_ entry: ProcessMemoryEntry, force: Bool = false) -> (ok: Bool, detail: String) {
        let res = telemetry.killOwnProcess(pid: entry.pid, force: force)
        let ok = (res["ok"] as? Bool) ?? false
        let err = (res["error"] as? String) ?? ""
        if ok {
            refreshFullSnapshotAsync()
            return (true, entry.name)
        }
        return (false, err.isEmpty ? "failed" : err)
    }

    var filteredSortedProcesses: [ProcessMemoryEntry] {
        let q = processSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = q.isEmpty
            ? snapshot.topProcesses
            : snapshot.topProcesses.filter {
                $0.name.lowercased().contains(q) || String($0.pid).contains(q)
            }
        switch processSort {
        case .memory:
            return base.sorted { $0.memoryMB > $1.memoryMB }
        case .cpu:
            return base.sorted { $0.cpuPercent > $1.cpuPercent }
        case .energy:
            return base.sorted { $0.energyImpact > $1.energyImpact }
        }
    }

    // MARK: - Private Helpers

    private func loadSettingsFromVault(host: PluginHost) {
        if let raw = try? host.vault.getKV(pluginID: Self.pluginID, key: "menubar_metrics"),
           let parsed = StatsMenuBarMetric(rawValue: raw) {
            menuBarMetric = parsed
        }
        if let rawPriv = try? host.vault.getKV(pluginID: Self.pluginID, key: "privacy_alert_enabled") {
            privacyAlertEnabled = (rawPriv != "false")
        }
        if let rawInt = try? host.vault.getKV(pluginID: Self.pluginID, key: "sample_interval_sec"),
           let parsed = Double(rawInt), parsed >= 0.5, parsed <= 5.0 {
            sampleIntervalSec = parsed
        }
    }

    private func persistKV(key: String, value: String) {
        guard let host = boundHost else { return }
        try? host.vault.setKV(pluginID: Self.pluginID, key: key, value: value)
    }

    private func registerSchedulerJobs() {
        scheduler.unregister(owner: Self.pluginID)

        // Foreground active studio: 1Hz full telemetry snapshot
        scheduler.register(
            owner: Self.pluginID,
            tier: .foreground,
            interval: sampleIntervalSec,
            tolerance: 0.15
        ) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshFullSnapshotAsync()
            }
        }

        // MenuBar pinned background: ultra-light path (~0.1ms, E-core coalescing)
        let broker = telemetry
        scheduler.register(
            owner: Self.pluginID,
            tier: .menuBar,
            interval: 3.0,
            tolerance: 0.5
        ) { [weak self] in
            let light = broker.lightSnapshot()
            Task { @MainActor [weak self] in
                guard let self else { return }
                let cpuStr = Int(light.cpuPercent.rounded())
                let memStr = String(format: "%.1fG", light.memoryUsedGB)
                if self.privacyAlertEnabled && self.privacy.isAnyActive {
                    let tag = self.privacy.cameraActive ? "CAM" : "MIC"
                    self.cachedMenuBarSummary = "\(tag) \(cpuStr)% \(memStr)"
                } else {
                    self.cachedMenuBarSummary = "CPU \(cpuStr)% \(memStr)"
                }
            }
        }
    }

    private func startPrivacyListener() {
        privacyMonitor.startMonitoring { [weak self] updated in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let becameActive = updated.isAnyActive && !self.privacy.isAnyActive
                self.privacy = updated
                if becameActive {
                    self.privacyBannerDismissed = false
                }
                self.cachedMenuBarSummary = Self.formatSummary(
                    snap: self.snapshot,
                    privacy: updated,
                    metric: self.menuBarMetric
                )
            }
        }
    }

    private static func formatSummary(
        snap: MachTelemetrySnapshot,
        privacy: HardwarePrivacySnapshot,
        metric: StatsMenuBarMetric
    ) -> String {
        let cpuInt = Int(snap.cpuPercent.rounded())
        if privacy.cameraActive {
            return "CAM · CPU \(cpuInt)%"
        }
        if privacy.microphoneActive {
            return "MIC · CPU \(cpuInt)%"
        }
        switch metric {
        case .cpuMem:
            return String(format: "CPU %d%% %.1fG", cpuInt, snap.memoryUsedGB)
        case .cpuOnly:
            return String(format: "P%d%% E%d%%", Int(snap.pClusterPercent.rounded()), Int(snap.eClusterPercent.rounded()))
        case .powerTemp:
            if let temp = snap.powerThermal.cpuTempC {
                return String(format: "%.1fW %.0f°C", snap.powerThermal.packagePowerW, temp)
            }
            return String(format: "%.1fW %d%%", snap.powerThermal.packagePowerW, cpuInt)
        case .netSpeed:
            return String(format: "D%.1f U%.1f", snap.network.downloadMBps, snap.network.uploadMBps)
        }
    }
}
