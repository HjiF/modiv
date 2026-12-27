import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class Wave3FlagshipsTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-wave3-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    // #21 LinkRouter: Domain Routing Priority & 30+ Tracker Stripping
    func testLinkRouterTrackerStrippingAndRulePriority() {
        let dirty = "https://github.com/apple/swift?tab=readme&utm_source=x&fbclid=123&gclid=456&si=abc"
        let clean = LinkRouterBroker.cleanTrackingParameters(urlString: dirty)
        XCTAssertTrue(clean.cleaned.contains("tab=readme"))
        XCTAssertFalse(clean.cleaned.contains("utm_source"))
        XCTAssertFalse(clean.cleaned.contains("fbclid"))
        XCTAssertEqual(clean.stripped.count, 4)

        let router = LinkRouterBroker()
        let res = router.resolveRoute(urlString: dirty)
        XCTAssertEqual(res.targetBundleID, "com.google.Chrome")
        XCTAssertEqual(res.strippedParams.count, 4)

        let figmaRes = router.resolveRoute(urlString: "https://www.figma.com/file/abc123?utm_medium=share")
        XCTAssertEqual(figmaRes.targetBundleID, "com.figma.Desktop")
        XCTAssertFalse(figmaRes.cleanedURL.contains("utm_medium"))
    }

    // #22 PDFStudio: Merge, Split/Rotate, Compress, PNG Export & AES Protection
    func testPDFStudioMergeExtractCompressAndProtect() throws {
        let pdf1 = tempRoot.appendingPathComponent("doc1.pdf")
        let pdf2 = tempRoot.appendingPathComponent("doc2.pdf")
        try makeSamplePDF(at: pdf1, pages: 2, label: "DocOne")
        try makeSamplePDF(at: pdf2, pages: 1, label: "DocTwo")

        let broker = PDFStudioBroker()
        let info = broker.inspect(url: pdf1)
        XCTAssertEqual(info?.pageCount, 2)

        // Merge 2 + 1 = 3 pages
        let mergedURL = tempRoot.appendingPathComponent("merged.pdf")
        let merged = broker.mergePDFs(urls: [pdf1, pdf2], outputURL: mergedURL)
        XCTAssertEqual(merged?.pageCount, 3)

        // Parse ranges & extract pages 1, 3 with 90 deg rotation
        XCTAssertEqual(PDFStudioBroker.parsePageRanges("1-2, 3", totalPages: 3), [0, 1, 2])
        let extractURL = tempRoot.appendingPathComponent("extract.pdf")
        let extracted = broker.extractPages(from: mergedURL, rangeExpression: "1, 3", rotateDegrees: 90, outputURL: extractURL)
        XCTAssertEqual(extracted?.pageCount, 2)

        // Compress
        let compURL = tempRoot.appendingPathComponent("compressed.pdf")
        let comp = broker.compressPDF(inputURL: mergedURL, outputURL: compURL, preset: .screen72)
        XCTAssertEqual(comp?.pageCount, 3)
        XCTAssertGreaterThan(comp?.outputBytes ?? 0, 0)

        // Export PNG
        let pngDir = tempRoot.appendingPathComponent("pngs", isDirectory: true)
        let pngs = broker.exportPagesToPNG(inputURL: pdf2, outputDirectory: pngDir, dpi: 72)
        XCTAssertEqual(pngs.count, 1)

        // Password protect
        let lockedURL = tempRoot.appendingPathComponent("locked.pdf")
        XCTAssertTrue(broker.protectPDF(inputURL: pdf2, outputURL: lockedURL, password: "test-pass-123"))
        XCTAssertEqual(broker.inspect(url: lockedURL)?.isEncrypted, true)
    }

    // #23 MediaArchive: Image Convert + Resize + Clean ZIP + Zip-Slip Guard
    func testMediaArchiveImageConvertCleanZipAndZipSlipGuard() throws {
        let srcPNG = tempRoot.appendingPathComponent("sample.png")
        try makeSamplePNG(at: srcPNG, width: 200, height: 100)

        let broker = MediaArchiveBroker()
        let outJPG = tempRoot.appendingPathComponent("out.jpg")
        let conv = broker.convertImage(inputURL: srcPNG, outputURL: outJPG, format: .jpeg, quality: 0.8, maxDimension: 100, stripMetadata: true)
        XCTAssertNotNil(conv)
        XCTAssertEqual(conv?.width, 100)
        XCTAssertEqual(conv?.height, 50)

        // Clean ZIP excluding .DS_Store
        let packDir = tempRoot.appendingPathComponent("PackFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: packDir, withIntermediateDirectories: true)
        try Data("hello modiv".utf8).write(to: packDir.appendingPathComponent("readme.txt"))
        try Data("junk".utf8).write(to: packDir.appendingPathComponent(".DS_Store"))

        let zipURL = tempRoot.appendingPathComponent("pack.zip")
        XCTAssertTrue(broker.createCleanArchive(sourceDir: packDir, outputURL: zipURL, format: .zipClean))
        let entries = broker.listZipEntries(archiveURL: zipURL)
        XCTAssertTrue(entries.contains(where: { $0.hasSuffix("readme.txt") }))
        XCTAssertFalse(entries.contains(where: { $0.contains(".DS_Store") }))

        // Safe Extract
        let extractDir = tempRoot.appendingPathComponent("Extracted", isDirectory: true)
        XCTAssertTrue(broker.safeExtractZip(archiveURL: zipURL, destinationDir: extractDir))
        let extractedText = try String(contentsOf: extractDir.appendingPathComponent("PackFolder/readme.txt"), encoding: .utf8)
        XCTAssertEqual(extractedText, "hello modiv")

        // Zip-Slip Guard
        XCTAssertTrue(MediaArchiveBroker.containsUnsafeArchivePath(["../evil.sh"]))
        XCTAssertTrue(MediaArchiveBroker.containsUnsafeArchivePath(["/etc/passwd"]))
        XCTAssertFalse(MediaArchiveBroker.containsUnsafeArchivePath(["folder/safe.txt"]))
    }

    // MARK: - Test Fixtures

    private func makeSamplePDF(at url: URL, pages: Int, label: String) throws {
        let doc = PDFDocument()
        for i in 0..<pages {
            let img = NSImage(size: NSSize(width: 240, height: 320))
            img.lockFocus()
            NSColor.white.setFill()
            NSRect(x: 0, y: 0, width: 240, height: 320).fill()
            let str = NSAttributedString(string: "\(label) Page \(i + 1)")
            str.draw(at: NSPoint(x: 24, y: 160))
            img.unlockFocus()
            if let page = PDFPage(image: img) {
                doc.insert(page, at: i)
            }
        }
        XCTAssertTrue(doc.write(to: url))
    }

    private func makeSamplePNG(at url: URL, width: Int, height: Int) throws {
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw NSError(domain: "test", code: 1) }
        ctx.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.9, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "test", code: 2)
        }
        CGImageDestinationAddImage(dest, cg, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }
}
