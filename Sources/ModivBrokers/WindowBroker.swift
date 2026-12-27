import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// MARK: - Window Models

public struct WindowEntry: Sendable, Codable, Identifiable, Equatable {
    public var id: Int { windowID }
    public let windowID: Int
    public let pid: Int32
    public let appName: String
    public let title: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(
        windowID: Int,
        pid: Int32,
        appName: String,
        title: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double
    ) {
        self.windowID = windowID
        self.pid = pid
        self.appName = appName
        self.title = title
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func toDictionary() -> [String: Any] {
        [
            "window_id": windowID,
            "pid": Int(pid),
            "app_name": appName,
            "title": title,
            "x": Int(x.rounded()),
            "y": Int(y.rounded()),
            "width": Int(width.rounded()),
            "height": Int(height.rounded())
        ]
    }
}

public enum WindowLayoutCategory: String, CaseIterable, Sendable, Identifiable {
    case halves
    case quarters
    case thirds
    case sixths
    case focus

    public var id: String { rawValue }
}

/// 20+ 상용 레이아웃 프리셋 메타데이터(시각 미니 프리뷰 정규화 사각형 포함).
public struct WindowLayoutPresetSpec: Identifiable, Sendable, Equatable {
    public let id: String
    public let category: WindowLayoutCategory
    public let titleKo: String
    public let titleEn: String
    public let shortcutHint: String
    public let normalizedRect: CGRect

    public init(
        id: String,
        category: WindowLayoutCategory,
        titleKo: String,
        titleEn: String,
        shortcutHint: String,
        normalizedRect: CGRect
    ) {
        self.id = id
        self.category = category
        self.titleKo = titleKo
        self.titleEn = titleEn
        self.shortcutHint = shortcutHint
        self.normalizedRect = normalizedRect
    }
}

public enum MonitorDirection: String, Sendable {
    case next
    case previous
}

public enum WindowStashEdge: String, Codable, Sendable, CaseIterable {
    case left
    case right
}

public struct StashedWindowRecord: Identifiable, Codable, Sendable, Equatable {
    public var id: String { "\(pid):\(windowID)" }
    public let windowID: Int
    public let pid: Int32
    public let appName: String
    public let title: String
    public let edge: WindowStashEdge
    public let originalX: Double
    public let originalY: Double
    public let originalWidth: Double
    public let originalHeight: Double
    public let peekWidth: Double

    public var originalRect: CGRect {
        CGRect(x: originalX, y: originalY, width: originalWidth, height: originalHeight)
    }

    public init(
        windowID: Int,
        pid: Int32,
        appName: String,
        title: String,
        edge: WindowStashEdge,
        originalRect: CGRect,
        peekWidth: Double = 28
    ) {
        self.windowID = windowID
        self.pid = pid
        self.appName = appName
        self.title = title
        self.edge = edge
        self.originalX = originalRect.origin.x
        self.originalY = originalRect.origin.y
        self.originalWidth = originalRect.size.width
        self.originalHeight = originalRect.size.height
        self.peekWidth = peekWidth
    }
}

public struct WorkspaceWindowSlot: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let bundleID: String
    public let appName: String
    public let titleHint: String
    public let displayIndex: Int
    public let normalizedX: Double
    public let normalizedY: Double
    public let normalizedW: Double
    public let normalizedH: Double

    public init(
        id: UUID = UUID(),
        bundleID: String,
        appName: String,
        titleHint: String = "",
        displayIndex: Int = 0,
        normalizedX: Double,
        normalizedY: Double,
        normalizedW: Double,
        normalizedH: Double
    ) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.titleHint = titleHint
        self.displayIndex = displayIndex
        self.normalizedX = normalizedX
        self.normalizedY = normalizedY
        self.normalizedW = normalizedW
        self.normalizedH = normalizedH
    }
}

public struct WorkspaceSnapshot: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let iconSymbol: String
    public let createdAt: Date
    public let displayCount: Int
    public let slots: [WorkspaceWindowSlot]

    public init(
        id: UUID = UUID(),
        name: String,
        iconSymbol: String = "macwindow.on.rectangle",
        createdAt: Date = Date(),
        displayCount: Int = 1,
        slots: [WorkspaceWindowSlot]
    ) {
        self.id = id
        self.name = name
        self.iconSymbol = iconSymbol
        self.createdAt = createdAt
        self.displayCount = displayCount
        self.slots = slots
    }
}

public struct WorkspaceRestoreResult: Sendable, Equatable {
    public let restoredCount: Int
    public let skippedCount: Int
    public let trusted: Bool

    public init(restoredCount: Int, skippedCount: Int, trusted: Bool) {
        self.restoredCount = restoredCount
        self.skippedCount = skippedCount
        self.trusted = trusted
    }
}

public struct AppWindowRule: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let bundleID: String
    public let appName: String
    public var preset: String
    public var displayIndex: Int
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        bundleID: String,
        appName: String,
        preset: String,
        displayIndex: Int = 0,
        enabled: Bool = true
    ) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.preset = preset
        self.displayIndex = displayIndex
        self.enabled = enabled
    }
}

// MARK: - WindowBroker

/// 플래그십 #9 윈도우 스튜디오 저수준 AXUIElement 브로커.
/// - 20+종 레이아웃 + 커스텀 Gap + 모니터 이동 + 화면 가장자리 Window Stashing
/// - 멀티모니터 워크스페이스 스냅샷 저장/복원 + 앱별 자동 배치 규칙 (100% 무-SIP)
public final class WindowBroker: @unchecked Sendable {
    public static let shared = WindowBroker()

    private let lock = NSLock()
    private var _windowGapPx: Double = 8.0
    private var stashedRecords: [Int32: StashedWindowRecord] = [:]
    private var preSnapFrames: [Int32: CGRect] = [:]
    private var workspaces: [WorkspaceSnapshot] = []
    private var appRules: [AppWindowRule] = []
    private var launchObserver: NSObjectProtocol?

    public var onPersistGap: (@Sendable (Double) -> Void)?
    public var onPersistWorkspaces: (@Sendable (String) -> Void)?
    public var onPersistAppRules: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        stopAppRuleObserver()
    }

    // MARK: - 22 Layout Preset Catalog

    public static let layoutCatalog: [WindowLayoutPresetSpec] = [
        // Halves (4)
        WindowLayoutPresetSpec(id: "left", category: .halves, titleKo: "왼쪽 1/2", titleEn: "Left Half", shortcutHint: "⌃⌥←", normalizedRect: CGRect(x: 0, y: 0, width: 0.5, height: 1)),
        WindowLayoutPresetSpec(id: "right", category: .halves, titleKo: "오른쪽 1/2", titleEn: "Right Half", shortcutHint: "⌃⌥→", normalizedRect: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)),
        WindowLayoutPresetSpec(id: "top", category: .halves, titleKo: "상단 1/2", titleEn: "Top Half", shortcutHint: "⌃⌥↑", normalizedRect: CGRect(x: 0, y: 0, width: 1, height: 0.5)),
        WindowLayoutPresetSpec(id: "bottom", category: .halves, titleKo: "하단 1/2", titleEn: "Bottom Half", shortcutHint: "⌃⌥↓", normalizedRect: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)),
        // Quarters (4)
        WindowLayoutPresetSpec(id: "top_left", category: .quarters, titleKo: "좌상단 1/4", titleEn: "Top Left", shortcutHint: "⌃⌥U", normalizedRect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)),
        WindowLayoutPresetSpec(id: "top_right", category: .quarters, titleKo: "우상단 1/4", titleEn: "Top Right", shortcutHint: "⌃⌥I", normalizedRect: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)),
        WindowLayoutPresetSpec(id: "bottom_left", category: .quarters, titleKo: "좌하단 1/4", titleEn: "Bottom Left", shortcutHint: "⌃⌥J", normalizedRect: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)),
        WindowLayoutPresetSpec(id: "bottom_right", category: .quarters, titleKo: "우하단 1/4", titleEn: "Bottom Right", shortcutHint: "⌃⌥K", normalizedRect: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)),
        // Thirds & Two-Thirds (5)
        WindowLayoutPresetSpec(id: "left_third", category: .thirds, titleKo: "좌측 1/3", titleEn: "First Third", shortcutHint: "⌃⌥D", normalizedRect: CGRect(x: 0, y: 0, width: 1.0/3.0, height: 1)),
        WindowLayoutPresetSpec(id: "center_third", category: .thirds, titleKo: "중앙 1/3", titleEn: "Center Third", shortcutHint: "⌃⌥F", normalizedRect: CGRect(x: 1.0/3.0, y: 0, width: 1.0/3.0, height: 1)),
        WindowLayoutPresetSpec(id: "right_third", category: .thirds, titleKo: "우측 1/3", titleEn: "Last Third", shortcutHint: "⌃⌥G", normalizedRect: CGRect(x: 2.0/3.0, y: 0, width: 1.0/3.0, height: 1)),
        WindowLayoutPresetSpec(id: "left_two_thirds", category: .thirds, titleKo: "좌측 2/3", titleEn: "First Two Thirds", shortcutHint: "⌃⌥E", normalizedRect: CGRect(x: 0, y: 0, width: 2.0/3.0, height: 1)),
        WindowLayoutPresetSpec(id: "right_two_thirds", category: .thirds, titleKo: "우측 2/3", titleEn: "Last Two Thirds", shortcutHint: "⌃⌥T", normalizedRect: CGRect(x: 1.0/3.0, y: 0, width: 2.0/3.0, height: 1)),
        // Sixths (6)
        WindowLayoutPresetSpec(id: "sixth_1", category: .sixths, titleKo: "6분할 좌상", titleEn: "Top Left Sixth", shortcutHint: "⌃⇧1", normalizedRect: CGRect(x: 0, y: 0, width: 1.0/3.0, height: 0.5)),
        WindowLayoutPresetSpec(id: "sixth_2", category: .sixths, titleKo: "6분할 중상", titleEn: "Top Center Sixth", shortcutHint: "⌃⇧2", normalizedRect: CGRect(x: 1.0/3.0, y: 0, width: 1.0/3.0, height: 0.5)),
        WindowLayoutPresetSpec(id: "sixth_3", category: .sixths, titleKo: "6분할 우상", titleEn: "Top Right Sixth", shortcutHint: "⌃⇧3", normalizedRect: CGRect(x: 2.0/3.0, y: 0, width: 1.0/3.0, height: 0.5)),
        WindowLayoutPresetSpec(id: "sixth_4", category: .sixths, titleKo: "6분할 좌하", titleEn: "Bottom Left Sixth", shortcutHint: "⌃⇧4", normalizedRect: CGRect(x: 0, y: 0.5, width: 1.0/3.0, height: 0.5)),
        WindowLayoutPresetSpec(id: "sixth_5", category: .sixths, titleKo: "6분할 중하", titleEn: "Bottom Center Sixth", shortcutHint: "⌃⇧5", normalizedRect: CGRect(x: 1.0/3.0, y: 0.5, width: 1.0/3.0, height: 0.5)),
        WindowLayoutPresetSpec(id: "sixth_6", category: .sixths, titleKo: "6분할 우하", titleEn: "Bottom Right Sixth", shortcutHint: "⌃⇧6", normalizedRect: CGRect(x: 2.0/3.0, y: 0.5, width: 1.0/3.0, height: 0.5)),
        // Focus & Maximize (3)
        WindowLayoutPresetSpec(id: "center", category: .focus, titleKo: "중앙 집중", titleEn: "Center Focus", shortcutHint: "⌃⌥C", normalizedRect: CGRect(x: 0.14, y: 0.11, width: 0.72, height: 0.78)),
        WindowLayoutPresetSpec(id: "almost_maximize", category: .focus, titleKo: "여백 최대화", titleEn: "Almost Maximize", shortcutHint: "⌃⌥A", normalizedRect: CGRect(x: 0.05, y: 0.05, width: 0.90, height: 0.90)),
        WindowLayoutPresetSpec(id: "maximize", category: .focus, titleKo: "최대화", titleEn: "Maximize", shortcutHint: "⌃⌥↩", normalizedRect: CGRect(x: 0, y: 0, width: 1, height: 1))
    ]

    public static func presetSpec(for id: String) -> WindowLayoutPresetSpec? {
        layoutCatalog.first { $0.id == id }
    }

    // MARK: - Gap Setting

    public var windowGapPx: Double {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _windowGapPx
        }
        set {
            let clamped = max(0, min(36, newValue))
            lock.lock()
            _windowGapPx = clamped
            let persist = onPersistGap
            lock.unlock()
            persist?(clamped)
        }
    }

    // MARK: - Core AX Queries & Actions (Backward Compatible)

    public func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func listWindows() -> [WindowEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var entries: [WindowEntry] = []
        for dict in infoList {
            let layer = dict[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 0 else { continue }
            guard let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width >= 80, bounds.height >= 60 else {
                continue
            }
            let pid = dict[kCGWindowOwnerPID as String] as? Int32 ?? 0
            let appName = dict[kCGWindowOwnerName as String] as? String ?? ""
            let title = dict[kCGWindowName as String] as? String ?? ""
            let wid = dict[kCGWindowNumber as String] as? Int ?? 0
            guard !appName.isEmpty else { continue }

            entries.append(WindowEntry(
                windowID: wid,
                pid: pid,
                appName: appName,
                title: title,
                x: bounds.origin.x,
                y: bounds.origin.y,
                width: bounds.size.width,
                height: bounds.size.height
            ))
        }
        return entries
    }

    @discardableResult
    public func focusApp(pid: Int32) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        return app.activate(options: [])
    }

    @discardableResult
    public func raiseWindow(pid: Int32, windowTitle: String? = nil) -> Bool {
        let activated = focusApp(pid: pid)
        guard AXIsProcessTrusted() else { return activated }
        guard let win = resolveAXWindow(pid: pid, matchingTitle: windowTitle) else { return activated }
        // 최소화되어 있으면 복원
        var minRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minRef) == .success,
           let isMin = minRef as? Bool, isMin {
            _ = AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        _ = AXUIElementPerformAction(win, kAXRaiseAction as CFString)
        return true
    }

    @discardableResult
    public func minimizeWindow(pid: Int32, windowTitle: String? = nil) -> Bool {
        guard AXIsProcessTrusted(), let win = resolveAXWindow(pid: pid, matchingTitle: windowTitle) else {
            return false
        }
        return AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success
    }

    @discardableResult
    public func closeWindow(pid: Int32, windowTitle: String? = nil) -> Bool {
        guard AXIsProcessTrusted(), let win = resolveAXWindow(pid: pid, matchingTitle: windowTitle) else {
            return false
        }
        var closeBtnRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win, kAXCloseButtonAttribute as CFString, &closeBtnRef) == .success,
              let btn = closeBtnRef else {
            return false
        }
        return AXUIElementPerformAction(btn as! AXUIElement, kAXPressAction as CFString) == .success
    }

    /// 22종 레이아웃 프리셋 + 커스텀 Gap 적용 즉시 스냅 (스냅 전 원본 크기 자동 백업 -> 언스냅/복원 지원).
    @discardableResult
    public func snapWindow(
        pid: Int32,
        preset: String,
        gapOverride: CGFloat? = nil,
        displayIndex: Int? = nil
    ) -> Bool {
        guard AXIsProcessTrusted(),
              let windowElement = resolveAXWindow(pid: pid, matchingTitle: nil) else {
            return false
        }
        let screens = NSScreen.screens
        let targetScreen: NSScreen?
        if let displayIndex, displayIndex >= 0, displayIndex < screens.count {
            targetScreen = screens[displayIndex]
        } else {
            targetScreen = screenContainingWindow(windowElement) ?? NSScreen.main ?? screens.first
        }
        guard let screen = targetScreen else { return false }

        // 최초 스냅 전 원본 크기를 보존해 언스냅(드래그 복원 / ⌃⌥⌫) 시 원래 크기로 되돌린다.
        if let cur = readAXFrame(of: windowElement) {
            lock.lock()
            if preSnapFrames[pid] == nil {
                preSnapFrames[pid] = cur
            }
            lock.unlock()
        }

        let axVisible = axVisibleFrame(for: screen)
        let gap = gapOverride ?? CGFloat(windowGapPx)
        let rect = targetRect(for: preset, visibleBounds: axVisible, gap: gap)
        return applyAXFrame(rect, to: windowElement)
    }

    /// 현재 전면/특정 PID 창의 AX 프레임을 읽기 전용으로 조회한다(드래그-투-에지 감지용).
    public func readFocusedWindowFrame(pid: Int32) -> CGRect? {
        guard AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil) else {
            return nil
        }
        return readAXFrame(of: win)
    }

    /// 스냅 이전의 원본 크기로 창을 복원한다 (`⌃⌥⌫` 또는 언스냅).
    @discardableResult
    public func restorePreSnapFrame(pid: Int32) -> Bool {
        lock.lock()
        let saved = preSnapFrames.removeValue(forKey: pid)
        lock.unlock()
        guard let saved, AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil) else {
            return false
        }
        return applyAXFrame(saved, to: win)
    }

    /// 스냅되어 있던 창을 사용자가 다시 타이틀바로 드래그하기 시작할 때 원래 크기로 자연스럽게 언스냅한다.
    @discardableResult
    public func unsnapWindowOnDragIfNeeded(pid: Int32, cursorAX: CGPoint) -> Bool {
        lock.lock()
        guard let saved = preSnapFrames[pid] else {
            lock.unlock()
            return false
        }
        lock.unlock()
        guard AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil),
              let cur = readAXFrame(of: win) else {
            return false
        }
        // 이미 원래 크기와 거의 같으면 불필요한 리사이즈 생략
        if abs(cur.width - saved.width) < 12 && abs(cur.height - saved.height) < 12 {
            lock.lock()
            preSnapFrames.removeValue(forKey: pid)
            lock.unlock()
            return false
        }
        lock.lock()
        preSnapFrames.removeValue(forKey: pid)
        lock.unlock()
        let restoredX = (cursorAX.x - saved.width * 0.5).rounded()
        let restoredRect = CGRect(x: restoredX, y: cur.origin.y, width: saved.width, height: saved.height)
        return applyAXFrame(restoredRect, to: win)
    }

    // MARK: - Next / Previous Monitor Move (Ratio-Preserving)

    @discardableResult
    public func moveWindowToMonitor(pid: Int32, direction: MonitorDirection) -> Bool {
        let screens = NSScreen.screens
        guard screens.count > 1, AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil),
              let currentRect = readAXFrame(of: win) else {
            return false
        }
        let currentIndex = screens.firstIndex { s in
            axVisibleFrame(for: s).intersects(currentRect)
        } ?? 0
        let delta = direction == .next ? 1 : -1
        let targetIndex = (currentIndex + delta + screens.count) % screens.count
        let srcVisible = axVisibleFrame(for: screens[currentIndex])
        let dstVisible = axVisibleFrame(for: screens[targetIndex])
        let projected = Self.projectRect(currentRect, fromScreen: srcVisible, toScreen: dstVisible)
        return applyAXFrame(projected, to: win)
    }

    /// 모니터 간 창 비율 유지 좌표 투영(순수 테스트 가능).
    public static func projectRect(_ rect: CGRect, fromScreen: CGRect, toScreen: CGRect) -> CGRect {
        guard fromScreen.width > 1, fromScreen.height > 1 else {
            return CGRect(x: toScreen.minX, y: toScreen.minY, width: min(rect.width, toScreen.width), height: min(rect.height, toScreen.height))
        }
        let rx = max(0, min(1, (rect.minX - fromScreen.minX) / fromScreen.width))
        let ry = max(0, min(1, (rect.minY - fromScreen.minY) / fromScreen.height))
        let rw = max(0.15, min(1.0, rect.width / fromScreen.width))
        let rh = max(0.15, min(1.0, rect.height / fromScreen.height))

        let newW = (toScreen.width * rw).rounded()
        let newH = (toScreen.height * rh).rounded()
        let newX = min(toScreen.maxX - newW, max(toScreen.minX, toScreen.minX + (toScreen.width * rx).rounded()))
        let newY = min(toScreen.maxY - newH, max(toScreen.minY, toScreen.minY + (toScreen.height * ry).rounded()))
        return CGRect(x: newX, y: newY, width: newW, height: newH)
    }

    // MARK: - Window Stashing (Screen Edge Hide / Reveal)

    public func stashedWindowsSnapshot() -> [StashedWindowRecord] {
        lock.lock()
        defer { lock.unlock() }
        return Array(stashedRecords.values).sorted { $0.appName < $1.appName }
    }

    @discardableResult
    public func stashWindow(pid: Int32, edge: WindowStashEdge, peekWidth: CGFloat = 28) -> StashedWindowRecord? {
        guard AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil),
              let currentRect = readAXFrame(of: win),
              let screen = screenContainingWindow(win) ?? NSScreen.main ?? NSScreen.screens.first else {
            return nil
        }
        let visible = axVisibleFrame(for: screen)
        let stashedFrame = Self.stashedRect(original: currentRect, visibleBounds: visible, edge: edge, peekWidth: peekWidth)
        guard applyAXFrame(stashedFrame, to: win) else { return nil }

        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
        let title = readAXTitle(of: win) ?? ""
        let record = StashedWindowRecord(
            windowID: Int(pid),
            pid: pid,
            appName: appName,
            title: title,
            edge: edge,
            originalRect: currentRect,
            peekWidth: Double(peekWidth)
        )
        lock.lock()
        stashedRecords[pid] = record
        lock.unlock()
        return record
    }

    @discardableResult
    public func unstashWindow(pid: Int32) -> Bool {
        lock.lock()
        let record = stashedRecords.removeValue(forKey: pid)
        lock.unlock()
        guard let record, AXIsProcessTrusted(),
              let win = resolveAXWindow(pid: pid, matchingTitle: nil) else {
            return false
        }
        let ok = applyAXFrame(record.originalRect, to: win)
        _ = focusApp(pid: pid)
        return ok
    }

    public func unstashAll() {
        lock.lock()
        let allPIDs = Array(stashedRecords.keys)
        lock.unlock()
        for pid in allPIDs {
            _ = unstashWindow(pid: pid)
        }
    }

    /// 화면 가장자리 스태시 목표 프레임 계산(순수 테스트 가능).
    public static func stashedRect(
        original: CGRect,
        visibleBounds: CGRect,
        edge: WindowStashEdge,
        peekWidth: CGFloat = 28
    ) -> CGRect {
        let clampedPeek = max(12, min(80, peekWidth))
        let targetX: CGFloat
        switch edge {
        case .left:
            targetX = visibleBounds.minX - original.width + clampedPeek
        case .right:
            targetX = visibleBounds.maxX - clampedPeek
        }
        let clampedY = max(visibleBounds.minY, min(visibleBounds.maxY - min(original.height, visibleBounds.height), original.minY))
        return CGRect(x: targetX.rounded(), y: clampedY.rounded(), width: original.width, height: original.height)
    }

    // MARK: - Multi-Monitor Workspace Snapshots

    public func workspacesSnapshot() -> [WorkspaceSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return workspaces
    }

    @discardableResult
    public func captureCurrentWorkspace(name: String, iconSymbol: String = "macwindow.on.rectangle") -> WorkspaceSnapshot {
        let screens = NSScreen.screens
        let axScreens = screens.map { axVisibleFrame(for: $0) }
        let entries = listWindows()
        let myPID = ProcessInfo.processInfo.processIdentifier

        var slots: [WorkspaceWindowSlot] = []
        for entry in entries where entry.pid != myPID {
            guard let app = NSRunningApplication(processIdentifier: entry.pid),
                  let bundleID = app.bundleIdentifier, !bundleID.isEmpty else {
                continue
            }
            let rect = CGRect(x: entry.x, y: entry.y, width: entry.width, height: entry.height)
            let dIdx = axScreens.firstIndex { $0.intersects(rect) } ?? 0
            let vis = axScreens.indices.contains(dIdx)
                ? axScreens[dIdx]
                : CGRect(x: 0, y: 25, width: 1440, height: 875)
            let nx = max(0, min(1, (rect.minX - vis.minX) / max(1, vis.width)))
            let ny = max(0, min(1, (rect.minY - vis.minY) / max(1, vis.height)))
            let nw = max(0.1, min(1, rect.width / max(1, vis.width)))
            let nh = max(0.1, min(1, rect.height / max(1, vis.height)))

            slots.append(WorkspaceWindowSlot(
                bundleID: bundleID,
                appName: entry.appName,
                titleHint: entry.title,
                displayIndex: dIdx,
                normalizedX: nx,
                normalizedY: ny,
                normalizedW: nw,
                normalizedH: nh
            ))
        }

        let snap = WorkspaceSnapshot(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workspace" : name,
            iconSymbol: iconSymbol,
            displayCount: max(1, screens.count),
            slots: slots
        )
        saveWorkspace(snap)
        return snap
    }

    public func saveWorkspace(_ snapshot: WorkspaceSnapshot) {
        lock.lock()
        workspaces.removeAll { $0.id == snapshot.id }
        workspaces.insert(snapshot, at: 0)
        let copy = workspaces
        let persist = onPersistWorkspaces
        lock.unlock()
        persist?(Self.encodeWorkspacesJSON(copy))
    }

    public func deleteWorkspace(id: UUID) {
        lock.lock()
        workspaces.removeAll { $0.id == id }
        let copy = workspaces
        let persist = onPersistWorkspaces
        lock.unlock()
        persist?(Self.encodeWorkspacesJSON(copy))
    }

    public func restoreWorkspace(_ snapshot: WorkspaceSnapshot) -> WorkspaceRestoreResult {
        guard AXIsProcessTrusted() else {
            return WorkspaceRestoreResult(restoredCount: 0, skippedCount: snapshot.slots.count, trusted: false)
        }
        let screens = NSScreen.screens
        var restored = 0
        var skipped = 0

        for slot in snapshot.slots {
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: slot.bundleID).first
            guard let running = app else {
                skipped += 1
                continue
            }
            guard let win = resolveAXWindow(pid: running.processIdentifier, matchingTitle: slot.titleHint.isEmpty ? nil : slot.titleHint) else {
                skipped += 1
                continue
            }
            let targetScreen = screens.indices.contains(slot.displayIndex) ? screens[slot.displayIndex] : (NSScreen.main ?? screens.first)
            guard let screen = targetScreen else {
                skipped += 1
                continue
            }
            let vis = axVisibleFrame(for: screen)
            let frame = CGRect(
                x: (vis.minX + vis.width * slot.normalizedX).rounded(),
                y: (vis.minY + vis.height * slot.normalizedY).rounded(),
                width: (vis.width * slot.normalizedW).rounded(),
                height: (vis.height * slot.normalizedH).rounded()
            )
            if applyAXFrame(frame, to: win) {
                restored += 1
            } else {
                skipped += 1
            }
        }
        return WorkspaceRestoreResult(restoredCount: restored, skippedCount: skipped, trusted: true)
    }

    public static func encodeWorkspacesJSON(_ list: [WorkspaceSnapshot]) -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(list),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    public static func decodeWorkspacesJSON(_ json: String) -> [WorkspaceSnapshot] {
        guard let data = json.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([WorkspaceSnapshot].self, from: data)) ?? []
    }

    public func loadWorkspacesJSON(_ json: String) {
        let decoded = Self.decodeWorkspacesJSON(json)
        lock.lock()
        workspaces = decoded
        lock.unlock()
    }

    // MARK: - Per-App Auto-Placement Rules

    public func appRulesSnapshot() -> [AppWindowRule] {
        lock.lock()
        defer { lock.unlock() }
        return appRules
    }

    public func upsertAppRule(_ rule: AppWindowRule) {
        lock.lock()
        if let idx = appRules.firstIndex(where: { $0.id == rule.id || $0.bundleID == rule.bundleID }) {
            appRules[idx] = rule
        } else {
            appRules.insert(rule, at: 0)
        }
        let copy = appRules
        let persist = onPersistAppRules
        lock.unlock()
        persist?(Self.encodeAppRulesJSON(copy))
    }

    public func deleteAppRule(id: UUID) {
        lock.lock()
        appRules.removeAll { $0.id == id }
        let copy = appRules
        let persist = onPersistAppRules
        lock.unlock()
        persist?(Self.encodeAppRulesJSON(copy))
    }

    public func startAppRuleObserver() {
        lock.lock()
        guard launchObserver == nil else {
            lock.unlock()
            return
        }
        lock.unlock()

        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier else {
                return
            }
            self.lock.lock()
            let matching = self.appRules.first { $0.enabled && $0.bundleID == bundleID }
            self.lock.unlock()
            guard let rule = matching else { return }

            // 앱 초기 창 생성 대기 후 배치 적용
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                _ = self?.snapWindow(pid: app.processIdentifier, preset: rule.preset, displayIndex: rule.displayIndex)
            }
        }

        lock.lock()
        launchObserver = token
        lock.unlock()
    }

    public func stopAppRuleObserver() {
        lock.lock()
        let token = launchObserver
        launchObserver = nil
        lock.unlock()
        if let token {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    public static func encodeAppRulesJSON(_ rules: [AppWindowRule]) -> String {
        guard let data = try? JSONEncoder().encode(rules),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    public static func decodeAppRulesJSON(_ json: String) -> [AppWindowRule] {
        guard let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([AppWindowRule].self, from: data)) ?? []
    }

    public func loadAppRulesJSON(_ json: String) {
        let decoded = Self.decodeAppRulesJSON(json)
        lock.lock()
        appRules = decoded
        lock.unlock()
    }

    // MARK: - Target Rect Calculator (22 Presets + Custom Gap)

    /// 커스텀 Gap을 정확히 반영한 AX 타겟 프레임 계산(순수 테스트 가능).
    public func targetRect(for preset: String, visibleBounds: CGRect, gap: CGFloat = 0) -> CGRect {
        let g = max(0, min(36, gap))
        let inner = CGRect(
            x: visibleBounds.minX + g,
            y: visibleBounds.minY + g,
            width: max(80, visibleBounds.width - g * 2),
            height: max(60, visibleBounds.height - g * 2)
        )
        let halfW = (inner.width - g) / 2.0
        let halfH = (inner.height - g) / 2.0
        let thirdW = (inner.width - g * 2.0) / 3.0

        switch preset {
        case "left":
            return CGRect(x: inner.minX, y: inner.minY, width: halfW, height: inner.height)
        case "right":
            return CGRect(x: inner.minX + halfW + g, y: inner.minY, width: halfW, height: inner.height)
        case "top":
            return CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: halfH)
        case "bottom":
            return CGRect(x: inner.minX, y: inner.minY + halfH + g, width: inner.width, height: halfH)
        case "top_left":
            return CGRect(x: inner.minX, y: inner.minY, width: halfW, height: halfH)
        case "top_right":
            return CGRect(x: inner.minX + halfW + g, y: inner.minY, width: halfW, height: halfH)
        case "bottom_left":
            return CGRect(x: inner.minX, y: inner.minY + halfH + g, width: halfW, height: halfH)
        case "bottom_right":
            return CGRect(x: inner.minX + halfW + g, y: inner.minY + halfH + g, width: halfW, height: halfH)
        case "left_third":
            return CGRect(x: inner.minX, y: inner.minY, width: thirdW, height: inner.height)
        case "center_third":
            return CGRect(x: inner.minX + thirdW + g, y: inner.minY, width: thirdW, height: inner.height)
        case "right_third":
            return CGRect(x: inner.minX + (thirdW + g) * 2, y: inner.minY, width: thirdW, height: inner.height)
        case "left_two_thirds":
            return CGRect(x: inner.minX, y: inner.minY, width: thirdW * 2 + g, height: inner.height)
        case "right_two_thirds":
            return CGRect(x: inner.minX + thirdW + g, y: inner.minY, width: thirdW * 2 + g, height: inner.height)
        case "sixth_1":
            return CGRect(x: inner.minX, y: inner.minY, width: thirdW, height: halfH)
        case "sixth_2":
            return CGRect(x: inner.minX + thirdW + g, y: inner.minY, width: thirdW, height: halfH)
        case "sixth_3":
            return CGRect(x: inner.minX + (thirdW + g) * 2, y: inner.minY, width: thirdW, height: halfH)
        case "sixth_4":
            return CGRect(x: inner.minX, y: inner.minY + halfH + g, width: thirdW, height: halfH)
        case "sixth_5":
            return CGRect(x: inner.minX + thirdW + g, y: inner.minY + halfH + g, width: thirdW, height: halfH)
        case "sixth_6":
            return CGRect(x: inner.minX + (thirdW + g) * 2, y: inner.minY + halfH + g, width: thirdW, height: halfH)
        case "center":
            let cw = inner.width * 0.72
            let ch = inner.height * 0.78
            return CGRect(x: inner.minX + (inner.width - cw) / 2, y: inner.minY + (inner.height - ch) / 2, width: cw, height: ch)
        case "almost_maximize":
            let cw = inner.width * 0.90
            let ch = inner.height * 0.90
            return CGRect(x: inner.minX + (inner.width - cw) / 2, y: inner.minY + (inner.height - ch) / 2, width: cw, height: ch)
        default: // maximize
            return inner
        }
    }

    // MARK: - Legacy Bridge Router (Backward Compatible)

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "window.access_status":
            return [
                "trusted": isAccessibilityTrusted(),
                "bundle_path": Bundle.main.bundlePath
            ]
        case "window.list":
            let items = listWindows()
            return [
                "trusted": isAccessibilityTrusted(),
                "windows": items.map { $0.toDictionary() },
                "count": items.count
            ]
        case "window.focus":
            guard let pidStr = arguments["pid"], let pid = Int32(pidStr) else {
                return ["ok": false, "error": "missing_pid"]
            }
            return ["ok": focusApp(pid: pid), "pid": Int(pid)]
        case "window.snap":
            let pid: Int32
            if let pidStr = arguments["pid"], let parsed = Int32(pidStr) {
                pid = parsed
            } else if let front = NSWorkspace.shared.frontmostApplication {
                pid = front.processIdentifier
            } else {
                return ["ok": false, "error": "no_target_window"]
            }
            let preset = arguments["preset"] ?? "maximize"
            let ok = snapWindow(pid: pid, preset: preset)
            return [
                "ok": ok,
                "trusted": isAccessibilityTrusted(),
                "pid": Int(pid),
                "preset": preset
            ]
        case "window.move_monitor":
            let pid = arguments["pid"].flatMap(Int32.init) ?? NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            let dir: MonitorDirection = (arguments["direction"] == "previous") ? .previous : .next
            return ["ok": moveWindowToMonitor(pid: pid, direction: dir)]
        case "window.stash":
            let pid = arguments["pid"].flatMap(Int32.init) ?? NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            let edge: WindowStashEdge = (arguments["edge"] == "left") ? .left : .right
            let rec = stashWindow(pid: pid, edge: edge)
            return ["ok": rec != nil, "stashed_count": stashedWindowsSnapshot().count]
        case "window.unstash":
            let pid = arguments["pid"].flatMap(Int32.init) ?? 0
            return ["ok": unstashWindow(pid: pid)]
        default:
            return ["error": "unknown_window_command", "command": command]
        }
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        let count = workspaces.count + appRules.count + stashedRecords.count
        lock.unlock()
        return UInt64(32_768 + count * 512)
    }

    public func teardown() {
        stopAppRuleObserver()
        lock.lock()
        stashedRecords.removeAll()
        lock.unlock()
    }

    // MARK: - AX Helpers

    private func resolveAXWindow(pid: Int32, matchingTitle: String?) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(pid)
        if let matchingTitle, !matchingTitle.isEmpty {
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let list = windowsRef as? [AXUIElement] {
                if let exact = list.first(where: { readAXTitle(of: $0) == matchingTitle }) {
                    return exact
                }
                if let partial = list.first(where: { (readAXTitle(of: $0) ?? "").localizedCaseInsensitiveContains(matchingTitle) }) {
                    return partial
                }
            }
        }
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
           let ref = focusedRef {
            return (ref as! AXUIElement)
        }
        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let list = windowsRef as? [AXUIElement] {
            return list.first
        }
        return nil
    }

    private func readAXTitle(of window: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }

    private func readAXFrame(of window: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let pVal = posRef, let sVal = sizeRef else {
            return nil
        }
        var pos = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(pVal as! AXValue, .cgPoint, &pos),
              AXValueGetValue(sVal as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: pos, size: size)
    }

    @discardableResult
    private func applyAXFrame(_ rect: CGRect, to window: AXUIElement) -> Bool {
        var pos = rect.origin
        var size = rect.size
        guard let posVal = AXValueCreate(.cgPoint, &pos),
              let sizeVal = AXValueCreate(.cgSize, &size) else {
            return false
        }
        let r1 = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal)
        let r2 = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal)
        return r1 == .success || r2 == .success
    }

    private func screenContainingWindow(_ window: AXUIElement) -> NSScreen? {
        guard let frame = readAXFrame(of: window) else { return nil }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { axVisibleFrame(for: $0).contains(center) }
    }

    /// AppKit 화면 좌표를 AX 좌상단 원점 좌표계로 변환한다.
    public func axVisibleFrame(for screen: NSScreen) -> CGRect {
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let visible = screen.visibleFrame
        let axTopY = primaryMaxY - visible.maxY
        return CGRect(x: visible.origin.x, y: axTopY, width: visible.width, height: visible.height)
    }
}
