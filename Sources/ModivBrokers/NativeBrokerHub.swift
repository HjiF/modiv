import Foundation

/// macOS 저수준 프레임워크 12종 플래그십 통합 온디맨드 브로커 허브.
/// 모든 프로퍼티는 각 도메인 브로커의 `shared` 싱글턴과 동일 인스턴스를 가리킨다.
public final class NativeBrokerHub: @unchecked Sendable {
    public static let shared = NativeBrokerHub()

    // #1 Clipboard Pro
    public let clipboard: ClipboardProBroker
    // #2 System Monitor & Privacy
    public let telemetry: MachTelemetryBroker
    public let privacy: HardwarePrivacyMonitor
    // #3 Deep Cleaner & Disk Map
    public let cleaner: CleanerAuditBroker
    public let diskMap: DiskMapScanner
    // #4 Capture, OCR & Media Optimizer
    public let capture: VisionCaptureBroker
    public let mediaOptimizer: MediaOptimizerBroker
    // #5 Notch Hub, Drop Shelf & MenuBar Manager
    public let shelf: NotchShelfBroker
    public let menuBar: MenuBarManagerBroker
    // #6 Display & DDC Pro
    public let display: DisplayBroker
    public let displayDDC: DisplayDDCAdapter
    // #7 Audio Mixer & AirPods Guard
    public let audio: AudioBroker
    public let audioProcessTap: AudioProcessTapEngine
    // #8 Battery Guard & Power
    public let power: PowerBroker
    // #9 Window Studio & Live Switcher
    public let window: WindowBroker
    public let windowSwitcher: WindowSwitcherEngine
    // #10 Calendar, MeetingBar & Soundscape
    public let calendar: CalendarFocusBroker
    public let soundscape: SoundscapeEngine
    // #11 Input & Pointer Precision
    public let input: InputSourceBroker
    public let pointerInertia: PointerInertiaEngine
    // #12 DevOps Local Control & Docker
    public let devOps: DevOpsBroker
    public let docker: DockerSocketClient
    // #13 MX Master Pro & HID++ 2.0 (Logi Options+ Replacement)
    public let logiHID: LogitechHIDPPBroker
    public let mxMouse: MXPointerScrollEngine
    // #14 ~ #26 Wave 1-4 Global Flagships
    public let autoFolder: AutoFolderBroker
    public let expander: TextExpanderBroker
    public let soulver: SmartMathEngine
    public let presenter: PresenterOverlayBroker
    public let wellness: WellnessStudioBroker
    public let timeTrack: TimeTrackerBroker
    public let netGuard: NetGuardBroker
    public let linkRouter: LinkRouterBroker
    public let pdfStudio: PDFStudioBroker
    public let mediaConv: MediaArchiveBroker
    public let popActions: PopActionsBroker
    public let voiceNote: VoiceNoteBroker
    public let dialogJump: DialogJumpBroker
    // Built-in Host Quick Toggles
    public let system: SystemToggleBroker

    public init() {
        self.clipboard = ClipboardProBroker.shared
        self.telemetry = MachTelemetryBroker.shared
        self.privacy = HardwarePrivacyMonitor.shared
        self.cleaner = CleanerAuditBroker.shared
        self.diskMap = DiskMapScanner.shared
        self.capture = VisionCaptureBroker.shared
        self.mediaOptimizer = MediaOptimizerBroker.shared
        self.shelf = NotchShelfBroker.shared
        self.menuBar = MenuBarManagerBroker.shared
        self.display = DisplayBroker.shared
        self.displayDDC = DisplayDDCAdapter.shared
        self.audio = AudioBroker.shared
        self.audioProcessTap = AudioProcessTapEngine.shared
        self.power = PowerBroker.shared
        self.window = WindowBroker.shared
        self.windowSwitcher = WindowSwitcherEngine.shared
        self.calendar = CalendarFocusBroker.shared
        self.soundscape = SoundscapeEngine.shared
        self.input = InputSourceBroker.shared
        self.pointerInertia = PointerInertiaEngine.shared
        self.devOps = DevOpsBroker.shared
        self.docker = DockerSocketClient.shared
        self.logiHID = LogitechHIDPPBroker.shared
        self.mxMouse = MXPointerScrollEngine.shared
        self.autoFolder = AutoFolderBroker.shared
        self.expander = TextExpanderBroker.shared
        self.soulver = SmartMathEngine.shared
        self.presenter = PresenterOverlayBroker.shared
        self.wellness = WellnessStudioBroker.shared
        self.timeTrack = TimeTrackerBroker.shared
        self.netGuard = NetGuardBroker.shared
        self.linkRouter = LinkRouterBroker.shared
        self.pdfStudio = PDFStudioBroker.shared
        self.mediaConv = MediaArchiveBroker.shared
        self.popActions = PopActionsBroker.shared
        self.voiceNote = VoiceNoteBroker.shared
        self.dialogJump = DialogJumpBroker.shared
        self.system = SystemToggleBroker(powerBroker: PowerBroker.shared)
    }

    /// 현재 Modiv 프로세스의 실제 phys_footprint(바이트) 조회
    public func hostFootprintBytes() -> UInt64 {
        telemetry.hostFootprintBytes()
    }

    /// 통합 명령 라우터 (Capability-Gated 샌드박스 브리지 및 호환 테스트 진입점)
    public func execute(command: String, arguments: [String: String] = [:]) -> [String: Any] {
        if command.hasPrefix("telemetry.") {
            return telemetry.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("audio.") {
            return audio.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("display.") {
            return display.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("window.") {
            return window.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("power.") {
            return power.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("capture.") {
            return capture.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("input.") {
            return input.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("system.") {
            return system.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("cleaner.") {
            return cleaner.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("devports.") || command.hasPrefix("aiquota.") {
            return devOps.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("mxmouse.") {
            return mxMouse.execute(command: command, arguments: arguments)
        }
        if command.hasPrefix("autofolder.") { return autoFolder.execute(command: command, arguments: arguments) }
        if command.hasPrefix("expander.") { return expander.execute(command: command, arguments: arguments) }
        if command.hasPrefix("soulver.") { return soulver.execute(command: command, arguments: arguments) }
        if command.hasPrefix("presenter.") { return presenter.execute(command: command, arguments: arguments) }
        if command.hasPrefix("wellness.") { return wellness.execute(command: command, arguments: arguments) }
        if command.hasPrefix("timetrack.") { return timeTrack.execute(command: command, arguments: arguments) }
        if command.hasPrefix("netguard.") { return netGuard.execute(command: command, arguments: arguments) }
        if command.hasPrefix("linkrouter.") { return linkRouter.execute(command: command, arguments: arguments) }
        if command.hasPrefix("pdfstudio.") { return pdfStudio.execute(command: command, arguments: arguments) }
        if command.hasPrefix("mediaconv.") { return mediaConv.execute(command: command, arguments: arguments) }
        if command.hasPrefix("popactions.") { return popActions.execute(command: command, arguments: arguments) }
        if command.hasPrefix("voicenote.") { return voiceNote.execute(command: command, arguments: arguments) }
        if command.hasPrefix("dialogjump.") { return dialogJump.execute(command: command, arguments: arguments) }
        if command.hasPrefix("transfer.") {
            return executeTransferCommand(command)
        }
        if command.hasPrefix("menubar.") {
            return executeMenuBarCommand(command)
        }
        if command.hasPrefix("shelf.") {
            return executeShelfCommand(command)
        }
        if command.hasPrefix("meeting.") {
            return executeMeetingCommand(command)
        }
        if command.hasPrefix("clipboard.") {
            return [
                "ok": true,
                "count": clipboard.totalCount(),
                "pure_paste": clipboard.purePasteDefault
            ]
        }
        return ["ok": false, "error": "unknown_broker_command", "command": command]
    }

    private func executeTransferCommand(_ command: String) -> [String: Any] {
        let interfaces = shelf.lanInterfaces()
        let primary = interfaces.first?.ipAddress ?? "127.0.0.1"
        let mapped: [[String: Any]] = interfaces.enumerated().map { idx, iface in
            ["name": iface.interfaceName, "address": iface.ipAddress, "is_primary": idx == 0]
        }
        return [
            "ok": true,
            "command": command,
            "primary_ip": primary,
            "interfaces": mapped
        ]
    }

    private func executeMenuBarCommand(_ command: String) -> [String: Any] {
        let geo = menuBar.measureNotchGeometry()
        return [
            "ok": true,
            "command": command,
            "has_notch": geo.hasNotch,
            "left_safe_width": Int(geo.leftSafeWidth.rounded()),
            "right_safe_width": Int(geo.rightSafeWidth.rounded()),
            "screen_width": Int(geo.screenWidth.rounded())
        ]
    }

    private func executeShelfCommand(_ command: String) -> [String: Any] {
        switch command {
        case "shelf.clear":
            shelf.clearItems()
            return ["ok": true, "count": 0]
        default:
            let items = shelf.itemsSnapshot()
            return ["ok": true, "count": items.count, "total_bytes": shelf.totalReferencedBytes()]
        }
    }

    private func executeMeetingCommand(_ command: String) -> [String: Any] {
        let events = calendar.fetchUpcomingEvents(hoursAhead: 24)
        return [
            "ok": true,
            "command": command,
            "authorized": calendar.isCalendarAuthorized(),
            "upcoming_count": events.count
        ]
    }
}
