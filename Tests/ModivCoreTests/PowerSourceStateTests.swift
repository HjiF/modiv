import XCTest
@testable import ModivBrokers

final class PowerSourceStateTests: XCTestCase {
    private func key(battery: Bool = true, charging: Bool, plugged: Bool) -> String {
        PowerSourceState.resolve(hasBattery: battery, isCharging: charging, isPluggedIn: plugged).localizationKey
    }

    func testPluggedInAndCharging() {
        XCTAssertEqual(key(charging: true, plugged: true), "home.charging")
    }

    // 완충과 충전 제한은 IOKit에서 같은 입력(연결됨, 충전 안 함)으로 보인다.
    func testPluggedInFullyChargedIsNotOnBattery() {
        XCTAssertEqual(key(charging: false, plugged: true), "home.ac_direct")
    }

    func testPluggedInWithChargeLimitHoldIsNotOnBattery() {
        let guardStatus = PowerBroker.shared.evaluateChargeGuard(
            percentage: 80, isPluggedIn: true, temperatureC: 30,
            config: ChargeGuardConfig(enabled: true, limitPercent: 80),
            smcCapability: .init(canRead: true, canWrite: false, requiresPrivilegedHelper: true, fallbackReason: "unprivileged")
        )
        XCTAssertNotEqual(guardStatus.mode, .discharging)
        XCTAssertEqual(key(charging: false, plugged: true), "home.ac_direct")
    }

    func testUnplugged() {
        XCTAssertEqual(key(charging: false, plugged: false), "home.on_battery")
    }

    func testMacWithoutBattery() {
        XCTAssertEqual(key(battery: false, charging: false, plugged: true), "home.ac_direct")
    }
}
