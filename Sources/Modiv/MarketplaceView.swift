import AppKit
import ModivCore
import SwiftUI
import UniformTypeIdentifiers

struct MarketplaceView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    var availableWidth: CGFloat = 1040

    enum StoreTab: CaseIterable, Hashable {
        case flagships
        case installed
        case custom
    }

    @State private var searchQuery = ""
    @State private var selectedCategory = "__ALL__"
    @State private var activeTab: StoreTab = .flagships
    @State private var isDropTargeted = false
    @State private var detailEntry: MarketplaceEntry?

    private var isKo: Bool { appState.lang == .ko }
    private var allLabel: String { appState.t("common.all") }

    private var flagshipEntries: [MarketplaceEntry] {
        host.marketplaceEntries.filter { $0.isOfficial && $0.manifest.runtimeKind == .nativeFlagship }
    }

    private var customEntries: [MarketplaceEntry] {
        host.marketplaceEntries.filter { !$0.isOfficial || $0.manifest.runtimeKind != .nativeFlagship }
    }

    private var tabBaseEntries: [MarketplaceEntry] {
        switch activeTab {
        case .flagships:
            return flagshipEntries
        case .installed:
            return host.marketplaceEntries.filter { host.installedPlugins[$0.id] != nil }
        case .custom:
            return customEntries
        }
    }

    private var categories: [String] {
        var set = Set<String>()
        for entry in tabBaseEntries {
            let meta = L10n.localizedModuleMeta(id: entry.id, lang: appState.lang, fallback: entry.manifest)
            if !meta.category.isEmpty { set.insert(meta.category) }
        }
        return ["__ALL__"] + set.sorted()
    }

    private var filteredEntries: [MarketplaceEntry] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return tabBaseEntries.filter { entry in
            let meta = L10n.localizedModuleMeta(id: entry.id, lang: appState.lang, fallback: entry.manifest)
            let catOK = selectedCategory == "__ALL__" || meta.category == selectedCategory
            guard catOK else { return false }
            guard !q.isEmpty else { return true }
            let tagline = StoreCardCopy.tagline(for: entry.id, isKo: isKo, fallback: meta.subtitle).lowercased()
            return meta.name.lowercased().contains(q)
                || meta.subtitle.lowercased().contains(q)
                || tagline.contains(q)
                || entry.manifest.id.lowercased().contains(q)
                || entry.manifest.replacesApps.contains { $0.lowercased().contains(q) }
                || (entry.manifest.replacesOSS ?? []).contains { $0.lowercased().contains(q) }
                || entry.manifest.tags.contains { $0.lowercased().contains(q) }
        }
    }

    /// 스포트라이트 대표 플래그십(검색·필터 미적용 시 상단에 비주얼 히어로로 노출).
    private var spotlightEntry: MarketplaceEntry? {
        guard activeTab == .flagships,
              selectedCategory == "__ALL__",
              searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              innerWidth >= 680 else {
            return nil
        }
        return flagshipEntries.first(where: { $0.id == FlagshipCatalog.mxMouseID }) ?? flagshipEntries.first
    }

    private var hPad: CGFloat { availableWidth < 660 ? 14 : 24 }
    private var innerWidth: CGFloat { max(260, availableWidth - hPad * 2) }

    private var gridColumns: [GridItem] {
        if innerWidth < 560 {
            return [GridItem(.flexible(minimum: 0), spacing: 14)]
        }
        if innerWidth < 880 {
            return Array(repeating: GridItem(.flexible(minimum: 0), spacing: 14), count: 2)
        }
        return Array(repeating: GridItem(.flexible(minimum: 0), spacing: 16), count: 3)
    }

    var body: some View {
        let compactHeader = innerWidth < 740
        let currentCategories = categories
        let currentFiltered = filteredEntries
        let hero = spotlightEntry

        VStack(alignment: .leading, spacing: 12) {
            // 슬림 단일 헤더 바 (타이틀 + 탭 + 인라인 검색 + 핵심 액션)
            HStack(spacing: 10) {
                storeTabSegment

                if !compactHeader {
                    inlineSearchField
                        .frame(maxWidth: 260)
                }

                Spacer(minLength: 4)

                Tool("arrow.triangle.2.circlepath",
                     host.availableUpdates.isEmpty
                         ? (isKo ? "업데이트 확인" : "Check Updates")
                         : (isKo ? "업데이트 (\(host.availableUpdates.count))" : "Update (\(host.availableUpdates.count))"),
                     selected: !host.availableUpdates.isEmpty,
                     side: 30) {
                    if host.availableUpdates.isEmpty {
                        runUpdateCheck()
                    } else {
                        let n = host.updateAllPlugins()
                        appState.showToast(isKo ? "\(n)개 모듈 최신 버전으로 업데이트 완료" : "Updated \(n) tools")
                    }
                }

                Tool("square.and.arrow.up", appState.t("marketplace.upload_pkg"), side: 30) {
                    importPackageFromPanel()
                }

                Action("sparkles", isKo ? "AI 만들기" : "Create", kind: .primary) {
                    appState.selectedTab = .aiStudio
                }
            }

            if compactHeader {
                inlineSearchField
            }

            if currentCategories.count > 2 {
                categoryStrip(items: currentCategories)
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if let hero {
                        let heroMeta = L10n.localizedModuleMeta(id: hero.id, lang: appState.lang, fallback: hero.manifest)
                        StoreSpotlightHero(
                            entry: hero,
                            meta: heroMeta,
                            installed: host.installedPlugins[hero.id] != nil,
                            isKo: isKo,
                            onOpen: {
                                appState.activePluginID = hero.id
                                appState.selectedTab = .modules
                            },
                            onInstall: { installEntry(hero, name: heroMeta.name) },
                            onInspect: { detailEntry = hero }
                        )
                    }

                    if currentFiltered.isEmpty {
                        emptyStateView
                    } else {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(currentFiltered) { entry in
                                let installed = host.installedPlugins[entry.id] != nil
                                let meta = L10n.localizedModuleMeta(id: entry.id, lang: appState.lang, fallback: entry.manifest)
                                VisualStoreCard(
                                    entry: entry,
                                    meta: meta,
                                    installed: installed,
                                    lang: appState.lang,
                                    onOpen: {
                                        appState.activePluginID = entry.id
                                        appState.selectedTab = .modules
                                    },
                                    onInstall: { installEntry(entry, name: meta.name) },
                                    onRemove: { removeEntry(entry, name: meta.name) },
                                    onInspect: { detailEntry = entry }
                                )
                                .equatable()
                            }
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 2)
                    }
                }
                .padding(.bottom, 18)
            }
            .clipped()
        }
        .padding(.horizontal, hPad)
        .padding(.top, 0)
        .padding(.bottom, 10)
        .frame(maxWidth: 1120, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: activeTab) { _, _ in
            selectedCategory = "__ALL__"
        }
        .overlay {
            if isDropTargeted {
                M.shape(20)
                    .fill(M.wash)
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedPackages(providers)
        }
        .sheet(item: $detailEntry) { entry in
            ModuleDetailSheet(entry: entry, host: host, appState: appState) {
                detailEntry = nil
            }
        }
    }

    // MARK: - Subviews

    private var inlineSearchField: some View {
        HStack(spacing: 7) {
            Glyph("magnifyingglass", 12).foregroundStyle(M.quiet)
            TextField(isKo ? "기능·대체 앱 검색..." : "Search tools or apps...", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(M.Fonts.label)
                .foregroundStyle(M.ink)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Glyph("xmark.circle.fill", 12).foregroundStyle(M.quiet)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(M.card, in: Capsule())
    }

    private var storeTabSegment: some View {
        ModivSegmentedControl(items: StoreTab.allCases, selection: $activeTab) { tab in
            switch tab {
            case .flagships:
                return isKo ? "플래그십 \(flagshipEntries.count)" : "Flagships \(flagshipEntries.count)"
            case .installed:
                return "\(appState.t("marketplace.tab_installed")) \(host.installedPlugins.count)"
            case .custom:
                return "\(appState.t("marketplace.tab_custom")) \(customEntries.count)"
            }
        }
    }

    private func categoryStrip(items: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: \.self) { category in
                    let selected = selectedCategory == category
                    Button {
                        selectedCategory = category
                    } label: {
                        HStack(spacing: 5) {
                            if category != "__ALL__" {
                                Glyph(categoryIcon(category), 11)
                            }
                            Text(category == "__ALL__" ? allLabel : category)
                                .font(M.Fonts.small)
                                .fontWeight(selected ? .semibold : .medium)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 27)
                        .foregroundStyle(selected ? M.selectedInk : M.sub)
                        .background(selected ? M.selectedRow : M.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if activeTab == .custom && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            FlagshipEmptyState(
                icon: "sparkles",
                title: isKo ? "아직 등록된 커스텀 플러그인이 없습니다" : "No Custom Plugins Yet",
                subtitle: isKo
                    ? "AI·노코드 스튜디오에서 원하는 도구를 만들거나 .modivpkg 파일을 여기에 드래그하세요"
                    : "Create a custom module in AI Studio or drop a .modivpkg file here",
                actionTitle: appState.t("marketplace.create_with_ai"),
                actionIcon: "sparkles"
            ) {
                appState.selectedTab = .aiStudio
            }
        } else {
            FlagshipEmptyState(
                icon: "magnifyingglass",
                title: appState.t("marketplace.empty"),
                subtitle: isKo ? "다른 검색어나 필터를 선택해 보세요" : "Try a different keyword or filter"
            )
        }
    }

    private func categoryIcon(_ category: String) -> String {
        let lower = category.lowercased()
        if lower.contains("개발") || lower.contains("dev") { return "chevron.left.forwardslash.chevron.right" }
        if lower.contains("미디어") || lower.contains("media") || lower.contains("디자인") { return "viewfinder" }
        if lower.contains("생산") || lower.contains("prod") { return "bolt" }
        if lower.contains("시스템") || lower.contains("sys") { return "cpu" }
        if lower.contains("오디오") || lower.contains("audio") { return "speaker.wave.2" }
        if lower.contains("창") || lower.contains("win") { return "macwindow.on.rectangle" }
        if lower.contains("하드웨어") || lower.contains("hard") { return "display" }
        if lower.contains("입력") || lower.contains("input") { return "keyboard" }
        if lower.contains("협업") || lower.contains("collab") { return "calendar" }
        return "wrench.and.screwdriver"
    }

    private func runUpdateCheck() {
        Task { @MainActor in
            let count = await host.checkForUpdates(includeRemote: true)
            if count > 0 {
                if host.autoUpdateEnabled {
                    let applied = host.updateAllPlugins()
                    appState.showToast(isKo ? "\(applied)개 모듈 자동 업데이트 완료" : "Auto-updated \(applied) tools")
                } else {
                    appState.showToast(isKo ? "업데이트 가능한 모듈 \(count)개 발견" : "\(count) updates available")
                }
            } else {
                appState.showToast(isKo ? "설치된 모든 모듈이 최신 버전입니다" : "All installed tools are up to date")
            }
        }
    }

    private func installEntry(_ entry: MarketplaceEntry, name: String) {
        do {
            _ = try host.installFromMarketplace(pluginID: entry.id)
            appState.activePluginID = entry.id
            appState.showToast(
                "\(name) \(appState.t("common.installed"))",
                actionLabel: appState.t("common.open_now")
            ) {
                appState.activePluginID = entry.id
                appState.selectedTab = .modules
            }
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }

    private func removeEntry(_ entry: MarketplaceEntry, name: String) {
        do {
            let report = try host.purgePlugin(pluginID: entry.id, backupBeforeDelete: false)
            appState.showToast("\(name) · \(report.totalRemainingBytes) Bytes")
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }

    private func handleDroppedPackages(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            handled = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    do {
                        let pkg = try host.marketplace.importModivPkg(from: url)
                        let published = try host.publishToMarketplace(pkg)
                        activeTab = .custom
                        appState.showToast(published.entry.manifest.name)
                    } catch {
                        appState.showToast(error.localizedDescription)
                    }
                }
            }
        }
        return handled
    }

    private func importPackageFromPanel() {
        let panel = NSOpenPanel()
        panel.title = appState.t("marketplace.upload_pkg")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json, .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let pkg = try host.marketplace.importModivPkg(from: url)
            let published = try host.publishToMarketplace(pkg)
            activeTab = .custom
            appState.showToast(published.entry.manifest.name)
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }
}

// MARK: - Visual-First App Store Card (Bespoke Stage + 1-Line Plain Copy + 1 Clean CTA)

private struct VisualStoreCard: View, Equatable {
    let entry: MarketplaceEntry
    let meta: LocalizedModuleMeta
    let installed: Bool
    let lang: ResolvedLanguage
    let onOpen: () -> Void
    let onInstall: () -> Void
    let onRemove: () -> Void
    let onInspect: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var scheme

    static func == (lhs: VisualStoreCard, rhs: VisualStoreCard) -> Bool {
        lhs.entry.id == rhs.entry.id
            && lhs.entry.manifest.version == rhs.entry.manifest.version
            && lhs.installed == rhs.installed
            && lhs.lang == rhs.lang
    }

    private var isKo: Bool { lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 상단 124px: 모듈별 전용 미니 UI 비주얼 스테이지
            ZStack(alignment: .topLeading) {
                StoreCardVisualStage(manifest: entry.manifest, isKo: isKo, height: 124)

                // 대체 앱 1개만 은은한 글래스 태그로 표기 (배지 도배 제거)
                if let rep = StoreCardCopy.replacesShort(for: entry.manifest, isKo: isKo) {
                    Text(rep)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(M.ink.opacity(0.84))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(M.card.opacity(scheme == .dark ? 0.78 : 0.86), in: Capsule())
                        .padding(9)
                }

                // 설치된 카드에 마우스를 올렸을 때만 우상단 제거 아이콘 노출
                if installed && isHovered {
                    HStack {
                        Spacer()
                        Button(action: onRemove) {
                            Glyph("trash", 10.5)
                                .foregroundStyle(M.danger)
                                .frame(width: 24, height: 24)
                                .background(M.card.opacity(0.92), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                        .help(L10n.t("common.remove", lang: lang))
                    }
                    .transition(.opacity)
                }
            }

            // 하단 푸터: 타이틀 1줄 + 쉬운 한국어 설명 1줄 + App Store 스타일 단일 CTA 버튼
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(meta.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(M.ink)
                        .lineLimit(1)

                    Text(StoreCardCopy.tagline(for: entry.id, isKo: isKo, fallback: meta.subtitle))
                        .font(.system(size: 11.5))
                        .foregroundStyle(M.sub)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if installed {
                    Button(action: onOpen) {
                        Text(L10n.t("common.open", lang: lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(M.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 28)
                            .background(M.raised, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onInstall) {
                        Text(L10n.t("common.install", lang: lang))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isHovered ? .white : M.accent)
                            .padding(.horizontal, 14)
                            .frame(height: 28)
                            .background(isHovered ? M.primaryFill : M.accent.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(M.card)
        .clipShape(M.shape(18))
        .shadow(
            color: Color.black.opacity(scheme == .dark ? (isHovered ? 0.30 : 0.16) : (isHovered ? 0.095 : 0.05)),
            radius: isHovered ? 14 : 8,
            y: isHovered ? 5 : 2.5
        )
        .scaleEffect(isHovered ? 1.012 : 1.0)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { isHovered = $0 }
        .contentShape(M.shape(18))
        .onTapGesture(perform: onInspect)
        .contextMenu {
            if installed {
                Button(L10n.t("common.open", lang: lang), action: onOpen)
                Button(L10n.t("common.remove", lang: lang), role: .destructive, action: onRemove)
            } else {
                Button(L10n.t("common.install", lang: lang), action: onInstall)
            }
            Button(isKo ? "상세 정보 보기" : "Quick Look", action: onInspect)
        }
    }
}

// MARK: - Rich Visual Detail Quick-Look Sheet

private struct ModuleDetailSheet: View {
    let entry: MarketplaceEntry
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let onDismiss: () -> Void

    private var isKo: Bool { appState.lang == .ko }
    private var installed: Bool { host.installedPlugins[entry.id] != nil }

    var body: some View {
        let meta = L10n.localizedModuleMeta(id: entry.id, lang: appState.lang, fallback: entry.manifest)

        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .topTrailing) {
                StoreCardVisualStage(manifest: entry.manifest, isKo: isKo, height: 152)
                    .clipShape(M.shape(16))

                Tool("xmark", appState.t("common.close"), side: 28) { onDismiss() }
                    .padding(10)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(meta.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(M.ink)
                    Text(StoreCardCopy.tagline(for: entry.id, isKo: isKo, fallback: meta.subtitle))
                        .font(.system(size: 13.5))
                        .foregroundStyle(M.sub)
                }
                Spacer()
                StatusPill(
                    label: "v\(entry.manifest.version) · \(entry.manifest.scorecard.grade)",
                    tone: .accent
                )
            }

            if !entry.manifest.replacesApps.isEmpty || !(entry.manifest.replacesOSS ?? []).isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(appState.t("store.detail_replaces"))
                        .font(M.Fonts.small)
                        .foregroundStyle(M.sub)
                    FlagshipReplacesStrip(
                        replacesApps: entry.manifest.replacesApps,
                        replacesOSS: entry.manifest.replacesOSS ?? [],
                        annualSavingsUSD: entry.manifest.annualSavingsUSD,
                        lang: appState.lang
                    )
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(appState.t("store.detail_safety"))
                    .font(M.Fonts.small)
                    .foregroundStyle(M.sub)

                safetyRow(
                    icon: "wifi.slash",
                    text: entry.manifest.scorecard.offlineOnly
                        ? (isKo ? "100% 오프라인 실행 — 외부 서버 전송 없음" : "100% offline — zero cloud tracking")
                        : (isKo ? "허용된 HTTPS 도메인만 제한적으로 통신" : "Scoped HTTPS to allowlisted domains only")
                )
                safetyRow(
                    icon: "trash.slash",
                    text: isKo ? "삭제 시 볼트·캐시·설정 0 Bytes 완전 소거" : "0 Bytes left behind on uninstall"
                )
                safetyRow(
                    icon: "memorychip",
                    text: isKo
                        ? "최대 메모리 예산 \(entry.manifest.scorecard.memoryBudgetMB) MB 단일 볼트 격리"
                        : "Single-vault isolated within \(entry.manifest.scorecard.memoryBudgetMB) MB budget"
                )
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(M.over, in: M.shape(14))

            HStack(spacing: 10) {
                if installed {
                    Primary(title: appState.t("common.open"), icon: "arrow.up.right") {
                        appState.activePluginID = entry.id
                        appState.selectedTab = .modules
                        onDismiss()
                    }
                    Action("trash", appState.t("hub.purge_zero_byte"), kind: .destructive) {
                        if let report = try? host.purgePlugin(pluginID: entry.id, backupBeforeDelete: false) {
                            appState.showToast("\(meta.name) · \(report.totalRemainingBytes) Bytes")
                        }
                        onDismiss()
                    }
                } else {
                    Primary(title: appState.t("common.install"), icon: "arrow.down.circle") {
                        do {
                            _ = try host.installFromMarketplace(pluginID: entry.id)
                            appState.activePluginID = entry.id
                            appState.selectedTab = .modules
                        } catch {
                            appState.showToast(error.localizedDescription)
                        }
                        onDismiss()
                    }
                }
                Spacer()
                if !entry.isOfficial {
                    Action("square.and.arrow.down", isKo ? ".modivpkg 내보내기" : "Export", kind: .soft) {
                        exportPackage()
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(M.canvas)
    }

    private func safetyRow(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Glyph(icon, 13).foregroundStyle(M.ok).frame(width: 18)
            Text(text).font(M.Fonts.label).foregroundStyle(M.ink)
        }
    }

    private func exportPackage() {
        guard let pkg = try? host.marketplace.fetchPackage(pluginID: self.entry.id) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(self.entry.id).modivpkg"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try host.marketplace.exportModivPkg(pkg, to: url)
            appState.showToast(url.lastPathComponent)
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }
}
