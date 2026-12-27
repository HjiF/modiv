import AppKit
import ModivBrokers
import ModivCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - PDFStudioFlagshipModule (#22 PDF Squeezer + PDF Expert + PDFgear Replacement)

@MainActor
public struct PDFStudioFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.pdfStudioID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(PDFStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(PDFStudioPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String { "PDF 프로" }
    public func estimatedMemoryBytes() -> UInt64 { PDFStudioBroker.shared.estimatedMemoryBytes() }
    public func activate(host: PluginHost) {}
    public func suspend() {}
    public func teardown() {}
}

struct PDFStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var selectedURLs: [URL] = []
    @State private var summary: PDFDocumentSummary?
    @State private var preset: PDFCompressionPreset = .ebook150
    @State private var rangeExpr: String = "1-3"
    @State private var rotateDeg: Int = 0
    @State private var watermarkText: String = "CONFIDENTIAL"
    @State private var password: String = ""
    @State private var extractedText: String = ""
    @State private var lastOutcomeText: String = ""

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "doc.richtext.fill",
                        tint: M.accent,
                        title: isKo ? "선택된 PDF" : "Selected PDFs",
                        value: "\(selectedURLs.count)개",
                        subtitle: summary.map { "\($0.pageCount)페이지 · \(M.formatBytes($0.byteSize))" } ?? (isKo ? "PDF 파일을 선택하세요" : "Select PDF files")
                    )
                    FlagshipKPITile(
                        icon: "lock.shield.fill",
                        tint: M.ok,
                        title: isKo ? "100% 온디바이스" : "100% On-Device",
                        value: "PDFKit · Vision",
                        subtitle: isKo ? "외부 서버 업로드 0 B" : "Zero cloud upload"
                    )
                }

                FlagshipSectionCard(
                    title: isKo ? "PDF 워크스페이스 (병합 · PNG 내보내기 · Vision OCR)" : "PDF Workspace",
                    icon: "folder.badge.plus",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Action("doc.badge.plus", isKo ? "PDF 선택..." : "Choose PDFs...", kind: .primary) {
                                let panel = NSOpenPanel()
                                panel.allowedContentTypes = [.pdf]
                                panel.allowsMultipleSelection = true
                                if panel.runModal() == .OK {
                                    selectedURLs = panel.urls
                                    summary = panel.urls.first.flatMap { PDFStudioBroker.shared.inspect(url: $0) }
                                }
                            }
                            if selectedURLs.count >= 2 {
                                Action("doc.on.doc.fill", isKo ? "\(selectedURLs.count)개 병합" : "Merge PDFs", kind: .soft) {
                                    guard let first = selectedURLs.first else { return }
                                    let out = first.deletingLastPathComponent().appendingPathComponent("merged_\(Int(Date().timeIntervalSince1970)).pdf")
                                    if let res = PDFStudioBroker.shared.mergePDFs(urls: selectedURLs, outputURL: out) {
                                        lastOutcomeText = isKo ? "병합 완료: \(res.pageCount)페이지 (\(M.formatBytes(res.outputBytes)))" : "Merged \(res.pageCount) pages"
                                        appState.showToast(lastOutcomeText)
                                    }
                                }
                            }
                            Action("photo.on.rectangle.angled", isKo ? "PNG 일괄 내보내기" : "Export PNGs", kind: .soft) {
                                guard let first = selectedURLs.first else {
                                    appState.showToast(isKo ? "먼저 PDF 파일을 선택해 주세요" : "Select a PDF first")
                                    return
                                }
                                let dir = first.deletingLastPathComponent().appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)_pages", isDirectory: true)
                                let urls = PDFStudioBroker.shared.exportPagesToPNG(inputURL: first, outputDirectory: dir)
                                lastOutcomeText = isKo ? "PNG \(urls.count)장 내보내기 완료" : "Exported \(urls.count) PNGs"
                                appState.showToast(lastOutcomeText)
                            }
                            Action("text.viewfinder", isKo ? "텍스트 · OCR 추출" : "Extract / OCR", kind: .soft) {
                                guard let first = selectedURLs.first else {
                                    appState.showToast(isKo ? "먼저 PDF 파일을 선택해 주세요" : "Select a PDF first")
                                    return
                                }
                                let res = PDFStudioBroker.shared.extractTextWithVisionOCR(inputURL: first)
                                extractedText = res.text
                                lastOutcomeText = res.usedOCR
                                    ? (isKo ? "스캔 PDF Vision OCR 추출 완료 (\(res.text.count)자)" : "Vision OCR complete")
                                    : (isKo ? "PDF 텍스트 추출 완료 (\(res.text.count)자)" : "Text extracted")
                                appState.showToast(lastOutcomeText)
                            }
                            Spacer()
                        }

                        if !lastOutcomeText.isEmpty {
                            StatusPill(label: lastOutcomeText, icon: "checkmark.circle.fill", tone: .ok)
                        }

                        if !extractedText.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(isKo ? "추출된 텍스트 미리보기" : "Extracted Text Preview")
                                        .font(M.Fonts.caption)
                                        .foregroundStyle(M.sub)
                                    Spacer()
                                    Action("doc.on.clipboard", isKo ? "전체 복사" : "Copy All", kind: .soft) {
                                        ClipboardProBroker.shared.copyPlainString(extractedText)
                                        appState.showToast(isKo ? "추출 텍스트를 복사했습니다" : "Copied extracted text")
                                    }
                                }
                                ScrollView(.vertical) {
                                    Text(extractedText)
                                        .font(M.Fonts.mono(11))
                                        .foregroundStyle(M.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                                .frame(height: 84)
                                .padding(8)
                                .background(M.over, in: M.shape(9))
                            }
                        }
                    }
                }

                // 초경량 압축
                FlagshipSectionCard(
                    title: isKo ? "초경량 PDF 압축 (PDF Squeezer 대체)" : "PDF Compression",
                    icon: "arrow.down.right.and.arrow.up.left",
                    tint: FlagshipPalette.cyan
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            ForEach(PDFCompressionPreset.allCases) { item in
                                let active = preset == item
                                Button { preset = item } label: {
                                    Text(item.titleKo)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 30)
                                        .background(active ? M.primaryFill : M.over, in: M.shape(9))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Action("bolt.fill", isKo ? "선택 PDF 즉시 압축" : "Compress Selected PDF", kind: .primary, expand: true) {
                            guard let first = selectedURLs.first else {
                                appState.showToast(isKo ? "먼저 PDF 파일을 선택해 주세요" : "Select a PDF first")
                                return
                            }
                            let out = first.deletingLastPathComponent().appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)_compressed.pdf")
                            if let res = PDFStudioBroker.shared.compressPDF(inputURL: first, outputURL: out, preset: preset) {
                                lastOutcomeText = isKo
                                    ? "압축 완료: \(M.formatBytes(res.originalBytes)) -> \(M.formatBytes(res.outputBytes)) (-\(String(format: "%.0f", res.savedPercent))%)"
                                    : "Compressed -\(String(format: "%.0f", res.savedPercent))%"
                                appState.showToast(lastOutcomeText)
                            }
                        }
                    }
                }

                // 분할·회전·워터마크·암호화
                FlagshipSectionCard(
                    title: isKo ? "페이지 추출 · 회전 · 대각선 워터마크 · AES 암호화" : "Extract, Rotate, Watermark & Protect",
                    icon: "scissors",
                    tint: FlagshipPalette.indigo
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(isKo ? "페이지 범위 (예: 1-3, 5)" : "Range e.g. 1-3, 5", text: $rangeExpr)
                                .textFieldStyle(.roundedBorder)
                            ForEach([0, 90, 180, 270], id: \.self) { deg in
                                let active = rotateDeg == deg
                                Button { rotateDeg = deg } label: {
                                    Text("\(deg)°")
                                        .font(M.Fonts.mono(11))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .padding(.horizontal, 8)
                                        .frame(height: 26)
                                        .background(active ? M.primaryFill : M.over, in: M.shape(7))
                                }
                                .buttonStyle(.plain)
                            }
                            Action("scissors", isKo ? "추출" : "Extract", kind: .soft) {
                                guard let first = selectedURLs.first else { return }
                                let out = first.deletingLastPathComponent().appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)_extract.pdf")
                                if let res = PDFStudioBroker.shared.extractPages(from: first, rangeExpression: rangeExpr, rotateDegrees: rotateDeg, outputURL: out) {
                                    lastOutcomeText = isKo ? "\(res.pageCount)페이지 추출 완료 (\(rotateDeg)°)" : "Extracted \(res.pageCount) pages"
                                    appState.showToast(lastOutcomeText)
                                }
                            }
                        }
                        HStack(spacing: 8) {
                            TextField(isKo ? "대각선 워터마크 문구..." : "Diagonal watermark text...", text: $watermarkText)
                                .textFieldStyle(.roundedBorder)
                            Action("drop.halffull", isKo ? "워터마크 저장" : "Add Watermark", kind: .soft) {
                                guard let first = selectedURLs.first, !watermarkText.isEmpty else { return }
                                let out = first.deletingLastPathComponent().appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)_watermark.pdf")
                                if let res = PDFStudioBroker.shared.addWatermark(inputURL: first, outputURL: out, text: watermarkText) {
                                    lastOutcomeText = isKo ? "워터마크 PDF 저장 완료 (\(res.pageCount)페이지)" : "Saved watermarked PDF"
                                    appState.showToast(lastOutcomeText)
                                }
                            }
                        }
                        HStack(spacing: 8) {
                            SecureField(isKo ? "PDF 암호 설정..." : "Password...", text: $password)
                                .textFieldStyle(.roundedBorder)
                            Action("lock.fill", isKo ? "AES 암호화" : "Protect", kind: .soft) {
                                guard let first = selectedURLs.first, !password.isEmpty else { return }
                                let out = first.deletingLastPathComponent().appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)_locked.pdf")
                                if PDFStudioBroker.shared.protectPDF(inputURL: first, outputURL: out, password: password) {
                                    lastOutcomeText = isKo ? "AES 암호화 PDF 저장 완료" : "Saved protected PDF"
                                    appState.showToast(lastOutcomeText)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }
}

struct PDFStudioPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("doc.richtext.fill", 15).foregroundStyle(M.accent)
                Text(isKo ? "PDF 프로 스튜디오" : "PDF Studio").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
                StatusPill(label: "100% 로컬", tone: .ok)
            }
            Text(isKo ? "병합 · 분할 · 회전 · 워터마크 · Vision OCR · 72~200 DPI 압축 · AES 암호화를 지원합니다." : "Merge, split, watermark, OCR, compress & protect PDFs offline.")
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
        }
        .padding(14)
    }
}
