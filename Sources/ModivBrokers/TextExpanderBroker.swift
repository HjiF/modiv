import AppKit
import Carbon
import CoreGraphics
import Foundation

// MARK: - Text Expander & Dynamic Snippet Models (TextExpander + Espanso Replacement)

public struct TextSnippet: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var trigger: String
    public var title: String
    public var body: String
    public var folder: String
    public var enabled: Bool
    public var caseSensitive: Bool
    public var usageCount: Int

    public init(
        id: UUID = UUID(),
        trigger: String,
        title: String,
        body: String,
        folder: String = "일반",
        enabled: Bool = true,
        caseSensitive: Bool = false,
        usageCount: Int = 0
    ) {
        self.id = id
        self.trigger = trigger
        self.title = title
        self.body = body
        self.folder = folder
        self.enabled = enabled
        self.caseSensitive = caseSensitive
        self.usageCount = usageCount
    }

    public static let builtInDefaults: [TextSnippet] = [
        TextSnippet(trigger: ";today", title: "오늘 날짜 (YYYY-MM-DD)", body: "{{date}}", folder: "날짜·시간"),
        TextSnippet(trigger: ";now", title: "현재 날짜와 시각", body: "{{datetime}} ({{weekday_ko}})", folder: "날짜·시간"),
        TextSnippet(trigger: ";mail", title: "업무 이메일 인사말", body: "안녕하세요.\n\n{{cursor}}\n\n감사합니다.", folder: "업무"),
        TextSnippet(trigger: ";meet", title: "회의 안건 템플릿", body: "## 회의 안건 ({{date}})\n- 참석자: \n- 핵심 논의: {{cursor}}\n- 다음 액션: ", folder: "업무"),
        TextSnippet(trigger: ";uuid", title: "UUID 생성", body: "{{uuid}}", folder: "개발"),
        TextSnippet(trigger: ";clip", title: "클립보드 인용 블록", body: "> {{clipboard}}", folder: "개발")
    ]
}

public struct ExpandedSnippetOutput: Sendable, Equatable {
    public let text: String
    public let cursorBacksteps: Int

    public init(text: String, cursorBacksteps: Int = 0) {
        self.text = text
        self.cursorBacksteps = cursorBacksteps
    }
}

public struct TextExpanderSettings: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var excludedBundleIDs: [String]
    public var totalSavedKeystrokes: Int
    public var totalExpansions: Int

    public init(
        enabled: Bool = true,
        excludedBundleIDs: [String] = [
            "com.1password.1password",
            "com.apple.keychainaccess",
            "com.bitwarden.desktop",
            "com.apple.Terminal"
        ],
        totalSavedKeystrokes: Int = 0,
        totalExpansions: Int = 0
    ) {
        self.enabled = enabled
        self.excludedBundleIDs = excludedBundleIDs
        self.totalSavedKeystrokes = totalSavedKeystrokes
        self.totalExpansions = totalExpansions
    }
}

// MARK: - Pure Testable Trigger Matcher & Dynamic Macro Evaluator

public struct TextExpanderMatcher: Sendable {
    public var buffer: String = ""
    public let maxBufferLength: Int = 48

    public init() {}

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
    }

    public mutating func handleBackspace() {
        if !buffer.isEmpty {
            buffer.removeLast()
        }
    }

    /// 입력 문자 1개를 버퍼에 누적하고, 일치하는 활성 스니펫이 있으면 반환한다.
    public mutating func appendCharacter(_ char: Character, snippets: [TextSnippet]) -> TextSnippet? {
        if char == "\n" || char == "\r" || char == "\t" {
            buffer.removeAll(keepingCapacity: true)
            return nil
        }
        buffer.append(char)
        if buffer.count > maxBufferLength {
            buffer.removeFirst(buffer.count - maxBufferLength)
        }
        for snippet in snippets where snippet.enabled && !snippet.trigger.isEmpty {
            let trig = snippet.trigger
            let matched: Bool
            if snippet.caseSensitive {
                matched = buffer.hasSuffix(trig)
            } else {
                matched = buffer.lowercased().hasSuffix(trig.lowercased())
            }
            if matched {
                buffer.removeAll(keepingCapacity: true)
                return snippet
            }
        }
        return nil
    }

    /// 동적 매크로 변수(`{{date}}`, `{{time}}`, `{{datetime}}`, `{{weekday_ko}}`, `{{clipboard}}`, `{{uuid}}`, `{{cursor}}`) 치환.
    public static func expand(
        snippet: TextSnippet,
        clipboardText: String = "",
        now: Date = Date(),
        uuidString: String = UUID().uuidString.lowercased()
    ) -> ExpandedSnippetOutput {
        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "ko_KR")
        dateFmt.dateFormat = "yyyy-MM-dd"
        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "ko_KR")
        timeFmt.dateFormat = "HH:mm"
        let dtFmt = DateFormatter()
        dtFmt.locale = Locale(identifier: "ko_KR")
        dtFmt.dateFormat = "yyyy-MM-dd HH:mm"
        let wdFmt = DateFormatter()
        wdFmt.locale = Locale(identifier: "ko_KR")
        wdFmt.dateFormat = "EEEE"

        var out = snippet.body
            .replacingOccurrences(of: "{{date}}", with: dateFmt.string(from: now))
            .replacingOccurrences(of: "{{time}}", with: timeFmt.string(from: now))
            .replacingOccurrences(of: "{{datetime}}", with: dtFmt.string(from: now))
            .replacingOccurrences(of: "{{weekday_ko}}", with: wdFmt.string(from: now))
            .replacingOccurrences(of: "{{clipboard}}", with: clipboardText)
            .replacingOccurrences(of: "{{uuid}}", with: uuidString)

        var backsteps = 0
        if let cursorRange = out.range(of: "{{cursor}}") {
            let suffix = out[cursorRange.upperBound...]
            backsteps = suffix.count
            out.removeSubrange(cursorRange)
        }
        return ExpandedSnippetOutput(text: out, cursorBacksteps: backsteps)
    }

    /// Espanso 스타일 YAML (`- trigger: "..."` / `replace: "..."`) 경량 파서.
    public static func parseEspansoYAML(_ yaml: String) -> [TextSnippet] {
        var result: [TextSnippet] = []
        var curTrigger: String?
        var curReplace: String?
        for rawLine in yaml.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("- trigger:") || line.hasPrefix("trigger:") {
                if let t = curTrigger, let r = curReplace, !t.isEmpty {
                    result.append(TextSnippet(trigger: t, title: t, body: r, folder: "Espanso"))
                }
                curTrigger = stripQuotes(line.components(separatedBy: ":").dropFirst().joined(separator: ":"))
                curReplace = nil
            } else if line.hasPrefix("replace:") {
                curReplace = stripQuotes(line.components(separatedBy: ":").dropFirst().joined(separator: ":"))
                    .replacingOccurrences(of: "\\n", with: "\n")
            }
        }
        if let t = curTrigger, let r = curReplace, !t.isEmpty {
            result.append(TextSnippet(trigger: t, title: t, body: r, folder: "Espanso"))
        }
        return result
    }

    public static func exportEspansoYAML(_ snippets: [TextSnippet]) -> String {
        var lines = ["matches:"]
        for s in snippets {
            let escapedBody = s.body.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
            let escapedTrig = s.trigger.replacingOccurrences(of: "\"", with: "\\\"")
            lines.append("  - trigger: \"\(escapedTrig)\"")
            lines.append("    replace: \"\(escapedBody)\"")
        }
        return lines.joined(separator: "\n")
    }

    private static func stripQuotes(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if (t.hasPrefix("\"") && t.hasSuffix("\"")) || (t.hasPrefix("'") && t.hasSuffix("'")) {
            return String(t.dropFirst().dropLast())
        }
        return t
    }
}

// MARK: - TextExpanderBroker

public final class TextExpanderBroker: @unchecked Sendable {
    public static let shared = TextExpanderBroker()
    private static let ownerID = "modiv.expander"
    private static let syntheticTag: Int64 = 0x4D445645 // "MDVE"

    private let lock = NSLock()
    private var snippets: [TextSnippet] = TextSnippet.builtInDefaults
    private var settings = TextExpanderSettings()
    private var matcher = TextExpanderMatcher()
    private var tapToken: GlobalEventTapHub.SubscriptionToken?

    public var onPersistState: (@Sendable (String) -> Void)?
    public var onSnippetExpanded: (@Sendable (TextSnippet, ExpandedSnippetOutput) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    private struct PersistedPayload: Codable {
        var snippets: [TextSnippet]
        var settings: TextExpanderSettings
    }

    public func currentSnippets() -> [TextSnippet] {
        lock.lock()
        defer { lock.unlock() }
        return snippets
    }

    public func currentSettings() -> TextExpanderSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func updateSnippets(_ updated: [TextSnippet]) {
        lock.lock()
        snippets = updated
        lock.unlock()
        persistNow()
    }

    public func updateSettings(_ mutate: (inout TextExpanderSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let enabled = settings.enabled
        lock.unlock()
        persistNow()
        if enabled { start() } else { stop() }
    }

    public func exportJSON() -> String {
        lock.lock()
        let payload = PersistedPayload(snippets: snippets, settings: settings)
        lock.unlock()
        guard let data = try? JSONEncoder().encode(payload), let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    public func importJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(PersistedPayload.self, from: data) else { return }
        lock.lock()
        snippets = decoded.snippets
        settings = decoded.settings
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
        lock.lock()
        guard tapToken == nil, settings.enabled else {
            lock.unlock()
            return
        }
        lock.unlock()

        let mask = GlobalEventTapHub.mask(for: [.keyDown])
        let token = GlobalEventTapHub.shared.register(owner: Self.ownerID, eventsOfInterest: mask, priority: 60) { [weak self] _, event in
            self?.handleKeyDown(event)
            return Unmanaged.passUnretained(event)
        }
        lock.lock()
        tapToken = token
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let token = tapToken
        tapToken = nil
        matcher.reset()
        lock.unlock()
        if let token {
            GlobalEventTapHub.shared.unregister(token: token)
        }
    }

    public func teardown() {
        stop()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        let count = snippets.count
        lock.unlock()
        return UInt64(12 * 1024 + count * 192)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "expander.status":
            let st = currentSettings()
            return ["ok": true, "enabled": st.enabled, "snippets": currentSnippets().count, "saved_keystrokes": st.totalSavedKeystrokes]
        default:
            return ["ok": false, "error": "unknown_expander_command", "command": command]
        }
    }

    private func handleKeyDown(_ event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticTag { return }
        // 비밀번호 입력 필드 등 보안 입력 모드에서는 절대 버퍼링/확장하지 않음
        if IsSecureEventInputEnabled() {
            lock.lock()
            matcher.reset()
            lock.unlock()
            return
        }

        let flags = event.flags
        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            lock.lock()
            matcher.reset()
            lock.unlock()
            return
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if keyCode == 51 { // Backspace
            lock.lock()
            matcher.handleBackspace()
            lock.unlock()
            return
        }

        var len = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &len, unicodeString: &chars)
        guard len == 1, let scalar = UnicodeScalar(chars[0]) else { return }
        let ch = Character(scalar)

        let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        lock.lock()
        guard settings.enabled, !settings.excludedBundleIDs.contains(frontBundle) else {
            lock.unlock()
            return
        }
        let matched = matcher.appendCharacter(ch, snippets: snippets)
        if let m = matched, let idx = snippets.firstIndex(where: { $0.id == m.id }) {
            snippets[idx].usageCount += 1
            settings.totalExpansions += 1
            settings.totalSavedKeystrokes += max(0, m.body.count - m.trigger.count)
        }
        let cb = onSnippetExpanded
        lock.unlock()

        if let matched {
            DispatchQueue.main.async {
                let clip = NSPasteboard.general.string(forType: .string) ?? ""
                let expanded = TextExpanderMatcher.expand(snippet: matched, clipboardText: clip)
                cb?(matched, expanded)
                self.injectExpansion(triggerLength: matched.trigger.count, output: expanded)
                self.persistNow()
            }
        }
    }

    private func injectExpansion(triggerLength: Int, output: ExpandedSnippetOutput) {
        let pb = NSPasteboard.general
        let backup = pb.string(forType: .string)
        for _ in 0..<triggerLength {
            postKey(51, flags: []) // Backspace
        }
        pb.clearContents()
        pb.setString(output.text, forType: .string)
        postKey(9, flags: .maskCommand) // Cmd+V
        for _ in 0..<output.cursorBacksteps {
            postKey(123, flags: []) // Left Arrow
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            if let backup {
                pb.clearContents()
                pb.setString(backup, forType: .string)
            }
        }
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else { return }
        down.flags = flags
        up.flags = flags
        down.setIntegerValueField(.eventSourceUserData, value: Self.syntheticTag)
        up.setIntegerValueField(.eventSourceUserData, value: Self.syntheticTag)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
