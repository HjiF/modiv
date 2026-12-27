import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

@MainActor final class CommandPaletteController: NSObject, NSWindowDelegate {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        var onCancel: () -> Void = {}
        override func cancelOperation(_ sender: Any?) { onCancel() }
    }

    private var panel: Panel?
    var isShown: Bool { panel?.isVisible == true }

    func toggle(
        host: PluginHost,
        appState: ModivAppState,
        onCopyPlain: @escaping (String) -> Void
    ) {
        if isShown {
            close()
        } else {
            show(host: host, appState: appState, onCopyPlain: onCopyPlain)
        }
    }

    func show(
        host: PluginHost,
        appState: ModivAppState,
        onCopyPlain: @escaping (String) -> Void
    ) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        let width: CGFloat = 620
        let height: CGFloat = 420
        let rect = CGRect(
            x: (area.midX - width / 2).rounded(),
            y: (area.midY - height / 2 + 60).rounded(),
            width: width,
            height: height
        )

        let p: Panel
        if let existing = panel {
            p = existing
            p.setFrame(rect, display: true)
        } else {
            p = Panel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.title = "Modiv Command Palette"
            p.isReleasedWhenClosed = false
            p.isFloatingPanel = true
            p.level = .floating
            p.collectionBehavior = [.moveToActiveSpace, .ignoresCycle, .transient]
            p.hidesOnDeactivate = false
            p.animationBehavior = .none
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.onCancel = { [weak self] in self?.close() }
            p.delegate = self
            panel = p
        }

        p.appearance = appState.nsAppearance

        let view = CommandPaletteView(
            host: host,
            appState: appState,
            onCopyPlain: onCopyPlain,
            onClose: { [weak self] in self?.close() }
        )
        .frame(width: width, height: height)

        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        p.contentView = hosting
        p.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let old = notification.object as? Panel, panel === old else { return }
        close()
    }

    func close() {
        guard let p = panel else { return }
        panel = nil
        p.delegate = nil
        p.orderOut(nil)
        p.contentView = nil
        p.close()
    }
}

struct CommandPaletteView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    var initialQuery: String = ""
    var onCopyPlain: (String) -> Void = { _ in }
    var onClose: () -> Void = {}

    @State private var query: String
    @State private var selectedIndex: Int = 0
    @State private var feedbackMessage: String?

    init(
        host: PluginHost,
        appState: ModivAppState,
        initialQuery: String = "",
        onCopyPlain: @escaping (String) -> Void = { _ in },
        onClose: @escaping () -> Void = {}
    ) {
        self.host = host
        self.appState = appState
        self.initialQuery = initialQuery
        self.onCopyPlain = onCopyPlain
        self.onClose = onClose
        _query = State(initialValue: initialQuery)
    }

    private var isKo: Bool { appState.lang == .ko }

    private var items: [CommandPaletteItem] {
        host.commandPaletteItems(query: query)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ModivMark(size: 20)
                Field(hint: isKo ? "명령, 플러그인, 클립보드 기록 검색..." : "Search commands, modules, clipboard...", value: $query)
                KeyCap(label: "Esc")
            }

            if let feedbackMessage {
                HStack(spacing: 6) {
                    Glyph("checkmark.circle.fill", 12).foregroundStyle(M.ok)
                    Text(feedbackMessage)
                        .font(M.Fonts.label)
                        .foregroundStyle(M.ok)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(M.ok.opacity(0.11), in: M.shape(10))
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 5) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        let selected = idx == selectedIndex
                        Button {
                            selectedIndex = idx
                            execute(item)
                        } label: {
                            HStack(spacing: 12) {
                                Glyph(item.iconSymbol, 15)
                                    .foregroundStyle(selected ? M.accent : M.sub)
                                    .frame(width: 28, height: 28)
                                    .background(selected ? M.accent.opacity(0.14) : M.cell, in: M.shape(8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(M.Fonts.title)
                                        .foregroundStyle(M.ink)
                                        .lineLimit(1)
                                    Text(item.subtitle)
                                        .font(M.Fonts.caption)
                                        .foregroundStyle(M.sub)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if let pluginID = item.pluginID {
                                    Text(pluginID)
                                        .font(M.Fonts.mono(10))
                                        .foregroundStyle(M.quiet)
                                }
                                if selected {
                                    KeyCap(label: "⏎")
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(selected ? M.wash : M.cell.opacity(0.6), in: M.shape(12))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    KeyCap(label: "↑↓")
                    Text(isKo ? "이동" : "Move").font(M.Fonts.caption).foregroundStyle(M.sub)
                }
                HStack(spacing: 5) {
                    KeyCap(label: "⏎")
                    Text(isKo ? "실행" : "Run").font(M.Fonts.caption).foregroundStyle(M.sub)
                }
                HStack(spacing: 5) {
                    KeyCap(label: "Esc")
                    Text(isKo ? "닫기" : "Close").font(M.Fonts.caption).foregroundStyle(M.sub)
                }
                Spacer()
                Text(isKo ? "항목 \(items.count)개" : "\(items.count) items")
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.sub)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .crystal(.floating, 24)
        .clipShape(M.shape(24))
        .foregroundStyle(M.ink)
        .environment(\.colorScheme, appState.resolvedColorScheme)
        .environment(\.savingMemory, appState.savingMemory)
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            if !items.isEmpty { selectedIndex = max(0, selectedIndex - 1) }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if !items.isEmpty { selectedIndex = min(items.count - 1, selectedIndex + 1) }
            return .handled
        }
        .onKeyPress(.return) {
            if items.indices.contains(selectedIndex) {
                execute(items[selectedIndex])
            }
            return .handled
        }
        .onExitCommand { onClose() }
    }

    private func execute(_ item: CommandPaletteItem) {
        switch item.actionID {
        case "toggle_pure_paste":
            host.togglePurePaste()
            feedbackMessage = host.purePasteEnabled
                ? (isKo ? "Pure Paste 켜짐" : "Pure Paste enabled")
                : (isKo ? "Pure Paste 꺼짐" : "Pure Paste disabled")
        case "toggle_dark_mode":
            let res = NativeBrokerHub.shared.system.toggle(key: "dark_mode")
            let dark = (res["value"] as? Bool) ?? (appState.resolvedColorScheme != .dark)
            appState.appearanceMode = dark ? .dark : .light
            feedbackMessage = dark
                ? (isKo ? "다크 모드로 전환됨" : "Switched to Dark Mode")
                : (isKo ? "라이트 모드로 전환됨" : "Switched to Light Mode")
        case "toggle_keep_awake":
            let res = NativeBrokerHub.shared.system.toggle(key: "keep_awake")
            let on = (res["value"] as? Bool) == true
            feedbackMessage = on
                ? (isKo ? "잠자기 방지 켜짐" : "Keep Awake enabled")
                : (isKo ? "잠자기 방지 꺼짐" : "Keep Awake disabled")
        case "toggle_hide_desktop":
            let res = NativeBrokerHub.shared.system.toggle(key: "hide_desktop")
            let hidden = (res["value"] as? Bool) == true
            feedbackMessage = hidden
                ? (isKo ? "바탕화면 아이콘 숨김됨" : "Desktop icons hidden")
                : (isKo ? "바탕화면 아이콘 복원됨" : "Desktop icons restored")
        case "open_plugin":
            if let pluginID = item.pluginID {
                appState.activePluginID = pluginID
                appState.selectedTab = .modules
                onClose()
            }
        case "refresh_vault_audit":
            host.refreshVaultAudit()
            feedbackMessage = isKo ? "볼트 무결성 감사 갱신 완료" : "Vault integrity audit refreshed"
        case "install_plugin":
            if let pluginID = item.pluginID {
                _ = try? host.installFromMarketplace(pluginID: pluginID)
                feedbackMessage = isKo ? "\(pluginID) 설치 완료" : "Installed \(pluginID)"
            }
        case "purge_plugin":
            if let pluginID = item.pluginID {
                _ = try? host.purgePlugin(pluginID: pluginID, backupBeforeDelete: false)
                feedbackMessage = isKo ? "\(pluginID) 0-Byte 삭제 완료" : "Purged \(pluginID) (0 Bytes)"
            }
        default:
            if let pluginID = item.pluginID {
                if item.actionID == "copy_item", let text = item.payload["text"]?.stringValue {
                    onCopyPlain(text)
                }
                _ = try? host.dispatchAction(
                    pluginID: pluginID,
                    actionID: item.actionID,
                    payload: item.payload,
                    surface: .commandBar
                )
                feedbackMessage = isKo ? "\(item.title) 실행됨" : "Ran \(item.title)"
            }
        }
    }
}
