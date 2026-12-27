import XCTest
@testable import ModivCore

final class AIStudioAndMarketplaceE2ETests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-ai-mkt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    @MainActor
    func testDetectProvidersRefineAndRemoteSettingsPersistence() async throws {
        let host = try PluginHost(vaultRootURL: tempRoot, keychain: InMemoryKeychainVault())

        // Provider detection always includes auto and instantBuilder
        let providers = host.aiGenerator.detectAvailableProviders(keychain: host.keychain)
        XCTAssertTrue(providers.contains(.auto))
        XCTAssertTrue(providers.contains(.instantBuilder))

        // Keychain AI API key save & load
        try host.saveAIAPIKey("test-key-value", providerKey: "gemini_api_key")
        XCTAssertEqual(host.loadAIAPIKey(providerKey: "gemini_api_key"), "test-key-value")

        // Remote registry URL persistence
        host.saveRemoteRegistryURL("https://modiv.ezbuilder.app")
        XCTAssertEqual(host.loadRemoteRegistryURL(), "https://modiv.ezbuilder.app")

        // Generate -> Refine (preserves plugin ID) -> Publish -> Install -> 0-Byte Purge
        let draft = try await host.aiGenerator.generatePlugin(prompt: "정규식 실시간 매칭 테스터 만들어줘", provider: .instantBuilder)
        let refined = try await host.aiGenerator.refinePlugin(existing: draft.package, instruction: "한글 설명 보강", provider: .instantBuilder)
        XCTAssertEqual(refined.package.id, draft.package.id)

        let (entry, audit) = try host.publishToMarketplace(refined.package)
        XCTAssertTrue(audit.passed)
        let installed = try host.installFromMarketplace(pluginID: entry.id)
        XCTAssertEqual(installed.state, .active)

        let report = try host.purgePlugin(pluginID: entry.id)
        XCTAssertTrue(report.isZeroResidueVerified)
        XCTAssertEqual(report.totalRemainingBytes, 0)
    }
}
