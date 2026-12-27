import AppKit
import ModivCore
import SwiftUI

public enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public func label(lang: ResolvedLanguage) -> String {
        switch self {
        case .system: return L10n.t("settings.theme_system", lang: lang)
        case .light: return L10n.t("settings.theme_light", lang: lang)
        case .dark: return L10n.t("settings.theme_dark", lang: lang)
        }
    }
}

public enum HubTab: String, CaseIterable, Identifiable {
    case home
    case modules
    case marketplace
    case aiStudio
    case vault
    case settings

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .home: return "house.fill"
        case .modules: return "square.grid.2x2.fill"
        case .marketplace: return "bag.fill"
        case .aiStudio: return "sparkles"
        case .vault: return "gauge.with.dots.needle.33percent"
        case .settings: return "gearshape.fill"
        }
    }

    public func title(lang: ResolvedLanguage) -> String {
        switch self {
        case .home: return L10n.t("tab.home", lang: lang)
        case .modules: return L10n.t("tab.modules", lang: lang)
        case .marketplace: return L10n.t("tab.marketplace", lang: lang)
        case .aiStudio: return L10n.t("tab.ai_studio", lang: lang)
        case .vault: return L10n.t("tab.monitor", lang: lang)
        case .settings: return L10n.t("tab.settings", lang: lang)
        }
    }
}

public enum ToolbarTier: Equatable {
    case compact
    case medium
    case wide
}

@MainActor public final class ModivAppState: ObservableObject {
    @Published public var selectedTab: HubTab = .home
    @Published public var sidebarVisible: Bool = true
    @Published public var appearanceMode: AppearanceMode = .system {
        didSet { onAppearanceChanged?(appearanceMode) }
    }
    @Published public var language: AppLanguage = .system
    @Published public var savingMemory: Bool = false
    @Published public var showPermissionOnboarding: Bool = false
    @Published public var pendingPermissionRestart: Bool = false
    @Published public var activePluginID: String = OfficialCatalog.clipboardID
    @Published public var marketplaceRegistryURL: String = ""
    @Published public var selectedAIProvider: AIProviderKind = .auto
    @Published public var windowWidth: CGFloat = 1280
    @Published public var windowHeight: CGFloat = 800
    @Published public var toastMessage: String?
    @Published public var toastActionLabel: String?
    public var toastAction: (() -> Void)?
    private var toastTask: Task<Void, Never>?

    public var onAppearanceChanged: ((AppearanceMode) -> Void)?

    public init() {}

    public var toolbarTier: ToolbarTier {
        if windowWidth < 820 { return .compact }
        if windowWidth < 1060 { return .medium }
        return .wide
    }

    public func updateWindowSize(width: CGFloat, height: CGFloat) {
        let clampedW = max(320, width)
        let clampedH = max(320, height)
        if abs(windowWidth - clampedW) >= 1 {
            windowWidth = clampedW
        }
        if abs(windowHeight - clampedH) >= 1 {
            windowHeight = clampedH
        }
    }

    public var lang: ResolvedLanguage {
        language.resolved()
    }

    public func t(_ key: String) -> String {
        L10n.t(key, lang: lang)
    }

    public func toggleLanguage(host: PluginHost) {
        let next: AppLanguage = (lang == .ko) ? .en : .ko
        language = next
        host.setLanguage(next)
    }

    public func setLanguage(_ next: AppLanguage, host: PluginHost) {
        language = next
        host.setLanguage(next)
    }

    public var resolvedColorScheme: ColorScheme {
        switch appearanceMode {
        case .light: return .light
        case .dark: return .dark
        case .system:
            let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? .dark : .light
        }
    }

    public var nsAppearance: NSAppearance? {
        switch appearanceMode {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    public func toggleLightDark() {
        appearanceMode = (resolvedColorScheme == .dark) ? .light : .dark
    }

    public func showToast(_ message: String, actionLabel: String? = nil, action: (() -> Void)? = nil) {
        toastTask?.cancel()
        toastMessage = message
        toastActionLabel = actionLabel
        toastAction = action
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                self?.toastMessage = nil
                self?.toastActionLabel = nil
                self?.toastAction = nil
            }
        }
    }

    public func dismissToast() {
        toastTask?.cancel()
        toastMessage = nil
        toastActionLabel = nil
        toastAction = nil
    }
}
