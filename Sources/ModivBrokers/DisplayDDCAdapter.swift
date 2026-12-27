import CoreGraphics
import Darwin
import Foundation
import IOKit

/// DDC/CI VCP(Virtual Control Panel) 표준 제어 코드.
public enum DDCVCPCode: UInt8, Codable, Sendable, CaseIterable {
    case brightness = 0x10
    case contrast = 0x12
    case inputSource = 0x60
    case audioSpeakerVolume = 0x62
    case powerMode = 0xD6
}

/// 외장 모니터 입력 소스 VCP 0x60 표준 값.
public enum DisplayInputSource: UInt16, Codable, Sendable, CaseIterable, Identifiable {
    case usbC = 0x1B
    case displayPort1 = 0x0F
    case displayPort2 = 0x10
    case hdmi1 = 0x11
    case hdmi2 = 0x12
    case usbCAlt = 0x19

    public var id: UInt16 { rawValue }

    public var shortLabel: String {
        switch self {
        case .usbC: return "USB-C"
        case .usbCAlt: return "USB-C Alt"
        case .displayPort1: return "DP 1"
        case .displayPort2: return "DP 2"
        case .hdmi1: return "HDMI 1"
        case .hdmi2: return "HDMI 2"
        }
    }

    public var iconSymbol: String {
        switch self {
        case .usbC, .usbCAlt: return "cable.connector"
        case .displayPort1, .displayPort2: return "display"
        case .hdmi1, .hdmi2: return "tv"
        }
    }
}

public enum BrightnessControlMethod: String, Codable, Sendable, Equatable {
    case displayServices
    case ddcHardware
    case softwareGamma
    case softwareUltraLow
    case unsupported
}

public struct DDCReadResult: Sendable, Equatable {
    public let vcp: DDCVCPCode
    public let current: UInt16
    public let maximum: UInt16
    public let isHardware: Bool

    public var percentage: Int {
        guard maximum > 0 else { return 0 }
        return min(100, max(0, Int((Double(current) / Double(maximum) * 100.0).rounded())))
    }

    public init(vcp: DDCVCPCode, current: UInt16, maximum: UInt16, isHardware: Bool) {
        self.vcp = vcp
        self.current = current
        self.maximum = maximum
        self.isHardware = isHardware
    }
}

public struct BrightnessWriteResult: Sendable, Equatable {
    public let ok: Bool
    public let method: BrightnessControlMethod
    public let appliedLevel: Float
    public let ultraLowActive: Bool

    public init(ok: Bool, method: BrightnessControlMethod, appliedLevel: Float, ultraLowActive: Bool) {
        self.ok = ok
        self.method = method
        self.appliedLevel = appliedLevel
        self.ultraLowActive = ultraLowActive
    }
}

/// PrivateAPIGuards(IOAVService) 기반 Apple Silicon DDC/CI(VCP 0x10/0x12/0x62/0x60) 어댑터
/// 및 CGSetDisplayTransferByFormula 소프트웨어 초저휘도 디밍 안전 폴백.
public final class DisplayDDCAdapter: @unchecked Sendable {
    public static let shared = DisplayDDCAdapter()

    public static let ddcChipAddress: UInt32 = 0x37
    public static let ddcDataAddress: UInt32 = 0x51

    private let guards: PrivateAPIGuards
    private let lock = NSLock()
    private let ddcQueue = DispatchQueue(label: "app.ezbuilder.modiv.ddc", qos: .userInitiated)
    private var avServicesByDisplay: [CGDirectDisplayID: AnyObject] = [:]
    private var softwareBrightness: [CGDirectDisplayID: Float] = [:]
    private var cachedContrast: [CGDirectDisplayID: Int] = [:]
    private var cachedVolume: [CGDirectDisplayID: Int] = [:]
    private var cachedInput: [CGDirectDisplayID: DisplayInputSource] = [:]
    private var ultraLowDisplays: Set<CGDirectDisplayID> = []

    public init(guards: PrivateAPIGuards = .shared) {
        self.guards = guards
    }

    // MARK: - DDC/CI I2C Packet Codec (Pure & Deterministic)

    /// DDC/CI VCP Set 명령 패킷 생성 (`[0x84, 0x03, vcp, hi, lo, checksum]`).
    public static func buildWritePacket(vcp: DDCVCPCode, value: UInt16) -> Data {
        let hi = UInt8((value >> 8) & 0xFF)
        let lo = UInt8(value & 0xFF)
        let body: [UInt8] = [0x84, 0x03, vcp.rawValue, hi, lo]
        let checksum = computeChecksum(seed: 0x6E ^ 0x51, bytes: body)
        return Data(body + [checksum])
    }

    /// DDC/CI VCP Get 요청 패킷 생성 (`[0x82, 0x01, vcp, checksum]`).
    public static func buildReadRequestPacket(vcp: DDCVCPCode) -> Data {
        let body: [UInt8] = [0x82, 0x01, vcp.rawValue]
        let checksum = computeChecksum(seed: 0x6E ^ 0x51, bytes: body)
        return Data(body + [checksum])
    }

    /// DDC/CI VCP Get 응답(11바이트) 파싱 및 XOR 체크섬 무결성 검증.
    public static func parseReadReply(_ data: Data, expectedVCP: DDCVCPCode) -> DDCReadResult? {
        guard data.count >= 11 else { return nil }
        let bytes = [UInt8](data.prefix(11))
        // Byte 0: 0x6E (source), Byte 1: 0x88 (len=8), Byte 2: 0x02 (VCP reply), Byte 3: result (0=no error), Byte 4: VCP
        guard bytes[2] == 0x02, bytes[3] == 0x00, bytes[4] == expectedVCP.rawValue else {
            return nil
        }
        let expectedChecksum = computeChecksum(seed: 0x50, bytes: Array(bytes[0..<10]))
        guard bytes[10] == expectedChecksum else { return nil }

        let maxVal = (UInt16(bytes[6]) << 8) | UInt16(bytes[7])
        let curVal = (UInt16(bytes[8]) << 8) | UInt16(bytes[9])
        return DDCReadResult(
            vcp: expectedVCP,
            current: curVal,
            maximum: maxVal == 0 ? 100 : maxVal,
            isHardware: true
        )
    }

    public static func computeChecksum(seed: UInt8, bytes: [UInt8]) -> UInt8 {
        bytes.reduce(seed) { $0 ^ $1 }
    }

    // MARK: - Apple Silicon IOAVService Binding

    public func refreshAVServices() {
        guard guards.isIOAVServiceAvailable else {
            lock.lock()
            avServicesByDisplay.removeAll()
            lock.unlock()
            return
        }

        var externalIDs: [CGDirectDisplayID] = []
        var count: UInt32 = 0
        if CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 {
            var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
            if CGGetActiveDisplayList(count, &ids, &count) == .success {
                externalIDs = ids.filter { CGDisplayIsBuiltin($0) == 0 }
            }
        }

        guard !externalIDs.isEmpty else {
            lock.lock()
            avServicesByDisplay.removeAll()
            lock.unlock()
            return
        }

        var discoveredServices: [AnyObject] = []
        var iterator: io_iterator_t = 0
        if let matching = IOServiceMatching("DCPAVServiceProxy"),
           IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var service = IOIteratorNext(iterator)
            while service != 0 {
                if let av = guards.createAVService(for: service) {
                    discoveredServices.append(av)
                }
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
        }

        if discoveredServices.isEmpty, let def = guards.createDefaultAVService() {
            discoveredServices.append(def)
        }

        var mapped: [CGDirectDisplayID: AnyObject] = [:]
        for (idx, dispID) in externalIDs.enumerated() where idx < discoveredServices.count {
            mapped[dispID] = discoveredServices[idx]
        }

        lock.lock()
        avServicesByDisplay = mapped
        lock.unlock()
    }

    public func supportsHardwareDDC(for displayID: CGDirectDisplayID) -> Bool {
        guard CGDisplayIsBuiltin(displayID) == 0 else { return false }
        return avService(for: displayID) != nil
    }

    private func avService(for displayID: CGDirectDisplayID) -> AnyObject? {
        lock.lock()
        let existing = avServicesByDisplay[displayID]
        lock.unlock()
        if let existing { return existing }
        guard guards.isIOAVServiceAvailable, CGDisplayIsBuiltin(displayID) == 0 else { return nil }
        refreshAVServices()
        lock.lock()
        defer { lock.unlock() }
        return avServicesByDisplay[displayID]
    }

    // MARK: - VCP Read / Write

    public func readVCP(_ vcp: DDCVCPCode, for displayID: CGDirectDisplayID) -> DDCReadResult? {
        guard let service = avService(for: displayID) else { return nil }
        let req = Self.buildReadRequestPacket(vcp: vcp)
        return ddcQueue.sync {
            guard guards.writeDDC(
                service: service,
                chipAddress: Self.ddcChipAddress,
                dataAddress: Self.ddcDataAddress,
                payload: req
            ) else {
                return nil
            }
            usleep(12_000)
            guard let reply = guards.readDDC(
                service: service,
                chipAddress: Self.ddcChipAddress,
                dataAddress: Self.ddcDataAddress,
                length: 11
            ) else {
                return nil
            }
            return Self.parseReadReply(reply, expectedVCP: vcp)
        }
    }

    @discardableResult
    public func writeVCP(_ vcp: DDCVCPCode, value: UInt16, for displayID: CGDirectDisplayID) -> Bool {
        guard let service = avService(for: displayID) else { return false }
        let packet = Self.buildWritePacket(vcp: vcp, value: value)
        return ddcQueue.sync {
            for attempt in 0..<2 {
                if guards.writeDDC(
                    service: service,
                    chipAddress: Self.ddcChipAddress,
                    dataAddress: Self.ddcDataAddress,
                    payload: packet
                ) {
                    return true
                }
                if attempt == 0 { usleep(10_000) }
            }
            return false
        }
    }

    // MARK: - High-Level Controls + Ultra-Low Software Dimming Fallback

    public func brightness(for displayID: CGDirectDisplayID) -> Float {
        lock.lock()
        let isUltraLow = ultraLowDisplays.contains(displayID)
        let sw = softwareBrightness[displayID]
        lock.unlock()

        if isUltraLow, let sw {
            return sw
        }
        if CGDisplayIsBuiltin(displayID) != 0, let hw = guards.getDisplayBrightness(displayID: displayID) {
            return hw
        }
        if let sw {
            return sw
        }
        return 1.0
    }

    private func isActiveDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains(displayID)
    }

    @discardableResult
    public func setBrightness(
        _ level: Float,
        for displayID: CGDirectDisplayID,
        allowUltraLow: Bool = true
    ) -> BrightnessWriteResult {
        let floorVal: Float = allowUltraLow ? 0.05 : 0.10
        let clamped = min(1.0, max(floorVal, level))
        guard isActiveDisplay(displayID) else {
            return BrightnessWriteResult(ok: false, method: .unsupported, appliedLevel: clamped, ultraLowActive: false)
        }
        let isBuiltIn = CGDisplayIsBuiltin(displayID) != 0

        if isBuiltIn {
            // 야간 초저휘도(0.05..0.12): 하드웨어 최저 밝기 + 부드러운 감마 디밍 병행
            if allowUltraLow && clamped < 0.12 {
                _ = guards.setDisplayBrightness(displayID: displayID, value: 0.05)
                let gammaScale = max(0.18, clamped / 0.12)
                if applySoftwareGamma(gammaScale, for: displayID) {
                    lock.lock()
                    softwareBrightness[displayID] = clamped
                    ultraLowDisplays.insert(displayID)
                    lock.unlock()
                    return BrightnessWriteResult(ok: true, method: .softwareUltraLow, appliedLevel: clamped, ultraLowActive: true)
                }
            }
            if resetSoftwareGammaIfNeeded(for: displayID) {
                lock.lock()
                ultraLowDisplays.remove(displayID)
                lock.unlock()
            }
            if guards.setDisplayBrightness(displayID: displayID, value: clamped) {
                lock.lock()
                softwareBrightness[displayID] = clamped
                lock.unlock()
                return BrightnessWriteResult(ok: true, method: .displayServices, appliedLevel: clamped, ultraLowActive: false)
            }
        } else {
            // 외장 모니터 1순위: Apple Silicon IOAVService DDC/CI VCP 0x10
            let pct = UInt16((clamped * 100.0).rounded())
            if allowUltraLow && clamped < 0.12 {
                _ = writeVCP(.brightness, value: 0, for: displayID)
                let gammaScale = max(0.18, clamped / 0.12)
                if applySoftwareGamma(gammaScale, for: displayID) {
                    lock.lock()
                    softwareBrightness[displayID] = clamped
                    ultraLowDisplays.insert(displayID)
                    lock.unlock()
                    return BrightnessWriteResult(ok: true, method: .softwareUltraLow, appliedLevel: clamped, ultraLowActive: true)
                }
            } else {
                _ = resetSoftwareGammaIfNeeded(for: displayID)
                if writeVCP(.brightness, value: pct, for: displayID) {
                    lock.lock()
                    softwareBrightness[displayID] = clamped
                    ultraLowDisplays.remove(displayID)
                    lock.unlock()
                    return BrightnessWriteResult(ok: true, method: .ddcHardware, appliedLevel: clamped, ultraLowActive: false)
                }
            }
        }

        // 2순위 안전 폴백: CGSetDisplayTransferByFormula 소프트웨어 감마 디밍
        if applySoftwareGamma(clamped, for: displayID) {
            lock.lock()
            softwareBrightness[displayID] = clamped
            if clamped < 0.12 {
                ultraLowDisplays.insert(displayID)
            } else {
                ultraLowDisplays.remove(displayID)
            }
            lock.unlock()
            return BrightnessWriteResult(
                ok: true,
                method: clamped < 0.12 ? .softwareUltraLow : .softwareGamma,
                appliedLevel: clamped,
                ultraLowActive: clamped < 0.12
            )
        }

        return BrightnessWriteResult(ok: false, method: .unsupported, appliedLevel: clamped, ultraLowActive: false)
    }

    public func contrast(for displayID: CGDirectDisplayID) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return cachedContrast[displayID] ?? 75
    }

    @discardableResult
    public func setContrast(_ percent: Int, for displayID: CGDirectDisplayID) -> (ok: Bool, isHardware: Bool) {
        let clamped = min(100, max(0, percent))
        lock.lock()
        cachedContrast[displayID] = clamped
        lock.unlock()
        if writeVCP(.contrast, value: UInt16(clamped), for: displayID) {
            return (true, true)
        }
        return (false, false)
    }

    public func speakerVolume(for displayID: CGDirectDisplayID) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return cachedVolume[displayID] ?? 50
    }

    @discardableResult
    public func setSpeakerVolume(_ percent: Int, for displayID: CGDirectDisplayID) -> (ok: Bool, isHardware: Bool) {
        let clamped = min(100, max(0, percent))
        lock.lock()
        cachedVolume[displayID] = clamped
        lock.unlock()
        if writeVCP(.audioSpeakerVolume, value: UInt16(clamped), for: displayID) {
            return (true, true)
        }
        return (false, false)
    }

    public func activeInputSource(for displayID: CGDirectDisplayID) -> DisplayInputSource? {
        lock.lock()
        defer { lock.unlock() }
        return cachedInput[displayID]
    }

    @discardableResult
    public func switchInputSource(_ source: DisplayInputSource, for displayID: CGDirectDisplayID) -> (ok: Bool, isHardware: Bool) {
        lock.lock()
        cachedInput[displayID] = source
        lock.unlock()
        if writeVCP(.inputSource, value: source.rawValue, for: displayID) {
            return (true, true)
        }
        return (false, false)
    }

    public func controlMethod(for displayID: CGDirectDisplayID) -> BrightnessControlMethod {
        guard isActiveDisplay(displayID) else {
            return .unsupported
        }
        lock.lock()
        let ultra = ultraLowDisplays.contains(displayID)
        lock.unlock()
        if ultra { return .softwareUltraLow }
        if CGDisplayIsBuiltin(displayID) != 0 {
            return guards.isDisplayServicesAvailable ? .displayServices : .softwareGamma
        }
        return supportsHardwareDDC(for: displayID) ? .ddcHardware : .softwareGamma
    }

    @discardableResult
    public func applySoftwareGamma(_ scale: Float, for displayID: CGDirectDisplayID) -> Bool {
        guard isActiveDisplay(displayID) else {
            return false
        }
        let clamped = min(1.0, max(0.05, scale))
        let err = CGSetDisplayTransferByFormula(
            displayID,
            0, clamped, 1.0,
            0, clamped, 1.0,
            0, clamped, 1.0
        )
        return err == .success
    }

    @discardableResult
    public func resetSoftwareGamma(for displayID: CGDirectDisplayID) -> Bool {
        let err = CGSetDisplayTransferByFormula(
            displayID,
            0, 1.0, 1.0,
            0, 1.0, 1.0,
            0, 1.0, 1.0
        )
        lock.lock()
        ultraLowDisplays.remove(displayID)
        lock.unlock()
        return err == .success
    }

    public func resetAllSoftwareGamma() {
        CGDisplayRestoreColorSyncSettings()
        lock.lock()
        ultraLowDisplays.removeAll()
        softwareBrightness.removeAll()
        lock.unlock()
    }

    private func resetSoftwareGammaIfNeeded(for displayID: CGDirectDisplayID) -> Bool {
        lock.lock()
        let needs = ultraLowDisplays.contains(displayID) || softwareBrightness[displayID] != nil
        lock.unlock()
        guard needs else { return false }
        return resetSoftwareGamma(for: displayID)
    }
}
