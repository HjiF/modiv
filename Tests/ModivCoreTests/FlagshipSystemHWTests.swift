import Foundation
import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class FlagshipSystemHWTests: XCTestCase {

    // MARK: - #2 Stats: MachTelemetryBroker & HardwarePrivacyMonitor

    func testMachTelemetryPerCoreRingBuffer60AndGuards() {
        let broker = MachTelemetryBroker()
        let first = broker.snapshot()

        XCTAssertEqual(first.perCoreUsages.count, first.logicalCores, "모든 논리 코어별 사용률이 수집되어야 합니다.")
        XCTAssertGreaterThanOrEqual(first.pClusterPercent, 0)
        XCTAssertLessThanOrEqual(first.pClusterPercent, 100)
        XCTAssertGreaterThanOrEqual(first.eClusterPercent, 0)
        XCTAssertLessThanOrEqual(first.eClusterPercent, 100)
        XCTAssertGreaterThan(first.diskIO.diskTotalGB, 0)
        XCTAssertGreaterThanOrEqual(first.network.downloadBytesPerSec, 0)
        XCTAssertGreaterThanOrEqual(first.network.uploadBytesPerSec, 0)
        XCTAssertFalse(first.powerThermal.telemetrySource.isEmpty)

        // 60샘플 링버퍼 상한 검증 (65회 호출해도 60개를 넘지 않아야 함)
        var latest = first
        for _ in 0..<55 {
            latest = broker.snapshot()
        }
        XCTAssertEqual(latest.cpuHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.pCoreHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.eCoreHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.memHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.netDownHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.netUpHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.diskReadHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.diskWriteHistory.count, MachTelemetryBroker.ringCapacity)
        XCTAssertEqual(latest.powerHistory.count, MachTelemetryBroker.ringCapacity)

        // UID 및 보호 프로세스 안전 종료 가드
        let sysBlock = broker.killOwnProcess(pid: 1)
        XCTAssertEqual(sysBlock["ok"] as? Bool, false)
        XCTAssertEqual(sysBlock["error"] as? String, "system_pid_blocked")

        let selfBlock = broker.killOwnProcess(pid: getpid())
        XCTAssertEqual(selfBlock["ok"] as? Bool, false)
        XCTAssertEqual(selfBlock["error"] as? String, "self_pid_blocked")

        // 히스토리 리셋 후 메모리 회수 검증
        let beforeReset = broker.estimatedCacheBytes()
        broker.resetHistories()
        XCTAssertLessThanOrEqual(broker.estimatedCacheBytes(), beforeReset)
    }

    func testHardwarePrivacyMonitorLifecycleAndSnapshot() {
        let monitor = HardwarePrivacyMonitor()
        XCTAssertFalse(monitor.isActiveMonitoring())

        let initial = monitor.snapshot()
        XCTAssertNotNil(initial.microphones)
        XCTAssertNotNil(initial.cameras)

        let exp = expectation(description: "initial privacy callback")
        final class OnceFlag: @unchecked Sendable {
            let lock = NSLock()
            var fired = false
        }
        let flag = OnceFlag()
        monitor.startMonitoring { _ in
            flag.lock.lock()
            let first = !flag.fired
            flag.fired = true
            flag.lock.unlock()
            if first { exp.fulfill() }
        }
        XCTAssertTrue(monitor.isActiveMonitoring())
        wait(for: [exp], timeout: 2.0)

        monitor.stopMonitoring()
        XCTAssertFalse(monitor.isActiveMonitoring())
    }

    // MARK: - #3 Cleaner: DiskMapScanner & CleanerAuditBroker

    func testDiskMapScannerGetattrlistbulkTreeAndSymlinkSafety() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("modiv-diskmap-\(UUID().uuidString)", isDirectory: true)
        let dirA = root.appendingPathComponent("BigFolder", isDirectory: true)
        let dirB = root.appendingPathComponent("SmallFolder", isDirectory: true)
        let nested = dirA.appendingPathComponent("Sub", isDirectory: true)

        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        try fm.createDirectory(at: dirB, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let bigFile = nested.appendingPathComponent("payload.bin")
        let smallFile = dirB.appendingPathComponent("note.txt")
        try Data(repeating: 0x5A, count: 600_000).write(to: bigFile)
        try Data(repeating: 0x31, count: 8_192).write(to: smallFile)

        // 심볼릭 링크 순환(루프) 생성 -> 스캐너가 VLNK를 건너뛰어 무한루프 없이 완료해야 함
        let loopLink = nested.appendingPathComponent("loop_to_root")
        try fm.createSymbolicLink(at: loopLink, withDestinationURL: root)

        let scanner = DiskMapScanner()
        let result = scanner.scan(rootURL: root, maxDepth: 4, maxChildrenPerNode: 16)

        XCTAssertFalse(result.cancelled)
        XCTAssertEqual(result.root.fileCount, 2, "심볼릭 링크를 제외한 실제 파일 2건만 집계해야 합니다.")
        XCTAssertGreaterThanOrEqual(result.root.sizeBytes, 600_000)
        XCTAssertEqual(result.root.children.first?.name, "BigFolder", "용량 내림차순으로 정렬되어야 합니다.")
        XCTAssertGreaterThan(result.volumeTotalBytes, 0)

        // 수집함 안전 휴지통 이동 & 보호 경로 불변식
        XCTAssertTrue(DiskMapScanner.isProtectedPath("/System/Library"))
        XCTAssertTrue(DiskMapScanner.isProtectedPath("/Users/test/Library/Group Containers/group.app"))
        XCTAssertTrue(DiskMapScanner.isProtectedPath("/Users/test/Documents/report.pdf"))
        XCTAssertTrue(DiskMapScanner.isProtectedPath("/Users/test/Desktop/file.png"))
        XCTAssertTrue(DiskMapScanner.isProtectedPath("/Users/test/Downloads/archive.zip"))

        let report = scanner.trashCollectedPaths([
            smallFile.path,
            "/System/Library",
            "/Users/test/Library/Group Containers/group.shared"
        ])
        XCTAssertEqual(report.trashed.count, 1)
        XCTAssertEqual(report.blocked.count, 2)
        XCTAssertFalse(fm.fileExists(atPath: smallFile.path))
    }

    func testCleaner8AreaLeftoversTrashSentinelOrphansDevGuardAndSparkle() throws {
        let fm = FileManager.default
        let tmpRoot = fm.temporaryDirectory.appendingPathComponent("modiv-cleaner-pro-\(UUID().uuidString)", isDirectory: true)
        let appsDir = tmpRoot.appendingPathComponent("Applications", isDirectory: true)
        let libDir = tmpRoot.appendingPathComponent("Library", isDirectory: true)
        let trashDir = tmpRoot.appendingPathComponent(".Trash", isDirectory: true)
        defer { try? fm.removeItem(at: tmpRoot) }

        // 8개 영역 + 보호 영역 생성
        let bid = "com.modivtest.sampleapp"
        let subdirsToSeed = [
            "Application Support/\(bid)",
            "Caches/\(bid)",
            "Preferences",
            "Logs/\(bid)",
            "HTTPStorages/\(bid)",
            "Saved Application State/\(bid).savedState",
            "Containers/\(bid)",
            "WebKit/\(bid)",
            "Group Containers/group.\(bid)",
            "LaunchAgents"
        ]
        for rel in subdirsToSeed {
            try fm.createDirectory(at: libDir.appendingPathComponent(rel), withIntermediateDirectories: true)
        }
        try fm.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: trashDir, withIntermediateDirectories: true)

        try Data(repeating: 0x01, count: 4096).write(to: libDir.appendingPathComponent("Application Support/\(bid)/db.bin"))
        try Data(repeating: 0x02, count: 4096).write(to: libDir.appendingPathComponent("Caches/\(bid)/c.bin"))
        try Data("plist".utf8).write(to: libDir.appendingPathComponent("Preferences/\(bid).plist"))
        try Data("log".utf8).write(to: libDir.appendingPathComponent("Logs/\(bid)/app.log"))
        try Data("http".utf8).write(to: libDir.appendingPathComponent("HTTPStorages/\(bid)/h.db"))
        try Data("state".utf8).write(to: libDir.appendingPathComponent("Saved Application State/\(bid).savedState/data"))
        try Data("cont".utf8).write(to: libDir.appendingPathComponent("Containers/\(bid)/c.dat"))
        try Data("wk".utf8).write(to: libDir.appendingPathComponent("WebKit/\(bid)/wk.dat"))
        try Data("shared".utf8).write(to: libDir.appendingPathComponent("Group Containers/group.\(bid)/shared.db"))

        let broker = CleanerAuditBroker(applicationsDir: appsDir, libraryDir: libDir)

        // 1. 8개 영역 모두 탐지 & Group Containers 제외 검증
        let leftovers = broker.inspectApp(bundleID: bid)
        XCTAssertEqual(leftovers.count, 8, "8개 허용 영역 잔여물이 모두 탐지되어야 합니다.")
        XCTAssertFalse(leftovers.contains { $0.path.contains("Group Containers") })

        // 2. 휴지통 Sentinel: 모의 .app 번들을 임시 .Trash에 배치 후 탐지 검증
        let mockAppContents = trashDir.appendingPathComponent("SampleApp.app/Contents", isDirectory: true)
        try fm.createDirectory(at: mockAppContents, withIntermediateDirectories: true)
        let infoPlist: [String: Any] = [
            "CFBundleIdentifier": bid,
            "CFBundleName": "SampleApp",
            "CFBundleShortVersionString": "1.2.0"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try plistData.write(to: mockAppContents.appendingPathComponent("Info.plist"))

        let sentinelEvents = broker.inspectTrashedAppsNow(trashDir: trashDir)
        XCTAssertEqual(sentinelEvents.count, 1)
        XCTAssertEqual(sentinelEvents[0].bundleID, bid)
        XCTAssertEqual(sentinelEvents[0].leftovers.count, 8)

        let started = broker.startTrashSentinel(trashDir: trashDir) { _ in }
        XCTAssertTrue(started)
        XCTAssertTrue(broker.isTrashSentinelActive())
        broker.stopTrashSentinel()
        XCTAssertFalse(broker.isTrashSentinelActive())

        // 3. 고아 파일 탐지 검증 (미설치 번들 ID)
        let orphans = broker.scanOrphanedLeftovers()
        XCTAssertTrue(orphans.contains { $0.bundleID == bid })

        // 4. 개발자 캐시 기본 미선택 안전 가드 검증
        let devCaches = CleanerAuditBroker.shared.scanDeveloperCaches()
        XCTAssertTrue(devCaches.allSatisfy { !$0.defaultSelected }, "개발자 캐시는 항상 기본 미선택이어야 합니다.")

        // 5. LaunchAgents 사용자 스코프 전환 및 시스템 스코프 차단 검증
        let userAgentPlist = libDir.appendingPathComponent("LaunchAgents/com.modivtest.agent.plist")
        let agentDict: [String: Any] = ["Label": "com.modivtest.agent", "Program": "/usr/bin/true", "RunAtLoad": true]
        try PropertyListSerialization.data(fromPropertyList: agentDict, format: .xml, options: 0).write(to: userAgentPlist)
        XCTAssertTrue(broker.setUserLaunchAgentDisabled(plistPath: userAgentPlist.path, disabled: true))
        let agents = broker.scanLaunchAgents()
        XCTAssertTrue(agents.contains { $0.label == "com.modivtest.agent" && $0.isDisabled })
        XCTAssertFalse(broker.setUserLaunchAgentDisabled(plistPath: "/Library/LaunchAgents/com.apple.test.plist", disabled: true))

        // 6. Sparkle Appcast XML 파서 및 SemVer 버전 비교 검증
        let sampleXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
          <channel>
            <item><enclosure sparkle:shortVersionString="1.9.3" /></item>
            <item><enclosure sparkle:shortVersionString="1.12.0" /></item>
          </channel>
        </rss>
        """
        XCTAssertEqual(CleanerAuditBroker.parseSparkleAppcastLatestVersion(from: sampleXML), "1.12.0")
        XCTAssertEqual(CleanerAuditBroker.compareVersionStrings("1.9.3", "1.12.0"), .orderedAscending)
        XCTAssertEqual(CleanerAuditBroker.compareVersionStrings("2.0.0", "1.12.0"), .orderedDescending)
        XCTAssertEqual(CleanerAuditBroker.compareVersionStrings("1.12.0", "1.12.0"), .orderedSame)
    }

    // MARK: - #8 Power: PowerBroker Charge Guard, Sailing, Heat & Triggers

    func testPowerChargeGuardSailingHeatTopUpAndUnprivilegedFallback() {
        let broker = PowerBroker()
        let unprivSMC = PrivateAPIGuards.SMCCapability(
            canRead: true,
            canWrite: false,
            requiresPrivilegedHelper: true,
            fallbackReason: "unprivileged"
        )
        let config = ChargeGuardConfig(
            enabled: true,
            limitPercent: 80,
            sailingDeltaPercent: 5,
            heatProtectionEnabled: true,
            heatLimitCelsius: 39.0,
            topUpActive: false
        )

        // 1. 70% 충전 중 -> 정상 충전
        let e1 = broker.evaluateChargeGuard(percentage: 70, isPluggedIn: true, temperatureC: 32.0, config: config, smcCapability: unprivSMC)
        XCTAssertEqual(e1.mode, .normal)
        XCTAssertFalse(e1.shouldInhibitCharging)

        // 2. 80% 도달 -> 상한 억제 + 비특권 알림 폴백
        let e2 = broker.evaluateChargeGuard(percentage: 80, isPluggedIn: true, temperatureC: 33.0, config: config, smcCapability: unprivSMC)
        XCTAssertEqual(e2.mode, .limiting)
        XCTAssertTrue(e2.shouldInhibitCharging)
        XCTAssertFalse(e2.smcApplied)
        XCTAssertTrue(e2.shouldAlertLimitReached)

        // 3. 77%로 하락 -> 세일링 히스테리시스 유지 (75%까지 재충전 대기)
        let e3 = broker.evaluateChargeGuard(percentage: 77, isPluggedIn: true, temperatureC: 33.0, config: config, smcCapability: unprivSMC)
        XCTAssertEqual(e3.mode, .sailing)
        XCTAssertTrue(e3.shouldInhibitCharging)
        XCTAssertEqual(e3.sailingFloorPercent, 75)

        // 4. 75% 하한 도달 -> 세일링 해제 및 재충전 시작
        let e4 = broker.evaluateChargeGuard(percentage: 75, isPluggedIn: true, temperatureC: 33.0, config: config, smcCapability: unprivSMC)
        XCTAssertEqual(e4.mode, .normal)
        XCTAssertFalse(e4.shouldInhibitCharging)

        // 5. Top Up 100% 활성 시 상한 무시하고 충전 허용
        var topUpCfg = config
        topUpCfg.topUpActive = true
        let e5 = broker.evaluateChargeGuard(percentage: 85, isPluggedIn: true, temperatureC: 34.0, config: topUpCfg, smcCapability: unprivSMC)
        XCTAssertEqual(e5.mode, .topUp)
        XCTAssertFalse(e5.shouldInhibitCharging)

        // 6. 과열 보호(41°C >= 39°C)는 Top Up보다도 최우선으로 충전 차단
        let e6 = broker.evaluateChargeGuard(percentage: 60, isPluggedIn: true, temperatureC: 41.0, config: topUpCfg, smcCapability: unprivSMC)
        XCTAssertEqual(e6.mode, .heatPaused)
        XCTAssertTrue(e6.shouldInhibitCharging)
    }

    func testPowerConditionalTriggersDisplaySleepAndDriveAlive() throws {
        let rules = [
            KeepAwakeTriggerRule(name: "Xcode", kind: .appRunning, enabled: true, targetAppBundleID: "com.apple.dt.Xcode", allowDisplaySleep: true),
            KeepAwakeTriggerRule(name: "AC Power", kind: .onACPower, enabled: true),
            KeepAwakeTriggerRule(name: "Battery > 50%", kind: .batteryAbove, enabled: true, minBatteryPercent: 50),
            KeepAwakeTriggerRule(name: "Ext Display", kind: .externalDisplayConnected, enabled: false)
        ]

        let ctx = TriggerEvaluationContext(
            runningBundleIDs: ["com.apple.dt.Xcode", "com.apple.Safari"],
            isPluggedIn: false,
            batteryPercent: 40,
            externalDisplayCount: 1
        )
        let matched = PowerBroker.evaluateTriggers(rules, context: ctx)
        XCTAssertEqual(matched.map(\.name), ["Xcode"], "활성 조건이 일치하는 Xcode 규칙만 매칭되어야 합니다.")

        // Keep Awake Display Sleep Only assertion & cleanup
        let broker = PowerBroker()
        XCTAssertTrue(broker.setKeepAwake(enabled: true, durationMinutes: 10, allowDisplaySleep: true))
        XCTAssertTrue(broker.isKeepAwakeActive())
        let snap = broker.snapshot()
        XCTAssertTrue(snap.allowDisplaySleepOnly)
        XCTAssertGreaterThan(snap.awakeRemainingMinutes, 0)
        broker.disableKeepAwake()
        XCTAssertFalse(broker.isKeepAwakeActive())

        // Drive Alive read-only ping on temp directory
        let tmpVol = FileManager.default.temporaryDirectory
        broker.configureDriveAlive(enabled: true, volumePaths: [tmpVol.path], intervalSeconds: 120)
        let pingCount = broker.pingDriveAliveVolumes()
        XCTAssertEqual(pingCount, 1)
        XCTAssertEqual(broker.currentDriveAliveStatus().totalPings, 1)
        broker.teardownAll()
    }

    // MARK: - Flagship Lifecycle & Zero-Residue 0-Byte Purge Verification

    @MainActor
    func testFlagshipSystemHWLifecycleAndZeroResiduePurge() throws {
        let fm = FileManager.default
        let vaultRoot = fm.temporaryDirectory.appendingPathComponent("modiv-sys-hw-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: vaultRoot) }

        let host = try PluginHost(vaultRootURL: vaultRoot, keychain: InMemoryKeychainVault(), autoRestore: false)
        var events: [(String, FlagshipLifecycleEvent)] = []
        host.onFlagshipLifecycle = { id, ev in
            events.append((id, ev))
        }

        let targetIDs = [FlagshipCatalog.statsID, FlagshipCatalog.cleanerID, FlagshipCatalog.powerID]

        for id in targetIDs {
            let rec = try host.installFromMarketplace(pluginID: id)
            XCTAssertEqual(rec.manifest.runtimeKind, .nativeFlagship)
            XCTAssertEqual(rec.state, .active)

            // Zero-Residue 볼트 KV 설정 쓰기 검증
            try host.vault.setKV(pluginID: id, key: "test_pref", value: "enabled")
            XCTAssertEqual(try host.vault.getKV(pluginID: id, key: "test_pref"), "enabled")

            // 일시 중지(.suspend) -> 재개(.activate)
            host.toggleRestrictedMode(pluginID: id)
            XCTAssertEqual(host.installedPlugins[id]?.state, .restricted)
            host.toggleRestrictedMode(pluginID: id)
            XCTAssertEqual(host.installedPlugins[id]?.state, .active)

            // 6단계 0-Byte 완전 삭제 검증
            let report = try host.purgePlugin(pluginID: id, backupBeforeDelete: false)
            XCTAssertEqual(report.totalRemainingBytes, 0, "\(id) 0-Byte 삭제 후 잔여 바이트는 0이어야 합니다.")
            XCTAssertEqual(report.remainingKVRows, 0)
            XCTAssertTrue(report.isZeroResidueVerified)
            XCTAssertEqual(host.vault.countPluginPlistsInUserPreferences(), 0)
        }

        for id in targetIDs {
            let modEvents = events.filter { $0.0 == id }.map(\.1)
            XCTAssertEqual(modEvents, [.activate, .suspend, .activate, .teardown], "\(id) 라이프사이클 순서가 일치해야 합니다.")
        }
    }
}
