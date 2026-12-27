import ModivCore
import SwiftUI

/// Charon / iStat Menus / Sip / Raycast 수준의 상용 네이티브 SwiftUI 시각화 프리머티브 9종.
/// 100% 보더리스, SF Symbols 전용, 라이트·다크 고대비 시맨틱 토큰 사용.
enum ModivVisualPrimitives {
    static func toneColor(_ raw: String?) -> Color {
        switch raw {
        case "success": return M.ok
        case "warning": return M.warn
        case "danger": return M.danger
        case "purple": return Color(nsColor: .systemPurple)
        case "teal": return Color(nsColor: .systemTeal)
        case "pink": return Color(nsColor: .systemPink)
        case "neutral": return M.sub
        default: return M.accent
        }
    }

    static func contrastInk(for hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = Int(cleaned, radix: 16) else { return .white }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return lum > 0.62 ? Color(red: 0.06, green: 0.09, blue: 0.14) : .white
    }
}

/// 1. 원형 래디얼 게이지 링 (Apple Watch / iStat / Charon 스타일)
struct ModivGaugeRingView: View {
    let node: UINode
    var compact: Bool = false

    var body: some View {
        let pct = min(100.0, max(0.0, node.numericValue ?? 0.0))
        let tint = ModivVisualPrimitives.toneColor(node.tone)
        let ringSide: CGFloat = compact ? 58 : 74

        VStack(alignment: .center, spacing: 8) {
            HStack(spacing: 6) {
                if let icon = node.icon, !icon.isEmpty {
                    Glyph(icon, 12)
                        .foregroundStyle(tint)
                        .frame(width: 22, height: 22)
                        .background(tint.opacity(0.14), in: M.shape(7))
                }
                Text(node.label ?? "")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                    .lineLimit(1)
                Spacer(minLength: 2)
            }

            ZStack {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 5
                    let lineW: CGFloat = compact ? 6.5 : 8.0

                    var track = Path()
                    track.addArc(center: center, radius: radius, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
                    ctx.stroke(track, with: .color(Color.primary.opacity(0.09)), style: StrokeStyle(lineWidth: lineW, lineCap: .round))

                    let sweep = max(4.0, 360.0 * (pct / 100.0))
                    var arc = Path()
                    arc.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + sweep), clockwise: false)
                    ctx.stroke(
                        arc,
                        with: .linearGradient(
                            Gradient(colors: [tint.opacity(0.75), tint]),
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: size.width, y: size.height)
                        ),
                        style: StrokeStyle(lineWidth: lineW, lineCap: .round)
                    )
                }
                .frame(width: ringSide, height: ringSide)

                Text(node.value ?? "\(Int(pct.rounded()))%")
                    .font(.system(size: compact ? 13 : 16, weight: .bold).monospacedDigit())
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
            }

            if let sub = node.content, !sub.isEmpty {
                Text(sub)
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                    .lineLimit(1)
            }
        }
        .padding(compact ? 11 : 14)
        .frame(maxWidth: .infinity, minHeight: compact ? 116 : 142, maxHeight: .infinity, alignment: .top)
        .elevatedCard(16)
    }
}

/// 2. 실시간 텔레메트리 스파크라인 에어리어 차트 (Charon / Activity Monitor 스타일)
struct ModivSparklineView: View {
    let node: UINode
    var compact: Bool = false

    var body: some View {
        let samples = (node.values ?? []).isEmpty ? [18, 22, 20, 26, 24] : (node.values ?? [])
        let tint = ModivVisualPrimitives.toneColor(node.tone)
        let peak = max(node.maxValue ?? 100.0, samples.max() ?? 100.0, 1.0)
        let floorVal = node.minValue ?? 0.0

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let icon = node.icon, !icon.isEmpty {
                    Glyph(icon, 13)
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.14), in: M.shape(7))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(node.label ?? "")
                        .font(M.Fonts.label)
                        .fontWeight(.semibold)
                        .foregroundStyle(M.ink)
                        .lineLimit(1)
                    if let sub = node.content, !sub.isEmpty {
                        Text(sub)
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(node.value ?? "")
                    .font(M.Fonts.heading.monospacedDigit())
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }

            Canvas { ctx, size in
                guard samples.count >= 2 else { return }
                let padY: CGFloat = 6
                let h = max(10, size.height - padY * 2)
                let stepX = size.width / CGFloat(samples.count - 1)
                let span = max(0.001, peak - floorVal)

                let pts: [CGPoint] = samples.enumerated().map { idx, val in
                    let norm = min(1.0, max(0.0, (val - floorVal) / span))
                    return CGPoint(x: CGFloat(idx) * stepX, y: padY + h * (1.0 - norm))
                }

                // 부드러운 배경 기준선 2개 (보더리스 미세 참조)
                for frac in [0.33, 0.67] {
                    let y = padY + h * frac
                    var grid = Path()
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(grid, with: .color(Color.primary.opacity(0.05)), lineWidth: 1)
                }

                var line = Path()
                line.move(to: pts[0])
                for i in 1..<pts.count {
                    let prev = pts[i - 1]
                    let cur = pts[i]
                    let midX = (prev.x + cur.x) / 2
                    line.addCurve(to: cur, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: cur.y))
                }

                var area = line
                area.addLine(to: CGPoint(x: pts.last!.x, y: size.height))
                area.addLine(to: CGPoint(x: pts[0].x, y: size.height))
                area.closeSubpath()

                ctx.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.28), tint.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )

                ctx.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                if let last = pts.last {
                    let dotRect = CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)
                    ctx.fill(Path(ellipseIn: dotRect), with: .color(tint))
                }
            }
            .frame(height: compact ? 58 : 74)
        }
        .padding(compact ? 12 : 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .elevatedCard(16)
    }
}

/// 3. 다중 구간 스택 바 (CharonMemory RAM 구성 / macOS 저장 공간 구성)
struct ModivSplitBarView: View {
    let node: UINode
    var compact: Bool = false

    var body: some View {
        let segs = node.segments ?? []
        let total = max(0.001, segs.reduce(0.0) { $0 + max(0.0, $1.numericValue) })

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let icon = node.icon, !icon.isEmpty {
                    Glyph(icon, 13).foregroundStyle(M.accent)
                }
                Text(node.label ?? "")
                    .font(M.Fonts.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.ink)
                Spacer()
                if let val = node.value, !val.isEmpty {
                    Text(val)
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.sub)
                }
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(segs) { seg in
                        let frac = max(0.0, seg.numericValue) / total
                        let col = seg.colorHex.flatMap(M.hexColor) ?? ModivVisualPrimitives.toneColor(seg.tone)
                        if frac > 0.004 {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(col)
                                .frame(width: max(6, (geo.size.width - CGFloat(max(0, segs.count - 1)) * 2) * frac))
                        }
                    }
                }
            }
            .frame(height: 12)
            .clipShape(Capsule())
            .background(M.over, in: Capsule())

            let legendCols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: compact ? 2 : min(max(1, segs.count), 5))
            LazyVGrid(columns: legendCols, alignment: .leading, spacing: 6) {
                ForEach(segs) { seg in
                    let col = seg.colorHex.flatMap(M.hexColor) ?? ModivVisualPrimitives.toneColor(seg.tone)
                    HStack(spacing: 6) {
                        Circle().fill(col).frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(seg.label)
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.sub)
                                .lineLimit(1)
                            if let v = seg.value, !v.isEmpty {
                                Text(v)
                                    .font(M.Fonts.small.monospacedDigit())
                                    .fontWeight(.semibold)
                                    .foregroundStyle(M.ink)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .padding(compact ? 12 : 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .elevatedCard(16)
    }
}

/// 4. 플러그인 내부 네이티브 세그먼트 탭 컨트롤
struct ModivPluginSegmentedView: View {
    let node: UINode
    let onAction: (_ actionID: String, _ payload: [String: JSONValue]) -> Void

    var body: some View {
        let opts = node.options ?? []
        let current = node.value ?? opts.first?.id ?? ""
        let binding = Binding<String>(
            get: { current },
            set: { next in
                guard next != current, let actionID = node.actionId else { return }
                var payload = node.payload ?? [:]
                payload["value"] = .string(next)
                onAction(actionID, payload)
            }
        )
        let ids = opts.map(\.id)
        let map = Dictionary(uniqueKeysWithValues: opts.map { ($0.id, $0.label) })
        return ScrollView(.horizontal, showsIndicators: false) {
            ModivSegmentedControl(items: ids, selection: binding) { id in
                map[id] ?? id
            }
        }
    }
}

/// 5. Apple "이 Mac에 관하여" / Charon 스타일 하드웨어 스펙 키-값 카드 그리드
struct ModivKVGridView: View {
    let node: UINode
    var compact: Bool = false
    let onAction: (_ actionID: String, _ payload: [String: JSONValue]) -> Void

    var body: some View {
        let rows = node.items ?? node.children ?? []
        let cols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: compact ? 1 : 2)
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(rows) { row in
                let tint = ModivVisualPrimitives.toneColor(row.tone)
                let canTap = (row.actionId != nil && !(row.actionId ?? "").isEmpty)
                let cardContent = HStack(spacing: 10) {
                    if let icon = row.icon, !icon.isEmpty {
                        Glyph(icon, 14)
                            .foregroundStyle(tint)
                            .frame(width: 30, height: 30)
                            .background(tint.opacity(0.14), in: M.shape(9))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label ?? "")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                            .lineLimit(1)
                        Text(row.value ?? "-")
                            .font(M.Fonts.body.monospacedDigit())
                            .fontWeight(.semibold)
                            .foregroundStyle(M.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    if canTap {
                        Glyph("doc.on.doc", 11.5).foregroundStyle(M.quiet)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .elevatedCard(14)

                if canTap {
                    Button {
                        if let act = row.actionId, !act.isEmpty {
                            onAction(act, row.payload ?? ["text": .string(row.value ?? "")])
                        }
                    } label: {
                        cardContent
                    }
                    .buttonStyle(.plain)
                } else {
                    cardContent
                }
            }
        }
    }
}

/// 6. 인터랙티브 시각 컬러 팔레트 스트립 (Pika / Sip / Tailwind 스타일)
struct ModivColorStripView: View {
    let node: UINode
    var compact: Bool = false
    let onAction: (_ actionID: String, _ payload: [String: JSONValue]) -> Void

    var body: some View {
        let swatches = node.items ?? node.children ?? []
        let count = compact ? min(max(1, swatches.count), 3) : min(max(1, swatches.count), 5)
        let cols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: count)
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(swatches) { item in
                let hex = item.hex ?? item.colorHex ?? "#2563EB"
                let fill = M.hexColor(hex) ?? M.accent
                let fg = ModivVisualPrimitives.contrastInk(for: hex)
                Button {
                    let act = item.actionId ?? "copy_item"
                    var payload = item.payload ?? [:]
                    if payload["text"] == nil { payload["text"] = .string(hex) }
                    onAction(act, payload)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.label ?? "")
                                .font(M.Fonts.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(fg.opacity(0.85))
                                .lineLimit(1)
                            Spacer()
                            Glyph("doc.on.doc", 10.5).foregroundStyle(fg.opacity(0.75))
                        }
                        Spacer()
                        Text(item.value ?? hex)
                            .font(M.Fonts.mono(12))
                            .fontWeight(.bold)
                            .foregroundStyle(fg)
                            .lineLimit(1)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, minHeight: compact ? 64 : 78, alignment: .leading)
                    .background(fill, in: M.shape(14))
                    .shadow(color: fill.opacity(0.28), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 7. 실시간 그라디언트 캔버스 미리보기 (CSS / SwiftUI Gradient Builder)
struct ModivGradientBoxView: View {
    let node: UINode
    var compact: Bool = false

    var body: some View {
        let hexList = (node.colors ?? []).isEmpty ? ["#2563EB", "#9333EA"] : (node.colors ?? [])
        let stops = hexList.compactMap(M.hexColor)
        let angleDeg = node.numericValue ?? 135.0
        let rad = (angleDeg - 90.0) * .pi / 180.0
        let dx = cos(rad) * 0.5
        let dy = sin(rad) * 0.5
        let start = UnitPoint(x: 0.5 - dx, y: 0.5 - dy)
        let end = UnitPoint(x: 0.5 + dx, y: 0.5 + dy)

        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: stops.isEmpty ? [M.accent, .purple] : stops, startPoint: start, endPoint: end))
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 116 : 168)
                .shadow(color: (stops.first ?? M.accent).opacity(0.26), radius: 12, y: 4)

            HStack(spacing: 8) {
                Text(node.label ?? "\(Int(angleDeg))°")
                    .font(M.Fonts.small.monospacedDigit())
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.32), in: Capsule())

                if let sub = node.content, !sub.isEmpty {
                    Text(sub)
                        .font(M.Fonts.caption)
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.24), in: Capsule())
                }
                Spacer()
            }
            .padding(12)
        }
    }
}

/// 8. 실시간 그림자 엘리베이션 라이브 미리보기 (Shadow Lab)
struct ModivShadowBoxView: View {
    let node: UINode
    var compact: Bool = false

    var body: some View {
        let blur = CGFloat(node.numericValue ?? 24)
        let yOff = CGFloat(node.minValue ?? 8)
        let opacity = min(0.65, max(0.04, (node.maxValue ?? 18) / 100.0))

        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(M.over)
                .frame(maxWidth: .infinity, minHeight: compact ? 130 : 164)

            VStack(spacing: 6) {
                Text(node.label ?? "Live Elevation")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)
                Text(node.content ?? "Y \(Int(yOff))px · Blur \(Int(blur))px · \(Int(opacity * 100))%")
                    .font(M.Fonts.caption.monospacedDigit())
                    .foregroundStyle(M.sub)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .background(
                M.shape(16)
                    .fill(M.card)
                    .shadow(color: Color.black.opacity(opacity), radius: blur * 0.5, y: yOff)
            )
        }
    }
}

/// 9. 네이티브 Apple SF Symbols 시각 아이콘 타일 그리드
struct ModivSymbolGridView: View {
    let node: UINode
    var compact: Bool = false
    let onAction: (_ actionID: String, _ payload: [String: JSONValue]) -> Void

    var body: some View {
        let tiles = node.items ?? node.children ?? []
        let cols = [GridItem(.adaptive(minimum: compact ? 88 : 112), spacing: 10)]
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(tiles) { tile in
                    let sym = tile.icon ?? tile.label ?? "star"
                    Button {
                        let act = tile.actionId ?? "copy_item"
                        var payload = tile.payload ?? [:]
                        if payload["text"] == nil { payload["text"] = .string(sym) }
                        onAction(act, payload)
                    } label: {
                        VStack(spacing: 8) {
                            Glyph(sym, 22)
                                .foregroundStyle(M.accent)
                                .frame(height: 28)
                            Text(tile.label ?? sym)
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .elevatedCard(14)
                    }
                    .buttonStyle(.plain)
                    .help(sym)
                }
            }
            .padding(.vertical, 2)
        }
    }
}
