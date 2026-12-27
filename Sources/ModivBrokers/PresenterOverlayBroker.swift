import AppKit
import Carbon
import CoreGraphics
import Foundation

// MARK: - Presenter, Focus Dimming & KeyCastr Models (HazeOver + Presentify + KeyCastr Replacement)

public enum DimTonePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case midnight
    case obsidian
    case warm

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .midnight: return "미드나잇 블루"
        case .obsidian: return "옵시디언 블랙"
        case .warm: return "웜 앰버"
        }
    }
}

public enum KeycastPosition: String, Codable, CaseIterable, Sendable, Identifiable {
    case bottomCenter
    case bottomRight
    case topRight

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .bottomCenter: return "하단 중앙"
        case .bottomRight: return "우측 하단"
        case .topRight: return "우측 상단"
        }
    }
}

public struct PresenterSettings: Codable, Sendable, Equatable {
    public var dimEnabled: Bool
    public var dimOpacity: Double
    public var dimTone: DimTonePreset
    public var keycasterEnabled: Bool
    public var keycasterPosition: KeycastPosition
    public var keycasterShortcutsOnly: Bool
    public var annotationColorHex: String
    public var annotationWidth: Double
    public var spotlightEnabled: Bool
    public var spotlightRadius: Double

    public init(
        dimEnabled: Bool = false,
        dimOpacity: Double = 0.45,
        dimTone: DimTonePreset = .midnight,
        keycasterEnabled: Bool = false,
        keycasterPosition: KeycastPosition = .bottomCenter,
        keycasterShortcutsOnly: Bool = true,
        annotationColorHex: String = "#2563EB",
        annotationWidth: Double = 4.0,
        spotlightEnabled: Bool = false,
        spotlightRadius: Double = 110.0
    ) {
        self.dimEnabled = dimEnabled
        self.dimOpacity = dimOpacity
        self.dimTone = dimTone
        self.keycasterEnabled = keycasterEnabled
        self.keycasterPosition = keycasterPosition
        self.keycasterShortcutsOnly = keycasterShortcutsOnly
        self.annotationColorHex = annotationColorHex
        self.annotationWidth = annotationWidth
        self.spotlightEnabled = spotlightEnabled
        self.spotlightRadius = spotlightRadius
    }
}

public struct KeycastEvent: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let displayKeys: String
    public let timestamp: Date

    public init(id: UUID = UUID(), displayKeys: String, timestamp: Date = Date()) {
        self.id = id
        self.displayKeys = displayKeys
        self.timestamp = timestamp
    }
}

public enum AnnotationToolKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case freehand
    case arrow
    case rect

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .freehand: return "자유 펜"
        case .arrow: return "화살표"
        case .rect: return "사각형"
        }
    }
}

public struct AnnotationStroke: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var points: [CGPoint]
    public var colorHex: String
    public var lineWidth: Double
    public var kind: AnnotationToolKind

    public init(
        id: UUID = UUID(),
        points: [CGPoint],
        colorHex: String = "#2563EB",
        lineWidth: Double = 4.0,
        kind: AnnotationToolKind = .freehand
    ) {
        self.id = id
        self.points = points
        self.colorHex = colorHex
        self.lineWidth = lineWidth
        self.kind = kind
    }
}

// MARK: - Pure Testable Keycast Formatter & Annotation Canvas State

public enum KeycastFormatter {
    private static let keyCodeMap: [Int64: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        31: "O", 32: "U", 34: "I", 35: "P", 36: "Return", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        48: "Tab", 49: "Space", 51: "Delete", 53: "Esc",
        123: "Left", 124: "Right", 125: "Down", 126: "Up"
    ]

    public static func format(
        keyCode: Int64,
        flags: CGEventFlags,
        shortcutsOnly: Bool = true,
        isSecureInput: Bool = false
    ) -> String? {
        if isSecureInput { return nil }
        let hasModifier = flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate)
        if shortcutsOnly && !hasModifier {
            return nil
        }
        guard let keyName = keyCodeMap[keyCode] else { return nil }
        var prefix = ""
        if flags.contains(.maskControl) { prefix += "⌃" }
        if flags.contains(.maskAlternate) { prefix += "⌥" }
        if flags.contains(.maskShift) { prefix += "⇧" }
        if flags.contains(.maskCommand) { prefix += "⌘" }
        return prefix + keyName
    }
}

public struct AnnotationCanvasState: Sendable, Equatable {
    public var strokes: [AnnotationStroke] = []
    public var redoStack: [AnnotationStroke] = []

    public init() {}

    public mutating func addStroke(_ stroke: AnnotationStroke) {
        strokes.append(stroke)
        redoStack.removeAll()
    }

    public mutating func undo() {
        guard let last = strokes.popLast() else { return }
        redoStack.append(last)
    }

    public mutating func redo() {
        guard let item = redoStack.popLast() else { return }
        strokes.append(item)
    }

    public mutating func clear() {
        strokes.removeAll()
        redoStack.removeAll()
    }
}

// MARK: - Live Screen Overlays (Keycast HUD, Full-Screen Annotation, Cursor Spotlight)

private final class ScreenAnnotationPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

private final class ScreenAnnotationDrawingView: NSView {
    var strokes: [AnnotationStroke] = []
    var currentPoints: [CGPoint] = []
    var lineWidth: CGFloat = 4.0
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let hint = NSTextField(labelWithString: "화면 판서 활성 중 · 드래그로 그리기 · ESC 종료")
        hint.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        hint.textColor = .white
        hint.alignment = .center
        hint.wantsLayer = true
        hint.layer?.backgroundColor = NSColor(srgbRed: 0.08, green: 0.12, blue: 0.22, alpha: 0.85).cgColor
        hint.layer?.cornerRadius = 10
        hint.frame = NSRect(x: (frameRect.width - 310) / 2, y: frameRect.height - 54, width: 310, height: 30)
        addSubview(hint)
    }

    required init?(coder: NSCoder) { nil }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        currentPoints = [pt]
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        currentPoints.append(pt)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if currentPoints.count >= 2 {
            strokes.append(AnnotationStroke(points: currentPoints, lineWidth: Double(lineWidth)))
        }
        currentPoints.removeAll()
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            onClose?()
            return
        }
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "z" {
            _ = strokes.popLast()
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(NSColor(srgbRed: 0.15, green: 0.45, blue: 0.98, alpha: 0.95).cgColor)

        for s in strokes where s.points.count >= 2 {
            ctx.setLineWidth(CGFloat(s.lineWidth))
            ctx.beginPath()
            ctx.move(to: s.points[0])
            for pt in s.points.dropFirst() { ctx.addLine(to: pt) }
            ctx.strokePath()
        }
        if currentPoints.count >= 2 {
            ctx.setLineWidth(lineWidth)
            ctx.beginPath()
            ctx.move(to: currentPoints[0])
            for pt in currentPoints.dropFirst() { ctx.addLine(to: pt) }
            ctx.strokePath()
        }
    }
}

private final class CursorSpotlightView: NSView {
    var cursorPoint: CGPoint = .zero { didSet { needsDisplay = true } }
    var radius: CGFloat = 110 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        let path = CGMutablePath()
        path.addRect(bounds)
        let circleRect = CGRect(x: cursorPoint.x - radius, y: cursorPoint.y - radius, width: radius * 2, height: radius * 2)
        path.addEllipse(in: circleRect)
        ctx.addPath(path)
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.52).cgColor)
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
    }
}

// MARK: - PresenterOverlayBroker

public final class PresenterOverlayBroker: @unchecked Sendable {
    public static let shared = PresenterOverlayBroker()
    private static let ownerID = "modiv.presenter"
    private static let spotlightOwnerID = "modiv.presenter.spotlight"

    private let lock = NSLock()
    private var settings = PresenterSettings()
    private var recentKeycasts: [KeycastEvent] = []
    private var tapToken: GlobalEventTapHub.SubscriptionToken?
    private var spotlightToken: GlobalEventTapHub.SubscriptionToken?
    private var dimPanels: [NSPanel] = []
    private var keycastPanel: NSPanel?
    private var keycastHideWorkItem: DispatchWorkItem?
    private var annotationPanel: ScreenAnnotationPanel?
    private var spotlightPanel: NSPanel?
    private var spotlightView: CursorSpotlightView?

    public var onPersistSettings: (@Sendable (String) -> Void)?
    public var onKeycastFired: (@Sendable (KeycastEvent) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    public func currentSettings() -> PresenterSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func recentEvents(limit: Int = 8) -> [KeycastEvent] {
        lock.lock()
        defer { lock.unlock() }
        return Array(recentKeycasts.suffix(limit))
    }

    public func updateSettings(_ mutate: (inout PresenterSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        let cb = onPersistSettings
        lock.unlock()

        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
        reconcileRuntime(for: copy)
    }

    public func importSettingsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(PresenterSettings.self, from: data) else { return }
        lock.lock()
        settings = decoded
        lock.unlock()
    }

    public func exportSettingsJSON() -> String {
        let copy = currentSettings()
        guard let data = try? JSONEncoder().encode(copy), let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    public func triggerSampleKeycast(_ keys: String = "⌘⇧4") {
        let ev = KeycastEvent(displayKeys: keys)
        lock.lock()
        recentKeycasts.append(ev)
        if recentKeycasts.count > 20 { recentKeycasts.removeFirst(recentKeycasts.count - 20) }
        let pos = settings.keycasterPosition
        let cb = onKeycastFired
        lock.unlock()
        cb?(ev)
        DispatchQueue.main.async { [weak self] in
            self?.showKeycastHUDOnMain(text: keys, position: pos)
        }
    }

    public func isAnnotationOverlayOpen() -> Bool {
        if Thread.isMainThread {
            return annotationPanel?.isVisible == true
        }
        return false
    }

    public func toggleAnnotationOverlay() {
        let width = CGFloat(currentSettings().annotationWidth)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.annotationPanel?.isVisible == true {
                self.closeAnnotationOverlayOnMain()
            } else {
                self.showAnnotationOverlayOnMain(lineWidth: width)
            }
        }
    }

    public func closeAnnotationOverlay() {
        DispatchQueue.main.async { [weak self] in
            self?.closeAnnotationOverlayOnMain()
        }
    }

    public func start() {
        reconcileRuntime(for: currentSettings())
    }

    public func stop() {
        lock.lock()
        let token = tapToken
        tapToken = nil
        let spToken = spotlightToken
        spotlightToken = nil
        lock.unlock()
        if let token {
            GlobalEventTapHub.shared.unregister(token: token)
        }
        if let spToken {
            GlobalEventTapHub.shared.unregister(token: spToken)
        }
        DispatchQueue.main.async { [weak self] in
            self?.closeAllPanelsOnMain()
        }
    }

    public func teardown() {
        stop()
        lock.lock()
        recentKeycasts.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(14 * 1024 + recentEvents().count * 128)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "presenter.status":
            let st = currentSettings()
            return ["ok": true, "dim": st.dimEnabled, "keycaster": st.keycasterEnabled, "spotlight": st.spotlightEnabled]
        default:
            return ["ok": false, "error": "unknown_presenter_command", "command": command]
        }
    }

    private func reconcileRuntime(for cfg: PresenterSettings) {
        // KeyCastr EventTap
        lock.lock()
        let existingToken = tapToken
        let existingSpToken = spotlightToken
        lock.unlock()

        if cfg.keycasterEnabled && existingToken == nil {
            let mask = GlobalEventTapHub.mask(for: [.keyDown])
            let token = GlobalEventTapHub.shared.register(owner: Self.ownerID, eventsOfInterest: mask, priority: 40) { [weak self] _, event in
                self?.handleKeyDown(event)
                return Unmanaged.passUnretained(event)
            }
            lock.lock()
            tapToken = token
            lock.unlock()
        } else if !cfg.keycasterEnabled, let token = existingToken {
            lock.lock()
            tapToken = nil
            lock.unlock()
            GlobalEventTapHub.shared.unregister(token: token)
        }

        // Spotlight EventTap (only when spotlightEnabled == true)
        if cfg.spotlightEnabled && existingSpToken == nil {
            let mask = GlobalEventTapHub.mask(for: [.mouseMoved, .leftMouseDragged])
            let token = GlobalEventTapHub.shared.register(owner: Self.spotlightOwnerID, eventsOfInterest: mask, priority: 20) { [weak self] _, event in
                let loc = NSEvent.mouseLocation
                DispatchQueue.main.async {
                    self?.updateSpotlightLocationOnMain(loc)
                }
                return Unmanaged.passUnretained(event)
            }
            lock.lock()
            spotlightToken = token
            lock.unlock()
        } else if !cfg.spotlightEnabled, let spToken = existingSpToken {
            lock.lock()
            spotlightToken = nil
            lock.unlock()
            GlobalEventTapHub.shared.unregister(token: spToken)
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if cfg.dimEnabled {
                self.showDimPanelsOnMain(opacity: cfg.dimOpacity, tone: cfg.dimTone)
            } else {
                self.closeDimPanelsOnMain()
            }
            if cfg.spotlightEnabled {
                self.showSpotlightPanelOnMain(radius: CGFloat(cfg.spotlightRadius))
            } else {
                self.closeSpotlightPanelOnMain()
            }
        }
    }

    private func handleKeyDown(_ event: CGEvent) {
        let cfg = currentSettings()
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard let formatted = KeycastFormatter.format(
            keyCode: keyCode,
            flags: event.flags,
            shortcutsOnly: cfg.keycasterShortcutsOnly,
            isSecureInput: IsSecureEventInputEnabled()
        ) else { return }

        let ev = KeycastEvent(displayKeys: formatted)
        lock.lock()
        recentKeycasts.append(ev)
        if recentKeycasts.count > 20 { recentKeycasts.removeFirst(recentKeycasts.count - 20) }
        let cb = onKeycastFired
        lock.unlock()
        cb?(ev)

        DispatchQueue.main.async { [weak self] in
            self?.showKeycastHUDOnMain(text: formatted, position: cfg.keycasterPosition)
        }
    }

    @MainActor
    private func showKeycastHUDOnMain(text: String, position: KeycastPosition) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let vis = screen.visibleFrame
        let width: CGFloat = max(120, CGFloat(text.count) * 18 + 44)
        let height: CGFloat = 52
        let origin: CGPoint
        switch position {
        case .bottomCenter:
            origin = CGPoint(x: vis.midX - width / 2, y: vis.minY + 48)
        case .bottomRight:
            origin = CGPoint(x: vis.maxX - width - 36, y: vis.minY + 48)
        case .topRight:
            origin = CGPoint(x: vis.maxX - width - 36, y: vis.maxY - height - 36)
        }

        let panel = keycastPanel ?? NSPanel(
            contentRect: CGRect(origin: origin, size: CGSize(width: width, height: height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.setFrame(CGRect(origin: origin, size: CGSize(width: width, height: height)), display: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]

        let box = NSView(frame: CGRect(origin: .zero, size: CGSize(width: width, height: height)))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor(srgbRed: 0.08, green: 0.12, blue: 0.20, alpha: 0.90).cgColor
        box.layer?.cornerRadius = 14

        let label = NSTextField(labelWithString: text)
        label.font = NSFont.monospacedSystemFont(ofSize: 22, weight: .bold)
        label.textColor = .white
        label.alignment = .center
        label.frame = CGRect(x: 8, y: 12, width: width - 16, height: 28)
        box.addSubview(label)
        panel.contentView = box
        panel.orderFrontRegardless()
        keycastPanel = panel

        keycastHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.keycastPanel?.orderOut(nil)
            self?.keycastPanel?.contentView = nil
        }
        keycastHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    @MainActor
    private func showAnnotationOverlayOnMain(lineWidth: CGFloat) {
        closeAnnotationOverlayOnMain()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let panel = ScreenAnnotationPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.onEscape = { [weak self] in self?.closeAnnotationOverlayOnMain() }

        let view = ScreenAnnotationDrawingView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.lineWidth = lineWidth
        view.onClose = { [weak self] in self?.closeAnnotationOverlayOnMain() }
        panel.contentView = view
        panel.makeKeyAndOrderFront(nil)
        annotationPanel = panel
    }

    @MainActor
    private func closeAnnotationOverlayOnMain() {
        annotationPanel?.orderOut(nil)
        annotationPanel?.contentView = nil
        annotationPanel?.close()
        annotationPanel = nil
    }

    @MainActor
    private func showSpotlightPanelOnMain(radius: CGFloat) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        if spotlightPanel == nil {
            let panel = NSPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.hasShadow = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let view = CursorSpotlightView(frame: CGRect(origin: .zero, size: screen.frame.size))
            view.radius = radius
            view.cursorPoint = NSEvent.mouseLocation
            panel.contentView = view
            panel.orderFrontRegardless()
            spotlightPanel = panel
            spotlightView = view
        } else {
            spotlightView?.radius = radius
        }
    }

    @MainActor
    private func updateSpotlightLocationOnMain(_ screenPoint: CGPoint) {
        guard let panel = spotlightPanel, let view = spotlightView else { return }
        let local = CGPoint(x: screenPoint.x - panel.frame.minX, y: screenPoint.y - panel.frame.minY)
        view.cursorPoint = local
    }

    @MainActor
    private func closeSpotlightPanelOnMain() {
        spotlightPanel?.orderOut(nil)
        spotlightPanel?.contentView = nil
        spotlightPanel?.close()
        spotlightPanel = nil
        spotlightView = nil
    }

    @MainActor
    private func showDimPanelsOnMain(opacity: Double, tone: DimTonePreset) {
        closeDimPanelsOnMain()
        let color: NSColor
        switch tone {
        case .midnight: color = NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: opacity)
        case .obsidian: color = NSColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: opacity)
        case .warm: color = NSColor(srgbRed: 0.12, green: 0.09, blue: 0.05, alpha: opacity)
        }
        var created: [NSPanel] = []
        for screen in NSScreen.screens {
            let panel = NSPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = color
            panel.ignoresMouseEvents = true
            panel.hasShadow = false
            panel.level = .normal
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.orderBack(nil)
            created.append(panel)
        }
        dimPanels = created
    }

    @MainActor
    private func closeDimPanelsOnMain() {
        for p in dimPanels {
            p.orderOut(nil)
            p.close()
        }
        dimPanels.removeAll()
    }

    @MainActor
    private func closeAllPanelsOnMain() {
        keycastHideWorkItem?.cancel()
        keycastPanel?.orderOut(nil)
        keycastPanel?.contentView = nil
        keycastPanel?.close()
        keycastPanel = nil
        closeAnnotationOverlayOnMain()
        closeSpotlightPanelOnMain()
        closeDimPanelsOnMain()
    }
}
