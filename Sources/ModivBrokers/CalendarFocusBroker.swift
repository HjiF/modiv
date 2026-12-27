import AppKit
import EventKit
import Foundation

// MARK: - 50+ Video Conferencing Link Parser

public struct ParsedMeetingLink: Codable, Sendable, Equatable {
    public let url: String
    public let platformName: String
    public let iconSymbol: String

    public init(url: String, platformName: String, iconSymbol: String) {
        self.url = url
        self.platformName = platformName
        self.iconSymbol = iconSymbol
    }
}

/// Parses 52 distinct video conferencing platforms from calendar URL, location, and notes.
public enum MeetingLinkParser {
    public struct PlatformRule: Sendable {
        public let name: String
        public let hostKeywords: [String]
        public let iconSymbol: String
    }

    public static let rules: [PlatformRule] = [
        PlatformRule(name: "Zoom", hostKeywords: ["zoom.us", "zoomgov.com", "zoom.com/j", "zoom.com/my"], iconSymbol: "video.fill"),
        PlatformRule(name: "Google Meet", hostKeywords: ["meet.google.com", "g.co/meet"], iconSymbol: "video.badge.checkmark"),
        PlatformRule(name: "Microsoft Teams", hostKeywords: ["teams.microsoft.com", "teams.live.com", "gov.teams.microsoft.us"], iconSymbol: "person.3.fill"),
        PlatformRule(name: "Slack Huddle", hostKeywords: ["app.slack.com/huddle", "slack.com/calls", "slack.com/huddle"], iconSymbol: "headphones"),
        PlatformRule(name: "Cisco Webex", hostKeywords: ["webex.com", "my.webex.com"], iconSymbol: "video.circle.fill"),
        PlatformRule(name: "Discord", hostKeywords: ["discord.gg", "discord.com/channels", "discordapp.com/channels"], iconSymbol: "bubble.left.and.bubble.right.fill"),
        PlatformRule(name: "Gather", hostKeywords: ["app.gather.town", "gather.town"], iconSymbol: "map.fill"),
        PlatformRule(name: "Whereby", hostKeywords: ["whereby.com"], iconSymbol: "video"),
        PlatformRule(name: "Jitsi Meet", hostKeywords: ["meet.jit.si", "8x8.vc"], iconSymbol: "video.fill"),
        PlatformRule(name: "GoToMeeting", hostKeywords: ["gotomeeting.com", "meet.goto.com", "global.gotomeeting.com"], iconSymbol: "arrow.right.circle.fill"),
        PlatformRule(name: "BlueJeans", hostKeywords: ["bluejeans.com"], iconSymbol: "video"),
        PlatformRule(name: "RingCentral", hostKeywords: ["meetings.ringcentral.com", "v.ringcentral.com"], iconSymbol: "phone.fill"),
        PlatformRule(name: "Skype", hostKeywords: ["join.skype.com", "meet.lync.com"], iconSymbol: "phone.circle.fill"),
        PlatformRule(name: "FaceTime", hostKeywords: ["facetime.apple.com"], iconSymbol: "video.fill"),
        PlatformRule(name: "Amazon Chime", hostKeywords: ["chime.aws"], iconSymbol: "waveform.circle.fill"),
        PlatformRule(name: "Around", hostKeywords: ["meet.around.co", "around.co"], iconSymbol: "circle.dashed"),
        PlatformRule(name: "Tuple", hostKeywords: ["tuple.app"], iconSymbol: "rectangle.on.rectangle"),
        PlatformRule(name: "Pop", hostKeywords: ["pop.com"], iconSymbol: "cursorarrow.rays"),
        PlatformRule(name: "Tandem", hostKeywords: ["tandem.chat"], iconSymbol: "person.2.wave.2"),
        PlatformRule(name: "Hopin", hostKeywords: ["hopin.com", "app.hopin.com"], iconSymbol: "stage"),
        PlatformRule(name: "Livestorm", hostKeywords: ["app.livestorm.co", "livestorm.co"], iconSymbol: "play.tv.fill"),
        PlatformRule(name: "Demio", hostKeywords: ["my.demio.com", "demio.com"], iconSymbol: "play.rectangle.fill"),
        PlatformRule(name: "BigBlueButton", hostKeywords: ["bigbluebutton.org", "bbb."], iconSymbol: "person.crop.rectangle"),
        PlatformRule(name: "Daily", hostKeywords: ["daily.co"], iconSymbol: "video"),
        PlatformRule(name: "Cal Video", hostKeywords: ["app.cal.com/video", "cal.com/video"], iconSymbol: "calendar.badge.clock"),
        PlatformRule(name: "Lark", hostKeywords: ["vc.larksuite.com", "meetings.larksuite.com"], iconSymbol: "bird.fill"),
        PlatformRule(name: "Feishu", hostKeywords: ["vc.feishu.cn", "meetings.feishu.cn"], iconSymbol: "paperplane.fill"),
        PlatformRule(name: "DingTalk", hostKeywords: ["meeting.dingtalk.com"], iconSymbol: "bell.fill"),
        PlatformRule(name: "Tencent Meeting", hostKeywords: ["meeting.tencent.com", "voovmeeting.com"], iconSymbol: "video.fill"),
        PlatformRule(name: "KakaoWork Meet", hostKeywords: ["meet.kakaowork.com", "kakaowork.com/meet"], iconSymbol: "message.fill"),
        PlatformRule(name: "Naver Whale ON", hostKeywords: ["whaleon.naver.com"], iconSymbol: "video.fill"),
        PlatformRule(name: "LINE Meeting", hostKeywords: ["line.me/r/meeting", "lin.ee/meeting"], iconSymbol: "message.circle.fill"),
        PlatformRule(name: "Zoho Meeting", hostKeywords: ["meeting.zoho.com", "meet.zoho.eu", "meeting.zoho.in"], iconSymbol: "video"),
        PlatformRule(name: "Vonage Meetings", hostKeywords: ["meetings.vonage.com"], iconSymbol: "phone.fill"),
        PlatformRule(name: "FreeConferenceCall", hostKeywords: ["freeconferencecall.com", "join.freeconferencecall.com"], iconSymbol: "phone.badge.plus"),
        PlatformRule(name: "Dialpad", hostKeywords: ["meetings.dialpad.com", "uberconference.com"], iconSymbol: "phone.fill"),
        PlatformRule(name: "StarLeaf", hostKeywords: ["meet.starleaf.com"], iconSymbol: "video"),
        PlatformRule(name: "Lifesize", hostKeywords: ["call.lifesizecloud.com"], iconSymbol: "video"),
        PlatformRule(name: "Pexip", hostKeywords: ["pexip.me"], iconSymbol: "video"),
        PlatformRule(name: "Vidyo", hostKeywords: ["vidyocloud.com"], iconSymbol: "video"),
        PlatformRule(name: "Blackboard Collaborate", hostKeywords: ["bbcollab.com"], iconSymbol: "graduationcap.fill"),
        PlatformRule(name: "Riverside", hostKeywords: ["riverside.fm"], iconSymbol: "mic.fill"),
        PlatformRule(name: "StreamYard", hostKeywords: ["streamyard.com"], iconSymbol: "dot.radiowaves.left.and.right"),
        PlatformRule(name: "Butter", hostKeywords: ["meet.butter.us"], iconSymbol: "sparkles"),
        PlatformRule(name: "Kosy", hostKeywords: ["app.kosyoffice.com"], iconSymbol: "building.2.fill"),
        PlatformRule(name: "Roam", hostKeywords: ["ro.am"], iconSymbol: "building.columns.fill"),
        PlatformRule(name: "Huddle01", hostKeywords: ["app.huddle01.com", "huddle01.app"], iconSymbol: "video"),
        PlatformRule(name: "Vowel", hostKeywords: ["vowel.com"], iconSymbol: "text.bubble.fill"),
        PlatformRule(name: "Kumospace", hostKeywords: ["kumospace.com"], iconSymbol: "square.grid.2x2.fill"),
        PlatformRule(name: "SpatialChat", hostKeywords: ["spatial.chat"], iconSymbol: "circle.grid.3x3.fill"),
        PlatformRule(name: "Element Call", hostKeywords: ["call.element.io", "meet.element.io"], iconSymbol: "lock.shield.fill"),
        PlatformRule(name: "Talky", hostKeywords: ["talky.io"], iconSymbol: "video"),
        PlatformRule(name: "TeamViewer Meeting", hostKeywords: ["go.teamviewer.com", "teamviewer.com/meeting"], iconSymbol: "desktopcomputer"),
        PlatformRule(name: "ClickMeeting", hostKeywords: ["clickmeeting.com"], iconSymbol: "video"),
        PlatformRule(name: "Fuze", hostKeywords: ["fuze.me", "fuze.com/meeting"], iconSymbol: "video")
    ]

    public static var supportedPlatformCount: Int { rules.count }

    public static func match(urlString: String) -> ParsedMeetingLink? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http" || scheme == "zoommtg" || scheme == "msteams") else {
            return nil
        }

        if scheme == "zoommtg" {
            return ParsedMeetingLink(url: trimmed, platformName: "Zoom", iconSymbol: "video.fill")
        }
        if scheme == "msteams" {
            return ParsedMeetingLink(url: trimmed, platformName: "Microsoft Teams", iconSymbol: "person.3.fill")
        }

        let lower = trimmed.lowercased()
        let host = url.host?.lowercased() ?? ""
        for rule in rules {
            for kw in rule.hostKeywords {
                if kw.contains("/") {
                    if lower.contains(kw) {
                        return ParsedMeetingLink(url: trimmed, platformName: rule.name, iconSymbol: rule.iconSymbol)
                    }
                } else if host == kw || host.hasSuffix(".\(kw)") || host.contains(kw) {
                    return ParsedMeetingLink(url: trimmed, platformName: rule.name, iconSymbol: rule.iconSymbol)
                }
            }
        }
        return nil
    }

    public static func extract(from text: String) -> ParsedMeetingLink? {
        guard !text.isEmpty else { return nil }
        if let direct = match(urlString: text) {
            return direct
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        for result in detector.matches(in: text, range: range) {
            if let candidate = result.url?.absoluteString,
               let parsed = match(urlString: candidate) {
                return parsed
            }
        }
        return nil
    }

    public static func extract(url: URL?, location: String?, notes: String?) -> ParsedMeetingLink? {
        if let u = url?.absoluteString, let hit = match(urlString: u) {
            return hit
        }
        if let loc = location, let hit = extract(from: loc) {
            return hit
        }
        if let n = notes, let hit = extract(from: n) {
            return hit
        }
        return nil
    }
}

// MARK: - Natural Language Quick Event Parser

public struct ParsedQuickEvent: Sendable, Equatable {
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let durationMinutes: Int

    public init(title: String, startDate: Date, endDate: Date, durationMinutes: Int) {
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.durationMinutes = durationMinutes
    }
}

public enum NaturalLanguageEventParser {
    /// Parses Korean/English natural language quick event expressions:
    /// Examples:
    /// - "내일 오후 3시 30분 디자인 리뷰 45분"
    /// - "오늘 14:00 팀 싱크 30m"
    /// - "tomorrow 2:30pm Architecture Sync 1h"
    /// - "모레 오전 10시 1:1 미팅"
    public static func parse(
        _ input: String,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> ParsedQuickEvent? {
        var remaining = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !remaining.isEmpty else { return nil }

        var dayOffset = 0
        var durationMinutes = 30
        var parsedHour: Int?
        var parsedMinute: Int = 0

        // 1. Relative day tokens
        let dayPatterns: [(pattern: String, offset: Int)] = [
            ("모레", 2), ("글피", 3), ("내일", 1), ("오늘", 0),
            ("day after tomorrow", 2), ("tomorrow", 1), ("today", 0)
        ]
        for (pat, off) in dayPatterns {
            if let range = remaining.range(of: pat, options: .caseInsensitive) {
                dayOffset = off
                remaining.removeSubrange(range)
                break
            }
        }

        // 2. Korean time format first so "3시 30분" is not mistakenly consumed as a duration
        if let koMatch = firstRegexMatch(#"(오전|오후)?\s*(\d{1,2})\s*시(?:\s*(\d{1,2})\s*분)?"#, in: remaining) {
            let meridiem = koMatch.groups[0]
            if var h = Int(koMatch.groups[1]) {
                let m = Int(koMatch.groups[2]) ?? 0
                if meridiem == "오후" && h < 12 { h += 12 }
                if meridiem == "오전" && h == 12 { h = 0 }
                parsedHour = max(0, min(23, h))
                parsedMinute = max(0, min(59, m))
            }
            remaining.removeSubrange(koMatch.range)
        }
        // 3. English/24h time format: "2:30pm", "14:00", "3pm"
        else if let enMatch = firstRegexMatch(#"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b"#, in: remaining) {
            if var h = Int(enMatch.groups[0]) {
                let m = Int(enMatch.groups[1]) ?? 0
                let ap = enMatch.groups[2].lowercased()
                if ap == "pm" && h < 12 { h += 12 }
                if ap == "am" && h == 12 { h = 0 }
                parsedHour = max(0, min(23, h))
                parsedMinute = max(0, min(59, m))
            }
            remaining.removeSubrange(enMatch.range)
        } else if let militaryMatch = firstRegexMatch(#"\b([01]?\d|2[0-3]):([0-5]\d)\b"#, in: remaining) {
            parsedHour = Int(militaryMatch.groups[0])
            parsedMinute = Int(militaryMatch.groups[1]) ?? 0
            remaining.removeSubrange(militaryMatch.range)
        }

        // 4. Duration tokens (e.g., "45분", "1시간", "90m", "2h")
        if let durMatch = firstRegexMatch(#"(\d{1,3})\s*(시간|분|(?:hrs?|hours?|h|mins?|minutes?|m)\b)"#, in: remaining) {
            if let num = Int(durMatch.groups[0]) {
                let unit = durMatch.groups[1].lowercased()
                if unit.hasPrefix("시간") || unit.hasPrefix("h") {
                    durationMinutes = max(15, min(480, num * 60))
                } else {
                    durationMinutes = max(5, min(480, num))
                }
            }
            remaining.removeSubrange(durMatch.range)
        }

        let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: referenceDate) ?? referenceDate
        var comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: targetDay)
        if let h = parsedHour {
            comps.hour = h
            comps.minute = parsedMinute
            comps.second = 0
        } else {
            // Default to next half-hour slot
            let curMin = comps.minute ?? 0
            if curMin < 30 {
                comps.minute = 30
            } else {
                comps.hour = (comps.hour ?? 9) + 1
                comps.minute = 0
            }
            comps.second = 0
        }

        guard let startDate = calendar.date(from: comps) else { return nil }
        let endDate = startDate.addingTimeInterval(Double(durationMinutes) * 60.0)
        let title = remaining
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",-")))
        let finalTitle = title.isEmpty ? "Quick Meeting" : title
        return ParsedQuickEvent(title: finalTitle, startDate: startDate, endDate: endDate, durationMinutes: durationMinutes)
    }

    private struct RegexHit {
        let range: Range<String.Index>
        let groups: [String]
    }

    private static func firstRegexMatch(_ pattern: String, in text: String) -> RegexHit? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let nsRange = NSRange(text.startIndex..., in: text)
        guard let m = regex.firstMatch(in: text, range: nsRange),
              let fullRange = Range(m.range, in: text) else {
            return nil
        }
        var groups: [String] = []
        for idx in 1..<m.numberOfRanges {
            if let gr = Range(m.range(at: idx), in: text) {
                groups.append(String(text[gr]))
            } else {
                groups.append("")
            }
        }
        return RegexHit(range: fullRange, groups: groups)
    }
}

// MARK: - Calendar, Timezone & Focus Models

public struct CalendarMeetingEvent: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let calendarName: String
    public let calendarID: String
    public let location: String
    public let meetingLink: ParsedMeetingLink?

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String,
        calendarID: String = "",
        location: String = "",
        meetingLink: ParsedMeetingLink? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarName = calendarName
        self.calendarID = calendarID
        self.location = location
        self.meetingLink = meetingLink
    }

    public func minutesUntilStart(from now: Date = Date()) -> Int {
        Int(ceil(startDate.timeIntervalSince(now) / 60.0))
    }

    public func isOngoing(at now: Date = Date()) -> Bool {
        now >= startDate && now < endDate
    }
}

public struct WorldTimezoneSlot: Identifiable, Codable, Sendable, Equatable {
    public var id: String { identifier }
    public let identifier: String
    public let cityKo: String
    public let cityEn: String

    public static let defaults: [WorldTimezoneSlot] = [
        WorldTimezoneSlot(identifier: "Asia/Seoul", cityKo: "서울", cityEn: "Seoul"),
        WorldTimezoneSlot(identifier: "Asia/Tokyo", cityKo: "도쿄", cityEn: "Tokyo"),
        WorldTimezoneSlot(identifier: "Europe/London", cityKo: "런던", cityEn: "London"),
        WorldTimezoneSlot(identifier: "America/New_York", cityKo: "뉴욕", cityEn: "New York"),
        WorldTimezoneSlot(identifier: "America/Los_Angeles", cityKo: "샌프란시스코", cityEn: "San Francisco")
    ]
}

public struct TimezoneComparisonRow: Identifiable, Sendable, Equatable {
    public var id: String { slot.id }
    public let slot: WorldTimezoneSlot
    public let timeString: String
    public let dateString: String
    public let utcOffsetLabel: String
    public let dayDelta: Int
    public let hour24: Int
    public let isWorkHours: Bool
}

public enum FocusPhase: String, Codable, Sendable, Equatable {
    case idle
    case focusing
    case paused
    case onBreak
    case awaitingReflection
}

public struct FocusSessionRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let startedAt: Date
    public let completedAt: Date
    public let durationMinutes: Int
    public let category: String
    public let reflection: String

    public init(
        id: String = UUID().uuidString,
        startedAt: Date,
        completedAt: Date = Date(),
        durationMinutes: Int,
        category: String = "Deep Work",
        reflection: String = ""
    ) {
        self.id = id
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.durationMinutes = durationMinutes
        self.category = category
        self.reflection = reflection
    }
}

public struct FocusHeatmapDay: Identifiable, Sendable, Equatable {
    public let id: String
    public let date: Date
    public let totalMinutes: Int
    public let sessionCount: Int
    /// Intensity bucket 0...4
    public let level: Int
}

public struct DistractionAppItem: Identifiable, Codable, Sendable, Equatable {
    public var id: String { bundleID }
    public let bundleID: String
    public let displayName: String
    public var enabled: Bool

    public static let defaults: [DistractionAppItem] = [
        DistractionAppItem(bundleID: "com.kakao.KakaoTalkMac", displayName: "KakaoTalk", enabled: true),
        DistractionAppItem(bundleID: "com.tinyspeck.slackmacgap", displayName: "Slack", enabled: true),
        DistractionAppItem(bundleID: "com.hnc.Discord", displayName: "Discord", enabled: true),
        DistractionAppItem(bundleID: "com.apple.MobileSMS", displayName: "Messages", enabled: false),
        DistractionAppItem(bundleID: "com.apple.mail", displayName: "Mail", enabled: false)
    ]
}

// MARK: - Calendar & Focus Broker

/// Flagship #10 Calendar, MeetingBar & Deep Work Focus broker.
/// - EventKit live sync (`EKEventStoreChanged`) with graceful unauthorized fallback.
/// - 50+ video conferencing URL parser + one-click join + auto soundscape fade-out.
/// - Natural language quick event creation + multi-timezone comparison slider.
/// - Deep Work Pomodoro state machine, weekly heatmap persisted in Vaults/modiv.meeting, distraction app hiding.
/// - 1-minute pre-meeting alert trigger for `OverlayPanelManager.meetingAlert`.
public final class CalendarFocusBroker: @unchecked Sendable {
    public static let shared = CalendarFocusBroker()

    private let lock = NSLock()
    private let fm = FileManager.default
    private var eventStore: EKEventStore?
    private var eventStoreObserver: NSObjectProtocol?
    private var alertTimer: DispatchSourceTimer?

    private var dataDirURL: URL
    private var sessionsFileURL: URL
    private var sessionsCache: [FocusSessionRecord] = []
    private var alertedEventIDs: Set<String> = []
    private var snoozedUntil: [String: Date] = [:]

    public var alertLeadMinutes: Int = 1
    public var autoFadeOutSoundscapeOnJoin: Bool = true
    public var autoFadeInSoundscapeOnFocus: Bool = true

    public var onEventsChanged: (() -> Void)?
    public var onPreMeetingAlert: ((CalendarMeetingEvent) -> Void)?

    public init(vaultDataURL: URL? = nil) {
        let dir = (vaultDataURL ?? Self.defaultDataDirectory()).standardizedFileURL
        self.dataDirURL = dir
        self.sessionsFileURL = dir.appendingPathComponent("focus_sessions.json", isDirectory: false)
        loadSessionsLocked()
    }

    deinit {
        teardown()
    }

    private static func defaultDataDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("app.ezbuilder.modiv", isDirectory: true)
            .appendingPathComponent("Vaults", isDirectory: true)
            .appendingPathComponent("modiv.meeting", isDirectory: true)
            .appendingPathComponent("data", isDirectory: true)
    }

    public func configureVault(dataDirectory: URL) {
        lock.lock()
        let next = dataDirectory.standardizedFileURL
        if next != dataDirURL {
            dataDirURL = next
            sessionsFileURL = next.appendingPathComponent("focus_sessions.json", isDirectory: false)
            loadSessionsLocked()
        }
        lock.unlock()
    }

    // MARK: - EventKit Lifecycle & Sync

    public func isCalendarAuthorized() -> Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    public func requestCalendarAccess() async -> Bool {
        let store = ensureEventStore()
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    public func startObserving() {
        lock.lock()
        if eventStoreObserver == nil && isCalendarAuthorized() {
            let store = ensureEventStoreLocked()
            eventStoreObserver = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged,
                object: store,
                queue: .main
            ) { [weak self] _ in
                self?.onEventsChanged?()
            }
        }
        if alertTimer == nil {
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + 10.0, repeating: 15.0, leeway: .seconds(2))
            timer.setEventHandler { [weak self] in
                self?.checkPreMeetingAlert()
            }
            alertTimer = timer
            timer.resume()
        }
        lock.unlock()
    }

    public func stopObserving() {
        lock.lock()
        if let obs = eventStoreObserver {
            NotificationCenter.default.removeObserver(obs)
            eventStoreObserver = nil
        }
        alertTimer?.setEventHandler {}
        alertTimer?.cancel()
        alertTimer = nil
        lock.unlock()
    }

    public func teardown() {
        stopObserving()
        lock.lock()
        onEventsChanged = nil
        onPreMeetingAlert = nil
        alertedEventIDs.removeAll()
        snoozedUntil.removeAll()
        eventStore = nil
        lock.unlock()
    }

    private func ensureEventStore() -> EKEventStore {
        lock.lock()
        defer { lock.unlock() }
        return ensureEventStoreLocked()
    }

    private func ensureEventStoreLocked() -> EKEventStore {
        if let store = eventStore { return store }
        let store = EKEventStore()
        eventStore = store
        return store
    }

    /// Fetches calendar events within `[start, end]`, automatically parsing 50+ video meeting URLs.
    public func fetchEvents(from start: Date, to end: Date, selectedCalendarIDs: Set<String>? = nil) -> [CalendarMeetingEvent] {
        guard isCalendarAuthorized() else { return [] }
        let store = ensureEventStore()
        let calendars: [EKCalendar]?
        if let selected = selectedCalendarIDs, !selected.isEmpty {
            let filtered = store.calendars(for: .event).filter { selected.contains($0.calendarIdentifier) }
            calendars = filtered.isEmpty ? nil : filtered
        } else {
            calendars = nil
        }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let ekEvents = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

        return ekEvents.map { ev in
            let link = MeetingLinkParser.extract(url: ev.url, location: ev.location, notes: ev.notes)
            let uid = "\(ev.eventIdentifier ?? UUID().uuidString)_\(Int(ev.startDate.timeIntervalSince1970))"
            return CalendarMeetingEvent(
                id: uid,
                title: ev.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? ev.title! : "Untitled",
                startDate: ev.startDate,
                endDate: ev.endDate,
                isAllDay: ev.isAllDay,
                calendarName: ev.calendar.title,
                calendarID: ev.calendar.calendarIdentifier,
                location: ev.location ?? "",
                meetingLink: link
            )
        }
    }

    public func fetchUpcomingEvents(hoursAhead: Int = 48) -> [CalendarMeetingEvent] {
        let now = Date()
        let start = now.addingTimeInterval(-300) // Include events that just started 5m ago
        let end = now.addingTimeInterval(Double(max(1, hoursAhead)) * 3600.0)
        return fetchEvents(from: start, to: end)
    }

    public func fetchMonthEvents(containing date: Date, calendar: Calendar = .current) -> [CalendarMeetingEvent] {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        return fetchEvents(from: interval.start, to: interval.end)
    }

    /// Creates a real EventKit calendar event from natural language input (returns parsed draft even if unauthorized).
    public func createQuickEvent(from input: String) -> (parsed: ParsedQuickEvent?, saved: Bool, error: String?) {
        guard let parsed = NaturalLanguageEventParser.parse(input) else {
            return (nil, false, "parse_failed")
        }
        guard isCalendarAuthorized() else {
            return (parsed, false, "calendar_permission_required")
        }
        let store = ensureEventStore()
        let event = EKEvent(eventStore: store)
        event.title = parsed.title
        event.startDate = parsed.startDate
        event.endDate = parsed.endDate
        event.calendar = store.defaultCalendarForNewEvents
        do {
            try store.save(event, span: .thisEvent)
            DispatchQueue.main.async { [weak self] in self?.onEventsChanged?() }
            return (parsed, true, nil)
        } catch {
            return (parsed, false, error.localizedDescription)
        }
    }

    /// Opens a meeting URL and smoothly fades out the on-device soundscape if enabled.
    @discardableResult
    public func joinMeeting(_ event: CalendarMeetingEvent) -> Bool {
        guard let link = event.meetingLink,
              let url = URL(string: link.url) else {
            return false
        }
        if autoFadeOutSoundscapeOnJoin && SoundscapeEngine.shared.isPlaying {
            SoundscapeEngine.shared.fadeOutForMeeting()
        }
        return NSWorkspace.shared.open(url)
    }

    // MARK: - 1-Minute Pre-Meeting Alert Trigger

    public func snoozeAlert(eventID: String, minutes: Int = 5) {
        lock.lock()
        snoozedUntil[eventID] = Date().addingTimeInterval(Double(max(1, minutes)) * 60.0)
        alertedEventIDs.remove(eventID)
        lock.unlock()
    }

    public func dismissAlert(eventID: String) {
        lock.lock()
        alertedEventIDs.insert(eventID)
        snoozedUntil.removeValue(forKey: eventID)
        lock.unlock()
    }

    /// Evaluates whether an event should trigger the pre-meeting overlay right now.
    public func evaluateAlertCandidate(events: [CalendarMeetingEvent], now: Date = Date()) -> CalendarMeetingEvent? {
        let leadSec = Double(max(1, alertLeadMinutes)) * 60.0
        lock.lock()
        let alerted = alertedEventIDs
        let snoozed = snoozedUntil
        lock.unlock()

        for ev in events where !ev.isAllDay {
            if alerted.contains(ev.id) { continue }
            if let until = snoozed[ev.id], now < until { continue }
            let delta = ev.startDate.timeIntervalSince(now)
            if delta <= leadSec && delta >= -60.0 {
                return ev
            }
        }
        return nil
    }

    private func checkPreMeetingAlert() {
        guard isCalendarAuthorized() else { return }
        let upcoming = fetchUpcomingEvents(hoursAhead: 2)
        if let candidate = evaluateAlertCandidate(events: upcoming) {
            lock.lock()
            alertedEventIDs.insert(candidate.id)
            lock.unlock()
            DispatchQueue.main.async { [weak self] in
                self?.onPreMeetingAlert?(candidate)
            }
        }
    }

    // MARK: - Multi-Timezone Interactive Comparison

    public static func compareTimezones(
        slots: [WorldTimezoneSlot],
        baseDate: Date = Date(),
        offsetMinutes: Int = 0
    ) -> [TimezoneComparisonRow] {
        let targetDate = baseDate.addingTimeInterval(Double(offsetMinutes) * 60.0)
        let localCal = Calendar.current
        let localDayStart = localCal.startOfDay(for: targetDate)

        return slots.compactMap { slot in
            guard let tz = TimeZone(identifier: slot.identifier) else { return nil }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: targetDate)
            let hour = comps.hour ?? 0
            let minute = comps.minute ?? 0

            let timeStr = String(format: "%02d:%02d", hour, minute)
            let dateFmt = DateFormatter()
            dateFmt.timeZone = tz
            dateFmt.dateFormat = "MM/dd (E)"
            let dateStr = dateFmt.string(from: targetDate)

            let offsetSec = tz.secondsFromGMT(for: targetDate)
            let offsetHrs = offsetSec / 3600
            let offsetMins = abs((offsetSec % 3600) / 60)
            let utcLabel = offsetMins == 0
                ? String(format: "UTC%+d", offsetHrs)
                : String(format: "UTC%+d:%02d", offsetHrs, offsetMins)

            let remoteDayStart = cal.startOfDay(for: targetDate)
            let dayDelta = Int(round(remoteDayStart.timeIntervalSince(localDayStart) / 86400.0))
            let isWork = (hour >= 9 && hour < 18)

            return TimezoneComparisonRow(
                slot: slot,
                timeString: timeStr,
                dateString: dateStr,
                utcOffsetLabel: utcLabel,
                dayDelta: dayDelta,
                hour24: hour,
                isWorkHours: isWork
            )
        }
    }

    // MARK: - Distraction App Hiding

    @discardableResult
    public func hideDistractionApps(bundleIDs: [String]) -> Int {
        var hiddenCount = 0
        for bid in bundleIDs where !bid.isEmpty {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
            for app in apps where !app.isHidden {
                if app.hide() {
                    hiddenCount += 1
                }
            }
        }
        return hiddenCount
    }

    // MARK: - Focus Sessions & Weekly Reflection Heatmap (Vault-Isolated JSON)

    public func listFocusSessions() -> [FocusSessionRecord] {
        lock.lock()
        defer { lock.unlock() }
        return sessionsCache.sorted { $0.completedAt > $1.completedAt }
    }

    @discardableResult
    public func recordFocusSession(
        startedAt: Date,
        durationMinutes: Int,
        category: String = "Deep Work",
        reflection: String = ""
    ) -> FocusSessionRecord {
        let rec = FocusSessionRecord(
            startedAt: startedAt,
            completedAt: Date(),
            durationMinutes: max(1, durationMinutes),
            category: category,
            reflection: reflection.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        lock.lock()
        sessionsCache.insert(rec, at: 0)
        if sessionsCache.count > 500 {
            sessionsCache = Array(sessionsCache.prefix(500))
        }
        saveSessionsLocked()
        lock.unlock()
        return rec
    }

    /// Generates a 28-day (4-week) focus heatmap for the studio dashboard.
    public func focusHeatmap(days: Int = 28, referenceDate: Date = Date(), calendar: Calendar = .current) -> [FocusHeatmapDay] {
        lock.lock()
        let sessions = sessionsCache
        lock.unlock()

        let todayStart = calendar.startOfDay(for: referenceDate)
        var minutesByDay: [Date: Int] = [:]
        var countByDay: [Date: Int] = [:]
        for s in sessions {
            let d = calendar.startOfDay(for: s.completedAt)
            minutesByDay[d, default: 0] += s.durationMinutes
            countByDay[d, default: 0] += 1
        }

        let dayCount = max(7, days)
        var result: [FocusHeatmapDay] = []
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"

        for offset in stride(from: -(dayCount - 1), through: 0, by: 1) {
            guard let d = calendar.date(byAdding: .day, value: offset, to: todayStart) else { continue }
            let mins = minutesByDay[d] ?? 0
            let cnt = countByDay[d] ?? 0
            let level: Int
            if mins == 0 { level = 0 }
            else if mins < 30 { level = 1 }
            else if mins < 75 { level = 2 }
            else if mins < 150 { level = 3 }
            else { level = 4 }

            result.append(FocusHeatmapDay(
                id: fmt.string(from: d),
                date: d,
                totalMinutes: mins,
                sessionCount: cnt,
                level: level
            ))
        }
        return result
    }

    private func loadSessionsLocked() {
        guard fm.fileExists(atPath: sessionsFileURL.path),
              let data = try? Data(contentsOf: sessionsFileURL),
              let decoded = try? JSONDecoder().decode([FocusSessionRecord].self, from: data) else {
            sessionsCache = []
            return
        }
        sessionsCache = decoded
    }

    private func saveSessionsLocked() {
        try? fm.createDirectory(at: dataDirURL, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(sessionsCache) {
            try? data.write(to: sessionsFileURL, options: .atomic)
        }
    }
}
