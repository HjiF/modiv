import AppKit
import ModivBrokers
import ModivCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - MediaArchiveFlagshipModule (#23 Permute + Keka + Supercharge Replacement)

@MainActor
public struct MediaArchiveFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.mediaConvID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(MediaArchiveStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(MediaArchivePopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String { "변환 · 아카이브" }
    public func estimatedMemoryBytes() -> UInt64 { MediaArchiveBroker.shared.estimatedMemoryBytes() }
    public func activate(host: PluginHost) {}
    public func suspend() {}
    public func teardown() {}
}

private enum MediaArchiveTab: String, CaseIterable, Identifiable {
    case media
    case archive
    case tweaks

    var id: String { rawValue }
    func title(isKo: Bool) -> String {
        switch self {
        case .media: return isKo ? "미디어 변환" : "Media Convert"
        case .archive: return isKo ? "클린 아카이브" : "Clean Archive"
        case .tweaks: return isKo ? "Mac 슈퍼차지" : "Mac Supercharge"
        }
    }
}

struct MediaArchiveStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: MediaArchiveTab = .media
    @State private var targetFormat: MediaImageFormat = .jpeg
    @State private var quality: Double = 0.85
    @State private var stripExif: Bool = true
    @State private var videoPreset: VideoTranscodePreset = .hd720
    @State private var archiveFormat: CleanArchiveFormat = .zipClean
    @State private var inspectedZipURL: URL?
    @State private var inspectedEntries: [String] = []
    @State private var tweaks: MacSuperchargeState = MediaArchiveBroker.shared.readCurrentTweaks()
    @State private var statusMessage: String = ""

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ForEach(MediaArchiveTab.allCases) { item in
                    let active = tab == item
                    Button { tab = item } label: {
                        Text(item.title(isKo: isKo))
                            .font(M.Fonts.label)
                            .fontWeight(.semibold)
                            .foregroundStyle(active ? .white : M.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(active ? M.primaryFill : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            if !statusMessage.isEmpty {
                StatusPill(label: statusMessage, icon: "checkmark.circle.fill", tone: .ok)
            }

            ScrollView(.vertical, showsIndicators: false) {
                switch tab {
                case .media:
                    mediaSection
                case .archive:
                    archiveSection
                case .tweaks:
                    tweaksSection
                }
            }
        }
        .onAppear { tweaks = MediaArchiveBroker.shared.readCurrentTweaks() }
    }

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "이미지 고속 포맷 변환 · EXIF GPS 제거 (Permute 대체)" : "Fast Image Converter",
                icon: "photo.stack",
                tint: M.accent
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(MediaImageFormat.allCases) { fmt in
                            let active = targetFormat == fmt
                            Button { targetFormat = fmt } label: {
                                Text(fmt.fileExtension.uppercased())
                                    .font(M.Fonts.mono(11.5))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(active ? .white : M.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                                    .background(active ? M.primaryFill : M.over, in: M.shape(9))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Text(isKo ? "압축 품질" : "Quality").font(M.Fonts.label).foregroundStyle(M.ink)
                        Slider(value: $quality, in: 0.3...1.0, step: 0.05).tint(M.accent)
                        Text("\(Int((quality * 100).rounded()))%").font(M.Fonts.metric).foregroundStyle(M.accent)
                    }
                    FlagshipToggleRow(
                        icon: "location.slash.fill",
                        title: isKo ? "EXIF · GPS 위치 정보 자동 제거" : "Strip EXIF & GPS Metadata",
                        subtitle: isKo ? "공유 전 촬영 위치·카메라 메타데이터 삭제" : "Privacy-safe image export",
                        isOn: $stripExif
                    )
                    Action("arrow.2.squarepath", isKo ? "이미지 선택 후 즉시 변환" : "Choose Image & Convert", kind: .primary, expand: true) {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.image]
                        if panel.runModal() == .OK, let url = panel.url {
                            let out = url.deletingLastPathComponent().appendingPathComponent("\(url.deletingPathExtension().lastPathComponent)_conv.\(targetFormat.fileExtension)")
                            if let res = MediaArchiveBroker.shared.convertImage(inputURL: url, outputURL: out, format: targetFormat, quality: quality, stripMetadata: stripExif) {
                                statusMessage = isKo ? "변환 완료: \(res.width)x\(res.height) · \(M.formatBytes(res.outputBytes))" : "Converted \(res.width)x\(res.height)"
                                appState.showToast(statusMessage)
                            }
                        }
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "비디오 MP4 트랜스코딩 · M4A 오디오 추출 (AVFoundation)" : "Video MP4 & M4A Audio Export",
                icon: "film.stack",
                tint: FlagshipPalette.indigo
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(VideoTranscodePreset.allCases) { p in
                            let active = videoPreset == p
                            Button { videoPreset = p } label: {
                                Text(p.titleKo)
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
                        Action("video.badge.checkmark", isKo ? "비디오 -> MP4 변환" : "Transcode MP4", kind: .primary, expand: true) {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [.movie]
                            if panel.runModal() == .OK, let url = panel.url {
                                let out = url.deletingLastPathComponent().appendingPathComponent("\(url.deletingPathExtension().lastPathComponent)_modiv.mp4")
                                statusMessage = isKo ? "MP4 변환 진행 중..." : "Transcoding MP4..."
                                MediaArchiveBroker.shared.transcodeVideoMP4(inputURL: url, outputURL: out, preset: videoPreset) { ok, bytes in
                                    DispatchQueue.main.async {
                                        statusMessage = ok ? (isKo ? "MP4 변환 완료 (\(M.formatBytes(bytes)))" : "MP4 done") : (isKo ? "변환 실패" : "Failed")
                                        appState.showToast(statusMessage)
                                    }
                                }
                            }
                        }
                        Action("waveform", isKo ? "비디오 -> M4A 오디오 추출" : "Extract M4A Audio", kind: .soft, expand: true) {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [.movie, .audio]
                            if panel.runModal() == .OK, let url = panel.url {
                                let out = url.deletingLastPathComponent().appendingPathComponent("\(url.deletingPathExtension().lastPathComponent).m4a")
                                statusMessage = isKo ? "M4A 오디오 추출 중..." : "Extracting M4A..."
                                MediaArchiveBroker.shared.extractAudioM4A(inputURL: url, outputURL: out) { ok, bytes in
                                    DispatchQueue.main.async {
                                        statusMessage = ok ? (isKo ? "M4A 추출 완료 (\(M.formatBytes(bytes)))" : "M4A done") : (isKo ? "추출 실패" : "Failed")
                                        appState.showToast(statusMessage)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var archiveSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "클린 아카이브 생성 (Keka / BetterZip 대체)" : "Clean Archive Creator",
                icon: "archivebox.fill",
                tint: FlagshipPalette.cyan
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(CleanArchiveFormat.allCases) { fmt in
                            let active = archiveFormat == fmt
                            Button { archiveFormat = fmt } label: {
                                Text(fmt.titleKo)
                                    .font(M.Fonts.label)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(active ? .white : M.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(active ? M.primaryFill : M.over, in: M.shape(10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Action("doc.zipper", isKo ? "폴더 선택 -> 클린 압축 생성" : "Choose Folder & Archive", kind: .primary, expand: true) {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let dir = panel.url {
                            let out = dir.deletingLastPathComponent().appendingPathComponent("\(dir.lastPathComponent).\(archiveFormat.fileExtension)")
                            if MediaArchiveBroker.shared.createCleanArchive(sourceDir: dir, outputURL: out, format: archiveFormat) {
                                statusMessage = isKo ? "클린 압축 완료: \(out.lastPathComponent)" : "Created \(out.lastPathComponent)"
                                appState.showToast(statusMessage)
                            }
                        }
                    }
                }
            }

            FlagshipSectionCard(
                title: isKo ? "ZIP 내부 미리보기 · Zip-Slip 안전 해제" : "ZIP Inspector & Safe Extract",
                icon: "shield.lefthalf.filled",
                tint: M.ok
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Action("doc.text.magnifyingglass", isKo ? "ZIP 파일 내용 미리보기..." : "Inspect ZIP...", kind: .soft) {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [.zip]
                            if panel.runModal() == .OK, let url = panel.url {
                                inspectedZipURL = url
                                inspectedEntries = MediaArchiveBroker.shared.listZipEntries(archiveURL: url)
                            }
                        }
                        if let zipURL = inspectedZipURL {
                            let unsafe = MediaArchiveBroker.containsUnsafeArchivePath(inspectedEntries)
                            StatusPill(
                                label: unsafe ? (isKo ? "경로 탈출 위험 차단됨" : "Unsafe Path Blocked") : (isKo ? "Zip-Slip 안전 (\(inspectedEntries.count)건)" : "Safe (\(inspectedEntries.count))"),
                                tone: unsafe ? .danger : .ok
                            )
                            Spacer()
                            Action("arrow.down.doc.fill", isKo ? "안전 압축 해제" : "Safe Extract", kind: .primary) {
                                let dest = zipURL.deletingPathExtension()
                                let ok = MediaArchiveBroker.shared.safeExtractZip(archiveURL: zipURL, destinationDir: dest)
                                statusMessage = ok ? (isKo ? "안전 해제 완료: \(dest.lastPathComponent)" : "Extracted safely") : (isKo ? "위험 경로 감지되어 해제 차단" : "Blocked unsafe archive")
                                appState.showToast(statusMessage)
                            }
                        }
                    }

                    if !inspectedEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(inspectedEntries.prefix(12), id: \.self) { entry in
                                Text(entry)
                                    .font(M.Fonts.mono(10.5))
                                    .foregroundStyle(M.ink)
                                    .lineLimit(1)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(M.over, in: M.shape(10))
                    }
                }
            }
        }
    }

    private var tweaksSection: some View {
        FlagshipSectionCard(
            title: isKo ? "Mac 슈퍼차지 고급 트윅 (Supercharge / OnyX 대체)" : "Mac Supercharge Tweaks",
            icon: "slider.horizontal.3",
            tint: FlagshipPalette.indigo
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(isKo ? "기본 스크린샷 포맷" : "Screenshot Format").font(M.Fonts.label).foregroundStyle(M.ink)
                    Spacer()
                    ForEach(["png", "jpg", "pdf", "webp"], id: \.self) { fmt in
                        let active = tweaks.screenshotFormat.lowercased() == fmt
                        Button {
                            tweaks.screenshotFormat = fmt
                            _ = MediaArchiveBroker.shared.applyTweak(domain: "com.apple.screencapture", key: "type", value: fmt, typeFlag: "-string")
                        } label: {
                            Text(fmt.uppercased())
                                .font(M.Fonts.mono(10.5))
                                .fontWeight(.semibold)
                                .foregroundStyle(active ? .white : M.ink)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(active ? M.primaryFill : M.over, in: M.shape(7))
                        }
                        .buttonStyle(.plain)
                    }
                }

                FlagshipToggleRow(
                    icon: "macwindow",
                    title: isKo ? "스크린샷 창 그림자 제거" : "Disable Screenshot Shadow",
                    subtitle: "com.apple.screencapture disable-shadow",
                    isOn: Binding(get: { tweaks.disableScreenshotShadow }, set: { v in
                        tweaks.disableScreenshotShadow = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "com.apple.screencapture", key: "disable-shadow", value: v ? "true" : "false", typeFlag: "-bool")
                    })
                )
                FlagshipToggleRow(
                    icon: "doc.badge.gearshape",
                    title: isKo ? "모든 파일 확장자 항상 표시" : "Show All File Extensions",
                    subtitle: "AppleShowAllExtensions",
                    isOn: Binding(get: { tweaks.showAllFileExtensions }, set: { v in
                        tweaks.showAllFileExtensions = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "-g", key: "AppleShowAllExtensions", value: v ? "true" : "false", typeFlag: "-bool")
                    })
                )
                FlagshipToggleRow(
                    icon: "folder",
                    title: isKo ? "Finder 경로 막대 항상 표시" : "Always Show Finder Path Bar",
                    subtitle: "com.apple.finder ShowPathbar",
                    isOn: Binding(get: { tweaks.showFinderPathBar }, set: { v in
                        tweaks.showFinderPathBar = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "com.apple.finder", key: "ShowPathbar", value: v ? "true" : "false", typeFlag: "-bool")
                    })
                )
                FlagshipToggleRow(
                    icon: "menubar.dock.rectangle",
                    title: isKo ? "Finder 하단 상태 막대 표시" : "Show Finder Status Bar",
                    subtitle: "com.apple.finder ShowStatusBar",
                    isOn: Binding(get: { tweaks.showFinderStatusBar }, set: { v in
                        tweaks.showFinderStatusBar = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "com.apple.finder", key: "ShowStatusBar", value: v ? "true" : "false", typeFlag: "-bool")
                    })
                )
                FlagshipToggleRow(
                    icon: "dock.rectangle",
                    title: isKo ? "Dock 자동 숨김 지연 0초 가속" : "Instant Dock Auto-Hide",
                    subtitle: "com.apple.dock autohide-delay = 0",
                    isOn: Binding(get: { tweaks.fastDockAutoHide }, set: { v in
                        tweaks.fastDockAutoHide = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "com.apple.dock", key: "autohide-delay", value: v ? "0" : "0.5", typeFlag: "-float")
                    })
                )
                FlagshipToggleRow(
                    icon: "keyboard",
                    title: isKo ? "키 길게 누르기 연속 입력 활성화" : "Enable Key Repeat on Hold",
                    subtitle: "ApplePressAndHoldEnabled = false",
                    isOn: Binding(get: { tweaks.enableKeyRepeat }, set: { v in
                        tweaks.enableKeyRepeat = v
                        _ = MediaArchiveBroker.shared.applyTweak(domain: "-g", key: "ApplePressAndHoldEnabled", value: v ? "false" : "true", typeFlag: "-bool")
                    })
                )

                HStack {
                    Spacer()
                    Action("arrow.counterclockwise", isKo ? "Apple 기본값 전체 원복" : "Reset All to Apple Defaults", kind: .soft) {
                        _ = MediaArchiveBroker.shared.resetAllTweaksToAppleDefaults()
                        tweaks = MediaArchiveBroker.shared.readCurrentTweaks()
                        statusMessage = isKo ? "화이트리스트 Mac 트윅을 Apple 기본값으로 복원했습니다" : "Reset tweaks to Apple defaults"
                        appState.showToast(statusMessage)
                    }
                }
            }
        }
    }
}

struct MediaArchivePopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("arrow.2.squarepath", 15).foregroundStyle(M.accent)
                Text(isKo ? "미디어 · 아카이브 · 트윅" : "Media & Archive").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            Text(isKo ? "이미지·MP4/M4A 변환, ZIP 미리보기·안전 해제, Mac 트윅 원복을 지원합니다." : "Image/MP4/M4A conversion, ZIP inspection & Mac tweaks.")
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
        }
        .padding(14)
    }
}
