import XCTest
@testable import ModivCore

final class VaultAndPurgeTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-vault-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testOpaqueVaultIsolationAndSymlinkEscapeBlocked() throws {
        let vault = try VaultStorage(rootURL: tempRoot)
        let pluginID = "modiv.clipboard"

        // Normal write/read inside opaque vault
        let payload = Data("vault-secret-payload".utf8)
        let fileURL = try vault.writeVaultData(payload, pluginID: pluginID, bucket: "data", relativePath: "history.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        let readBack = try vault.readVaultData(pluginID: pluginID, bucket: "data", relativePath: "history.json")
        XCTAssertEqual(readBack, payload)

        // Path traversal blocked
        XCTAssertThrowsError(try vault.safeVaultFileURL(pluginID: pluginID, bucket: "data", relativePath: "../../outside.txt")) { err in
            guard case VaultError.pathEscapeBlocked = err else {
                XCTFail("Expected pathEscapeBlocked, got \(err)")
                return
            }
        }

        // Symlink escape blocked
        let outsideFile = tempRoot.appendingPathComponent("host-outside.txt")
        try Data("host-only".utf8).write(to: outsideFile)
        let dirs = try vault.ensurePluginVault(pluginID: pluginID)
        let evilLink = dirs.data.appendingPathComponent("escape-link")
        try FileManager.default.createSymbolicLink(at: evilLink, withDestinationURL: outsideFile)

        XCTAssertThrowsError(try vault.safeVaultFileURL(pluginID: pluginID, bucket: "data", relativePath: "escape-link")) { err in
            guard case VaultError.symlinkEscapeBlocked = err else {
                XCTFail("Expected symlinkEscapeBlocked, got \(err)")
                return
            }
        }
    }

    func testSQLiteVirtualKVAndIncrementalVacuum() throws {
        let vault = try VaultStorage(rootURL: tempRoot)
        let pluginID = "modiv.clipboard"

        try vault.setKV(pluginID: pluginID, key: "pure_paste", value: "true")
        try vault.setKV(pluginID: pluginID, key: "max_items", value: "200")
        XCTAssertEqual(try vault.getKV(pluginID: pluginID, key: "pure_paste"), "true")
        XCTAssertEqual(try vault.kvCount(for: pluginID), 2)

        let deleted = try vault.purgeKV(for: pluginID)
        XCTAssertEqual(deleted, 2)
        XCTAssertEqual(try vault.kvCount(for: pluginID), 0)
        XCTAssertNil(try vault.getKV(pluginID: pluginID, key: "pure_paste"))
    }

    func testSixStepAtomicZeroBytePurgeAndBackupZip() throws {
        let vault = try VaultStorage(rootURL: tempRoot)
        let keychain = InMemoryKeychainVault()
        let mux = Multiplexer()
        let engine = PurgeEngine(vault: vault, keychain: keychain)
        let pluginID = "modiv.clipboard"

        // Populate module, vault data/cache, KV, keychain, multiplexer
        let modDir = try vault.moduleDirectory(pluginID: pluginID, sha256: "abcdef1234567890")
        try FileManager.default.createDirectory(at: modDir, withIntermediateDirectories: true)
        try Data(repeating: 0xAB, count: 4096).write(to: modDir.appendingPathComponent("plugin.wasm"))
        _ = try vault.writeVaultData(Data("clip-data".utf8), pluginID: pluginID, bucket: "data", relativePath: "clips.json")
        _ = try vault.writeVaultData(Data("cache-data".utf8), pluginID: pluginID, bucket: "cache", relativePath: "thumb.bin")
        try vault.setKV(pluginID: pluginID, key: "pure_paste", value: "true")
        try keychain.setSecret(Data("token-123".utf8), pluginID: pluginID, key: "api_key")
        mux.registerHotkey(HotkeyBinding(pluginID: pluginID, shortcut: "cmd+shift+v", actionID: "open"))

        let beforeUsage = try vault.usage(for: pluginID)
        XCTAssertGreaterThan(beforeUsage.totalBytes, 0)
        XCTAssertEqual(beforeUsage.kvRowCount, 1)
        XCTAssertEqual(try keychain.secretCount(for: pluginID), 1)
        XCTAssertEqual(mux.activeBindingCount(for: pluginID), 1)

        var workerTerminated = false
        let backupDest = tempRoot.appendingPathComponent("backups", isDirectory: true)
        let report = try engine.purge(
            pluginID: pluginID,
            backupBeforeDelete: true,
            backupDestinationDir: backupDest,
            terminateWorker: { workerTerminated = true },
            unbindMultiplexer: { mux.unbindAll(for: pluginID) }
        )

        XCTAssertTrue(workerTerminated)
        XCTAssertEqual(report.steps.count, 6)
        XCTAssertTrue(report.steps.allSatisfy(\.succeeded))
        XCTAssertTrue(report.isZeroResidueVerified)
        XCTAssertEqual(report.totalRemainingBytes, 0)
        XCTAssertEqual(report.remainingKVRows, 0)
        XCTAssertEqual(report.remainingKeychainSecrets, 0)
        XCTAssertEqual(mux.activeBindingCount(for: pluginID), 0)

        // Verify backup ZIP exists and contains Restore-Info.json
        let zipPath = try XCTUnwrap(report.backupArchivePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: zipPath))
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-l", zipPath]
        proc.standardOutput = pipe
        try proc.run()
        proc.waitUntilExit()
        let listing = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertTrue(listing.contains("Restore-Info.json"), "Backup ZIP must contain Restore-Info.json")
    }

    func testSelfUninstallerSnippet() {
        let uninstaller = SelfUninstaller()
        XCTAssertEqual(uninstaller.tccResetSnippet, "tccutil reset All app.ezbuilder.modiv")
        let report = uninstaller.prepareCleanUninstall(vaultRootURL: tempRoot, dryRun: true)
        XCTAssertTrue(report.loginItemUnregistered)
        XCTAssertTrue(report.cfprefsdDomainCleared)
        XCTAssertEqual(report.tccResetCommand, "tccutil reset All app.ezbuilder.modiv")
    }
}
