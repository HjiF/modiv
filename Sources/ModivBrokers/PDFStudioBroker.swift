import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

// MARK: - PDF Studio Models (PDF Squeezer + PDF Expert + PDFgear Replacement)

public struct PDFDocumentSummary: Sendable, Equatable {
    public let path: String
    public let fileName: String
    public let pageCount: Int
    public let byteSize: Int64
    public let isEncrypted: Bool
    public let title: String

    public init(path: String, fileName: String, pageCount: Int, byteSize: Int64, isEncrypted: Bool, title: String) {
        self.path = path
        self.fileName = fileName
        self.pageCount = pageCount
        self.byteSize = byteSize
        self.isEncrypted = isEncrypted
        self.title = title
    }
}

public enum PDFCompressionPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case screen72
    case ebook150
    case balanced200

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .screen72: return "초경량 웹 (72 DPI)"
        case .ebook150: return "균형 문서 (150 DPI)"
        case .balanced200: return "고화질 압축 (200 DPI)"
        }
    }

    public var dpi: CGFloat {
        switch self {
        case .screen72: return 72
        case .ebook150: return 150
        case .balanced200: return 200
        }
    }

    public var jpegQuality: CGFloat {
        switch self {
        case .screen72: return 0.55
        case .ebook150: return 0.72
        case .balanced200: return 0.84
        }
    }
}

public struct PDFOperationOutcome: Sendable, Equatable {
    public let outputURL: URL
    public let originalBytes: Int64
    public let outputBytes: Int64
    public let pageCount: Int

    public var savedPercent: Double {
        guard originalBytes > 0 else { return 0 }
        return max(0, (1.0 - Double(outputBytes) / Double(originalBytes)) * 100.0)
    }

    public init(outputURL: URL, originalBytes: Int64, outputBytes: Int64, pageCount: Int) {
        self.outputURL = outputURL
        self.originalBytes = originalBytes
        self.outputBytes = outputBytes
        self.pageCount = pageCount
    }
}

// MARK: - PDFStudioBroker (100% On-Device PDFKit + CoreGraphics)

public final class PDFStudioBroker: @unchecked Sendable {
    public static let shared = PDFStudioBroker()

    public init() {}

    public func inspect(url: URL) -> PDFDocumentSummary? {
        guard let doc = PDFDocument(url: url) else { return nil }
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let title = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String) ?? url.deletingPathExtension().lastPathComponent
        return PDFDocumentSummary(
            path: url.path,
            fileName: url.lastPathComponent,
            pageCount: doc.pageCount,
            byteSize: bytes,
            isEncrypted: doc.isEncrypted,
            title: title
        )
    }

    /// "1-3, 5, 8-10" 같은 1-기반 페이지 범위 문자열을 0-기반 인덱스 배열로 파싱한다.
    public static func parsePageRanges(_ expression: String, totalPages: Int) -> [Int] {
        guard totalPages > 0 else { return [] }
        var indices: [Int] = []
        var seen = Set<Int>()
        for part in expression.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.contains("-") {
                let bounds = trimmed.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                if bounds.count == 2 {
                    let lo = max(1, min(bounds[0], bounds[1]))
                    let hi = min(totalPages, max(bounds[0], bounds[1]))
                    if lo <= hi {
                        for p in lo...hi {
                            let idx = p - 1
                            if !seen.contains(idx) { seen.insert(idx); indices.append(idx) }
                        }
                    }
                }
            } else if let p = Int(trimmed), p >= 1 && p <= totalPages {
                let idx = p - 1
                if !seen.contains(idx) { seen.insert(idx); indices.append(idx) }
            }
        }
        return indices
    }

    public func mergePDFs(urls: [URL], outputURL: URL) -> PDFOperationOutcome? {
        let merged = PDFDocument()
        var origBytes: Int64 = 0
        var insertIndex = 0

        for url in urls {
            guard let doc = PDFDocument(url: url) else { continue }
            origBytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i) {
                    merged.insert(page, at: insertIndex)
                    insertIndex += 1
                }
            }
        }
        guard insertIndex > 0, merged.write(to: outputURL) else { return nil }
        let outBytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return PDFOperationOutcome(outputURL: outputURL, originalBytes: origBytes, outputBytes: outBytes, pageCount: merged.pageCount)
    }

    public func extractPages(from inputURL: URL, rangeExpression: String, rotateDegrees: Int = 0, outputURL: URL) -> PDFOperationOutcome? {
        guard let src = PDFDocument(url: inputURL) else { return nil }
        let origBytes = Int64((try? inputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let indices = Self.parsePageRanges(rangeExpression, totalPages: src.pageCount)
        guard !indices.isEmpty else { return nil }

        let outDoc = PDFDocument()
        for (outIdx, pageIdx) in indices.enumerated() {
            if let page = src.page(at: pageIdx)?.copy() as? PDFPage {
                if rotateDegrees != 0 {
                    page.rotation = (page.rotation + rotateDegrees) % 360
                }
                outDoc.insert(page, at: outIdx)
            }
        }
        guard outDoc.pageCount > 0, outDoc.write(to: outputURL) else { return nil }
        let outBytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return PDFOperationOutcome(outputURL: outputURL, originalBytes: origBytes, outputBytes: outBytes, pageCount: outDoc.pageCount)
    }

    public func compressPDF(inputURL: URL, outputURL: URL, preset: PDFCompressionPreset) -> PDFOperationOutcome? {
        guard let src = PDFDocument(url: inputURL), src.pageCount > 0 else { return nil }
        let origBytes = Int64((try? inputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let outDoc = PDFDocument()
        let scale = preset.dpi / 72.0

        for i in 0..<src.pageCount {
            guard let page = src.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let pxW = max(64, Int((box.width * scale).rounded()))
            let pxH = max(64, Int((box.height * scale).rounded()))

            guard let ctx = CGContext(
                data: nil,
                width: pxW,
                height: pxH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }

            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)

            guard let cgImg = ctx.makeImage() else { continue }
            let jpegData = NSMutableData()
            if let dest = CGImageDestinationCreateWithData(jpegData, UTType.jpeg.identifier as CFString, 1, nil) {
                let opts = [kCGImageDestinationLossyCompressionQuality: preset.jpegQuality] as CFDictionary
                CGImageDestinationAddImage(dest, cgImg, opts)
                if CGImageDestinationFinalize(dest),
                   let nsImg = NSImage(data: jpegData as Data),
                   let newPage = PDFPage(image: nsImg) {
                    outDoc.insert(newPage, at: outDoc.pageCount)
                }
            }
        }
        guard outDoc.pageCount > 0, outDoc.write(to: outputURL) else { return nil }
        let outBytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return PDFOperationOutcome(outputURL: outputURL, originalBytes: origBytes, outputBytes: outBytes, pageCount: outDoc.pageCount)
    }

    public func exportPagesToPNG(inputURL: URL, outputDirectory: URL, dpi: CGFloat = 144) -> [URL] {
        guard let src = PDFDocument(url: inputURL) else { return [] }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        var written: [URL] = []
        let scale = dpi / 72.0

        for i in 0..<src.pageCount {
            guard let page = src.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let pxW = max(64, Int((box.width * scale).rounded()))
            let pxH = max(64, Int((box.height * scale).rounded()))
            guard let ctx = CGContext(
                data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)
            guard let cgImg = ctx.makeImage() else { continue }
            let outURL = outputDirectory.appendingPathComponent("page_\(i + 1).png")
            if let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cgImg, nil)
                if CGImageDestinationFinalize(dest) {
                    written.append(outURL)
                }
            }
        }
        return written
    }

    public func extractAllText(inputURL: URL) -> String {
        guard let doc = PDFDocument(url: inputURL) else { return "" }
        return doc.string ?? ""
    }

    public func protectPDF(inputURL: URL, outputURL: URL, password: String) -> Bool {
        guard let doc = PDFDocument(url: inputURL), !password.isEmpty else { return false }
        let opts: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: password,
            .ownerPasswordOption: password
        ]
        return doc.write(to: outputURL, withOptions: opts)
    }

    /// 모든 페이지에 45도 대각선 반투명 워터마크 텍스트를 그려 새 PDF로 저장한다.
    public func addWatermark(inputURL: URL, outputURL: URL, text: String, opacity: CGFloat = 0.22) -> PDFOperationOutcome? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let src = PDFDocument(url: inputURL), src.pageCount > 0 else { return nil }
        let origBytes = Int64((try? inputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let outDoc = PDFDocument()
        let scale: CGFloat = 2.0

        for i in 0..<src.pageCount {
            guard let page = src.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let pxW = max(64, Int((box.width * scale).rounded()))
            let pxH = max(64, Int((box.height * scale).rounded()))
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pxW,
                pixelsHigh: pxH,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ), let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { continue }

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            let cg = nsCtx.cgContext
            cg.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            cg.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            cg.saveGState()
            cg.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: cg)
            cg.restoreGState()

            cg.saveGState()
            cg.translateBy(x: CGFloat(pxW) / 2.0, y: CGFloat(pxH) / 2.0)
            cg.rotate(by: .pi / 4.0)
            let fontSize = max(24.0, min(CGFloat(pxW), CGFloat(pxH)) * 0.08)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: NSColor(srgbRed: 0.14, green: 0.38, blue: 0.92, alpha: max(0.08, min(0.65, opacity)))
            ]
            let attrStr = NSAttributedString(string: trimmed, attributes: attrs)
            let strSize = attrStr.size()
            attrStr.draw(at: NSPoint(x: -strSize.width / 2.0, y: -strSize.height / 2.0))
            cg.restoreGState()
            NSGraphicsContext.restoreGraphicsState()

            if let cgImg = rep.cgImage {
                let img = NSImage(cgImage: cgImg, size: box.size)
                if let newPage = PDFPage(image: img) {
                    outDoc.insert(newPage, at: outDoc.pageCount)
                }
            }
        }
        guard outDoc.pageCount > 0, outDoc.write(to: outputURL) else { return nil }
        let outBytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return PDFOperationOutcome(outputURL: outputURL, originalBytes: origBytes, outputBytes: outBytes, pageCount: outDoc.pageCount)
    }

    /// 내장 텍스트가 있으면 즉시 반환하고, 스캔 PDF처럼 비어 있으면 Apple Vision OCR로 온디바이스 추출한다.
    public func extractTextWithVisionOCR(inputURL: URL, maxPages: Int = 20) -> (text: String, usedOCR: Bool) {
        guard let doc = PDFDocument(url: inputURL) else { return ("", false) }
        let direct = (doc.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !direct.isEmpty {
            return (direct, false)
        }
        var pagesText: [String] = []
        let limit = min(doc.pageCount, max(1, maxPages))
        let scale: CGFloat = 2.0
        for i in 0..<limit {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let pxW = max(64, Int((box.width * scale).rounded()))
            let pxH = max(64, Int((box.height * scale).rounded()))
            guard let ctx = CGContext(
                data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)
            guard let cgImg = ctx.makeImage() else { continue }

            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.recognitionLanguages = ["ko-KR", "en-US"]
            req.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
            if (try? handler.perform([req])) != nil, let obs = req.results {
                let pageLines = obs.compactMap { $0.topCandidates(1).first?.string }
                if !pageLines.isEmpty {
                    pagesText.append(pageLines.joined(separator: "\n"))
                }
            }
        }
        return (pagesText.joined(separator: "\n\n"), true)
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(16 * 1024)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "pdfstudio.status":
            return ["ok": true, "engine": "PDFKit+CoreGraphics"]
        default:
            return ["ok": false, "error": "unknown_pdfstudio_command", "command": command]
        }
    }
}
