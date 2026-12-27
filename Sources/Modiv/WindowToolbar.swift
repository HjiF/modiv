import AppKit
import Combine
import ModivCore
import SwiftUI

extension NSToolbarItem.Identifier {
    static let modivBrand = NSToolbarItem.Identifier("app.ezbuilder.modiv.toolbar.brand")
    static let modivActions = NSToolbarItem.Identifier("app.ezbuilder.modiv.toolbar.actions")
}

/// macOS 26 Tahoe 스타일 미니멀 통합 타이틀바 컨트롤러.
/// 좌측 신호등과 세로 정중앙 정렬되며 브랜드·현재 위치 브레드크럼과 우측 빠른 전환 제어만 간결히 배치한다.
@MainActor final class ModivTitlebarController: NSObject, NSToolbarDelegate {
    private let host: PluginHost
    private let appState: ModivAppState
    private let onOpenPalette: () -> Void
    private let toolbar: NSToolbar

    private var brandHosting: NSHostingView<HubTitlebarBrandView>?
    private var actionsHosting: NSHostingView<HubTitlebarActionsView>?
    private var lastTier: ToolbarTier
    private var lastLang: ResolvedLanguage
    private var cancellables: Set<AnyCancellable> = []

    init(host: PluginHost, appState: ModivAppState, onOpenPalette: @escaping () -> Void) {
        self.host = host
        self.appState = appState
        self.onOpenPalette = onOpenPalette
        self.toolbar = NSToolbar(identifier: "ModivUnifiedToolbarV3")
        self.lastTier = appState.toolbarTier
        self.lastLang = appState.lang
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.showsBaselineSeparator = false
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false

        // 창 크기 티어·언어 변경 시에만 툴바 폭 동기화 (탭/모듈 전환 시 validateVisibleItems 호출 금지 → 깜박임 0)
        appState.$windowWidth
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncLayoutIfNeeded() }
            .store(in: &cancellables)

        appState.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncLayoutIfNeeded(force: true) }
            .store(in: &cancellables)
    }

    func attach(to window: NSWindow) {
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        syncLayoutIfNeeded(force: true)
    }

    func syncLayoutIfNeeded(force: Bool = false) {
        let tier = appState.toolbarTier
        let lang = appState.lang
        guard force || tier != lastTier || lang != lastLang else { return }
        lastTier = tier
        lastLang = lang

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let views: [NSView?] = [self.brandHosting, self.actionsHosting]
            for view in views.compactMap({ $0 }) {
                view.invalidateIntrinsicContentSize()
                view.layoutSubtreeIfNeeded()
                let fit = view.fittingSize
                view.frame = CGRect(origin: .zero, size: CGSize(width: max(36, fit.width), height: 36))
            }
            self.toolbar.validateVisibleItems()
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.modivBrand, .flexibleSpace, .modivActions]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.modivBrand, .modivActions, .flexibleSpace]
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.isBordered = false
        switch itemIdentifier {
        case .modivBrand:
            let hosting = makeHostedView(HubTitlebarBrandView(host: host, appState: appState))
            brandHosting = hosting
            item.view = hosting
            return item
        case .modivActions:
            let hosting = makeHostedView(
                HubTitlebarActionsView(host: host, appState: appState, onOpenPalette: onOpenPalette)
            )
            actionsHosting = hosting
            item.view = hosting
            return item
        default:
            return nil
        }
    }

    private func makeHostedView<V: View>(_ root: V) -> NSHostingView<V> {
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hosting.heightAnchor.constraint(equalToConstant: 36).isActive = true
        let fit = hosting.fittingSize
        hosting.frame = CGRect(origin: .zero, size: CGSize(width: max(36, fit.width), height: 36))
        return hosting
    }
}

private struct HubTitlebarBrandView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var breadcrumb: String {
        if appState.selectedTab == .modules,
           let rec = host.installedPlugins[appState.activePluginID] {
            return L10n.localizedModuleMeta(id: rec.id, lang: appState.lang, fallback: rec.manifest).name
        }
        return appState.selectedTab.title(lang: appState.lang)
    }

    var body: some View {
        HStack(spacing: 8) {
            if appState.windowWidth >= 760 {
                Tool("sidebar.left", appState.t("sidebar.toggle"), side: 28) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        appState.sidebarVisible.toggle()
                    }
                }
            }
            ModivMark(size: 21)
            Text("Modiv")
                .font(M.Fonts.heading)
                .tracking(-0.3)
                .lineLimit(1)
                .fixedSize()
            if appState.windowWidth >= 700 {
                Glyph("chevron.right", 10)
                    .foregroundStyle(M.quiet)
                Text(breadcrumb)
                    .font(M.Fonts.title)
                    .foregroundStyle(M.sub)
                    .lineLimit(1)
                    .frame(minWidth: 160, alignment: .leading)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 36)
        .transaction { $0.animation = nil }
        .foregroundStyle(M.ink)
        .environment(\.colorScheme, appState.resolvedColorScheme)
    }
}

private struct HubTitlebarActionsView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let onOpenPalette: () -> Void

    var body: some View {
        let compact = appState.toolbarTier == .compact
        let hasBadge = appState.unreadAnnouncementCount > 0 || appState.hasAvailableAppUpdate
        HStack(spacing: 6) {
            Button {
                appState.showCommunityCenter = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Glyph(hasBadge ? "bell.badge.fill" : "bell", 12.5)
                        .foregroundStyle(hasBadge ? M.accent : M.ink)
                        .frame(width: 28, height: 28)
                        .background(M.over, in: M.shape(9))
                }
            }
            .buttonStyle(.plain)
            .help(appState.t("community.center_title"))

            Menu {
                Button {
                    appState.setLanguage(.system, host: host)
                } label: {
                    if appState.language == .system {
                        Label(AppLanguage.system.menuTitle(in: appState.lang), systemImage: "checkmark")
                    } else {
                        Text(AppLanguage.system.menuTitle(in: appState.lang))
                    }
                }
                Divider()
                ForEach(AppLanguage.selectableExplicit) { option in
                    Button {
                        appState.setLanguage(option, host: host)
                    } label: {
                        if appState.language == option {
                            Label(option.menuTitle(in: appState.lang), systemImage: "checkmark")
                        } else {
                            Text(option.menuTitle(in: appState.lang))
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Glyph("globe", 11).foregroundStyle(M.sub)
                    Text(appState.lang.shortLabel)
                        .font(M.Fonts.small)
                        .foregroundStyle(M.ink)
                }
                .padding(.horizontal, 7)
                .frame(height: 28)
                .background(M.over, in: M.shape(9))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(appState.t("settings.language"))

            if appState.isTogglingDarkMode {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .frame(width: 28, height: 28)
            } else {
                Tool(
                    appState.resolvedColorScheme == .dark ? "sun.max.fill" : "moon.fill",
                    appState.resolvedColorScheme == .dark ? appState.t("settings.theme_light") : appState.t("settings.theme_dark"),
                    side: 28
                ) {
                    appState.toggleLightDark()
                }
            }

            Button {
                onOpenPalette()
            } label: {
                if compact {
                    Glyph("magnifyingglass", 12)
                        .foregroundStyle(M.ink)
                        .frame(width: 28, height: 28)
                        .background(M.over, in: M.shape(9))
                } else {
                    HStack(spacing: 5) {
                        Glyph("magnifyingglass", 12).foregroundStyle(M.sub)
                        Text(appState.t("common.search"))
                            .font(M.Fonts.label)
                            .foregroundStyle(M.sub)
                            .lineLimit(1)
                            .fixedSize()
                        KeyCap(label: "⌘K")
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(M.over, in: M.shape(9))
                    .fixedSize()
                }
            }
            .buttonStyle(.plain)
            .help("Command Palette (⌘K)")
        }
        .padding(.horizontal, 4)
        .frame(height: 36)
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(M.ink)
        .environment(\.colorScheme, appState.resolvedColorScheme)
    }
}
