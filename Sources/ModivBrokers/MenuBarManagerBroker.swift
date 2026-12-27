import AppKit
import CoreGraphics
import Foundation

// MARK: - Data Models

public enum MenuBarItemSection: String, Codable, Sendable, CaseIterable, Identifiable {
    case visible
    case hidden
    case alwaysHidden

    public var id: String { rawValue }
}

public struct NotchGeometrySnapshot: Sendable, Equatable {
    public let hasNotch: Bool
    public let screenWidth: CGFloat
    public let screenHeight: CGFloat
    public let menuBarHeight: CGFloat
    public let notchWidth: CGFloat
    public let notchFrame: CGRect
    public let leftSafeWidth: CGFloat
    public let rightSafeWidth: CGFloat
    public let displayName: String

    public init(
        hasNotch: Bool,
        screenWidth: CGFloat,
        screenHeight: CGFloat,
        menuBarHeight: CGFloat,
        notchWidth: CGFloat,
        notchFrame: CGRect,
        leftSafeWidth: CGFloat,
        rightSafeWidth: CGFloat,
        displayName: String
    ) {
        self.hasNotch = hasNotch
        self.screenWidth = screenWidth
        self.screenHeight = screenHeight
        self.menuBarHeight = menuBarHeight
        self.notchWidth = notchWidth
        self.notchFrame = notchFrame
        self.leftSafeWidth = leftSafeWidth
        self.rightSafeWidth = rightSafeWidth
        self.displayName = displayName
    }
}

public struct MenuBarIconEntry: Identifiable, Sendable, Equatable {
    public let id: Int
    public let ownerPID: Int32
    public let ownerName: String
    public let bundleID: String
    public let title: String
    public let x: CGFloat
    public let width: CGFloat
    public let height: CGFloat
    public let isHiddenBehindNotch: Bool
    public let section: MenuBarItemSection

    public init(
        id: Int,
        ownerPID: Int32,
        ownerName: String,
        bundleID: String,
        title: String,
        x: CGFloat,
        width: CGFloat,
        height: CGFloat,
        isHiddenBehindNotch: Bool,
        section: MenuBarItemSection
    ) {
        self.id = id
        self.ownerPID = ownerPID
        self.ownerName = ownerName
        self.bundleID = bundleID
        self.title = title
        self.x = x
        self.width = width
        self.height = height
        self.isHiddenBehindNotch = isHiddenBehindNotch
        self.section = section
    }
}

public struct MenuBarOverflowConfig: Codable, Sendable, Equatable {
    public var separatorEnabled: Bool
    public var isCollapsed: Bool
    public var showSecondaryIceBar: Bool
    public var autoCollapseSeconds: Int
    public var sectionOverrides: [String: MenuBarItemSection]

    public init(
        separatorEnabled: Bool = false,
        isCollapsed: Bool = false,
        showSecondaryIceBar: Bool = true,
        autoCollapseSeconds: Int = 10,
        sectionOverrides: [String: MenuBarItemSection] = [:]
    ) {
        self.separatorEnabled = separatorEnabled
        self.isCollapsed = isCollapsed
        self.showSecondaryIceBar = showSecondaryIceBar
        self.autoCollapseSeconds = autoCollapseSeconds
        self.sectionOverrides = sectionOverrides
    }
}

public struct MenuBarAnalysisSnapshot: Sendable, Equatable {
    public let geometry: NotchGeometrySnapshot
    public let items: [MenuBarIconEntry]
    public let occupiedRightWidth: CGFloat
    public let overflowCount: Int
    public let config: MenuBarOverflowConfig

    public var rightOccupancyPercent: Double {
        guard geometry.rightSafeWidth > 1 else { return 0 }
        return min(150.0, Double(occupiedRightWidth / geometry.rightSafeWidth) * 100.0)
    }

    public init(
        geometry: NotchGeometrySnapshot,
        items: [MenuBarIconEntry],
        occupiedRightWidth: CGFloat,
        overflowCount: Int,
        config: MenuBarOverflowConfig
    ) {
        self.geometry = geometry
        self.items = items
        self.occupiedRightWidth = occupiedRightWidth
        self.overflowCount = overflowCount
        self.config = config
    }
}

// MARK: - MenuBarManagerBroker

/// 플래그십 #5 메뉴바 오버플로·노치 폭 실측·Ice 접이식 구분선 브로커.
/// - `NSScreen.auxiliaryTopRightArea` 기반 노치 물리 폭 정밀 계측
/// - `CGWindowListCopyWindowInfo` 레이어 25 메뉴바 아이콘 분석 및 노치 뒤 가려짐 진단
/// - `NSStatusItem` 가변 길이 구분선(Separator) 제어로 서드파티 아이콘 접기/펼치기 지원
public final class MenuBarManagerBroker: @unchecked Sendable {
    public static let shared = MenuBarManagerBroker()

    private let lock = NSLock()
    private var config = MenuBarOverflowConfig()

    // AppKit NSStatusItem (메인 스레드 전용 관리)
    private var toggleStatusItem: NSStatusItem?
    private var collapsibleBarrierItem: NSStatusItem?
    private var autoCollapseWorkItem: DispatchWorkItem?

    public var onConfigChanged: (@Sendable (MenuBarOverflowConfig) -> Void)?
    public var onPersistConfig: (@Sendable (String) -> Void)?
    public var onToggleIceBarRequested: (@Sendable (Bool) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    // MARK: - Config Persistence (Vault-Only JSON)

    public func currentConfig() -> MenuBarOverflowConfig {
        lock.lock()
        defer { lock.unlock() }
        return config
    }

    public func exportConfigJSON() -> String {
        lock.lock()
        let copy = config
        lock.unlock()
        guard let data = try? JSONEncoder().encode(copy),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    public func importConfigJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(MenuBarOverflowConfig.self, from: data) else {
            return
        }
        lock.lock()
        config = decoded
        lock.unlock()
        reconcileStatusItems()
    }

    public func updateConfig(_ mutate: (inout MenuBarOverflowConfig) -> Void) {
        lock.lock()
        mutate(&config)
        let copy = config
        let persist = onPersistConfig
        let cb = onConfigChanged
        lock.unlock()

        reconcileStatusItems()
        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            persist?(json)
        }
        DispatchQueue.main.async { cb?(copy) }
    }

    public func setSection(_ section: MenuBarItemSection, for bundleKey: String) {
        updateConfig { cfg in
            cfg.sectionOverrides[bundleKey] = section
        }
    }

    // MARK: - Notch Geometry Measurement

    public func measureNotchGeometry(for screen: NSScreen? = nil) -> NotchGeometrySnapshot {
        let target = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let s = target else {
            return NotchGeometrySnapshot(
                hasNotch: false,
                screenWidth: 1440,
                screenHeight: 900,
                menuBarHeight: 28,
                notchWidth: 188,
                notchFrame: CGRect(x: 626, y: 872, width: 188, height: 28),
                leftSafeWidth: 626,
                rightSafeWidth: 626,
                displayName: "Display"
            )
        }
        return Self.computeGeometry(
            frame: s.frame,
            visibleFrame: s.visibleFrame,
            auxTopLeft: s.auxiliaryTopLeftArea,
            auxTopRight: s.auxiliaryTopRightArea,
            displayName: s.localizedName
        )
    }

    /// 순수 지오메트리 계산 함수(단위 테스트 가능).
    public static func computeGeometry(
        frame: CGRect,
        visibleFrame: CGRect,
        auxTopLeft: CGRect?,
        auxTopRight: CGRect?,
        displayName: String = "Built-in"
    ) -> NotchGeometrySnapshot {
        let leftW = auxTopLeft?.width ?? 0
        let rightW = auxTopRight?.width ?? 0
        let hasNotch = leftW > 0 && rightW > 0
        let barHeight = max(24, (auxTopRight?.height ?? (frame.maxY - visibleFrame.maxY)))

        if hasNotch {
            let notchW = max(120, frame.width - leftW - rightW)
            let notchX = frame.minX + leftW
            let notchY = frame.maxY - barHeight
            return NotchGeometrySnapshot(
                hasNotch: true,
                screenWidth: frame.width,
                screenHeight: frame.height,
                menuBarHeight: barHeight,
                notchWidth: notchW,
                notchFrame: CGRect(x: notchX, y: notchY, width: notchW, height: barHeight),
                leftSafeWidth: leftW,
                rightSafeWidth: rightW,
                displayName: displayName
            )
        } else {
            // 비노치 외장 모니터: 상단 중앙 가상 Dynamic Island 필 앵커 자동 생성
            let virtualPillW: CGFloat = 196
            let halfSafe = max(0, (frame.width - virtualPillW) / 2.0)
            let pillX = frame.midX - virtualPillW / 2.0
            let pillY = frame.maxY - barHeight
            return NotchGeometrySnapshot(
                hasNotch: false,
                screenWidth: frame.width,
                screenHeight: frame.height,
                menuBarHeight: barHeight,
                notchWidth: virtualPillW,
                notchFrame: CGRect(x: pillX, y: pillY, width: virtualPillW, height: barHeight),
                leftSafeWidth: halfSafe,
                rightSafeWidth: halfSafe,
                displayName: displayName
            )
        }
    }

    // MARK: - Layer 25 Menu Bar Icon Analysis

    public func analyzeMenuBar(for screen: NSScreen? = nil) -> MenuBarAnalysisSnapshot {
        let geo = measureNotchGeometry(for: screen)
        let cfg = currentConfig()

        let options: CGWindowListOption = [.optionOnScreenOnly]
        let rawList = (CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]) ?? []

        var parsed: [MenuBarIconEntry] = []
        let notchRightEdgeX = geo.notchFrame.maxX
        let screenRightX = geo.screenWidth

        for dict in rawList {
            let layer = dict[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 25 else { continue }
            guard let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width >= 10, bounds.width <= 340,
                  bounds.height >= 14, bounds.height <= 48 else {
                continue
            }

            let wid = dict[kCGWindowNumber as String] as? Int ?? 0
            let pid = dict[kCGWindowOwnerPID as String] as? Int32 ?? 0
            let ownerName = (dict[kCGWindowOwnerName as String] as? String) ?? ""
            let title = (dict[kCGWindowName as String] as? String) ?? ""
            guard !ownerName.isEmpty else { continue }

            // 좌측 앱 메뉴(x < leftSafeWidth) 제외하고 우측 상태 아이콘 영역만 수집
            if bounds.minX < geo.leftSafeWidth * 0.45 && bounds.width > 120 {
                continue
            }

            let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ownerName
            let hiddenByNotch = geo.hasNotch && (bounds.minX < notchRightEdgeX && bounds.maxX > geo.notchFrame.minX)
            let overrideSection = cfg.sectionOverrides[bundleID] ?? cfg.sectionOverrides[ownerName]
            let section: MenuBarItemSection = overrideSection ?? (hiddenByNotch ? .hidden : .visible)

            parsed.append(MenuBarIconEntry(
                id: wid,
                ownerPID: pid,
                ownerName: ownerName,
                bundleID: bundleID,
                title: title,
                x: bounds.minX,
                width: bounds.width,
                height: bounds.height,
                isHiddenBehindNotch: hiddenByNotch,
                section: section
            ))
        }

        // 우측에서 좌측 순 정렬
        parsed.sort { $0.x > $1.x }

        let occupiedRight: CGFloat
        if let leftmostRightIcon = parsed.filter({ $0.x >= geo.notchFrame.minX || !geo.hasNotch }).map(\.x).min() {
            occupiedRight = max(0, screenRightX - leftmostRightIcon)
        } else {
            occupiedRight = parsed.reduce(0) { $0 + $1.width }
        }
        let overflowCount = parsed.filter { $0.isHiddenBehindNotch || $0.section != .visible }.count

        return MenuBarAnalysisSnapshot(
            geometry: geo,
            items: parsed,
            occupiedRightWidth: occupiedRight,
            overflowCount: overflowCount,
            config: cfg
        )
    }

    // MARK: - Collapsible NSStatusItem Separator Control (Ice / Hidden Bar Pattern)

    public func toggleOverflowCollapsed() {
        updateConfig { cfg in
            cfg.isCollapsed.toggle()
        }
        let cfg = currentConfig()
        if !cfg.isCollapsed && cfg.autoCollapseSeconds > 0 {
            scheduleAutoCollapse(after: cfg.autoCollapseSeconds)
        }
    }

    public func setSeparatorEnabled(_ enabled: Bool) {
        updateConfig { cfg in
            cfg.separatorEnabled = enabled
            if !enabled { cfg.isCollapsed = false }
        }
    }

    private func reconcileStatusItems() {
        let cfg = currentConfig()
        let work = { [weak self] in
            guard let self else { return }
            guard cfg.separatorEnabled else {
                self.removeStatusItemsOnMain()
                return
            }
            self.ensureStatusItemsOnMain()
            self.applyCollapsedStateOnMain(collapsed: cfg.isCollapsed)
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func ensureStatusItemsOnMain() {
        if collapsibleBarrierItem == nil {
            let barrier = NSStatusBar.system.statusItem(withLength: 8)
            barrier.autosaveName = "app.ezbuilder.modiv.menubar.barrier"
            if let btn = barrier.button {
                btn.title = ""
                btn.image = nil
                btn.isEnabled = false
            }
            collapsibleBarrierItem = barrier
        }
        if toggleStatusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: 22)
            item.autosaveName = "app.ezbuilder.modiv.menubar.toggle"
            if let btn = item.button {
                btn.target = self
                btn.action = #selector(handleStatusSeparatorClick(_:))
                btn.toolTip = "Modiv Menu Bar Overflow"
            }
            toggleStatusItem = item
        }
    }

    private func applyCollapsedStateOnMain(collapsed: Bool) {
        collapsibleBarrierItem?.length = collapsed ? 10_000 : 6
        if let btn = toggleStatusItem?.button {
            let symbol = collapsed ? "chevron.left.circle.fill" : "chevron.right.circle"
            btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Menu Bar Toggle")
            btn.image?.isTemplate = true
        }
    }

    private func removeStatusItemsOnMain() {
        autoCollapseWorkItem?.cancel()
        autoCollapseWorkItem = nil
        if let item = toggleStatusItem {
            NSStatusBar.system.removeStatusItem(item)
            toggleStatusItem = nil
        }
        if let barrier = collapsibleBarrierItem {
            NSStatusBar.system.removeStatusItem(barrier)
            collapsibleBarrierItem = nil
        }
    }

    @objc private func handleStatusSeparatorClick(_ sender: Any?) {
        toggleOverflowCollapsed()
        let cfg = currentConfig()
        if cfg.showSecondaryIceBar {
            onToggleIceBarRequested?(!cfg.isCollapsed)
        }
    }

    private func scheduleAutoCollapse(after seconds: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.autoCollapseWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let cfg = self.currentConfig()
                if cfg.separatorEnabled && !cfg.isCollapsed {
                    self.updateConfig { $0.isCollapsed = true }
                }
            }
            self.autoCollapseWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(max(3, seconds)), execute: item)
        }
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        let active = config.separatorEnabled
        lock.unlock()
        return active ? 49_152 : 16_384
    }

    public func teardown() {
        if Thread.isMainThread {
            removeStatusItemsOnMain()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.removeStatusItemsOnMain()
            }
        }
    }
}
