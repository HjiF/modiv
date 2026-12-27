import Foundation

public struct HotkeyBinding: Codable, Sendable, Equatable, Hashable {
    public let pluginID: String
    public let shortcut: String
    public let actionID: String

    public init(pluginID: String, shortcut: String, actionID: String) {
        self.pluginID = pluginID
        self.shortcut = shortcut
        self.actionID = actionID
    }
}

public struct LeaderSequenceBinding: Codable, Sendable, Equatable, Hashable {
    public let pluginID: String
    public let sequence: [String]
    public let actionID: String

    public init(pluginID: String, sequence: [String], actionID: String) {
        self.pluginID = pluginID
        self.sequence = sequence
        self.actionID = actionID
    }
}

public enum ModifierKey: String, Codable, Sendable {
    case command
    case option
    case control
    case shift
}

public struct DoubleTapBinding: Codable, Sendable, Equatable, Hashable {
    public let pluginID: String
    public let modifier: ModifierKey
    public let actionID: String

    public init(pluginID: String, modifier: ModifierKey, actionID: String) {
        self.pluginID = pluginID
        self.modifier = modifier
        self.actionID = actionID
    }
}

public struct ClipboardPayload: Sendable, Equatable {
    public let text: String
    public let plainText: String
    public let sourceApp: String
    public let pasteboardTypes: [String]
    public let timestampMs: Int64

    public init(
        text: String,
        plainText: String? = nil,
        sourceApp: String,
        pasteboardTypes: [String] = ["public.utf8-plain-text"],
        timestampMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.text = text
        self.plainText = plainText ?? text
        self.sourceApp = sourceApp
        self.pasteboardTypes = pasteboardTypes
        self.timestampMs = timestampMs
    }
}

/// Single OS Multiplexer: routes global hotkeys, leader sequences, modifier double-taps, clipboard fan-out, and scheduled jobs.
public final class Multiplexer: @unchecked Sendable {
    private let lock = NSLock()
    private var hotkeys: [String: HotkeyBinding] = [:]
    private var leaderBindings: [LeaderSequenceBinding] = []
    private var doubleTapBindings: [ModifierKey: DoubleTapBinding] = [:]
    private var clipboardSubscribers: [String: @Sendable (ClipboardPayload) -> Void] = [:]
    private var scheduledTimers: [String: DispatchSourceTimer] = [:]
    private var lastModifierTap: [ModifierKey: Date] = [:]

    public init() {}

    deinit {
        lock.lock()
        for timer in scheduledTimers.values {
            timer.cancel()
        }
        scheduledTimers.removeAll()
        lock.unlock()
    }

    public func registerHotkey(_ binding: HotkeyBinding) {
        lock.lock()
        hotkeys[binding.shortcut] = binding
        lock.unlock()
    }

    public func routeHotkey(_ shortcut: String) -> HotkeyBinding? {
        lock.lock()
        defer { lock.unlock() }
        return hotkeys[shortcut]
    }

    public func registerLeaderSequence(_ binding: LeaderSequenceBinding) {
        lock.lock()
        leaderBindings.removeAll { $0.pluginID == binding.pluginID && $0.sequence == binding.sequence }
        leaderBindings.append(binding)
        lock.unlock()
    }

    public func routeLeaderSequence(_ sequence: [String]) -> LeaderSequenceBinding? {
        lock.lock()
        defer { lock.unlock() }
        return leaderBindings.first { $0.sequence == sequence }
    }

    public func registerDoubleTap(_ binding: DoubleTapBinding) {
        lock.lock()
        doubleTapBindings[binding.modifier] = binding
        lock.unlock()
    }

    public func recordModifierTap(_ modifier: ModifierKey, now: Date = Date(), threshold: TimeInterval = 0.32) -> DoubleTapBinding? {
        lock.lock()
        defer { lock.unlock() }
        defer { lastModifierTap[modifier] = now }
        if let prev = lastModifierTap[modifier], now.timeIntervalSince(prev) <= threshold {
            lastModifierTap.removeValue(forKey: modifier)
            return doubleTapBindings[modifier]
        }
        return nil
    }

    public func subscribeClipboard(pluginID: String, handler: @escaping @Sendable (ClipboardPayload) -> Void) {
        lock.lock()
        clipboardSubscribers[pluginID] = handler
        lock.unlock()
    }

    public func fanOutClipboard(_ payload: ClipboardPayload) {
        lock.lock()
        let handlers = Array(clipboardSubscribers.values)
        lock.unlock()
        for handler in handlers {
            handler(payload)
        }
    }

    public func schedule(pluginID: String, intervalSeconds: TimeInterval, handler: @escaping @Sendable () -> Void) {
        lock.lock()
        scheduledTimers[pluginID]?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + intervalSeconds, repeating: intervalSeconds)
        timer.setEventHandler(handler: handler)
        scheduledTimers[pluginID] = timer
        lock.unlock()
        timer.resume()
    }

    public func unbindAll(for pluginID: String) {
        lock.lock()
        hotkeys = hotkeys.filter { $0.value.pluginID != pluginID }
        leaderBindings.removeAll { $0.pluginID == pluginID }
        doubleTapBindings = doubleTapBindings.filter { $0.value.pluginID != pluginID }
        clipboardSubscribers.removeValue(forKey: pluginID)
        if let timer = scheduledTimers.removeValue(forKey: pluginID) {
            timer.cancel()
        }
        lock.unlock()
    }

    public func activeBindingCount(for pluginID: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let hk = hotkeys.values.filter { $0.pluginID == pluginID }.count
        let ld = leaderBindings.filter { $0.pluginID == pluginID }.count
        let dt = doubleTapBindings.values.filter { $0.pluginID == pluginID }.count
        let cb = clipboardSubscribers[pluginID] != nil ? 1 : 0
        let sc = scheduledTimers[pluginID] != nil ? 1 : 0
        return hk + ld + dt + cb + sc
    }
}
