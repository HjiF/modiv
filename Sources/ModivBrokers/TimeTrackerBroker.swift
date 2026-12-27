import AppKit
import CoreGraphics
import Foundation

// MARK: - Automatic Time Tracker & Focus Analytics Models (Timing + ActivityWatch Replacement)

public enum ActivityCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case coding
    case design
    case writing
    case communication
    case browsing
    case other

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .coding: return "개발 · 엔지니어링"
        case .design: return "디자인 · 크리에이티브"
        case .writing: return "문서 · 기획"
        case .communication: return "커뮤니케이션 · 회의"
        case .browsing: return "웹 리서치"
        case .other: return "기타"
        }
    }

    public var productivityWeight: Double {
        switch self {
        case .coding, .design, .writing: return 1.0
        case .communication: return 0.65
        case .browsing: return 0.50
        case .other: return 0.40
        }
    }
}

public struct ActivitySession: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var bundleID: String
    public var appName: String
    public var category: ActivityCategory
    public var projectTag: String
    public var startedAt: Date
    public var durationSeconds: Int

    public init(
        id: UUID = UUID(),
        bundleID: String,
        appName: String,
        category: ActivityCategory,
        projectTag: String = "일반",
        startedAt: Date = Date(),
        durationSeconds: Int
    ) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.category = category
        self.projectTag = projectTag
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
    }
}

public struct AppCategoryRule: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var bundlePrefix: String
    public var category: ActivityCategory
    public var projectTag: String

    public init(id: UUID = UUID(), bundlePrefix: String, category: ActivityCategory, projectTag: String = "기본") {
        self.id = id
        self.bundlePrefix = bundlePrefix
        self.category = category
        self.projectTag = projectTag
    }

    public static let builtInDefaults: [AppCategoryRule] = [
        AppCategoryRule(bundlePrefix: "com.apple.dt.Xcode", category: .coding, projectTag: "macOS 개발"),
        AppCategoryRule(bundlePrefix: "com.microsoft.VSCode", category: .coding, projectTag: "코드"),
        AppCategoryRule(bundlePrefix: "com.todesktop.230313mzl4w4u92", category: .coding, projectTag: "Cursor"),
        AppCategoryRule(bundlePrefix: "com.apple.Terminal", category: .coding, projectTag: "터미널"),
        AppCategoryRule(bundlePrefix: "com.mitchellh.ghostty", category: .coding, projectTag: "터미널"),
        AppCategoryRule(bundlePrefix: "com.figma.Desktop", category: .design, projectTag: "UI 디자인"),
        AppCategoryRule(bundlePrefix: "com.apple.Notes", category: .writing, projectTag: "문서"),
        AppCategoryRule(bundlePrefix: "md.obsidian", category: .writing, projectTag: "지식 베이스"),
        AppCategoryRule(bundlePrefix: "com.tinyspeck.slackmacgap", category: .communication, projectTag: "팀 협업"),
        AppCategoryRule(bundlePrefix: "us.zoom.xos", category: .communication, projectTag: "회의"),
        AppCategoryRule(bundlePrefix: "com.apple.Safari", category: .browsing, projectTag: "웹"),
        AppCategoryRule(bundlePrefix: "com.google.Chrome", category: .browsing, projectTag: "웹")
    ]
}

public struct DailyProductivitySummary: Sendable, Equatable {
    public let totalActiveSeconds: Int
    public let deepWorkSeconds: Int
    public let focusScore: Int
    public let hourlySeconds: [Int]
    public let categoryTotals: [(category: ActivityCategory, seconds: Int)]
    public let topApps: [(appName: String, category: ActivityCategory, seconds: Int)]

    public init(
        totalActiveSeconds: Int,
        deepWorkSeconds: Int,
        focusScore: Int,
        hourlySeconds: [Int],
        categoryTotals: [(category: ActivityCategory, seconds: Int)],
        topApps: [(appName: String, category: ActivityCategory, seconds: Int)]
    ) {
        self.totalActiveSeconds = totalActiveSeconds
        self.deepWorkSeconds = deepWorkSeconds
        self.focusScore = focusScore
        self.hourlySeconds = hourlySeconds
        self.categoryTotals = categoryTotals
        self.topApps = topApps
    }

    public static func == (lhs: DailyProductivitySummary, rhs: DailyProductivitySummary) -> Bool {
        lhs.totalActiveSeconds == rhs.totalActiveSeconds && lhs.focusScore == rhs.focusScore && lhs.deepWorkSeconds == rhs.deepWorkSeconds
    }
}

// MARK: - TimeTrackerBroker

public final class TimeTrackerBroker: @unchecked Sendable {
    public static let shared = TimeTrackerBroker()
    private static let ownerID = "modiv.timetrack"

    private let lock = NSLock()
    private var sessions: [ActivitySession] = []
    private var rules: [AppCategoryRule] = AppCategoryRule.builtInDefaults
    private var isTracking: Bool = true
    private var idleCutoffSeconds: Double = 120.0

    public var onPersistState: (@Sendable (String) -> Void)?

    public init() {}

    private struct PersistedState: Codable {
        var sessions: [ActivitySession]
        var rules: [AppCategoryRule]
        var isTracking: Bool
    }

    public func currentSessions() -> [ActivitySession] {
        lock.lock()
        defer { lock.unlock() }
        return sessions
    }

    public func currentRules() -> [AppCategoryRule] {
        lock.lock()
        defer { lock.unlock() }
        return rules
    }

    public func setRules(_ newRules: [AppCategoryRule]) {
        lock.lock()
        rules = newRules
        let state = PersistedState(sessions: sessions, rules: rules, isTracking: isTracking)
        let cb = onPersistState
        lock.unlock()
        if let cb, let data = try? JSONEncoder().encode(state), let json = String(data: data, encoding: .utf8) {
            cb(json)
        }
    }

    public func trackingEnabled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isTracking
    }

    public func setTrackingEnabled(_ enabled: Bool) {
        lock.lock()
        isTracking = enabled
        lock.unlock()
        persistNow()
    }

    public func classify(bundleID: String, appName: String) -> (ActivityCategory, String) {
        let curRules = currentRules()
        for r in curRules where bundleID.lowercased().hasPrefix(r.bundlePrefix.lowercased()) {
            return (r.category, r.projectTag)
        }
        let lower = (bundleID + " " + appName).lowercased()
        if lower.contains("xcode") || lower.contains("code") || lower.contains("term") || lower.contains("git") {
            return (.coding, "개발")
        }
        if lower.contains("figma") || lower.contains("sketch") || lower.contains("photo") {
            return (.design, "디자인")
        }
        if lower.contains("slack") || lower.contains("zoom") || lower.contains("mail") || lower.contains("meet") {
            return (.communication, "협업")
        }
        if lower.contains("safari") || lower.contains("chrome") || lower.contains("arc") || lower.contains("firefox") {
            return (.browsing, "웹")
        }
        return (.other, "일반")
    }

    /// 1회 샘플 기록 (연속 동일 앱이면 기존 세그먼트에 자동 병합해 메모리·디스크 절약).
    public func recordSample(bundleID: String, appName: String, durationSeconds: Int = 5, now: Date = Date(), idleSeconds: Double = 0) {
        guard idleSeconds < idleCutoffSeconds, durationSeconds > 0 else { return }
        let (cat, tag) = classify(bundleID: bundleID, appName: appName)
        lock.lock()
        if let lastIdx = sessions.indices.last,
           sessions[lastIdx].bundleID == bundleID,
           now.timeIntervalSince(sessions[lastIdx].startedAt.addingTimeInterval(Double(sessions[lastIdx].durationSeconds))) < 30 {
            sessions[lastIdx].durationSeconds += durationSeconds
        } else {
            sessions.append(ActivitySession(bundleID: bundleID, appName: appName, category: cat, projectTag: tag, startedAt: now, durationSeconds: durationSeconds))
            if sessions.count > 500 {
                sessions.removeFirst(sessions.count - 500)
            }
        }
        lock.unlock()
        persistNow()
    }

    public func summarize(for sessionsInput: [ActivitySession]? = nil) -> DailyProductivitySummary {
        let list = sessionsInput ?? currentSessions()
        var total = 0
        var deep = 0
        var weighted = 0.0
        var hourly = [Int](repeating: 0, count: 24)
        var byCat: [ActivityCategory: Int] = [:]
        var byApp: [String: (ActivityCategory, Int)] = [:]
        let cal = Calendar.current

        for s in list {
            total += s.durationSeconds
            if s.category == .coding || s.category == .design || s.category == .writing {
                deep += s.durationSeconds
            }
            weighted += Double(s.durationSeconds) * s.category.productivityWeight
            let hr = cal.component(.hour, from: s.startedAt)
            if hr >= 0 && hr < 24 { hourly[hr] += s.durationSeconds }
            byCat[s.category, default: 0] += s.durationSeconds
            let cur = byApp[s.appName] ?? (s.category, 0)
            byApp[s.appName] = (s.category, cur.1 + s.durationSeconds)
        }

        let score = total > 0 ? max(0, min(100, Int(((weighted / Double(total)) * 100.0).rounded()))) : 0
        let catList = byCat.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        let appList = byApp.map { ($0.key, $0.value.0, $0.value.1) }.sorted { $0.2 > $1.2 }

        return DailyProductivitySummary(
            totalActiveSeconds: total,
            deepWorkSeconds: deep,
            focusScore: score,
            hourlySeconds: hourly,
            categoryTotals: catList,
            topApps: appList
        )
    }

    public func exportCSV() -> String {
        var lines = ["started_at,app_name,bundle_id,category,project,duration_seconds"]
        let iso = ISO8601DateFormatter()
        for s in currentSessions() {
            lines.append("\(iso.string(from: s.startedAt)),\"\(s.appName)\",\(s.bundleID),\(s.category.rawValue),\"\(s.projectTag)\",\(s.durationSeconds)")
        }
        return lines.joined(separator: "\n")
    }

    public func exportJSON() -> String {
        lock.lock()
        let st = PersistedState(sessions: sessions, rules: rules, isTracking: isTracking)
        lock.unlock()
        guard let data = try? JSONEncoder().encode(st), let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    public func importJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        lock.lock()
        sessions = decoded.sessions
        rules = decoded.rules
        isTracking = decoded.isTracking
        lock.unlock()
    }

    private func persistNow() {
        let json = exportJSON()
        lock.lock()
        let cb = onPersistState
        lock.unlock()
        cb?(json)
    }

    public func start() {
        DemandDrivenScheduler.shared.register(owner: Self.ownerID, tier: .menuBar, interval: 5.0) { [weak self] in
            guard let self, self.trackingEnabled() else { return }
            let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .null)
            DispatchQueue.main.async {
                guard let app = NSWorkspace.shared.frontmostApplication,
                      let bid = app.bundleIdentifier else { return }
                self.recordSample(bundleID: bid, appName: app.localizedName ?? bid, durationSeconds: 5, idleSeconds: idle)
            }
        }
    }

    public func stop() {
        DemandDrivenScheduler.shared.unregister(owner: Self.ownerID)
    }

    public func teardown() {
        stop()
        lock.lock()
        sessions.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(14 * 1024 + currentSessions().count * 128)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "timetrack.status":
            let sum = summarize()
            return ["ok": true, "total_seconds": sum.totalActiveSeconds, "focus_score": sum.focusScore]
        default:
            return ["ok": false, "error": "unknown_timetrack_command", "command": command]
        }
    }
}
