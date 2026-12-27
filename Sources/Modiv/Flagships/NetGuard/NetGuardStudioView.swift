import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - NetGuardFlagshipModule (#20 Little Snitch + KnockKnock + WiFi Explorer Replacement)

@MainActor
public struct NetGuardFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.netGuardID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(NetGuardStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(NetGuardPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        if let wifi = NetGuardBroker.shared.currentWiFiSnapshot() {
            return "보안 · SNR \(wifi.snrDB)dB"
        }
        return "보안 가드"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        NetGuardBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {}
    public func suspend() {}
    public func teardown() { NetGuardBroker.shared.teardown() }
}

private enum NetGuardTab: String, CaseIterable, Identifiable {
    case connections
    case persistence
    case wifi

    var id: String { rawValue }
    func title(isKo: Bool) -> String {
        switch self {
        case .connections: return isKo ? "외부 연결 감시" : "Outbound Sockets"
        case .persistence: return isKo ? "시작 프로그램 감사" : "Persistence Audit"
        case .wifi: return isKo ? "Wi-Fi 신호 진단" : "Wi-Fi Diagnostics"
        }
    }
}

struct NetGuardStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: NetGuardTab = .connections
    @State private var connections: [NetworkConnectionRow] = []
    @State private var persistence: [PersistenceItem] = []
    @State private var wifi: WiFiDiagnosticsSnapshot? = NetGuardBroker.shared.currentWiFiSnapshot()
    @State private var onlyUnsigned: Bool = false

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FlagshipKPITile(
                    icon: "network",
                    tint: M.accent,
                    title: isKo ? "활성 외부 연결" : "External Sockets",
                    value: "\(connections.filter(\.isExternal).count)",
                    subtitle: isKo ? "프로세스별 실시간 감시" : "Live per-process audit"
                )
                FlagshipKPITile(
                    icon: "shield.lefthalf.filled",
                    tint: persistence.contains(where: { $0.trustLevel == .unsignedWarning }) ? M.warn : M.ok,
                    title: isKo ? "시작 프로그램 감사" : "Persistence Items",
                    value: "\(persistence.count)",
                    subtitle: isKo ? "미서명 \(persistence.filter { $0.trustLevel == .unsignedWarning }.count)건" : "\(persistence.filter { $0.trustLevel == .unsignedWarning }.count) unsigned"
                )
                FlagshipKPITile(
                    icon: "wifi",
                    tint: M.ok,
                    title: isKo ? "Wi-Fi 신호 (SNR)" : "Wi-Fi SNR",
                    value: wifi.map { "\($0.snrDB) dB" } ?? "--",
                    subtitle: wifi?.qualityLabelKo ?? (isKo ? "유선/오프라인" : "Offline")
                )
            }

            HStack(spacing: 6) {
                ForEach(NetGuardTab.allCases) { item in
                    let active = tab == item
                    Button { tab = item } label: {
                        Text(item.title(isKo: isKo))
                            .font(M.Fonts.label)
                            .fontWeight(.semibold)
                            .foregroundStyle(active ? .white : M.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(active ? M.primaryFill : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Action("arrow.clockwise", isKo ? "지금 재스캔" : "Rescan", kind: .soft) { refreshAll(force: true) }
            }

            ScrollView(.vertical, showsIndicators: false) {
                switch tab {
                case .connections:
                    connectionsSection
                case .persistence:
                    persistenceSection
                case .wifi:
                    wifiSection
                }
            }
        }
        .onAppear { refreshAll(force: false) }
    }

    private var connectionsSection: some View {
        FlagshipSectionCard(
            title: isKo ? "프로세스별 활성 외부 네트워크 소켓 (Little Snitch / LuLu 대체)" : "Active Outbound Connections",
            icon: "antenna.radiowaves.left.and.right",
            tint: M.accent
        ) {
            if connections.isEmpty {
                Text(isKo ? "활성 외부 TCP 연결을 스캔하려면 상단 재스캔을 눌러주세요." : "Click Rescan to inspect live sockets.")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
            } else {
                VStack(spacing: 6) {
                    ForEach(connections.prefix(25)) { row in
                        HStack(spacing: 8) {
                            Text(row.processName).font(M.Fonts.label).fontWeight(.semibold).foregroundStyle(M.ink).frame(width: 110, alignment: .leading).lineLimit(1)
                            Text("PID \(row.pid)").font(M.Fonts.mono(10.5)).foregroundStyle(M.sub).frame(width: 68, alignment: .leading)
                            Text(row.remoteEndpoint.isEmpty ? row.localEndpoint : row.remoteEndpoint)
                                .font(M.Fonts.mono(11))
                                .foregroundStyle(M.accent)
                                .lineLimit(1)
                            Spacer()
                            StatusPill(label: row.state, tone: row.isExternal ? .accent : .neutral)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(M.over, in: M.shape(8))
                    }
                }
            }
        }
    }

    private var persistenceSection: some View {
        let filtered = onlyUnsigned ? persistence.filter { $0.trustLevel == .unsignedWarning || $0.trustLevel == .missingBinary } : persistence
        return FlagshipSectionCard(
            title: isKo ? "LaunchAgent · Daemon 코드 서명 감사 (KnockKnock / BlockBlock 대체)" : "Persistence Code-Sign Audit",
            icon: "checkmark.shield.fill",
            tint: FlagshipPalette.indigo
        ) {
            VStack(alignment: .leading, spacing: 8) {
                FlagshipToggleRow(
                    icon: "exclamationmark.triangle.fill",
                    tint: M.warn,
                    title: isKo ? "주의 항목만 보기 (미서명 · 실행 파일 누락)" : "Show Warnings Only",
                    subtitle: isKo ? "Apple 공식 · Developer ID 검증 항목 제외" : "Hide verified binaries",
                    isOn: $onlyUnsigned
                )
                ForEach(filtered.prefix(30)) { item in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label).font(M.Fonts.label).foregroundStyle(M.ink).lineLimit(1)
                            Text(item.executablePath.isEmpty ? item.plistPath : item.executablePath)
                                .font(M.Fonts.mono(10))
                                .foregroundStyle(M.sub)
                                .lineLimit(1)
                        }
                        Spacer()
                        StatusPill(
                            label: item.trustLevel.titleKo,
                            tone: item.trustLevel == .unsignedWarning || item.trustLevel == .missingBinary ? .warn : .ok
                        )
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(M.over, in: M.shape(9))
                }
            }
        }
    }

    private var wifiSection: some View {
        FlagshipSectionCard(
            title: isKo ? "Wi-Fi 스펙트럼 · 보안 등급 진단 (WiFi Explorer 대체)" : "Wi-Fi Diagnostics",
            icon: "wifi",
            tint: M.ok
        ) {
            if let w = wifi {
                VStack(spacing: 8) {
                    FlagshipMetricRow(label: "SSID", value: w.ssid, monospaced: false)
                    FlagshipMetricRow(label: isKo ? "채널 / 대역" : "Channel / Band", value: "Ch \(w.channel) · \(w.bandLabel)")
                    FlagshipMetricRow(label: isKo ? "신호 세기 (RSSI)" : "RSSI", value: "\(w.rssiDBm) dBm")
                    FlagshipMetricRow(label: isKo ? "잡음 (Noise) / SNR" : "Noise / SNR", value: "\(w.noiseDBm) dBm / \(w.snrDB) dB (\(w.qualityLabelKo))")
                    FlagshipMetricRow(label: isKo ? "링크 속도" : "Tx Rate", value: String(format: "%.0f Mbps", w.transmitRateMbps))
                    FlagshipMetricRow(label: isKo ? "보안 등급" : "Security", value: w.securityLabel, monospaced: false)
                }
            } else {
                Text(isKo ? "현재 활성 Wi-Fi 인터페이스가 없습니다." : "No active Wi-Fi interface.")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
            }
        }
    }

    private func refreshAll(force: Bool) {
        wifi = NetGuardBroker.shared.currentWiFiSnapshot()
        DispatchQueue.global(qos: .userInitiated).async {
            let conns = NetGuardBroker.shared.scanActiveConnections(forceRefresh: force)
            let pers = NetGuardBroker.shared.scanPersistence()
            DispatchQueue.main.async {
                connections = conns
                persistence = pers
            }
        }
    }
}

struct NetGuardPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var wifi = NetGuardBroker.shared.currentWiFiSnapshot()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("shield.lefthalf.filled", 15).foregroundStyle(M.accent)
                Text(isKo ? "네트워크 · 보안 가드" : "NetGuard").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
                if let wifi { StatusPill(label: "\(wifi.snrDB) dB", tone: .ok) }
            }
            Text(wifi.map { "\($0.bandLabel) · \($0.securityLabel)" } ?? (isKo ? "로컬 네트워크 대기" : "Standby"))
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
        }
        .padding(14)
        .onAppear { wifi = NetGuardBroker.shared.currentWiFiSnapshot() }
    }
}
