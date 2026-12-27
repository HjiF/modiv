import AppKit
import CoreAudio
import CoreMediaIO
import Foundation

public enum HardwarePrivacyKind: String, Sendable, Codable, Equatable {
    case microphone
    case camera
}

public struct HardwareDeviceState: Identifiable, Sendable, Codable, Equatable {
    public let id: String
    public let kind: HardwarePrivacyKind
    public let deviceName: String
    public let isActive: Bool
    public let uid: String

    public init(
        id: String,
        kind: HardwarePrivacyKind,
        deviceName: String,
        isActive: Bool,
        uid: String
    ) {
        self.id = id
        self.kind = kind
        self.deviceName = deviceName
        self.isActive = isActive
        self.uid = uid
    }
}

public struct HardwarePrivacyEvent: Identifiable, Sendable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let kind: HardwarePrivacyKind
    public let deviceName: String
    public let isActive: Bool
    public let suspectedProcesses: [String]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        kind: HardwarePrivacyKind,
        deviceName: String,
        isActive: Bool,
        suspectedProcesses: [String]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.deviceName = deviceName
        self.isActive = isActive
        self.suspectedProcesses = suspectedProcesses
    }
}

public struct HardwarePrivacySnapshot: Sendable, Codable, Equatable {
    public let microphoneActive: Bool
    public let cameraActive: Bool
    public let microphones: [HardwareDeviceState]
    public let cameras: [HardwareDeviceState]
    public let suspectedProcesses: [String]
    public let recentEvents: [HardwarePrivacyEvent]

    public var isAnyActive: Bool { microphoneActive || cameraActive }

    public init(
        microphoneActive: Bool = false,
        cameraActive: Bool = false,
        microphones: [HardwareDeviceState] = [],
        cameras: [HardwareDeviceState] = [],
        suspectedProcesses: [String] = [],
        recentEvents: [HardwarePrivacyEvent] = []
    ) {
        self.microphoneActive = microphoneActive
        self.cameraActive = cameraActive
        self.microphones = microphones
        self.cameras = cameras
        self.suspectedProcesses = suspectedProcesses
        self.recentEvents = recentEvents
    }
}

/// OverSight급 CoreAudio / CoreMediaIO 마이크·웹캠 점유 실시간 리스너 브로커.
/// 0-Polling 이벤트 리스너 기반이며, suspend/teardown 시 모든 리스너 블록을 즉시 해제한다.
public final class HardwarePrivacyMonitor: @unchecked Sendable {
    public static let shared = HardwarePrivacyMonitor()
    private static let maxEventHistory = 40

    private let lock = NSLock()
    private let listenerQueue = DispatchQueue(label: "app.ezbuilder.modiv.privacy.hw", qos: .utility)

    private var isMonitoring = false
    private var onChangeHandler: (@Sendable (HardwarePrivacySnapshot) -> Void)?

    // Registered CoreAudio listener references
    private var audioDevicesBlock: AudioObjectPropertyListenerBlock?
    private var audioRunningBlocks: [AudioDeviceID: AudioObjectPropertyListenerBlock] = [:]

    // Registered CoreMediaIO listener references
    private var cmioDevicesBlock: CMIOObjectPropertyListenerBlock?
    private var cmioRunningBlocks: [CMIODeviceID: CMIOObjectPropertyListenerBlock] = [:]

    // Last observed states for transition detection
    private var prevMicStates: [String: Bool] = [:]
    private var prevCamStates: [String: Bool] = [:]
    private var eventHistory: [HardwarePrivacyEvent] = []

    private static let knownAVBundlePrefixes: [String] = [
        "us.zoom.xos", "com.microsoft.teams", "com.tinyspeck.slackmacgap",
        "com.hnc.Discord", "com.apple.FaceTime", "com.apple.QuickTimePlayerX",
        "com.apple.PhotoBooth", "com.google.Chrome", "com.apple.Safari",
        "company.thebrowser.Browser", "org.mozilla.firefox", "com.obsproject.obs-studio",
        "com.loom.desktop", "com.cisco.webexmeetingsapp", "com.brave.Browser"
    ]

    public init() {}

    deinit {
        stopMonitoring()
    }

    public func isActiveMonitoring() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isMonitoring
    }

    /// 현재 마이크 및 웹캠 하드웨어 점유 상태를 즉시 조회한다(비블로킹).
    public func snapshot() -> HardwarePrivacySnapshot {
        let mics = queryAudioInputDevices()
        let cams = queryCameraDevices()
        let micActive = mics.contains(where: \.isActive)
        let camActive = cams.contains(where: \.isActive)
        let suspected = (micActive || camActive) ? detectSuspectedMediaProcesses() : []

        lock.lock()
        let events = eventHistory
        lock.unlock()

        return HardwarePrivacySnapshot(
            microphoneActive: micActive,
            cameraActive: camActive,
            microphones: mics,
            cameras: cams,
            suspectedProcesses: suspected,
            recentEvents: events
        )
    }

    /// CoreAudio + CoreMediaIO 하드웨어 이벤트 리스너를 시작한다.
    public func startMonitoring(onChange: @escaping @Sendable (HardwarePrivacySnapshot) -> Void) {
        lock.lock()
        onChangeHandler = onChange
        let alreadyRunning = isMonitoring
        isMonitoring = true
        lock.unlock()

        if !alreadyRunning {
            installAudioListeners()
            installCameraListeners()
        }
        let snap = evaluateAndRecordTransitions(emitEvents: false)
        onChange(snap)
    }

    /// 모든 CoreAudio + CoreMediaIO 리스너를 안전하게 제거한다.
    public func stopMonitoring() {
        lock.lock()
        let wasMonitoring = isMonitoring
        isMonitoring = false
        onChangeHandler = nil
        let oldAudioDevicesBlock = audioDevicesBlock
        audioDevicesBlock = nil
        let oldAudioRunning = audioRunningBlocks
        audioRunningBlocks.removeAll()
        let oldCMIODevicesBlock = cmioDevicesBlock
        cmioDevicesBlock = nil
        let oldCMIORunning = cmioRunningBlocks
        cmioRunningBlocks.removeAll()
        lock.unlock()

        guard wasMonitoring else { return }

        if let block = oldAudioDevicesBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, listenerQueue, block)
        }
        for (devID, block) in oldAudioRunning {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(devID, &addr, listenerQueue, block)
        }

        if let block = oldCMIODevicesBlock {
            var addr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            CMIOObjectRemovePropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &addr, listenerQueue, block)
        }
        for (devID, block) in oldCMIORunning {
            var addr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            CMIOObjectRemovePropertyListenerBlock(devID, &addr, listenerQueue, block)
        }
    }

    public func clearEventHistory() {
        lock.lock()
        eventHistory.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    // MARK: - CoreAudio Microphone Listeners

    private func installAudioListeners() {
        var devListAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let listBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.refreshAudioRunningListeners()
            self.handleHardwareNotification()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &devListAddr,
            listenerQueue,
            listBlock
        )
        if status == noErr {
            lock.lock()
            audioDevicesBlock = listBlock
            lock.unlock()
        }
        refreshAudioRunningListeners()
    }

    private func refreshAudioRunningListeners() {
        let inputIDs = listAudioInputDeviceIDs()
        lock.lock()
        guard isMonitoring else {
            lock.unlock()
            return
        }
        let existingIDs = Set(audioRunningBlocks.keys)
        let currentSet = Set(inputIDs)
        let toAdd = currentSet.subtracting(existingIDs)
        let toRemove = existingIDs.subtracting(currentSet)
        var removedBlocks: [(AudioDeviceID, AudioObjectPropertyListenerBlock)] = []
        for id in toRemove {
            if let blk = audioRunningBlocks.removeValue(forKey: id) {
                removedBlocks.append((id, blk))
            }
        }
        lock.unlock()

        for (id, blk) in removedBlocks {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, blk)
        }

        for id in toAdd {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let blk: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.handleHardwareNotification()
            }
            if AudioObjectAddPropertyListenerBlock(id, &addr, listenerQueue, blk) == noErr {
                lock.lock()
                if isMonitoring {
                    audioRunningBlocks[id] = blk
                }
                lock.unlock()
            }
        }
    }

    // MARK: - CoreMediaIO Camera Listeners

    private func installCameraListeners() {
        var devListAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        let listBlock: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.refreshCameraRunningListeners()
            self.handleHardwareNotification()
        }
        let status = CMIOObjectAddPropertyListenerBlock(
            CMIOObjectID(kCMIOObjectSystemObject),
            &devListAddr,
            listenerQueue,
            listBlock
        )
        if status == noErr {
            lock.lock()
            cmioDevicesBlock = listBlock
            lock.unlock()
        }
        refreshCameraRunningListeners()
    }

    private func refreshCameraRunningListeners() {
        let camIDs = listCameraDeviceIDs()
        lock.lock()
        guard isMonitoring else {
            lock.unlock()
            return
        }
        let existingIDs = Set(cmioRunningBlocks.keys)
        let currentSet = Set(camIDs)
        let toAdd = currentSet.subtracting(existingIDs)
        let toRemove = existingIDs.subtracting(currentSet)
        var removedBlocks: [(CMIODeviceID, CMIOObjectPropertyListenerBlock)] = []
        for id in toRemove {
            if let blk = cmioRunningBlocks.removeValue(forKey: id) {
                removedBlocks.append((id, blk))
            }
        }
        lock.unlock()

        for (id, blk) in removedBlocks {
            var addr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            CMIOObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, blk)
        }

        for id in toAdd {
            var addr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            let blk: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.handleHardwareNotification()
            }
            if CMIOObjectAddPropertyListenerBlock(id, &addr, listenerQueue, blk) == noErr {
                lock.lock()
                if isMonitoring {
                    cmioRunningBlocks[id] = blk
                }
                lock.unlock()
            }
        }
    }

    private func handleHardwareNotification() {
        let snap = evaluateAndRecordTransitions(emitEvents: true)
        lock.lock()
        let cb = isMonitoring ? onChangeHandler : nil
        lock.unlock()
        cb?(snap)
    }

    private func evaluateAndRecordTransitions(emitEvents: Bool) -> HardwarePrivacySnapshot {
        let mics = queryAudioInputDevices()
        let cams = queryCameraDevices()
        let micActive = mics.contains(where: \.isActive)
        let camActive = cams.contains(where: \.isActive)
        let suspected = (micActive || camActive) ? detectSuspectedMediaProcesses() : []

        lock.lock()
        if emitEvents {
            for m in mics {
                let prev = prevMicStates[m.id] ?? false
                if prev != m.isActive {
                    eventHistory.insert(HardwarePrivacyEvent(
                        kind: .microphone,
                        deviceName: m.deviceName,
                        isActive: m.isActive,
                        suspectedProcesses: m.isActive ? suspected : []
                    ), at: 0)
                }
            }
            for c in cams {
                let prev = prevCamStates[c.id] ?? false
                if prev != c.isActive {
                    eventHistory.insert(HardwarePrivacyEvent(
                        kind: .camera,
                        deviceName: c.deviceName,
                        isActive: c.isActive,
                        suspectedProcesses: c.isActive ? suspected : []
                    ), at: 0)
                }
            }
            if eventHistory.count > Self.maxEventHistory {
                eventHistory.removeLast(eventHistory.count - Self.maxEventHistory)
            }
        }
        prevMicStates = Dictionary(uniqueKeysWithValues: mics.map { ($0.id, $0.isActive) })
        prevCamStates = Dictionary(uniqueKeysWithValues: cams.map { ($0.id, $0.isActive) })
        let events = eventHistory
        lock.unlock()

        return HardwarePrivacySnapshot(
            microphoneActive: micActive,
            cameraActive: camActive,
            microphones: mics,
            cameras: cams,
            suspectedProcesses: suspected,
            recentEvents: events
        )
    }

    // MARK: - Low-Level CoreAudio & CoreMediaIO Queries

    private func listAudioInputDeviceIDs() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return [] }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids.filter { audioInputChannelCount(deviceID: $0) > 0 }
    }

    private func audioInputChannelCount(deviceID: AudioDeviceID) -> Int {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &dataSize) == noErr,
              dataSize >= MemoryLayout<AudioBufferList>.size else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(dataSize), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &dataSize, raw) == noErr else { return 0 }
        let listPtr = raw.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(listPtr)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func queryAudioInputDevices() -> [HardwareDeviceState] {
        listAudioInputDeviceIDs().map { devID in
            let name = audioStringProperty(devID, selector: kAudioObjectPropertyName) ?? "Microphone \(devID)"
            let uid = audioStringProperty(devID, selector: kAudioDevicePropertyDeviceUID) ?? "audio-\(devID)"
            var running: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let ok = AudioObjectGetPropertyData(devID, &addr, 0, nil, &size, &running) == noErr
            return HardwareDeviceState(
                id: "mic-\(uid)",
                kind: .microphone,
                deviceName: name,
                isActive: ok && running != 0,
                uid: uid
            )
        }
    }

    private func audioStringProperty(_ devID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(devID, &addr, 0, nil, &size, &cfStr) == noErr,
              let val = cfStr?.takeRetainedValue() else { return nil }
        return val as String
    }

    private func listCameraDeviceIDs() -> [CMIODeviceID] {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return [] }
        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var ids = [CMIODeviceID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, dataSize, &used, &ids) == noErr else {
            return []
        }
        return ids.filter { cameraHasInputStreams($0) }
    }

    private func cameraHasInputStreams(_ devID: CMIODeviceID) -> Bool {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyStreams),
            mScope: CMIOObjectPropertyScope(kCMIODevicePropertyScopeInput),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        let status = CMIOObjectGetPropertyDataSize(devID, &addr, 0, nil, &dataSize)
        return status == noErr && dataSize > 0
    }

    private func queryCameraDevices() -> [HardwareDeviceState] {
        listCameraDeviceIDs().map { devID in
            let name = cmioStringProperty(devID, selector: CMIOObjectPropertySelector(kCMIOObjectPropertyName)) ?? "Camera \(devID)"
            let uid = cmioStringProperty(devID, selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID)) ?? "cam-\(devID)"
            var running: UInt32 = 0
            var used: UInt32 = 0
            var addr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            let ok = CMIOObjectGetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running) == noErr
            return HardwareDeviceState(
                id: "cam-\(uid)",
                kind: .camera,
                deviceName: name,
                isActive: ok && running != 0,
                uid: uid
            )
        }
    }

    private func cmioStringProperty(_ devID: CMIODeviceID, selector: CMIOObjectPropertySelector) -> String? {
        var addr = CMIOObjectPropertyAddress(
            mSelector: selector,
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var cfStr: Unmanaged<CFString>?
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<Unmanaged<CFString>?>.size), &used, &cfStr) == noErr,
              let val = cfStr?.takeRetainedValue() else { return nil }
        return val as String
    }

    private func detectSuspectedMediaProcesses() -> [String] {
        let running = NSWorkspace.shared.runningApplications
        var matches: [String] = []
        for app in running {
            guard let bid = app.bundleIdentifier else { continue }
            if Self.knownAVBundlePrefixes.contains(where: { bid.hasPrefix($0) }) {
                if let name = app.localizedName, !name.isEmpty, !matches.contains(name) {
                    matches.append(name)
                }
            }
        }
        return Array(matches.prefix(6))
    }
}
