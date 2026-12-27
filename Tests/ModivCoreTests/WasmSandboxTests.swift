import XCTest
@testable import ModivCore

final class WasmSandboxTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-wasm-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    private func locateBuiltClipboardWasm() -> URL? {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = [
            packageRoot.appendingPathComponent("rust/target/wasm32-unknown-unknown/release/modiv_clipboard.wasm"),
            packageRoot.appendingPathComponent("Resources/BundledPlugins/modiv.clipboard/modiv_clipboard.wasm")
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    @MainActor
    func testClipboardWasmEndToEndLifecycle() throws {
        guard let wasmURL = locateBuiltClipboardWasm() else {
            throw XCTSkip("modiv_clipboard.wasm이 아직 빌드되지 않았습니다.")
        }

        let host = try PluginHost(vaultRootURL: tempRoot, keychain: InMemoryKeychainVault())

        // 1. Install & Load
        let record = try host.installBundledPlugin(pluginID: OfficialCatalog.clipboardID, wasmURL: wasmURL)
        XCTAssertEqual(record.state, .active)
        XCTAssertFalse(record.installedSHA256.isEmpty)
        XCTAssertNotNil(host.activeTrees[OfficialCatalog.clipboardID])

        // 2. Push normal clipboard item
        let addRes = try host.deliverClipboardEvent(
            text: "Modiv Zero-Residue #2563EB",
            plainText: "Modiv Zero-Residue #2563EB",
            sourceApp: "Xcode",
            pasteboardTypes: ["public.utf8-plain-text"]
        )
        XCTAssertGreaterThan(addRes.fuelConsumed, 0)
        XCTAssertLessThan(addRes.latencyMs, 500.0)
        let serializedAfterAdd = String(decoding: try JSONEncoder().encode(addRes.tree), as: UTF8.self)
        XCTAssertTrue(serializedAfterAdd.contains("Modiv Zero-Residue"))

        // 3. Push ConcealedType (password manager) -> must be excluded
        let concealedRes = try host.deliverClipboardEvent(
            text: "SUPER_SECRET_PASSWORD_999",
            plainText: "SUPER_SECRET_PASSWORD_999",
            sourceApp: "1Password",
            pasteboardTypes: ["org.nspasteboard.ConcealedType", "public.utf8-plain-text"]
        )
        let serializedAfterConcealed = String(decoding: try JSONEncoder().encode(concealedRes.tree), as: UTF8.self)
        XCTAssertFalse(serializedAfterConcealed.contains("SUPER_SECRET_PASSWORD_999"))

        // 4. Dispatch actions: toggle_pure_paste, set_query
        let pureRes = try host.dispatchAction(actionID: "toggle_pure_paste")
        XCTAssertNotNil(pureRes.tree.root.id)

        let queryRes = try host.dispatchAction(actionID: "set_query", payload: ["query": .string("Modiv")])
        let serializedQuery = String(decoding: try JSONEncoder().encode(queryRes.tree), as: UTF8.self)
        XCTAssertTrue(serializedQuery.contains("Modiv Zero-Residue"))

        // 5. Verify RFC 6902 JSONPatchApplier works on UITree
        let patchedTree = try JSONPatchApplier.apply(
            [JSONPatchOp(op: "replace", path: "/surface", value: .string("menubar_pill"))],
            to: queryRes.tree
        )
        XCTAssertEqual(patchedTree.surface, "menubar_pill")

        // 6. 6-step 0-Byte purge & Reinstall
        let purgeReport = try host.purgePlugin(pluginID: OfficialCatalog.clipboardID)
        XCTAssertTrue(purgeReport.isZeroResidueVerified)
        XCTAssertEqual(purgeReport.totalRemainingBytes, 0)
        XCTAssertNil(host.installedPlugins[OfficialCatalog.clipboardID])

        let reinstalled = try host.installBundledPlugin(pluginID: OfficialCatalog.clipboardID, wasmURL: wasmURL)
        XCTAssertEqual(reinstalled.state, .active)
        XCTAssertEqual(reinstalled.installedSHA256, record.installedSHA256)
    }
}
