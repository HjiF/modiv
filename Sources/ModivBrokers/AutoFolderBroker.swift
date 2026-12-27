import Foundation

// MARK: - AutoFolder & Batch Rename Models (Hazel + A Better Finder Rename Replacement)

public enum AutoFolderActionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case moveToFolder
    case addTag
    case renamePattern
    case moveToTrash

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .moveToFolder: return "폴더로 이동"
        case .addTag: return "Finder 태그 추가"
        case .renamePattern: return "이름 패턴 변경"
        case .moveToTrash: return "안전하게 휴지통 이동"
        }
    }

    public var titleEn: String {
        switch self {
        case .moveToFolder: return "Move to Folder"
        case .addTag: return "Add Finder Tag"
        case .renamePattern: return "Rename Pattern"
        case .moveToTrash: return "Move to Trash"
        }
    }
}

public struct AutoFolderRule: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public var watchPath: String
    public var matchExtensions: [String]
    public var nameRegex: String
    public var minSizeMB: Double
    public var olderThanDays: Int
    public var actionKind: AutoFolderActionKind
    public var destinationPath: String
    public var tagName: String
    public var renameTemplate: String

    public init(
        id: UUID = UUID(),
        name: String,
        enabled: Bool = true,
        watchPath: String,
        matchExtensions: [String] = [],
        nameRegex: String = "",
        minSizeMB: Double = 0,
        olderThanDays: Int = 0,
        actionKind: AutoFolderActionKind = .moveToFolder,
        destinationPath: String = "",
        tagName: String = "정리됨",
        renameTemplate: String = "{date}_{name}"
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.watchPath = watchPath
        self.matchExtensions = matchExtensions
        self.nameRegex = nameRegex
        self.minSizeMB = minSizeMB
        self.olderThanDays = olderThanDays
        self.actionKind = actionKind
        self.destinationPath = destinationPath
        self.tagName = tagName
        self.renameTemplate = renameTemplate
    }

    public static func builtInPresets(homePath: String = NSHomeDirectory()) -> [AutoFolderRule] {
        let downloads = (homePath as NSString).appendingPathComponent("Downloads")
        let desktop = (homePath as NSString).appendingPathComponent("Desktop")
        return [
            AutoFolderRule(
                name: "다운로드 이미지 자동 분류",
                watchPath: downloads,
                matchExtensions: ["png", "jpg", "jpeg", "webp", "heic"],
                actionKind: .moveToFolder,
                destinationPath: (downloads as NSString).appendingPathComponent("Images")
            ),
            AutoFolderRule(
                name: "바탕화면 스크린샷 정리",
                watchPath: desktop,
                matchExtensions: ["png"],
                nameRegex: "(?i)(screenshot|스크린샷)",
                actionKind: .moveToFolder,
                destinationPath: (desktop as NSString).appendingPathComponent("Screenshots")
            ),
            AutoFolderRule(
                name: "30일 지난 DMG/PKG 휴지통",
                watchPath: downloads,
                matchExtensions: ["dmg", "pkg"],
                olderThanDays: 30,
                actionKind: .moveToTrash
            ),
            AutoFolderRule(
                name: "100MB 이상 대용량 파일 태그",
                watchPath: downloads,
                minSizeMB: 100,
                actionKind: .addTag,
                tagName: "대용량"
            )
        ]
    }
}

public struct AutoFolderPreviewItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let sourcePath: String
    public let targetDescription: String
    public let byteSize: Int64
    public let actionKind: AutoFolderActionKind

    public init(
        id: UUID = UUID(),
        sourcePath: String,
        targetDescription: String,
        byteSize: Int64,
        actionKind: AutoFolderActionKind
    ) {
        self.id = id
        self.sourcePath = sourcePath
        self.targetDescription = targetDescription
        self.byteSize = byteSize
        self.actionKind = actionKind
    }
}

public struct AutoFolderUndoEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let ruleName: String
    public let originalPath: String
    public let newPath: String
    public let actionKind: AutoFolderActionKind

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        ruleName: String,
        originalPath: String,
        newPath: String,
        actionKind: AutoFolderActionKind
    ) {
        self.id = id
        self.timestamp = timestamp
        self.ruleName = ruleName
        self.originalPath = originalPath
        self.newPath = newPath
        self.actionKind = actionKind
    }
}

public enum BatchRenameCaseMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case keep
    case lowercase
    case uppercase
    case titleCase

    public var id: String { rawValue }

    public var titleKo: String {
        switch self {
        case .keep: return "유지"
        case .lowercase: return "소문자"
        case .uppercase: return "대문자"
        case .titleCase: return "첫 글자 대문자"
        }
    }
}

public struct BatchRenameSpec: Codable, Sendable, Equatable {
    public var findPattern: String
    public var replaceWith: String
    public var useRegex: Bool
    public var prefix: String
    public var suffix: String
    public var includeDatePrefix: Bool
    public var sequenceStart: Int?
    public var sequencePadding: Int
    public var caseMode: BatchRenameCaseMode

    public init(
        findPattern: String = "",
        replaceWith: String = "",
        useRegex: Bool = false,
        prefix: String = "",
        suffix: String = "",
        includeDatePrefix: Bool = false,
        sequenceStart: Int? = nil,
        sequencePadding: Int = 3,
        caseMode: BatchRenameCaseMode = .keep
    ) {
        self.findPattern = findPattern
        self.replaceWith = replaceWith
        self.useRegex = useRegex
        self.prefix = prefix
        self.suffix = suffix
        self.includeDatePrefix = includeDatePrefix
        self.sequenceStart = sequenceStart
        self.sequencePadding = sequencePadding
        self.caseMode = caseMode
    }
}

public struct BatchRenamePreview: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let sourceURL: URL
    public let originalName: String
    public let proposedName: String
    public let willChange: Bool

    public init(id: UUID = UUID(), sourceURL: URL, originalName: String, proposedName: String) {
        self.id = id
        self.sourceURL = sourceURL
        self.originalName = originalName
        self.proposedName = proposedName
        self.willChange = (originalName != proposedName)
    }
}

// MARK: - AutoFolderBroker

public final class AutoFolderBroker: @unchecked Sendable {
    public static let shared = AutoFolderBroker()

    private let lock = NSLock()
    private var rules: [AutoFolderRule] = AutoFolderRule.builtInPresets()
    private var undoLog: [AutoFolderUndoEntry] = []
    private var watcherSources: [String: (fd: Int32, source: DispatchSourceFileSystemObject)] = [:]
    private let watchQueue = DispatchQueue(label: "app.ezbuilder.modiv.autofolder.watch", qos: .utility)

    public var onPersistRules: (@Sendable (String) -> Void)?
    public var onFolderActivity: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        stopAllWatchers()
    }

    public static func isProtectedPath(_ path: String) -> Bool {
        let std = (path as NSString).standardizingPath
        let blocked = ["/System", "/Library", "/Applications", "/usr", "/bin", "/sbin", "/private/etc", "/private/var"]
        if blocked.contains(where: { std == $0 || std.hasPrefix($0 + "/") }) {
            return true
        }
        if std.contains("/.git/") || std.hasSuffix("/.git") || std.contains("/.ssh/") || std.hasSuffix("/.ssh") {
            return true
        }
        return false
    }

    public func currentRules() -> [AutoFolderRule] {
        lock.lock()
        defer { lock.unlock() }
        return rules
    }

    public func setRules(_ newRules: [AutoFolderRule]) {
        lock.lock()
        rules = newRules
        let persist = onPersistRules
        lock.unlock()
        if let data = try? JSONEncoder().encode(newRules), let json = String(data: data, encoding: .utf8) {
            persist?(json)
        }
    }

    public func exportRulesJSON() -> String {
        let cur = currentRules()
        guard let data = try? JSONEncoder().encode(cur), let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    public func importRulesJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([AutoFolderRule].self, from: data) else { return }
        lock.lock()
        rules = decoded
        lock.unlock()
    }

    public func recentUndoLog(limit: Int = 40) -> [AutoFolderUndoEntry] {
        lock.lock()
        defer { lock.unlock() }
        return Array(undoLog.suffix(limit).reversed())
    }

    // MARK: - Rule Evaluation & Dry-Run

    public func dryRun(rule: AutoFolderRule, now: Date = Date()) -> [AutoFolderPreviewItem] {
        let fm = FileManager.default
        let dirPath = (rule.watchPath as NSString).expandingTildeInPath
        guard !Self.isProtectedPath(dirPath) else { return [] }
        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        guard let contents = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let normalizedExts = Set(rule.matchExtensions.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }.filter { !$0.isEmpty })
        let regex: NSRegularExpression? = rule.nameRegex.isEmpty ? nil : try? NSRegularExpression(pattern: rule.nameRegex)
        var matched: [AutoFolderPreviewItem] = []

        for fileURL in contents {
            guard let rv = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
                  rv.isRegularFile == true else { continue }

            let name = fileURL.lastPathComponent
            let ext = fileURL.pathExtension.lowercased()
            if !normalizedExts.isEmpty && !normalizedExts.contains(ext) { continue }

            if let regex {
                let range = NSRange(name.startIndex..., in: name)
                if regex.firstMatch(in: name, range: range) == nil { continue }
            }

            let sizeBytes = Int64(rv.fileSize ?? 0)
            if rule.minSizeMB > 0 && Double(sizeBytes) < rule.minSizeMB * 1024.0 * 1024.0 { continue }

            if rule.olderThanDays > 0, let modDate = rv.contentModificationDate {
                let ageDays = now.timeIntervalSince(modDate) / 86400.0
                if ageDays < Double(rule.olderThanDays) { continue }
            }

            let targetDesc: String
            switch rule.actionKind {
            case .moveToFolder:
                let destDir = (rule.destinationPath as NSString).expandingTildeInPath
                targetDesc = (destDir as NSString).appendingPathComponent(name)
            case .addTag:
                targetDesc = "태그: \(rule.tagName)"
            case .renamePattern:
                targetDesc = Self.renderRenameTemplate(rule.renameTemplate, for: fileURL, now: now)
            case .moveToTrash:
                targetDesc = "휴지통 이동"
            }

            matched.append(
                AutoFolderPreviewItem(
                    sourcePath: fileURL.path,
                    targetDescription: targetDesc,
                    byteSize: sizeBytes,
                    actionKind: rule.actionKind
                )
            )
        }
        return matched.sorted { $0.sourcePath < $1.sourcePath }
    }

    @discardableResult
    public func execute(rule: AutoFolderRule, now: Date = Date()) -> [AutoFolderUndoEntry] {
        let previews = dryRun(rule: rule, now: now)
        let fm = FileManager.default
        var executed: [AutoFolderUndoEntry] = []

        for item in previews {
            let srcURL = URL(fileURLWithPath: item.sourcePath)
            switch rule.actionKind {
            case .moveToFolder:
                let destDirPath = (rule.destinationPath as NSString).expandingTildeInPath
                guard !destDirPath.isEmpty, !Self.isProtectedPath(destDirPath) else { continue }
                let destDir = URL(fileURLWithPath: destDirPath, isDirectory: true)
                try? fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                let targetURL = Self.uniqueDestinationURL(in: destDir, fileName: srcURL.lastPathComponent)
                if (try? fm.moveItem(at: srcURL, to: targetURL)) != nil {
                    executed.append(AutoFolderUndoEntry(ruleName: rule.name, originalPath: srcURL.path, newPath: targetURL.path, actionKind: .moveToFolder))
                }

            case .addTag:
                let nsURL = srcURL as NSURL
                var tags = (try? srcURL.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
                if !tags.contains(rule.tagName) {
                    tags.append(rule.tagName)
                    if (try? nsURL.setResourceValue(tags, forKey: .tagNamesKey)) != nil {
                        executed.append(AutoFolderUndoEntry(ruleName: rule.name, originalPath: srcURL.path, newPath: rule.tagName, actionKind: .addTag))
                    }
                }

            case .renamePattern:
                let newName = Self.renderRenameTemplate(rule.renameTemplate, for: srcURL, now: now)
                let parent = srcURL.deletingLastPathComponent()
                let targetURL = Self.uniqueDestinationURL(in: parent, fileName: newName)
                if targetURL.path != srcURL.path, (try? fm.moveItem(at: srcURL, to: targetURL)) != nil {
                    executed.append(AutoFolderUndoEntry(ruleName: rule.name, originalPath: srcURL.path, newPath: targetURL.path, actionKind: .renamePattern))
                }

            case .moveToTrash:
                var resulting: NSURL?
                if (try? fm.trashItem(at: srcURL, resultingItemURL: &resulting)) != nil,
                   let trashedPath = resulting?.path {
                    executed.append(AutoFolderUndoEntry(ruleName: rule.name, originalPath: srcURL.path, newPath: trashedPath, actionKind: .moveToTrash))
                }
            }
        }

        if !executed.isEmpty {
            lock.lock()
            undoLog.append(contentsOf: executed)
            if undoLog.count > 200 {
                undoLog.removeFirst(undoLog.count - 200)
            }
            lock.unlock()
        }
        return executed
    }

    /// 마지막 실행 항목들을 원래 위치로 안전 복원한다.
    @discardableResult
    public func undoLast(count: Int = 10) -> Int {
        let fm = FileManager.default
        lock.lock()
        let take = min(count, undoLog.count)
        let batch = Array(undoLog.suffix(take))
        undoLog.removeLast(take)
        lock.unlock()

        var restored = 0
        for entry in batch.reversed() {
            switch entry.actionKind {
            case .moveToFolder, .renamePattern, .moveToTrash:
                let curURL = URL(fileURLWithPath: entry.newPath)
                let origURL = URL(fileURLWithPath: entry.originalPath)
                guard fm.fileExists(atPath: curURL.path), !fm.fileExists(atPath: origURL.path) else { continue }
                try? fm.createDirectory(at: origURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if (try? fm.moveItem(at: curURL, to: origURL)) != nil {
                    restored += 1
                }
            case .addTag:
                let url = URL(fileURLWithPath: entry.originalPath)
                let nsURL = url as NSURL
                if var tags = try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames {
                    tags.removeAll { $0 == entry.newPath }
                    if (try? nsURL.setResourceValue(tags, forKey: .tagNamesKey)) != nil {
                        restored += 1
                    }
                }
            }
        }
        return restored
    }

    // MARK: - Batch Rename Engine

    public static func previewBatchRename(urls: [URL], spec: BatchRenameSpec, now: Date = Date()) -> [BatchRenamePreview] {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dateStr = df.string(from: now)

        return urls.enumerated().map { idx, url in
            let ext = url.pathExtension
            var base = url.deletingPathExtension().lastPathComponent

            if !spec.findPattern.isEmpty {
                if spec.useRegex, let regex = try? NSRegularExpression(pattern: spec.findPattern) {
                    let range = NSRange(base.startIndex..., in: base)
                    base = regex.stringByReplacingMatches(in: base, range: range, withTemplate: spec.replaceWith)
                } else {
                    base = base.replacingOccurrences(of: spec.findPattern, with: spec.replaceWith)
                }
            }

            switch spec.caseMode {
            case .keep: break
            case .lowercase: base = base.lowercased()
            case .uppercase: base = base.uppercased()
            case .titleCase: base = base.capitalized
            }

            if spec.includeDatePrefix {
                base = "\(dateStr)_\(base)"
            }
            if !spec.prefix.isEmpty {
                base = spec.prefix + base
            }
            if !spec.suffix.isEmpty {
                base = base + spec.suffix
            }
            if let start = spec.sequenceStart {
                let seq = start + idx
                let fmt = "%0\(max(1, min(6, spec.sequencePadding)))d"
                base = "\(base)_\(String(format: fmt, seq))"
            }

            let proposed = ext.isEmpty ? base : "\(base).\(ext)"
            return BatchRenamePreview(sourceURL: url, originalName: url.lastPathComponent, proposedName: proposed)
        }
    }

    @discardableResult
    public func applyBatchRename(urls: [URL], spec: BatchRenameSpec, now: Date = Date()) -> [AutoFolderUndoEntry] {
        let previews = Self.previewBatchRename(urls: urls, spec: spec, now: now)
        let fm = FileManager.default
        var results: [AutoFolderUndoEntry] = []

        for item in previews where item.willChange {
            let parent = item.sourceURL.deletingLastPathComponent()
            guard !Self.isProtectedPath(parent.path) else { continue }
            let target = Self.uniqueDestinationURL(in: parent, fileName: item.proposedName)
            if (try? fm.moveItem(at: item.sourceURL, to: target)) != nil {
                results.append(
                    AutoFolderUndoEntry(
                        ruleName: "일괄 리네임",
                        originalPath: item.sourceURL.path,
                        newPath: target.path,
                        actionKind: .renamePattern
                    )
                )
            }
        }
        if !results.isEmpty {
            lock.lock()
            undoLog.append(contentsOf: results)
            lock.unlock()
        }
        return results
    }

    // MARK: - Live FSEvents / DispatchSource Directory Watcher

    public func startWatchingEnabledRules() {
        let activePaths = Set(currentRules().filter(\.enabled).map { ($0.watchPath as NSString).expandingTildeInPath })
        stopAllWatchers()
        for path in activePaths where !Self.isProtectedPath(path) && FileManager.default.fileExists(atPath: path) {
            let fd = open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: watchQueue)
            src.setEventHandler { [weak self] in
                self?.onFolderActivity?(path)
            }
            src.setCancelHandler {
                close(fd)
            }
            lock.lock()
            watcherSources[path] = (fd, src)
            lock.unlock()
            src.resume()
        }
    }

    public func stopAllWatchers() {
        lock.lock()
        let copy = watcherSources
        watcherSources.removeAll()
        lock.unlock()
        for (_, pair) in copy {
            pair.source.cancel()
        }
    }

    public func teardown() {
        stopAllWatchers()
        lock.lock()
        undoLog.removeAll()
        lock.unlock()
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        let count = rules.count + undoLog.count + watcherSources.count
        lock.unlock()
        return UInt64(16 * 1024 + count * 256)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "autofolder.status":
            let cur = currentRules()
            return ["ok": true, "rules_count": cur.count, "enabled_count": cur.filter(\.enabled).count, "undo_count": recentUndoLog().count]
        default:
            return ["ok": false, "error": "unknown_autofolder_command", "command": command]
        }
    }

    // MARK: - Helpers

    private static func renderRenameTemplate(_ template: String, for url: URL, now: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        let rendered = template
            .replacingOccurrences(of: "{date}", with: df.string(from: now))
            .replacingOccurrences(of: "{name}", with: base)
        return ext.isEmpty ? rendered : "\(rendered).\(ext)"
    }

    private static func uniqueDestinationURL(in directory: URL, fileName: String) -> URL {
        let fm = FileManager.default
        let initial = directory.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: initial.path) { return initial }
        let ext = initial.pathExtension
        let stem = initial.deletingPathExtension().lastPathComponent
        for i in 2...999 {
            let candidateName = ext.isEmpty ? "\(stem) (\(i))" : "\(stem) (\(i)).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return directory.appendingPathComponent("\(UUID().uuidString)_\(fileName)")
    }
}
