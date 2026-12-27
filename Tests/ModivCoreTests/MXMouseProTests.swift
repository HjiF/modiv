import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class MXMouseProTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-mxmouse-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testHIDPP20ExactPacketEncodingAndDecodingForMXMaster3() {
        // 1. Root getFeature(0x2201 AdjustableDPI)
        let rootPkt = HIDPP20Codec.encodeRootGetFeature(featureID: .adjustableDPI)
        XCTAssertEqual(rootPkt.count, 20)
        XCTAssertEqual(rootPkt[0], 0x11)
        XCTAssertEqual(rootPkt[1], 0xFF)
        XCTAssertEqual(rootPkt[2], 0x00)
        XCTAssertEqual(rootPkt[3], 0x0A)
        XCTAssertEqual(rootPkt[4], 0x22)
        XCTAssertEqual(rootPkt[5], 0x01)

        // 2. Set Hardware DPI = 1600 (0x0640) via 0x2201 func 3
        let dpiPkt = HIDPP20Codec.encodeSetSensorDPI(featureIndex: 0x0B, dpi: 1620)
        XCTAssertEqual(dpiPkt[2], 0x0B)
        XCTAssertEqual(dpiPkt[3], 0x3A) // func 3 | swID 0x0A
        XCTAssertEqual(dpiPkt[4], 0x00) // sensor 0
        XCTAssertEqual(dpiPkt[5], 0x06) // 1600 >> 8
        XCTAssertEqual(dpiPkt[6], 0x40) // 1600 & 0xFF
        XCTAssertEqual(HIDPP20Codec.decodeSensorDPI(report: dpiPkt), 1600)

        // 3. SmartShift Enhanced (0x2111 func 1 — Logitech official 50 + sens * -46 / 100)
        let ssOn = HIDPP20Codec.encodeSetSmartShiftEnhanced(
            featureIndex: 0x09,
            wheelMode: .ratchet,
            smartShiftEnabled: true,
            sensitivity: 65,
            torque: 55
        )
        XCTAssertEqual(ssOn[3], 0x1A)
        XCTAssertEqual(ssOn[4], MXWheelPhysicalMode.ratchet.rawValue)
        XCTAssertEqual(ssOn[5], 20) // round(50 + 65 * -46 / 100) = 20
        XCTAssertEqual(ssOn[6], 55)

        let ssOff = HIDPP20Codec.encodeSetSmartShiftEnhanced(
            featureIndex: 0x09,
            wheelMode: .freeSpin,
            smartShiftEnabled: false,
            sensitivity: 50
        )
        XCTAssertEqual(ssOff[4], MXWheelPhysicalMode.freeSpin.rawValue)
        XCTAssertEqual(ssOff[5], 0xFF)

        // 4. HiRes Wheel 8x (0x2121 func 2)
        let hrPkt = HIDPP20Codec.encodeSetHiResWheelMode(featureIndex: 0x0A, hiRes: true, invert: true, divert: false)
        XCTAssertEqual(hrPkt[3], 0x2A)
        XCTAssertEqual(hrPkt[4], 0x06) // 0x02 (HiRes) | 0x04 (Invert)

        // 5. Thumb Wheel Reporting (0x2150 func 2)
        let thumbPkt = HIDPP20Codec.encodeSetThumbWheelReporting(featureIndex: 0x0C, divert: true, invert: false)
        XCTAssertEqual(thumbPkt[3], 0x2A)
        XCTAssertEqual(thumbPkt[4], 0x01)
        XCTAssertEqual(thumbPkt[5], 0x00)

        // 6. Thumb Gesture CID 0x00C3 divert + rawXY (0x1B04 func 3 -> flags 0x33)
        let cidPkt = HIDPP20Codec.encodeSetCIDReporting(featureIndex: 0x08, cid: .thumbGesture, divert: true, rawXY: true)
        XCTAssertEqual(cidPkt[3], 0x3A)
        XCTAssertEqual(cidPkt[4], 0x00)
        XCTAssertEqual(cidPkt[5], 0xC3)
        XCTAssertEqual(cidPkt[6], 0x33)

        // 7. Unified Battery (0x1004) & Legacy Battery (0x1000 — MX Master 3 0xB023) decoding
        var battResp = [UInt8](repeating: 0, count: 20)
        battResp[0] = 0x11
        battResp[4] = 85
        battResp[6] = 1 // charging
        let batt = HIDPP20Codec.decodeUnifiedBattery(report: battResp)
        XCTAssertEqual(batt?.percentage, 85)
        XCTAssertEqual(batt?.state, .charging)
        XCTAssertEqual(batt?.externalPower, true)

        var legacyBattResp = [UInt8](repeating: 0, count: 20)
        legacyBattResp[0] = 0x11
        legacyBattResp[4] = 0x32 // 50% (real MX Master 3 reading)
        legacyBattResp[5] = 0x14 // next level 20%
        legacyBattResp[6] = 0x00 // discharging
        let legacyBatt = HIDPP20Codec.decodeLegacyBattery(report: legacyBattResp)
        XCTAssertEqual(legacyBatt?.percentage, 50)
        XCTAssertEqual(legacyBatt?.state, .discharging)
        XCTAssertEqual(legacyBatt?.externalPower, false)

        // 7b. Legacy SmartShift (0x2110 — Logitech official 50 + sens * -46 / 100; FREESPIN forces 0xFF)
        let ss2110Ratchet = HIDPP20Codec.encodeSetSmartShiftLegacy(
            featureIndex: 0x0D,
            wheelMode: .ratchet,
            smartShiftEnabled: true,
            sensitivity: 83
        )
        XCTAssertEqual(ss2110Ratchet[3], 0x1A)
        XCTAssertEqual(ss2110Ratchet[4], MXWheelPhysicalMode.ratchet.rawValue)
        XCTAssertEqual(ss2110Ratchet[5], 12) // round(50 + 83 * -46 / 100) = 12 (0x0C)
        let decoded2110 = HIDPP20Codec.decodeSmartShiftState(report: ss2110Ratchet, isLegacy2110: true)
        XCTAssertEqual(decoded2110?.wheelMode, .ratchet)
        XCTAssertEqual(decoded2110?.smartShiftEnabled, true)
        XCTAssertEqual(decoded2110?.sensitivity, 83)

        let ss2110Free = HIDPP20Codec.encodeSetSmartShiftLegacy(
            featureIndex: 0x0D,
            wheelMode: .freeSpin,
            smartShiftEnabled: true,
            sensitivity: 83
        )
        XCTAssertEqual(ss2110Free[5], 0xFF) // FREESPIN disables SmartShift (matches Logi UI "SmartShift: 끄기")
        let decodedFree = HIDPP20Codec.decodeSmartShiftState(report: ss2110Free, isLegacy2110: true)
        XCTAssertEqual(decodedFree?.wheelMode, .freeSpin)
        XCTAssertEqual(decodedFree?.smartShiftEnabled, false)

        // 7c. Logitech official pointerSpeed (-1..+1) <-> DPI exponential curve verification
        XCTAssertEqual(HIDPP20Codec.logiPointerSpeedToDPI(normalizedValue: -1.0), 200)
        XCTAssertEqual(HIDPP20Codec.logiPointerSpeedToDPI(normalizedValue: 0.0), 1000)
        XCTAssertEqual(HIDPP20Codec.logiPointerSpeedToDPI(normalizedValue: 0.3), 1500)
        XCTAssertEqual(HIDPP20Codec.logiPointerSpeedToDPI(normalizedValue: 0.5), 2000)
        XCTAssertEqual(HIDPP20Codec.logiPointerSpeedToDPI(normalizedValue: 1.0), 4000)
        XCTAssertEqual(HIDPP20Codec.dpiToLogiPointerPercent(dpi: 1500), 65)
        XCTAssertEqual(HIDPP20Codec.dpiToLogiPointerPercent(dpi: 1000), 50)
        XCTAssertEqual(HIDPP20Codec.dpiToLogiPointerPercent(dpi: 2000), 75)

        // 8. Diverted buttons & signed 16-bit rawXY decoding
        var btnReport = [UInt8](repeating: 0, count: 20)
        btnReport[4] = 0x00
        btnReport[5] = 0xC3
        XCTAssertEqual(HIDPP20Codec.decodeDivertedButtons(report: btnReport), [0x00C3])

        var xyReport = [UInt8](repeating: 0, count: 20)
        let neg30 = UInt16(bitPattern: Int16(-30))
        xyReport[4] = UInt8(neg30 >> 8)
        xyReport[5] = UInt8(neg30 & 0xFF)
        xyReport[6] = 0x00
        xyReport[7] = 0x18 // +24
        let xy = HIDPP20Codec.decodeRawXY(report: xyReport)
        XCTAssertEqual(xy?.dx, -30)
        XCTAssertEqual(xy?.dy, 24)

        // 9. Easy-Switch Change Host (0x1814 func 1)
        let hostPkt = HIDPP20Codec.encodeChangeHost(featureIndex: 0x0E, hostIndex: 1)
        XCTAssertEqual(hostPkt[3], 0x1A)
        XCTAssertEqual(hostPkt[4], 0x01)

        // 10. SmartShift 2-way decode (mode=FREESPIN, sens=83 -> autoDisengage=19) & Wheel Tilt CIDs
        let decodedSS = HIDPP20Codec.decodeSmartShiftState(report: ssOn)
        XCTAssertEqual(decodedSS?.wheelMode, .ratchet)
        XCTAssertEqual(decodedSS?.smartShiftEnabled, true)
        XCTAssertEqual(decodedSS?.sensitivity, 65)

        let tiltLeftPkt = HIDPP20Codec.encodeSetCIDReporting(featureIndex: 0x08, cid: .wheelTiltLeft, divert: true, rawXY: false)
        XCTAssertEqual(tiltLeftPkt[4], 0x00)
        XCTAssertEqual(tiltLeftPkt[5], 0x5B)
        XCTAssertEqual(tiltLeftPkt[6], 0x23)

        // 11. Exact Logi Options+ settings.db JSON 1:1 parser verification
        let sampleLogiRoot: [String: Any] = [
            "profile-demo": [
                "assignments": [
                    [
                        "slotId": "mx-master-3-6b023_mouse_settings",
                        "card": ["mouseSettings": ["pointerSpeed": ["active": ["dpiLevel": 1, "value": 0.3]]]]
                    ],
                    [
                        "slotId": "mx-master-3-6b023_mouse_scroll_wheel_settings",
                        "card": [
                            "mouseScrollWheelSettings": [
                                "dir": "STANDARD",
                                "isSmooth": true,
                                "speed": 0.4,
                                "smartshift": ["isEnabled": true, "mode": "FREESPIN", "sensitivity": 83]
                            ]
                        ]
                    ],
                    [
                        "slotId": "mx-master-3-6b023_mouse_thumb_wheel_settings",
                        "card": ["mouseThumbWheelSettings": ["dir": "STANDARD", "isSmooth": true, "speed": 0.3]]
                    ],
                    [
                        "slotId": "mx-master-3-6b023_c195",
                        "card": ["selectedNestedCard": "window_navigation"]
                    ],
                    [
                        "slotId": "mx-master-3-6b023_c196",
                        "cardId": "card_global_presets_mode_shift"
                    ]
                ]
            ]
        ]
        let parsed = LogitechHIDPPBroker.parseLogiOptionsJSON(
            sampleLogiRoot,
            sourcePath: "/mock/settings.db",
            macOSPointerScaling: 1.5,
            macOSNaturalScroll: false,
            maxDPI: 4000
        )
        XCTAssertEqual(parsed?.dpi, 1500)
        XCTAssertEqual(parsed?.pointerSpeedNormalized ?? 0, 0.65, accuracy: 0.001)
        XCTAssertEqual(parsed?.wheelPhysicalMode, .freeSpin)
        XCTAssertEqual(parsed?.smartShiftEnabled, false)
        XCTAssertEqual(parsed?.smartShiftSensitivity, 83)
        XCTAssertEqual(parsed?.wheelDirectionStandard, true)
        XCTAssertEqual(parsed?.smoothScrollEnabled, true)
        XCTAssertEqual(parsed?.scrollSpeedNormalized ?? 0, 0.70, accuracy: 0.001)
        XCTAssertEqual(parsed?.thumbWheelSpeedNormalized ?? 0, 0.65, accuracy: 0.001)
        XCTAssertEqual(parsed?.macOSPointerScaling ?? 0, 1.5, accuracy: 0.001)
    }

    func testPointerCurveSubPixelAccumulatorAndMagSpeedScrollPhysics() {
        // 1. Linear 1:1 sub-pixel accumulator preserves fractional deltas with zero drift
        var proc = MXPointerCurveProcessor()
        var totalOut: Int64 = 0
        for _ in 0..<4 {
            let res = proc.transformDelta(dx: 1.0, dy: 0, mode: .linearZeroAccel, baseGain: 0.5)
            totalOut += res.outX
        }
        XCTAssertEqual(totalOut, 2, "4x(1.0 * 0.5)은 서브픽셀 누적기를 통해 정확히 2px 이동해야 합니다.")

        // 2. Logi Exact curve accelerates smoothly from slow to fast
        let slowGain = MXPointerCurveProcessor.gainMultiplier(
            speedPxPerEvent: 1.0, mode: .logiExact, baseGain: 1.0, customSlope: 0.5, customThreshold: 4.0
        )
        let fastGain = MXPointerCurveProcessor.gainMultiplier(
            speedPxPerEvent: 22.0, mode: .logiExact, baseGain: 1.0, customSlope: 0.5, customThreshold: 4.0
        )
        XCTAssertGreaterThan(fastGain, slowGain)

        // 3. MagSpeed 120Hz smooth scroll accelerates on rapid ticks & brakes instantly on reverse
        var scroll = MXMagSpeedScrollState()
        scroll.injectWheelTick(deltaY: 1, deltaX: 0, now: 1.00, speedMultiplier: 1.0, smoothness: 0.72, isHiRes: false)
        let v1 = scroll.velocityY
        scroll.injectWheelTick(deltaY: 1, deltaX: 0, now: 1.03, speedMultiplier: 1.0, smoothness: 0.72, isHiRes: false)
        XCTAssertGreaterThan(scroll.velocityY, v1 * 1.8, "연속 MagSpeed 회전 시 가속 부스트가 동작해야 합니다.")

        scroll.injectWheelTick(deltaY: -1, deltaX: 0, now: 1.05, speedMultiplier: 1.0, smoothness: 0.72, isHiRes: false)
        XCTAssertLessThan(scroll.velocityY, 0, "역방향 반전 시 즉각 제동되어 반대 방향으로 전환되어야 합니다.")

        // Decays cleanly to 0 (zero idle CPU)
        var active = true
        for _ in 0..<240 {
            let step = scroll.step(dt: 1.0 / 120.0, smoothness: 0.72)
            active = step.active
            if !active { break }
        }
        XCTAssertFalse(active, "스크롤 관성은 유한 시간 내 0으로 수렴해 타이머를 정지해야 합니다.")
    }

    func testThumbGesture5WayStateMachineAndPerAppProfiles() {
        var sm = MXThumbGestureStateMachine()
        // Tap (< threshold)
        XCTAssertNil(sm.handleButtons([MXControlID.thumbGesture.rawValue], thresholdPx: 48))
        XCTAssertNil(sm.handleRawXY(dx: 5, dy: -4, thresholdPx: 48))
        XCTAssertEqual(sm.handleButtons([], thresholdPx: 48), .tap)

        // Swipe Up (negative dy exceeds threshold)
        XCTAssertNil(sm.handleButtons([MXControlID.thumbGesture.rawValue], thresholdPx: 48))
        XCTAssertNil(sm.handleRawXY(dx: 4, dy: -25, thresholdPx: 48))
        XCTAssertEqual(sm.handleRawXY(dx: 2, dy: -30, thresholdPx: 48), .swipeUp)
        // Release after swipe must not double-fire tap
        XCTAssertNil(sm.handleButtons([], thresholdPx: 48))

        // Swipe Right
        XCTAssertNil(sm.handleButtons([MXControlID.thumbGesture.rawValue], thresholdPx: 48))
        XCTAssertEqual(sm.handleRawXY(dx: 55, dy: 3, thresholdPx: 48), .swipeRight)
        XCTAssertNil(sm.handleButtons([], thresholdPx: 48))

        // Per-app profile resolution
        let engine = MXPointerScrollEngine()
        XCTAssertEqual(engine.effectiveProfile(forBundleID: "com.apple.Safari")?.thumbWheelRole, .switchTabs)
        XCTAssertEqual(engine.effectiveProfile(forBundleID: "com.figma.Desktop")?.thumbWheelRole, .zoomInOut)
        XCTAssertEqual(engine.effectiveProfile(forBundleID: "com.apple.dt.Xcode")?.scrollMode, .crispLines)
        XCTAssertNil(engine.effectiveProfile(forBundleID: "com.unknown.app"))
    }

    @MainActor
    func testMXMouseFlagshipInstallVaultPersistenceAndZeroBytePurge() throws {
        let keychain = InMemoryKeychainVault()
        let host = try PluginHost(vaultRootURL: tempRoot, keychain: keychain)

        let rec = try host.installFromMarketplace(pluginID: FlagshipCatalog.mxMouseID)
        XCTAssertEqual(rec.state, .active)
        XCTAssertEqual(rec.manifest.runtimeKind, .nativeFlagship)
        XCTAssertTrue(rec.manifest.replacesApps.contains("Logi Options+"))

        let engine = MXPointerScrollEngine()
        engine.updateSettings({ s in
            s.hardwareDPI = 2400
            s.wheelPhysicalMode = .freeSpin
            s.pointerCurveMode = .linearZeroAccel
        }, syncHardware: false)
        let savedJSON = engine.exportSettingsJSON()
        try host.vault.setKV(pluginID: FlagshipCatalog.mxMouseID, key: "mx_mouse_settings_json", value: savedJSON)

        let reloaded = MXPointerScrollEngine()
        let fetched = try host.vault.getKV(pluginID: FlagshipCatalog.mxMouseID, key: "mx_mouse_settings_json")
        reloaded.importSettingsJSON(fetched ?? "{}")
        XCTAssertEqual(reloaded.currentSettings().hardwareDPI, 2400)
        XCTAssertEqual(reloaded.currentSettings().wheelPhysicalMode, .freeSpin)
        XCTAssertEqual(reloaded.currentSettings().pointerCurveMode, .linearZeroAccel)

        let purge = try host.purgePlugin(pluginID: FlagshipCatalog.mxMouseID, backupBeforeDelete: false)
        XCTAssertTrue(purge.isZeroResidueVerified)
        XCTAssertEqual(purge.totalRemainingBytes, 0)
        XCTAssertEqual(purge.remainingKVRows, 0)
    }

    func testHIDPP20HardwareReleaseUndivertAndOptionalFactoryResetPackets() {
        let indexes: [HIDPPFeatureID: UInt8] = [
            .reprogControlsV4: 0x0A,
            .thumbWheel: 0x0B,
            .hiResWheel: 0x0C,
            .smartShiftEnhanced: 0x0D,
            .adjustableDPI: 0x0E
        ]

        // 1. 일반 종료 시: 4종 CID undivert + 엄지 휠 undivert + HiRes 휠 표준화 = 총 6패킷 (DPI 미변경)
        let releaseOnly = HIDPP20Codec.buildHardwareReleasePackets(
            deviceIndex: 0x01,
            featureIndexes: indexes,
            resetDPI: false
        )
        XCTAssertEqual(releaseOnly.count, 6)
        // 첫 4개 패킷은 모두 featureIndex 0x0A (ReprogControlsV4), flags(byte 6)에 divert bit(0x01) = 0, dvalid bit(0x02) = 1
        for pkt in releaseOnly.prefix(4) {
            XCTAssertEqual(pkt[2], 0x0A)
            XCTAssertEqual(pkt[6] & 0x01, 0x00)
            XCTAssertEqual(pkt[6] & 0x02, 0x02)
        }
        // 5번째 패킷은 ThumbWheel (0x0B) divert=false, invert=false
        XCTAssertEqual(releaseOnly[4][2], 0x0B)
        XCTAssertEqual(releaseOnly[4][4], 0x00)

        // 2. 공장값 복구 포함 시: SmartShift 기본값(0x0D) + 1000 DPI(0x0E -> 0x03E8) 추가 = 총 8패킷
        let fullReset = HIDPP20Codec.buildHardwareReleasePackets(
            deviceIndex: 0x01,
            featureIndexes: indexes,
            resetDPI: true
        )
        XCTAssertEqual(fullReset.count, 8)
        XCTAssertEqual(fullReset[6][2], 0x0D)
        XCTAssertEqual(fullReset[7][2], 0x0E)
        XCTAssertEqual(fullReset[7][5], 0x03)
        XCTAssertEqual(fullReset[7][6], 0xE8)
    }
}
