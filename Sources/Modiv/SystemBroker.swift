import Foundation
import ModivBrokers

/// `NativeBrokerHub.shared.system` 단일 진실원으로 위임하는 시스템 스위치 호스트 어댑터.
@MainActor final class SystemBroker {
    func handleSystemToggle(key: String, enabled: Bool) -> Bool {
        let res = NativeBrokerHub.shared.system.toggle(key: key, value: enabled)
        return (res["ok"] as? Bool) ?? false
    }

    func releaseAll() {
        NativeBrokerHub.shared.power.disableKeepAwake()
    }
}
