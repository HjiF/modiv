import Foundation
import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class Wave2FlagshipsTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-wave2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    // #18 Wellness: 20-20-20 EyeBreak State Machine & Mechanical Switch DSP
    func testWellnessEyeBreakStateMachineAndSwitchDSP() {
        var sm = EyeBreakStateMachine(workIntervalSeconds: 120, breakDurationSeconds: 20, idlePauseThresholdSeconds: 60)
        // 유휴 시간 70초 -> 자동 일시정지
        XCTAssertEqual(sm.tick(deltaSeconds: 10, systemIdleSeconds: 70), .pausedIdle)
        XCTAssertEqual(sm.elapsedWorkSeconds, 0)

        // 정상 작업 누적 -> 휴식 도래
        XCTAssertEqual(sm.tick(deltaSeconds: 60, systemIdleSeconds: 0), .working)
        XCTAssertEqual(sm.tick(deltaSeconds: 60, systemIdleSeconds: 0), .breakDue)
        XCTAssertEqual(sm.remainingBreakSeconds, 20)

        // 휴식 완료 -> 완료 횟수 +1
        XCTAssertEqual(sm.tick(deltaSeconds: 20, systemIdleSeconds: 0), .working)
        XCTAssertEqual(sm.completedBreaksToday, 1)

        // 4종 기계식 스위치 프로시저럴 PCM 합성 검증 (비어있지 않고 클리핑 없음)
        for profile in MechanicalSwitchProfile.allCases {
            let samples = MechanicalKeySoundDSP.synthesizeSwitchSamples(profile: profile, isKeyDown: true, volume: 0.7)
            XCTAssertGreaterThan(samples.count, 500)
            let peak = samples.map { abs($0) }.max() ?? 0
            XCTAssertGreaterThan(peak, 0.01)
            XCTAssertLessThanOrEqual(peak, 0.99)
        }
    }

    // #19 TimeTracker: Segment Merge, Idle Cutoff, Focus Score & CSV Export
    func testTimeTrackerClassificationFocusScoreAndCSV() {
        let tracker = TimeTrackerBroker()
        let base = Date(timeIntervalSince1970: 1_798_250_000)

        // Xcode 600초(연속 병합), Slack 200초, 유휴 300초(무시되어야 함)
        tracker.recordSample(bundleID: "com.apple.dt.Xcode", appName: "Xcode", durationSeconds: 300, now: base, idleSeconds: 0)
        tracker.recordSample(bundleID: "com.apple.dt.Xcode", appName: "Xcode", durationSeconds: 300, now: base.addingTimeInterval(305), idleSeconds: 0)
        tracker.recordSample(bundleID: "com.tinyspeck.slackmacgap", appName: "Slack", durationSeconds: 200, now: base.addingTimeInterval(700), idleSeconds: 0)
        tracker.recordSample(bundleID: "com.apple.Safari", appName: "Safari", durationSeconds: 100, now: base.addingTimeInterval(950), idleSeconds: 200)

        XCTAssertEqual(tracker.currentSessions().count, 2, "연속 Xcode 샘플은 병합되고 유휴 샘플은 제외되어야 합니다.")
        let sum = tracker.summarize()
        XCTAssertEqual(sum.totalActiveSeconds, 800)
        XCTAssertEqual(sum.deepWorkSeconds, 600)
        XCTAssertGreaterThanOrEqual(sum.focusScore, 85)

        let csv = tracker.exportCSV()
        XCTAssertTrue(csv.contains("com.apple.dt.Xcode"))
        XCTAssertTrue(csv.contains("coding"))
    }

    // #20 NetGuard: Socket Parser, Persistence Scanner & Wi-Fi SNR
    func testNetGuardSocketParserPersistenceAndWiFiSNR() throws {
        let sampleLsof = """
        COMMAND   PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
        Safari   1234 user   12u  IPv4 0x1234      0t0  TCP 192.168.0.10:51234->142.250.196.78:443 (ESTABLISHED)
        node     5678 user   18u  IPv4 0x5678      0t0  TCP 127.0.0.1:5173->127.0.0.1:51299 (ESTABLISHED)
        """
        let rows = NetGuardBroker.parseLsofSocketOutput(sampleLsof)
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[0].isExternal)
        XCTAssertFalse(rows[1].isExternal)

        // 격리 임시 폴더에 샘플 LaunchAgent plist 작성 후 스캔 검증
        let fakeAgents = tempRoot.appendingPathComponent("LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeAgents, withIntermediateDirectories: true)
        let plistDict: [String: Any] = [
            "Label": "com.example.demo.agent",
            "ProgramArguments": ["/nonexistent/demo_binary"],
            "RunAtLoad": true
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        try plistData.write(to: fakeAgents.appendingPathComponent("com.example.demo.plist"))

        let items = NetGuardBroker().scanPersistence(directories: [("테스트", fakeAgents.path)])
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].label, "com.example.demo.agent")
        XCTAssertEqual(items[0].trustLevel, .missingBinary)

        let wifi = WiFiDiagnosticsSnapshot(ssid: "Office-5G", channel: 36, bandLabel: "5 GHz", rssiDBm: -52, noiseDBm: -92, transmitRateMbps: 866, securityLabel: "WPA3 (안전)")
        XCTAssertEqual(wifi.snrDB, 40)
        XCTAssertEqual(wifi.qualityLabelKo, "최상 (안정)")
    }
}
