/// 대시보드 전원 문구의 단일 판정. "충전 중이 아님"은 "배터리 사용"이 아니다(완충·충전 제한 상태의 독/어댑터 연결).
public enum PowerSourceState: Sendable, Equatable {
    case charging
    case acPowered
    case onBattery

    public static func resolve(hasBattery: Bool, isCharging: Bool, isPluggedIn: Bool) -> PowerSourceState {
        guard hasBattery else { return .acPowered }
        guard isPluggedIn else { return .onBattery }
        return isCharging ? .charging : .acPowered
    }

    public var localizationKey: String {
        switch self {
        case .charging: return "home.charging"
        case .acPowered: return "home.ac_direct"
        case .onBattery: return "home.on_battery"
        }
    }
}
