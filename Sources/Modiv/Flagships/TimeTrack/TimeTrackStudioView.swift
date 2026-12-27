import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - TimeTrackFlagshipModule (#19 Timing + ActivityWatch Replacement)

@MainActor
public struct TimeTrackFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.timeTrackID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(TimeTrackStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(TimeTrackPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let sum = TimeTrackerBroker.shared.summarize()
        return "집중 · \(sum.focusScore)점"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        TimeTrackerBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        TimeTrackerBroker.shared.onPersistState = { json in
            try? vault.setKV(pluginID: pid, key: "timetrack_state_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "timetrack_state_json"), !json.isEmpty {
            TimeTrackerBroker.shared.importJSON(json)
        }
        TimeTrackerBroker.shared.start()
    }

    public func suspend() {
        TimeTrackerBroker.shared.stop()
    }

    public func teardown() {
        TimeTrackerBroker.shared.teardown()
    }
}

// MARK: - TimeTrackStudioView

struct TimeTrackStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var summary: DailyProductivitySummary = TimeTrackerBroker.shared.summarize()
    @State private var trackingOn: Bool = TimeTrackerBroker.shared.trackingEnabled()
    @State private var rules: [AppCategoryRule] = TimeTrackerBroker.shared.currentRules()
    @State private var newBundlePrefix: String = ""
    @State private var newCategory: ActivityCategory = .coding
    @State private var newProjectTag: String = ""

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "chart.pie.fill",
                        tint: M.accent,
                        title: isKo ? "오늘의 집중 점수" : "Focus Score",
                        value: "\(summary.focusScore)점",
                        subtitle: isKo ? "100% 로컬 자동 분석" : "100% local analytics"
                    )
                    FlagshipKPITile(
                        icon: "clock.fill",
                        tint: M.ok,
                        title: isKo ? "총 활성 시간" : "Active Time",
                        value: formatDuration(summary.totalActiveSeconds),
                        subtitle: isKo ? "딥워크 \(formatDuration(summary.deepWorkSeconds))" : "Deep \(formatDuration(summary.deepWorkSeconds))"
                    )
                }

                FlagshipToggleRow(
                    icon: "record.circle",
                    title: isKo ? "자동 활동 시간 추적 (Timing 대체)" : "Automatic Activity Tracking",
                    subtitle: isKo ? "2분 이상 유휴 시 자동 절단 · 클라우드 전송 0 B" : "Auto-pauses on idle · Zero cloud upload",
                    isOn: Binding(
                        get: { trackingOn },
                        set: { v in
                            trackingOn = v
                            TimeTrackerBroker.shared.setTrackingEnabled(v)
                        }
                    )
                )

                FlagshipSectionCard(
                    title: isKo ? "카테고리별 시간 분포" : "Category Breakdown",
                    icon: "chart.bar.xaxis",
                    tint: FlagshipPalette.indigo
                ) {
                    if summary.categoryTotals.isEmpty {
                        Text(isKo ? "앱을 사용하시면 5초 간격으로 자동 기록됩니다." : "Activity is recorded automatically every 5 seconds.")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(summary.categoryTotals, id: \.category) { row in
                                let ratio = summary.totalActiveSeconds > 0 ? Double(row.seconds) / Double(summary.totalActiveSeconds) : 0
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(row.category.titleKo).font(M.Fonts.label).foregroundStyle(M.ink)
                                        Spacer()
                                        Text("\(formatDuration(row.seconds)) (\(Int((ratio * 100).rounded()))%)")
                                            .font(M.Fonts.metric)
                                            .foregroundStyle(M.accent)
                                    }
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(M.over)
                                            Capsule().fill(M.primaryFill).frame(width: max(6, geo.size.width * ratio))
                                        }
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                    }
                }

                FlagshipSectionCard(
                    title: isKo ? "24시간 활동 타임라인" : "24-Hour Activity Timeline",
                    icon: "clock.badge.checkmark",
                    tint: FlagshipPalette.cyan
                ) {
                    let maxSec = max(60, summary.hourlySeconds.max() ?? 60)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .bottom, spacing: 4) {
                            ForEach(0..<24, id: \.self) { hour in
                                let sec = hour < summary.hourlySeconds.count ? summary.hourlySeconds[hour] : 0
                                let ratio = CGFloat(sec) / CGFloat(maxSec)
                                Capsule()
                                    .fill(sec > 0 ? M.primaryFill : M.over)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: max(4, ratio * 64))
                            }
                        }
                        .frame(height: 68, alignment: .bottom)
                        HStack {
                            Text("00h").font(M.Fonts.mono(9.5)).foregroundStyle(M.sub)
                            Spacer()
                            Text("06h").font(M.Fonts.mono(9.5)).foregroundStyle(M.sub)
                            Spacer()
                            Text("12h").font(M.Fonts.mono(9.5)).foregroundStyle(M.sub)
                            Spacer()
                            Text("18h").font(M.Fonts.mono(9.5)).foregroundStyle(M.sub)
                            Spacer()
                            Text("23h").font(M.Fonts.mono(9.5)).foregroundStyle(M.sub)
                        }
                    }
                }

                FlagshipSectionCard(
                    title: isKo ? "앱별 사용 시간 TOP" : "Top Applications",
                    icon: "app.badge",
                    tint: M.accent
                ) {
                    VStack(spacing: 6) {
                        ForEach(summary.topApps.prefix(8), id: \.appName) { row in
                            HStack {
                                Text(row.appName).font(M.Fonts.label).foregroundStyle(M.ink)
                                StatusPill(label: row.category.titleKo, tone: .neutral)
                                Spacer()
                                Text(formatDuration(row.seconds)).font(M.Fonts.metric).foregroundStyle(M.accent)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(M.over, in: M.shape(9))
                        }
                        HStack {
                            Spacer()
                            Action("doc.on.clipboard", isKo ? "CSV 리포트 복사" : "Copy CSV", kind: .soft) {
                                ClipboardProBroker.shared.copyPlainString(TimeTrackerBroker.shared.exportCSV())
                                appState.showToast(isKo ? "활동 CSV가 클립보드에 복사되었습니다" : "Copied CSV")
                            }
                        }
                    }
                }

                FlagshipSectionCard(
                    title: isKo ? "커스텀 앱 · 프로젝트 분류 규칙" : "Custom App & Project Rules",
                    icon: "tag.fill",
                    tint: FlagshipPalette.indigo
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(isKo ? "번들 ID (예: com.figma.Desktop)" : "Bundle prefix", text: $newBundlePrefix)
                                .textFieldStyle(.roundedBorder)
                            TextField(isKo ? "프로젝트 태그" : "Project tag", text: $newProjectTag)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 140)
                            Picker("", selection: $newCategory) {
                                ForEach(ActivityCategory.allCases) { c in
                                    Text(c.titleKo).tag(c)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 150)
                            Action("plus", isKo ? "추가" : "Add", kind: .primary) {
                                let b = newBundlePrefix.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !b.isEmpty else { return }
                                rules.insert(AppCategoryRule(bundlePrefix: b, category: newCategory, projectTag: newProjectTag.isEmpty ? "커스텀" : newProjectTag), at: 0)
                                TimeTrackerBroker.shared.setRules(rules)
                                newBundlePrefix = ""
                                newProjectTag = ""
                                appState.showToast(isKo ? "분류 규칙이 저장되었습니다" : "Saved category rule")
                            }
                        }
                        ForEach(rules.prefix(6)) { rule in
                            HStack {
                                Text(rule.bundlePrefix).font(M.Fonts.mono(10.5)).foregroundStyle(M.ink).lineLimit(1)
                                StatusPill(label: rule.category.titleKo, tone: .neutral)
                                Text(rule.projectTag).font(M.Fonts.caption).foregroundStyle(M.sub)
                                Spacer()
                                Button {
                                    rules.removeAll { $0.id == rule.id }
                                    TimeTrackerBroker.shared.setRules(rules)
                                } label: {
                                    Glyph("trash", 11).foregroundStyle(M.sub)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(M.over, in: M.shape(8))
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            summary = TimeTrackerBroker.shared.summarize()
            trackingOn = TimeTrackerBroker.shared.trackingEnabled()
            rules = TimeTrackerBroker.shared.currentRules()
        }
    }

    private func formatDuration(_ sec: Int) -> String {
        let h = sec / 3600
        let m = (sec % 3600) / 60
        if h > 0 { return "\(h)시간 \(m)분" }
        return "\(max(0, m))분"
    }
}

struct TimeTrackPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var summary = TimeTrackerBroker.shared.summarize()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("chart.pie.fill", 15).foregroundStyle(M.accent)
                Text(isKo ? "자동 타임 트래커" : "Time Tracker").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
                StatusPill(label: "\(summary.focusScore)점", tone: .ok)
            }
            Text(isKo ? "오늘 활성 \(summary.totalActiveSeconds / 60)분 · 딥워크 \(summary.deepWorkSeconds / 60)분" : "Active \(summary.totalActiveSeconds / 60)m")
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
        }
        .padding(14)
        .onAppear { summary = TimeTrackerBroker.shared.summarize() }
    }
}
