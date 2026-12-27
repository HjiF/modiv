import AppKit
import ModivBrokers
import ModivCore
import SwiftUI
@preconcurrency import UserNotifications

@main struct ModivEntry {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if args.count > 1 && ["--smoke", "--screens", "--icon", "--ram-check", "--live-capture", "--cli"].contains(args[1]) {
            do {
                try Diagnostics.run(args)
            } catch {
                fputs("Modiv 진단 실패: \(error)\n", stderr)
                exit(1)
            }
            return
        }

        let app = NSApplication.shared
        let delegate = ModivAppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class ModivAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var host: PluginHost!
    private let appState = ModivAppState()
    private let systemBroker = SystemBroker()
    private var statusItem: ModivStatusItem?
    private let popoverController = MenuBarPopoverController()
    private let paletteController = CommandPaletteController()
    private var hubWindow: NSWindow?
    private var titlebarController: ModivTitlebarController?
    private var keyMonitor: Any?
    private var tickTimer: Timer?
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            host = try PluginHost(autoRestore: false)
            FlagshipStudioRouter.shared.wireHost(host)
            host.onSystemToggle = { [weak self] key, enabled in
                _ = self?.systemBroker.handleSystemToggle(key: key, enabled: enabled)
            }
            host.onCopyToClipboard = { text in
                ClipboardProBroker.shared.copyPlainString(text)
            }
            host.onPlaySound = { soundName in
                if let snd = NSSound(named: NSSound.Name(soundName)) {
                    snd.stop()
                    snd.play()
                } else {
                    NSSound.beep()
                }
            }
            host.onNotify = { [weak self] title, message in
                if let snd = NSSound(named: NSSound.Name("Glass")) {
                    snd.stop()
                    snd.play()
                }
                self?.appState.showToast("\(title) · \(message)")
                self?.deliverMacNotification(title: title, body: message)
            }
            host.restoreOrBootstrap()
            appState.language = host.language
            host.setLanguage(appState.language)
            host.refreshMenuBarBadge()
            Task { @MainActor [weak self] in
                guard let self else { return }
                let updatedCount = await self.host.checkForUpdates(includeRemote: false)
                if updatedCount > 0 && self.host.autoUpdateEnabled {
                    _ = self.host.updateAllPlugins()
                }
            }
        } catch {
            fputs("PluginHost 초기화 실패: \(error)\n", stderr)
            NSApp.terminate(nil)
            return
        }

        appState.onAppearanceChanged = { [weak self] mode in
            self?.applyAppearance(mode)
        }

        statusItem = ModivStatusItem(target: self, action: #selector(handleStatusClick(_:)))

        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.host.tickTimers()
                self.statusItem?.update(badge: self.host.activeMenuBarBadge)
            }
        }
        // Apple Silicon E-코어 타이머 병합(전력·CPU 절감)
        timer.tolerance = 0.35
        tickTimer = timer

        let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        pressure.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.reclaimIdleMemory(releaseWindow: false)
            }
        }
        pressure.resume()
        memoryPressureSource = pressure

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "k" {
                self.togglePalette()
                return nil
            }
            return event
        }

        let onboardingDone = (try? host.vault.getKV(pluginID: "_host", key: "onboarding_permissions_done_v1")) == "true"
        let allGranted = PermissionCenter.shared.allStatuses().allSatisfy(\.isGranted)
        if allGranted && !onboardingDone {
            try? host.vault.setKV(pluginID: "_host", key: "onboarding_permissions_done_v1", value: "true")
        } else if !onboardingDone {
            appState.showPermissionOnboarding = true
        }

        openHub(tab: .home)
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
        host?.flushPendingStateWrites()
        FlagshipStudioRouter.shared.teardownAll()
        ClipboardProBroker.shared.stopMonitoring()
        OverlayPanelManager.shared.hideAll()
        DemandDrivenScheduler.shared.suspendAll()
        systemBroker.releaseAll()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        statusItem?.remove()
    }

    @objc private func handleStatusClick(_ sender: Any?) {
        guard let button = statusItem?.item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Modiv 허브 열기", action: #selector(menuOpenHub), keyEquivalent: "")
            menu.addItem(withTitle: "커맨드 팔레트 (⌘K)", action: #selector(menuOpenPalette), keyEquivalent: "k")
            menu.addItem(NSMenuItem.separator())
            menu.addItem(withTitle: "Modiv 종료", action: #selector(menuQuit), keyEquivalent: "q")
            for item in menu.items { item.target = self }
            statusItem?.item.menu = menu
            button.performClick(nil)
            statusItem?.item.menu = nil
            return
        }
        popoverController.toggle(
            at: button,
            host: host,
            appState: appState,
            onCopyPlain: { text in ClipboardProBroker.shared.copyPlainString(text) },
            onOpenHub: { [weak self] in self?.openHub(tab: .modules) },
            onOpenPalette: { [weak self] in self?.togglePalette() },
            onOpenSettings: { [weak self] in self?.openHub(tab: .settings) }
        )
    }

    @objc private func menuOpenHub() { openHub(tab: .modules) }
    @objc private func menuOpenPalette() { togglePalette() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func togglePalette() {
        paletteController.toggle(
            host: host,
            appState: appState,
            onCopyPlain: { text in ClipboardProBroker.shared.copyPlainString(text) }
        )
    }

    private func openHub(tab: HubTab) {
        appState.selectedTab = tab
        if hubWindow == nil {
            let maxSize = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
            let size = CGSize(width: min(1280, maxSize.width - 32), height: min(800, maxSize.height - 40))
            let w = NSWindow(
                contentRect: CGRect(origin: .zero, size: size),
                styleMask: [.titled, .miniaturizable, .resizable, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.title = "Modiv"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.titlebarSeparatorStyle = .none
            w.tabbingMode = .disallowed
            w.minSize = CGSize(width: 640, height: 480)
            w.backgroundColor = NSColor(M.ground)
            w.center()
            appState.updateWindowSize(width: size.width, height: size.height)

            let toolbarCtrl = ModivTitlebarController(
                host: host,
                appState: appState,
                onOpenPalette: { [weak self] in self?.togglePalette() }
            )
            toolbarCtrl.attach(to: w)
            titlebarController = toolbarCtrl

            let root = HubView(
                host: host,
                appState: appState,
                embedTopBar: false,
                onCopyPlain: { text in ClipboardProBroker.shared.copyPlainString(text) },
                onOpenPalette: { [weak self] in self?.togglePalette() }
            )
            let hosting = NSHostingView(rootView: root)
            hosting.sizingOptions = []
            hosting.safeAreaRegions = []
            w.contentView = hosting
            w.appearance = appState.nsAppearance
            hubWindow = w
        }

        NSApp.setActivationPolicy(.regular)
        hubWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowDidResize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === hubWindow else { return }
        let s = w.contentView?.bounds.size ?? w.contentLayoutRect.size
        appState.updateWindowSize(width: s.width, height: s.height)
        titlebarController?.syncLayoutIfNeeded()
    }

    func windowWillClose(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === hubWindow else { return }
        reclaimIdleMemory(releaseWindow: true)
        NSApp.setActivationPolicy(.accessory)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === hubWindow else { return }
        reclaimIdleMemory(releaseWindow: false)
    }

    private func reclaimIdleMemory(releaseWindow: Bool) {
        DemandDrivenScheduler.shared.setActiveForegroundOwner(nil)
        AppArtwork.shared.purge()
        Wallpaper.discard()
        OverlayPanelManager.shared.hideAll()
        host?.reclaimIdleMemory()
        if releaseWindow {
            hubWindow?.contentView = nil
            hubWindow = nil
            titlebarController = nil
        }
    }

    private func applyAppearance(_ mode: AppearanceMode) {
        let appearance = appState.nsAppearance
        NSApp.appearance = appearance
        hubWindow?.appearance = appearance
    }

    private func deliverMacNotification(title: String, body: String) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(req)
        }
    }
}
