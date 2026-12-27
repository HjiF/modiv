import AppKit
import Foundation

// MARK: - Smart Link & Browser Router Models (OpenIn + Choosy + Velja + Finicky Replacement)

public struct InstalledBrowser: Identifiable, Codable, Sendable, Equatable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String
    public let appPath: String

    public init(bundleID: String, name: String, appPath: String) {
        self.bundleID = bundleID
        self.name = name
        self.appPath = appPath
    }
}

public enum LinkMatchKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case domainSuffix
    case contains
    case regex

    public var id: String { rawValue }
    public var titleKo: String {
        switch self {
        case .domainSuffix: return "도메인 일치"
        case .contains: return "문자열 포함"
        case .regex: return "정규식"
        }
    }
}

public struct LinkRouteRule: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var pattern: String
    public var matchKind: LinkMatchKind
    public var targetBundleID: String
    public var stripTrackers: Bool
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        pattern: String,
        matchKind: LinkMatchKind = .domainSuffix,
        targetBundleID: String,
        stripTrackers: Bool = true,
        enabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.pattern = pattern
        self.matchKind = matchKind
        self.targetBundleID = targetBundleID
        self.stripTrackers = stripTrackers
        self.enabled = enabled
    }

    public static let builtInDefaults: [LinkRouteRule] = [
        LinkRouteRule(name: "개발 · GitHub / Localhost", pattern: "github.com", matchKind: .domainSuffix, targetBundleID: "com.google.Chrome"),
        LinkRouteRule(name: "Google Meet 화상회의", pattern: "meet.google.com", matchKind: .domainSuffix, targetBundleID: "com.google.Chrome"),
        LinkRouteRule(name: "Figma 디자인 링크", pattern: "figma.com", matchKind: .domainSuffix, targetBundleID: "com.figma.Desktop"),
        LinkRouteRule(name: "일반 웹 링크", pattern: ".", matchKind: .contains, targetBundleID: "com.apple.Safari")
    ]
}

public struct LinkRouteResult: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let originalURL: String
    public let cleanedURL: String
    public let strippedParams: [String]
    public let matchedRuleName: String
    public let targetBundleID: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        originalURL: String,
        cleanedURL: String,
        strippedParams: [String],
        matchedRuleName: String,
        targetBundleID: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.originalURL = originalURL
        self.cleanedURL = cleanedURL
        self.strippedParams = strippedParams
        self.matchedRuleName = matchedRuleName
        self.targetBundleID = targetBundleID
        self.timestamp = timestamp
    }
}

// MARK: - LinkRouterBroker

public final class LinkRouterBroker: @unchecked Sendable {
    public static let shared = LinkRouterBroker()

    /// 30+ 대표적인 URL 추적 파라미터 화이트리스트 제거 집합
    public static let trackingParamNames: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id", "utm_reader",
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "ttclid",
        "mc_cid", "mc_eid", "igshid", "si", "ref_src", "ref_url", "mkt_tok",
        "_hsenc", "_hsmi", "vero_id", "vero_conv", "spm", "scm", "oly_anon_id", "oly_enc_id",
        "__s", "rb_clickid", "s_cid", "wickedid", "twclid"
    ]

    private let lock = NSLock()
    private var rules: [LinkRouteRule] = LinkRouteRule.builtInDefaults
    private var defaultBrowserBundleID: String = "com.apple.Safari"
    private var history: [LinkRouteResult] = []

    public var onPersistRules: (@Sendable (String) -> Void)?

    public init() {}

    public func currentRules() -> [LinkRouteRule] {
        lock.lock()
        defer { lock.unlock() }
        return rules
    }

    public func setRules(_ newRules: [LinkRouteRule]) {
        lock.lock()
        rules = newRules
        let cb = onPersistRules
        lock.unlock()
        if let data = try? JSONEncoder().encode(newRules), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
    }

    public func importRulesJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([LinkRouteRule].self, from: data) else { return }
        lock.lock()
        rules = decoded
        lock.unlock()
    }

    public func exportRulesJSON() -> String {
        guard let data = try? JSONEncoder().encode(currentRules()), let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    public func recentHistory(limit: Int = 20) -> [LinkRouteResult] {
        lock.lock()
        defer { lock.unlock() }
        return Array(history.suffix(limit).reversed())
    }

    public func discoverInstalledBrowsers() -> [InstalledBrowser] {
        guard let probeURL = URL(string: "https://example.com") else { return [] }
        let appURLs = NSWorkspace.shared.urlsForApplications(toOpen: probeURL)
        var seen = Set<String>()
        var result: [InstalledBrowser] = []
        for appURL in appURLs {
            guard let bundle = Bundle(url: appURL),
                  let bid = bundle.bundleIdentifier, !seen.contains(bid) else { continue }
            seen.insert(bid)
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? appURL.deletingPathExtension().lastPathComponent
            result.append(InstalledBrowser(bundleID: bid, name: name, appPath: appURL.path))
        }
        return result.sorted { $0.name < $1.name }
    }

    /// URL에서 30종+ 추적 파라미터를 제거하고 정화된 URL과 제거된 파라미터 목록을 반환한다.
    public static func cleanTrackingParameters(urlString: String) -> (cleaned: String, stripped: [String]) {
        guard var comps = URLComponents(string: urlString),
              let items = comps.queryItems, !items.isEmpty else {
            return (urlString, [])
        }
        var kept: [URLQueryItem] = []
        var stripped: [String] = []
        for item in items {
            let lower = item.name.lowercased()
            if trackingParamNames.contains(lower) || lower.hasPrefix("utm_") {
                stripped.append(item.name)
            } else {
                kept.append(item)
            }
        }
        comps.queryItems = kept.isEmpty ? nil : kept
        return (comps.string ?? urlString, stripped)
    }

    /// 규칙 우선순위에 따라 대상 브라우저를 결정하고 URL 트래커를 세탁한다.
    public func resolveRoute(
        urlString: String,
        rules customRules: [LinkRouteRule]? = nil,
        defaultBundleID: String? = nil
    ) -> LinkRouteResult {
        let activeRules = (customRules ?? currentRules()).filter(\.enabled)
        let host = URL(string: urlString)?.host?.lowercased() ?? ""
        let lowerURL = urlString.lowercased()

        var matchedRule: LinkRouteRule?
        for r in activeRules {
            let pat = r.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pat.isEmpty else { continue }
            switch r.matchKind {
            case .domainSuffix:
                let lp = pat.lowercased()
                if host == lp || host.hasSuffix("." + lp) {
                    matchedRule = r
                }
            case .contains:
                if lowerURL.contains(pat.lowercased()) {
                    matchedRule = r
                }
            case .regex:
                if let rx = try? NSRegularExpression(pattern: pat),
                   rx.firstMatch(in: urlString, range: NSRange(urlString.startIndex..., in: urlString)) != nil {
                    matchedRule = r
                }
            }
            if matchedRule != nil { break }
        }

        let shouldStrip = matchedRule?.stripTrackers ?? true
        let cleanRes = shouldStrip ? Self.cleanTrackingParameters(urlString: urlString) : (urlString, [])
        let target = matchedRule?.targetBundleID ?? defaultBundleID ?? defaultBrowserBundleID
        let res = LinkRouteResult(
            originalURL: urlString,
            cleanedURL: cleanRes.0,
            strippedParams: cleanRes.1,
            matchedRuleName: matchedRule?.name ?? "기본 브라우저",
            targetBundleID: target
        )
        lock.lock()
        history.append(res)
        if history.count > 100 { history.removeFirst(history.count - 100) }
        lock.unlock()
        return res
    }

    @discardableResult
    public func openRoutedURL(_ urlString: String) -> LinkRouteResult {
        let res = resolveRoute(urlString: urlString)
        guard let url = URL(string: res.cleanedURL) else { return res }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: res.targetBundleID) {
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
        return res
    }

    public func teardown() {
        lock.lock()
        history.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(12 * 1024 + recentHistory().count * 128)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "linkrouter.clean":
            let url = arguments["url"] ?? ""
            let res = Self.cleanTrackingParameters(urlString: url)
            return ["ok": true, "cleaned": res.cleaned, "stripped_count": res.stripped.count]
        default:
            return ["ok": false, "error": "unknown_linkrouter_command", "command": command]
        }
    }
}
