import Foundation

public struct PurgeStepReceipt: Codable, Sendable, Equatable, Identifiable {
    public let step: Int
    public let title: String
    public let succeeded: Bool
    public let detail: String

    public var id: Int { step }

    public init(step: Int, title: String, succeeded: Bool, detail: String) {
        self.step = step
        self.title = title
        self.succeeded = succeeded
        self.detail = detail
    }
}

public struct PurgeAuditReport: Codable, Sendable, Equatable {
    public let pluginID: String
    public let timestamp: Date
    public let steps: [PurgeStepReceipt]
    public let remainingModuleBytes: UInt64
    public let remainingVaultBytes: UInt64
    public let remainingKVRows: Int
    public let remainingKeychainSecrets: Int
    public let backupArchivePath: String?

    public var totalRemainingBytes: UInt64 {
        remainingModuleBytes + remainingVaultBytes
    }

    public var isZeroResidueVerified: Bool {
        totalRemainingBytes == 0 && remainingKVRows == 0 && remainingKeychainSecrets == 0
    }

    public init(
        pluginID: String,
        timestamp: Date = Date(),
        steps: [PurgeStepReceipt],
        remainingModuleBytes: UInt64,
        remainingVaultBytes: UInt64,
        remainingKVRows: Int,
        remainingKeychainSecrets: Int,
        backupArchivePath: String?
    ) {
        self.pluginID = pluginID
        self.timestamp = timestamp
        self.steps = steps
        self.remainingModuleBytes = remainingModuleBytes
        self.remainingVaultBytes = remainingVaultBytes
        self.remainingKVRows = remainingKVRows
        self.remainingKeychainSecrets = remainingKeychainSecrets
        self.backupArchivePath = backupArchivePath
    }
}

public struct RestoreInfo: Codable, Sendable, Equatable {
    public let pluginID: String
    public let exportedAt: Date
    public let vaultPath: String
    public let kvRecords: [String: String]

    public init(pluginID: String, exportedAt: Date = Date(), vaultPath: String, kvRecords: [String: String]) {
        self.pluginID = pluginID
        self.exportedAt = exportedAt
        self.vaultPath = vaultPath
        self.kvRecords = kvRecords
    }
}

/// 6-step atomic Zero-Residue plugin purge engine.
public final class PurgeEngine: @unchecked Sendable {
    private let vault: VaultStorage
    private let keychain: KeychainStoring
    private let fm = FileManager.default

    public init(vault: VaultStorage, keychain: KeychainStoring) {
        self.vault = vault
        self.keychain = keychain
    }

    public func purge(
        pluginID: String,
        backupBeforeDelete: Bool = false,
        backupDestinationDir: URL? = nil,
        terminateWorker: () -> Void,
        unbindMultiplexer: () -> Void
    ) throws -> PurgeAuditReport {
        try vault.validatePluginID(pluginID)
        var steps: [PurgeStepReceipt] = []

        // Step 1: Quiesce & Terminate WASM worker
        terminateWorker()
        steps.append(PurgeStepReceipt(
            step: 1,
            title: "워커 동결 및 즉시 종료",
            succeeded: true,
            detail: "활성 WASI 인스턴스 언로드 및 대기 IPC 취소 완료"
        ))

        // Step 2: Multiplexer Unbind
        unbindMultiplexer()
        steps.append(PurgeStepReceipt(
            step: 2,
            title: "멀티플렉서 핸들 일괄 해제",
            succeeded: true,
            detail: "단축키·클립보드 팬아웃·스케줄러 바인딩 해제 완료"
        ))

        // Step 3: Keychain Secret Wipe
        let wipedSecrets = try keychain.deleteAllSecrets(for: pluginID)
        steps.append(PurgeStepReceipt(
            step: 3,
            title: "키체인 격리 토큰 파기",
            succeeded: true,
            detail: "modiv.plugin.\(pluginID) 시크릿 \(wipedSecrets)건 삭제"
        ))

        // Capture KV for optional Restore-Info.json before deleting
        let kvSnapshot = backupBeforeDelete ? (try? vault.allKV(for: pluginID)) ?? [:] : [:]

        // Step 4: Virtual SQLite KV Purge + incremental_vacuum
        let deletedKV = try vault.purgeKV(for: pluginID)
        steps.append(PurgeStepReceipt(
            step: 4,
            title: "가상 SQLite KV 소거 및 Vacuum",
            succeeded: true,
            detail: "레코드 \(deletedKV)건 삭제 및 incremental_vacuum 완료"
        ))

        // Step 5: Optional Backup ZIP + Module & Vault Removal
        var backupPath: String?
        let vaultDir = try vault.vaultDirectory(for: pluginID)
        if backupBeforeDelete && fm.fileExists(atPath: vaultDir.path) {
            let zipURL = try createBackupArchive(
                pluginID: pluginID,
                vaultDir: vaultDir,
                kvSnapshot: kvSnapshot,
                destinationDir: backupDestinationDir
            )
            backupPath = zipURL.path
        }

        let moduleDirs = try vault.allModuleDirectories(for: pluginID)
        for dir in moduleDirs where fm.fileExists(atPath: dir.path) {
            try fm.removeItem(at: dir)
        }
        if fm.fileExists(atPath: vaultDir.path) {
            try fm.removeItem(at: vaultDir)
        }
        steps.append(PurgeStepReceipt(
            step: 5,
            title: "모듈 및 볼트 디렉토리 제거",
            succeeded: true,
            detail: backupPath != nil ? "백업 ZIP 생성 후 모듈·볼트 완전 삭제" : "모듈 및 볼트 즉시 완전 소거"
        ))

        // Step 6: Post-Purge 0-Byte Integrity Audit
        let usage = try vault.usage(for: pluginID)
        let remainingSecrets = try keychain.secretCount(for: pluginID)
        let zeroOK = usage.totalBytes == 0 && usage.kvRowCount == 0 && remainingSecrets == 0
        steps.append(PurgeStepReceipt(
            step: 6,
            title: "사후 0-Byte 무결성 감사",
            succeeded: zeroOK,
            detail: zeroOK
                ? "잔여 파일·설정 0 Bytes — 완전히 삭제됨"
                : "잔여 감지: \(usage.totalBytes) Bytes, KV \(usage.kvRowCount)건, 키체인 \(remainingSecrets)건"
        ))

        return PurgeAuditReport(
            pluginID: pluginID,
            steps: steps,
            remainingModuleBytes: usage.moduleBytes,
            remainingVaultBytes: usage.dataBytes + usage.cacheBytes,
            remainingKVRows: usage.kvRowCount,
            remainingKeychainSecrets: remainingSecrets,
            backupArchivePath: backupPath
        )
    }

    private func createBackupArchive(
        pluginID: String,
        vaultDir: URL,
        kvSnapshot: [String: String],
        destinationDir: URL?
    ) throws -> URL {
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("modiv-backup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingDir) }

        let copiedVault = stagingDir.appendingPathComponent("vault", isDirectory: true)
        try fm.copyItem(at: vaultDir, to: copiedVault)

        let restoreInfo = RestoreInfo(pluginID: pluginID, vaultPath: vaultDir.path, kvRecords: kvSnapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let infoData = try encoder.encode(restoreInfo)
        try infoData.write(to: stagingDir.appendingPathComponent("Restore-Info.json"), options: .atomic)

        let timestamp = Int(Date().timeIntervalSince1970)
        let archiveName = "\(pluginID)-backup-\(timestamp).zip"
        let zipOutputURL: URL
        if let destinationDir {
            try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)
            zipOutputURL = destinationDir.appendingPathComponent(archiveName)
        } else {
            zipOutputURL = fm.temporaryDirectory.appendingPathComponent(archiveName)
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", stagingDir.path, zipOutputURL.path]
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw VaultError.ioError("백업 ZIP 생성 실패 (exit \(proc.terminationStatus))")
        }

        if destinationDir == nil {
            var trashedURL: NSURL?
            try fm.trashItem(at: zipOutputURL, resultingItemURL: &trashedURL)
            if let finalURL = trashedURL as URL? {
                return finalURL
            }
        }
        return zipOutputURL
    }
}
