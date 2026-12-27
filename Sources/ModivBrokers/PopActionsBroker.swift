import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import Foundation

// MARK: - PopActions Models (#24 PopClip + Easydict Replacement)

public enum PopActionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case copy
    case webSearch
    case smartCalc
    case uppercase
    case lowercase
    case titleCase
    case stripFormatting
    case cleanURL
    case wordCount
    case speakTTS

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .copy: return "복사"
        case .webSearch: return "웹 검색"
        case .smartCalc: return "즉시 계산"
        case .uppercase: return "대문자"
        case .lowercase: return "소문자"
        case .titleCase: return "타이틀 케이스"
        case .stripFormatting: return "서식 제거"
        case .cleanURL: return "URL 세탁"
        case .wordCount: return "글자·단어 수"
        case .speakTTS: return "음성 읽기"
        }
    }

    public var titleEn: String {
        switch self {
        case .copy: return "Copy"
        case .webSearch: return "Web Search"
        case .smartCalc: return "Smart Calc"
        case .uppercase: return "UPPER"
        case .lowercase: return "lower"
        case .titleCase: return "Title Case"
        case .stripFormatting: return "Plain Text"
        case .cleanURL: return "Clean URL"
        case .wordCount: return "Word Count"
        case .speakTTS: return "Speak"
        }
    }

    public var iconSymbol: String {
        switch self {
        case .copy: return "doc.on.doc"
        case .webSearch: return "magnifyingglass"
        case .smartCalc: return "function"
        case .uppercase: return "textformat.size.larger"
        case .lowercase: return "textformat.size.smaller"
        case .titleCase: return "textformat"
        case .stripFormatting: return "sparkles"
        case .cleanURL: return "link"
        case .wordCount: return "number"
        case .speakTTS: return "speaker.wave.2.fill"
        }
    }
}

public struct PopActionsSettings: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var enabledActions: [PopActionKind]
    public var excludedBundleIDs: [String]
    public var autoHideSeconds: Double

    public init(
        enabled: Bool = false,
        enabledActions: [PopActionKind] = PopActionKind.allCases,
        excludedBundleIDs: [String] = [
            "com.1password.1password",
            "com.bitwarden.desktop",
            "com.apple.keychainaccess",
            "com.apple.Terminal",
            "com.mitchellh.ghostty"
        ],
        autoHideSeconds: Double = 4.5
    ) {
        self.enabled = enabled
        self.enabledActions = enabledActions
        self.excludedBundleIDs = excludedBundleIDs
        self.autoHideSeconds = autoHideSeconds
    }
}

public struct PopActionExecutionResult: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let action: PopActionKind
    public let inputPreview: String
    public let outputText: String
    public let summary: String
    public let copiedToClipboard: Bool
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        action: PopActionKind,
        inputPreview: String,
        outputText: String,
        summary: String,
        copiedToClipboard: Bool,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.action = action
        self.inputPreview = inputPreview
        self.outputText = outputText
        self.summary = summary
        self.copiedToClipboard = copiedToClipboard
        self.timestamp = timestamp
    }
}

// MARK: - Pure Testable Text Transform & Context Filter Engine

public enum PopTextTransformEngine {
    public static func availableActions(for text: String, enabledActions: [PopActionKind]) -> [PopActionKind] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let isURL = trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://")
        let calcEval = SmartMathEngine.shared.evaluateSheet(content: trimmed).lines.first
        let hasMathResult = (calcEval?.numericValue != nil && !(calcEval?.formatted.isEmpty ?? true))

        return enabledActions.filter { action in
            switch action {
            case .cleanURL:
                return isURL
            case .smartCalc:
                return hasMathResult
            default:
                return true
            }
        }
    }

    public static func apply(_ action: PopActionKind, to text: String) -> PopActionExecutionResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let preview = String(trimmed.prefix(48))
        switch action {
        case .copy:
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: trimmed, summary: "클립보드 복사", copiedToClipboard: true)
        case .webSearch:
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            let url = "https://www.google.com/search?q=\(encoded)"
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: url, summary: "웹 검색 URL 생성", copiedToClipboard: false)
        case .smartCalc:
            let eval = SmartMathEngine.shared.evaluateSheet(content: trimmed).lines.first
            let out = (eval?.formatted.isEmpty == false) ? (eval?.formatted ?? trimmed) : trimmed
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: out, summary: "계산 결과: \(out)", copiedToClipboard: true)
        case .uppercase:
            let out = trimmed.uppercased()
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: out, summary: "대문자 변환", copiedToClipboard: true)
        case .lowercase:
            let out = trimmed.lowercased()
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: out, summary: "소문자 변환", copiedToClipboard: true)
        case .titleCase:
            let out = trimmed.localizedCapitalized
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: out, summary: "타이틀 케이스 변환", copiedToClipboard: true)
        case .stripFormatting:
            let collapsed = trimmed
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: collapsed, summary: "서식 · 태그 제거", copiedToClipboard: true)
        case .cleanURL:
            let res = LinkRouterBroker.cleanTrackingParameters(urlString: trimmed)
            return PopActionExecutionResult(
                action: action,
                inputPreview: preview,
                outputText: res.cleaned,
                summary: "트래커 \(res.stripped.count)건 제거",
                copiedToClipboard: true
            )
        case .wordCount:
            let words = trimmed.split { $0.isWhitespace || $0.isNewline }.count
            let chars = trimmed.count
            let bytes = trimmed.utf8.count
            let out = "\(chars)자 · \(words)단어 · \(bytes)B"
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: out, summary: out, copiedToClipboard: false)
        case .speakTTS:
            return PopActionExecutionResult(action: action, inputPreview: preview, outputText: trimmed, summary: "음성 읽기 시작", copiedToClipboard: false)
        }
    }
}

// MARK: - PopActionsBroker

public final class PopActionsBroker: @unchecked Sendable {
    public static let shared = PopActionsBroker()
    private static let ownerID = "modiv.popactions"

    private let lock = NSLock()
    private var settings = PopActionsSettings()
    private var recentResults: [PopActionExecutionResult] = []
    private var tapToken: GlobalEventTapHub.SubscriptionToken?
    private var mouseDownPoint: CGPoint?
    private var floatingPanel: NSPanel?
    private var autoHideWorkItem: DispatchWorkItem?
    private let synthesizer = AVSpeechSynthesizer()

    public var onPersistSettings: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    public func currentSettings() -> PopActionsSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func updateSettings(_ mutate: (inout PopActionsSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        let cb = onPersistSettings
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
        reconcileEventTap(enabled: copy.enabled)
    }

    public func importSettingsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(PopActionsSettings.self, from: data) else { return }
        lock.lock()
        settings = decoded
        lock.unlock()
    }

    public func exportSettingsJSON() -> String {
        guard let data = try? JSONEncoder().encode(currentSettings()), let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    public func isExcludedApp(bundleID: String) -> Bool {
        let cur = currentSettings()
        return cur.excludedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public func recentExecutions(limit: Int = 12) -> [PopActionExecutionResult] {
        lock.lock()
        defer { lock.unlock() }
        return Array(recentResults.suffix(limit).reversed())
    }

    @discardableResult
    public func executeAction(_ action: PopActionKind, on text: String, performSideEffects: Bool = true) -> PopActionExecutionResult {
        let res = PopTextTransformEngine.apply(action, to: text)
        lock.lock()
        recentResults.append(res)
        if recentResults.count > 40 { recentResults.removeFirst(recentResults.count - 40) }
        lock.unlock()

        if performSideEffects {
            if res.copiedToClipboard {
                ClipboardProBroker.shared.copyPlainString(res.outputText)
            }
            if action == .webSearch, let url = URL(string: res.outputText) {
                NSWorkspace.shared.open(url)
            }
            if action == .speakTTS {
                speak(res.outputText)
            }
        }
        return res
    }

    public func speak(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    public func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    public func readSelectedTextViaAX() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObj) == .success,
              let focused = focusedObj else { return nil }
        let focusedElement = unsafeBitCast(focused, to: AXUIElement.self)
        var selectedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedElement, kAXSelectedTextAttribute as CFString, &selectedObj) == .success,
              let text = selectedObj as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func start() {
        reconcileEventTap(enabled: currentSettings().enabled)
    }

    public func stop() {
        reconcileEventTap(enabled: false)
        stopSpeaking()
        DispatchQueue.main.async { [weak self] in
            self?.closeFloatingPanelOnMain()
        }
    }

    public func teardown() {
        stop()
        lock.lock()
        recentResults.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(14 * 1024 + recentExecutions().count * 160)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "popactions.status":
            let st = currentSettings()
            return ["ok": true, "enabled": st.enabled, "actions_count": st.enabledActions.count]
        default:
            return ["ok": false, "error": "unknown_popactions_command", "command": command]
        }
    }

    private func reconcileEventTap(enabled: Bool) {
        lock.lock()
        let existing = tapToken
        lock.unlock()

        if enabled && existing == nil {
            let mask = GlobalEventTapHub.mask(for: [.leftMouseDown, .leftMouseUp])
            let token = GlobalEventTapHub.shared.register(owner: Self.ownerID, eventsOfInterest: mask, priority: 25) { [weak self] type, event in
                self?.handleMouseEvent(type: type, event: event)
                return Unmanaged.passUnretained(event)
            }
            lock.lock()
            tapToken = token
            lock.unlock()
        } else if !enabled, let existing {
            lock.lock()
            tapToken = nil
            lock.unlock()
            GlobalEventTapHub.shared.unregister(token: existing)
        }
    }

    private func handleMouseEvent(type: CGEventType, event: CGEvent) {
        if type == .leftMouseDown {
            lock.lock()
            mouseDownPoint = event.location
            lock.unlock()
            return
        }
        guard type == .leftMouseUp else { return }
        lock.lock()
        let startPt = mouseDownPoint
        mouseDownPoint = nil
        lock.unlock()

        let endPt = event.location
        let clicks = event.getIntegerValueField(.mouseEventClickState)
        let dragDist = startPt.map { hypot(endPt.x - $0.x, endPt.y - $0.y) } ?? 0
        guard dragDist >= 12.0 || clicks >= 2 else { return }
        guard !IsSecureEventInputEnabled() else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self else { return }
            if let frontID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, self.isExcludedApp(bundleID: frontID) {
                return
            }
            guard let selected = self.readSelectedTextViaAX() else { return }
            let cfg = self.currentSettings()
            let actions = PopTextTransformEngine.availableActions(for: selected, enabledActions: cfg.enabledActions)
            guard !actions.isEmpty else { return }
            self.showFloatingPanelOnMain(selectedText: selected, actions: Array(actions.prefix(6)), autoHideSeconds: cfg.autoHideSeconds)
        }
    }

    @MainActor
    private func showFloatingPanelOnMain(selectedText: String, actions: [PopActionKind], autoHideSeconds: Double) {
        closeFloatingPanelOnMain()
        let mouse = NSEvent.mouseLocation
        let width = CGFloat(actions.count) * 76 + 16
        let height: CGFloat = 38
        let origin = CGPoint(x: mouse.x - width / 2, y: mouse.y + 16)

        let panel = NSPanel(
            contentRect: CGRect(origin: origin, size: CGSize(width: width, height: height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]

        let container = NSView(frame: CGRect(origin: .zero, size: CGSize(width: width, height: height)))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(srgbRed: 0.09, green: 0.13, blue: 0.22, alpha: 0.94).cgColor
        container.layer?.cornerRadius = 11

        let stack = NSStackView(frame: container.bounds.insetBy(dx: 8, dy: 4))
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.distribution = .fillEqually

        for act in actions {
            let btn = PopActionCallbackButton(title: act.titleKo) { [weak self] in
                _ = self?.executeAction(act, on: selectedText, performSideEffects: true)
                self?.closeFloatingPanelOnMain()
            }
            btn.bezelStyle = .recessed
            btn.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            btn.contentTintColor = .white
            stack.addArrangedSubview(btn)
        }
        container.addSubview(stack)
        panel.contentView = container
        panel.orderFrontRegardless()
        floatingPanel = panel

        autoHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.closeFloatingPanelOnMain()
        }
        autoHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1.5, autoHideSeconds), execute: work)
    }

    @MainActor
    private func closeFloatingPanelOnMain() {
        autoHideWorkItem?.cancel()
        floatingPanel?.orderOut(nil)
        floatingPanel?.contentView = nil
        floatingPanel?.close()
        floatingPanel = nil
    }
}

private final class PopActionCallbackButton: NSButton {
    private let handler: () -> Void
    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        self.title = title
        self.target = self
        self.action = #selector(runHandler)
    }
    required init?(coder: NSCoder) { nil }
    @objc private func runHandler() { handler() }
}
