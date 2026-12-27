import AppKit
import ApplicationServices
import Foundation

// MARK: - DialogJump Models (#26 Default Folder X Replacement)

public struct FavoriteFolder: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var path: String
    public var hotkeyIndex: Int
    public var iconSymbol: String

    public init(id: UUID = UUID(), name: String, path: String, hotkeyIndex: Int, iconSymbol: String = "folder.fill") {
        self.id = id
        self.name = name
        self.path = path
        self.hotkeyIndex = hotkeyIndex
        self.iconSymbol = iconSymbol
    }
}

public struct FinderWindowSnapshot: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let path: String

    public init(title: String, path: String) {
        self.id = path
        self.title = title
        self.path = path
    }
}

public struct ActiveDialogInfo: Sendable, Equatable {
    public let appName: String
    public let bundleID: String
    public let role: String
    public let frame: CGRect
    public let isSavePanel: Bool

    public init(appName: String, bundleID: String, role: String, frame: CGRect, isSavePanel: Bool) {
        self.appName = appName
        self.bundleID = bundleID
        self.role = role
        self.frame = frame
        self.isSavePanel = isSavePanel
    }
}

public struct DialogJumpSettings: Codable, Sendable, Equatable {
    public var autoAttachEnabled: Bool
    public var favorites: [FavoriteFolder]
    public var recentPaths: [String]

    public init(
        autoAttachEnabled: Bool = false,
        favorites: [FavoriteFolder] = DialogJumpMatcher.defaultFavorites(),
        recentPaths: [String] = []
    ) {
        self.autoAttachEnabled = autoAttachEnabled
        self.favorites = favorites
        self.recentPaths = recentPaths
    }
}

// MARK: - Pure Testable Dialog Matcher & Path Helpers

public enum DialogJumpMatcher {
    public static func isFileDialog(role: String, subrole: String, title: String, hasOutlineOrBrowser: Bool = false) -> Bool {
        let lowerTitle = title.lowercased()
        let fileKeywords = ["open", "save", "export", "import", "choose", "열기", "저장", "내보내기", "선택", "가져오기"]
        let titleMatches = fileKeywords.contains { lowerTitle.contains($0) }
        if role == "AXSheet" && (titleMatches || hasOutlineOrBrowser) { return true }
        if (role == "AXWindow" || role == "AXDialog") && (subrole == "AXDialog" || subrole == "AXSystemDialog") && (titleMatches || hasOutlineOrBrowser) {
            return true
        }
        return false
    }

    public static func normalizePath(_ raw: String, homePath: String = NSHomeDirectory()) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let expanded: String
        if trimmed == "~" {
            expanded = homePath
        } else if trimmed.hasPrefix("~/") {
            expanded = (homePath as NSString).appendingPathComponent(String(trimmed.dropFirst(2)))
        } else {
            expanded = trimmed
        }
        return (expanded as NSString).standardizingPath
    }

    public static func mergeRecentPaths(existing: [String], adding: String, limit: Int = 12) -> [String] {
        let norm = normalizePath(adding)
        guard !norm.isEmpty else { return existing }
        var out = existing.filter { $0 != norm }
        out.insert(norm, at: 0)
        return Array(out.prefix(max(1, limit)))
    }

    public static func defaultFavorites(homePath: String = NSHomeDirectory()) -> [FavoriteFolder] {
        let ns = homePath as NSString
        return [
            FavoriteFolder(name: "다운로드", path: ns.appendingPathComponent("Downloads"), hotkeyIndex: 1, iconSymbol: "arrow.down.circle.fill"),
            FavoriteFolder(name: "데스크탑", path: ns.appendingPathComponent("Desktop"), hotkeyIndex: 2, iconSymbol: "menubar.dock.rectangle"),
            FavoriteFolder(name: "문서", path: ns.appendingPathComponent("Documents"), hotkeyIndex: 3, iconSymbol: "doc.fill"),
            FavoriteFolder(name: "홈 폴더", path: homePath, hotkeyIndex: 4, iconSymbol: "house.fill"),
            FavoriteFolder(name: "응용 프로그램", path: "/Applications", hotkeyIndex: 5, iconSymbol: "square.grid.2x2.fill")
        ]
    }
}

// MARK: - DialogJumpBroker

public final class DialogJumpBroker: @unchecked Sendable {
    public static let shared = DialogJumpBroker()
    private static let ownerID = "modiv.dialogjump"

    private let lock = NSLock()
    private var settings = DialogJumpSettings()
    private var attachPanel: NSPanel?

    public var onPersistSettings: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    public func currentSettings() -> DialogJumpSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func updateSettings(_ mutate: (inout DialogJumpSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        let cb = onPersistSettings
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
        reconcileAutoAttach(enabled: copy.autoAttachEnabled)
    }

    public func importSettingsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(DialogJumpSettings.self, from: data) else { return }
        lock.lock()
        settings = decoded
        lock.unlock()
    }

    public func exportSettingsJSON() -> String {
        guard let data = try? JSONEncoder().encode(currentSettings()), let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    public func detectActiveFileDialog() -> ActiveDialogInfo? {
        guard let front = NSWorkspace.shared.frontmostApplication else { return nil }
        let appEl = AXUIElementCreateApplication(front.processIdentifier)
        var winObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &winObj) == .success,
              let winRef = winObj else { return nil }
        let winEl = unsafeBitCast(winRef, to: AXUIElement.self)

        var roleObj: CFTypeRef?
        var subroleObj: CFTypeRef?
        var titleObj: CFTypeRef?
        AXUIElementCopyAttributeValue(winEl, kAXRoleAttribute as CFString, &roleObj)
        AXUIElementCopyAttributeValue(winEl, kAXSubroleAttribute as CFString, &subroleObj)
        AXUIElementCopyAttributeValue(winEl, kAXTitleAttribute as CFString, &titleObj)

        let role = (roleObj as? String) ?? ""
        let subrole = (subroleObj as? String) ?? ""
        let title = (titleObj as? String) ?? ""
        if DialogJumpMatcher.isFileDialog(role: role, subrole: subrole, title: title) {
            return ActiveDialogInfo(
                appName: front.localizedName ?? "App",
                bundleID: front.bundleIdentifier ?? "",
                role: role,
                frame: .zero,
                isSavePanel: title.localizedCaseInsensitiveContains("save") || title.contains("저장")
            )
        }
        return nil
    }

    public func discoverOpenFinderWindows() -> [FinderWindowSnapshot] {
        let source = """
        tell application "System Events"
            if not (exists process "Finder") then return ""
        end tell
        tell application "Finder"
            set outList to {}
            repeat with w in Finder windows
                try
                    set p to POSIX path of (target of w as alias)
                    set end of outList to p
                end try
            end repeat
            set AppleScript's text item delimiters to linefeed
            return outList as text
        end tell
        """
        guard let script = NSAppleScript(source: source) else { return [] }
        var err: NSDictionary?
        let res = script.executeAndReturnError(&err)
        guard err == nil, let str = res.stringValue, !str.isEmpty else { return [] }
        var seen = Set<String>()
        return str.components(separatedBy: .newlines).compactMap { raw in
            let norm = DialogJumpMatcher.normalizePath(raw)
            guard !norm.isEmpty, !seen.contains(norm) else { return nil }
            seen.insert(norm)
            let title = URL(fileURLWithPath: norm).lastPathComponent
            return FinderWindowSnapshot(title: title.isEmpty ? norm : title, path: norm)
        }
    }

    @discardableResult
    public func jumpToFolder(path: String) -> Bool {
        let norm = DialogJumpMatcher.normalizePath(path)
        guard !norm.isEmpty, FileManager.default.fileExists(atPath: norm) else { return false }
        updateSettings { st in
            st.recentPaths = DialogJumpMatcher.mergeRecentPaths(existing: st.recentPaths, adding: norm)
        }
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: norm)
        return true
    }

    public func start() {
        reconcileAutoAttach(enabled: currentSettings().autoAttachEnabled)
    }

    public func stop() {
        DemandDrivenScheduler.shared.unregister(owner: Self.ownerID)
        DispatchQueue.main.async { [weak self] in
            self?.closeAttachPanelOnMain()
        }
    }

    public func teardown() {
        stop()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(14 * 1024)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "dialogjump.status":
            let st = currentSettings()
            return ["ok": true, "auto_attach": st.autoAttachEnabled, "favorites_count": st.favorites.count]
        default:
            return ["ok": false, "error": "unknown_dialogjump_command", "command": command]
        }
    }

    private func reconcileAutoAttach(enabled: Bool) {
        if enabled {
            DemandDrivenScheduler.shared.register(owner: Self.ownerID, tier: .menuBar, interval: 1.0) { [weak self] in
                guard let self else { return }
                if self.detectActiveFileDialog() == nil {
                    DispatchQueue.main.async { self.closeAttachPanelOnMain() }
                }
            }
        } else {
            DemandDrivenScheduler.shared.unregister(owner: Self.ownerID)
            DispatchQueue.main.async { [weak self] in
                self?.closeAttachPanelOnMain()
            }
        }
    }

    @MainActor
    private func closeAttachPanelOnMain() {
        attachPanel?.orderOut(nil)
        attachPanel?.contentView = nil
        attachPanel?.close()
        attachPanel = nil
    }
}
