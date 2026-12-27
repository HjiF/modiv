import ModivCore
import SwiftUI

// MARK: - Plain-Language Store Copy (Zero Developer Jargon)

enum StoreCardCopy {
    static func tagline(for id: String, isKo: Bool, fallback: String) -> String {
        switch id {
        case FlagshipCatalog.mxMouseID:
            return isKo ? "Logi Options+ 없이 MX 마우스 완벽 제어" : "Full MX Master hardware control without bloat"
        case FlagshipCatalog.clipboardID:
            return isKo ? "복사한 글·이미지·색상 즉시 찾기" : "Search copied text, images & colors instantly"
        case FlagshipCatalog.statsID:
            return isKo ? "CPU·메모리·온도·전력을 한눈에" : "CPU, memory, thermals & power at a glance"
        case FlagshipCatalog.cleanerID:
            return isKo ? "용량 잡아먹는 폴더 한눈에 비우기" : "Visualize & reclaim wasted disk space fast"
        case FlagshipCatalog.captureID:
            return isKo ? "화면 캡처·글자 추출·자동 압축" : "Capture, annotate, OCR & auto-compress"
        case FlagshipCatalog.shelfID:
            return isKo ? "노치 미디어 허브 · 드래그 파일 보관" : "Notch media hub & shake-to-stash file shelf"
        case FlagshipCatalog.displayID:
            return isKo ? "외장 모니터 밝기·입력 키보드로 제어" : "Control external display brightness & inputs"
        case FlagshipCatalog.audioID:
            return isKo ? "앱별 볼륨 조절 · 10밴드 이퀄라이저" : "Per-app volume mixer & 10-band equalizer"
        case FlagshipCatalog.powerID:
            return isKo ? "80% 충전 제한 · 화면 꺼짐 방지" : "80% charge limit & smart Keep Awake"
        case FlagshipCatalog.windowID:
            return isKo ? "창 반반 정렬 · 실시간 앱 전환" : "Snap windows cleanly & live app switcher"
        case FlagshipCatalog.meetingID:
            return isKo ? "화상회의 원클릭 참가 · 집중 타이머" : "One-click meeting join & deep focus timer"
        case FlagshipCatalog.inputID:
            return isKo ? "앱별 한영 자동 전환 · 커서 옆 표시" : "Auto-switch input language per app & caret"
        case FlagshipCatalog.devportsID:
            return isKo ? "실행 중인 로컬 서버·Docker 즉시 관리" : "Inspect local dev ports & Docker containers"
        case FlagshipCatalog.autoFolderID:
            return isKo ? "다운로드 자동 분류 · 정규식 일괄 리네임" : "Auto-organize folders & batch rename files"
        case FlagshipCatalog.expanderID:
            return isKo ? "짧은 키워드로 자주 쓰는 문구 즉시 입력" : "Expand short triggers into rich snippets"
        case FlagshipCatalog.soulverID:
            return isKo ? "글처럼 쓰는 자연어 계산 · 단위 · 환율 노트" : "Natural-language math, units & FX notepad"
        case FlagshipCatalog.presenterID:
            return isKo ? "배경 집중 디밍 · 단축키 HUD · 화면 판서" : "Focus dimming, shortcut HUD & screen draw"
        case FlagshipCatalog.wellnessID:
            return isKo ? "즉석 웹캠 거울 · 눈 휴식 · 기계식 타건음" : "Instant mirror, eye breaks & key sounds"
        case FlagshipCatalog.timeTrackID:
            return isKo ? "로컬 자동 시간 추적 · 오늘의 집중 점수" : "Private auto time tracker & focus score"
        case FlagshipCatalog.netGuardID:
            return isKo ? "외부 연결 감시 · 시작 프로그램 · Wi-Fi 진단" : "Outbound sockets, startup audit & Wi-Fi SNR"
        case FlagshipCatalog.linkRouterID:
            return isKo ? "도메인별 브라우저 분기 · 트래커 자동 세탁" : "Route links by domain & strip 30+ trackers"
        case FlagshipCatalog.pdfStudioID:
            return isKo ? "PDF 병합·분할·초경량 압축·암호화" : "Merge, split, squeeze & protect PDFs locally"
        case FlagshipCatalog.mediaConvID:
            return isKo ? "이미지·MP4 변환 · 클린 ZIP · Mac 고급 트윅" : "Convert media, clean ZIP & Mac tweaks"
        case FlagshipCatalog.popActionsID:
            return isKo ? "텍스트 드래그 시 커서 위 즉시 팝업 액션" : "Floating action bar on any text selection"
        case FlagshipCatalog.voiceNoteID:
            return isKo ? "온디바이스 음성 받아쓰기 · SRT/VTT 자막" : "On-device dictation & SRT/VTT subtitles"
        case FlagshipCatalog.dialogJumpID:
            return isKo ? "열기·저장 대화상자 ⌘1~⌘9 빠른 폴더 점프" : "Quick-jump favorites in Open/Save dialogs"
        default:
            return fallback
        }
    }

    static func replacesShort(for manifest: ModivManifest, isKo: Bool) -> String? {
        guard let first = manifest.replacesApps.first ?? manifest.replacesOSS?.first else { return nil }
        return isKo ? "\(first) 대체" : "vs \(first)"
    }
}

// MARK: - Bespoke Mini-App Visual Preview Stage (13 Flagships + Custom)

/// 각 모듈이 무슨 기능인지 0.3초 만에 직관적으로 보여주는 전용 비주얼 프리뷰 스테이지.
struct StoreCardVisualStage: View {
    let manifest: ModivManifest
    let isKo: Bool
    var height: CGFloat = 116

    @Environment(\.colorScheme) private var scheme

    private var accent: Color { M.categoryTint(manifest.category) }

    var body: some View {
        ZStack {
            // 모듈 카테고리별 감성 그라데이션 스테이지 배경
            LinearGradient(
                colors: scheme == .dark
                    ? [accent.opacity(0.24), M.tint(0x131B2C)]
                    : [accent.opacity(0.14), accent.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            stageArtwork
                .padding(.top, height >= 140 ? 18 : 28)
                .padding(.bottom, 10)
                .padding(.horizontal, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
    }

    @ViewBuilder
    private var stageArtwork: some View {
        switch manifest.id {
        case FlagshipCatalog.mxMouseID:
            mxMouseStage
        case FlagshipCatalog.clipboardID:
            clipboardStage
        case FlagshipCatalog.statsID:
            statsStage
        case FlagshipCatalog.cleanerID:
            cleanerStage
        case FlagshipCatalog.captureID:
            captureStage
        case FlagshipCatalog.shelfID:
            shelfStage
        case FlagshipCatalog.displayID:
            displayStage
        case FlagshipCatalog.audioID:
            audioStage
        case FlagshipCatalog.powerID:
            powerStage
        case FlagshipCatalog.windowID:
            windowStage
        case FlagshipCatalog.meetingID:
            meetingStage
        case FlagshipCatalog.inputID:
            inputStage
        case FlagshipCatalog.devportsID:
            devPortsStage
        case FlagshipCatalog.autoFolderID, FlagshipCatalog.expanderID, FlagshipCatalog.soulverID,
             FlagshipCatalog.presenterID, FlagshipCatalog.wellnessID, FlagshipCatalog.timeTrackID,
             FlagshipCatalog.netGuardID, FlagshipCatalog.linkRouterID, FlagshipCatalog.pdfStudioID,
             FlagshipCatalog.mediaConvID, FlagshipCatalog.popActionsID, FlagshipCatalog.voiceNoteID,
             FlagshipCatalog.dialogJumpID:
            ExtendedStoreStageArtwork(pluginID: manifest.id, isKo: isKo)
        default:
            customStage
        }
    }

    // 1. MX Master 3 Photorealistic 3D Render + DPI & MagSpeed Badges
    private var mxMouseStage: some View {
        HStack(spacing: 14) {
            if let nsImg = MXProductArtwork.mxMaster3Image() {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 78, height: 84)
                    .shadow(color: Color.black.opacity(scheme == .dark ? 0.50 : 0.20), radius: 8, y: 4)
            } else {
                Glyph("computermouse.fill", 34)
                    .foregroundStyle(M.accent)
                    .frame(width: 72, height: 84)
            }

            VStack(alignment: .leading, spacing: 5) {
                miniChip("1500 DPI · 65%", tint: M.accent, solid: true)
                miniChip("MagSpeed · HID++", tint: M.ok, solid: false)
                miniChip(isKo ? "0.1 MB 초경량" : "0.1 MB Native", tint: M.sub, solid: false)
            }
        }
    }

    // 2. Clipboard Pro: Stacked Color Swatch + Code + Text Clips
    private var clipboardStage: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(M.accent)
                    .frame(width: 18, height: 18)
                Text("#2563EB")
                    .font(M.Fonts.mono(11))
                    .foregroundStyle(M.ink)
                Spacer()
                Text("⌘V")
                    .font(M.Fonts.mono(10))
                    .foregroundStyle(M.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(M.accent.opacity(0.15), in: Capsule())
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(cardSurface, in: M.shape(9))
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.22 : 0.06), radius: 5, y: 2)

            HStack(spacing: 8) {
                Glyph("photo.fill", 11).foregroundStyle(FlagshipPalette.indigo)
                Capsule().fill(M.ink.opacity(0.24)).frame(width: 74, height: 5)
                Spacer()
                Text("OCR")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(M.ok)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(cardSurface.opacity(0.82), in: M.shape(8))
            .scaleEffect(0.95)
        }
        .frame(maxWidth: 230)
    }

    // 3. System Monitor: Live CPU Waveform + Telemetry Chips
    private var statsStage: some View {
        VStack(spacing: 7) {
            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Text("CPU").font(.system(size: 10, weight: .semibold)).foregroundStyle(M.sub)
                    Text("28%").font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(M.ink)
                }
                HStack(spacing: 5) {
                    Text("RAM").font(.system(size: 10, weight: .semibold)).foregroundStyle(M.sub)
                    Text("46%").font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(M.ok)
                }
                Spacer()
                miniChip("14W", tint: FlagshipPalette.amber, solid: false)
            }

            Canvas { ctx, size in
                let vals: [CGFloat] = [0.28, 0.34, 0.30, 0.48, 0.42, 0.62, 0.55, 0.72, 0.46, 0.52]
                var p = Path()
                for (i, v) in vals.enumerated() {
                    let x = size.width * CGFloat(i) / CGFloat(vals.count - 1)
                    let y = size.height * (1.0 - v)
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                var area = p
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: 0, y: size.height))
                area.closeSubpath()
                ctx.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [M.accent.opacity(0.35), M.accent.opacity(0.02)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                ctx.stroke(p, with: .color(M.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 36)
        }
        .padding(.horizontal, 6)
    }

    // 4. Deep Cleaner: Radial Sunburst Donut + Reclaimed Space
    private var cleanerStage: some View {
        HStack(spacing: 16) {
            ZStack {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r: CGFloat = 26
                    let segments: [(Double, Double, Color)] = [
                        (-90, 35, M.accent),
                        (42, 130, FlagshipPalette.cyan),
                        (137, 205, FlagshipPalette.indigo),
                        (212, 263, FlagshipPalette.amber)
                    ]
                    for (s, e, color) in segments {
                        var arc = Path()
                        arc.addArc(center: c, radius: r, startAngle: .degrees(s), endAngle: .degrees(e), clockwise: false)
                        ctx.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: 8.0, lineCap: .round))
                    }
                }
                .frame(width: 68, height: 68)

                Text("-24G")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(M.ink)
            }

            VStack(alignment: .leading, spacing: 5) {
                miniChip("Xcode Cache · 14 GB", tint: M.accent, solid: false)
                miniChip("Homebrew · 6.2 GB", tint: FlagshipPalette.amber, solid: false)
            }
        }
    }

    // 5. Capture & Vision OCR: Viewfinder Frame + OCR Badge
    private var captureStage: some View {
        ZStack {
            Canvas { ctx, size in
                let rect = CGRect(x: 24, y: 4, width: size.width - 48, height: size.height - 8)
                let len: CGFloat = 14
                var corners = Path()
                // Top-Left
                corners.move(to: CGPoint(x: rect.minX, y: rect.minY + len))
                corners.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                corners.addLine(to: CGPoint(x: rect.minX + len, y: rect.minY))
                // Top-Right
                corners.move(to: CGPoint(x: rect.maxX - len, y: rect.minY))
                corners.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                corners.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + len))
                // Bottom-Left
                corners.move(to: CGPoint(x: rect.minX, y: rect.maxY - len))
                corners.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                corners.addLine(to: CGPoint(x: rect.minX + len, y: rect.maxY))
                // Bottom-Right
                corners.move(to: CGPoint(x: rect.maxX - len, y: rect.maxY))
                corners.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                corners.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - len))
                ctx.stroke(corners, with: .color(accent), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }

            HStack(spacing: 8) {
                miniChip("OCR 0.3s", tint: accent, solid: true)
                miniChip("-72% WebP", tint: M.ok, solid: false)
            }
        }
    }

    // 6. Notch Hub & File Shelf: Iconic Black Notch Island + Dragged File Tiles
    private var shelfStage: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(M.accent)
                    .frame(width: 16, height: 16)
                HStack(spacing: 2.5) {
                    ForEach([7.0, 13.0, 9.0, 14.0, 8.0], id: \.self) { h in
                        Capsule().fill(Color.white.opacity(0.88)).frame(width: 2.5, height: h)
                    }
                }
                Spacer(minLength: 8)
                Glyph("music.note", 11).foregroundStyle(Color.white.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .frame(width: 168, height: 28)
            .background(Color.black, in: Capsule())
            .shadow(color: Color.black.opacity(0.28), radius: 6, y: 2)

            HStack(spacing: 8) {
                fileChip("Design.fig", icon: "doc.fill")
                fileChip("Demo.mp4", icon: "film.fill")
            }
        }
    }

    // 7. Display DDC Pro: External Studio Display + Brightness Bar
    private var displayStage: some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [M.accent.opacity(0.75), FlagshipPalette.cyan.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 126, height: 64)

                HStack(spacing: 6) {
                    Glyph("sun.max.fill", 12).foregroundStyle(.white)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.32)).frame(width: 62, height: 5)
                        Capsule().fill(Color.white).frame(width: 48, height: 5)
                    }
                    Text("78%").font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.28), in: Capsule())
            }
            RoundedRectangle(cornerRadius: 2).fill(M.sub.opacity(0.45)).frame(width: 24, height: 6)
            Capsule().fill(M.sub.opacity(0.35)).frame(width: 54, height: 3.5)
        }
    }

    // 8. Audio Mixer Pro: Vibrant 7-Band Vertical EQ Bars
    private var audioStage: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array([0.42, 0.78, 0.62, 0.94, 0.56, 0.82, 0.48].enumerated()), id: \.offset) { idx, level in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(idx % 2 == 0 ? FlagshipPalette.amber : M.accent)
                        .frame(width: 11, height: max(12, 66 * level))
                }
                .frame(width: 11, height: 68)
                .background(M.over, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 5) {
                miniChip("EQ 10-Band", tint: FlagshipPalette.amber, solid: false)
                miniChip("AirPods Fix", tint: M.accent, solid: false)
            }
            .padding(.leading, 6)
        }
    }

    // 9. Power & Battery Guard: 80% Charge Limit Gauge
    private var powerStage: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(cardSurface)
                        .frame(width: 132, height: 38)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(M.ok)
                        .frame(width: 102, height: 30)
                        .padding(.leading, 4)
                    HStack {
                        Text("80% LIMIT")
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.leading, 12)
                        Spacer()
                    }
                    .frame(width: 132)
                }
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(M.sub.opacity(0.45))
                    .frame(width: 5, height: 14)
            }
            HStack(spacing: 8) {
                miniChip("18W Sailing", tint: M.ok, solid: false)
                miniChip(isKo ? "잠자기 방지" : "Keep Awake", tint: M.accent, solid: false)
            }
        }
    }

    // 10. Window Studio: Crisp Split-Screen Snap Geometry
    private var windowStage: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 3) {
                    Circle().fill(M.danger.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(M.warn.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(M.ok.opacity(0.8)).frame(width: 5, height: 5)
                }
                Spacer()
                Text("1/2")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .padding(8)
            .frame(width: 92, height: 68, alignment: .topLeading)
            .background(M.primaryFill, in: M.shape(10))

            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(cardSurface)
                    .frame(width: 82, height: 31)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(cardSurface.opacity(0.82))
                    .frame(width: 82, height: 31)
            }
        }
    }

    // 11. Calendar, Meeting & Focus: Pomodoro Arc + Live Join Pill
    private var meetingStage: some View {
        HStack(spacing: 14) {
            ZStack {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r: CGFloat = 28
                    var bg = Path()
                    bg.addArc(center: c, radius: r, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
                    ctx.stroke(bg, with: .color(M.over), style: StrokeStyle(lineWidth: 6.5))
                    var fg = Path()
                    fg.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(165), clockwise: false)
                    ctx.stroke(fg, with: .color(FlagshipPalette.indigo), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
                }
                .frame(width: 68, height: 68)
                Text("25:00")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(M.ink)
            }
            VStack(alignment: .leading, spacing: 6) {
                miniChip(isKo ? "5분 후 미팅" : "Meeting in 5m", tint: FlagshipPalette.indigo, solid: true)
                miniChip("Zoom · Meet", tint: M.sub, solid: false)
            }
        }
    }

    // 12. Input Source Pro: Caret Floating 한/A Badge
    private var inputStage: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("한")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 30)
                    .background(M.primaryFill, in: M.shape(9))
                Glyph("arrow.left.arrow.right", 11).foregroundStyle(M.sub)
                Text("A")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(M.ink)
                    .frame(width: 34, height: 30)
                    .background(cardSurface, in: M.shape(9))
            }
            HStack(spacing: 5) {
                Capsule().fill(M.ink.opacity(0.28)).frame(width: 56, height: 5)
                RoundedRectangle(cornerRadius: 1).fill(M.accent).frame(width: 2, height: 14)
                Capsule().fill(M.ink.opacity(0.14)).frame(width: 34, height: 5)
            }
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(cardSurface, in: M.shape(8))
        }
    }

    // 13. DevOps Ports & Docker: Live Port Chips
    private var devPortsStage: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                portBadge(":3000", proc: "vite")
                portBadge(":8080", proc: "api")
            }
            HStack(spacing: 7) {
                portBadge(":5432", proc: "pg")
                miniChip("Docker OK", tint: FlagshipPalette.indigo, solid: true)
            }
        }
    }

    // Custom / AI Module Stage
    private var customStage: some View {
        VStack(spacing: 8) {
            Glyph(manifest.iconSymbol, 28)
                .foregroundStyle(accent)
                .frame(width: 54, height: 54)
                .background(cardSurface, in: M.shape(16))
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.25 : 0.06), radius: 8, y: 3)
            miniChip(isKo ? "커스텀 모듈" : "Custom Plugin", tint: accent, solid: false)
        }
    }

    // MARK: - Stage Micro-Primitives

    private var cardSurface: Color {
        scheme == .dark ? M.tint(0x1E2940) : Color.white
    }

    private func miniChip(_ text: String, tint: Color, solid: Bool) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(solid ? .white : M.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(solid ? tint : cardSurface.opacity(0.92), in: Capsule())
            .lineLimit(1)
    }

    private func fileChip(_ name: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Glyph(icon, 10).foregroundStyle(M.accent)
            Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(M.ink)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(cardSurface, in: M.shape(8))
    }

    private func portBadge(_ port: String, proc: String) -> some View {
        HStack(spacing: 5) {
            Text(port)
                .font(M.Fonts.mono(10.5))
                .fontWeight(.bold)
                .foregroundStyle(M.accent)
            Text(proc)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(M.sub)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(cardSurface, in: M.shape(8))
    }
}

// MARK: - Compact Store Spotlight Hero (Featured Module Highlight)

struct StoreSpotlightHero: View {
    let entry: MarketplaceEntry
    let meta: LocalizedModuleMeta
    let installed: Bool
    let isKo: Bool
    let onOpen: () -> Void
    let onInstall: () -> Void
    let onInspect: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Text(isKo ? "추천 플래그십" : "FEATURED")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(M.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(M.accent.opacity(0.15), in: Capsule())

                    if let rep = StoreCardCopy.replacesShort(for: entry.manifest, isKo: isKo) {
                        Text(rep)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(M.sub)
                    }
                }

                Text(meta.name)
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)

                Text(StoreCardCopy.tagline(for: entry.id, isKo: isKo, fallback: meta.subtitle))
                    .font(.system(size: 13))
                    .foregroundStyle(M.sub)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if installed {
                        Action("arrow.up.right", isKo ? "열기" : "Open", kind: .primary, action: onOpen)
                    } else {
                        Action("arrow.down.circle", isKo ? "무료 설치" : "Install", kind: .primary, action: onInstall)
                    }
                    Action("info.circle", isKo ? "상세 보기" : "Details", kind: .soft, action: onInspect)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            StoreCardVisualStage(manifest: entry.manifest, isKo: isKo, height: 122)
                .frame(width: 260)
                .clipShape(M.shape(14))
        }
        .padding(18)
        .background(
            M.shape(18)
                .fill(
                    LinearGradient(
                        colors: scheme == .dark
                            ? [M.tint(0x182542), M.tint(0x131B2E)]
                            : [M.tint(0xEDF4FF), Color.white],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.18 : 0.055), radius: 12, y: 4)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onInspect)
    }
}
