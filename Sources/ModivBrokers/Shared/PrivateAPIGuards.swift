import AppKit
import CoreGraphics
import Darwin
import Foundation
import IOKit

/// 비공개 API 심볼을 dlopen/dlsym으로 격리 로드하고, 미지원 macOS 버전이나 비특권 실행 시
/// 크래시 없이 안전 폴백을 제공하는 단일 가드 계층.
public final class PrivateAPIGuards: @unchecked Sendable {
    public static let shared = PrivateAPIGuards()

    public struct SMCCapability: Sendable, Equatable {
        public let canRead: Bool
        public let canWrite: Bool
        public let requiresPrivilegedHelper: Bool
        public let fallbackReason: String?

        public init(
            canRead: Bool,
            canWrite: Bool,
            requiresPrivilegedHelper: Bool,
            fallbackReason: String?
        ) {
            self.canRead = canRead
            self.canWrite = canWrite
            self.requiresPrivilegedHelper = requiresPrivilegedHelper
            self.fallbackReason = fallbackReason
        }
    }

    public struct NowPlayingInfo: Sendable, Equatable {
        public let title: String
        public let artist: String
        public let album: String
        public let isPlaying: Bool
        public let bundleID: String?
        public let duration: Double
        public let elapsed: Double
        public let source: String

        public init(
            title: String,
            artist: String,
            album: String,
            isPlaying: Bool,
            bundleID: String? = nil,
            duration: Double = 0,
            elapsed: Double = 0,
            source: String = "mediaremote"
        ) {
            self.title = title
            self.artist = artist
            self.album = album
            self.isPlaying = isPlaying
            self.bundleID = bundleID
            self.duration = duration
            self.elapsed = elapsed
            self.source = source
        }
    }

    public enum MediaRemoteCommand: UInt32, Sendable {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
        case stop = 3
        case nextTrack = 4
        case previousTrack = 5
    }

    // MARK: - Dynamic Library Handles

    private let ioReportHandle: UnsafeMutableRawPointer?
    private let ioKitHandle: UnsafeMutableRawPointer?
    private let mediaRemoteHandle: UnsafeMutableRawPointer?
    private let displayServicesHandle: UnsafeMutableRawPointer?
    private let coreDisplayHandle: UnsafeMutableRawPointer?
    private let skyLightHandle: UnsafeMutableRawPointer?

    // IOAVService C signatures (Apple Silicon DDC/CI)
    private typealias IOAVServiceCreateFn = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias IOAVServiceCreateWithServiceFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<AnyObject>?
    private typealias IOAVServiceReadI2CFn = @convention(c) (AnyObject, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private typealias IOAVServiceWriteI2CFn = @convention(c) (AnyObject, UInt32, UInt32, UnsafeRawPointer, UInt32) -> IOReturn

    // DisplayServices C signatures
    private typealias DSGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    // CoreDisplay HDR & SkyLight Rotation C signatures
    private typealias CDSupportsHDRFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias CDIsHDRFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias CDSetHDRFn = @convention(c) (CGDirectDisplayID, Bool) -> Void
    private typealias SLSSetRotationFn = @convention(c) (CGDirectDisplayID, Int32) -> Int32

    // MediaRemote C signatures
    private typealias MRGetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping @convention(block) (CFDictionary?) -> Void) -> Void
    private typealias MRSendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool

    private let avCreateFn: IOAVServiceCreateFn?
    private let avCreateWithServiceFn: IOAVServiceCreateWithServiceFn?
    private let avReadI2CFn: IOAVServiceReadI2CFn?
    private let avWriteI2CFn: IOAVServiceWriteI2CFn?

    private let dsGetBrightnessFn: DSGetBrightnessFn?
    private let dsSetBrightnessFn: DSSetBrightnessFn?

    private let cdSupportsHDRFn: CDSupportsHDRFn?
    private let cdIsHDRFn: CDIsHDRFn?
    private let cdSetHDRFn: CDSetHDRFn?
    private let slsSetRotationFn: SLSSetRotationFn?

    private let mrGetNowPlayingFn: MRGetNowPlayingInfoFn?
    private let mrSendCommandFn: MRSendCommandFn?

    public init() {
        self.ioReportHandle = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY)
        self.ioKitHandle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
        self.mediaRemoteHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
        self.displayServicesHandle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        self.coreDisplayHandle = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)
        self.skyLightHandle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

        if let h = ioKitHandle {
            self.avCreateFn = dlsym(h, "IOAVServiceCreate").map { unsafeBitCast($0, to: IOAVServiceCreateFn.self) }
            self.avCreateWithServiceFn = dlsym(h, "IOAVServiceCreateWithService").map { unsafeBitCast($0, to: IOAVServiceCreateWithServiceFn.self) }
            self.avReadI2CFn = dlsym(h, "IOAVServiceReadI2C").map { unsafeBitCast($0, to: IOAVServiceReadI2CFn.self) }
            self.avWriteI2CFn = dlsym(h, "IOAVServiceWriteI2C").map { unsafeBitCast($0, to: IOAVServiceWriteI2CFn.self) }
        } else {
            self.avCreateFn = nil
            self.avCreateWithServiceFn = nil
            self.avReadI2CFn = nil
            self.avWriteI2CFn = nil
        }

        if let h = displayServicesHandle {
            self.dsGetBrightnessFn = dlsym(h, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: DSGetBrightnessFn.self) }
            self.dsSetBrightnessFn = dlsym(h, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: DSSetBrightnessFn.self) }
        } else {
            self.dsGetBrightnessFn = nil
            self.dsSetBrightnessFn = nil
        }

        if let h = coreDisplayHandle {
            self.cdSupportsHDRFn = dlsym(h, "CoreDisplay_Display_SupportsHDRMode").map { unsafeBitCast($0, to: CDSupportsHDRFn.self) }
            self.cdIsHDRFn = dlsym(h, "CoreDisplay_Display_IsHDRModeEnabled").map { unsafeBitCast($0, to: CDIsHDRFn.self) }
            self.cdSetHDRFn = dlsym(h, "CoreDisplay_Display_SetHDRModeEnabled").map { unsafeBitCast($0, to: CDSetHDRFn.self) }
        } else {
            self.cdSupportsHDRFn = nil
            self.cdIsHDRFn = nil
            self.cdSetHDRFn = nil
        }

        if let h = skyLightHandle ?? displayServicesHandle {
            self.slsSetRotationFn = dlsym(h, "SLSSetDisplayRotation").map { unsafeBitCast($0, to: SLSSetRotationFn.self) }
        } else {
            self.slsSetRotationFn = nil
        }

        if let h = mediaRemoteHandle {
            self.mrGetNowPlayingFn = dlsym(h, "MRMediaRemoteGetNowPlayingInfo").map { unsafeBitCast($0, to: MRGetNowPlayingInfoFn.self) }
            self.mrSendCommandFn = dlsym(h, "MRMediaRemoteSendCommand").map { unsafeBitCast($0, to: MRSendCommandFn.self) }
        } else {
            self.mrGetNowPlayingFn = nil
            self.mrSendCommandFn = nil
        }
    }

    // MARK: - 1. IOReport Guard (CPU/GPU/ANE Power Telemetry)

    public var isIOReportAvailable: Bool {
        ioReportHandle != nil && resolveIOReportSymbol("IOReportCopyChannelsInGroup") != nil
    }

    public func resolveIOReportSymbol(_ name: String) -> UnsafeMutableRawPointer? {
        guard let handle = ioReportHandle else { return nil }
        return dlsym(handle, name)
    }

    // MARK: - 2. IOAVService Guard (Apple Silicon DDC/CI)

    public var isIOAVServiceAvailable: Bool {
        avCreateFn != nil && avReadI2CFn != nil && avWriteI2CFn != nil
    }

    public func createDefaultAVService() -> AnyObject? {
        avCreateFn?(kCFAllocatorDefault)?.takeRetainedValue()
    }

    public func createAVService(for ioService: io_service_t) -> AnyObject? {
        avCreateWithServiceFn?(kCFAllocatorDefault, ioService)?.takeRetainedValue()
    }

    public func readDDC(service: AnyObject, chipAddress: UInt32 = 0x37, dataAddress: UInt32 = 0x51, length: Int) -> Data? {
        guard let fn = avReadI2CFn, length > 0, length <= 256 else { return nil }
        var buf = [UInt8](repeating: 0, count: length)
        let kr = buf.withUnsafeMutableBytes { raw -> IOReturn in
            guard let ptr = raw.baseAddress else { return kIOReturnBadArgument }
            return fn(service, chipAddress, dataAddress, ptr, UInt32(length))
        }
        guard kr == kIOReturnSuccess else { return nil }
        return Data(buf)
    }

    public func writeDDC(service: AnyObject, chipAddress: UInt32 = 0x37, dataAddress: UInt32 = 0x51, payload: Data) -> Bool {
        guard let fn = avWriteI2CFn, !payload.isEmpty, payload.count <= 256 else { return false }
        let kr = payload.withUnsafeBytes { raw -> IOReturn in
            guard let ptr = raw.baseAddress else { return kIOReturnBadArgument }
            return fn(service, chipAddress, dataAddress, ptr, UInt32(payload.count))
        }
        return kr == kIOReturnSuccess
    }

    // MARK: - 3. DisplayServices Guard (Internal Panel Brightness)

    public var isDisplayServicesAvailable: Bool {
        dsGetBrightnessFn != nil && dsSetBrightnessFn != nil
    }

    public func getDisplayBrightness(displayID: CGDirectDisplayID) -> Float? {
        guard let fn = dsGetBrightnessFn else { return nil }
        var value: Float = 0
        guard fn(displayID, &value) == 0 else { return nil }
        return max(0, min(1, value))
    }

    @discardableResult
    public func setDisplayBrightness(displayID: CGDirectDisplayID, value: Float) -> Bool {
        guard let fn = dsSetBrightnessFn else { return false }
        let clamped = max(0, min(1, value))
        return fn(displayID, clamped) == 0
    }

    // MARK: - 3b. CoreDisplay HDR & SkyLight Rotation Guards

    public func supportsHDRMode(displayID: CGDirectDisplayID) -> Bool {
        cdSupportsHDRFn?(displayID) ?? false
    }

    public func isHDRModeEnabled(displayID: CGDirectDisplayID) -> Bool {
        cdIsHDRFn?(displayID) ?? false
    }

    @discardableResult
    public func setHDRModeEnabled(displayID: CGDirectDisplayID, enabled: Bool) -> Bool {
        guard let fn = cdSetHDRFn, supportsHDRMode(displayID: displayID) else { return false }
        fn(displayID, enabled)
        return true
    }

    public var isDisplayRotationAvailable: Bool {
        slsSetRotationFn != nil
    }

    @discardableResult
    public func setDisplayRotation(displayID: CGDirectDisplayID, degrees: Int) -> Bool {
        guard let fn = slsSetRotationFn else { return false }
        let normalized = ((degrees % 360) + 360) % 360
        guard [0, 90, 180, 270].contains(normalized) else { return false }
        return fn(displayID, Int32(normalized)) == 0
    }

    // MARK: - 4. AppleSMC Guard (Read Telemetry + Safe Unprivileged Write Fallback)

    private struct SMCKeyDataVersion {
        var major: UInt8 = 0
        var minor: UInt8 = 0
        var build: UInt8 = 0
        var reserved: UInt8 = 0
        var release: UInt16 = 0
    }

    private struct SMCKeyDataPLimit {
        var version: UInt16 = 0
        var length: UInt16 = 0
        var cpuPLimit: UInt32 = 0
        var gpuPLimit: UInt32 = 0
        var memPLimit: UInt32 = 0
    }

    private struct SMCKeyDataKeyInfo {
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
    }

    private struct SMCParamStruct {
        var key: UInt32 = 0
        var vers = SMCKeyDataVersion()
        var pLimitData = SMCKeyDataPLimit()
        var keyInfo = SMCKeyDataKeyInfo()
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (
            UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
            UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
            UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
            UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
        ) = (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
    }

    private static func fourCC(_ key: String) -> UInt32? {
        let bytes = Array(key.utf8)
        guard bytes.count == 4 else { return nil }
        return (UInt32(bytes[0]) << 24)
            | (UInt32(bytes[1]) << 16)
            | (UInt32(bytes[2]) << 8)
            | UInt32(bytes[3])
    }

    public func smcCapability() -> SMCCapability {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else {
            return SMCCapability(
                canRead: false,
                canWrite: false,
                requiresPrivilegedHelper: true,
                fallbackReason: "AppleSMC service unavailable"
            )
        }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        let openOK = IOServiceOpen(service, mach_task_self_, 0, &conn) == kIOReturnSuccess
        if openOK { IOServiceClose(conn) }
        let isRoot = (geteuid() == 0)
        return SMCCapability(
            canRead: openOK,
            canWrite: openOK && isRoot,
            requiresPrivilegedHelper: !isRoot,
            fallbackReason: isRoot ? nil : "Unprivileged mode: charge-limit hardware write falls back to alert + macOS Optimized Charging"
        )
    }

    /// AppleSMC 키를 읽기 전용으로 조회한다(예: 온도·팬 RPM). 실패 시 크래시 없이 nil 반환.
    public func readSMCKey(_ key: String) -> Data? {
        guard let code = Self.fourCC(key) else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == kIOReturnSuccess else { return nil }
        defer { IOServiceClose(conn) }

        var input = SMCParamStruct()
        input.key = code
        input.data8 = 9 // kSMCGetKeyInfo
        var output = SMCParamStruct()
        var outSize = MemoryLayout<SMCParamStruct>.size
        let infoKR = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<SMCParamStruct>.size, &output, &outSize)
        guard infoKR == kIOReturnSuccess, output.keyInfo.dataSize > 0, output.keyInfo.dataSize <= 32 else { return nil }

        let size = Int(output.keyInfo.dataSize)
        input.keyInfo.dataSize = output.keyInfo.dataSize
        input.data8 = 5 // kSMCReadKey
        output = SMCParamStruct()
        outSize = MemoryLayout<SMCParamStruct>.size
        let readKR = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<SMCParamStruct>.size, &output, &outSize)
        guard readKR == kIOReturnSuccess else { return nil }

        return withUnsafeBytes(of: &output.bytes) { raw in
            Data(raw.prefix(size))
        }
    }

    /// AppleSMC 쓰기 시도(충전 상한 등). 비특권 환경에서는 안전하게 false를 반환해 상위 브로커가 폴백하도록 한다.
    public func writeSMCKey(_ key: String, bytes: [UInt8]) -> Bool {
        guard geteuid() == 0, let code = Self.fourCC(key), !bytes.isEmpty, bytes.count <= 32 else {
            return false
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == kIOReturnSuccess else { return false }
        defer { IOServiceClose(conn) }

        var input = SMCParamStruct()
        input.key = code
        input.keyInfo.dataSize = UInt32(bytes.count)
        input.data8 = 6 // kSMCWriteKey
        withUnsafeMutableBytes(of: &input.bytes) { raw in
            for idx in 0..<bytes.count {
                raw[idx] = bytes[idx]
            }
        }
        var output = SMCParamStruct()
        var outSize = MemoryLayout<SMCParamStruct>.size
        let kr = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<SMCParamStruct>.size, &output, &outSize)
        return kr == kIOReturnSuccess
    }

    // MARK: - 5. MediaRemote Guard (Now Playing + macOS 15.4+ Fallback)

    public var isMediaRemoteAvailable: Bool {
        mrGetNowPlayingFn != nil && mrSendCommandFn != nil
    }

    /// 현재 재생 중인 미디어 정보를 조회한다. MediaRemote 제한 시 실행 중인 Music/Spotify 상태를 폴백 보고한다.
    public func fetchNowPlaying(timeoutSeconds: TimeInterval = 0.25) -> NowPlayingInfo? {
        if let fn = mrGetNowPlayingFn {
            let sem = DispatchSemaphore(value: 0)
            let queue = DispatchQueue(label: "app.ezbuilder.modiv.mediaremote", qos: .utility)
            final class Box: @unchecked Sendable { var info: NowPlayingInfo? }
            let box = Box()

            fn(queue) { cfDict in
                defer { sem.signal() }
                guard let dict = cfDict as? [String: Any] else { return }
                let title = (dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
                let artist = (dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
                let album = (dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""
                let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double) ?? 0
                let duration = (dict["kMRMediaRemoteNowPlayingInfoDuration"] as? Double) ?? 0
                let elapsed = (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double) ?? 0
                if !title.isEmpty || !artist.isEmpty {
                    box.info = NowPlayingInfo(
                        title: title,
                        artist: artist,
                        album: album,
                        isPlaying: rate > 0,
                        bundleID: dict["kMRMediaRemoteNowPlayingInfoClientPropertiesData"] as? String,
                        duration: duration,
                        elapsed: elapsed,
                        source: "mediaremote"
                    )
                }
            }
            _ = sem.wait(timeout: .now() + timeoutSeconds)
            if let found = box.info {
                return found
            }
        }
        return fallbackRunningPlayerInfo()
    }

    @discardableResult
    public func sendMediaCommand(_ command: MediaRemoteCommand) -> Bool {
        guard let fn = mrSendCommandFn else { return false }
        return fn(command.rawValue, nil)
    }

    private func fallbackRunningPlayerInfo() -> NowPlayingInfo? {
        let knownPlayers: [(bundleID: String, label: String)] = [
            ("com.apple.Music", "Apple Music"),
            ("com.spotify.client", "Spotify")
        ]
        for player in knownPlayers {
            if NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).first != nil {
                return NowPlayingInfo(
                    title: player.label,
                    artist: "",
                    album: "",
                    isPlaying: false,
                    bundleID: player.bundleID,
                    source: "fallback_running_app"
                )
            }
        }
        return nil
    }

    // MARK: - Diagnostics Summary

    public func capabilitiesReport() -> [String: Bool] {
        let smc = smcCapability()
        return [
            "io_report": isIOReportAvailable,
            "io_av_service": isIOAVServiceAvailable,
            "display_services": isDisplayServicesAvailable,
            "smc_read": smc.canRead,
            "smc_write": smc.canWrite,
            "media_remote": isMediaRemoteAvailable
        ]
    }
}
