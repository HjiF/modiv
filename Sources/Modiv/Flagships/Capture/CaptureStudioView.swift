import AppKit
import ImageIO
import ModivBrokers
import ModivCore
import SwiftUI
import UniformTypeIdentifiers

/// #4 캡처·OCR·미디어 최적화 공식 네이티브 플래그십 모듈 계약 구현.
@MainActor
public struct CaptureFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.captureID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(CaptureStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(CapturePopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let stats = MediaOptimizerBroker.shared.statsSnapshot()
        if stats.totalSavedBytes > 0 {
            let pct = Int(stats.overallSavingsPercent.rounded())
            return "OCR · -\(pct)%"
        }
        return "Capture"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        VisionCaptureBroker.shared.estimatedMemoryBytes() + MediaOptimizerBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let autoClip = (try? host.vault.getKV(pluginID: Self.pluginID, key: "auto_optimize_clipboard")) == "true"
        let watchPath = (try? host.vault.getKV(pluginID: Self.pluginID, key: "watch_folder")) ?? ""
        let presetRaw = (try? host.vault.getKV(pluginID: Self.pluginID, key: "optimizer_preset")) ?? OptimizationPreset.balanced.rawValue
        let preset = OptimizationPreset(rawValue: presetRaw) ?? .balanced
        let backupDir = try? host.vault.safeVaultFileURL(pluginID: Self.pluginID, bucket: "cache", relativePath: "originals")

        if autoClip {
            MediaOptimizerBroker.shared.startClipboardMonitor(
                owner: Self.pluginID,
                preset: preset,
                backupDirectory: backupDir
            )
        }
        if !watchPath.isEmpty {
            let url = URL(fileURLWithPath: watchPath)
            MediaOptimizerBroker.shared.startWatchingFolder(url, preset: preset, backupDirectory: backupDir)
        }
    }

    public func suspend() {
        MediaOptimizerBroker.shared.stopClipboardMonitor()
        MediaOptimizerBroker.shared.stopWatchingFolder()
        OverlayPanelManager.shared.hide(slot: .captureHUD)
    }

    public func teardown() {
        suspend()
        VisionCaptureBroker.shared.clearRuntimeCache()
        MediaOptimizerBroker.shared.clearHistory()
    }
}

private enum CaptureStudioTab: String, CaseIterable, Hashable {
    case gallery
    case annotator
    case ocrColor
    case optimizer

    func label(isKo: Bool) -> String {
        switch self {
        case .gallery: return isKo ? "캡처 갤러리" : "Gallery"
        case .annotator: return isKo ? "주석 캔버스" : "Annotator"
        case .ocrColor: return isKo ? "OCR · 스포이드" : "OCR & Color"
        case .optimizer: return isKo ? "미디어 최적화" : "Optimizer"
        }
    }
}

private struct OCRHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let timestamp: Date
    let text: String
    let barcodes: [String]
}

struct CaptureStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: CaptureStudioTab = .gallery
    @State private var captures: [CaptureRecord] = []
    @State private var selectedCaptureID: UUID?
    @State private var loadedAnnotatorImage: CGImage?
    @State private var ocrEntries: [OCRHistoryEntry] = []
    @State private var sampledColors: [SampledColor] = []
    @State private var optimizationRecords: [OptimizationRecord] = []
    @State private var optimizationStats = MediaOptimizerBroker.shared.statsSnapshot()

    @State private var hideDesktopOnCapture: Bool = false
    @State private var joinOCRLines: Bool = false
    @State private var autoOptimizeClipboard: Bool = false
    @State private var watchFolderPath: String = ""
    @State private var optimizerPreset: OptimizationPreset = .balanced
    @State private var isCapturing: Bool = false
    @State private var screenRecordingGranted: Bool = PermissionCenter.shared.isGranted(.screenRecording)
    @State private var windows: [ShareableWindowSummary] = []

    private var isKo: Bool { appState.lang == .ko }
    private let pluginID = FlagshipCatalog.captureID

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if !screenRecordingGranted {
                    FlagshipPermissionBanner(kind: .screenRecording, lang: appState.lang) {
                        screenRecordingGranted = PermissionCenter.shared.isGranted(.screenRecording)
                    }
                }

                quickLauncherBar

                HStack(spacing: 10) {
                    FlagshipTabBar(items: CaptureStudioTab.allCases, selection: $tab) { item in
                        item.label(isKo: isKo)
                    }
                    Spacer(minLength: 6)
                    if availableWidth >= 760 {
                        StatusPill(label: isKo ? "온디바이스" : "On-Device", tone: .accent)
                    }
                    Primary(title: isKo ? "영역 캡처" : "Capture Area", icon: "viewfinder.circle.fill") {
                        triggerCapture(mode: .area)
                    }
                    .disabled(isCapturing)
                }

                switch tab {
                case .gallery:
                    galleryTabView
                case .annotator:
                    CaptureAnnotatorView(
                        sourceImage: loadedAnnotatorImage,
                        lang: appState.lang,
                        onExportPNG: { pngData, cgImg in
                            saveCapturedImage(pngData: pngData, image: cgImg, mode: .area, ocr: nil)
                            appState.showToast(isKo ? "주석 합성 PNG를 복사하고 볼트에 저장했습니다." : "Exported annotated PNG to clipboard and vault.")
                        },
                        onPinToScreen: { cgImg in
                            pinImageToScreen(cgImg)
                        }
                    )
                case .ocrColor:
                    ocrAndColorTabView
                case .optimizer:
                    optimizerTabView
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            loadPersistedState()
            refreshWindows()
        }
    }

    // MARK: - One-Click Capture Bar

    private var quickLauncherBar: some View {
        FlagshipSectionCard(
            title: isKo ? "원클릭 캡처 · 추출 바" : "One-Click Capture & Extraction",
            icon: "camera.viewfinder",
            tint: FlagshipPalette.rose,
            padding: 14,
            radius: 15
        ) {
            VStack(alignment: .leading, spacing: 10) {
                FlowChipLayout(spacing: 8, rowSpacing: 8) {
                    Action("rectangle.dashed", isKo ? "영역 캡처" : "Area", kind: .selected) {
                        triggerCapture(mode: .area)
                    }
                    Action("macwindow", isKo ? "창 캡처" : "Window", kind: .soft) {
                        triggerCapture(mode: .window)
                    }
                    Action("rectangle.inset.filled", isKo ? "전체 화면" : "Full Screen", kind: .soft) {
                        triggerFullScreenCapture(delaySeconds: 0)
                    }
                    Action("timer", isKo ? "3초 타이머" : "3s Timer", kind: .soft) {
                        triggerFullScreenCapture(delaySeconds: 3)
                    }
                    Action("text.viewfinder", isKo ? "OCR · QR 스냅" : "Snap OCR / QR", kind: .selected) {
                        triggerCapture(mode: .ocrArea)
                    }
                    Action("eyedropper.halffull", isKo ? "화면 스포이드" : "Color Loupe", kind: .soft) {
                        triggerColorSampler()
                    }
                    Action("doc.on.clipboard", isKo ? "클립보드 OCR" : "Clipboard OCR", kind: .soft) {
                        runClipboardOCR()
                    }
                    Action("arrow.down.right.and.arrow.up.left", isKo ? "클립보드 압축" : "Compress Clip", kind: .soft) {
                        optimizeClipboardNow()
                    }
                }

                FlagshipToggleRow(
                    icon: "eye.slash",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "캡처 전 바탕화면 아이콘 일시 숨김" : "Hide Desktop Icons During Capture",
                    subtitle: isKo
                        ? "UF_HIDDEN 비파괴 숨김 후 캡처 종료 시 자동 복원합니다."
                        : "Non-destructive UF_HIDDEN hide while capturing, restored immediately.",
                    isOn: $hideDesktopOnCapture
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "hide_desktop_on_capture", value: next ? "true" : "false")
                }
            }
        }
    }

    // MARK: - Gallery Tab

    private var galleryTabView: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !windows.isEmpty {
                FlagshipSectionCard(
                    title: isKo ? "열린 창 바로 캡처 (ScreenCaptureKit)" : "Capture Specific Window",
                    icon: "macwindow.on.rectangle",
                    tint: FlagshipPalette.primary,
                    padding: 14,
                    radius: 15
                ) {
                    FlowChipLayout(spacing: 6, rowSpacing: 6) {
                        ForEach(windows.prefix(8)) { win in
                            Button {
                                captureSpecificWindow(win)
                            } label: {
                                HStack(spacing: 6) {
                                    AppGlyph(bundle: win.bundleID, size: 15)
                                    Text(win.ownerName)
                                        .font(M.Fonts.label)
                                        .foregroundStyle(M.ink)
                                        .lineLimit(1)
                                    Text(verbatim: "\(win.width)×\(win.height)")
                                        .font(M.Fonts.metric)
                                        .foregroundStyle(M.sub)
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(M.over, in: M.shape(9))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if captures.isEmpty {
                FlagshipEmptyState(
                    icon: "photo.on.rectangle.angled",
                    title: isKo ? "최근 캡처가 아직 없습니다" : "No Recent Captures Yet",
                    subtitle: isKo
                        ? "영역·창·전체화면 캡처를 실행하면 볼트에 격리 저장되고 주석·화면 핀·OCR을 원클릭으로 이어갈 수 있습니다."
                        : "Captured screenshots are stored in your isolated vault for annotation, pinning, and OCR.",
                    actionTitle: isKo ? "영역 캡처 시작" : "Capture Area",
                    actionIcon: "viewfinder"
                ) {
                    triggerCapture(mode: .area)
                }
            } else {
                let cols = availableWidth < 680
                    ? [GridItem(.flexible(minimum: 0), spacing: 10)]
                    : [GridItem(.flexible(minimum: 0), spacing: 10), GridItem(.flexible(minimum: 0), spacing: 10)]

                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(captures) { rec in
                        captureCard(rec)
                    }
                }
            }
        }
    }

    private func captureCard(_ rec: CaptureRecord) -> some View {
        let img = loadCGImage(for: rec)
        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                if let img {
                    Image(decorative: img, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 140)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(M.shape(11))
                } else {
                    M.shape(11)
                        .fill(M.over)
                        .frame(height: 140)
                        .overlay(Glyph("photo", 24).foregroundStyle(M.quiet))
                }
                StatusPill(label: "\(rec.width)×\(rec.height)", tone: .neutral)
                    .padding(8)
            }

            HStack(spacing: 6) {
                Text(M.formatBytes(Int64(rec.byteSize)))
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.ink)
                Text("·")
                    .foregroundStyle(M.quiet)
                Text(rec.createdAt.formatted(date: .omitted, time: .shortened))
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.sub)
                Spacer()
                if let text = rec.ocrText, !text.isEmpty {
                    StatusPill(label: "OCR", tone: .ok)
                }
            }

            HStack(spacing: 6) {
                Action("pencil.tip", isKo ? "주석" : "Annotate", kind: .selected) {
                    if let img {
                        selectedCaptureID = rec.id
                        loadedAnnotatorImage = img
                        tab = .annotator
                    }
                }
                Action("pin.fill", isKo ? "핀" : "Pin", kind: .soft) {
                    if let img {
                        pinImageToScreen(img)
                    }
                }
                Tool("text.viewfinder", isKo ? "OCR 추출" : "Run OCR", side: 28) {
                    if let img { runOCR(on: img, recordID: rec.id) }
                }
                Tool("doc.on.doc", isKo ? "PNG 복사" : "Copy PNG", side: 28) {
                    if let data = try? host.vault.readVaultData(pluginID: pluginID, bucket: "data", relativePath: rec.relativePath) {
                        VisionCaptureBroker.shared.copyPNGToClipboard(data)
                        appState.showToast(isKo ? "이미지를 클립보드에 복사했습니다." : "Copied capture PNG.")
                    }
                }
                Spacer(minLength: 2)
                Tool("trash", isKo ? "삭제" : "Delete", side: 28) {
                    deleteCapture(rec)
                }
            }
        }
        .padding(12)
        .elevatedCard(15)
    }

    // MARK: - OCR, QR & Color Loupe Tab

    private var ocrAndColorTabView: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "화면 스포이드 · 색상 토큰 (HEX / RGB / OKLCH / SwiftUI)" : "Screen Color Loupe (HEX / RGB / OKLCH / SwiftUI)",
                icon: "eyedropper.halffull",
                tint: FlagshipPalette.rose
            ) {
                HStack(spacing: 8) {
                    Primary(title: isKo ? "화면 색상 추출" : "Pick Screen Color", icon: "eyedropper") {
                        triggerColorSampler()
                    }
                    Spacer()
                    StatusPill(
                        label: isKo ? "\(sampledColors.count)개 보관" : "\(sampledColors.count) saved",
                        tone: .neutral
                    )
                }

                if sampledColors.isEmpty {
                    Text(isKo ? "스포이드로 화면의 픽셀을 찍으면 HEX·RGB·OKLCH·SwiftUI 코드가 자동 생성됩니다." : "Sample any screen pixel to copy HEX, RGB, OKLCH, or SwiftUI Color.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                } else {
                    VStack(spacing: 8) {
                        ForEach(sampledColors.prefix(8)) { sample in
                            colorTokenRow(sample)
                        }
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "Vision 온디바이스 OCR · QR 함" : "On-Device Vision OCR & QR Inbox",
                icon: "text.viewfinder",
                tint: FlagshipPalette.primary
            ) {
                FlagshipToggleRow(
                    icon: "text.alignleft",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "줄바꿈 합치기 (단일 문단)" : "Join Line Breaks",
                    subtitle: isKo ? "PDF·슬라이드 여러 줄 텍스트를 한 문장으로 이어 붙입니다." : "Merge multi-line OCR text into a single paragraph.",
                    isOn: $joinOCRLines
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "join_ocr_lines", value: next ? "true" : "false")
                }

                if ocrEntries.isEmpty {
                    Text(isKo ? "OCR 스냅 또는 클립보드 OCR을 실행하면 한/영 텍스트와 QR 코드가 여기에 쌓입니다." : "Run Snap OCR or Clipboard OCR to collect extracted text and QR payloads.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                } else {
                    ForEach(ocrEntries.prefix(10)) { entry in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                StatusPill(
                                    label: isKo ? "\(entry.text.count)자" : "\(entry.text.count) chars",
                                    icon: "doc.plaintext",
                                    tone: .accent
                                )
                                ForEach(entry.barcodes, id: \.self) { code in
                                    Button {
                                        copyText(code)
                                        if let url = URL(string: code), url.scheme?.hasPrefix("http") == true {
                                            NSWorkspace.shared.open(url)
                                        }
                                    } label: {
                                        StatusPill(label: "QR: \(String(code.prefix(24)))", icon: "qrcode", tone: .ok)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Spacer()
                                Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                    .font(M.Fonts.metric)
                                    .foregroundStyle(M.sub)
                                Tool("doc.on.doc", isKo ? "복사" : "Copy", side: 24) {
                                    copyText(entry.text)
                                }
                            }
                            if !entry.text.isEmpty {
                                Text(entry.text)
                                    .font(M.Fonts.body)
                                    .foregroundStyle(M.ink)
                                    .lineLimit(5)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(12)
                        .background(M.over, in: M.shape(12))
                    }
                }
            }
        }
    }

    private func colorTokenRow(_ sample: SampledColor) -> some View {
        HStack(spacing: 10) {
            M.shape(9)
                .fill(Color(red: sample.r, green: sample.g, blue: sample.b))
                .frame(width: 34, height: 34)
                .shadow(color: Color.black.opacity(0.12), radius: 3, y: 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(sample.hexString)
                    .font(M.Fonts.mono(12.5))
                    .foregroundStyle(M.ink)
                Text("\(sample.rgbString)  ·  \(sample.oklchString)")
                    .font(M.Fonts.mono(10.5))
                    .foregroundStyle(M.sub)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            FlowChipLayout(spacing: 5, rowSpacing: 5) {
                Action("", "HEX", kind: .soft) { copyText(sample.hexString) }
                Action("", "RGB", kind: .soft) { copyText(sample.rgbString) }
                Action("", "OKLCH", kind: .soft) { copyText(sample.oklchString) }
                Action("", "SwiftUI", kind: .soft) { copyText(sample.swiftUIString) }
            }
            .frame(maxWidth: 260)
        }
        .padding(10)
        .background(M.over, in: M.shape(12))
    }

    // MARK: - Media Optimizer Tab

    private var optimizerTabView: some View {
        let kpiCols = availableWidth < 600
            ? [GridItem(.flexible(minimum: 0), spacing: 10)]
            : Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 3)

        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: kpiCols, spacing: 10) {
                FlagshipKPITile(
                    icon: "arrow.down.circle.fill",
                    tint: FlagshipPalette.secondary,
                    title: isKo ? "누적 절감 용량" : "Total Saved",
                    value: M.formatBytes(optimizationStats.totalSavedBytes),
                    subtitle: isKo ? "원본 1클릭 복원 지원" : "1-click restore backed"
                )
                FlagshipKPITile(
                    icon: "percent",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "평균 압축률" : "Avg Reduction",
                    value: String(format: "%.1f%%", optimizationStats.overallSavingsPercent),
                    subtitle: isKo ? "화질 체감 손실 최소화" : "High-efficiency ImageIO",
                    progress: optimizationStats.overallSavingsPercent
                )
                FlagshipKPITile(
                    icon: "doc.zipper",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "최적화 완료" : "Optimized Items",
                    value: "\(optimizationStats.totalItems)",
                    subtitle: "PNG · JPEG · HEIC · PDF · GIF"
                )
            }

            FlagshipSectionCard(
                title: isKo ? "자동 최적화 규칙 · 파일 / GIF 변환" : "Auto-Optimization Rules & File / GIF Tools",
                icon: "wand.and.stars",
                tint: FlagshipPalette.indigo
            ) {
                ModivSegmentedControl(items: OptimizationPreset.allCases, selection: $optimizerPreset) { preset in
                    switch preset {
                    case .lossless: return isKo ? "무손실 우선" : "Lossless"
                    case .balanced: return isKo ? "균형 (권장)" : "Balanced"
                    case .compact: return isKo ? "고압축" : "Compact"
                    }
                }
                .onChange(of: optimizerPreset) { _, next in
                    try? host.vault.setKV(pluginID: pluginID, key: "optimizer_preset", value: next.rawValue)
                }

                FlagshipToggleRow(
                    icon: "doc.on.clipboard.fill",
                    tint: FlagshipPalette.primary,
                    title: isKo ? "클립보드 이미지 자동 최적화" : "Auto-Optimize Clipboard Images",
                    subtitle: isKo ? "복사한 스크린샷의 메타데이터 제거 및 무손실·고효율 압축" : "Automatically compress newly copied screenshots.",
                    isOn: $autoOptimizeClipboard
                ) { next in
                    try? host.vault.setKV(pluginID: pluginID, key: "auto_optimize_clipboard", value: next ? "true" : "false")
                    if next {
                        MediaOptimizerBroker.shared.startClipboardMonitor(
                            owner: pluginID,
                            preset: optimizerPreset,
                            backupDirectory: originalsBackupDirectory()
                        ) { _ in
                            DispatchQueue.main.async { refreshOptimizationState() }
                        }
                    } else {
                        MediaOptimizerBroker.shared.stopClipboardMonitor()
                    }
                }

                HStack(spacing: 8) {
                    Action("folder.badge.gearshape", watchFolderPath.isEmpty ? (isKo ? "감시 폴더 지정 (FSEvents)" : "Choose Watch Folder") : URL(fileURLWithPath: watchFolderPath).lastPathComponent, kind: .selected) {
                        chooseWatchFolder()
                    }
                    if !watchFolderPath.isEmpty {
                        Tool("xmark", isKo ? "감시 해제" : "Stop Watching", side: 28) {
                            watchFolderPath = ""
                            try? host.vault.setKV(pluginID: pluginID, key: "watch_folder", value: "")
                            MediaOptimizerBroker.shared.stopWatchingFolder()
                        }
                    }
                    Spacer()
                    Action("doc.badge.plus", isKo ? "이미지·PDF 압축" : "Optimize File", kind: .soft) {
                        pickAndOptimizeFile()
                    }
                    Action("film", isKo ? "MP4 -> GIF" : "MP4 -> GIF", kind: .soft) {
                        pickVideoToGIF()
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "최적화 이력 (원본 1클릭 복원)" : "Optimization History (1-Click Restore)",
                icon: "clock.arrow.circlepath",
                tint: FlagshipPalette.secondary
            ) {
                if optimizationRecords.isEmpty {
                    Text(isKo ? "이미지·PDF를 최적화하거나 MP4를 GIF로 변환하면 절감 바이트와 원본 복원 버튼이 표시됩니다." : "Optimize an image/PDF or convert video to GIF to track byte savings.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                } else {
                    VStack(spacing: 8) {
                        ForEach(optimizationRecords.prefix(15)) { rec in
                            HStack(spacing: 10) {
                                StatusPill(label: rec.format.rawValue.uppercased(), tone: .accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rec.sourceName)
                                        .font(M.Fonts.label)
                                        .foregroundStyle(M.ink)
                                        .lineLimit(1)
                                    Text("\(M.formatBytes(Int64(rec.originalBytes))) -> \(M.formatBytes(Int64(rec.optimizedBytes))) (-\(String(format: "%.1f%%", rec.savingsPercent)))")
                                        .font(M.Fonts.metric)
                                        .foregroundStyle(M.sub)
                                }
                                Spacer()
                                if rec.restored {
                                    StatusPill(label: isKo ? "복원됨" : "Restored", tone: .neutral)
                                } else if rec.originalBackupPath != nil {
                                    Action("arrow.uturn.backward", isKo ? "원본 복원" : "Restore", kind: .soft) {
                                        if MediaOptimizerBroker.shared.restoreOriginal(recordID: rec.id) {
                                            refreshOptimizationState()
                                            appState.showToast(isKo ? "원본 파일을 복원했습니다." : "Restored original media.")
                                        }
                                    }
                                }
                            }
                            .padding(10)
                            .background(M.over, in: M.shape(11))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions & Vault Persistence

    private func triggerCapture(mode: CaptureMode) {
        isCapturing = true
        let hideDesk = hideDesktopOnCapture
        let join = joinOCRLines
        Task {
            let output = await VisionCaptureBroker.shared.captureInteractive(
                mode: mode,
                hideDesktop: hideDesk,
                joinOCRLines: join
            )
            await MainActor.run {
                isCapturing = false
                guard let output else { return }
                saveCapturedImage(pngData: output.pngData, image: output.image, mode: output.mode, ocr: output.ocr)
                if let ocr = output.ocr {
                    appendOCREntry(ocr)
                    tab = .ocrColor
                    appState.showToast(isKo ? "OCR 추출 완료(\(ocr.text.count)자) · 클립보드 복사됨" : "OCR extracted (\(ocr.text.count) chars) to clipboard.")
                } else {
                    loadedAnnotatorImage = output.image
                    appState.showToast(isKo ? "캡처 완료 (\(output.width)×\(output.height))" : "Captured \(output.width)×\(output.height).")
                }
            }
        }
    }

    private func triggerFullScreenCapture(delaySeconds: Int) {
        isCapturing = true
        let hideDesk = hideDesktopOnCapture
        Task {
            let output = await VisionCaptureBroker.shared.captureFullScreen(
                delaySeconds: delaySeconds,
                hideDesktop: hideDesk
            )
            await MainActor.run {
                isCapturing = false
                guard let output else { return }
                saveCapturedImage(pngData: output.pngData, image: output.image, mode: output.mode, ocr: nil)
                loadedAnnotatorImage = output.image
                appState.showToast(isKo ? "전체 화면 캡처 완료" : "Full-screen capture saved.")
            }
        }
    }

    private func captureSpecificWindow(_ win: ShareableWindowSummary) {
        isCapturing = true
        let hideDesk = hideDesktopOnCapture
        Task {
            let output = await VisionCaptureBroker.shared.captureWindow(
                windowID: win.windowID,
                includeShadow: true,
                hideDesktop: hideDesk
            )
            await MainActor.run {
                isCapturing = false
                guard let output else { return }
                saveCapturedImage(pngData: output.pngData, image: output.image, mode: .window, ocr: nil)
                loadedAnnotatorImage = output.image
                appState.showToast(isKo ? "\(win.ownerName) 창 캡처 완료" : "Captured \(win.ownerName).")
            }
        }
    }

    private func triggerColorSampler() {
        VisionCaptureBroker.shared.sampleScreenColor { picked in
            guard let picked else { return }
            DispatchQueue.main.async {
                sampledColors.removeAll { $0.hexString == picked.hexString }
                sampledColors.insert(picked, at: 0)
                if sampledColors.count > 24 { sampledColors = Array(sampledColors.prefix(24)) }
                persistJSON(sampledColors, key: "sampled_colors_json")
                copyText(picked.hexString)
                tab = .ocrColor
                appState.showToast(isKo ? "색상 \(picked.hexString) 복사됨" : "Copied \(picked.hexString).")
            }
        }
    }

    private func runClipboardOCR() {
        let res = VisionCaptureBroker.shared.ocrClipboard(joinLines: joinOCRLines)
        guard (res["ok"] as? Bool) == true else {
            appState.showToast(isKo ? "클립보드에 이미지가 없습니다." : "No image on clipboard.")
            return
        }
        let text = (res["text"] as? String) ?? ""
        let codes = (res["barcodes"] as? [String]) ?? []
        let ocr = OCRResult(text: text, lines: text.components(separatedBy: .newlines), barcodes: codes)
        appendOCREntry(ocr)
        if !text.isEmpty { copyText(text) }
        tab = .ocrColor
    }

    private func runOCR(on image: CGImage, recordID: UUID) {
        let ocr = VisionCaptureBroker.shared.recognize(cgImage: image, joinLines: joinOCRLines)
        appendOCREntry(ocr)
        if let idx = captures.firstIndex(where: { $0.id == recordID }) {
            captures[idx].ocrText = ocr.text
            captures[idx].barcodes = ocr.barcodes
            persistJSON(captures, key: "captures_index_json")
        }
        if !ocr.text.isEmpty { copyText(ocr.text) }
        tab = .ocrColor
    }

    private func optimizeClipboardNow() {
        if let res = MediaOptimizerBroker.shared.optimizeClipboardNow(
            preset: optimizerPreset,
            backupDirectory: originalsBackupDirectory()
        ) {
            refreshOptimizationState()
            appState.showToast(
                isKo
                    ? "클립보드 압축 완료 (-\(String(format: "%.1f%%", res.savingsPercent)))"
                    : "Clipboard compressed (-\(String(format: "%.1f%%", res.savingsPercent)))"
            )
        } else {
            appState.showToast(isKo ? "클립보드에 압축할 이미지가 없습니다." : "No image on clipboard to optimize.")
        }
    }

    private func chooseWatchFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            watchFolderPath = url.path
            try? host.vault.setKV(pluginID: pluginID, key: "watch_folder", value: url.path)
            MediaOptimizerBroker.shared.startWatchingFolder(
                url,
                preset: optimizerPreset,
                backupDirectory: originalsBackupDirectory()
            ) { _ in
                DispatchQueue.main.async { refreshOptimizationState() }
            }
            appState.showToast(isKo ? "감시 폴더 활성화: \(url.lastPathComponent)" : "Watching folder: \(url.lastPathComponent)")
        }
    }

    private func pickAndOptimizeFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .pdf]
        if panel.runModal() == .OK, let url = panel.url {
            if let res = MediaOptimizerBroker.shared.optimizeFile(
                at: url,
                preset: optimizerPreset,
                inPlace: true,
                backupDirectory: originalsBackupDirectory(),
                origin: "manual"
            ) {
                refreshOptimizationState()
                appState.showToast(
                    isKo
                        ? "\(url.lastPathComponent) 압축 완료 (-\(M.formatBytes(Int64(res.savedBytes))))"
                        : "Saved \(M.formatBytes(Int64(res.savedBytes))) on \(url.lastPathComponent)"
                )
            }
        }
    }

    private func pickVideoToGIF() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie, .movie]
        if panel.runModal() == .OK, let url = panel.url {
            let outURL = url.deletingPathExtension().appendingPathExtension("gif")
            Task {
                let res = await MediaOptimizerBroker.shared.convertVideoToGIF(videoURL: url, fps: 12, maxWidth: 720, outputURL: outURL)
                await MainActor.run {
                    refreshOptimizationState()
                    if let res {
                        appState.showToast(isKo ? "GIF 변환 완료 (\(M.formatBytes(Int64(res.optimizedBytes))))" : "GIF exported (\(M.formatBytes(Int64(res.optimizedBytes))))")
                    } else {
                        appState.showToast(isKo ? "GIF 변환에 실패했습니다." : "Failed to convert video to GIF.")
                    }
                }
            }
        }
    }

    private func pinImageToScreen(_ cgImage: CGImage) {
        let aspect = CGFloat(max(1, cgImage.width)) / CGFloat(max(1, cgImage.height))
        let w = min(460, max(240, CGFloat(cgImage.width) * 0.5))
        let h = min(380, max(160, w / aspect)) + 36
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let frame = CGRect(x: screen.maxX - w - 24, y: screen.maxY - h - 40, width: w, height: h)
        OverlayPanelManager.shared.show(
            slot: .captureHUD,
            frame: frame,
            appearance: appState.nsAppearance,
            activates: false,
            ignoresMouseEvents: false
        ) {
            PinnedCaptureOverlayView(image: cgImage, lang: appState.lang) {
                OverlayPanelManager.shared.hide(slot: .captureHUD)
            }
        }
        appState.showToast(isKo ? "화면에 핀 고정했습니다 (Esc로 닫기)." : "Pinned to screen (press Esc to close).")
    }

    private func saveCapturedImage(pngData: Data, image: CGImage, mode: CaptureMode, ocr: OCRResult?) {
        let id = UUID()
        let rel = "captures/cap-\(id.uuidString).png"
        guard (try? host.vault.writeVaultData(pngData, pluginID: pluginID, bucket: "data", relativePath: rel)) != nil else {
            return
        }
        let rec = CaptureRecord(
            id: id,
            mode: mode,
            width: image.width,
            height: image.height,
            relativePath: rel,
            byteSize: pngData.count,
            ocrText: ocr?.text,
            barcodes: ocr?.barcodes ?? []
        )
        captures.insert(rec, at: 0)
        if captures.count > 24 {
            captures = Array(captures.prefix(24))
        }
        selectedCaptureID = rec.id
        persistJSON(captures, key: "captures_index_json")
    }

    private func deleteCapture(_ rec: CaptureRecord) {
        if let url = try? host.vault.safeVaultFileURL(pluginID: pluginID, bucket: "data", relativePath: rec.relativePath) {
            try? FileManager.default.removeItem(at: url)
        }
        captures.removeAll { $0.id == rec.id }
        persistJSON(captures, key: "captures_index_json")
    }

    private func loadCGImage(for rec: CaptureRecord) -> CGImage? {
        guard let data = try? host.vault.readVaultData(pluginID: pluginID, bucket: "data", relativePath: rec.relativePath),
              let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private func appendOCREntry(_ ocr: OCRResult) {
        let entry = OCRHistoryEntry(id: UUID(), timestamp: Date(), text: ocr.text, barcodes: ocr.barcodes)
        ocrEntries.insert(entry, at: 0)
        if ocrEntries.count > 20 { ocrEntries = Array(ocrEntries.prefix(20)) }
        persistJSON(ocrEntries, key: "ocr_history_json")
    }

    private func originalsBackupDirectory() -> URL? {
        try? host.vault.safeVaultFileURL(pluginID: pluginID, bucket: "cache", relativePath: "originals")
    }

    private func refreshWindows() {
        Task {
            let list = await VisionCaptureBroker.shared.listShareableWindows()
            await MainActor.run { windows = list }
        }
    }

    private func refreshOptimizationState() {
        optimizationRecords = MediaOptimizerBroker.shared.recentRecords()
        optimizationStats = MediaOptimizerBroker.shared.statsSnapshot()
        persistJSON(optimizationRecords, key: "optimization_records_json")
    }

    private func copyText(_ value: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
    }

    private func persistJSON<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value), let str = String(data: data, encoding: .utf8) {
            try? host.vault.setKV(pluginID: pluginID, key: key, value: str)
        }
    }

    private func loadPersistedState() {
        hideDesktopOnCapture = (try? host.vault.getKV(pluginID: pluginID, key: "hide_desktop_on_capture")) == "true"
        joinOCRLines = (try? host.vault.getKV(pluginID: pluginID, key: "join_ocr_lines")) == "true"
        autoOptimizeClipboard = (try? host.vault.getKV(pluginID: pluginID, key: "auto_optimize_clipboard")) == "true"
        watchFolderPath = (try? host.vault.getKV(pluginID: pluginID, key: "watch_folder")) ?? ""
        if let rawPreset = try? host.vault.getKV(pluginID: pluginID, key: "optimizer_preset"),
           let parsed = OptimizationPreset(rawValue: rawPreset) {
            optimizerPreset = parsed
        }
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "captures_index_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([CaptureRecord].self, from: data) {
            captures = decoded
            if loadedAnnotatorImage == nil, let first = decoded.first {
                loadedAnnotatorImage = loadCGImage(for: first)
            }
        }
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "ocr_history_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([OCRHistoryEntry].self, from: data) {
            ocrEntries = decoded
        }
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "sampled_colors_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([SampledColor].self, from: data) {
            sampledColors = decoded
        }
        if let raw = try? host.vault.getKV(pluginID: pluginID, key: "optimization_records_json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([OptimizationRecord].self, from: data),
           MediaOptimizerBroker.shared.recentRecords().isEmpty {
            MediaOptimizerBroker.shared.loadHistory(decoded)
        }
        optimizationRecords = MediaOptimizerBroker.shared.recentRecords()
        optimizationStats = MediaOptimizerBroker.shared.statsSnapshot()
    }
}

/// OverlayPanelManager.captureHUD 슬롯에 표시되는 반투명 조절 가능 화면 핀 오버레이.
private struct PinnedCaptureOverlayView: View {
    let image: CGImage
    let lang: ResolvedLanguage
    let onClose: () -> Void
    @State private var opacity: Double = 0.96

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Glyph("pin.fill", 11).foregroundStyle(FlagshipPalette.rose)
                Text(verbatim: "\(image.width)×\(image.height)")
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.ink)
                Slider(value: $opacity, in: 0.35...1.0)
                    .tint(FlagshipPalette.rose)
                    .frame(width: 82)
                Spacer()
                Tool("doc.on.doc", lang == .ko ? "복사" : "Copy", side: 22) {
                    if let png = VisionCaptureBroker.shared.encodePNG(image) {
                        VisionCaptureBroker.shared.copyPNGToClipboard(png)
                    }
                }
                Tool("xmark", lang == .ko ? "닫기" : "Close", side: 22, action: onClose)
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)

            Image(decorative: image, scale: 1.0)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(M.shape(10))
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
        }
        .opacity(opacity)
        .crystal(.floating, 16)
    }
}

/// 메뉴바 팝오버(376x590) 전용 컴팩트 캡처·OCR·압축 제어 뷰.
struct CapturePopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var statusText: String = ""
    @State private var lastColor: SampledColor?
    @State private var stats = MediaOptimizerBroker.shared.statsSnapshot()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Glyph("viewfinder", 16)
                    .foregroundStyle(FlagshipPalette.rose)
                    .frame(width: 30, height: 30)
                    .background(FlagshipPalette.rose.opacity(0.14), in: M.shape(8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(isKo ? "캡처 · OCR · 최적화" : "Capture & OCR")
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    Text(isKo ? "절감 \(M.formatBytes(stats.totalSavedBytes))" : "Saved \(M.formatBytes(stats.totalSavedBytes))")
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.sub)
                }
                Spacer()
                StatusPill(label: String(format: "-%.0f%%", stats.overallSavingsPercent), tone: .ok)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                Action("rectangle.dashed", isKo ? "영역 캡처" : "Area Shot", kind: .primary, expand: true) {
                    Task {
                        if let out = await VisionCaptureBroker.shared.captureInteractive(mode: .area) {
                            await MainActor.run {
                                statusText = "\(out.width)×\(out.height) PNG"
                            }
                        }
                    }
                }
                Action("text.viewfinder", isKo ? "OCR 스냅" : "Snap OCR", kind: .selected, expand: true) {
                    Task {
                        if let out = await VisionCaptureBroker.shared.captureInteractive(mode: .ocrArea) {
                            await MainActor.run {
                                statusText = out.ocr?.text.prefix(48).description ?? "OCR"
                            }
                        }
                    }
                }
                Action("eyedropper.halffull", isKo ? "스포이드" : "Color Loupe", kind: .soft, expand: true) {
                    VisionCaptureBroker.shared.sampleScreenColor { col in
                        DispatchQueue.main.async {
                            lastColor = col
                            if let hex = col?.hexString {
                                let pb = NSPasteboard.general
                                pb.clearContents()
                                pb.setString(hex, forType: .string)
                                statusText = hex
                            }
                        }
                    }
                }
                Action("arrow.down.right.and.arrow.up.left", isKo ? "클립보드 압축" : "Compress Clip", kind: .soft, expand: true) {
                    if let res = MediaOptimizerBroker.shared.optimizeClipboardNow() {
                        stats = MediaOptimizerBroker.shared.statsSnapshot()
                        statusText = "-\(String(format: "%.1f%%", res.savingsPercent)) (\(M.formatBytes(Int64(res.savedBytes))))"
                    }
                }
            }

            if let col = lastColor {
                HStack(spacing: 8) {
                    M.shape(6)
                        .fill(Color(red: col.r, green: col.g, blue: col.b))
                        .frame(width: 22, height: 22)
                    Text("\(col.hexString) · \(col.oklchString)")
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.ink)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(9)
                .background(M.over, in: M.shape(10))
            }

            if !statusText.isEmpty {
                Text(statusText)
                    .font(M.Fonts.caption.monospacedDigit())
                    .foregroundStyle(M.sub)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(16))
    }
}
