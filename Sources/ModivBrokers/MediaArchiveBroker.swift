import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum VideoTranscodePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case hd720
    case medium
    case highest

    public var id: String { rawValue }
    public var titleKo: String {
        switch self {
        case .hd720: return "HD 720p (균형)"
        case .medium: return "경량 웹 (Medium)"
        case .highest: return "원본 고화질"
        }
    }
    public var avPresetName: String {
        switch self {
        case .hd720: return AVAssetExportPreset1280x720
        case .medium: return AVAssetExportPresetMediumQuality
        case .highest: return AVAssetExportPresetHighestQuality
        }
    }
}

// MARK: - Media Converter, Clean Archive & Mac Tweaks Models (Permute + Keka + Supercharge Replacement)

public enum MediaImageFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case png
    case jpeg
    case heic
    case tiff

    public var id: String { rawValue }
    public var utTypeIdentifier: String {
        switch self {
        case .png: return UTType.png.identifier
        case .jpeg: return UTType.jpeg.identifier
        case .heic: return UTType.heic.identifier
        case .tiff: return UTType.tiff.identifier
        }
    }
    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .tiff: return "tiff"
        }
    }
}

public struct ImageConvertResult: Sendable, Equatable {
    public let outputURL: URL
    public let originalBytes: Int64
    public let outputBytes: Int64
    public let width: Int
    public let height: Int

    public init(outputURL: URL, originalBytes: Int64, outputBytes: Int64, width: Int, height: Int) {
        self.outputURL = outputURL
        self.originalBytes = originalBytes
        self.outputBytes = outputBytes
        self.width = width
        self.height = height
    }
}

public enum CleanArchiveFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case zipClean
    case tarGz

    public var id: String { rawValue }
    public var titleKo: String {
        switch self {
        case .zipClean: return "클린 ZIP (.DS_Store 제외)"
        case .tarGz: return "TAR.GZ (.tar.gz)"
        }
    }
    public var fileExtension: String {
        switch self {
        case .zipClean: return "zip"
        case .tarGz: return "tar.gz"
        }
    }
}

public struct MacSuperchargeState: Codable, Sendable, Equatable {
    public var screenshotFormat: String
    public var disableScreenshotShadow: Bool
    public var showAllFileExtensions: Bool
    public var showFinderPathBar: Bool
    public var showFinderStatusBar: Bool
    public var fastDockAutoHide: Bool
    public var enableKeyRepeat: Bool

    public init(
        screenshotFormat: String = "png",
        disableScreenshotShadow: Bool = false,
        showAllFileExtensions: Bool = true,
        showFinderPathBar: Bool = true,
        showFinderStatusBar: Bool = true,
        fastDockAutoHide: Bool = false,
        enableKeyRepeat: Bool = false
    ) {
        self.screenshotFormat = screenshotFormat
        self.disableScreenshotShadow = disableScreenshotShadow
        self.showAllFileExtensions = showAllFileExtensions
        self.showFinderPathBar = showFinderPathBar
        self.showFinderStatusBar = showFinderStatusBar
        self.fastDockAutoHide = fastDockAutoHide
        self.enableKeyRepeat = enableKeyRepeat
    }
}

// MARK: - MediaArchiveBroker

public final class MediaArchiveBroker: @unchecked Sendable {
    public static let shared = MediaArchiveBroker()

    public init() {}

    // MARK: - 1. Image Format Converter + Resize + EXIF Strip

    public func convertImage(
        inputURL: URL,
        outputURL: URL,
        format: MediaImageFormat,
        quality: Double = 0.85,
        maxDimension: Int? = nil,
        stripMetadata: Bool = true
    ) -> ImageConvertResult? {
        guard let src = CGImageSourceCreateWithURL(inputURL as CFURL, nil) else { return nil }
        let origBytes = Int64((try? inputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)

        let cgImage: CGImage?
        if let maxDim = maxDimension, maxDim > 0 {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDim
            ]
            cgImage = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        } else {
            cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil)
        }
        guard let img = cgImage,
              let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, format.utTypeIdentifier as CFString, 1, nil) else {
            return nil
        }

        var props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: max(0.1, min(1.0, quality))
        ]
        if stripMetadata {
            props[kCGImagePropertyGPSDictionary] = kCFNull
            props[kCGImagePropertyExifDictionary] = kCFNull
        }
        CGImageDestinationAddImage(dest, img, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        let outBytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return ImageConvertResult(outputURL: outputURL, originalBytes: origBytes, outputBytes: outBytes, width: img.width, height: img.height)
    }

    // MARK: - 2. Clean Archive Creator & Zip-Slip Guarded Extractor

    public func createCleanArchive(sourceDir: URL, outputURL: URL, format: CleanArchiveFormat) -> Bool {
        let task = Process()
        task.currentDirectoryURL = sourceDir.deletingLastPathComponent()
        let folderName = sourceDir.lastPathComponent
        switch format {
        case .zipClean:
            task.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            task.arguments = ["-r", "-q", outputURL.path, folderName, "-x", "*.DS_Store", "*__MACOSX*", "*/._*"]
        case .tarGz:
            task.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            task.arguments = ["--exclude=.DS_Store", "--exclude=._*", "-czf", outputURL.path, folderName]
        }
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }

    public func listZipEntries(archiveURL: URL) -> [String] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-Z1", archiveURL.path]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return [] }
            return String(decoding: data, as: UTF8.self)
                .components(separatedBy: .newlines)
                .filter { !$0.isEmpty }
        } catch {
            return []
        }
    }

    /// Zip-Slip 경로 탈출(`../`, 절대 경로 `/`, 역슬래시 `\`, NUL 바이트) 사전 차단 검사.
    public static func containsUnsafeArchivePath(_ entries: [String]) -> Bool {
        for entry in entries {
            if entry.contains("\0") || entry.contains("\\") { return true }
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") { return true }
            let comps = trimmed.split(separator: "/")
            if comps.contains("..") { return true }
        }
        return false
    }

    /// ZIP 메타데이터(`unzip -Z`)에서 심볼릭 링크 엔트리(`l...`)가 포함되어 있는지 검사한다.
    public func containsSymlinkEntries(archiveURL: URL) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-Z", archiveURL.standardizedFileURL.path]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return true } // fail-closed
            let text = String(decoding: data, as: UTF8.self)
            for line in text.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("l") && trimmed.count > 10 {
                    let mode = String(trimmed.prefix(10))
                    if mode.range(of: #"^l[rwxstST-]{9}$"#, options: .regularExpression) != nil {
                        return true
                    }
                }
            }
            return false
        } catch {
            return true // fail-closed
        }
    }

    public func safeExtractZip(archiveURL: URL, destinationDir: URL) -> Bool {
        let stdArchive = archiveURL.standardizedFileURL
        let entries = listZipEntries(archiveURL: stdArchive)
        guard !entries.isEmpty,
              !Self.containsUnsafeArchivePath(entries),
              !containsSymlinkEntries(archiveURL: stdArchive) else { return false }
        try? FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-o", "-q", stdArchive.path, "-d", destinationDir.standardizedFileURL.path]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }

    // MARK: - 3. Safe macOS Supercharge Tweaks

    public func readCurrentTweaks() -> MacSuperchargeState {
        let sc = UserDefaults(suiteName: "com.apple.screencapture")
        let finder = UserDefaults(suiteName: "com.apple.finder")
        let dock = UserDefaults(suiteName: "com.apple.dock")
        let global = UserDefaults.standard
        return MacSuperchargeState(
            screenshotFormat: sc?.string(forKey: "type") ?? "png",
            disableScreenshotShadow: sc?.bool(forKey: "disable-shadow") ?? false,
            showAllFileExtensions: global.bool(forKey: "AppleShowAllExtensions"),
            showFinderPathBar: finder?.bool(forKey: "ShowPathbar") ?? false,
            showFinderStatusBar: finder?.bool(forKey: "ShowStatusBar") ?? false,
            fastDockAutoHide: (dock?.object(forKey: "autohide-delay") as? Double) == 0.0,
            enableKeyRepeat: (global.object(forKey: "ApplePressAndHoldEnabled") as? Bool) == false
        )
    }

    public func applyTweak(domain: String, key: String, value: String, typeFlag: String) -> Bool {
        let allowedDomains: Set<String> = ["com.apple.screencapture", "com.apple.finder", "com.apple.dock", "-g"]
        guard allowedDomains.contains(domain) else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        task.arguments = ["write", domain, key, typeFlag, value]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }

    public func extractAudioM4A(inputURL: URL, outputURL: URL, completion: @escaping @Sendable (Bool, Int64) -> Void) {
        let asset = AVURLAsset(url: inputURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            completion(false, 0)
            return
        }
        try? FileManager.default.removeItem(at: outputURL)
        exporter.outputURL = outputURL
        exporter.outputFileType = .m4a
        exporter.exportAsynchronously {
            let ok = exporter.status == .completed
            let bytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            completion(ok, bytes)
        }
    }

    public func transcodeVideoMP4(
        inputURL: URL,
        outputURL: URL,
        preset: VideoTranscodePreset = .hd720,
        completion: @escaping @Sendable (Bool, Int64) -> Void
    ) {
        let asset = AVURLAsset(url: inputURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: preset.avPresetName) else {
            completion(false, 0)
            return
        }
        try? FileManager.default.removeItem(at: outputURL)
        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        exporter.exportAsynchronously {
            let ok = exporter.status == .completed
            let bytes = Int64((try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            completion(ok, bytes)
        }
    }

    /// 화이트리스트 Mac 트윅 키만 Apple 기본값으로 안전 복원한다.
    public func resetAllTweaksToAppleDefaults() -> Bool {
        let targets: [(String, String)] = [
            ("com.apple.screencapture", "type"),
            ("com.apple.screencapture", "disable-shadow"),
            ("com.apple.finder", "ShowPathbar"),
            ("com.apple.finder", "ShowStatusBar"),
            ("com.apple.dock", "autohide-delay"),
            ("-g", "AppleShowAllExtensions"),
            ("-g", "ApplePressAndHoldEnabled")
        ]
        for (domain, key) in targets {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
            task.arguments = ["delete", domain, key]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try? task.run()
            task.waitUntilExit()
        }
        return true
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(14 * 1024)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "mediaconv.status":
            let tw = readCurrentTweaks()
            return ["ok": true, "screenshot_format": tw.screenshotFormat]
        default:
            return ["ok": false, "error": "unknown_mediaconv_command", "command": command]
        }
    }
}
