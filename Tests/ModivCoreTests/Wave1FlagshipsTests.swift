import CoreGraphics
import Foundation
import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class Wave1FlagshipsTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-wave1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    // #14 AutoFolder & Batch Rename E2E
    func testAutoFolderRuleDryRunExecuteUndoAndBatchRename() throws {
        let fm = FileManager.default
        let watchDir = tempRoot.appendingPathComponent("Inbox", isDirectory: true)
        let destDir = tempRoot.appendingPathComponent("SortedImages", isDirectory: true)
        try fm.createDirectory(at: watchDir, withIntermediateDirectories: true)

        let png1 = watchDir.appendingPathComponent("photo_a.png")
        let txt1 = watchDir.appendingPathComponent("notes.txt")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: png1)
        try Data("hello".utf8).write(to: txt1)

        let broker = AutoFolderBroker()
        let rule = AutoFolderRule(
            name: "PNG 분류",
            watchPath: watchDir.path,
            matchExtensions: ["png"],
            actionKind: .moveToFolder,
            destinationPath: destDir.path
        )

        let preview = broker.dryRun(rule: rule)
        XCTAssertEqual(preview.count, 1)
        XCTAssertTrue(preview[0].sourcePath.hasSuffix("photo_a.png"))

        let moved = broker.execute(rule: rule)
        XCTAssertEqual(moved.count, 1)
        XCTAssertFalse(fm.fileExists(atPath: png1.path))
        XCTAssertTrue(fm.fileExists(atPath: destDir.appendingPathComponent("photo_a.png").path))
        XCTAssertTrue(fm.fileExists(atPath: txt1.path))

        // Undo Rollback
        let restored = broker.undoLast(count: 5)
        XCTAssertEqual(restored, 1)
        XCTAssertTrue(fm.fileExists(atPath: png1.path))

        // Batch Rename with Regex + Sequence
        let spec = BatchRenameSpec(findPattern: "photo_", replaceWith: "img_", prefix: "2026_", sequenceStart: 1, sequencePadding: 3)
        let renamePrev = AutoFolderBroker.previewBatchRename(urls: [png1], spec: spec)
        XCTAssertEqual(renamePrev.first?.proposedName, "2026_img_a_001.png")
        let renamed = broker.applyBatchRename(urls: [png1], spec: spec)
        XCTAssertEqual(renamed.count, 1)
        XCTAssertTrue(fm.fileExists(atPath: watchDir.appendingPathComponent("2026_img_a_001.png").path))

        // Protected Path Guard
        XCTAssertTrue(AutoFolderBroker.isProtectedPath("/System/Library"))
        XCTAssertTrue(AutoFolderBroker.isProtectedPath("/Users/test/repo/.git"))
        XCTAssertFalse(AutoFolderBroker.isProtectedPath(watchDir.path))
    }

    // #15 TextExpander Trigger Matcher, Dynamic Macros & Espanso YAML
    func testTextExpanderMatcherMacrosAndEspansoYAML() {
        var matcher = TextExpanderMatcher()
        let snippets = [
            TextSnippet(trigger: ";sig", title: "서명", body: "감사합니다.\n{{cursor}}\n-- {{date}}"),
            TextSnippet(trigger: ";clip", title: "인용", body: "> {{clipboard}}")
        ]

        var hit: TextSnippet?
        for ch in "hello ;sig" {
            if let m = matcher.appendCharacter(ch, snippets: snippets) {
                hit = m
            }
        }
        XCTAssertEqual(hit?.trigger, ";sig")

        let fixedDate = Date(timeIntervalSince1970: 1_798_243_200) // 2026-12-26
        let expanded = TextExpanderMatcher.expand(snippet: snippets[0], clipboardText: "clip", now: fixedDate)
        XCTAssertTrue(expanded.text.contains("감사합니다."))
        XCTAssertFalse(expanded.text.contains("{{cursor}}"))
        XCTAssertGreaterThan(expanded.cursorBacksteps, 5)

        let clipOut = TextExpanderMatcher.expand(snippet: snippets[1], clipboardText: "Modiv")
        XCTAssertEqual(clipOut.text, "> Modiv")

        let yaml = TextExpanderMatcher.exportEspansoYAML(snippets)
        let parsed = TextExpanderMatcher.parseEspansoYAML(yaml)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0].trigger, ";sig")
    }

    // #16 SmartMathEngine Natural Language, Variables, Percent, Units, FX & Dates
    func testSmartMathEngineComprehensiveEvaluation() {
        let engine = SmartMathEngine()
        let sheet = """
        # 예산 테스트
        월세 = 800000
        관리비 = 200000
        월세 + 관리비
        80000에서 15% 할인
        50000의 20%
        199 USD to KRW
        32평 to m2
        2 TB to GB
        2026-12-31 - 2026-12-27
        10 / 0
        """
        let eval = engine.evaluateSheet(content: sheet)
        XCTAssertEqual(eval.lines[3].numericValue ?? 0, 1_000_000, accuracy: 0.01)
        XCTAssertEqual(eval.lines[4].numericValue ?? 0, 68_000, accuracy: 0.01)
        XCTAssertEqual(eval.lines[5].numericValue ?? 0, 10_000, accuracy: 0.01)
        XCTAssertEqual(eval.lines[6].numericValue ?? 0, 278_600, accuracy: 0.01)
        XCTAssertEqual(eval.lines[7].numericValue ?? 0, 105.785, accuracy: 0.05)
        XCTAssertEqual(eval.lines[8].numericValue ?? 0, 2048, accuracy: 0.01)
        XCTAssertEqual(eval.lines[9].formatted, "4일")
        XCTAssertNil(eval.lines[10].numericValue) // 0 나누기 안전 처리
    }

    // #17 Presenter KeyCastr Formatter & Annotation Canvas State
    func testPresenterKeycastFormatterAndAnnotationUndoRedo() {
        // 일반 타이핑은 shortcutsOnly일 때 차단
        XCTAssertNil(KeycastFormatter.format(keyCode: 0, flags: [], shortcutsOnly: true, isSecureInput: false))
        // 보안 입력(비밀번호)에서는 단축키도 차단
        XCTAssertNil(KeycastFormatter.format(keyCode: 8, flags: .maskCommand, shortcutsOnly: true, isSecureInput: true))
        // Cmd+Shift+4 정상 포맷
        XCTAssertEqual(KeycastFormatter.format(keyCode: 21, flags: [.maskCommand, .maskShift], shortcutsOnly: true, isSecureInput: false), "⇧⌘4")

        var canvas = AnnotationCanvasState()
        canvas.addStroke(AnnotationStroke(points: [.zero, CGPoint(x: 10, y: 10)]))
        XCTAssertEqual(canvas.strokes.count, 1)
        canvas.undo()
        XCTAssertEqual(canvas.strokes.count, 0)
        canvas.redo()
        XCTAssertEqual(canvas.strokes.count, 1)
        canvas.clear()
        XCTAssertTrue(canvas.strokes.isEmpty)
    }
}
