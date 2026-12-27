import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

// MARK: - Switcher & Loop Models

public struct LiveWindowCard: Identifiable, @unchecked Sendable {
    public let id: Int
    public let pid: Int32
    public let bundleID: String
    public let appName: String
    public let title: String
    public let frame: CGRect
    public let isMinimized: Bool
    public let isOnScreen: Bool
    public let thumbnail: CGImage?

    public init(
        id: Int,
        pid: Int32,
        bundleID: String,
        appName: String,
        title: String,
        frame: CGRect,
        isMinimized: Bool,
        isOnScreen: Bool,
        thumbnail: CGImage? = nil
    ) {
        self.id = id
        self.pid = pid
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isOnScreen = isOnScreen
        self.thumbnail = thumbnail
    }
}

public enum LoopTriggerKey: String, Codable, Sendable, CaseIterable, Identifiable {
    case option
    case control
    case commandShift

    public var id: String { rawValue }

    public var labelKo: String {
        switch self {
        case .option: return "Option 홀드"
        case .control: return "Control 홀드"
        case .commandShift: return "Cmd+Shift 홀드"
        }
    }

    public var labelEn: String {
        switch self {
        case .option: return "Hold Option"
        case .control: return "Hold Control"
        case .commandShift: return "Hold Cmd+Shift"
        }
    }
}

public struct WindowSwitcherSettings: Codable, Sendable, Equatable {
    public var altTabEnabled: Bool
    public var loopRadialEnabled: Bool
    public var loopTriggerKey: LoopTriggerKey
    public var showGhostPreview: Bool
    public var liveThumbnailsEnabled: Bool
    public var extendedThirdsRing: Bool

    public init(
        altTabEnabled: Bool = true,
        loopRadialEnabled: Bool = true,
        loopTriggerKey: LoopTriggerKey = .option,
        showGhostPreview: Bool = true,
        liveThumbnailsEnabled: Bool = true,
        extendedThirdsRing: Bool = false
    ) {
        self.altTabEnabled = altTabEnabled
        self.loopRadialEnabled = loopRadialEnabled
        self.loopTriggerKey = loopTriggerKey
        self.showGhostPreview = showGhostPreview
        self.liveThumbnailsEnabled = liveThumbnailsEnabled
        self.extendedThirdsRing = extendedThirdsRing
    }
}

public struct LoopRadialResolution: Sendable, Equatable {
    public let preset: String
    public let angleDegrees: Double
    public let distance: CGFloat
    public let isCenterZone: Bool

    public init(preset: String, angleDegrees: Double, distance: CGFloat, isCenterZone: Bool) {
        self.preset = preset
        self.angleDegrees = angleDegrees
        self.distance = distance
        self.isCenterZone = isCenterZone
    }
}

public struct LoopRadialSector: Identifiable, Sendable, Equatable {
    public let id: String
    public let preset: String
    public let labelKo: String
    public let labelEn: String
    public let centerAngleDeg: Double
    public let iconSymbol: String

    public init(
        preset: String,
        labelKo: String,
        labelEn: String,
        centerAngleDeg: Double,
        iconSymbol: String
    ) {
        self.id = preset
        self.preset = preset
        self.labelKo = labelKo
        self.labelEn = labelEn
        self.centerAngleDeg = centerAngleDeg
        self.iconSymbol = iconSymbol
    }
}

// MARK: - WindowSwitcherEngine

/// 플래그십 #9 AltTab 라이브 창 스위처 데이터 엔진 + Loop 커서 래디얼 각도->스냅 계산기 + GlobalEventTapHub 연동.
public final class WindowSwitcherEngine: @unchecked Sendable {
    public static let shared = WindowSwitcherEngine()
    public static let ownerID = "modiv.window"

    public static let radialSectors: [LoopRadialSector] = [
        LoopRadialSector(preset: "right", labelKo: "오른쪽 1/2", labelEn: "Right", centerAngleDeg: 0, iconSymbol: "rectangle.righthalf.filled"),
        LoopRadialSector(preset: "top_right", labelKo: "우상단", labelEn: "Top Right", centerAngleDeg: 45, iconSymbol: "rectangle.inset.topright.filled"),
        LoopRadialSector(preset: "top", labelKo: "상단 1/2", labelEn: "Top", centerAngleDeg: 90, iconSymbol: "rectangle.tophalf.filled"),
        LoopRadialSector(preset: "top_left", labelKo: "좌상단", labelEn: "Top Left", centerAngleDeg: 135, iconSymbol: "rectangle.inset.topleft.filled"),
        LoopRadialSector(preset: "left", labelKo: "왼쪽 1/2", labelEn: "Left", centerAngleDeg: 180, iconSymbol: "rectangle.lefthalf.filled"),
        LoopRadialSector(preset: "bottom_left", labelKo: "좌하단", labelEn: "Bottom Left", centerAngleDeg: 225, iconSymbol: "rectangle.inset.bottomleft.filled"),
        LoopRadialSector(preset: "bottom", labelKo: "하단 1/2", labelEn: "Bottom", centerAngleDeg: 270, iconSymbol: "rectangle.bottomhalf.filled"),
        LoopRadialSector(preset: "bottom_right", labelKo: "우하단", labelEn: "Bottom Right", centerAngleDeg: 315, iconSymbol: "rectangle.inset.bottomright.filled")
    ]

    private let lock = NSLock()
    private var settings = WindowSwitcherSettings()
    private var eventTapToken: GlobalEventTapHub.SubscriptionToken?
    private var loopActive: Bool = false
    private var loopOrigin: CGPoint = .zero
    private var lastLoopPreset: String = "maximize"
    private var cachedThumbnailBytes: UInt64 = 0

    public var onAltTabRequested: (@Sendable (_ backward: Bool) -> Void)?
    public var onLoopSessionUpdated: (@Sendable (_ origin: CGPoint, _ cursor: CGPoint, _ resolution: LoopRadialResolution) -> Void)?
    public var onLoopSessionCommitted: (@Sendable (_ preset: String) -> Void)?
    public var onPersistSettings: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        stopEventTap()
    }

    // MARK: - Settings

    public func currentSettings() -> WindowSwitcherSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func updateSettings(_ mutate: (inout WindowSwitcherSettings) -> Void) {
        lock.lock()
        mutate(&settings)
        let copy = settings
        let persist = onPersistSettings
        lock.unlock()

        if copy.altTabEnabled || copy.loopRadialEnabled {
            startEventTap()
        } else {
            stopEventTap()
        }
        if let data = try? JSONEncoder().encode(copy), let json = String(data: data, encoding: .utf8) {
            persist?(json)
        }
    }

    public func exportSettingsJSON() -> String {
        lock.lock()
        let copy = settings
        lock.unlock()
        guard let data = try? JSONEncoder().encode(copy),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    public func importSettingsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WindowSwitcherSettings.self, from: data) else {
            return
        }
        lock.lock()
        settings = decoded
        lock.unlock()
    }

    // MARK: - Loop Radial Angle -> Snap Preset Calculator (Pure & Testable)

    /// 커서 원점(`origin`) 대비 현재 위치(`cursor`)의 각도·거리를 스냅 프리셋으로 매핑한다.
    /// - 좌표계: 수학/AppKit Y-up 기준 (0도=동/우, 90도=북/상, 180도=서/좌, 270도=남/하).
    /// - `yDownCoordinate = true`로 전달하면 CGEvent/SwiftUI 좌상단 원점 Y-down 좌표를 자동 반전한다.
    public static func resolveRadialPreset(
        origin: CGPoint,
        cursor: CGPoint,
        deadZone: CGFloat = 28,
        extendedThirds: Bool = false,
        outerThirdsRadius: CGFloat = 104,
        yDownCoordinate: Bool = false
    ) -> LoopRadialResolution {
        let dx = Double(cursor.x - origin.x)
        let rawDy = Double(cursor.y - origin.y)
        let dy = yDownCoordinate ? -rawDy : rawDy
        let dist = CGFloat(hypot(dx, dy))

        if dist < deadZone {
            return LoopRadialResolution(preset: "maximize", angleDegrees: 0, distance: dist, isCenterZone: true)
        }

        var deg = atan2(dy, dx) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }

        // 확장 3분할 외곽 링 옵션 (우/좌/상 외곽 드래그 시 1/3·2/3 배치)
        if extendedThirds && dist >= outerThirdsRadius {
            if deg >= 337.5 || deg < 22.5 {
                return LoopRadialResolution(preset: "right_third", angleDegrees: deg, distance: dist, isCenterZone: false)
            }
            if deg >= 157.5 && deg < 202.5 {
                return LoopRadialResolution(preset: "left_third", angleDegrees: deg, distance: dist, isCenterZone: false)
            }
            if deg >= 67.5 && deg < 112.5 {
                return LoopRadialResolution(preset: "center_third", angleDegrees: deg, distance: dist, isCenterZone: false)
            }
            if deg >= 247.5 && deg < 292.5 {
                return LoopRadialResolution(preset: "center", angleDegrees: deg, distance: dist, isCenterZone: false)
            }
        }

        // 8방향 45도 균등 섹터
        let sectorIndex = Int(((deg + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        let preset: String
        switch sectorIndex {
        case 0: preset = "right"
        case 1: preset = "top_right"
        case 2: preset = "top"
        case 3: preset = "top_left"
        case 4: preset = "left"
        case 5: preset = "bottom_left"
        case 6: preset = "bottom"
        case 7: preset = "bottom_right"
        default: preset = "maximize"
        }
        return LoopRadialResolution(preset: preset, angleDegrees: deg, distance: dist, isCenterZone: false)
    }

    // MARK: - AltTab Live Windows + ScreenCaptureKit / AppIcon Fallback

    public func fetchLiveWindows(
        includeThumbnails: Bool = true,
        maxThumbnails: Int = 10
    ) async -> [LiveWindowCard] {
        let baseCards = enumerateCGWindows()
        let wantsThumb = includeThumbnails && currentSettings().liveThumbnailsEnabled
        guard wantsThumb && PermissionCenter.shared.isGranted(.screenRecording) else {
            lock.withLock { cachedThumbnailBytes = 0 }
            return baseCards
        }

        let thumbs = await captureWindowThumbnails(
            windowIDs: Array(baseCards.prefix(maxThumbnails).map { CGWindowID($0.id) })
        )

        var totalBytes: UInt64 = 0
        let enriched = baseCards.map { card -> LiveWindowCard in
            if let img = thumbs[CGWindowID(card.id)] {
                totalBytes += UInt64(img.bytesPerRow * img.height)
                return LiveWindowCard(
                    id: card.id,
                    pid: card.pid,
                    bundleID: card.bundleID,
                    appName: card.appName,
                    title: card.title,
                    frame: card.frame,
                    isMinimized: card.isMinimized,
                    isOnScreen: card.isOnScreen,
                    thumbnail: img
                )
            }
            return card
        }

        lock.withLock { cachedThumbnailBytes = totalBytes }
        return enriched
    }

    public func enumerateCGWindows() -> [LiveWindowCard] {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let myPID = ProcessInfo.processInfo.processIdentifier
        var cards: [LiveWindowCard] = []
        var seen = Set<Int>()

        for dict in list {
            let layer = dict[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 0 else { continue }
            let wid = dict[kCGWindowNumber as String] as? Int ?? 0
            guard wid > 0, !seen.contains(wid) else { continue }
            let pid = dict[kCGWindowOwnerPID as String] as? Int32 ?? 0
            guard pid != myPID else { continue }
            guard let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width >= 100, bounds.height >= 80 else {
                continue
            }
            let appName = (dict[kCGWindowOwnerName as String] as? String) ?? ""
            guard !appName.isEmpty, appName != "Window Server", appName != "Dock" else { continue }
            let title = (dict[kCGWindowName as String] as? String) ?? ""
            let isOnScreen = (dict[kCGWindowIsOnscreen as String] as? Bool) ?? false
            let app = NSRunningApplication(processIdentifier: pid)
            let bundleID = app?.bundleIdentifier ?? ""
            guard app?.activationPolicy == .regular else { continue }

            seen.insert(wid)
            cards.append(LiveWindowCard(
                id: wid,
                pid: pid,
                bundleID: bundleID,
                appName: appName,
                title: title.isEmpty ? appName : title,
                frame: bounds,
                isMinimized: !isOnScreen,
                isOnScreen: isOnScreen,
                thumbnail: nil
            ))
        }
        return cards
    }

    /// AltTab 퍼지 필터(앱명 + 창 제목 부분 일치 및 서브시퀀스 매칭).
    public static func fuzzyFilter(_ cards: [LiveWindowCard], query: String) -> [LiveWindowCard] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return cards }

        let scored: [(card: LiveWindowCard, score: Int)] = cards.compactMap { card in
            let app = card.appName.lowercased()
            let title = card.title.lowercased()
            if app.hasPrefix(q) { return (card, 100) }
            if title.hasPrefix(q) { return (card, 90) }
            if app.contains(q) { return (card, 75) }
            if title.contains(q) { return (card, 65) }
            if isSubsequence(q, in: "\(app) \(title)") { return (card, 40) }
            return nil
        }
        return scored.sorted { $0.score > $1.score }.map(\.card)
    }

    private static func isSubsequence(_ needle: String, in haystack: String) -> Bool {
        var nIdx = needle.startIndex
        for ch in haystack {
            if ch == needle[nIdx] {
                nIdx = needle.index(after: nIdx)
                if nIdx == needle.endIndex { return true }
            }
        }
        return false
    }

    private func captureWindowThumbnails(windowIDs: [CGWindowID]) async -> [CGWindowID: CGImage] {
        guard !windowIDs.isEmpty else { return [:] }
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else {
            return [:]
        }
        let targetSet = Set(windowIDs)
        let matched = content.windows.filter { targetSet.contains($0.windowID) && $0.isOnScreen }
        var result: [CGWindowID: CGImage] = [:]

        for scWin in matched.prefix(8) {
            let filter = SCContentFilter(desktopIndependentWindow: scWin)
            let cfg = SCStreamConfiguration()
            let aspect = max(0.3, min(3.0, scWin.frame.width / max(1, scWin.frame.height)))
            cfg.width = 320
            cfg.height = max(120, Int((320.0 / aspect).rounded()))
            cfg.scalesToFit = true
            cfg.showsCursor = false
            if let img = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) {
                result[scWin.windowID] = img
            }
        }
        return result
    }

    // MARK: - GlobalEventTapHub Integration (Option+Tab & Loop Trigger)

    public func startEventTap() {
        lock.lock()
        guard eventTapToken == nil else {
            lock.unlock()
            return
        }
        lock.unlock()

        let mask = GlobalEventTapHub.mask(for: [.keyDown, .flagsChanged, .mouseMoved])
        let token = GlobalEventTapHub.shared.register(
            owner: Self.ownerID,
            eventsOfInterest: mask,
            priority: 60
        ) { [weak self] type, event in
            guard let self else { return Unmanaged.passUnretained(event) }
            return self.handleTapEvent(type: type, event: event)
        }

        lock.lock()
        eventTapToken = token
        lock.unlock()
    }

    public func stopEventTap() {
        lock.lock()
        let token = eventTapToken
        eventTapToken = nil
        loopActive = false
        lock.unlock()
        if let token {
            GlobalEventTapHub.shared.unregister(token: token)
        }
    }

    private func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        lock.lock()
        let cfg = settings
        let isLoop = loopActive
        let origin = loopOrigin
        lock.unlock()

        // 1. AltTab: Option+Tab (keyCode 48)
        if type == .keyDown && cfg.altTabEnabled {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            if keyCode == 48 && flags.contains(.maskAlternate) && !flags.contains(.maskCommand) {
                let backward = flags.contains(.maskShift)
                let cb = onAltTabRequested
                DispatchQueue.main.async { cb?(backward) }
                return nil
            }
        }

        // 2. Loop Radial Trigger (Control+Shift or configured modifier + key)
        if type == .flagsChanged && cfg.loopRadialEnabled {
            let flags = event.flags
            let triggered: Bool
            switch cfg.loopTriggerKey {
            case .option:
                triggered = flags.contains(.maskAlternate) && flags.contains(.maskControl)
            case .control:
                triggered = flags.contains(.maskControl) && flags.contains(.maskShift)
            case .commandShift:
                triggered = flags.contains(.maskCommand) && flags.contains(.maskShift) && flags.contains(.maskAlternate)
            }

            if triggered && !isLoop {
                let cursor = NSEvent.mouseLocation
                lock.lock()
                loopActive = true
                loopOrigin = cursor
                lastLoopPreset = "maximize"
                lock.unlock()
                let res = Self.resolveRadialPreset(origin: cursor, cursor: cursor, extendedThirds: cfg.extendedThirdsRing)
                let cb = onLoopSessionUpdated
                DispatchQueue.main.async { cb?(cursor, cursor, res) }
            } else if !triggered && isLoop {
                lock.lock()
                loopActive = false
                let chosen = lastLoopPreset
                lock.unlock()
                let cb = onLoopSessionCommitted
                DispatchQueue.main.async { cb?(chosen) }
            }
        }

        if type == .mouseMoved && isLoop {
            let cursor = NSEvent.mouseLocation
            let res = Self.resolveRadialPreset(origin: origin, cursor: cursor, extendedThirds: cfg.extendedThirdsRing)
            lock.lock()
            lastLoopPreset = res.preset
            lock.unlock()
            let cb = onLoopSessionUpdated
            DispatchQueue.main.async { cb?(origin, cursor, res) }
        }

        return Unmanaged.passUnretained(event)
    }

    public func estimatedMemoryBytes() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return 32_768 + cachedThumbnailBytes
    }

    public func teardown() {
        stopEventTap()
        GlobalEventTapHub.shared.unregister(owner: Self.ownerID)
        DemandDrivenScheduler.shared.unregister(owner: Self.ownerID)
        lock.lock()
        cachedThumbnailBytes = 0
        lock.unlock()
    }
}
