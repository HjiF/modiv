import AppKit
import AVFoundation
import Carbon
import CoreGraphics
import Foundation

// MARK: - Wellness Studio Models (Hand Mirror + LookAway + Klack Replacement)

public struct CameraDeviceInfo: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum MechanicalSwitchProfile: String, Codable, CaseIterable, Sendable, Identifiable {
    case cherryBlue
    case cherryBrown
    case topre
    case holyPanda

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .cherryBlue: return "Cherry MX Blue (청축)"
        case .cherryBrown: return "Cherry MX Brown (갈축)"
        case .topre: return "Topre 정전용량 (도각)"
        case .holyPanda: return "Holy Panda (톡톡)"
        }
    }

    public var baseFrequencyHz: Double {
        switch self {
        case .cherryBlue: return 2800
        case .cherryBrown: return 1400
        case .topre: return 420
        case .holyPanda: return 950
        }
    }
}

public enum EyeBreakPhase: String, Sendable, Equatable {
    case working
    case breakDue
    case resting
    case pausedIdle
}

public struct EyeBreakStateMachine: Codable, Sendable, Equatable {
    public var workIntervalSeconds: Int
    public var breakDurationSeconds: Int
    public var idlePauseThresholdSeconds: Int
    public var elapsedWorkSeconds: Int
    public var remainingBreakSeconds: Int
    public var completedBreaksToday: Int
    public var enabled: Bool

    public init(
        workIntervalSeconds: Int = 20 * 60,
        breakDurationSeconds: Int = 20,
        idlePauseThresholdSeconds: Int = 180,
        elapsedWorkSeconds: Int = 0,
        remainingBreakSeconds: Int = 0,
        completedBreaksToday: Int = 0,
        enabled: Bool = true
    ) {
        self.workIntervalSeconds = max(60, workIntervalSeconds)
        self.breakDurationSeconds = max(5, breakDurationSeconds)
        self.idlePauseThresholdSeconds = max(30, idlePauseThresholdSeconds)
        self.elapsedWorkSeconds = elapsedWorkSeconds
        self.remainingBreakSeconds = remainingBreakSeconds
        self.completedBreaksToday = completedBreaksToday
        self.enabled = enabled
    }

    public mutating func tick(deltaSeconds: Int, systemIdleSeconds: Double) -> EyeBreakPhase {
        guard enabled else { return .working }
        if remainingBreakSeconds > 0 {
            remainingBreakSeconds = max(0, remainingBreakSeconds - deltaSeconds)
            if remainingBreakSeconds == 0 {
                completedBreaksToday += 1
                elapsedWorkSeconds = 0
                return .working
            }
            return .resting
        }
        if systemIdleSeconds >= Double(idlePauseThresholdSeconds) {
            return .pausedIdle
        }
        elapsedWorkSeconds += deltaSeconds
        if elapsedWorkSeconds >= workIntervalSeconds {
            remainingBreakSeconds = breakDurationSeconds
            return .breakDue
        }
        return .working
    }

    public mutating func startBreakNow() {
        remainingBreakSeconds = breakDurationSeconds
    }

    public mutating func snooze(minutes: Int = 5) {
        remainingBreakSeconds = 0
        elapsedWorkSeconds = max(0, workIntervalSeconds - minutes * 60)
    }

    public mutating func skipBreak() {
        remainingBreakSeconds = 0
        elapsedWorkSeconds = 0
    }

    public var remainingWorkSeconds: Int {
        max(0, workIntervalSeconds - elapsedWorkSeconds)
    }
}

public struct WellnessSettings: Codable, Sendable, Equatable {
    public var mirrorFlipped: Bool
    public var ringLightEnabled: Bool
    public var eyeBreak: EyeBreakStateMachine
    public var keySoundEnabled: Bool
    public var keySoundProfile: MechanicalSwitchProfile
    public var keySoundVolume: Double
    public var muteInSecureInput: Bool

    public init(
        mirrorFlipped: Bool = true,
        ringLightEnabled: Bool = false,
        eyeBreak: EyeBreakStateMachine = EyeBreakStateMachine(),
        keySoundEnabled: Bool = false,
        keySoundProfile: MechanicalSwitchProfile = .topre,
        keySoundVolume: Double = 0.55,
        muteInSecureInput: Bool = true
    ) {
        self.mirrorFlipped = mirrorFlipped
        self.ringLightEnabled = ringLightEnabled
        self.eyeBreak = eyeBreak
        self.keySoundEnabled = keySoundEnabled
        self.keySoundProfile = keySoundProfile
        self.keySoundVolume = keySoundVolume
        self.muteInSecureInput = muteInSecureInput
    }
}

// MARK: - Procedural Mechanical Switch DSP (0 MB External Audio Files)

public enum MechanicalKeySoundDSP {
    /// 순수 수학 프로시저럴 PCM 파형 합성 (테스트 가능, 피크 클리핑 방지).
    public static func synthesizeSwitchSamples(
        profile: MechanicalSwitchProfile,
        isKeyDown: Bool,
        sampleRate: Double = 44_100,
        volume: Double = 0.6
    ) -> [Float] {
        let durationSec = isKeyDown ? 0.028 : 0.020
        let count = max(64, Int(sampleRate * durationSec))
        let freq = profile.baseFrequencyHz * (isKeyDown ? 1.0 : 1.18)
        let decay = isKeyDown ? 140.0 : 190.0
        let vol = max(0.0, min(1.0, volume))
        var samples = [Float](repeating: 0, count: count)
        var rng: UInt64 = isKeyDown ? 0x9E3779B97F4A7C15 : 0xBF58476D1CE4E5B9

        for i in 0..<count {
            let t = Double(i) / sampleRate
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let noise = (Double(Int64(bitPattern: rng) >> 33) / Double(Int32.max)) * exp(-t * 420.0)
            let body = sin(2.0 * .pi * freq * t) * exp(-t * decay)
            let thock = sin(2.0 * .pi * 160.0 * t) * exp(-t * 95.0) * (profile == .topre ? 0.65 : 0.28)
            let mixed = (body * 0.55 + noise * 0.35 + thock) * vol
            samples[i] = Float(max(-0.98, min(0.98, mixed)))
        }
        return samples
    }
}

// MARK: - Full-Screen Glass Eye Break Overlay Panel

private final class EyeBreakOverlayPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

private final class EyeBreakOverlayContentView: NSView {
    private let titleLabel = NSTextField(labelWithString: "20-20-20 눈 휴식 시간")
    private let subtitleLabel = NSTextField(labelWithString: "잠시 6m 이상 먼 곳을 바라보며 눈의 피로를 풀어주세요")
    private let countdownLabel = NSTextField(labelWithString: "20초")
    private var onSnooze: (() -> Void)?
    private var onSkip: (() -> Void)?

    init(frame: NSRect, remainingSeconds: Int, onSnooze: @escaping () -> Void, onSkip: @escaping () -> Void) {
        self.onSnooze = onSnooze
        self.onSkip = onSkip
        super.init(frame: frame)
        wantsLayer = true

        let effect = NSVisualEffectView(frame: bounds)
        effect.autoresizingMask = [.width, .height]
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.appearance = NSAppearance(named: .darkAqua)
        addSubview(effect)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .white
        subtitleLabel.font = NSFont.systemFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = NSColor.white.withAlphaComponent(0.80)
        countdownLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold)
        countdownLabel.textColor = NSColor(srgbRed: 0.38, green: 0.65, blue: 0.98, alpha: 1.0)
        countdownLabel.stringValue = "\(max(1, remainingSeconds))초"

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 12

        let snoozeBtn = NSButton(title: "+5분 연기", target: self, action: #selector(handleSnooze))
        snoozeBtn.bezelStyle = .rounded
        snoozeBtn.controlSize = .large

        let skipBtn = NSButton(title: "지금 건너뛰기 (ESC)", target: self, action: #selector(handleSkip))
        skipBtn.bezelStyle = .rounded
        skipBtn.controlSize = .large

        btnRow.addArrangedSubview(snoozeBtn)
        btnRow.addArrangedSubview(skipBtn)

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(countdownLabel)
        stack.addArrangedSubview(subtitleLabel)
        stack.addArrangedSubview(btnRow)

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func updateCountdown(_ seconds: Int) {
        countdownLabel.stringValue = "\(max(0, seconds))초"
    }

    @objc private func handleSnooze() { onSnooze?() }
    @objc private func handleSkip() { onSkip?() }
}

// MARK: - WellnessStudioBroker

public final class WellnessStudioBroker: @unchecked Sendable {
    public static let shared = WellnessStudioBroker()
    private static let ownerID = "modiv.wellness"
    private static let eyeBreakTimerOwnerID = "modiv.wellness.eyebreak"

    private let lock = NSLock()
    private var settings = WellnessSettings()
    private var tapToken: GlobalEventTapHub.SubscriptionToken?
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var captureSession: AVCaptureSession?
    private var eyeBreakPanel: EyeBreakOverlayPanel?
    private var eyeBreakContentView: EyeBreakOverlayContentView?

    public var onPersistSettings: (@Sendable (String) -> Void)?
    public var onEyeBreakStateChanged: (@Sendable (EyeBreakStateMachine, EyeBreakPhase) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    public func currentSettings() -> WellnessSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func updateSettings(_ mutate: (inout WellnessSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        let cb = onPersistSettings
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
        reconcileKeySoundTap(enabled: copy.keySoundEnabled)
    }

    public func importSettingsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WellnessSettings.self, from: data) else { return }
        lock.lock()
        settings = decoded
        lock.unlock()
    }

    public func exportSettingsJSON() -> String {
        let cur = currentSettings()
        guard let data = try? JSONEncoder().encode(cur), let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    public func availableCameraDevices() -> [CameraDeviceInfo] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.map { CameraDeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }

    public func availableCameraNames() -> [String] {
        availableCameraDevices().map(\.name)
    }

    public func stopCameraSession() {
        lock.lock()
        let session = captureSession
        captureSession = nil
        lock.unlock()
        if let session, session.isRunning {
            session.stopRunning()
        }
    }

    public func triggerEyeBreakOverlayNow() {
        updateSettings { $0.eyeBreak.startBreakNow() }
        let rem = currentSettings().eyeBreak.remainingBreakSeconds
        DispatchQueue.main.async { [weak self] in
            self?.showEyeBreakOverlayOnMain(remainingSeconds: rem)
        }
    }

    public func dismissEyeBreakOverlay() {
        DispatchQueue.main.async { [weak self] in
            self?.closeEyeBreakOverlayOnMain()
        }
    }

    public func playPreviewClick(profile: MechanicalSwitchProfile? = nil) {
        let cfg = currentSettings()
        let p = profile ?? cfg.keySoundProfile
        let samples = MechanicalKeySoundDSP.synthesizeSwitchSamples(profile: p, isKeyDown: true, volume: cfg.keySoundVolume)
        playSamples(samples)
    }

    public func start() {
        reconcileKeySoundTap(enabled: currentSettings().keySoundEnabled)
        DemandDrivenScheduler.shared.register(owner: Self.eyeBreakTimerOwnerID, tier: .menuBar, interval: 1.0) { [weak self] in
            self?.tickEyeBreak()
        }
    }

    public func stop() {
        DemandDrivenScheduler.shared.unregister(owner: Self.eyeBreakTimerOwnerID)
        reconcileKeySoundTap(enabled: false)
        stopCameraSession()
        dismissEyeBreakOverlay()
        lock.lock()
        audioEngine?.stop()
        audioEngine = nil
        playerNode = nil
        lock.unlock()
    }

    public func teardown() {
        stop()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(18 * 1024)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "wellness.status":
            let st = currentSettings()
            return [
                "ok": true,
                "eye_break_enabled": st.eyeBreak.enabled,
                "remaining_work_seconds": st.eyeBreak.remainingWorkSeconds,
                "key_sound": st.keySoundEnabled,
                "cameras": availableCameraNames().count
            ]
        default:
            return ["ok": false, "error": "unknown_wellness_command", "command": command]
        }
    }

    private func tickEyeBreak() {
        let anyEvent = CGEventType(rawValue: ~0) ?? .keyDown
        let idleSec = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
        lock.lock()
        let phase = settings.eyeBreak.tick(deltaSeconds: 1, systemIdleSeconds: idleSec)
        let snapshot = settings.eyeBreak
        let cb = onEyeBreakStateChanged
        lock.unlock()

        cb?(snapshot, phase)

        if phase == .breakDue {
            DispatchQueue.main.async { [weak self] in
                self?.showEyeBreakOverlayOnMain(remainingSeconds: snapshot.remainingBreakSeconds)
            }
        } else if phase == .resting {
            DispatchQueue.main.async { [weak self] in
                self?.eyeBreakContentView?.updateCountdown(snapshot.remainingBreakSeconds)
            }
        } else if phase == .working {
            DispatchQueue.main.async { [weak self] in
                if self?.eyeBreakPanel?.isVisible == true {
                    self?.closeEyeBreakOverlayOnMain()
                }
            }
        }
    }

    @MainActor
    private func showEyeBreakOverlayOnMain(remainingSeconds: Int) {
        closeEyeBreakOverlayOnMain()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let panel = EyeBreakOverlayPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.35)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.onEscape = { [weak self] in
            self?.updateSettings { $0.eyeBreak.skipBreak() }
            self?.closeEyeBreakOverlayOnMain()
        }

        let content = EyeBreakOverlayContentView(
            frame: CGRect(origin: .zero, size: screen.frame.size),
            remainingSeconds: remainingSeconds,
            onSnooze: { [weak self] in
                self?.updateSettings { $0.eyeBreak.snooze(minutes: 5) }
                self?.closeEyeBreakOverlayOnMain()
            },
            onSkip: { [weak self] in
                self?.updateSettings { $0.eyeBreak.skipBreak() }
                self?.closeEyeBreakOverlayOnMain()
            }
        )
        panel.contentView = content
        panel.makeKeyAndOrderFront(nil)
        eyeBreakPanel = panel
        eyeBreakContentView = content
    }

    @MainActor
    private func closeEyeBreakOverlayOnMain() {
        eyeBreakPanel?.orderOut(nil)
        eyeBreakPanel?.contentView = nil
        eyeBreakPanel?.close()
        eyeBreakPanel = nil
        eyeBreakContentView = nil
    }

    private func reconcileKeySoundTap(enabled: Bool) {
        lock.lock()
        let existing = tapToken
        lock.unlock()

        if enabled && existing == nil {
            let mask = GlobalEventTapHub.mask(for: [.keyDown, .keyUp])
            let token = GlobalEventTapHub.shared.register(owner: Self.ownerID, eventsOfInterest: mask, priority: 30) { [weak self] type, event in
                self?.handleKeyAcoustic(isDown: type == .keyDown)
                return Unmanaged.passUnretained(event)
            }
            lock.lock()
            tapToken = token
            lock.unlock()
        } else if !enabled, let existing {
            lock.lock()
            tapToken = nil
            lock.unlock()
            GlobalEventTapHub.shared.unregister(token: existing)
        }
    }

    private func handleKeyAcoustic(isDown: Bool) {
        let cfg = currentSettings()
        guard cfg.keySoundEnabled else { return }
        if cfg.muteInSecureInput && IsSecureEventInputEnabled() { return }
        let samples = MechanicalKeySoundDSP.synthesizeSwitchSamples(profile: cfg.keySoundProfile, isKeyDown: isDown, volume: cfg.keySoundVolume)
        playSamples(samples)
    }

    private func playSamples(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        lock.lock()
        if audioEngine == nil {
            let engine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            engine.attach(node)
            if let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) {
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
            try? engine.start()
            audioEngine = engine
            playerNode = node
        }
        let node = playerNode
        lock.unlock()

        guard let node, let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        if let ch = buf.floatChannelData?[0] {
            for i in 0..<samples.count { ch[i] = samples[i] }
        }
        node.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        if !node.isPlaying { node.play() }
    }
}
