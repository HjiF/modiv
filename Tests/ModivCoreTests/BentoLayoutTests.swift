import XCTest
@testable import ModivCore

final class BentoLayoutTests: XCTestCase {
    func testBinPackingFillsHolesAndAutoFitExpandsTrailingGaps() {
        // 1) 2D 빈패킹: storageDonut(1x1)이 row 0 col 3 빈 포켓으로 자동 채워져 빈틈 0, 총 3행
        let denseItems = [
            DashboardWidgetItem(kind: .macPulse, size: .large),     // 2x2 -> (0,0)
            DashboardWidgetItem(kind: .powerArc, size: .compact),   // 1x1 -> (2,0)
            DashboardWidgetItem(kind: .controlPad, size: .wide),    // 2x1 -> (2,1)
            DashboardWidgetItem(kind: .storageDonut, size: .compact), // 1x1 -> (3,0) 빈 포켓 자동 채움!
            DashboardWidgetItem(kind: .studioDock, size: .strip)    // 4x1 -> (0,2)
        ]
        let (packedDense, rowsDense) = BentoPlacementEngine.pack(items: denseItems, columns: 4, autoFit: true)
        XCTAssertEqual(rowsDense, 3)
        let storageSlot = packedDense.first(where: { $0.itemID == DashboardWidgetKind.storageDonut.rawValue })
        XCTAssertEqual(storageSlot?.col, 3)
        XCTAssertEqual(storageSlot?.row, 0)

        // 2) Auto-Fit 자동 확장: 행 우측에 채울 카드가 없는 빈 1칸을 powerArc가 자동 확장(1 -> 2)
        let sparseItems = [
            DashboardWidgetItem(kind: .macPulse, size: .large),     // 2x2 -> (0,0)
            DashboardWidgetItem(kind: .powerArc, size: .compact),   // 1x1 -> (2,0) -> autoFit expands to colSpan=2
            DashboardWidgetItem(kind: .controlPad, size: .wide),    // 2x1 -> (2,1)
            DashboardWidgetItem(kind: .studioDock, size: .strip)    // 4x1 -> (0,2)
        ]
        let (packedSparse, _) = BentoPlacementEngine.pack(items: sparseItems, columns: 4, autoFit: true)
        let expandedPower = packedSparse.first(where: { $0.itemID == DashboardWidgetKind.powerArc.rawValue })
        XCTAssertEqual(expandedPower?.colSpan, 2, "autoFit은 우측 빈 1칸을 자동 확장해야 합니다")

        // 3) 반응형 브레이크포인트(3/2/1열): 모든 카드가 경계를 넘지 않음
        for cols in [3, 2, 1] {
            let (packed, _) = BentoPlacementEngine.pack(items: denseItems, columns: cols, autoFit: true)
            for p in packed {
                XCTAssertLessThanOrEqual(p.col + p.colSpan, cols, "\(cols)열에서 컬럼 경계 초과")
            }
        }
    }

    func testSnappedResizeAndVaultPersistence() throws {
        // 1) 대각선 확대: compact(1x1) -> large(2x2)
        let snapped = BentoPlacementEngine.snappedSize(
            from: .compact,
            dx: 180,
            dy: 130,
            cellWidth: 160,
            cellHeight: 118,
            columns: 4,
            allowed: DashboardWidgetKind.macPulse.allowedSizes
        )
        XCTAssertEqual(snapped, .large)

        // 2) 방향 감도 테스트: controlPad(2x1)에서 우측 45px 드래그 -> 4x1(strip), 좌측 -45px -> 1x1(compact), 아래 +40px -> 2x2(large)
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .wide, dx: 45, dy: 0, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.controlPad.allowedSizes
            ),
            .strip,
            "2x1에서 우측 45px 드래그 시 4x1(strip)으로 즉시 스냅되어야 합니다"
        )
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .wide, dx: -45, dy: 0, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.controlPad.allowedSizes
            ),
            .compact
        )
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .wide, dx: 0, dy: 40, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.powerArc.allowedSizes
            ),
            .large,
            "powerArc(2x1)에서 아래 40px 드래그 시 2x2(large)로 스냅되어야 합니다"
        )
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .large, dx: 0, dy: -40, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.powerArc.allowedSizes
            ),
            .wide
        )
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .compact, dx: 0, dy: 40, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.livePorts.allowedSizes
            ),
            .tall
        )
        // 미세 떨림(임계치 미만)은 현재 크기 유지
        XCTAssertEqual(
            BentoPlacementEngine.snappedSize(
                from: .wide, dx: 12, dy: -10, cellWidth: 240, cellHeight: 118, columns: 4,
                allowed: DashboardWidgetKind.controlPad.allowedSizes
            ),
            .wide
        )

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("modiv-bento-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let vault = try VaultStorage(rootURL: tmp)

        let cfg = BentoLayoutPreset.developer.config
        let json = String(data: try JSONEncoder().encode(cfg), encoding: .utf8)!
        try vault.setKV(pluginID: "modiv.host", key: DashboardLayoutConfig.vaultKVKey, value: json)

        let loadedRaw = try vault.getKV(pluginID: "modiv.host", key: DashboardLayoutConfig.vaultKVKey)
        let decoded = try JSONDecoder().decode(DashboardLayoutConfig.self, from: Data((loadedRaw ?? "").utf8))
        XCTAssertEqual(decoded, cfg)
        XCTAssertEqual(vault.countPluginPlistsInUserPreferences(), 0)
    }
}
