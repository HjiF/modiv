import Foundation
import JavaScriptCore
import ModivBrokers

public enum ScriptSandboxError: Error, LocalizedError, Sendable {
    case securityViolation(String)
    case executionTimeout(Int)
    case runtimeException(String)
    case invalidReturnFormat(String)
    case capabilityDenied(String)
    case ssrfBlocked(String)

    public var errorDescription: String? {
        switch self {
        case .securityViolation(let reason): return "정적 보안 감사 위반: \(reason)"
        case .executionTimeout(let ms): return "스크립트 실행 시간 초과 (\(ms)ms)"
        case .runtimeException(let msg): return "스크립트 실행 오류: \(msg)"
        case .invalidReturnFormat(let msg): return "스크립트 반환 형식 오류: \(msg)"
        case .capabilityDenied(let cap): return "미선언 권한 요청 차단: \(cap)"
        case .ssrfBlocked(let url): return "사설/예약 대역 SSRF 차단: \(url)"
        }
    }
}

public struct ScriptEffect: Codable, Sendable, Equatable {
    public let kind: String
    public let text: String?
    public let key: String?
    public let value: String?
    public let url: String?
    public let title: String?
    public let message: String?
    public let badge: String?

    public init(
        kind: String,
        text: String? = nil,
        key: String? = nil,
        value: String? = nil,
        url: String? = nil,
        title: String? = nil,
        message: String? = nil,
        badge: String? = nil
    ) {
        self.kind = kind
        self.text = text
        self.key = key
        self.value = value
        self.url = url
        self.title = title
        self.message = message
        self.badge = badge
    }
}

public struct ScriptActionResult: Sendable, Equatable {
    public let stateJSON: String
    public let tree: UITree
    public let effects: [ScriptEffect]
    public let latencyMs: Double
    public let memoryBytes: UInt64

    public init(stateJSON: String, tree: UITree, effects: [ScriptEffect], latencyMs: Double, memoryBytes: UInt64 = 0) {
        self.stateJSON = stateJSON
        self.tree = tree
        self.effects = effects
        self.latencyMs = latencyMs
        self.memoryBytes = memoryBytes
    }
}

/// Zero-ambient-authority JavaScriptCore sandbox with capability-gated `modivBroker(command, args)`.
public final class ScriptSandbox: @unchecked Sendable {
    public static let forbiddenPatterns: [(pattern: String, label: String)] = [
        (#"\beval\s*\("#, "eval() 호출 금지"),
        (#"\bnew\s+Function\b"#, "new Function 생성 금지"),
        (#"\bFunction\s*\("#, "Function() 호출 금지"),
        (#"constructor\s*\.\s*constructor"#, "constructor.constructor 탈출 금지"),
        (#"__proto__"#, "__proto__ 프로토타입 오염 금지"),
        (#"Object\s*\.\s*setPrototypeOf"#, "Object.setPrototypeOf 금지"),
        (#"\brequire\s*\("#, "Node require() 금지"),
        (#"\bimport\s*\("#, "동적 import() 금지")
    ]

    public static let maxCachedContexts: Int = 6
    public static let maxScriptBytes: Int = 256 * 1024
    private let brokerHub: NativeBrokerHub
    private let cacheLock = NSLock()
    private var contextCache: [String: JSContext] = [:]
    private var cacheOrder: [String] = []
    private var auditedHashes: Set<Int> = []

    public var cachedContextCount: Int {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return contextCache.count
    }

    public init(brokerHub: NativeBrokerHub = .shared) {
        self.brokerHub = brokerHub
    }

    public func evictCache(pluginID: String? = nil) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let pluginID {
            let keysToRemove = contextCache.keys.filter { $0.hasPrefix("\(pluginID)|") }
            for k in keysToRemove { contextCache.removeValue(forKey: k) }
            cacheOrder.removeAll { keysToRemove.contains($0) }
        } else {
            contextCache.removeAll()
            cacheOrder.removeAll()
        }
    }

    private func auditOnce(_ script: String) throws {
        let h = script.hashValue
        cacheLock.lock()
        let already = auditedHashes.contains(h)
        cacheLock.unlock()
        if already { return }
        try Self.auditScript(script)
        cacheLock.lock()
        if auditedHashes.count > 256 { auditedHashes.removeAll() }
        auditedHashes.insert(h)
        cacheLock.unlock()
    }

    private func cachedOrNewContext(script: String, manifest: ModivManifest?, lang: ResolvedLanguage) throws -> JSContext {
        let key = "\(manifest?.id ?? "anon")|\(script.hashValue)|\(lang.rawValue)"
        cacheLock.lock()
        if let existing = contextCache[key] {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()

        let created = try makeIsolatedContext(script: script, manifest: manifest, lang: lang)
        cacheLock.lock()
        contextCache[key] = created
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cacheOrder.count > Self.maxCachedContexts, let oldest = cacheOrder.first {
            cacheOrder.removeFirst()
            contextCache.removeValue(forKey: oldest)
        }
        cacheLock.unlock()
        return created
    }

    public static func auditScript(_ source: String) throws {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ScriptSandboxError.securityViolation("빈 스크립트입니다.")
        }
        guard source.utf8.count <= maxScriptBytes else {
            throw ScriptSandboxError.securityViolation("스크립트 크기 상한(256 KB)을 초과했습니다.")
        }
        for rule in forbiddenPatterns {
            if source.range(of: rule.pattern, options: .regularExpression) != nil {
                throw ScriptSandboxError.securityViolation(rule.label)
            }
        }
    }

    public static func requiredCapabilities(forBrokerCommand command: String) -> [Capability] {
        let prefix = command.split(separator: ".").first.map(String.init) ?? ""
        switch prefix {
        case "window": return [.windowAccessibility]
        case "menubar": return [.menubarManage, .windowAccessibility]
        case "shelf": return [.notchSurface, .pointerGesture]
        case "display": return [.displayDDC, .displayVirtual]
        case "audio": return [.audioProcessTap, .audioDevice]
        case "system": return [.systemAppearance, .powerAssertion]
        case "power": return [.powerAssertion, .powerSMC]
        case "capture": return [.screenCapture, .visionOCR, .mediaTranscode]
        case "telemetry":
            if command == "telemetry.kill_own" { return [.processSignalOwn] }
            return [.telemetryRead]
        case "input": return [.inputIMESwitch, .inputEventTap]
        case "cleaner": return [.fsLibraryAudit]
        case "aiquota": return [.cliStatusProbe]
        case "devports": return [.processPortInspect, .processSignalOwn]
        case "meeting": return [.calendarRead, .cameraEphemeralPreview]
        case "transfer": return [.netLANDiscovery, .urlHandler, .screenColorPick]
        default: return []
        }
    }

    public static func isBrokerCommandAllowed(_ command: String, manifest: ModivManifest) -> Bool {
        let required = requiredCapabilities(forBrokerCommand: command)
        guard !required.isEmpty else { return false }
        return required.contains { manifest.capabilities.contains($0) }
    }

    public static func validateEffect(_ effect: ScriptEffect, manifest: ModivManifest) throws -> ScriptEffect {
        switch effect.kind {
        case "copy_clipboard":
            guard manifest.capabilities.contains(.clipboardReadWrite) || manifest.capabilities.contains(.clipboardRead) else {
                throw ScriptSandboxError.capabilityDenied(Capability.clipboardReadWrite.rawValue)
            }
            return effect
        case "system_toggle":
            guard manifest.capabilities.contains(.systemAppearance) || manifest.capabilities.contains(.powerAssertion) else {
                throw ScriptSandboxError.capabilityDenied(Capability.systemAppearance.rawValue)
            }
            return effect
        case "http_get":
            guard manifest.capabilities.contains(.netHTTPS), manifest.networkPolicy.allowOutbound else {
                throw ScriptSandboxError.capabilityDenied(Capability.netHTTPS.rawValue)
            }
            guard let rawURL = effect.url, let parsed = URL(string: rawURL), parsed.scheme?.lowercased() == "https",
                  let host = parsed.host?.lowercased() else {
                throw ScriptSandboxError.ssrfBlocked(effect.url ?? "")
            }
            if manifest.networkPolicy.blockPrivateRanges && isPrivateOrReservedHost(host) {
                throw ScriptSandboxError.ssrfBlocked(host)
            }
            if !manifest.networkPolicy.allowedDomains.isEmpty && !manifest.networkPolicy.allowedDomains.contains(host) {
                throw ScriptSandboxError.capabilityDenied("허용되지 않은 도메인: \(host)")
            }
            return effect
        case "open_url":
            guard manifest.capabilities.contains(.urlHandler) || manifest.capabilities.contains(.calendarRead) else {
                throw ScriptSandboxError.capabilityDenied(Capability.urlHandler.rawValue)
            }
            guard let rawURL = effect.url, let parsed = URL(string: rawURL), parsed.scheme?.lowercased() == "https" else {
                throw ScriptSandboxError.ssrfBlocked(effect.url ?? "")
            }
            return effect
        case "set_badge":
            let clipped = effect.badge.map { String($0.prefix(12)) }
            return ScriptEffect(kind: "set_badge", badge: clipped)
        case "play_sound":
            let allowed: Set<String> = ["Glass", "Hero", "Ping", "Funk", "Pop", "Submarine", "Purr", "Basso"]
            let chosen = (effect.value.flatMap { allowed.contains($0) ? $0 : nil }) ?? "Glass"
            return ScriptEffect(kind: "play_sound", value: chosen)
        case "notify":
            return effect
        default:
            throw ScriptSandboxError.capabilityDenied("알 수 없는 effect: \(effect.kind)")
        }
    }

    public static func isPrivateOrReservedHost(_ host: String) -> Bool {
        var lower = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("[") && lower.hasSuffix("]") {
            lower = String(lower.dropFirst().dropLast())
        }
        while lower.hasSuffix(".") {
            lower.removeLast()
        }
        if lower.isEmpty || lower == "localhost" || lower == "::" || lower == "::1" || lower == "0.0.0.0" {
            return true
        }
        if lower.hasSuffix(".local") || lower.hasSuffix(".localhost") || lower.hasSuffix(".internal") {
            return true
        }
        // IPv6 예약 대역 (Link-local fe80:, ULA fc/fd, IPv4-mapped ::ffff:)
        if lower.hasPrefix("::ffff:") || lower.hasPrefix("fe80:") || lower.hasPrefix("fc") && lower.contains(":") || lower.hasPrefix("fd") && lower.contains(":") {
            return true
        }
        // 10진수/16진수/8진수 단일 숫자 IP 우회 차단 (예: 2130706433, 0x7f000001)
        if lower.allSatisfy(\.isNumber) || lower.hasPrefix("0x") {
            return true
        }
        if lower.hasPrefix("0.") || lower.hasPrefix("127.") || lower.hasPrefix("10.") || lower.hasPrefix("169.254.") || lower.hasPrefix("192.168.") {
            return true
        }
        let parts = lower.split(separator: ".")
        if parts.count == 4, let first = Int(parts[0]), let second = Int(parts[1]) {
            if first == 172 && (16...31).contains(second) { return true }
            if first == 100 && (64...127).contains(second) { return true } // CGNAT 100.64.0.0/10
            if first >= 224 { return true } // Multicast & Reserved
        }
        return false
    }

    public func initialState(script: String, manifest: ModivManifest? = nil, lang: ResolvedLanguage = .ko, deadlineMs: Int = 500) throws -> String {
        try Self.auditScript(script)
        return try runWithWatchdog(deadlineMs: deadlineMs, allowMainThreadDirect: script.contains("modivBroker")) {
            let ctx = try self.makeIsolatedContext(script: script, manifest: manifest, lang: lang)
            let result = ctx.evaluateScript("""
            (function() {
                var s = (typeof initialState === 'function') ? initialState() : {};
                return JSON.stringify(s || {});
            })()
            """)
            try self.checkException(ctx)
            return result?.toString() ?? "{}"
        }
    }

    public func render(
        script: String,
        manifest: ModivManifest? = nil,
        stateJSON: String,
        surface: SurfaceKind,
        lang: ResolvedLanguage = .ko,
        deadlineMs: Int = 500
    ) throws -> (tree: UITree, latencyMs: Double, memoryBytes: UInt64) {
        try auditOnce(script)
        let start = CFAbsoluteTimeGetCurrent()
        let direct = script.contains("modivBroker")
        let treeJSON: String = try runWithWatchdog(deadlineMs: deadlineMs, allowMainThreadDirect: direct) {
            let ctx = try self.cachedOrNewContext(script: script, manifest: manifest, lang: lang)
            ctx.setObject(stateJSON, forKeyedSubscript: "__modiv_state_json" as NSString)
            ctx.setObject(surface.rawValue, forKeyedSubscript: "__modiv_surface" as NSString)
            let res = ctx.evaluateScript("""
            (function() {
                var st = JSON.parse(__modiv_state_json || '{}');
                var tree = render(st, __modiv_surface);
                return JSON.stringify(tree);
            })()
            """)
            try self.checkException(ctx)
            guard let jsonStr = res?.toString(), jsonStr != "undefined" else {
                throw ScriptSandboxError.invalidReturnFormat("render()가 유효한 UITree를 반환하지 않았습니다.")
            }
            return jsonStr
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        let tree = try JSONDecoder().decode(UITree.self, from: Data(treeJSON.utf8))
        let memBytes = UInt64(script.utf8.count + stateJSON.utf8.count + treeJSON.utf8.count)
        return (tree, elapsedMs, memBytes)
    }

    public func handleAction(
        script: String,
        manifest: ModivManifest,
        stateJSON: String,
        actionID: String,
        payload: [String: JSONValue],
        surface: SurfaceKind,
        lang: ResolvedLanguage = .ko,
        deadlineMs: Int = 500
    ) throws -> ScriptActionResult {
        try auditOnce(script)
        let payloadData = try JSONEncoder().encode(payload)
        let payloadJSON = String(decoding: payloadData, as: UTF8.self)
        let start = CFAbsoluteTimeGetCurrent()
        let direct = script.contains("modivBroker")

        let rawOut: String = try runWithWatchdog(deadlineMs: deadlineMs, allowMainThreadDirect: direct) {
            let ctx = try self.cachedOrNewContext(script: script, manifest: manifest, lang: lang)
            ctx.setObject(stateJSON, forKeyedSubscript: "__modiv_state_json" as NSString)
            ctx.setObject(actionID, forKeyedSubscript: "__modiv_action_id" as NSString)
            ctx.setObject(payloadJSON, forKeyedSubscript: "__modiv_payload_json" as NSString)
            ctx.setObject(surface.rawValue, forKeyedSubscript: "__modiv_surface" as NSString)
            let res = ctx.evaluateScript("""
            (function() {
                var st = JSON.parse(__modiv_state_json || '{}');
                var pl = JSON.parse(__modiv_payload_json || '{}');
                var out = (typeof handleAction === 'function')
                    ? handleAction(st, __modiv_action_id, pl)
                    : { state: st, effects: [] };
                var nextState = (out && out.state !== undefined) ? out.state : st;
                var effects = (out && Array.isArray(out.effects)) ? out.effects : [];
                var tree = render(nextState, __modiv_surface);
                return JSON.stringify({ state: nextState, effects: effects, tree: tree });
            })()
            """)
            try self.checkException(ctx)
            guard let jsonStr = res?.toString(), jsonStr != "undefined" else {
                throw ScriptSandboxError.invalidReturnFormat("handleAction() 반환값이 비어 있습니다.")
            }
            return jsonStr
        }

        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        struct Envelope: Decodable {
            let state: JSONValue
            let effects: [ScriptEffect]
            let tree: UITree
        }
        let decoded = try JSONDecoder().decode(Envelope.self, from: Data(rawOut.utf8))
        let validatedEffects = try decoded.effects.map { try Self.validateEffect($0, manifest: manifest) }
        let nextStateData = try JSONEncoder().encode(decoded.state)
        let nextStateJSON = String(decoding: nextStateData, as: UTF8.self)
        let memBytes = UInt64(script.utf8.count + nextStateJSON.utf8.count + rawOut.utf8.count)
        return ScriptActionResult(
            stateJSON: nextStateJSON,
            tree: decoded.tree,
            effects: validatedEffects,
            latencyMs: elapsedMs,
            memoryBytes: memBytes
        )
    }

    public func onEvent(
        script: String,
        manifest: ModivManifest,
        stateJSON: String,
        eventJSON: String,
        surface: SurfaceKind,
        lang: ResolvedLanguage = .ko,
        deadlineMs: Int = 500
    ) throws -> ScriptActionResult {
        try Self.auditScript(script)
        let start = CFAbsoluteTimeGetCurrent()
        let rawOut: String = try runWithWatchdog(deadlineMs: deadlineMs, allowMainThreadDirect: script.contains("modivBroker")) {
            let ctx = try self.makeIsolatedContext(script: script, manifest: manifest, lang: lang)
            ctx.setObject(stateJSON, forKeyedSubscript: "__modiv_state_json" as NSString)
            ctx.setObject(eventJSON, forKeyedSubscript: "__modiv_event_json" as NSString)
            ctx.setObject(surface.rawValue, forKeyedSubscript: "__modiv_surface" as NSString)
            let res = ctx.evaluateScript("""
            (function() {
                var st = JSON.parse(__modiv_state_json || '{}');
                var ev = JSON.parse(__modiv_event_json || '{}');
                var out = (typeof onEvent === 'function')
                    ? onEvent(st, ev)
                    : { state: st, effects: [] };
                var nextState = (out && out.state !== undefined) ? out.state : st;
                var effects = (out && Array.isArray(out.effects)) ? out.effects : [];
                var tree = render(nextState, __modiv_surface);
                return JSON.stringify({ state: nextState, effects: effects, tree: tree });
            })()
            """)
            try self.checkException(ctx)
            guard let jsonStr = res?.toString(), jsonStr != "undefined" else {
                throw ScriptSandboxError.invalidReturnFormat("onEvent() 반환값이 비어 있습니다.")
            }
            return jsonStr
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        struct Envelope: Decodable {
            let state: JSONValue
            let effects: [ScriptEffect]
            let tree: UITree
        }
        let decoded = try JSONDecoder().decode(Envelope.self, from: Data(rawOut.utf8))
        let validatedEffects = try decoded.effects.map { try Self.validateEffect($0, manifest: manifest) }
        let nextStateData = try JSONEncoder().encode(decoded.state)
        let nextStateJSON = String(decoding: nextStateData, as: UTF8.self)
        let memBytes = UInt64(script.utf8.count + nextStateJSON.utf8.count + rawOut.utf8.count)
        return ScriptActionResult(
            stateJSON: nextStateJSON,
            tree: decoded.tree,
            effects: validatedEffects,
            latencyMs: elapsedMs,
            memoryBytes: memBytes
        )
    }

    private func makeIsolatedContext(script: String, manifest: ModivManifest?, lang: ResolvedLanguage = .ko) throws -> JSContext {
        guard let vm = JSVirtualMachine(), let ctx = JSContext(virtualMachine: vm) else {
            throw ScriptSandboxError.runtimeException("JSVirtualMachine 생성 실패")
        }
        ctx.evaluateScript("""
        var eval = undefined;
        var Function = undefined;
        var window = undefined;
        var document = undefined;
        var fetch = undefined;
        var XMLHttpRequest = undefined;
        var process = undefined;
        var require = undefined;
        var MODIV_LANG = "\(lang.rawValue)";
        function L(ko, en) { return MODIV_LANG === 'en' ? en : ko; }
        """)

        let hub = self.brokerHub
        let brokerBlock: @convention(block) (String, String) -> String = { command, argsJSON in
            guard let manifest else {
                return "{\"ok\":false,\"error\":\"미선언 브로커 권한 차단\"}"
            }
            guard ScriptSandbox.isBrokerCommandAllowed(command, manifest: manifest) else {
                return "{\"ok\":false,\"error\":\"미선언 브로커 권한 차단: \(command)\"}"
            }
            var args: [String: String] = [:]
            if let data = argsJSON.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                for (k, v) in obj {
                    args[k] = String(describing: v)
                }
            }
            let raw = hub.execute(command: command, arguments: args)
            if let outData = try? JSONSerialization.data(withJSONObject: raw, options: []),
               let outStr = String(data: outData, encoding: .utf8) {
                return outStr
            }
            return "{\"ok\":false,\"error\":\"브로커 직렬화 실패\"}"
        }
        ctx.setObject(brokerBlock, forKeyedSubscript: "__modiv_broker_raw" as NSString)
        ctx.evaluateScript("""
        function modivBroker(command, args) {
          var raw = __modiv_broker_raw(String(command || ''), JSON.stringify(args || {}));
          try { return JSON.parse(raw); } catch (e) { return { ok: false, error: 'parse_error' }; }
        }
        """)

        ctx.evaluateScript(script)
        try checkException(ctx)
        return ctx
    }

    private func checkException(_ ctx: JSContext) throws {
        if let exc = ctx.exception {
            ctx.exception = nil
            throw ScriptSandboxError.runtimeException(exc.toString() ?? "Unknown JS error")
        }
    }

    private func runWithWatchdog<T: Sendable>(
        deadlineMs: Int,
        allowMainThreadDirect: Bool = false,
        work: @escaping @Sendable () throws -> T
    ) throws -> T {
        if allowMainThreadDirect && Thread.isMainThread {
            return try work()
        }
        let sem = DispatchSemaphore(value: 0)
        let box = WatchdogResultBox<T>()
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                box.result = .success(try work())
            } catch {
                box.result = .failure(error)
            }
            sem.signal()
        }
        let timeout = DispatchTime.now() + .milliseconds(max(50, deadlineMs))
        if sem.wait(timeout: timeout) == .timedOut {
            throw ScriptSandboxError.executionTimeout(deadlineMs)
        }
        guard let res = box.result else {
            throw ScriptSandboxError.executionTimeout(deadlineMs)
        }
        return try res.get()
    }
}

private final class WatchdogResultBox<T: Sendable>: @unchecked Sendable {
    var result: Result<T, Error>?
}
