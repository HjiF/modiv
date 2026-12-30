import Foundation

/// 대시보드에 자율 배치할 수 있는 10종의 라이브 네이티브 위젯.
public enum DashboardWidgetKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case macPulse
    case powerArc
    case controlPad
    case clipboardPeek
    case storageDonut
    case livePorts
    case audioMini
    case windowSnap
    case meetingFocus
    case studioDock

    public var id: String { rawValue }

    public var iconSymbol: String {
        switch self {
        case .macPulse: return "cpu"
        case .powerArc: return "bolt.circle.fill"
        case .controlPad: return "switch.2"
        case .clipboardPeek: return "doc.on.clipboard"
        case .storageDonut: return "internaldrive"
        case .livePorts: return "network"
        case .audioMini: return "speaker.wave.2.fill"
        case .windowSnap: return "macwindow.on.rectangle"
        case .meetingFocus: return "timer"
        case .studioDock: return "square.grid.2x2.fill"
        }
    }

    public func title(isKo: Bool) -> String {
        title(lang: isKo ? .ko : .en)
    }

    public func title(lang: ResolvedLanguage) -> String {
        switch self {
        case .macPulse:
            switch lang {
            case .ko: return "시스템 펄스"
            case .en: return "Mac Pulse"
            case .ja: return "システムパルス"
            case .zhHans: return "系统脉冲"
            case .zhHant: return "系統脈衝"
            case .es: return "Pulso del Mac"
            case .de: return "System-Puls"
            case .fr: return "Pouls du Mac"
            case .ptBR: return "Pulso do Mac"
            case .it: return "Attività del Mac"
            }
        case .powerArc: return L10n.t("home.power", lang: lang)
        case .controlPad:
            switch lang {
            case .ko: return "제어 센터"
            case .en: return "Controls"
            case .ja: return "コントロール"
            case .zhHans: return "控制中心"
            case .zhHant: return "控制中心"
            case .es: return "Controles"
            case .de: return "Steuerung"
            case .fr: return "Contrôles"
            case .ptBR: return "Controles"
            case .it: return "Controlli"
            }
        case .clipboardPeek: return L10n.t("home.clipboard", lang: lang)
        case .storageDonut: return L10n.t("home.storage", lang: lang)
        case .livePorts: return L10n.t("home.local_ports", lang: lang)
        case .audioMini:
            switch lang {
            case .ko: return "오디오 믹서"
            case .en: return "Audio"
            case .ja: return "オーディオ"
            case .zhHans: return "音频混音"
            case .zhHant: return "音訊混音"
            case .es: return "Audio"
            case .de: return "Audio"
            case .fr: return "Audio"
            case .ptBR: return "Áudio"
            case .it: return "Audio"
            }
        case .windowSnap: return L10n.t("home.window_snap", lang: lang)
        case .meetingFocus: return L10n.t("home.focus", lang: lang)
        case .studioDock:
            switch lang {
            case .ko: return "스튜디오 독"
            case .en: return "Studio Dock"
            case .ja: return "スタジオドック"
            case .zhHans: return "工具坞"
            case .zhHant: return "工具列"
            case .es: return "Dock"
            case .de: return "Studio-Dock"
            case .fr: return "Dock Studio"
            case .ptBR: return "Dock"
            case .it: return "Dock Studio"
            }
        }
    }

    public var allowedSizes: [BentoWidgetSize] {
        switch self {
        case .macPulse: return [.compact, .wide, .large, .strip]
        case .powerArc: return [.compact, .wide, .large]
        case .controlPad: return [.compact, .wide, .large, .strip]
        case .clipboardPeek: return [.compact, .wide, .tall, .large]
        case .storageDonut: return [.compact, .wide, .large]
        case .livePorts: return [.compact, .wide, .tall, .large]
        case .audioMini: return [.compact, .wide, .large]
        case .windowSnap: return [.compact, .wide, .large]
        case .meetingFocus: return [.compact, .wide, .large]
        case .studioDock: return [.wide, .strip]
        }
    }

    public var defaultSize: BentoWidgetSize {
        switch self {
        case .macPulse: return .large
        case .powerArc: return .wide
        case .controlPad: return .wide
        case .clipboardPeek: return .wide
        case .storageDonut: return .compact
        case .livePorts: return .compact
        case .audioMini: return .wide
        case .windowSnap: return .compact
        case .meetingFocus: return .compact
        case .studioDock: return .strip
        }
    }
}

/// 벤토 그리드 셀 단위 크기 프리셋.
public enum BentoWidgetSize: String, Codable, CaseIterable, Sendable, Equatable {
    case compact // 1x1
    case wide    // 2x1
    case tall    // 1x2
    case large   // 2x2
    case strip   // full-width x 1 (4x1)

    public var colSpan: Int {
        switch self {
        case .compact, .tall: return 1
        case .wide, .large: return 2
        case .strip: return 4
        }
    }

    public var rowSpan: Int {
        switch self {
        case .compact, .wide, .strip: return 1
        case .tall, .large: return 2
        }
    }

    public var shortTag: String {
        switch self {
        case .compact: return "1×1"
        case .wide: return "2×1"
        case .tall: return "1×2"
        case .large: return "2×2"
        case .strip: return "4×1"
        }
    }

    public func next(in allowed: [BentoWidgetSize]) -> BentoWidgetSize {
        let pool = allowed.isEmpty ? Self.allCases : allowed
        guard let idx = pool.firstIndex(of: self) else { return pool[0] }
        return pool[(idx + 1) % pool.count]
    }
}

/// 대시보드 위젯 인스턴스 (볼트 KV에 JSON 직렬화).
public struct DashboardWidgetItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: DashboardWidgetKind
    public var size: BentoWidgetSize

    public init(id: String? = nil, kind: DashboardWidgetKind, size: BentoWidgetSize? = nil) {
        self.id = id ?? kind.rawValue
        self.kind = kind
        self.size = size ?? kind.defaultSize
    }
}

/// 대시보드 전체 레이아웃 구성 (Zero-Residue VaultStorage `modiv.host` KV 저장용).
public struct DashboardLayoutConfig: Codable, Equatable, Sendable {
    public var items: [DashboardWidgetItem]
    public var autoFit: Bool

    public init(items: [DashboardWidgetItem], autoFit: Bool = true) {
        self.items = items
        self.autoFit = autoFit
    }

    public static let vaultKVKey = "home.bento_layout_v1"
}

public enum BentoLayoutPreset: String, CaseIterable, Identifiable, Sendable {
    case balanced
    case developer
    case minimal
    case studioAll

    public var id: String { rawValue }

    public func title(isKo: Bool) -> String {
        title(lang: isKo ? .ko : .en)
    }

    public func title(lang: ResolvedLanguage) -> String {
        switch self {
        case .balanced:
            switch lang {
            case .ko: return "균형형"
            case .en: return "Balanced"
            case .ja: return "バランス"
            case .zhHans: return "均衡型"
            case .zhHant: return "均衡型"
            case .es: return "Equilibrado"
            case .de: return "Ausgewogen"
            case .fr: return "Équilibré"
            case .ptBR: return "Equilibrado"
            case .it: return "Bilanciato"
            }
        case .developer:
            switch lang {
            case .ko: return "개발자"
            case .en: return "Developer"
            case .ja: return "開発者"
            case .zhHans: return "开发者"
            case .zhHant: return "開發者"
            case .es: return "Desarrollador"
            case .de: return "Entwickler"
            case .fr: return "Développeur"
            case .ptBR: return "Desenvolvedor"
            case .it: return "Sviluppatore"
            }
        case .minimal:
            switch lang {
            case .ko: return "미니멀"
            case .en: return "Minimal"
            case .ja: return "ミニマル"
            case .zhHans: return "极简"
            case .zhHant: return "極簡"
            case .es: return "Minimalista"
            case .de: return "Minimal"
            case .fr: return "Minimaliste"
            case .ptBR: return "Minimalista"
            case .it: return "Minimalista"
            }
        case .studioAll:
            switch lang {
            case .ko: return "올인원"
            case .en: return "All-in-One"
            case .ja: return "オールインワン"
            case .zhHans: return "全能"
            case .zhHant: return "全能"
            case .es: return "Todo en uno"
            case .de: return "Komplett"
            case .fr: return "Tout-en-un"
            case .ptBR: return "Tudo em um"
            case .it: return "Tutto in uno"
            }
        }
    }

    public var config: DashboardLayoutConfig {
        switch self {
        case .balanced:
            return DashboardLayoutConfig(
                items: [
                    DashboardWidgetItem(kind: .macPulse, size: .large),
                    DashboardWidgetItem(kind: .powerArc, size: .wide),
                    DashboardWidgetItem(kind: .controlPad, size: .wide),
                    DashboardWidgetItem(kind: .clipboardPeek, size: .wide),
                    DashboardWidgetItem(kind: .storageDonut, size: .compact),
                    DashboardWidgetItem(kind: .livePorts, size: .compact),
                    DashboardWidgetItem(kind: .studioDock, size: .strip)
                ],
                autoFit: true
            )
        case .developer:
            return DashboardLayoutConfig(
                items: [
                    DashboardWidgetItem(kind: .macPulse, size: .large),
                    DashboardWidgetItem(kind: .livePorts, size: .large),
                    DashboardWidgetItem(kind: .clipboardPeek, size: .wide),
                    DashboardWidgetItem(kind: .windowSnap, size: .compact),
                    DashboardWidgetItem(kind: .storageDonut, size: .compact),
                    DashboardWidgetItem(kind: .controlPad, size: .strip),
                    DashboardWidgetItem(kind: .studioDock, size: .strip)
                ],
                autoFit: true
            )
        case .minimal:
            return DashboardLayoutConfig(
                items: [
                    DashboardWidgetItem(kind: .macPulse, size: .wide),
                    DashboardWidgetItem(kind: .controlPad, size: .wide),
                    DashboardWidgetItem(kind: .powerArc, size: .compact),
                    DashboardWidgetItem(kind: .storageDonut, size: .compact),
                    DashboardWidgetItem(kind: .clipboardPeek, size: .wide),
                    DashboardWidgetItem(kind: .studioDock, size: .strip)
                ],
                autoFit: true
            )
        case .studioAll:
            return DashboardLayoutConfig(
                items: [
                    DashboardWidgetItem(kind: .macPulse, size: .large),
                    DashboardWidgetItem(kind: .powerArc, size: .wide),
                    DashboardWidgetItem(kind: .controlPad, size: .wide),
                    DashboardWidgetItem(kind: .clipboardPeek, size: .wide),
                    DashboardWidgetItem(kind: .livePorts, size: .wide),
                    DashboardWidgetItem(kind: .storageDonut, size: .compact),
                    DashboardWidgetItem(kind: .windowSnap, size: .compact),
                    DashboardWidgetItem(kind: .audioMini, size: .wide),
                    DashboardWidgetItem(kind: .meetingFocus, size: .wide),
                    DashboardWidgetItem(kind: .studioDock, size: .wide)
                ],
                autoFit: true
            )
        }
    }
}

/// 2D 벤토 그리드 셀 배치 결과.
public struct BentoCellPlacement: Equatable, Sendable {
    public let itemID: String
    public let col: Int
    public let row: Int
    public let colSpan: Int
    public let rowSpan: Int
    public let isCompactStrip: Bool

    public init(itemID: String, col: Int, row: Int, colSpan: Int, rowSpan: Int, isCompactStrip: Bool = false) {
        self.itemID = itemID
        self.col = col
        self.row = row
        self.colSpan = colSpan
        self.rowSpan = rowSpan
        self.isCompactStrip = isCompactStrip
    }
}

/// 2D 빈패킹 + 반응형 컬럼 클램핑 + 자동 빈칸 확장(Auto-Fit) 엔진.
public enum BentoPlacementEngine {
    public static func columnCount(forWidth width: CGFloat) -> Int {
        if width >= 900 { return 4 }
        if width >= 640 { return 3 }
        if width >= 430 { return 2 }
        return 1
    }

    public static func pack(
        items: [DashboardWidgetItem],
        columns: Int,
        autoFit: Bool = true
    ) -> (placements: [BentoCellPlacement], totalRows: Int) {
        let cols = max(1, columns)
        var grid: [[Bool]] = []
        var placements: [BentoCellPlacement] = []
        placements.reserveCapacity(items.count)

        func ensureRows(_ count: Int) {
            while grid.count < count {
                grid.append(Array(repeating: false, count: cols))
            }
        }

        func canPlace(col: Int, row: Int, w: Int, h: Int) -> Bool {
            guard col >= 0, col + w <= cols else { return false }
            ensureRows(row + h)
            for r in row..<(row + h) {
                for c in col..<(col + w) {
                    if grid[r][c] { return false }
                }
            }
            return true
        }

        func mark(col: Int, row: Int, w: Int, h: Int, value: Bool) {
            ensureRows(row + h)
            for r in row..<(row + h) {
                for c in col..<(col + w) {
                    grid[r][c] = value
                }
            }
        }

        for item in items {
            let w = min(cols, max(1, item.size.colSpan))
            let h = (cols == 1 && item.kind == .studioDock) ? 1 : max(1, item.size.rowSpan)
            var placed = false
            var r = 0
            while !placed {
                ensureRows(r + h)
                for c in 0...(cols - w) {
                    if canPlace(col: c, row: r, w: w, h: h) {
                        mark(col: c, row: r, w: w, h: h, value: true)
                        placements.append(BentoCellPlacement(
                            itemID: item.id,
                            col: c,
                            row: r,
                            colSpan: w,
                            rowSpan: h,
                            isCompactStrip: item.kind == .studioDock && item.size == .strip
                        ))
                        placed = true
                        break
                    }
                }
                if !placed { r += 1 }
            }
        }

        var maxRow = 0
        for p in placements {
            maxRow = max(maxRow, p.row + p.rowSpan)
        }

        // 자동 빈칸 확장(Auto-Fit): 행 우측의 남는 빈 셀 및 내부 포켓을 인접 카드가 자동 확장해 직사각형 정렬 유지
        if autoFit && cols > 1 {
            // 1차: 우측 빈 셀로 수평 자동 확장
            for i in placements.indices {
                var p = placements[i]
                while p.col + p.colSpan < cols {
                    let nextCol = p.col + p.colSpan
                    var colFree = true
                    for r in p.row..<(p.row + p.rowSpan) {
                        if grid[r][nextCol] {
                            colFree = false
                            break
                        }
                    }
                    guard colFree else { break }
                    for r in p.row..<(p.row + p.rowSpan) {
                        grid[r][nextCol] = true
                    }
                    p = BentoCellPlacement(
                        itemID: p.itemID,
                        col: p.col,
                        row: p.row,
                        colSpan: p.colSpan + 1,
                        rowSpan: p.rowSpan,
                        isCompactStrip: p.isCompactStrip
                    )
                }
                placements[i] = p
            }

            // 2차: 스트립(독)이 아닌 일반 카드 아래에 maxRow 이내의 빈 포켓이 있으면 수직 자동 확장
            for i in placements.indices {
                var p = placements[i]
                if p.isCompactStrip { continue }
                while p.row + p.rowSpan < maxRow {
                    let nextRow = p.row + p.rowSpan
                    var rowFree = true
                    for c in p.col..<(p.col + p.colSpan) {
                        if grid[nextRow][c] {
                            rowFree = false
                            break
                        }
                    }
                    guard rowFree else { break }
                    for c in p.col..<(p.col + p.colSpan) {
                        grid[nextRow][c] = true
                    }
                    p = BentoCellPlacement(
                        itemID: p.itemID,
                        col: p.col,
                        row: p.row,
                        colSpan: p.colSpan,
                        rowSpan: p.rowSpan + 1,
                        isCompactStrip: false
                    )
                }
                placements[i] = p
            }
        }

        return (placements, maxRow)
    }

    /// 드래그 거리(dx, dy)와 방향 감도를 반영해 가장 직관적인 허용 크기 프리셋으로 즉시 스냅.
    public static func snappedSize(
        from current: BentoWidgetSize,
        dx: CGFloat,
        dy: CGFloat,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        columns: Int,
        allowed: [BentoWidgetSize]
    ) -> BentoWidgetSize {
        let pool = allowed.isEmpty ? BentoWidgetSize.allCases : allowed
        let cols = max(1, columns)
        let baseCols = min(cols, current.colSpan)
        let baseRows = current.rowSpan

        let colStep = min(38.0, max(24.0, cellWidth * 0.16))
        let rowStep = min(32.0, max(22.0, cellHeight * 0.22))

        let wantGrowX = dx >= colStep
        let wantShrinkX = dx <= -colStep
        let wantGrowY = dy >= rowStep
        let wantShrinkY = dy <= -rowStep

        guard wantGrowX || wantShrinkX || wantGrowY || wantShrinkY else {
            return current
        }

        let extraCols: Int
        if wantGrowX {
            extraCols = 1 + Int(floor((dx - colStep) / max(72.0, cellWidth * 0.65)))
        } else if wantShrinkX {
            extraCols = -(1 + Int(floor((-dx - colStep) / max(72.0, cellWidth * 0.65))))
        } else {
            extraCols = 0
        }

        let extraRows: Int = wantGrowY ? 1 : (wantShrinkY ? -1 : 0)
        let targetCols = max(1, min(cols, baseCols + extraCols))
        let targetRows = max(1, min(2, baseRows + extraRows))

        let hasWider = pool.contains { min(cols, $0.colSpan) > baseCols }
        let hasNarrower = pool.contains { min(cols, $0.colSpan) < baseCols }
        let hasTaller = pool.contains { $0.rowSpan > baseRows }
        let hasShorter = pool.contains { $0.rowSpan < baseRows }

        var best = current
        var bestScore = Int.max
        for cand in pool {
            let cCols = min(cols, cand.colSpan)
            let cRows = cand.rowSpan
            var score = abs(cCols - targetCols) * 3 + abs(cRows - targetRows) * 3

            if wantGrowX && hasWider && cCols <= baseCols { score += 20 }
            if wantShrinkX && hasNarrower && cCols >= baseCols { score += 20 }
            if wantGrowY && hasTaller && cRows <= baseRows { score += 20 }
            if wantShrinkY && hasShorter && cRows >= baseRows { score += 20 }
            if !wantGrowX && !wantShrinkX && cCols != baseCols { score += 4 }
            if !wantGrowY && !wantShrinkY && cRows != baseRows { score += 4 }

            if score < bestScore {
                bestScore = score
                best = cand
            }
        }
        return best
    }
}
