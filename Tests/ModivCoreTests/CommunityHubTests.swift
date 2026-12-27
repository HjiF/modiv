import Foundation
import XCTest
@testable import ModivCore

final class CommunityHubTests: XCTestCase {
    func testSemVerComparisonHandlesPrefixAndPatchDifferences() {
        XCTAssertTrue(ModivCommunityClient.isNewerVersion("1.1.0", than: "1.0.0"))
        XCTAssertTrue(ModivCommunityClient.isNewerVersion("v2.0.0", than: "1.9.9"))
        XCTAssertTrue(ModivCommunityClient.isNewerVersion("1.0.2", than: "1.0.1"))
        XCTAssertTrue(ModivCommunityClient.isNewerVersion("1.10.0", than: "1.2.9"))
        XCTAssertFalse(ModivCommunityClient.isNewerVersion("1.0.0", than: "1.0.0"))
        XCTAssertFalse(ModivCommunityClient.isNewerVersion("0.9.9", than: "1.0.0"))
        XCTAssertFalse(ModivCommunityClient.isNewerVersion("v1.0.0-beta.1", than: "1.0.0"))
    }

    func testParseGitHubReleaseJSONExtractsDMGAndSHA256() {
        let json = """
        {
          "tag_name": "v1.2.0",
          "name": "Modiv 1.2.0 — Display DDC Pro",
          "body": "True hardware DDC sync, factory reset, and curated store packs.",
          "published_at": "2026-12-27T08:00:00Z",
          "html_url": "https://github.com/ezBuilder/modiv/releases/tag/v1.2.0",
          "assets": [
            {
              "name": "Modiv-1.2.0-arm64.dmg",
              "size": 24117248,
              "browser_download_url": "https://github.com/ezBuilder/modiv/releases/download/v1.2.0/Modiv-1.2.0-arm64.dmg"
            },
            {
              "name": "Modiv-1.2.0-arm64.dmg.sha256",
              "size": 92,
              "browser_download_url": "https://github.com/ezBuilder/modiv/releases/download/v1.2.0/Modiv-1.2.0-arm64.dmg.sha256"
            }
          ]
        }
        """
        let parsed = ModivCommunityClient.parseGitHubReleaseJSON(Data(json.utf8))
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.version, "1.2.0")
        XCTAssertEqual(parsed?.assetName, "Modiv-1.2.0-arm64.dmg")
        XCTAssertEqual(parsed?.assetSizeBytes, 24117248)
        XCTAssertNotNil(parsed?.downloadURL)
        XCTAssertNotNil(parsed?.sha256URL)
    }

    func testFeedbackRouterPrefillsModuleMetadataAndIssueTemplate() {
        let bugURL = ModivFeedbackRouter.issueURL(
            kind: .bugReport,
            moduleID: "modiv.display",
            moduleName: "Display DDC Pro",
            moduleVersion: "3.0.0",
            memoryMB: 1.4
        )
        let components = URLComponents(url: bugURL, resolvingAgainstBaseURL: false)
        let params = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(params["template"], "bug-report.yml")
        XCTAssertEqual(params["labels"], "bug,triage")
        XCTAssertTrue((params["module"] ?? "").contains("modiv.display"))
        XCTAssertTrue((params["environment"] ?? "").contains("macOS"))
        XCTAssertTrue((params["environment"] ?? "").contains("1.4 MB"))

        let reqURL = ModivFeedbackRouter.issueURL(kind: .newModuleRequest)
        let reqComps = URLComponents(url: reqURL, resolvingAgainstBaseURL: false)
        let reqParams = Dictionary(uniqueKeysWithValues: (reqComps?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(reqParams["template"], "module-request.yml")
        XCTAssertEqual(reqParams["labels"], "new-module-request")
    }

    func testAnnouncementsCatalogJSONDecodesCleanlyAndJitterBounded() throws {
        let catalogURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("catalog/announcements.json")
        let data = try Data(contentsOf: catalogURL)
        let feed = try JSONDecoder().decode(ModivAnnouncementFeed.self, from: data)
        XCTAssertEqual(feed.schemaVersion, 1)
        XCTAssertFalse(feed.items.isEmpty)
        XCTAssertFalse(feed.items[0].titleKo.isEmpty)
        XCTAssertFalse(feed.items[0].titleEn.isEmpty)

        let j1 = ModivCommunityClient.deterministicCheckJitterSeconds(seed: "mac-studio-01")
        let j2 = ModivCommunityClient.deterministicCheckJitterSeconds(seed: "mac-studio-01")
        XCTAssertEqual(j1, j2)
        XCTAssertGreaterThanOrEqual(j1, 0)
        XCTAssertLessThan(j1, 600)
    }

    func testParseStarCountAndEstimatedAnnualSavings() {
        let json = Data(#"{"full_name":"ezBuilder/modiv","stargazers_count":1420}"#.utf8)
        XCTAssertEqual(ModivCommunityClient.parseStarCountJSON(json), 1420)
        XCTAssertNil(ModivCommunityClient.parseStarCountJSON(Data("{}".utf8)))

        let totalAll = ModivCommunityConfig.estimatedAnnualSavingsUSD(for: FlagshipCatalog.ids)
        XCTAssertEqual(totalAll, 1227)

        let starter = ModivCommunityConfig.estimatedAnnualSavingsUSD(for: [
            FlagshipCatalog.clipboardID,
            FlagshipCatalog.displayID,
            FlagshipCatalog.mxMouseID,
            FlagshipCatalog.clipboardID
        ])
        XCTAssertEqual(starter, 82)
    }
}
