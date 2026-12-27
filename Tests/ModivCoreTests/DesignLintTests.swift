import XCTest
@testable import ModivCore

final class DesignLintTests: XCTestCase {
    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func containsEmoji(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x1F300...0x1FAFF).contains(v) || (0x2600...0x27BF).contains(v) {
                return true
            }
        }
        return false
    }

    func testNoEmojiInSourcesDocsAndRust() throws {
        let fm = FileManager.default
        let scanDirs = ["Sources", "docs", "rust"].map { packageRoot.appendingPathComponent($0) }
        let allowedExts: Set<String> = ["swift", "md", "rs", "h", "c", "toml", "json"]

        var violations: [String] = []
        for dir in scanDirs where fm.fileExists(atPath: dir.path) {
            guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let fileURL as URL in enumerator {
                if fileURL.path.contains("/target/") || fileURL.path.contains("/.build/") { continue }
                guard allowedExts.contains(fileURL.pathExtension.lowercased()) else { continue }
                if let content = try? String(contentsOf: fileURL, encoding: .utf8), containsEmoji(content) {
                    violations.append(fileURL.path)
                }
            }
        }
        XCTAssertTrue(violations.isEmpty, "이모지 금지 위반 파일: \(violations.joined(separator: ", "))")
    }

    func testSingleSourceFileMaxLineLimit() throws {
        let fm = FileManager.default
        let scanDirs = ["Sources", "Tests", "rust"].map { packageRoot.appendingPathComponent($0) }
        let codeExts: Set<String> = ["swift", "rs", "h", "c"]

        var overLimit: [String] = []
        for dir in scanDirs where fm.fileExists(atPath: dir.path) {
            guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let fileURL as URL in enumerator {
                if fileURL.path.contains("/target/") || fileURL.path.contains("/.build/") { continue }
                guard codeExts.contains(fileURL.pathExtension.lowercased()) else { continue }
                if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
                    let lineCount = content.components(separatedBy: .newlines).count
                    if lineCount > 2_000 {
                        overLimit.append("\(fileURL.lastPathComponent) (\(lineCount) lines)")
                    }
                }
            }
        }
        XCTAssertTrue(overLimit.isEmpty, "2,000줄 초과 파일: \(overLimit.joined(separator: ", "))")
    }

    func testNoGreenStatusOrDecorativeBorderInModivUI() throws {
        let fm = FileManager.default
        let uiDir = packageRoot.appendingPathComponent("Sources/Modiv")
        let forbiddenPatterns = ["Color.green", ".foregroundStyle(.green)", ".fill(.green)", ".tint(.green)", ".border("]

        var violations: [String] = []
        if let enumerator = fm.enumerator(at: uiDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
                if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
                    for pattern in forbiddenPatterns where content.contains(pattern) {
                        violations.append("\(fileURL.lastPathComponent): \(pattern)")
                    }
                }
            }
        }
        XCTAssertTrue(violations.isEmpty, "보더리스/무녹색 위반: \(violations.joined(separator: ", "))")
    }

    func testOfficialCatalogManifestsValid() throws {
        XCTAssertEqual(OfficialCatalog.all.count, 26, "공식 네이티브 플래그십 카탈로그는 정확히 26종이어야 합니다.")
        XCTAssertEqual(FlagshipCatalog.all.count, 26)
        let ids = Set(OfficialCatalog.all.map(\.id))
        XCTAssertEqual(ids.count, 26, "플러그인 ID는 중복될 수 없습니다.")

        let expectedIDs: Set<String> = [
            "modiv.clipboard", "modiv.stats", "modiv.cleaner", "modiv.capture",
            "modiv.shelf", "modiv.display", "modiv.audio", "modiv.power",
            "modiv.window", "modiv.meeting", "modiv.input", "modiv.devports",
            "modiv.mxmouse",
            "modiv.autofolder", "modiv.expander", "modiv.soulver", "modiv.presenter",
            "modiv.wellness", "modiv.timetrack", "modiv.netguard",
            "modiv.linkrouter", "modiv.pdfstudio", "modiv.mediaconv",
            "modiv.popactions", "modiv.voicenote", "modiv.dialogjump"
        ]
        XCTAssertEqual(ids, expectedIDs, "공식 플래그십 26종 ID 계약과 정확히 일치해야 합니다.")

        for manifest in OfficialCatalog.all {
            XCTAssertTrue(manifest.isValid(), "유효하지 않은 매니페스트: \(manifest.id)")
            XCTAssertEqual(manifest.runtimeKind, .nativeFlagship, "공식 12종은 .nativeFlagship 런타임이어야 합니다: \(manifest.id)")
            XCTAssertTrue(manifest.bundledInstallable, "공식 12종은 번들 설치 가능해야 합니다: \(manifest.id)")
            XCTAssertEqual(manifest.downloads, 0, "가짜 다운로드 수는 0이어야 합니다: \(manifest.id)")
            XCTAssertFalse(manifest.replacesApps.isEmpty, "대체 앱 메타 누락: \(manifest.id)")
        }
        XCTAssertFalse(OfficialCatalog.clipboardManifest.networkPolicy.allowOutbound)

        // 기존 JSON 포맷(annual_savings_usd, replaces_oss 부재) 100% 하위 호환 디코딩 검증
        let legacyJSON = """
        {
          "id": "community.legacy",
          "name": "Legacy",
          "subtitle": "Old format",
          "version": "1.0.0",
          "icon_symbol": "star"
        }
        """
        let decoded = try JSONDecoder().decode(ModivManifest.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.id, "community.legacy")
        XCTAssertEqual(decoded.runtimeKind, .wasm)
        XCTAssertNil(decoded.annualSavingsUSD)
        XCTAssertNil(decoded.replacesOSS)
    }

    func testNoFakeDownloadNumbersInCore() throws {
        let files = [
            packageRoot.appendingPathComponent("Sources/ModivCore/FlagshipCatalog.swift"),
            packageRoot.appendingPathComponent("Sources/ModivCore/Marketplace.swift")
        ]
        for file in files {
            let content = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(content.contains("12480"), "가짜 다운로드 수 금지: \(file.lastPathComponent)")
            XCTAssertFalse(content.contains("4280"), "가짜 다운로드 수 금지: \(file.lastPathComponent)")
            XCTAssertFalse(content.contains("5120"), "가짜 다운로드 수 금지: \(file.lastPathComponent)")
        }
    }
}
