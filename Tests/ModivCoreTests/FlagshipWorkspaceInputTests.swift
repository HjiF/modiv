import CoreGraphics
import Foundation
import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class FlagshipWorkspaceInputTests: XCTestCase {

    // MARK: - #5 NotchShelfBroker & MenuBarManagerBroker Tests

    func testNotchShelfReferenceOnlyStackAndZIPDitto() throws {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("modiv-shelf-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        let fileA = tmpDir.appendingPathComponent("alpha.txt")
        let fileB = tmpDir.appendingPathComponent("beta.json")
        try Data("hello modiv shelf alpha".utf8).write(to: fileA)
        try Data("{\"ok\":true}".utf8).write(to: fileB)

        let broker = NotchShelfBroker()
        let afterFiles = broker.addFileURLs([fileA, fileB, fileA]) // 중복 경로 차단 검증
        XCTAssertEqual(afterFiles.count, 2, "동일 경로 파일은 중복 적재되지 않아야 합니다.")
        XCTAssertGreaterThan(broker.totalReferencedBytes(), 0)

        let urlItem = broker.addWebURL("https://example.com/docs")
        XCTAssertNotNil(urlItem)
        let textItem = broker.addText("Modiv Zero-Residue Snippet")
        XCTAssertNotNil(textItem)
        XCTAssertEqual(broker.itemsSnapshot().count, 4)

        // JSON 직렬화 라운드트립
        let exportedItems = broker.exportItemsJSON()
        let restoredBroker = NotchShelfBroker()
        restoredBroker.importItemsJSON(exportedItems)
        XCTAssertEqual(restoredBroker.itemsSnapshot().count, 4)

        // ditto 기반 ZIP 압축 검증
        let zipOutDir = tmpDir.appendingPathComponent("out", isDirectory: true)
        try fm.createDirectory(at: zipOutDir, withIntermediateDirectories: true)
        let zipResult = broker.compressItemsToZIP(outputDirectory: zipOutDir)
        switch zipResult {
        case .success(let zipURL):
            XCTAssertTrue(fm.fileExists(atPath: zipURL.path))
            XCTAssertEqual(zipURL.pathExtension.lowercased(), "zip")
            let attrs = try fm.attributesOfItem(atPath: zipURL.path)
            let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
            XCTAssertGreaterThan(size, 22, "유효한 ZIP 아카이브 바이트가 생성되어야 합니다.")
        case .failure(let err):
            XCTFail("ditto ZIP 압축 실패: \(err)")
        }

        // 드래그 아웃 자동 정리 검증
        if let firstID = broker.itemsSnapshot().first?.id {
            broker.handleDragOutCompleted(itemID: firstID)
            XCTAssertEqual(broker.itemsSnapshot().count, 3)
        }
        broker.clearItems()
        XCTAssertTrue(broker.itemsSnapshot().isEmpty)
    }

    func testDragShakeDetectorTriggersOnRapidReversalsOnly() {
        let detector = DragShakeDetector()

        // 일방향 부드러운 드래그는 흔들기로 오탐지되면 안 됨
        var steadyTriggered = false
        for i in 0..<12 {
            if detector.recordSample(x: Double(100 + i * 24), y: 200, timestamp: 1.0 + Double(i) * 0.03) {
                steadyTriggered = true
            }
        }
        XCTAssertFalse(steadyTriggered, "단방향 드래그에서 흔들기가 오탐지되어선 안 됩니다.")

        // 빠른 좌우 방향 반전 5회 -> 흔들기 감지 성공
        detector.reset()
        let shakeXs: [Double] = [300, 340, 290, 345, 285, 350, 280]
        var detectedCount = 0
        for (idx, x) in shakeXs.enumerated() {
            if detector.recordSample(x: x, y: 200, timestamp: 10.0 + Double(idx) * 0.04, sensitivity: 1.0) {
                detectedCount += 1
            }
        }
        XCTAssertEqual(detectedCount, 1, "빠른 드래그 흔들기 시 정확히 1회(쿨다운 적용) 트리거되어야 합니다.")
    }

    func testNotchShelfLANHTTPHelpersAndServerLifecycle() {
        XCTAssertEqual(
            NotchShelfBroker.parseHTTPRequestPath("GET /abc12345/file/0 HTTP/1.1\r\nHost: 192.168.0.5\r\n\r\n"),
            "/abc12345/file/0"
        )
        XCTAssertNil(NotchShelfBroker.parseHTTPRequestPath("POST /abc HTTP/1.1\r\n\r\n"))

        let sampleItem = NotchShelfItem(kind: .file, title: "Report <v1>.pdf", path: "/tmp/a.pdf", sizeBytes: 4096)
        let html = NotchShelfBroker.buildLANIndexHTML(token: "tok99", files: [sampleItem])
        XCTAssertTrue(html.contains("/tok99/file/0"))
        XCTAssertTrue(html.contains("Report &lt;v1&gt;.pdf"), "HTML 특수문자가 안전하게 이스케이프되어야 합니다.")

        let broker = NotchShelfBroker()
        let startRes = broker.startLANShare(preferredPort: 0)
        switch startRes {
        case .success(let session):
            XCTAssertTrue(session.isRunning)
            XCTAssertGreaterThan(session.port, 0)
            XCTAssertFalse(session.token.isEmpty)
            XCTAssertTrue(session.shareURL.contains(":\(session.port)/\(session.token)"))
        case .failure:
            // 샌드박스 환경에서 리스너 바인딩이 제한되는 경우를 제외한 일반 실행에서는 성공해야 함
            break
        }
        broker.stopLANShare()
        XCTAssertFalse(broker.currentLANSession().isRunning)
    }

    func testMenuBarNotchGeometryNotchAndExternalMonitor() {
        // 14인치 MacBook Pro 노치 모델 시뮬레이션
        let notched = MenuBarManagerBroker.computeGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
            auxTopLeft: CGRect(x: 0, y: 944, width: 654, height: 38),
            auxTopRight: CGRect(x: 858, y: 944, width: 654, height: 38),
            displayName: "Built-in Liquid Retina XDR"
        )
        XCTAssertTrue(notched.hasNotch)
        XCTAssertEqual(notched.notchWidth, 204, accuracy: 0.5)
        XCTAssertEqual(notched.rightSafeWidth, 654, accuracy: 0.5)
        XCTAssertEqual(notched.menuBarHeight, 38, accuracy: 0.5)

        // 비노치 외장 4K 모니터 시뮬레이션 -> 상단 중앙 가상 필 폴백
        let external = MenuBarManagerBroker.computeGeometry(
            frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415),
            auxTopLeft: nil,
            auxTopRight: nil,
            displayName: "LG UltraFine"
        )
        XCTAssertFalse(external.hasNotch)
        XCTAssertEqual(external.notchWidth, 196, accuracy: 0.5)
        XCTAssertEqual(external.notchFrame.midX, 1512 + 1280, accuracy: 0.5)

        let mbBroker = MenuBarManagerBroker()
        let json = mbBroker.exportConfigJSON()
        XCTAssertTrue(json.contains("separatorEnabled"))
    }

    // MARK: - #9 WindowBroker & WindowSwitcherEngine Tests

    func testWindowBroker22PresetsAndCustomGapGeometry() {
        XCTAssertGreaterThanOrEqual(WindowBroker.layoutCatalog.count, 20, "최소 20종 이상 레이아웃 프리셋이 제공되어야 합니다.")
        let ids = Set(WindowBroker.layoutCatalog.map(\.id))
        XCTAssertEqual(ids.count, WindowBroker.layoutCatalog.count, "프리셋 ID 중복 금지")

        let broker = WindowBroker()
        let screen = CGRect(x: 0, y: 30, width: 1600, height: 900)
        let gap: CGFloat = 12

        let left = broker.targetRect(for: "left", visibleBounds: screen, gap: gap)
        let right = broker.targetRect(for: "right", visibleBounds: screen, gap: gap)
        XCTAssertEqual(left.minX, screen.minX + gap, accuracy: 0.01)
        XCTAssertEqual(right.minX - left.maxX, gap, accuracy: 0.01, "좌/우 인접 창 사이 간격이 정확히 gap이어야 합니다.")
        XCTAssertEqual(right.maxX, screen.maxX - gap, accuracy: 0.01)
        XCTAssertEqual(left.width, right.width, accuracy: 0.01)

        // 3분할 정밀 대칭 검증
        let t1 = broker.targetRect(for: "left_third", visibleBounds: screen, gap: gap)
        let t2 = broker.targetRect(for: "center_third", visibleBounds: screen, gap: gap)
        let t3 = broker.targetRect(for: "right_third", visibleBounds: screen, gap: gap)
        XCTAssertEqual(t2.minX - t1.maxX, gap, accuracy: 0.01)
        XCTAssertEqual(t3.minX - t2.maxX, gap, accuracy: 0.01)
        XCTAssertEqual(t1.width, t3.width, accuracy: 0.01)

        // 6분할 비겹침 검증
        let sixths = (1...6).map { broker.targetRect(for: "sixth_\($0)", visibleBounds: screen, gap: gap) }
        for i in 0..<sixths.count {
            for j in (i + 1)..<sixths.count {
                XCTAssertFalse(sixths[i].intersects(sixths[j]), "6분할 셀은 서로 겹치지 않아야 합니다.")
            }
        }
    }

    func testWindowMonitorProjectionAndEdgeStashing() {
        let laptop = CGRect(x: 0, y: 38, width: 1512, height: 944)
        let wide = CGRect(x: 1512, y: 25, width: 2560, height: 1415)
        let leftHalfLaptop = CGRect(x: 0, y: 38, width: 756, height: 944)

        let projected = WindowBroker.projectRect(leftHalfLaptop, fromScreen: laptop, toScreen: wide)
        XCTAssertEqual(projected.minX, wide.minX, accuracy: 1.0)
        XCTAssertEqual(projected.width, wide.width * 0.5, accuracy: 2.0)
        XCTAssertEqual(projected.height, wide.height, accuracy: 2.0)

        let sampleWin = CGRect(x: 200, y: 120, width: 600, height: 500)
        let stashedLeft = WindowBroker.stashedRect(original: sampleWin, visibleBounds: laptop, edge: .left, peekWidth: 28)
        XCTAssertEqual(stashedLeft.maxX, laptop.minX + 28, accuracy: 0.5, "좌측 스태시 시 우측 28pt만 화면에 노출되어야 합니다.")

        let stashedRight = WindowBroker.stashedRect(original: sampleWin, visibleBounds: laptop, edge: .right, peekWidth: 28)
        XCTAssertEqual(stashedRight.minX, laptop.maxX - 28, accuracy: 0.5, "우측 스태시 시 좌측 28pt만 화면에 노출되어야 합니다.")
    }

    func testWorkspaceSnapshotAndAppRuleSerialization() {
        let slots = [
            WorkspaceWindowSlot(bundleID: "com.apple.Terminal", appName: "Terminal", titleHint: "zsh", displayIndex: 0, normalizedX: 0, normalizedY: 0, normalizedW: 0.33, normalizedH: 1.0),
            WorkspaceWindowSlot(bundleID: "com.apple.dt.Xcode", appName: "Xcode", titleHint: "Modiv", displayIndex: 1, normalizedX: 0.33, normalizedY: 0, normalizedW: 0.67, normalizedH: 1.0)
        ]
        let ws = WorkspaceSnapshot(name: "Coding Dual", iconSymbol: "chevron.left.forwardslash.chevron.right", displayCount: 2, slots: slots)
        let json = WindowBroker.encodeWorkspacesJSON([ws])
        let decoded = WindowBroker.decodeWorkspacesJSON(json)

        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].name, "Coding Dual")
        XCTAssertEqual(decoded[0].displayCount, 2)
        XCTAssertEqual(decoded[0].slots.count, 2)
        XCTAssertEqual(decoded[0].slots[1].bundleID, "com.apple.dt.Xcode")
        XCTAssertEqual(decoded[0].slots[1].normalizedW, 0.67, accuracy: 0.001)

        let rule = AppWindowRule(bundleID: "com.tinyspeck.slackmacgap", appName: "Slack", preset: "right_third", displayIndex: 0, enabled: true)
        let ruleJSON = WindowBroker.encodeAppRulesJSON([rule])
        let decodedRules = WindowBroker.decodeAppRulesJSON(ruleJSON)
        XCTAssertEqual(decodedRules, [rule])
    }

    func testDragToEdgeSnapZonesGlobalShortcutsAndVaultIPCHook() throws {
        // 1. Rectangle-style Drag-to-Edge 8존(4가장자리 + 4코너) + 중앙 무간섭 정밀 검증
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visible = CGRect(x: 0, y: 60, width: 1512, height: 884) // y: 60...944

        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 5, y: 500), screenFrame: screen, visibleFrame: visible), "left")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 1506, y: 500), screenFrame: screen, visibleFrame: visible), "right")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 750, y: 940), screenFrame: screen, visibleFrame: visible), "maximize")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 750, y: 64), screenFrame: screen, visibleFrame: visible), "bottom")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 10, y: 938), screenFrame: screen, visibleFrame: visible), "top_left")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 1504, y: 938), screenFrame: screen, visibleFrame: visible), "top_right")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 10, y: 66), screenFrame: screen, visibleFrame: visible), "bottom_left")
        XCTAssertEqual(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 1504, y: 66), screenFrame: screen, visibleFrame: visible), "bottom_right")
        XCTAssertNil(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 750, y: 500), screenFrame: screen, visibleFrame: visible))

        // 1-b. 상단 제목표시줄 일반 이동(메뉴바 아래 12pt)은 오작동 최대화되지 않고, allowTopMaximize=false 시 상단 최대화 차단 검증
        XCTAssertNil(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 750, y: 932), screenFrame: screen, visibleFrame: visible))
        XCTAssertNil(WindowSwitcherEngine.resolveDragEdgePreset(cursor: CGPoint(x: 750, y: 942), screenFrame: screen, visibleFrame: visible, allowTopMaximize: false))

        // 1-c. 가장자리 머무름 딜레이(240ms) 상태기: 딜레이 전 놓으면 스냅 미발동, 딜레이 경과 후 무장, 이탈 시 즉시 해제
        var dwell = DragEdgeDwellTracker()
        XCTAssertFalse(dwell.update(candidatePreset: "maximize", candidateDisplayIndex: 0, now: 10.00, delaySeconds: 0.24))
        XCTAssertNil(dwell.armedPreset)
        XCTAssertFalse(dwell.update(candidatePreset: "maximize", candidateDisplayIndex: 0, now: 10.18, delaySeconds: 0.24))
        XCTAssertNil(dwell.armedPreset)
        XCTAssertTrue(dwell.update(candidatePreset: "maximize", candidateDisplayIndex: 0, now: 10.25, delaySeconds: 0.24))
        XCTAssertEqual(dwell.armedPreset, "maximize")
        XCTAssertTrue(dwell.update(candidatePreset: nil, candidateDisplayIndex: nil, now: 10.28, delaySeconds: 0.24))
        XCTAssertNil(dwell.armedPreset)

        // 설정 JSON 역호환 (신규 필드 없어도 기본 240ms + topEdgeMaximize=true 복원)
        let legacyDwellJSON = #"{"dragToEdgeEnabled":true,"globalShortcutsEnabled":true,"unsnapOnDrag":true,"altTabEnabled":true,"loopRadialEnabled":true,"loopTriggerKey":"option","showGhostPreview":true,"liveThumbnailsEnabled":true,"extendedThirdsRing":false}"#
        let decodedSettings = try JSONDecoder().decode(WindowSwitcherSettings.self, from: Data(legacyDwellJSON.utf8))
        XCTAssertEqual(decodedSettings.dragSnapDelayMs, 240)
        XCTAssertTrue(decodedSettings.topEdgeMaximizeEnabled)

        // 2. Rectangle 표준 17종 전역 단축키 매핑 검증
        let ctrlOpt: CGEventFlags = [.maskControl, .maskAlternate]
        let ctrlOptCmd: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 123, flags: ctrlOpt), .snap("left"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 124, flags: ctrlOpt), .snap("right"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 126, flags: ctrlOpt), .snap("top"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 125, flags: ctrlOpt), .snap("bottom"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 36, flags: ctrlOpt), .snap("maximize"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 8, flags: ctrlOpt), .snap("center"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 51, flags: ctrlOpt), .restore)
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 32, flags: ctrlOpt), .snap("top_left"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 34, flags: ctrlOpt), .snap("top_right"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 38, flags: ctrlOpt), .snap("bottom_left"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 40, flags: ctrlOpt), .snap("bottom_right"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 2, flags: ctrlOpt), .snap("left_third"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 3, flags: ctrlOpt), .snap("center_third"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 5, flags: ctrlOpt), .snap("right_third"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 14, flags: ctrlOpt), .snap("left_two_thirds"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 17, flags: ctrlOpt), .snap("right_two_thirds"))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 123, flags: ctrlOptCmd), .moveMonitor(.previous))
        XCTAssertEqual(WindowSwitcherEngine.resolveGlobalSnapShortcut(keyCode: 124, flags: ctrlOptCmd), .moveMonitor(.next))

        // 3. 기본 설정 자동 ON & 구 JSON 역호환 검증
        let legacyJSON = #"{"altTabEnabled":true,"loopRadialEnabled":true,"loopTriggerKey":"option","showGhostPreview":true,"liveThumbnailsEnabled":true,"extendedThirdsRing":false}"#
        let decoded = try JSONDecoder().decode(WindowSwitcherSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(decoded.dragToEdgeEnabled)
        XCTAssertTrue(decoded.globalShortcutsEnabled)
        XCTAssertTrue(decoded.unsnapOnDrag)

        // 4. VaultStorage.onDidWriteKV 코어 데몬 IPC 동기화 훅 발사 검증
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("modiv-ipc-hook-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let vault = try VaultStorage(rootURL: tmp)
        var captured: (String, String)?
        vault.onDidWriteKV = { pid, key in captured = (pid, key) }
        try vault.setKV(pluginID: "modiv.window", key: "window_gap_px", value: "12")
        XCTAssertEqual(captured?.0, "modiv.window")
        XCTAssertEqual(captured?.1, "window_gap_px")
    }

    func testLoopRadialAngleToSnapPresetMapping() {
        let origin = CGPoint(x: 500, y: 500)

        // 중앙 데드존 -> maximize
        let centerRes = WindowSwitcherEngine.resolveRadialPreset(origin: origin, cursor: CGPoint(x: 510, y: 505), deadZone: 28)
        XCTAssertEqual(centerRes.preset, "maximize")
        XCTAssertTrue(centerRes.isCenterZone)

        // 8방향 45도 섹터 정밀 검증 (Y-up AppKit 좌표계)
        let expected: [(dx: CGFloat, dy: CGFloat, preset: String)] = [
            (60, 0, "right"),
            (50, 50, "top_right"),
            (0, 60, "top"),
            (-50, 50, "top_left"),
            (-60, 0, "left"),
            (-50, -50, "bottom_left"),
            (0, -60, "bottom"),
            (50, -50, "bottom_right")
        ]
        for tc in expected {
            let res = WindowSwitcherEngine.resolveRadialPreset(
                origin: origin,
                cursor: CGPoint(x: origin.x + tc.dx, y: origin.y + tc.dy),
                deadZone: 28
            )
            XCTAssertEqual(res.preset, tc.preset, "dx=\(tc.dx), dy=\(tc.dy) 매핑 오류")
            XCTAssertFalse(res.isCenterZone)
        }

        // Y-down SwiftUI 좌표 반전 검증 (화면 위쪽 = -dy -> top)
        let topYDown = WindowSwitcherEngine.resolveRadialPreset(
            origin: origin,
            cursor: CGPoint(x: origin.x, y: origin.y - 60),
            deadZone: 28,
            yDownCoordinate: true
        )
        XCTAssertEqual(topYDown.preset, "top")

        // 확장 외곽 3분할 링 검증
        let outerLeft = WindowSwitcherEngine.resolveRadialPreset(
            origin: origin,
            cursor: CGPoint(x: origin.x - 120, y: origin.y),
            deadZone: 28,
            extendedThirds: true,
            outerThirdsRadius: 100
        )
        XCTAssertEqual(outerLeft.preset, "left_third")
    }

    func testAltTabFuzzyWindowFilter() {
        let cards = [
            LiveWindowCard(id: 1, pid: 100, bundleID: "com.apple.Safari", appName: "Safari", title: "GitHub Pull Request", frame: .zero, isMinimized: false, isOnScreen: true),
            LiveWindowCard(id: 2, pid: 101, bundleID: "com.apple.Terminal", appName: "Terminal", title: "swift test", frame: .zero, isMinimized: false, isOnScreen: true),
            LiveWindowCard(id: 3, pid: 102, bundleID: "com.microsoft.VSCode", appName: "Visual Studio Code", title: "WindowBroker.swift", frame: .zero, isMinimized: true, isOnScreen: false)
        ]

        XCTAssertEqual(WindowSwitcherEngine.fuzzyFilter(cards, query: "term").first?.id, 2)
        XCTAssertEqual(WindowSwitcherEngine.fuzzyFilter(cards, query: "github").first?.id, 1)
        XCTAssertEqual(WindowSwitcherEngine.fuzzyFilter(cards, query: "vsc").first?.id, 3)
        XCTAssertTrue(WindowSwitcherEngine.fuzzyFilter(cards, query: "zzzz").isEmpty)
    }

    // MARK: - #11 InputSourceBroker & PointerInertiaEngine Tests

    func testInputSourceBadgeAndAppURLRuleResolution() {
        let ko = InputSourceBroker.badgeSymbol(for: "com.apple.inputmethod.Korean.2SetKorean", localizedName: "2-Set Korean")
        XCTAssertEqual(ko.symbol, "한")
        XCTAssertTrue(ko.isKorean)

        let en = InputSourceBroker.badgeSymbol(for: "com.apple.keylayout.ABC", localizedName: "ABC")
        XCTAssertEqual(en.symbol, "A")
        XCTAssertFalse(en.isKorean)

        let jp = InputSourceBroker.badgeSymbol(for: "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese", localizedName: "Hiragana")
        XCTAssertEqual(jp.symbol, "あ")

        // 도메인 매칭 정밀성 검증 (서브도메인 허용, 위장 도메인 차단)
        XCTAssertEqual(InputSourceBroker.extractHost(from: "https://docs.github.com/en/actions"), "docs.github.com")
        XCTAssertTrue(InputSourceBroker.domainMatches(host: "docs.github.com", pattern: "github.com"))
        XCTAssertTrue(InputSourceBroker.domainMatches(host: "github.com", pattern: "github.com"))
        XCTAssertFalse(InputSourceBroker.domainMatches(host: "evilgithub.com", pattern: "github.com"))

        // 규칙 우선순위 검증: URL 규칙 > 앱 규칙
        let broker = InputSourceBroker()
        broker.upsertAppRule(AppInputRule(
            bundleID: "com.apple.Safari",
            appName: "Safari",
            inputSourceID: "com.apple.inputmethod.Korean.2SetKorean",
            inputSourceName: "두벌식"
        ))
        broker.upsertURLRule(URLInputRule(
            domainPattern: "github.com",
            inputSourceID: "com.apple.keylayout.ABC",
            inputSourceName: "ABC"
        ))

        XCTAssertEqual(
            broker.resolveTargetInputSourceID(bundleID: "com.apple.Safari", activeURL: "https://github.com/openai"),
            "com.apple.keylayout.ABC",
            "URL 도메인 규칙이 앱 기본 규칙보다 우선 적용되어야 합니다."
        )
        XCTAssertEqual(
            broker.resolveTargetInputSourceID(bundleID: "com.apple.Safari", activeURL: "https://naver.com"),
            "com.apple.inputmethod.Korean.2SetKorean",
            "URL 미일치 시 앱 규칙으로 폴백해야 합니다."
        )

        broker.updateSettings { $0.autoSwitchEnabled = false }
        XCTAssertNil(broker.resolveTargetInputSourceID(bundleID: "com.apple.Safari", activeURL: "https://github.com"))
    }

    func testPointerScrollInversionAnd120HzInertiaPhysics() {
        let engine = PointerInertiaEngine()
        engine.updateSettings { cfg in
            cfg.reverseExternalMouseWheel = true
            cfg.smoothScrollEnabled = true
            cfg.excludedBundleIDs = ["com.valvesoftware.steam"]
        }

        // 1. 내장 트랙패드 (isContinuous == true) -> 절대 수정하지 않음
        let trackpad = engine.transformScrollDelta(isContinuous: true, deltaY: 5, deltaX: 0, frontmostBundleID: "com.apple.Safari")
        XCTAssertFalse(trackpad.isExternalWheel)
        XCTAssertFalse(trackpad.shouldModify)
        XCTAssertEqual(trackpad.deltaY, 5)

        // 2. 외장 마우스 휠 (isContinuous == false) -> 독립 반전 적용
        let mouse = engine.transformScrollDelta(isContinuous: false, deltaY: 3, deltaX: 0, frontmostBundleID: "com.apple.Safari")
        XCTAssertTrue(mouse.isExternalWheel)
        XCTAssertTrue(mouse.shouldModify)
        XCTAssertEqual(mouse.deltaY, -3)

        // 3. 제외 앱(게임/3D) -> 외장 마우스라도 원형 통과
        let excluded = engine.transformScrollDelta(isContinuous: false, deltaY: 3, deltaX: 0, frontmostBundleID: "com.valvesoftware.steam")
        XCTAssertTrue(excluded.isExternalWheel)
        XCTAssertFalse(excluded.shouldModify)
        XCTAssertEqual(excluded.deltaY, 3)

        // 4. 120Hz 물리 관성 감쇠 곡선 검증
        let curve = InertiaPhysicsState.simulateCurve(impulse: 1.0, stepPx: 36, friction: 0.90, speedMultiplier: 1.2, frames: 64)
        XCTAssertEqual(curve.count, 64)
        XCTAssertGreaterThan(curve[0], 0)
        XCTAssertGreaterThan(curve[0], curve[10], "관성 속도는 시간에 따라 부드럽게 감쇠해야 합니다.")
        XCTAssertGreaterThan(curve[10], curve[25])
        XCTAssertEqual(curve.last ?? 99, 0, accuracy: 0.5, "충분한 프레임 후 정지(0)에 수렴해야 합니다.")

        // 5. 반대 방향 급전환 제동 검증
        var physics = InertiaPhysicsState()
        physics.injectImpulse(deltaY: 2.0, deltaX: 0, stepPx: 40, speedMultiplier: 1.0)
        XCTAssertGreaterThan(physics.velocityY, 0)
        physics.injectImpulse(deltaY: -2.0, deltaX: 0, stepPx: 40, speedMultiplier: 1.0)
        XCTAssertLessThan(physics.velocityY, 0, "반대 방향 휠 입력 시 기존 관성을 즉시 제동하고 역방향으로 전환해야 합니다.")
    }

    // MARK: - Zero-Residue Vault Persistence & Purge Verification

    func testThreeFlagshipsVaultKVPersistenceAndZeroResiduePurge() throws {
        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("modiv-vault-ws-input-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let vault = try VaultStorage(rootURL: tmpRoot)
        let shelfBroker = NotchShelfBroker()
        let windowBroker = WindowBroker()
        let pointerEngine = PointerInertiaEngine()

        // 3종 설정을 Vault KV에만 기록 (UserDefaults/Preferences 0회)
        try vault.setKV(pluginID: FlagshipCatalog.shelfID, key: "shelf_settings_json", value: shelfBroker.exportSettingsJSON())
        try vault.setKV(pluginID: FlagshipCatalog.windowID, key: "window_gap_px", value: "12")
        try vault.setKV(pluginID: FlagshipCatalog.windowID, key: "workspaces_json", value: WindowBroker.encodeWorkspacesJSON([]))
        try vault.setKV(pluginID: FlagshipCatalog.inputID, key: "pointer_settings_json", value: pointerEngine.exportSettingsJSON())

        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.shelfID), 1)
        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.windowID), 2)
        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.inputID), 1)

        // 0-Byte KV 정리 검증
        _ = try vault.purgeKV(for: FlagshipCatalog.shelfID)
        _ = try vault.purgeKV(for: FlagshipCatalog.windowID)
        _ = try vault.purgeKV(for: FlagshipCatalog.inputID)

        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.shelfID), 0)
        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.windowID), 0)
        XCTAssertEqual(try vault.kvCount(for: FlagshipCatalog.inputID), 0)
        XCTAssertEqual(vault.countPluginPlistsInUserPreferences(), 0, "UserDefaults/Preferences에 모듈 plist가 생성되어선 안 됩니다.")
        _ = windowBroker
    }
}
