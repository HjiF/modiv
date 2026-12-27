import Foundation
import ModivBrokers

public struct ModuleMetricSnapshot: Identifiable, Sendable, Equatable {
    public let pluginID: String
    public let name: String
    public let runtimeKind: RuntimeKind
    public let memoryBytes: UInt64
    public let latencyMs: Double
    public let totalCalls: UInt64
    public let vaultBytes: UInt64

    public var id: String { pluginID }

    public var memoryMB: Double {
        Double(memoryBytes) / (1024.0 * 1024.0)
    }

    public init(
        pluginID: String,
        name: String,
        runtimeKind: RuntimeKind,
        memoryBytes: UInt64,
        latencyMs: Double,
        totalCalls: UInt64,
        vaultBytes: UInt64
    ) {
        self.pluginID = pluginID
        self.name = name
        self.runtimeKind = runtimeKind
        self.memoryBytes = memoryBytes
        self.latencyMs = latencyMs
        self.totalCalls = totalCalls
        self.vaultBytes = vaultBytes
    }
}

public struct HostTelemetrySummary: Sendable, Equatable {
    public let hostFootprintBytes: UInt64
    public let hostFootprintMB: Double
    public let modules: [ModuleMetricSnapshot]
    public let totalModuleMemoryBytes: UInt64
    public let totalVaultBytes: UInt64

    public init(
        hostFootprintBytes: UInt64,
        modules: [ModuleMetricSnapshot],
        totalVaultBytes: UInt64
    ) {
        self.hostFootprintBytes = hostFootprintBytes
        self.hostFootprintMB = Double(hostFootprintBytes) / (1024.0 * 1024.0)
        self.modules = modules
        self.totalModuleMemoryBytes = modules.reduce(0) { $0 + $1.memoryBytes }
        self.totalVaultBytes = totalVaultBytes
    }
}

public extension RuntimeKind {
    func displayLabel(lang: ResolvedLanguage) -> String {
        switch self {
        case .nativeFlagship: return L10n.t("runtime.native_flagship", lang: lang)
        case .wasm: return L10n.t("runtime.wasm", lang: lang)
        case .script: return L10n.t("runtime.script", lang: lang)
        }
    }
}

public enum ModuleTelemetry {
    public static func collect(
        installed: [String: InstalledPluginRecord],
        vault: VaultStorage,
        brokerHub: NativeBrokerHub = .shared
    ) -> HostTelemetrySummary {
        let footprint = brokerHub.hostFootprintBytes()
        let metrics: [ModuleMetricSnapshot] = installed.values
            .sorted { $0.manifest.name < $1.manifest.name }
            .map { rec in
                let usage = (try? vault.usage(for: rec.id))?.totalBytes ?? 0
                return ModuleMetricSnapshot(
                    pluginID: rec.id,
                    name: rec.manifest.name,
                    runtimeKind: rec.manifest.runtimeKind,
                    memoryBytes: rec.lastMemoryBytes,
                    latencyMs: rec.lastLatencyMs,
                    totalCalls: rec.totalCalls,
                    vaultBytes: usage
                )
            }
        return HostTelemetrySummary(
            hostFootprintBytes: footprint,
            modules: metrics,
            totalVaultBytes: vault.totalVaultBytes()
        )
    }
}
