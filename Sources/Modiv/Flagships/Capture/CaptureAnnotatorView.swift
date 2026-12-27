import AppKit
import CoreGraphics
import ModivBrokers
import ModivCore
import SwiftUI

enum AnnotationToolKind: String, CaseIterable, Identifiable {
    case arrow
    case stepNumber
    case highlighter
    case textCallout
    case mosaic
    case blur
    case pixelRuler

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .stepNumber: return "1.circle.fill"
        case .highlighter: return "highlighter"
        case .textCallout: return "text.bubble"
        case .mosaic: return "square.grid.3x3.fill"
        case .blur: return "aqi.medium"
        case .pixelRuler: return "ruler"
        }
    }

    func label(isKo: Bool) -> String {
        switch self {
        case .arrow: return isKo ? "화살표" : "Arrow"
        case .stepNumber: return isKo ? "단계 번호" : "Step #"
        case .highlighter: return isKo ? "형광펜" : "Highlight"
        case .textCallout: return isKo ? "텍스트" : "Text"
        case .mosaic: return isKo ? "모자이크" : "Mosaic"
        case .blur: return isKo ? "블러" : "Blur"
        case .pixelRuler: return isKo ? "픽셀 자" : "Ruler"
        }
    }
}

enum PresentationGradientPreset: String, CaseIterable, Identifiable {
    case none
    case cobaltOcean
    case twilightIndigo
    case sunsetRose
    case warmAmber
    case slateMinimal

    var id: String { rawValue }

    var colors: (Color, Color) {
        switch self {
        case .none: return (Color.clear, Color.clear)
        case .cobaltOcean: return (M.tint(0x0066EE), M.tint(0x0284C7))
        case .twilightIndigo: return (M.tint(0x4F46E5), M.tint(0x1E1B4B))
        case .sunsetRose: return (M.tint(0xE11D48), M.tint(0xF59E0B))
        case .warmAmber: return (M.tint(0xD97706), M.tint(0x9A3412))
        case .slateMinimal: return (M.tint(0x334155), M.tint(0x0F172A))
        }
    }

    var cgColors: (CGColor, CGColor) {
        switch self {
        case .none:
            return (CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0), CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0))
        case .cobaltOcean:
            return (CGColor(srgbRed: 0.0, green: 0.40, blue: 0.93, alpha: 1), CGColor(srgbRed: 0.01, green: 0.52, blue: 0.78, alpha: 1))
        case .twilightIndigo:
            return (CGColor(srgbRed: 0.31, green: 0.27, blue: 0.90, alpha: 1), CGColor(srgbRed: 0.12, green: 0.11, blue: 0.29, alpha: 1))
        case .sunsetRose:
            return (CGColor(srgbRed: 0.88, green: 0.11, blue: 0.28, alpha: 1), CGColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1))
        case .warmAmber:
            return (CGColor(srgbRed: 0.85, green: 0.47, blue: 0.02, alpha: 1), CGColor(srgbRed: 0.60, green: 0.20, blue: 0.07, alpha: 1))
        case .slateMinimal:
            return (CGColor(srgbRed: 0.20, green: 0.25, blue: 0.33, alpha: 1), CGColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 1))
        }
    }

    func label(isKo: Bool) -> String {
        switch self {
        case .none: return isKo ? "패딩 없음" : "None"
        case .cobaltOcean: return isKo ? "코발트" : "Cobalt"
        case .twilightIndigo: return isKo ? "인디고" : "Indigo"
        case .sunsetRose: return isKo ? "로즈 선셋" : "Sunset"
        case .warmAmber: return isKo ? "앰버" : "Amber"
        case .slateMinimal: return isKo ? "슬레이트" : "Slate"
        }
    }
}

struct AnnotationElement: Identifiable {
    let id = UUID()
    let tool: AnnotationToolKind
    var start: CGPoint        // Normalized 0...1 coordinates relative to image
    var end: CGPoint          // Normalized 0...1 coordinates relative to image
    var colorHex: Int
    var strokeWidth: CGFloat
    var stepNumber: Int = 1
    var text: String = ""

    var normalizedRect: CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}

/// CleanShot X + Shottr 수준 내장 주석 캔버스:
/// 화살표·자동 단계 번호·형광펜·텍스트 콜아웃·CoreImage 모자이크/블러·픽셀 거리 자·프레젠테이션 그라디언트 패딩.
struct CaptureAnnotatorView: View {
    let sourceImage: CGImage?
    let lang: ResolvedLanguage
    var onExportPNG: (Data, CGImage) -> Void
    var onPinToScreen: (CGImage) -> Void

    @State private var selectedTool: AnnotationToolKind = .arrow
    @State private var selectedColorHex: Int = 0xE11D48
    @State private var strokeWidth: Double = 3.5
    @State private var calloutText: String = ""
    @State private var gradientPreset: PresentationGradientPreset = .cobaltOcean
    @State private var paddingAmount: Double = 28
    @State private var cornerRadiusAmount: Double = 14

    @State private var elements: [AnnotationElement] = []
    @State private var undoneElements: [AnnotationElement] = []
    @State private var draftElement: AnnotationElement?
    @State private var nextStepNumber: Int = 1
    @State private var rulerMeasurement: PixelEdgeMeasurement?
    @State private var redactedPreview: CGImage?

    private var isKo: Bool { lang == .ko }

    private let paletteHexes: [Int] = [
        0xE11D48, // Rose
        0x0066EE, // Cobalt
        0xD97706, // Amber
        0x5856D6, // Indigo
        0x0284C7, // Cyan
        0x0F172A, // Ink
        0xFFFFFF  // White
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            toolBarSection

            if let baseImage = sourceImage {
                canvasStage(image: redactedPreview ?? baseImage, rawImage: baseImage)
                presentationBar(rawImage: baseImage)
            } else {
                FlagshipEmptyState(
                    icon: "pencil.and.outline",
                    title: isKo ? "편집할 캡처가 없습니다" : "No Capture Loaded",
                    subtitle: isKo
                        ? "상단 캡처 바에서 화면을 찍거나 갤러리에서 이미지를 선택하면 주석·모자이크·픽셀 자를 바로 사용할 수 있습니다."
                        : "Take a screenshot above or pick an item from Gallery to annotate, redact, or measure pixels."
                )
            }
        }
        .onChange(of: sourceImage?.width) { _, _ in
            elements.removeAll()
            undoneElements.removeAll()
            draftElement = nil
            nextStepNumber = 1
            rulerMeasurement = nil
            redactedPreview = nil
        }
    }

    private var toolBarSection: some View {
        FlagshipSectionCard(padding: 12, radius: 14) {
            VStack(alignment: .leading, spacing: 10) {
                FlowChipLayout(spacing: 6, rowSpacing: 6) {
                    ForEach(AnnotationToolKind.allCases) { tool in
                        let active = selectedTool == tool
                        Action(tool.icon, tool.label(isKo: isKo), kind: active ? .primary : .soft) {
                            selectedTool = tool
                        }
                    }
                }

                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(paletteHexes, id: \.self) { hex in
                            Button {
                                selectedColorHex = hex
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(M.tint(hex))
                                        .frame(width: 20, height: 20)
                                    if selectedColorHex == hex {
                                        Circle()
                                            .fill(hex == 0xFFFFFF ? M.ink : Color.white)
                                            .frame(width: 6, height: 6)
                                    }
                                }
                                .frame(width: 26, height: 26)
                                .background(selectedColorHex == hex ? M.raised : M.over, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if selectedTool == .textCallout {
                        Field(hint: isKo ? "콜아웃 문구 입력 후 클릭" : "Type callout then click", value: $calloutText, icon: "text.bubble")
                            .frame(maxWidth: 220)
                    } else {
                        HStack(spacing: 6) {
                            Text(isKo ? "굵기" : "Width")
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.sub)
                            Slider(value: $strokeWidth, in: 2...10, step: 0.5)
                                .tint(M.accent)
                                .frame(width: 96)
                            Text(String(format: "%.1f", strokeWidth))
                                .font(M.Fonts.metric)
                                .foregroundStyle(M.ink)
                        }
                    }

                    Spacer(minLength: 4)

                    Tool("arrow.uturn.backward", isKo ? "실행 취소" : "Undo", side: 28) {
                        undoLast()
                    }
                    .disabled(elements.isEmpty)

                    Tool("arrow.uturn.forward", isKo ? "다시 실행" : "Redo", side: 28) {
                        redoLast()
                    }
                    .disabled(undoneElements.isEmpty)

                    Tool("trash", isKo ? "전체 지우기" : "Clear", side: 28) {
                        elements.removeAll()
                        undoneElements.removeAll()
                        nextStepNumber = 1
                        rulerMeasurement = nil
                        redactedPreview = nil
                    }
                    .disabled(elements.isEmpty && rulerMeasurement == nil)
                }
            }
        }
    }

    private func canvasStage(image: CGImage, rawImage: CGImage) -> some View {
        let aspect = CGFloat(max(1, image.width)) / CGFloat(max(1, image.height))
        let padPreview: CGFloat = gradientPreset == .none ? 0 : CGFloat(paddingAmount) * 0.65

        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if gradientPreset != .none {
                    LinearGradient(
                        colors: [gradientPreset.colors.0, gradientPreset.colors.1],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(M.shape(16))
                } else {
                    M.shape(16).fill(M.over)
                }

                GeometryReader { geo in
                    let innerW = max(60, geo.size.width - padPreview * 2)
                    let innerH = max(60, geo.size.height - padPreview * 2)
                    let fitted = fitSize(aspect: aspect, in: CGSize(width: innerW, height: innerH))

                    ZStack {
                        Image(decorative: image, scale: 1.0)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: fitted.width, height: fitted.height)
                            .clipShape(M.shape(gradientPreset == .none ? 8 : CGFloat(cornerRadiusAmount) * 0.7))
                            .shadow(
                                color: Color.black.opacity(gradientPreset == .none ? 0.08 : 0.30),
                                radius: gradientPreset == .none ? 4 : 14,
                                y: gradientPreset == .none ? 2 : 6
                            )

                        annotationOverlayCanvas(size: fitted, rawImage: rawImage)
                            .frame(width: fitted.width, height: fitted.height)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        handleDragChanged(value, in: fitted, rawImage: rawImage)
                                    }
                                    .onEnded { value in
                                        handleDragEnded(value, in: fitted, rawImage: rawImage)
                                    }
                            )
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 360)

            HStack(spacing: 12) {
                StatusPill(
                    label: "\(rawImage.width)×\(rawImage.height) px",
                    icon: "photo",
                    tone: .neutral
                )
                StatusPill(
                    label: isKo ? "주석 \(elements.count)건" : "\(elements.count) marks",
                    icon: "pencil.tip",
                    tone: .accent
                )
                if let ruler = rulerMeasurement {
                    StatusPill(
                        label: "W \(ruler.horizontalSpan)px · H \(ruler.verticalSpan)px (L:\(ruler.leftDistance) R:\(ruler.rightDistance) T:\(ruler.topDistance) B:\(ruler.bottomDistance))",
                        icon: "ruler",
                        tone: .ok
                    )
                }
                Spacer()
            }
        }
        .padding(14)
        .elevatedCard(16)
    }

    private func annotationOverlayCanvas(size: CGSize, rawImage: CGImage) -> some View {
        Canvas { ctx, canvasSize in
            let all = elements + (draftElement.map { [$0] } ?? [])
            for item in all {
                drawAnnotation(item, in: &ctx, size: canvasSize)
            }

            if let ruler = rulerMeasurement {
                let scaleX = canvasSize.width / CGFloat(max(1, rawImage.width))
                let scaleY = canvasSize.height / CGFloat(max(1, rawImage.height))
                let cx = ruler.origin.x * scaleX
                let cy = ruler.origin.y * scaleY
                let x0 = max(0, (ruler.origin.x - CGFloat(ruler.leftDistance)) * scaleX)
                let x1 = min(canvasSize.width, (ruler.origin.x + CGFloat(ruler.rightDistance)) * scaleX)
                let y0 = max(0, (ruler.origin.y - CGFloat(ruler.topDistance)) * scaleY)
                let y1 = min(canvasSize.height, (ruler.origin.y + CGFloat(ruler.bottomDistance)) * scaleY)

                var hPath = Path()
                hPath.move(to: CGPoint(x: x0, y: cy))
                hPath.addLine(to: CGPoint(x: x1, y: cy))
                var vPath = Path()
                vPath.move(to: CGPoint(x: cx, y: y0))
                vPath.addLine(to: CGPoint(x: cx, y: y1))

                let rulerColor = FlagshipPalette.rose
                ctx.stroke(hPath, with: .color(rulerColor), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3]))
                ctx.stroke(vPath, with: .color(rulerColor), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3]))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 3.5, y: cy - 3.5, width: 7, height: 7)), with: .color(rulerColor))
            }
        }
    }

    private func drawAnnotation(_ item: AnnotationElement, in ctx: inout GraphicsContext, size: CGSize) {
        let p0 = CGPoint(x: item.start.x * size.width, y: item.start.y * size.height)
        let p1 = CGPoint(x: item.end.x * size.width, y: item.end.y * size.height)
        let color = M.tint(item.colorHex)

        switch item.tool {
        case .arrow:
            var line = Path()
            line.move(to: p0)
            line.addLine(to: p1)
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: item.strokeWidth, lineCap: .round))

            let angle = atan2(p1.y - p0.y, p1.x - p0.x)
            let headLen: CGFloat = max(12, item.strokeWidth * 3.6)
            let a1 = CGPoint(x: p1.x - headLen * cos(angle - .pi / 6), y: p1.y - headLen * sin(angle - .pi / 6))
            let a2 = CGPoint(x: p1.x - headLen * cos(angle + .pi / 6), y: p1.y - headLen * sin(angle + .pi / 6))
            var head = Path()
            head.move(to: p1)
            head.addLine(to: a1)
            head.move(to: p1)
            head.addLine(to: a2)
            ctx.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: item.strokeWidth, lineCap: .round, lineJoin: .round))

        case .stepNumber:
            let radius: CGFloat = 13
            let rect = CGRect(x: p0.x - radius, y: p0.y - radius, width: radius * 2, height: radius * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(color))
            let text = Text("\(item.stepNumber)")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(item.colorHex == 0xFFFFFF ? M.ink : Color.white)
            ctx.draw(text, at: p0, anchor: .center)

        case .highlighter:
            let rect = CGRect(
                x: min(p0.x, p1.x),
                y: min(p0.y, p1.y),
                width: max(8, abs(p1.x - p0.x)),
                height: max(14, abs(p1.y - p0.y))
            )
            ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(color.opacity(0.32)))

        case .textCallout:
            let label = item.text.isEmpty ? (isKo ? "메모" : "Note") : item.text
            let bgRect = CGRect(x: p0.x - 4, y: p0.y - 13, width: max(54, CGFloat(label.count) * 8.5 + 18), height: 26)
            ctx.fill(Path(roundedRect: bgRect, cornerRadius: 8), with: .color(color))
            let txt = Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(item.colorHex == 0xFFFFFF ? M.ink : Color.white)
            ctx.draw(txt, at: CGPoint(x: bgRect.midX, y: bgRect.midY), anchor: .center)

        case .mosaic, .blur:
            // CoreImage 이미 적용 완료 영역은 드래그 중에만 미리보기 표시
            if draftElement?.id == item.id {
                let r = CGRect(
                    x: min(p0.x, p1.x),
                    y: min(p0.y, p1.y),
                    width: abs(p1.x - p0.x),
                    height: abs(p1.y - p0.y)
                )
                ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(M.accent.opacity(0.24)))
            }

        case .pixelRuler:
            break
        }
    }

    private func presentationBar(rawImage: CGImage) -> some View {
        FlagshipSectionCard(
            title: isKo ? "프레젠테이션 배경 · 내보내기" : "Presentation Frame & Export",
            icon: "sparkles.rectangle.stack",
            tint: FlagshipPalette.rose,
            padding: 14,
            radius: 15
        ) {
            VStack(alignment: .leading, spacing: 10) {
                FlowChipLayout(spacing: 6, rowSpacing: 6) {
                    ForEach(PresentationGradientPreset.allCases) { preset in
                        let active = gradientPreset == preset
                        Button {
                            gradientPreset = preset
                        } label: {
                            HStack(spacing: 6) {
                                if preset != .none {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(LinearGradient(colors: [preset.colors.0, preset.colors.1], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: 14, height: 14)
                                }
                                Text(preset.label(isKo: isKo))
                                    .font(M.Fonts.label)
                                    .foregroundStyle(active ? .white : M.ink)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(active ? M.primaryFill : M.over, in: M.shape(9))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if gradientPreset != .none {
                    HStack(spacing: 12) {
                        FlagshipSliderRow(
                            icon: "arrow.up.left.and.arrow.down.right",
                            tint: FlagshipPalette.rose,
                            title: isKo ? "패딩" : "Padding",
                            valueLabel: "\(Int(paddingAmount)) px",
                            value: $paddingAmount,
                            range: 12...96,
                            step: 4
                        )
                        FlagshipSliderRow(
                            icon: "rectangle.roundedtop",
                            tint: FlagshipPalette.primary,
                            title: isKo ? "모서리" : "Radius",
                            valueLabel: "\(Int(cornerRadiusAmount)) px",
                            value: $cornerRadiusAmount,
                            range: 0...32,
                            step: 2
                        )
                    }
                }

                HStack(spacing: 8) {
                    Primary(title: isKo ? "합성 PNG 복사 · 저장" : "Export & Copy PNG", icon: "square.and.arrow.up") {
                        if let rendered = renderFinalImage(rawImage: rawImage),
                           let png = VisionCaptureBroker.shared.encodePNG(rendered) {
                            VisionCaptureBroker.shared.copyPNGToClipboard(png)
                            onExportPNG(png, rendered)
                        }
                    }

                    Action("pin.fill", isKo ? "화면 최상단 핀 고정" : "Pin to Screen", kind: .selected) {
                        let target = renderFinalImage(rawImage: rawImage) ?? rawImage
                        onPinToScreen(target)
                    }

                    Spacer()
                }
            }
        }
    }

    // MARK: - Interactions & CoreImage Baking

    private func handleDragChanged(_ value: DragGesture.Value, in fitted: CGSize, rawImage: CGImage) {
        let startNorm = CGPoint(
            x: min(1, max(0, value.startLocation.x / max(1, fitted.width))),
            y: min(1, max(0, value.startLocation.y / max(1, fitted.height)))
        )
        let curNorm = CGPoint(
            x: min(1, max(0, value.location.x / max(1, fitted.width))),
            y: min(1, max(0, value.location.y / max(1, fitted.height)))
        )

        if selectedTool == .pixelRuler {
            let pt = CGPoint(
                x: curNorm.x * CGFloat(rawImage.width),
                y: curNorm.y * CGFloat(rawImage.height)
            )
            rulerMeasurement = VisionCaptureBroker.shared.measurePixelEdges(in: rawImage, at: pt)
            return
        }

        draftElement = AnnotationElement(
            tool: selectedTool,
            start: startNorm,
            end: curNorm,
            colorHex: selectedColorHex,
            strokeWidth: CGFloat(strokeWidth),
            stepNumber: nextStepNumber,
            text: calloutText
        )
    }

    private func handleDragEnded(_ value: DragGesture.Value, in fitted: CGSize, rawImage: CGImage) {
        if selectedTool == .pixelRuler {
            handleDragChanged(value, in: fitted, rawImage: rawImage)
            return
        }
        guard var finished = draftElement else { return }
        draftElement = nil
        if finished.tool == .stepNumber {
            finished.stepNumber = nextStepNumber
            nextStepNumber += 1
        }
        elements.append(finished)
        undoneElements.removeAll()
        if finished.tool == .mosaic || finished.tool == .blur {
            rebuildRedactedPreview(rawImage: rawImage)
        }
    }

    private func undoLast() {
        guard let last = elements.popLast() else { return }
        undoneElements.append(last)
        if last.tool == .stepNumber {
            nextStepNumber = max(1, nextStepNumber - 1)
        }
        if let raw = sourceImage {
            rebuildRedactedPreview(rawImage: raw)
        }
    }

    private func redoLast() {
        guard let next = undoneElements.popLast() else { return }
        elements.append(next)
        if next.tool == .stepNumber {
            nextStepNumber += 1
        }
        if let raw = sourceImage {
            rebuildRedactedPreview(rawImage: raw)
        }
    }

    private func rebuildRedactedPreview(rawImage: CGImage) {
        let w = CGFloat(rawImage.width)
        let h = CGFloat(rawImage.height)
        let pixRects = elements
            .filter { $0.tool == .mosaic }
            .map { r in
                let nr = r.normalizedRect
                return CGRect(x: nr.origin.x * w, y: nr.origin.y * h, width: nr.width * w, height: nr.height * h)
            }
        let blurRects = elements
            .filter { $0.tool == .blur }
            .map { r in
                let nr = r.normalizedRect
                return CGRect(x: nr.origin.x * w, y: nr.origin.y * h, width: nr.width * w, height: nr.height * h)
            }
        if pixRects.isEmpty && blurRects.isEmpty {
            redactedPreview = nil
        } else {
            redactedPreview = VisionCaptureBroker.shared.renderRedactedImage(
                cgImage: rawImage,
                pixelateRects: pixRects,
                blurRects: blurRects
            )
        }
    }

    private func renderFinalImage(rawImage: CGImage) -> CGImage? {
        let base = redactedPreview ?? rawImage
        let w = base.width
        let h = base.height
        let rgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: rgb,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return base }

        ctx.draw(base, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Flip context to top-left origin to draw vector annotations cleanly
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        let fw = CGFloat(w)
        let fh = CGFloat(h)
        let scaleFactor = max(1.0, fw / 640.0)

        for item in elements {
            let p0 = CGPoint(x: item.start.x * fw, y: item.start.y * fh)
            let p1 = CGPoint(x: item.end.x * fw, y: item.end.y * fh)
            let cgCol = cgColor(from: item.colorHex)

            switch item.tool {
            case .arrow:
                ctx.setStrokeColor(cgCol)
                ctx.setLineWidth(item.strokeWidth * scaleFactor)
                ctx.setLineCap(.round)
                ctx.move(to: p0)
                ctx.addLine(to: p1)
                ctx.strokePath()
                let angle = atan2(p1.y - p0.y, p1.x - p0.x)
                let headLen = max(14, item.strokeWidth * 3.8) * scaleFactor
                ctx.move(to: p1)
                ctx.addLine(to: CGPoint(x: p1.x - headLen * cos(angle - .pi / 6), y: p1.y - headLen * sin(angle - .pi / 6)))
                ctx.move(to: p1)
                ctx.addLine(to: CGPoint(x: p1.x - headLen * cos(angle + .pi / 6), y: p1.y - headLen * sin(angle + .pi / 6)))
                ctx.strokePath()

            case .stepNumber:
                let r: CGFloat = 14 * scaleFactor
                ctx.setFillColor(cgCol)
                ctx.fillEllipse(in: CGRect(x: p0.x - r, y: p0.y - r, width: r * 2, height: r * 2))

            case .highlighter:
                let rect = CGRect(
                    x: min(p0.x, p1.x),
                    y: min(p0.y, p1.y),
                    width: max(8, abs(p1.x - p0.x)),
                    height: max(16 * scaleFactor, abs(p1.y - p0.y))
                )
                ctx.setFillColor(cgCol.copy(alpha: 0.34) ?? cgCol)
                ctx.fill(rect)

            case .textCallout:
                let rect = CGRect(x: p0.x - 4, y: p0.y - 14 * scaleFactor, width: 96 * scaleFactor, height: 28 * scaleFactor)
                ctx.setFillColor(cgCol)
                let path = CGPath(roundedRect: rect, cornerWidth: 8 * scaleFactor, cornerHeight: 8 * scaleFactor, transform: nil)
                ctx.addPath(path)
                ctx.fillPath()

            case .mosaic, .blur, .pixelRuler:
                break
            }
        }

        guard let annotated = ctx.makeImage() else { return base }
        guard gradientPreset != .none else { return annotated }
        let g = gradientPreset.cgColors
        return VisionCaptureBroker.shared.renderPresentationComposite(
            cgImage: annotated,
            padding: CGFloat(paddingAmount) * scaleFactor,
            cornerRadius: CGFloat(cornerRadiusAmount) * scaleFactor,
            startColor: g.0,
            endColor: g.1
        ) ?? annotated
    }

    private func cgColor(from hex: Int) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: 1.0
        )
    }

    private func fitSize(aspect: CGFloat, in container: CGSize) -> CGSize {
        let safeAspect = max(0.1, aspect)
        if container.width / max(1, container.height) > safeAspect {
            let h = container.height
            return CGSize(width: h * safeAspect, height: h)
        } else {
            let w = container.width
            return CGSize(width: w, height: w / safeAspect)
        }
    }
}
