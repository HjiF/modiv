import AVFoundation
import Foundation
import Speech

// MARK: - VoiceNote Models (#25 MacWhisper + Superwhisper + Whisper.cpp Replacement)

public enum VoiceLocaleOption: String, Codable, CaseIterable, Sendable, Identifiable {
    case korean = "ko-KR"
    case englishUS = "en-US"
    case japanese = "ja-JP"

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .korean: return "한국어 (ko-KR)"
        case .englishUS: return "English (en-US)"
        case .japanese: return "日本語 (ja-JP)"
        }
    }
}

public struct TranscriptSegment: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let startSeconds: Double
    public let endSeconds: Double
    public let text: String
    public let confidence: Double

    public init(id: UUID = UUID(), startSeconds: Double, endSeconds: Double, text: String, confidence: Double = 0.95) {
        self.id = id
        self.startSeconds = max(0, startSeconds)
        self.endSeconds = max(startSeconds, endSeconds)
        self.text = text
        self.confidence = confidence
    }
}

public struct VoiceTranscriptRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var title: String
    public let localeID: String
    public let sourceKind: String
    public let createdAt: Date
    public let durationSeconds: Double
    public let segments: [TranscriptSegment]
    public let fullText: String

    public init(
        id: UUID = UUID(),
        title: String,
        localeID: String,
        sourceKind: String,
        createdAt: Date = Date(),
        durationSeconds: Double,
        segments: [TranscriptSegment],
        fullText: String
    ) {
        self.id = id
        self.title = title
        self.localeID = localeID
        self.sourceKind = sourceKind
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.segments = segments
        self.fullText = fullText
    }
}

public enum SubtitleExportFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case srt
    case vtt
    case markdown
    case plainText

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .srt: return "SRT 자막"
        case .vtt: return "WebVTT"
        case .markdown: return "Markdown 노트"
        case .plainText: return "일반 텍스트"
        }
    }
    public var fileExtension: String {
        switch self {
        case .srt: return "srt"
        case .vtt: return "vtt"
        case .markdown: return "md"
        case .plainText: return "txt"
        }
    }
}

// MARK: - Pure Testable SRT / WebVTT / Markdown Subtitle Formatter

public enum SubtitleFormatter {
    public static func formatSRTTimestamp(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let totalMs = Int((clamped * 1000.0).rounded())
        let ms = totalMs % 1000
        let totalSec = totalMs / 1000
        let sec = totalSec % 60
        let min = (totalSec / 60) % 60
        let hour = totalSec / 3600
        return String(format: "%02d:%02d:%02d,%03d", hour, min, sec, ms)
    }

    public static func formatVTTTimestamp(_ seconds: Double) -> String {
        formatSRTTimestamp(seconds).replacingOccurrences(of: ",", with: ".")
    }

    public static func formatShortMMSS(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    public static func export(_ record: VoiceTranscriptRecord, format: SubtitleExportFormat) -> String {
        switch format {
        case .srt:
            if record.segments.isEmpty {
                return "1\n00:00:00,000 --> \(formatSRTTimestamp(max(1.0, record.durationSeconds)))\n\(record.fullText)\n"
            }
            return record.segments.enumerated().map { idx, seg in
                "\(idx + 1)\n\(formatSRTTimestamp(seg.startSeconds)) --> \(formatSRTTimestamp(seg.endSeconds))\n\(seg.text)"
            }.joined(separator: "\n\n") + "\n"

        case .vtt:
            let body: String
            if record.segments.isEmpty {
                body = "00:00:00.000 --> \(formatVTTTimestamp(max(1.0, record.durationSeconds)))\n\(record.fullText)"
            } else {
                body = record.segments.map { seg in
                    "\(formatVTTTimestamp(seg.startSeconds)) --> \(formatVTTTimestamp(seg.endSeconds))\n\(seg.text)"
                }.joined(separator: "\n\n")
            }
            return "WEBVTT\n\n\(body)\n"

        case .markdown:
            var lines: [String] = ["# \(record.title)", ""]
            if record.segments.isEmpty {
                lines.append(record.fullText)
            } else {
                for seg in record.segments {
                    lines.append("- **[\(formatShortMMSS(seg.startSeconds))]** \(seg.text)")
                }
            }
            return lines.joined(separator: "\n") + "\n"

        case .plainText:
            return record.fullText
        }
    }

    public static func searchSegments(in record: VoiceTranscriptRecord, query: String) -> [TranscriptSegment] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return record.segments }
        return record.segments.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }
}

// MARK: - VoiceNoteBroker (100% On-Device Apple Speech + AVAudioEngine)

public final class VoiceNoteBroker: @unchecked Sendable {
    public static let shared = VoiceNoteBroker()

    private let lock = NSLock()
    private var history: [VoiceTranscriptRecord] = []
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var liveStartDate: Date?
    private var liveLocaleID: String = VoiceLocaleOption.korean.rawValue
    private var liveAccumulatedText: String = ""
    private var liveSegments: [TranscriptSegment] = []

    public var onPersistRecords: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        teardown()
    }

    public func records() -> [VoiceTranscriptRecord] {
        lock.lock()
        defer { lock.unlock() }
        return history
    }

    public func addRecord(_ record: VoiceTranscriptRecord) {
        lock.lock()
        history.insert(record, at: 0)
        if history.count > 50 { history = Array(history.prefix(50)) }
        let snapshot = history
        let cb = onPersistRecords
        lock.unlock()
        persist(snapshot, via: cb)
    }

    public func deleteRecord(id: UUID) {
        lock.lock()
        history.removeAll { $0.id == id }
        let snapshot = history
        let cb = onPersistRecords
        lock.unlock()
        persist(snapshot, via: cb)
    }

    public func importRecordsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([VoiceTranscriptRecord].self, from: data) else { return }
        lock.lock()
        history = decoded
        lock.unlock()
    }

    public func exportRecordsJSON() -> String {
        guard let data = try? JSONEncoder().encode(records()), let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    public func supportsOnDeviceRecognition(locale: VoiceLocaleOption) -> Bool {
        SFSpeechRecognizer(locale: Locale(identifier: locale.rawValue))?.supportsOnDeviceRecognition ?? false
    }

    public func startLiveDictation(
        locale: VoiceLocaleOption,
        onPartial: @escaping @Sendable (String, Double) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) {
        stopLiveDictationInternal()
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            guard let self else { return }
            guard auth == .authorized else {
                onError("음성 인식 권한이 필요합니다 (시스템 설정 > 개인정보 보호 > 음성 인식)")
                return
            }
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale.rawValue)), recognizer.isAvailable else {
                onError("선택한 언어의 온디바이스 음성 인식기를 사용할 수 없습니다")
                return
            }

            let engine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }

            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
                var rms: Double = 0
                if let ch = buffer.floatChannelData?[0] {
                    let frames = Int(buffer.frameLength)
                    var sum: Float = 0
                    for i in 0..<frames { sum += ch[i] * ch[i] }
                    rms = min(1.0, Double(sqrt(sum / max(1, Float(frames)))) * 6.0)
                }
                self.lock.lock()
                let curText = self.liveAccumulatedText
                self.lock.unlock()
                onPartial(curText, rms)
            }

            engine.prepare()
            do {
                try engine.start()
            } catch {
                onError("마이크 엔진 시작 실패: \(error.localizedDescription)")
                return
            }

            let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    let segs = result.bestTranscription.segments.map {
                        TranscriptSegment(startSeconds: $0.timestamp, endSeconds: $0.timestamp + max(0.2, $0.duration), text: $0.substring, confidence: Double($0.confidence))
                    }
                    self.lock.lock()
                    self.liveAccumulatedText = text
                    self.liveSegments = segs
                    self.lock.unlock()
                    onPartial(text, 0.25)
                }
                if let error {
                    onError(error.localizedDescription)
                }
            }

            self.lock.lock()
            self.audioEngine = engine
            self.recognitionRequest = request
            self.recognitionTask = task
            self.liveStartDate = Date()
            self.liveLocaleID = locale.rawValue
            self.liveAccumulatedText = ""
            self.liveSegments = []
            self.lock.unlock()
        }
    }

    @discardableResult
    public func stopLiveDictation() -> VoiceTranscriptRecord? {
        lock.lock()
        let text = liveAccumulatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let segs = liveSegments
        let started = liveStartDate ?? Date()
        let loc = liveLocaleID
        lock.unlock()

        stopLiveDictationInternal()
        guard !text.isEmpty else { return nil }
        let dur = max(1.0, Date().timeIntervalSince(started))
        let rec = VoiceTranscriptRecord(
            title: "실시간 받아쓰기 \(SubtitleFormatter.formatShortMMSS(dur))",
            localeID: loc,
            sourceKind: "live",
            durationSeconds: dur,
            segments: segs,
            fullText: text
        )
        addRecord(rec)
        return rec
    }

    public func transcribeAudioFile(
        url: URL,
        locale: VoiceLocaleOption,
        completion: @escaping @Sendable (Result<VoiceTranscriptRecord, Error>) -> Void
    ) {
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            guard let self else { return }
            guard auth == .authorized,
                  let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale.rawValue)),
                  recognizer.isAvailable else {
                completion(.failure(NSError(domain: "ModivVoiceNote", code: 1, userInfo: [NSLocalizedDescriptionKey: "음성 인식 권한 또는 온디바이스 모델 확인 필요"])))
                return
            }
            let req = SFSpeechURLRecognitionRequest(url: url)
            req.shouldReportPartialResults = false
            if recognizer.supportsOnDeviceRecognition {
                req.requiresOnDeviceRecognition = true
            }
            recognizer.recognitionTask(with: req) { [weak self] result, error in
                if let error {
                    completion(.failure(error))
                    return
                }
                guard let result, result.isFinal else { return }
                let segs = result.bestTranscription.segments.map {
                    TranscriptSegment(startSeconds: $0.timestamp, endSeconds: $0.timestamp + max(0.2, $0.duration), text: $0.substring, confidence: Double($0.confidence))
                }
                let dur = segs.last?.endSeconds ?? 1.0
                let rec = VoiceTranscriptRecord(
                    title: url.deletingPathExtension().lastPathComponent,
                    localeID: locale.rawValue,
                    sourceKind: "file",
                    durationSeconds: dur,
                    segments: segs,
                    fullText: result.bestTranscription.formattedString
                )
                self?.addRecord(rec)
                completion(.success(rec))
            }
        }
    }

    public func stop() {
        stopLiveDictationInternal()
    }

    public func teardown() {
        stopLiveDictationInternal()
        lock.lock()
        history.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(18 * 1024 + records().count * 512)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "voicenote.status":
            return [
                "ok": true,
                "records_count": records().count,
                "on_device_ko": supportsOnDeviceRecognition(locale: .korean),
                "on_device_en": supportsOnDeviceRecognition(locale: .englishUS)
            ]
        default:
            return ["ok": false, "error": "unknown_voicenote_command", "command": command]
        }
    }

    private func stopLiveDictationInternal() {
        lock.lock()
        let engine = audioEngine
        let req = recognitionRequest
        let task = recognitionTask
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        lock.unlock()

        engine?.inputNode.removeTap(onBus: 0)
        if engine?.isRunning == true {
            engine?.stop()
        }
        req?.endAudio()
        task?.cancel()
    }

    private func persist(_ snapshot: [VoiceTranscriptRecord], via cb: (@Sendable (String) -> Void)?) {
        guard let cb, let data = try? JSONEncoder().encode(snapshot), let json = String(data: data, encoding: .utf8) else { return }
        cb(json)
    }
}
