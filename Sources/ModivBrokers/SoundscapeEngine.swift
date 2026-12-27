import AVFoundation
import Foundation
import os

public enum SoundscapeLayerKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case brownNoise
    case pinkNoise
    case whiteNoise
    case rain
    case binaural

    public var id: String { rawValue }

    public var iconSymbol: String {
        switch self {
        case .brownNoise: return "water.waves"
        case .pinkNoise: return "waveform"
        case .whiteNoise: return "wind"
        case .rain: return "cloud.rain"
        case .binaural: return "brain.head.profile"
        }
    }

    public func title(isKo: Bool) -> String {
        switch self {
        case .brownNoise: return isKo ? "브라운 노이즈" : "Brown Noise"
        case .pinkNoise: return isKo ? "핑크 노이즈" : "Pink Noise"
        case .whiteNoise: return isKo ? "화이트 노이즈" : "White Noise"
        case .rain: return isKo ? "필터링 빗소리" : "Filtered Rain"
        case .binaural: return isKo ? "바이노럴 비트" : "Binaural Beats"
        }
    }
}

public enum BinauralMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case gamma40
    case alpha10

    public var id: String { rawValue }

    public var beatFrequencyHz: Double {
        switch self {
        case .gamma40: return 40.0
        case .alpha10: return 10.0
        }
    }

    public var carrierFrequencyHz: Double {
        switch self {
        case .gamma40: return 220.0
        case .alpha10: return 200.0
        }
    }

    public func label(isKo: Bool) -> String {
        switch self {
        case .gamma40: return isKo ? "40Hz 감마 (집중)" : "40Hz Gamma (Focus)"
        case .alpha10: return isKo ? "10Hz 알파 (이완)" : "10Hz Alpha (Calm)"
        }
    }
}

public struct SoundscapeMixConfig: Codable, Sendable, Equatable {
    public var masterVolume: Double
    public var brownGain: Double
    public var pinkGain: Double
    public var whiteGain: Double
    public var rainGain: Double
    public var binauralGain: Double
    public var binauralMode: BinauralMode

    public init(
        masterVolume: Double = 0.65,
        brownGain: Double = 0.55,
        pinkGain: Double = 0.20,
        whiteGain: Double = 0.0,
        rainGain: Double = 0.35,
        binauralGain: Double = 0.25,
        binauralMode: BinauralMode = .gamma40
    ) {
        self.masterVolume = masterVolume
        self.brownGain = brownGain
        self.pinkGain = pinkGain
        self.whiteGain = whiteGain
        self.rainGain = rainGain
        self.binauralGain = binauralGain
        self.binauralMode = binauralMode
    }

    public static let deepFocus = SoundscapeMixConfig(
        masterVolume: 0.65, brownGain: 0.60, pinkGain: 0.15, whiteGain: 0.0, rainGain: 0.25, binauralGain: 0.30, binauralMode: .gamma40
    )
    public static let rainyCafe = SoundscapeMixConfig(
        masterVolume: 0.68, brownGain: 0.25, pinkGain: 0.35, whiteGain: 0.05, rainGain: 0.72, binauralGain: 0.0, binauralMode: .alpha10
    )
    public static let calmAlpha = SoundscapeMixConfig(
        masterVolume: 0.60, brownGain: 0.35, pinkGain: 0.45, whiteGain: 0.0, rainGain: 0.20, binauralGain: 0.32, binauralMode: .alpha10
    )
    public static let pureBrown = SoundscapeMixConfig(
        masterVolume: 0.70, brownGain: 0.85, pinkGain: 0.0, whiteGain: 0.0, rainGain: 0.0, binauralGain: 0.0, binauralMode: .gamma40
    )
    public static let pureRain = SoundscapeMixConfig(
        masterVolume: 0.70, brownGain: 0.10, pinkGain: 0.0, whiteGain: 0.0, rainGain: 0.90, binauralGain: 0.0, binauralMode: .alpha10
    )

    public func gain(for layer: SoundscapeLayerKind) -> Double {
        switch layer {
        case .brownNoise: return brownGain
        case .pinkNoise: return pinkGain
        case .whiteNoise: return whiteGain
        case .rain: return rainGain
        case .binaural: return binauralGain
        }
    }

    public mutating func setGain(_ value: Double, for layer: SoundscapeLayerKind) {
        let clamped = min(1.0, max(0.0, value))
        switch layer {
        case .brownNoise: brownGain = clamped
        case .pinkNoise: pinkGain = clamped
        case .whiteNoise: whiteGain = clamped
        case .rain: rainGain = clamped
        case .binaural: binauralGain = clamped
        }
    }
}

public struct SoundscapePreset: Identifiable, Sendable, Equatable {
    public let id: String
    public let nameKo: String
    public let nameEn: String
    public let iconSymbol: String
    public let config: SoundscapeMixConfig

    public static let builtIn: [SoundscapePreset] = [
        SoundscapePreset(id: "deep_focus", nameKo: "딥 포커스 40Hz", nameEn: "Deep Focus 40Hz", iconSymbol: "bolt.circle", config: .deepFocus),
        SoundscapePreset(id: "rainy_cafe", nameKo: "빗소리 스튜디오", nameEn: "Rain Studio", iconSymbol: "cloud.rain", config: .rainyCafe),
        SoundscapePreset(id: "calm_alpha", nameKo: "알파 10Hz 이완", nameEn: "Alpha 10Hz Calm", iconSymbol: "waveform.path.ecg", config: .calmAlpha),
        SoundscapePreset(id: "pure_brown", nameKo: "브라운 딥 베드", nameEn: "Pure Brown", iconSymbol: "water.waves", config: .pureBrown),
        SoundscapePreset(id: "pure_rain", nameKo: "창밖 빗방울", nameEn: "Pure Rain", iconSymbol: "drop.fill", config: .pureRain)
    ]
}

/// Lock-free real-time DSP synthesizer kernel (0 MB external assets, 0 allocations on audio thread).
private struct DSPKernel {
    // Fast xorshift64* PRNG states for stereo decorrelated channels
    var rngL: UInt64 = 0x9E3779B97F4A7C15
    var rngR: UInt64 = 0xBF58476D1CE4E5B9

    // Brown noise integrators
    var brownL: Double = 0
    var brownR: Double = 0

    // Paul Kellet 7-pole pink noise states (L/R)
    var pL0: Double = 0, pL1: Double = 0, pL2: Double = 0, pL3: Double = 0, pL4: Double = 0, pL5: Double = 0, pL6: Double = 0
    var pR0: Double = 0, pR1: Double = 0, pR2: Double = 0, pR3: Double = 0, pR4: Double = 0, pR5: Double = 0, pR6: Double = 0

    // Soft white noise LPF states
    var whiteLPFL: Double = 0
    var whiteLPFR: Double = 0

    // Rain bandpass & stochastic droplet states
    var rainLowL: Double = 0, rainHighL: Double = 0
    var rainLowR: Double = 0, rainHighR: Double = 0
    var dropEnvL: Double = 0, dropPhaseL: Double = 0, dropFreqL: Double = 1400
    var dropEnvR: Double = 0, dropPhaseR: Double = 0, dropFreqR: Double = 1750

    // Binaural beat oscillators
    var binPhaseL: Double = 0
    var binPhaseR: Double = 0

    // Smooth fade envelope (0.0 -> 1.0)
    var envelope: Double = 0
    var targetEnvelope: Double = 0
    var envelopeStepPerSample: Double = 0.00002

    @inline(__always)
    static func nextUniform(_ state: inout UInt64) -> Double {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        let prod = state &* 0x2545F4914F6CDD1D
        // Map to [-1.0, 1.0]
        return (Double(prod >> 11) * (1.0 / Double(1 << 53))) * 2.0 - 1.0
    }

    @inline(__always)
    mutating func nextSample(config: SoundscapeMixConfig, sampleRate: Double) -> (Float, Float) {
        // Advance smooth linear fade envelope
        if envelope < targetEnvelope {
            envelope = min(targetEnvelope, envelope + envelopeStepPerSample)
        } else if envelope > targetEnvelope {
            envelope = max(targetEnvelope, envelope - envelopeStepPerSample)
        }

        let wL = Self.nextUniform(&rngL)
        let wR = Self.nextUniform(&rngR)

        var outL = 0.0
        var outR = 0.0

        // 1. Brown noise (leaky integrator)
        brownL = (brownL + 0.022 * wL) / 1.022
        brownR = (brownR + 0.022 * wR) / 1.022
        if config.brownGain > 0.0001 {
            outL += tanh(brownL * 3.2) * 0.42 * config.brownGain
            outR += tanh(brownR * 3.2) * 0.42 * config.brownGain
        }

        // 2. Pink noise (Paul Kellet accurate -3dB/oct filter)
        if config.pinkGain > 0.0001 {
            pL0 = 0.99886 * pL0 + wL * 0.0555179
            pL1 = 0.99332 * pL1 + wL * 0.0750759
            pL2 = 0.96900 * pL2 + wL * 0.1538520
            pL3 = 0.86650 * pL3 + wL * 0.3104856
            pL4 = 0.55000 * pL4 + wL * 0.5329522
            pL5 = -0.7616 * pL5 - wL * 0.0168980
            let pinkL = (pL0 + pL1 + pL2 + pL3 + pL4 + pL5 + pL6 + wL * 0.5362) * 0.055
            pL6 = wL * 0.115926

            pR0 = 0.99886 * pR0 + wR * 0.0555179
            pR1 = 0.99332 * pR1 + wR * 0.0750759
            pR2 = 0.96900 * pR2 + wR * 0.1538520
            pR3 = 0.86650 * pR3 + wR * 0.3104856
            pR4 = 0.55000 * pR4 + wR * 0.5329522
            pR5 = -0.7616 * pR5 - wR * 0.0168980
            let pinkR = (pR0 + pR1 + pR2 + pR3 + pR4 + pR5 + pR6 + wR * 0.5362) * 0.055
            pR6 = wR * 0.115926

            outL += pinkL * config.pinkGain
            outR += pinkR * config.pinkGain
        }

        // 3. Soft White Noise (gentle high-frequency smoothing to avoid ear fatigue)
        if config.whiteGain > 0.0001 {
            whiteLPFL += 0.35 * (wL - whiteLPFL)
            whiteLPFR += 0.35 * (wR - whiteLPFR)
            outL += whiteLPFL * 0.22 * config.whiteGain
            outR += whiteLPFR * 0.22 * config.whiteGain
        }

        // 4. Filtered Rain (bandpass ambient bed + stochastic stereo raindrop pings)
        if config.rainGain > 0.0001 {
            rainLowL += 0.14 * (wL - rainLowL)
            rainHighL += 0.025 * (rainLowL - rainHighL)
            let bedL = (rainLowL - rainHighL) * 0.65

            rainLowR += 0.14 * (wR - rainLowR)
            rainHighR += 0.025 * (rainLowR - rainHighR)
            let bedR = (rainLowR - rainHighR) * 0.65

            // Occasional raindrop impulse
            let trigL = Self.nextUniform(&rngL)
            if trigL > 0.99935 && dropEnvL < 0.05 {
                dropEnvL = 0.28 + 0.25 * abs(wL)
                dropFreqL = 1100.0 + 1300.0 * abs(wR)
            }
            let trigR = Self.nextUniform(&rngR)
            if trigR > 0.99935 && dropEnvR < 0.05 {
                dropEnvR = 0.28 + 0.25 * abs(wR)
                dropFreqR = 1050.0 + 1450.0 * abs(wL)
            }

            let twoPiOverSR = (2.0 * Double.pi) / max(8000.0, sampleRate)
            dropPhaseL += dropFreqL * twoPiOverSR
            if dropPhaseL > 2.0 * Double.pi { dropPhaseL -= 2.0 * Double.pi }
            dropPhaseR += dropFreqR * twoPiOverSR
            if dropPhaseR > 2.0 * Double.pi { dropPhaseR -= 2.0 * Double.pi }

            let dropSampleL = sin(dropPhaseL) * dropEnvL
            let dropSampleR = sin(dropPhaseR) * dropEnvR
            dropEnvL *= 0.9965
            dropEnvR *= 0.9965

            outL += (bedL + dropSampleL * 0.35) * config.rainGain
            outR += (bedR + dropSampleR * 0.35) * config.rainGain
        }

        // 5. Binaural Beats (carrier on L, carrier + beatHz on R)
        if config.binauralGain > 0.0001 {
            let sr = max(8000.0, sampleRate)
            let carrier = config.binauralMode.carrierFrequencyHz
            let beat = config.binauralMode.beatFrequencyHz
            let incL = (2.0 * Double.pi * carrier) / sr
            let incR = (2.0 * Double.pi * (carrier + beat)) / sr

            binPhaseL += incL
            if binPhaseL >= 2.0 * Double.pi { binPhaseL -= 2.0 * Double.pi }
            binPhaseR += incR
            if binPhaseR >= 2.0 * Double.pi { binPhaseR -= 2.0 * Double.pi }

            outL += sin(binPhaseL) * 0.18 * config.binauralGain
            outR += sin(binPhaseR) * 0.18 * config.binauralGain
        }

        let gain = config.masterVolume * envelope
        let finalL = Float(tanh(outL * gain))
        let finalR = Float(tanh(outR * gain))
        return (finalL, finalR)
    }
}

/// 100% On-Device Real-Time DSP Soundscape Synthesizer (0 MB external audio, 0 network).
/// Uses AVAudioEngine + AVAudioSourceNode with smooth click-free fade-in/fade-out envelopes.
public final class SoundscapeEngine: @unchecked Sendable {
    public static let shared = SoundscapeEngine()

    private var stateLock = os_unfair_lock()
    private var config = SoundscapeMixConfig.deepFocus
    private var kernel = DSPKernel()
    private var sampleRate: Double = 44100.0
    private var playing: Bool = false

    private let engineLock = NSLock()
    private var audioEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var fadeOutStopWork: DispatchWorkItem?

    public init() {}

    deinit {
        teardown()
    }

    public var currentConfig: SoundscapeMixConfig {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return config
    }

    public var isPlaying: Bool {
        os_unfair_lock_lock(&stateLock)
        defer { os_unfair_lock_unlock(&stateLock) }
        return playing
    }

    public func updateConfig(_ next: SoundscapeMixConfig) {
        os_unfair_lock_lock(&stateLock)
        config = next
        os_unfair_lock_unlock(&stateLock)
    }

    public func setLayerGain(_ gain: Double, for layer: SoundscapeLayerKind) {
        os_unfair_lock_lock(&stateLock)
        config.setGain(gain, for: layer)
        os_unfair_lock_unlock(&stateLock)
    }

    public func setMasterVolume(_ volume: Double) {
        os_unfair_lock_lock(&stateLock)
        config.masterVolume = min(1.0, max(0.0, volume))
        os_unfair_lock_unlock(&stateLock)
    }

    public func setBinauralMode(_ mode: BinauralMode) {
        os_unfair_lock_lock(&stateLock)
        config.binauralMode = mode
        os_unfair_lock_unlock(&stateLock)
    }

    /// Starts real-time on-device DSP synthesis with smooth fade-in.
    @discardableResult
    public func start(fadeInSeconds: Double = 1.0) -> Bool {
        engineLock.lock()
        defer { engineLock.unlock() }

        fadeOutStopWork?.cancel()
        fadeOutStopWork = nil

        if audioEngine == nil {
            let engine = AVAudioEngine()
            let outputFormat = engine.outputNode.outputFormat(forBus: 0)
            let sr = outputFormat.sampleRate > 8000 ? outputFormat.sampleRate : 44100.0
            let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)
                ?? AVAudioFormat(standardFormatWithSampleRate: 44100.0, channels: 2)!

            os_unfair_lock_lock(&stateLock)
            sampleRate = renderFormat.sampleRate
            os_unfair_lock_unlock(&stateLock)

            let node = AVAudioSourceNode(format: renderFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
                guard let self else { return noErr }
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let ptrL = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let ptrR = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }

                os_unfair_lock_lock(&self.stateLock)
                let cfg = self.config
                let srLocal = self.sampleRate
                for i in 0..<Int(frameCount) {
                    let (l, r) = self.kernel.nextSample(config: cfg, sampleRate: srLocal)
                    ptrL[i] = l
                    ptrR[i] = r
                }
                os_unfair_lock_unlock(&self.stateLock)
                return noErr
            }

            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: renderFormat)
            self.audioEngine = engine
            self.sourceNode = node
        }

        os_unfair_lock_lock(&stateLock)
        let rampSamples = max(1.0, fadeInSeconds * sampleRate)
        kernel.targetEnvelope = 1.0
        kernel.envelopeStepPerSample = 1.0 / rampSamples
        playing = true
        os_unfair_lock_unlock(&stateLock)

        guard let engine = audioEngine else { return false }
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                os_unfair_lock_lock(&stateLock)
                playing = false
                kernel.targetEnvelope = 0.0
                kernel.envelope = 0.0
                os_unfair_lock_unlock(&stateLock)
                return false
            }
        }
        return true
    }

    /// Smoothly fades out and stops the audio engine to release hardware/CPU resources.
    public func stop(fadeOutSeconds: Double = 0.8) {
        engineLock.lock()
        defer { engineLock.unlock() }

        fadeOutStopWork?.cancel()
        os_unfair_lock_lock(&stateLock)
        let wasPlaying = playing
        let rampSamples = max(1.0, fadeOutSeconds * sampleRate)
        kernel.targetEnvelope = 0.0
        kernel.envelopeStepPerSample = 1.0 / rampSamples
        playing = false
        os_unfair_lock_unlock(&stateLock)

        guard wasPlaying, audioEngine?.isRunning == true else {
            audioEngine?.stop()
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.engineLock.lock()
            defer { self.engineLock.unlock() }
            os_unfair_lock_lock(&self.stateLock)
            let stillStopped = !self.playing
            os_unfair_lock_unlock(&self.stateLock)
            if stillStopped {
                self.audioEngine?.stop()
            }
        }
        fadeOutStopWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + max(0.05, fadeOutSeconds + 0.08), execute: work)
    }

    public func fadeInForFocus() {
        _ = start(fadeInSeconds: 1.4)
    }

    public func fadeOutForMeeting() {
        stop(fadeOutSeconds: 1.0)
    }

    /// Immediate hardware teardown (used on plugin suspend / 0-Byte purge).
    public func teardown() {
        engineLock.lock()
        defer { engineLock.unlock() }
        fadeOutStopWork?.cancel()
        fadeOutStopWork = nil
        os_unfair_lock_lock(&stateLock)
        playing = false
        kernel.envelope = 0.0
        kernel.targetEnvelope = 0.0
        os_unfair_lock_unlock(&stateLock)
        if let engine = audioEngine {
            engine.stop()
            if let node = sourceNode {
                engine.detach(node)
            }
        }
        sourceNode = nil
        audioEngine = nil
    }

    /// Deterministic offline DSP render using the exact same real-time kernel (for waveform visualization & unit tests).
    public func renderTestBuffer(
        config overrideConfig: SoundscapeMixConfig? = nil,
        frameCount: Int,
        sampleRate sr: Double = 44100.0,
        startEnvelope: Double = 1.0,
        targetEnvelope: Double = 1.0,
        fadeSeconds: Double = 0.1
    ) -> (left: [Float], right: [Float]) {
        let count = max(1, frameCount)
        let cfg = overrideConfig ?? currentConfig
        var localKernel = DSPKernel()
        localKernel.envelope = min(1.0, max(0.0, startEnvelope))
        localKernel.targetEnvelope = min(1.0, max(0.0, targetEnvelope))
        localKernel.envelopeStepPerSample = 1.0 / max(1.0, fadeSeconds * sr)

        var left = [Float](repeating: 0, count: count)
        var right = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let (l, r) = localKernel.nextSample(config: cfg, sampleRate: sr)
            left[i] = l
            right[i] = r
        }
        return (left, right)
    }
}
