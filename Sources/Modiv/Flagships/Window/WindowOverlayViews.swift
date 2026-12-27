import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - WindowOverlayController (OverlayPanelManager.windowOverlay)

@MainActor
final class WindowOverlayController: ObservableObject {
    static let shared = WindowOverlayController()

    @Published var liveCards: [LiveWindowCard] = []
    @Published var selectedIndex: Int = 0
    @Published var query: String = ""
    @Published var isAltTabVisible: Bool = false

    @Published var loopOrigin: CGPoint = .zero
    @Published var loopCursor: CGPoint = .zero
    @Published var loopResolution: LoopRadialResolution = LoopRadialResolution(preset: "maximize", angleDegrees: 0, distance: 0, isCenterZone: true)
    @Published var ghostPreset: String? = nil

    private var ghostHideTask: Task<Void, Never>?

    private init() {}

    var filteredCards: [LiveWindowCard] {
        WindowSwitcherEngine.fuzzyFilter(liveCards, query: query)
    }

    // MARK: - AltTab Live Switcher

    func showAltTabSwitcher(lang: ResolvedLanguage, backward: Bool = false) {
        ghostHideTask?.cancel()
        if isAltTabVisible {
            cycleSelection(backward: backward)
            return
        }

        query = ""
        isAltTabVisible = true
        liveCards = WindowSwitcherEngine.shared.enumerateCGWindows()
        selectedIndex = liveCards.count > 1 ? 1 : 0

        let screen = NSScreen.main ?? NSScreen.screens.first
        let sf = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let w = min(840, max(540, sf.width * 0.62))
        let h: CGFloat = 356
        let frame = CGRect(
            x: (sf.midX - w / 2).rounded(),
            y: (sf.midY - h / 2).rounded(),
            width: w,
            height: h
        )

        OverlayPanelManager.shared.show(
            slot: .windowOverlay,
            frame: frame,
            activates: true,
            ignoresMouseEvents: false,
            onEscape: { [weak self] in self?.dismiss() }
        ) {
            AltTabLiveSwitcherView(controller: self, lang: lang)
        }

        Task { @MainActor [weak self] in
            let enriched = await WindowSwitcherEngine.shared.fetchLiveWindows(includeThumbnails: true, maxThumbnails: 10)
            guard let self, self.isAltTabVisible else { return }
            self.liveCards = enriched
            if self.selectedIndex >= enriched.count {
                self.selectedIndex = max(0, enriched.count - 1)
            }
        }
    }

    func cycleSelection(backward: Bool) {
        let items = filteredCards
        guard !items.isEmpty else { return }
        if backward {
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
        } else {
            selectedIndex = (selectedIndex + 1) % items.count
        }
    }

    func commitSelectedWindow() {
        let items = filteredCards
        guard items.indices.contains(selectedIndex) else {
            dismiss()
            return
        }
        let target = items[selectedIndex]
        dismiss()
        _ = WindowBroker.shared.raiseWindow(pid: target.pid, windowTitle: target.title)
    }

    func minimizeCard(_ card: LiveWindowCard) {
        _ = WindowBroker.shared.minimizeWindow(pid: card.pid, windowTitle: card.title)
        liveCards.removeAll { $0.id == card.id }
    }

    func closeCard(_ card: LiveWindowCard) {
        _ = WindowBroker.shared.closeWindow(pid: card.pid, windowTitle: card.title)
        liveCards.removeAll { $0.id == card.id }
    }

    // MARK: - Loop Cursor Radial Menu + Snap Ghost Preview

    func updateLoopRadial(origin: CGPoint, cursor: CGPoint, resolution: LoopRadialResolution, lang: ResolvedLanguage) {
        isAltTabVisible = false
        ghostHideTask?.cancel()
        loopOrigin = origin
        loopCursor = cursor
        loopResolution = resolution
        ghostPreset = resolution.preset

        let screen = NSScreen.screens.first { $0.frame.contains(origin) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let s = screen else { return }

        OverlayPanelManager.shared.show(
            slot: .windowOverlay,
            frame: s.frame,
            activates: false,
            ignoresMouseEvents: true,
            onEscape: { [weak self] in self?.dismiss() }
        ) {
            LoopAndGhostOverlayView(
                screenFrame: s.frame,
                visibleFrame: s.visibleFrame,
                origin: origin,
                cursor: cursor,
                resolution: resolution,
                showRadialWheel: true,
                gapPx: CGFloat(WindowBroker.shared.windowGapPx),
                lang: lang
            )
        }
    }

    func commitLoopPreset(_ preset: String) {
        dismiss()
        if let front = NSWorkspace.shared.frontmostApplication {
            _ = WindowBroker.shared.snapWindow(pid: front.processIdentifier, preset: preset)
        }
    }

    // MARK: - Rectangle-Style Drag-to-Edge Live Glass Preview & Commit

    func updateDragSnapPreview(displayIndex: Int?, preset: String?, lang: ResolvedLanguage) {
        ghostHideTask?.cancel()
        guard let preset else {
            if !isAltTabVisible {
                dismiss()
            }
            return
        }
        let screens = NSScreen.screens
        let targetScreen: NSScreen?
        if let displayIndex, screens.indices.contains(displayIndex) {
            targetScreen = screens[displayIndex]
        } else {
            targetScreen = NSScreen.main ?? screens.first
        }
        guard let s = targetScreen else { return }

        isAltTabVisible = false
        ghostPreset = preset
        let res = LoopRadialResolution(preset: preset, angleDegrees: 0, distance: 0, isCenterZone: preset == "maximize")

        OverlayPanelManager.shared.show(
            slot: .windowOverlay,
            frame: s.frame,
            activates: false,
            ignoresMouseEvents: true,
            onEscape: { [weak self] in self?.dismiss() }
        ) {
            LoopAndGhostOverlayView(
                screenFrame: s.frame,
                visibleFrame: s.visibleFrame,
                origin: CGPoint(x: s.frame.midX, y: s.frame.midY),
                cursor: CGPoint(x: s.frame.midX, y: s.frame.midY),
                resolution: res,
                showRadialWheel: false,
                gapPx: CGFloat(WindowBroker.shared.windowGapPx),
                lang: lang
            )
        }
    }

    func commitDragSnap(pid: Int32, preset: String, displayIndex: Int?) {
        dismiss()
        _ = WindowBroker.shared.snapWindow(pid: pid, preset: preset, displayIndex: displayIndex)
    }

    func showSnapGhostPreview(preset: String, lang: ResolvedLanguage, duration: TimeInterval = 0.72) {
        isAltTabVisible = false
        ghostPreset = preset
        ghostHideTask?.cancel()

        guard let s = NSScreen.main ?? NSScreen.screens.first else { return }
        let res = LoopRadialResolution(preset: preset, angleDegrees: 0, distance: 0, isCenterZone: preset == "maximize")

        OverlayPanelManager.shared.show(
            slot: .windowOverlay,
            frame: s.frame,
            activates: false,
            ignoresMouseEvents: true,
            onEscape: { [weak self] in self?.dismiss() }
        ) {
            LoopAndGhostOverlayView(
                screenFrame: s.frame,
                visibleFrame: s.visibleFrame,
                origin: CGPoint(x: s.frame.midX, y: s.frame.midY),
                cursor: CGPoint(x: s.frame.midX, y: s.frame.midY),
                resolution: res,
                showRadialWheel: false,
                gapPx: CGFloat(WindowBroker.shared.windowGapPx),
                lang: lang
            )
        }

        ghostHideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        ghostHideTask?.cancel()
        isAltTabVisible = false
        ghostPreset = nil
        liveCards = []
        OverlayPanelManager.shared.hide(slot: .windowOverlay)
    }
}

// MARK: - AltTab Live Switcher Overlay View

struct AltTabLiveSwitcherView: View {
    @ObservedObject var controller: WindowOverlayController
    let lang: ResolvedLanguage

    private var isKo: Bool { lang == .ko }

    var body: some View {
        let cards = controller.filteredCards

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Glyph("macwindow.on.rectangle", 15)
                    .foregroundStyle(FlagshipPalette.cyan)
                Text(isKo ? "AltTab 라이브 창 스위처" : "AltTab Live Window Switcher")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)

                Spacer()

                Field(
                    hint: isKo ? "앱·창 제목 퍼지 검색..." : "Fuzzy filter windows...",
                    value: $controller.query
                )
                .frame(width: 240)

                Text("\(cards.count)")
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.sub)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(M.over, in: Capsule())

                Tool("xmark", isKo ? "닫기 (Esc)" : "Close (Esc)", side: 26) {
                    controller.dismiss()
                }
            }

            if cards.isEmpty {
                FlagshipEmptyState(
                    icon: "macwindow",
                    title: isKo ? "일치하는 창이 없습니다" : "No Matching Windows",
                    subtitle: isKo ? "검색어를 지우거나 열려 있는 앱 창을 확인하세요." : "Clear the query or open an application window."
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(cards.enumerated()), id: \.element.id) { idx, card in
                            let selected = idx == controller.selectedIndex
                            switcherCard(card, selected: selected)
                                .onTapGesture {
                                    controller.selectedIndex = idx
                                    controller.commitSelectedWindow()
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
            }

            HStack(spacing: 12) {
                KeyCap(label: "⌥Tab")
                Text(isKo ? "순환" : "Cycle").font(M.Fonts.caption).foregroundStyle(M.sub)
                KeyCap(label: "↩")
                Text(isKo ? "전환" : "Focus").font(M.Fonts.caption).foregroundStyle(M.sub)
                KeyCap(label: "Esc")
                Text(isKo ? "닫기" : "Dismiss").font(M.Fonts.caption).foregroundStyle(M.sub)
                Spacer()
                if !PermissionCenter.shared.isGranted(.screenRecording) {
                    StatusPill(
                        label: isKo ? "아이콘 카드 폴백 모드" : "App Icon Fallback",
                        icon: "app.badge",
                        tone: .neutral
                    )
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .crystal(.floating, 24)
    }

    private func switcherCard(_ card: LiveWindowCard, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                if let thumb = card.thumbnail {
                    Image(decorative: thumb, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 204, height: 126)
                        .clipShape(M.shape(11))
                } else {
                    ZStack {
                        M.shape(11)
                            .fill(selected ? M.accent.opacity(0.16) : M.over)
                        VStack(spacing: 8) {
                            AppGlyph(bundle: card.bundleID, size: 42)
                            Text(verbatim: "\(Int(card.frame.width))×\(Int(card.frame.height))")
                                .font(M.Fonts.mono(10))
                                .foregroundStyle(M.sub)
                        }
                    }
                    .frame(width: 204, height: 126)
                }

                HStack(spacing: 4) {
                    if card.isMinimized {
                        StatusPill(label: isKo ? "최소화" : "Min", tone: .warn)
                    }
                    Button {
                        controller.minimizeCard(card)
                    } label: {
                        Glyph("minus", 9)
                            .foregroundStyle(M.ink)
                            .frame(width: 20, height: 20)
                            .background(M.card.opacity(0.85), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        controller.closeCard(card)
                    } label: {
                        Glyph("xmark", 9)
                            .foregroundStyle(M.danger)
                            .frame(width: 20, height: 20)
                            .background(M.card.opacity(0.85), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(6)
            }

            HStack(spacing: 7) {
                AppGlyph(bundle: card.bundleID, size: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.appName)
                        .font(M.Fonts.small)
                        .foregroundStyle(selected ? M.accent : M.ink)
                        .lineLimit(1)
                    Text(card.title)
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                        .lineLimit(1)
                }
            }
        }
        .padding(10)
        .frame(width: 224)
        .background(selected ? M.selectedRow : M.card, in: M.shape(15))
        .scaleEffect(selected ? 1.02 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.85), value: selected)
    }
}

// MARK: - Loop Radial Menu + Snap Ghost Frame Overlay

struct LoopAndGhostOverlayView: View {
    let screenFrame: CGRect
    let visibleFrame: CGRect
    let origin: CGPoint
    let cursor: CGPoint
    let resolution: LoopRadialResolution
    let showRadialWheel: Bool
    let gapPx: CGFloat
    let lang: ResolvedLanguage

    private var isKo: Bool { lang == .ko }

    var body: some View {
        let localVisible = CGRect(
            x: visibleFrame.minX - screenFrame.minX,
            y: screenFrame.maxY - visibleFrame.maxY,
            width: visibleFrame.width,
            height: visibleFrame.height
        )
        let target = WindowBroker.shared.targetRect(for: resolution.preset, visibleBounds: localVisible, gap: gapPx)
        let spec = WindowBroker.presetSpec(for: resolution.preset)
        let label = isKo ? (spec?.titleKo ?? resolution.preset) : (spec?.titleEn ?? resolution.preset)

        ZStack(alignment: .topLeading) {
            // 1. 스냅 고스트 프리뷰 프레임 (기능선 허용)
            Canvas { ctx, _ in
                let ghostPath = Path(roundedRect: target, cornerRadius: 16, style: .continuous)
                ctx.fill(ghostPath, with: .color(M.accent.opacity(0.16)))
                ctx.stroke(
                    ghostPath,
                    with: .color(M.accent.opacity(0.88)),
                    style: StrokeStyle(lineWidth: 2.5)
                )
            }
            .frame(width: screenFrame.width, height: screenFrame.height)

            // 프리셋 배지
            Text(label)
                .font(M.Fonts.title)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(M.primaryFill.opacity(0.92), in: Capsule())
                .position(x: target.midX, y: target.midY)

            // 2. Loop 커서 추종 원형 래디얼 메뉴
            if showRadialWheel {
                let localOrigin = CGPoint(
                    x: origin.x - screenFrame.minX,
                    y: screenFrame.maxY - origin.y
                )
                LoopRadialWheelCanvas(resolution: resolution, lang: lang)
                    .frame(width: 196, height: 196)
                    .position(x: localOrigin.x, y: localOrigin.y)
            }
        }
        .frame(width: screenFrame.width, height: screenFrame.height)
    }
}

/// Loop 8방향 래디얼 휠 (오버레이 및 스튜디오 인터랙티브 테스트 패드 공용).
struct LoopRadialWheelCanvas: View {
    let resolution: LoopRadialResolution
    let lang: ResolvedLanguage

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let outerR = min(size.width, size.height) / 2 - 6
                let innerR: CGFloat = 28

                // 배경 원판
                let bg = Path(ellipseIn: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))
                ctx.fill(bg, with: .color(M.tint(0x0F172A).opacity(0.84)))

                // 8개 방향 섹터 (기능성 래디얼 세그먼트)
                for sector in WindowSwitcherEngine.radialSectors {
                    let isSelected = !resolution.isCenterZone && resolution.preset == sector.preset
                    // Canvas Y-down -> 화면 각도는 수학 Y-up의 부호 반전
                    let startDeg = -(sector.centerAngleDeg + 21.0)
                    let endDeg = -(sector.centerAngleDeg - 21.0)

                    var wedge = Path()
                    wedge.addArc(center: center, radius: outerR - 4, startAngle: .degrees(startDeg), endAngle: .degrees(endDeg), clockwise: false)
                    wedge.addArc(center: center, radius: innerR + 4, startAngle: .degrees(endDeg), endAngle: .degrees(startDeg), clockwise: true)
                    wedge.closeSubpath()

                    ctx.fill(wedge, with: .color(isSelected ? M.primaryFill.opacity(0.90) : Color.white.opacity(0.08)))
                    if isSelected {
                        ctx.stroke(wedge, with: .color(M.ok), style: StrokeStyle(lineWidth: 1.5))
                    }
                }

                // 중앙 최대화/센터 코어
                let core = Path(ellipseIn: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
                ctx.fill(core, with: .color(resolution.isCenterZone ? M.primaryFill : Color.white.opacity(0.14)))
                ctx.stroke(core, with: .color(M.ok.opacity(0.65)), style: StrokeStyle(lineWidth: 1.2))
            }

            VStack(spacing: 1) {
                Glyph(resolution.isCenterZone ? "arrow.up.left.and.arrow.down.right" : "location.north.fill", 12)
                    .foregroundStyle(.white)
                Text(resolution.isCenterZone ? (lang == .ko ? "최대" : "Max") : "\(Int(resolution.angleDegrees.rounded()))°")
                    .font(M.Fonts.mono(9.5))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}
