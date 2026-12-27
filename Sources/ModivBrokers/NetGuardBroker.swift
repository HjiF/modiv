import CoreWLAN
import Foundation
import Security

// MARK: - Network & Persistence Security Guard Models (Little Snitch + KnockKnock + WiFi Explorer Replacement)

public struct NetworkConnectionRow: Identifiable, Sendable, Equatable {
    public let id: String
    public let pid: Int32
    public let processName: String
    public let protocolName: String
    public let localEndpoint: String
    public let remoteEndpoint: String
    public let state: String
    public let isExternal: Bool

    public init(
        pid: Int32,
        processName: String,
        protocolName: String,
        localEndpoint: String,
        remoteEndpoint: String,
        state: String,
        isExternal: Bool
    ) {
        self.id = "\(pid)-\(protocolName)-\(localEndpoint)-\(remoteEndpoint)"
        self.pid = pid
        self.processName = processName
        self.protocolName = protocolName
        self.localEndpoint = localEndpoint
        self.remoteEndpoint = remoteEndpoint
        self.state = state
        self.isExternal = isExternal
    }
}

public enum CodeSignTrustLevel: String, Codable, Sendable, Equatable {
    case appleSigned
    case developerID
    case unsignedWarning
    case missingBinary

    public var titleKo: String {
        switch self {
        case .appleSigned: return "Apple 공식 서명"
        case .developerID: return "Developer ID 검증"
        case .unsignedWarning: return "미서명 (주의)"
        case .missingBinary: return "실행 파일 없음"
        }
    }
}

public struct PersistenceItem: Identifiable, Sendable, Equatable {
    public var id: String { plistPath }
    public let label: String
    public let plistPath: String
    public let executablePath: String
    public let scope: String
    public let runAtLoad: Bool
    public let trustLevel: CodeSignTrustLevel

    public init(
        label: String,
        plistPath: String,
        executablePath: String,
        scope: String,
        runAtLoad: Bool,
        trustLevel: CodeSignTrustLevel
    ) {
        self.label = label
        self.plistPath = plistPath
        self.executablePath = executablePath
        self.scope = scope
        self.runAtLoad = runAtLoad
        self.trustLevel = trustLevel
    }
}

public struct WiFiDiagnosticsSnapshot: Sendable, Equatable {
    public let ssid: String
    public let channel: Int
    public let bandLabel: String
    public let rssiDBm: Int
    public let noiseDBm: Int
    public let snrDB: Int
    public let transmitRateMbps: Double
    public let securityLabel: String
    public let qualityLabelKo: String

    public init(
        ssid: String,
        channel: Int,
        bandLabel: String,
        rssiDBm: Int,
        noiseDBm: Int,
        transmitRateMbps: Double,
        securityLabel: String
    ) {
        self.ssid = ssid
        self.channel = channel
        self.bandLabel = bandLabel
        self.rssiDBm = rssiDBm
        self.noiseDBm = noiseDBm
        self.snrDB = max(0, rssiDBm - noiseDBm)
        self.transmitRateMbps = transmitRateMbps
        self.securityLabel = securityLabel
        if snrDB >= 35 {
            self.qualityLabelKo = "최상 (안정)"
        } else if snrDB >= 22 {
            self.qualityLabelKo = "양호"
        } else {
            self.qualityLabelKo = "신호 약함"
        }
    }
}

// MARK: - NetGuardBroker

public final class NetGuardBroker: @unchecked Sendable {
    public static let shared = NetGuardBroker()

    private let lock = NSLock()
    private var cachedConnections: [NetworkConnectionRow] = []
    private var lastConnScanAt: Date = .distantPast
    private var cachedPersistence: [PersistenceItem] = []

    public init() {}

    // MARK: - 1. Outbound Network Socket Parser (Testable Pure Function + Live lsof)

    public static func parseLsofSocketOutput(_ output: String) -> [NetworkConnectionRow] {
        var rows: [NetworkConnectionRow] = []
        for line in output.components(separatedBy: .newlines).dropFirst() {
            let cols = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard cols.count >= 9 else { continue }
            let procName = cols[0]
            let pid = Int32(cols[1]) ?? 0
            let proto = cols[7]
            let nameField = cols[8]
            let state = cols.count >= 10 ? cols[9].trimmingCharacters(in: CharacterSet(charactersIn: "()")) : "ACTIVE"
            let parts = nameField.components(separatedBy: "->")
            let local = parts.first ?? nameField
            let remote = parts.count > 1 ? parts[1] : ""
            let isExternal = !remote.isEmpty
                && !remote.hasPrefix("127.")
                && !remote.hasPrefix("[::1]")
                && !remote.hasPrefix("localhost")
            rows.append(
                NetworkConnectionRow(
                    pid: pid,
                    processName: procName,
                    protocolName: proto,
                    localEndpoint: local,
                    remoteEndpoint: remote,
                    state: state,
                    isExternal: isExternal
                )
            )
        }
        return rows
    }

    public func scanActiveConnections(forceRefresh: Bool = false) -> [NetworkConnectionRow] {
        lock.lock()
        if !forceRefresh && Date().timeIntervalSince(lastConnScanAt) < 8.0 && !cachedConnections.isEmpty {
            let copy = cachedConnections
            lock.unlock()
            return copy
        }
        lock.unlock()

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-iTCP", "-sTCP:ESTABLISHED"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            let parsed = Self.parseLsofSocketOutput(String(decoding: data, as: UTF8.self))
            lock.lock()
            cachedConnections = parsed
            lastConnScanAt = Date()
            lock.unlock()
            return parsed
        } catch {
            return []
        }
    }

    // MARK: - 2. KnockKnock / BlockBlock Persistence Scanner & Code-Sign Auditor

    public static func defaultPersistenceDirectories(homePath: String = NSHomeDirectory()) -> [(scope: String, path: String)] {
        [
            ("사용자 LaunchAgents", (homePath as NSString).appendingPathComponent("Library/LaunchAgents")),
            ("시스템 LaunchAgents", "/Library/LaunchAgents"),
            ("시스템 LaunchDaemons", "/Library/LaunchDaemons")
        ]
    }

    public static func evaluateBinaryTrust(path: String) -> CodeSignTrustLevel {
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
            return .missingBinary
        }
        let url = URL(fileURLWithPath: path) as CFURL
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url, [], &staticCode) == errSecSuccess, let code = staticCode else {
            return .unsignedWarning
        }
        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return .unsignedWarning
        }
        if let id = info[kSecCodeInfoIdentifier as String] as? String, id.hasPrefix("com.apple.") {
            return .appleSigned
        }
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            return .developerID
        }
        return .unsignedWarning
    }

    public func scanPersistence(directories: [(scope: String, path: String)]? = nil) -> [PersistenceItem] {
        let targets = directories ?? Self.defaultPersistenceDirectories()
        let fm = FileManager.default
        var found: [PersistenceItem] = []

        for target in targets {
            guard let files = try? fm.contentsOfDirectory(atPath: target.path) else { continue }
            for file in files where file.hasSuffix(".plist") {
                let fullPath = (target.path as NSString).appendingPathComponent(file)
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: fullPath)),
                      let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
                    continue
                }
                let label = (plist["Label"] as? String) ?? file
                let runAtLoad = (plist["RunAtLoad"] as? Bool) ?? false
                let execPath: String
                if let prog = plist["Program"] as? String {
                    execPath = prog
                } else if let args = plist["ProgramArguments"] as? [String], let first = args.first {
                    execPath = first
                } else {
                    execPath = ""
                }
                let trust = Self.evaluateBinaryTrust(path: execPath)
                found.append(
                    PersistenceItem(
                        label: label,
                        plistPath: fullPath,
                        executablePath: execPath,
                        scope: target.scope,
                        runAtLoad: runAtLoad,
                        trustLevel: trust
                    )
                )
            }
        }
        let sorted = found.sorted { lhs, rhs in
            if lhs.trustLevel == .unsignedWarning && rhs.trustLevel != .unsignedWarning { return true }
            return lhs.label < rhs.label
        }
        lock.lock()
        cachedPersistence = sorted
        lock.unlock()
        return sorted
    }

    // MARK: - 3. CoreWLAN Wi-Fi Diagnostics

    public func currentWiFiSnapshot() -> WiFiDiagnosticsSnapshot? {
        guard let iface = CWWiFiClient.shared().interface() else { return nil }
        let ch = iface.wlanChannel()
        let band: String
        switch ch?.channelBand {
        case .band2GHz: band = "2.4 GHz"
        case .band5GHz: band = "5 GHz"
        case .band6GHz: band = "6 GHz"
        default: band = "Wi-Fi"
        }
        let sec: String
        switch iface.security() {
        case .wpa3Personal, .wpa3Enterprise, .wpa3Transition: sec = "WPA3 (안전)"
        case .wpa2Personal, .wpa2Enterprise: sec = "WPA2 (양호)"
        case .none: sec = "개방형 (주의)"
        default: sec = "표준 암호화"
        }
        return WiFiDiagnosticsSnapshot(
            ssid: iface.ssid() ?? "Wi-Fi 연결됨",
            channel: ch?.channelNumber ?? 0,
            bandLabel: band,
            rssiDBm: iface.rssiValue(),
            noiseDBm: iface.noiseMeasurement(),
            transmitRateMbps: iface.transmitRate(),
            securityLabel: sec
        )
    }

    public func teardown() {
        lock.lock()
        cachedConnections.removeAll()
        cachedPersistence.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        let count = cachedConnections.count + cachedPersistence.count
        lock.unlock()
        return UInt64(16 * 1024 + count * 192)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "netguard.status":
            let conns = scanActiveConnections()
            return ["ok": true, "external_connections": conns.filter(\.isExternal).count]
        default:
            return ["ok": false, "error": "unknown_netguard_command", "command": command]
        }
    }
}
