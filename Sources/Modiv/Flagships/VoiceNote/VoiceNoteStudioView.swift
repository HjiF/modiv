import AppKit
import ModivBrokers
import ModivCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - VoiceNoteFlagshipModule (#25 MacWhisper + Superwhisper + Whisper.cpp Replacement)

@MainActor
public struct VoiceNoteFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.voiceNoteID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(VoiceNoteStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(VoiceNotePopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let count = VoiceNoteBroker.shared.records().count
        return "음성 · \(count)건"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        VoiceNoteBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        VoiceNoteBroker.shared.onPersistRecords = { json in
            try? vault.setKV(pluginID: pid, key: "voicenote_records_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "voicenote_records_json"), !json.isEmpty {
            VoiceNoteBroker.shared.importRecordsJSON(json)
        }
    }

    public func suspend() { VoiceNoteBroker.shared.stop() }
    public func teardown() { VoiceNoteBroker.shared.teardown() }
}

// MARK: - VoiceNoteStudioView

struct VoiceNoteStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var locale: VoiceLocaleOption = .korean
    @State private var isRecording: Bool = false
    @State private var liveText: String = ""
    @State private var audioLevel: Double = 0
    @State private var records: [VoiceTranscriptRecord] = VoiceNoteBroker.shared.records()
    @State private var selectedRecordID: UUID?
    @State private var segmentQuery: String = ""
    @State private var statusText: String = ""

    private var isKo: Bool { appState.lang == .ko }
    private var selectedRecord: VoiceTranscriptRecord? {
        records.first { $0.id == selectedRecordID } ?? records.first
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "waveform.and.mic",
                        tint: M.accent,
                        title: isKo ? "온디바이스 음성 엔진" : "On-Device Speech",
                        value: VoiceNoteBroker.shared.supportsOnDeviceRecognition(locale: locale) ? (isKo ? "오프라인 준비" : "Ready") : "Apple Speech",
                        subtitle: isKo ? "클라우드 전송 0 B · SRT/VTT" : "Zero cloud · SRT/VTT"
                    )
                    FlagshipKPITile(
                        icon: "doc.text.fill",
                        tint: M.ok,
                        title: isKo ? "전사 · 자막 기록" : "Transcripts",
                        value: "\(records.count)건",
                        subtitle: locale.titleKo
                    )
                }

                // 실시간 받아쓰기 + 오디오/비디오 파일 전사
                FlagshipSectionCard(
                    title: isKo ? "온디바이스 음성 받아쓰기 · 파일 전사 (MacWhisper 대체)" : "On-Device Dictation & File Transcription",
                    icon: "mic.fill",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            ForEach(VoiceLocaleOption.allCases) { opt in
                                let active = locale == opt
                                Button { locale = opt } label: {
                                    Text(opt.titleKo)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 28)
                                        .background(active ? M.primaryFill : M.over, in: M.shape(8))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 8) {
                            Action(
                                isRecording ? "stop.circle.fill" : "mic.circle.fill",
                                isRecording ? (isKo ? "받아쓰기 중지 및 저장" : "Stop & Save") : (isKo ? "실시간 받아쓰기 시작" : "Start Live Dictation"),
                                kind: isRecording ? .soft : .primary,
                                expand: true
                            ) {
                                if isRecording {
                                    isRecording = false
                                    audioLevel = 0
                                    if let saved = VoiceNoteBroker.shared.stopLiveDictation() {
                                        records = VoiceNoteBroker.shared.records()
                                        selectedRecordID = saved.id
                                        appState.showToast(isKo ? "전사 기록이 저장되었습니다" : "Saved transcript")
                                    }
                                } else {
                                    isRecording = true
                                    liveText = ""
                                    VoiceNoteBroker.shared.startLiveDictation(
                                        locale: locale,
                                        onPartial: { txt, lvl in
                                            DispatchQueue.main.async {
                                                liveText = txt
                                                audioLevel = lvl
                                            }
                                        },
                                        onError: { msg in
                                            DispatchQueue.main.async {
                                                isRecording = false
                                                statusText = msg
                                                appState.showToast(msg)
                                            }
                                        }
                                    )
                                }
                            }

                            Action("waveform.badge.plus", isKo ? "오디오 · 비디오 파일 전사..." : "Transcribe Audio/Video...", kind: .soft, expand: true) {
                                let panel = NSOpenPanel()
                                panel.allowedContentTypes = [.audio, .movie]
                                if panel.runModal() == .OK, let url = panel.url {
                                    statusText = isKo ? "온디바이스 파일 전사 중: \(url.lastPathComponent)" : "Transcribing \(url.lastPathComponent)..."
                                    VoiceNoteBroker.shared.transcribeAudioFile(url: url, locale: locale) { result in
                                        DispatchQueue.main.async {
                                            switch result {
                                            case .success(let rec):
                                                records = VoiceNoteBroker.shared.records()
                                                selectedRecordID = rec.id
                                                statusText = isKo ? "전사 완료: \(rec.segments.count)개 세그먼트" : "Transcribed \(rec.segments.count) segments"
                                                appState.showToast(statusText)
                                            case .failure(let err):
                                                statusText = err.localizedDescription
                                                appState.showToast(err.localizedDescription)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if isRecording || !liveText.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(M.over)
                                        Capsule().fill(M.primaryFill).frame(width: max(6, geo.size.width * audioLevel))
                                    }
                                }
                                .frame(height: 5)
                                Text(liveText.isEmpty ? (isKo ? "말씀하시면 실시간으로 텍스트가 표시됩니다..." : "Listening...") : liveText)
                                    .font(M.Fonts.body)
                                    .foregroundStyle(M.ink)
                                    .textSelection(.enabled)
                            }
                            .padding(10)
                            .background(M.over, in: M.shape(10))
                        }

                        if !statusText.isEmpty {
                            StatusPill(label: statusText, tone: .accent)
                        }
                    }
                }

                // 선택된 전사 기록: 타임스탬프 검색 + SRT/VTT/MD 내보내기
                if let rec = selectedRecord {
                    let filtered = SubtitleFormatter.searchSegments(in: rec, query: segmentQuery)
                    FlagshipSectionCard(
                        title: isKo ? "자막 내보내기 · 타임스탬프 검색 (\(rec.title))" : "Subtitle Export & Search",
                        icon: "captions.bubble.fill",
                        tint: FlagshipPalette.indigo
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                ForEach(SubtitleExportFormat.allCases) { fmt in
                                    Action("doc.on.clipboard", fmt.title, kind: .soft) {
                                        let out = SubtitleFormatter.export(rec, format: fmt)
                                        ClipboardProBroker.shared.copyPlainString(out)
                                        appState.showToast(isKo ? "\(fmt.title) 복사 완료" : "Copied \(fmt.title)")
                                    }
                                }
                                Spacer()
                                Action("square.and.arrow.down", isKo ? "SRT 저장" : "Save SRT", kind: .primary) {
                                    let panel = NSSavePanel()
                                    panel.nameFieldStringValue = "\(rec.title).srt"
                                    if panel.runModal() == .OK, let outURL = panel.url {
                                        let srt = SubtitleFormatter.export(rec, format: .srt)
                                        try? srt.write(to: outURL, atomically: true, encoding: .utf8)
                                        appState.showToast(isKo ? "SRT 자막 파일 저장 완료" : "Saved SRT")
                                    }
                                }
                            }

                            TextField(isKo ? "타임스탬프 세그먼트 검색..." : "Search segments...", text: $segmentQuery)
                                .textFieldStyle(.roundedBorder)

                            VStack(spacing: 5) {
                                ForEach(filtered.prefix(10)) { seg in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(SubtitleFormatter.formatShortMMSS(seg.startSeconds))
                                            .font(M.Fonts.mono(10.5))
                                            .foregroundStyle(M.accent)
                                        Text(seg.text)
                                            .font(M.Fonts.label)
                                            .foregroundStyle(M.ink)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(M.over, in: M.shape(8))
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            records = VoiceNoteBroker.shared.records()
            if selectedRecordID == nil { selectedRecordID = records.first?.id }
        }
        .onDisappear {
            if isRecording {
                isRecording = false
                VoiceNoteBroker.shared.stop()
            }
        }
    }
}

struct VoiceNotePopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("waveform.and.mic", 15).foregroundStyle(M.accent)
                Text(isKo ? "온디바이스 음성 · 자막" : "VoiceNote").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
                StatusPill(label: "오프라인", tone: .ok)
            }
            Text(isKo ? "Apple Speech 온디바이스 엔진으로 받아쓰기 및 SRT/VTT 자막을 생성합니다." : "100% on-device dictation & SRT/VTT subtitle export.")
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
        }
        .padding(14)
    }
}
