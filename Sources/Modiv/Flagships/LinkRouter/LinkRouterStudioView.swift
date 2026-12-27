import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - LinkRouterFlagshipModule (#21 OpenIn + Choosy + Velja Replacement)

@MainActor
public struct LinkRouterFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.linkRouterID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(LinkRouterStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(LinkRouterPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let count = LinkRouterBroker.shared.currentRules().filter(\.enabled).count
        return "링크 · \(count)규칙"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        LinkRouterBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        LinkRouterBroker.shared.onPersistRules = { json in
            try? vault.setKV(pluginID: pid, key: "linkrouter_rules_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "linkrouter_rules_json"), !json.isEmpty {
            LinkRouterBroker.shared.importRulesJSON(json)
        }
    }

    public func suspend() {}
    public func teardown() { LinkRouterBroker.shared.teardown() }
}

struct LinkRouterStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var browsers: [InstalledBrowser] = LinkRouterBroker.shared.discoverInstalledBrowsers()
    @State private var rules: [LinkRouteRule] = LinkRouterBroker.shared.currentRules()
    @State private var history: [LinkRouteResult] = LinkRouterBroker.shared.recentHistory(limit: 15)
    @State private var testURL: String = "https://github.com/apple/swift?utm_source=newsletter&fbclid=xyz123"
    @State private var lastResult: LinkRouteResult?
    @State private var newRuleName: String = ""
    @State private var newPattern: String = ""
    @State private var newMatchKind: LinkMatchKind = .domainSuffix
    @State private var newTargetBundleID: String = "com.apple.Safari"

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "globe",
                        tint: M.accent,
                        title: isKo ? "감지된 브라우저" : "Browsers",
                        value: "\(browsers.count)",
                        subtitle: browsers.prefix(3).map(\.name).joined(separator: " · ")
                    )
                    FlagshipKPITile(
                        icon: "arrow.triangle.branch",
                        tint: M.ok,
                        title: isKo ? "활성 라우팅 규칙" : "Routing Rules",
                        value: "\(rules.filter(\.enabled).count)",
                        subtitle: isKo ? "30+ 트래커 자동 세탁" : "30+ trackers stripped"
                    )
                }

                // URL 세탁 & 라우팅 시뮬레이터
                FlagshipSectionCard(
                    title: isKo ? "실시간 URL 트래커 세탁 · 라우팅 테스트 (Velja / OpenIn 대체)" : "Live URL Cleaner & Route Tester",
                    icon: "sparkles",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField("https://...", text: $testURL)
                                .textFieldStyle(.roundedBorder)
                            Action("wand.and.stars", isKo ? "세탁 · 라우팅" : "Test Route", kind: .primary) {
                                lastResult = LinkRouterBroker.shared.resolveRoute(urlString: testURL)
                            }
                            Action("arrow.up.right.square", isKo ? "열기" : "Open", kind: .soft) {
                                lastResult = LinkRouterBroker.shared.openRoutedURL(testURL)
                            }
                        }
                        if let res = lastResult {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    StatusPill(label: res.matchedRuleName, tone: .accent)
                                    StatusPill(label: res.targetBundleID, tone: .neutral)
                                    if !res.strippedParams.isEmpty {
                                        StatusPill(label: isKo ? "트래커 \(res.strippedParams.count)건 제거" : "\(res.strippedParams.count) stripped", tone: .ok)
                                    }
                                }
                                Text(res.cleanedURL)
                                    .font(M.Fonts.mono(11))
                                    .foregroundStyle(M.ink)
                                    .textSelection(.enabled)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(M.over, in: M.shape(10))
                        }
                    }
                }

                // 도메인 라우팅 규칙 목록 + 생성 빌더
                FlagshipSectionCard(
                    title: isKo ? "도메인별 브라우저 라우팅 규칙" : "Domain Routing Rules",
                    icon: "list.bullet.rectangle",
                    tint: FlagshipPalette.indigo
                ) {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(isKo ? "규칙명" : "Name", text: $newRuleName)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 130)
                            TextField(isKo ? "도메인/패턴 (예: notion.so)" : "Domain/pattern", text: $newPattern)
                                .textFieldStyle(.roundedBorder)
                            Picker("", selection: $newMatchKind) {
                                ForEach(LinkMatchKind.allCases) { k in Text(k.titleKo).tag(k) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 110)
                            Picker("", selection: $newTargetBundleID) {
                                ForEach(browsers) { b in Text(b.name).tag(b.bundleID) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 130)
                            Action("plus", isKo ? "추가" : "Add", kind: .primary) {
                                let pat = newPattern.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !pat.isEmpty else { return }
                                let rule = LinkRouteRule(
                                    name: newRuleName.isEmpty ? pat : newRuleName,
                                    pattern: pat,
                                    matchKind: newMatchKind,
                                    targetBundleID: newTargetBundleID
                                )
                                rules.insert(rule, at: 0)
                                LinkRouterBroker.shared.setRules(rules)
                                newRuleName = ""
                                newPattern = ""
                                appState.showToast(isKo ? "새 링크 라우팅 규칙을 추가했습니다" : "Added routing rule")
                            }
                        }

                        ForEach(Array(rules.enumerated()), id: \.element.id) { idx, rule in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rule.name).font(M.Fonts.title).foregroundStyle(M.ink)
                                    Text("\(rule.pattern)  ->  \(rule.targetBundleID)")
                                        .font(M.Fonts.mono(10.5))
                                        .foregroundStyle(M.sub)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button {
                                    rules[idx].enabled.toggle()
                                    LinkRouterBroker.shared.setRules(rules)
                                } label: {
                                    ModivSwitch(isOn: rule.enabled)
                                }
                                .buttonStyle(.plain)
                                Button {
                                    rules.removeAll { $0.id == rule.id }
                                    LinkRouterBroker.shared.setRules(rules)
                                } label: {
                                    Glyph("trash", 11).foregroundStyle(M.sub)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(10)
                            .background(M.over, in: M.shape(10))
                        }
                    }
                }

                // 최근 라우팅 기록
                FlagshipSectionCard(
                    title: isKo ? "최근 라우팅 · 트래커 세탁 기록" : "Recent Routing History",
                    icon: "clock.arrow.circlepath",
                    tint: M.ok
                ) {
                    if history.isEmpty {
                        Text(isKo ? "위에서 URL을 테스트하거나 링크를 열면 최근 세탁 기록이 표시됩니다." : "Test or open a URL above to see history.")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(history.prefix(10)) { item in
                                HStack(spacing: 8) {
                                    StatusPill(label: item.matchedRuleName, tone: .accent)
                                    Text(item.cleanedURL).font(M.Fonts.mono(10.5)).foregroundStyle(M.ink).lineLimit(1)
                                    Spacer()
                                    if !item.strippedParams.isEmpty {
                                        StatusPill(label: "-\(item.strippedParams.count)", tone: .ok)
                                    }
                                    Button {
                                        ClipboardProBroker.shared.copyPlainString(item.cleanedURL)
                                        appState.showToast(isKo ? "세탁된 URL을 복사했습니다" : "Copied cleaned URL")
                                    } label: {
                                        Glyph("doc.on.clipboard", 11).foregroundStyle(M.sub)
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
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            browsers = LinkRouterBroker.shared.discoverInstalledBrowsers()
            if let first = browsers.first { newTargetBundleID = first.bundleID }
            rules = LinkRouterBroker.shared.currentRules()
            history = LinkRouterBroker.shared.recentHistory(limit: 15)
        }
    }
}

struct LinkRouterPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("arrow.triangle.branch", 15).foregroundStyle(M.accent)
                Text(isKo ? "스마트 링크 라우터" : "Link Router").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            Action("wand.and.stars", isKo ? "클립보드 URL 트래커 세탁 후 열기" : "Clean & Open Clipboard URL", kind: .primary, expand: true) {
                let raw = NSPasteboard.general.string(forType: .string) ?? ""
                if raw.hasPrefix("http") {
                    let res = LinkRouterBroker.shared.openRoutedURL(raw)
                    appState.showToast(isKo ? "트래커 \(res.strippedParams.count)건 제거 후 열기 완료" : "Opened cleaned URL")
                } else {
                    appState.showToast(isKo ? "클립보드에 URL이 없습니다" : "No URL in clipboard")
                }
            }
        }
        .padding(14)
    }
}
