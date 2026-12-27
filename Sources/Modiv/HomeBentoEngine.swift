import AppKit
import ModivCore
import SwiftUI

// MARK: - Native AppKit Corner Resize Grip (Zero SwiftUI Gesture / ScrollView / Draggable Conflict)

/// macOS AppKit `mouseDown`/`mouseDragged`/`mouseUp`로 직접 이벤트를 점유하는 코너 리사이즈 핸들.
/// 상위 `.draggable`이나 `ScrollView`가 드래그를 가로채지 못하며, 전역 스크린 좌표로 흔들림 없이 추적한다.
final class BentoResizeGripNSView: NSView {
    var itemID: String = ""
    var onDragChanged: ((CGFloat, CGFloat) -> Void)?
    var onDragEnded: ((CGFloat, CGFloat) -> Void)?
    var onTapCycle: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    private var dragStartScreen: NSPoint?
    private var didMoveThreshold = false
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        discardCursorRects()
        if #available(macOS 15.0, *) {
            addCursorRect(bounds, cursor: NSCursor.frameResize(position: .bottomRight, directions: .all))
        } else {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        if dragStartScreen == nil {
            onHoverChanged?(false)
        }
    }

    private func screenPoint(for event: NSEvent) -> NSPoint {
        if let win = window {
            return win.convertPoint(toScreen: event.locationInWindow)
        }
        return event.locationInWindow
    }

    override func mouseDown(with event: NSEvent) {
        dragStartScreen = screenPoint(for: event)
        didMoveThreshold = false
        onHoverChanged?(true)
        onDragChanged?(0, 0)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartScreen else { return }
        let cur = screenPoint(for: event)
        let dx = cur.x - start.x
        let dy = start.y - cur.y
        if hypot(dx, dy) >= 5.0 {
            didMoveThreshold = true
        }
        onDragChanged?(dx, dy)
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStartScreen else { return }
        let cur = screenPoint(for: event)
        let dx = cur.x - start.x
        let dy = start.y - cur.y
        dragStartScreen = nil
        onHoverChanged?(false)
        if !didMoveThreshold && hypot(dx, dy) < 5.0 {
            onDragEnded?(0, 0)
            onTapCycle?()
        } else {
            onDragEnded?(dx, dy)
        }
    }
}

struct BentoResizeGripOverlay: NSViewRepresentable {
    let itemID: String
    var onDragChanged: (CGFloat, CGFloat) -> Void
    var onDragEnded: (CGFloat, CGFloat) -> Void
    var onTapCycle: () -> Void
    var onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> BentoResizeGripNSView {
        let view = BentoResizeGripNSView(frame: .zero)
        view.setAccessibilityIdentifier("bento.resize.\(itemID)")
        applyCallbacks(to: view)
        return view
    }

    func updateNSView(_ nsView: BentoResizeGripNSView, context: Context) {
        nsView.setAccessibilityIdentifier("bento.resize.\(itemID)")
        applyCallbacks(to: nsView)
    }

    private func applyCallbacks(to view: BentoResizeGripNSView) {
        view.itemID = itemID
        view.onDragChanged = onDragChanged
        view.onDragEnded = onDragEnded
        view.onTapCycle = onTapCycle
        view.onHoverChanged = onHoverChanged
    }
}

/// AppKit `mouseDown`/`mouseUp` 직접 처리 클릭 오버레이.
/// `ScrollView`·`.draggable`·비활성 창 첫 클릭(`acceptsFirstMouse`)에서도 100% 누락 없이 클릭을 실행한다.
final class BentoNativeTapNSView: NSView {
    var controlID: String = ""
    var onClick: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onPressedChanged: ((Bool) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var isTrackingPress = false

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        discardCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        if !isTrackingPress {
            onHoverChanged?(false)
        }
    }

    override func mouseDown(with event: NSEvent) {
        isTrackingPress = true
        onPressedChanged?(true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isTrackingPress else { return }
        let pt = convert(event.locationInWindow, from: nil)
        onPressedChanged?(bounds.insetBy(dx: -10, dy: -10).contains(pt))
    }

    override func mouseUp(with event: NSEvent) {
        let wasTracking = isTrackingPress
        isTrackingPress = false
        onPressedChanged?(false)
        guard wasTracking else { return }
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.insetBy(dx: -10, dy: -10).contains(pt) {
            onClick?()
        }
    }
}

struct BentoNativeTapOverlay: NSViewRepresentable {
    let controlID: String
    var onClick: () -> Void
    var onHoverChanged: (Bool) -> Void
    var onPressedChanged: (Bool) -> Void

    func makeNSView(context: Context) -> BentoNativeTapNSView {
        let view = BentoNativeTapNSView(frame: .zero)
        view.setAccessibilityIdentifier(controlID)
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: BentoNativeTapNSView, context: Context) {
        nsView.setAccessibilityIdentifier(controlID)
        apply(to: nsView)
    }

    private func apply(to view: BentoNativeTapNSView) {
        view.controlID = controlID
        view.onClick = onClick
        view.onHoverChanged = onHoverChanged
        view.onPressedChanged = onPressedChanged
    }
}

/// AppKit 네이티브 클릭 응답을 사용하는 무손실 버튼 래퍼 (편집 완료·크기 칩·숨기기 버튼용).
struct BentoDirectButton<Label: View>: View {
    let id: String
    let action: () -> Void
    @ViewBuilder let label: (_ hovered: Bool, _ pressed: Bool) -> Label

    @State private var hovered = false
    @State private var pressed = false

    var body: some View {
        label(hovered, pressed)
            .scaleEffect(pressed ? 0.965 : 1.0)
            .animation(.easeOut(duration: 0.10), value: pressed)
            .overlay(
                BentoNativeTapOverlay(
                    controlID: id,
                    onClick: action,
                    onHoverChanged: { hovered = $0 },
                    onPressedChanged: { pressed = $0 }
                )
            )
    }
}

// MARK: - SwiftUI Layout Keys for 2D Bento Grid

struct BentoItemLayoutKey: LayoutValueKey {
    static let defaultValue: DashboardWidgetItem = DashboardWidgetItem(kind: .macPulse)
}

extension View {
    func bentoItem(_ item: DashboardWidgetItem) -> some View {
        layoutValue(key: BentoItemLayoutKey.self, value: item)
    }
}

/// 60fps 네이티브 SwiftUI 2D 벤토 레이아웃 — 반응형 컬럼 자동 조절 + 2D 빈패킹 + 자동 빈칸 확장(Auto-Fit) + 1px 정수 좌표 정렬.
struct BentoGridLayout: Layout {
    static let defaultSpacing: CGFloat = 12
    static let defaultRowUnitHeight: CGFloat = 122
    static let defaultCompactStripHeight: CGFloat = 56

    var spacing: CGFloat = BentoGridLayout.defaultSpacing
    var rowUnitHeight: CGFloat = BentoGridLayout.defaultRowUnitHeight
    var compactStripHeight: CGFloat = BentoGridLayout.defaultCompactStripHeight
    var autoFit: Bool = true

    static func exactTileHeight(
        for item: DashboardWidgetItem,
        spanRows: Int,
        rowUnitHeight: CGFloat = defaultRowUnitHeight,
        compactStripHeight: CGFloat = defaultCompactStripHeight,
        spacing: CGFloat = defaultSpacing
    ) -> CGFloat {
        if item.kind == .studioDock && item.size == .strip {
            return compactStripHeight
        }
        return CGFloat(spanRows) * rowUnitHeight + CGFloat(max(0, spanRows - 1)) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = max(300, (proposal.width ?? 960).rounded())
        let items = subviews.map { $0[BentoItemLayoutKey.self] }
        let cols = BentoPlacementEngine.columnCount(forWidth: width)
        let (placements, totalRows) = BentoPlacementEngine.pack(items: items, columns: cols, autoFit: autoFit)
        let rowHeights = computeRowHeights(placements: placements, totalRows: totalRows)
        let totalH = rowHeights.reduce(0, +) + CGFloat(max(0, rowHeights.count - 1)) * spacing
        return CGSize(width: width, height: max(rowUnitHeight, totalH))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = max(300, bounds.width)
        let items = subviews.map { $0[BentoItemLayoutKey.self] }
        let cols = BentoPlacementEngine.columnCount(forWidth: width)
        let (placements, totalRows) = BentoPlacementEngine.pack(items: items, columns: cols, autoFit: autoFit)
        let rowHeights = computeRowHeights(placements: placements, totalRows: totalRows)

        // 정수 픽셀 경계 테이블 생성: 2x1 우측 경계와 1x1+1x1 우측 경계가 0.0px 정확히 일치
        let totalSpacingW = CGFloat(max(0, cols - 1)) * spacing
        let usableW = max(1, width - totalSpacingW)
        var colEdges = [CGFloat](repeating: 0, count: cols + 1)
        for c in 0...cols {
            colEdges[c] = (usableW * CGFloat(c) / CGFloat(cols)).rounded()
        }

        var rowOffsets: [CGFloat] = []
        var curY = bounds.minY.rounded()
        for h in rowHeights {
            rowOffsets.append(curY)
            curY += h + spacing
        }

        let byID = Dictionary(uniqueKeysWithValues: placements.map { ($0.itemID, $0) })
        for view in subviews {
            let item = view[BentoItemLayoutKey.self]
            guard let p = byID[item.id] else { continue }
            let startCol = min(max(0, p.col), max(0, cols - 1))
            let endCol = min(cols, startCol + max(1, p.colSpan))
            let x = bounds.minX.rounded() + colEdges[startCol] + CGFloat(startCol) * spacing
            let rightEdge = bounds.minX.rounded() + colEdges[endCol] + CGFloat(max(0, endCol - 1)) * spacing
            let w = max(1, rightEdge - x)
            let y = rowOffsets[min(p.row, max(0, rowOffsets.count - 1))]
            let h: CGFloat = (p.row..<min(rowHeights.count, p.row + p.rowSpan)).reduce(0) { acc, r in
                acc + rowHeights[r]
            } + CGFloat(max(0, p.rowSpan - 1)) * spacing

            view.place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: w, height: h)
            )
        }
    }

    private func computeRowHeights(placements: [BentoCellPlacement], totalRows: Int) -> [CGFloat] {
        guard totalRows > 0 else { return [] }
        var heights = Array(repeating: rowUnitHeight, count: totalRows)
        for r in 0..<totalRows {
            let rowItems = placements.filter { $0.row <= r && r < ($0.row + $0.rowSpan) }
            if !rowItems.isEmpty && rowItems.allSatisfy({ $0.isCompactStrip }) {
                heights[r] = compactStripHeight
            }
        }
        return heights
    }
}

// MARK: - Persistent Zero-Residue Bento Store

/// Zero-Residue VaultStorage(`modiv.host`)에 대시보드 자율 배치·크기·자동맞춤 상태를 영속 저장하는 스토어.
@MainActor
final class HomeBentoStore: ObservableObject {
    @Published var items: [DashboardWidgetItem]
    @Published var autoFit: Bool
    @Published var isEditing: Bool = false

    /// E2E 검증 시 실창 내 버튼 및 카드의 SwiftUI 글로벌 프레임(window top-left 기준)을 추적한다.
    var buttonFramesInWindowTopLeft: [String: CGRect] = [:]
    var tileFramesInWindowTopLeft: [String: CGRect] = [:]

    private weak var vault: VaultStorage?
    private var loadedFromVault = false

    init() {
        let def = BentoLayoutPreset.balanced.config
        self.items = def.items
        self.autoFit = def.autoFit
    }

    func bind(vault: VaultStorage) {
        self.vault = vault
        guard !loadedFromVault else { return }
        loadedFromVault = true
        if let raw = try? vault.getKV(pluginID: "modiv.host", key: DashboardLayoutConfig.vaultKVKey),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(DashboardLayoutConfig.self, from: data),
           !decoded.items.isEmpty {
            self.items = decoded.items
            self.autoFit = decoded.autoFit
        }
    }

    func persist() {
        guard let vault else { return }
        let config = DashboardLayoutConfig(items: items, autoFit: autoFit)
        if let data = try? JSONEncoder().encode(config),
           let json = String(data: data, encoding: .utf8) {
            try? vault.setKV(pluginID: "modiv.host", key: DashboardLayoutConfig.vaultKVKey, value: json)
        }
    }

    func move(fromID: String, toID: String) {
        guard fromID != toID,
              let fromIdx = items.firstIndex(where: { $0.id == fromID }),
              let toIdx = items.firstIndex(where: { $0.id == toID }) else { return }
        let item = items.remove(at: fromIdx)
        items.insert(item, at: toIdx)
        persist()
    }

    func moveByOffset(id: String, delta: Int) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let target = max(0, min(items.count - 1, idx + delta))
        guard target != idx else { return }
        let item = items.remove(at: idx)
        items.insert(item, at: target)
        persist()
    }

    func cycleSize(id: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].size = items[idx].size.next(in: items[idx].kind.allowedSizes)
        persist()
    }

    func setSize(id: String, size: BentoWidgetSize) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[idx].size != size else { return }
        items[idx].size = size
        persist()
    }

    func contains(_ kind: DashboardWidgetKind) -> Bool {
        items.contains { $0.kind == kind }
    }

    func toggleWidget(_ kind: DashboardWidgetKind) {
        if let idx = items.firstIndex(where: { $0.kind == kind }) {
            guard items.count > 1 else { return }
            items.remove(at: idx)
        } else {
            let newItem = DashboardWidgetItem(kind: kind)
            if let dockIdx = items.firstIndex(where: { $0.kind == .studioDock }) {
                items.insert(newItem, at: dockIdx)
            } else {
                items.append(newItem)
            }
        }
        persist()
    }

    func removeWidget(id: String) {
        guard items.count > 1 else { return }
        items.removeAll { $0.id == id }
        persist()
    }

    func applyPreset(_ preset: BentoLayoutPreset) {
        let cfg = preset.config
        items = cfg.items
        autoFit = cfg.autoFit
        persist()
    }

    func setAutoFit(_ enabled: Bool) {
        autoFit = enabled
        persist()
    }

    func resetDefault() {
        applyPreset(.balanced)
    }

    /// 현재 화면 폭 기준 각 위젯이 실제 차지하는 (colSpan, rowSpan) 조회.
    func effectiveSpans(forWidth width: CGFloat) -> [String: (cols: Int, rows: Int)] {
        let cols = BentoPlacementEngine.columnCount(forWidth: width)
        let (placements, _) = BentoPlacementEngine.pack(items: items, columns: cols, autoFit: autoFit)
        return Dictionary(uniqueKeysWithValues: placements.map { ($0.itemID, ($0.colSpan, $0.rowSpan)) })
    }
}

extension View {
    func trackBentoButtonFrame(_ id: String, in store: HomeBentoStore) -> some View {
        background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        store.buttonFramesInWindowTopLeft[id] = geo.frame(in: .global)
                    }
                    .onChange(of: geo.frame(in: .global)) { _, newRect in
                        store.buttonFramesInWindowTopLeft[id] = newRect
                    }
            }
        )
    }

    func trackBentoTileFrame(_ id: String, in store: HomeBentoStore) -> some View {
        background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        store.tileFramesInWindowTopLeft[id] = geo.frame(in: .global)
                    }
                    .onChange(of: geo.frame(in: .global)) { _, newRect in
                        store.tileFramesInWindowTopLeft[id] = newRect
                    }
            }
        )
    }
}
