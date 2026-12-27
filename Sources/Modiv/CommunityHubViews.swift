import AppKit
import ModivCore
import SwiftUI

/// 공식 스토어 추천 번들 팩 정의 (원클릭 일괄 설치).
struct StoreCuratedPack: Identifiable {
    let id: String
    let iconSymbol: String
    let tint: Color
    let titleKo: String
    let titleEn: String
    let subtitleKo: String
    let subtitleEn: String
    let pluginIDs: [String]
    let annualSavingsUSD: Int

    static let all: [StoreCuratedPack] = [
        StoreCuratedPack(
            id: "pack.essentials",
            iconSymbol: "star.fill",
            tint: M.accent,
            titleKo: "Mac 필수 스타터 팩",
            titleEn: "Mac Essentials Starter Pack",
            subtitleKo: "클립보드·창 스냅·배터리·클리너·디스플레이 5종을 한 번에 설치",
            subtitleEn: "Clipboard, Window Snap, Battery, Cleaner & Display DDC in 1 click",
            pluginIDs: [
                FlagshipCatalog.clipboardID,
                FlagshipCatalog.windowID,
                FlagshipCatalog.powerID,
                FlagshipCatalog.cleanerID,
                FlagshipCatalog.displayID
            ],
            annualSavingsUSD: 158
        ),
        StoreCuratedPack(
            id: "pack.developer",
            iconSymbol: "terminal.fill",
            tint: FlagshipPalette.indigo,
            titleKo: "개발자 프로 팩",
            titleEn: "Developer Pro Pack",
            subtitleKo: "시스템 모니터·포트 스튜디오·클립보드·텍스트 확장·링크 라우터·창 관리",
            subtitleEn: "System Monitor, DevOps Ports, Clipboard, Expander, Link Router & Window",
            pluginIDs: [
                FlagshipCatalog.statsID,
                FlagshipCatalog.devportsID,
                FlagshipCatalog.clipboardID,
                FlagshipCatalog.expanderID,
                FlagshipCatalog.linkRouterID,
                FlagshipCatalog.windowID
            ],
            annualSavingsUSD: 196
        ),
        StoreCuratedPack(
            id: "pack.desksetup",
            iconSymbol: "computermouse.fill",
            tint: FlagshipPalette.cyan,
            titleKo: "하드웨어 · 데스크셋업 팩",
            titleEn: "Hardware & Desk Setup Pack",
            subtitleKo: "MX 마우스 프로·디스플레이 DDC·오디오 믹서·입력기·배터리 가드",
            subtitleEn: "MX Mouse Pro, Display DDC Pro, Audio Mixer, Input Pro & Battery Guard",
            pluginIDs: [
                FlagshipCatalog.mxMouseID,
                FlagshipCatalog.displayID,
                FlagshipCatalog.audioID,
                FlagshipCatalog.inputID,
                FlagshipCatalog.powerID
            ],
            annualSavingsUSD: 135
        ),
        StoreCuratedPack(
            id: "pack.creator",
            iconSymbol: "camera.aperture",
            tint: FlagshipPalette.rose,
            titleKo: "크리에이터 · 집중 팩",
            titleEn: "Creator & Focus Pack",
            subtitleKo: "캡처·색상 추출·미디어 최적화·PDF 스튜디오·미팅 집중·노치 선반",
            subtitleEn: "Capture & Color, Media Optimizer, PDF Studio, Meeting Focus & Shelf",
            pluginIDs: [
                FlagshipCatalog.captureID,
                FlagshipCatalog.mediaConvID,
                FlagshipCatalog.pdfStudioID,
                FlagshipCatalog.meetingID,
                FlagshipCatalog.shelfID
            ],
            annualSavingsUSD: 214
        )
    ]
}

/// 공식 스토어 추천 번들 팩 뷰.
struct StoreRecommendedPacksView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let isCompact: Bool

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        let cols = isCompact
            ? [GridItem(.flexible(minimum: 0), spacing: 14)]
            : [GridItem(.flexible(minimum: 0), spacing: 14), GridItem(.flexible(minimum: 0), spacing: 14)]

        LazyVGrid(columns: cols, spacing: 14) {
            ForEach(StoreCuratedPack.all) { pack in
                packCard(pack)
            }
        }
    }

    private func packCard(_ pack: StoreCuratedPack) -> some View {
        let installedCount = pack.pluginIDs.filter { host.installedPlugins[$0] != nil }.count
        let allInstalled = installedCount == pack.pluginIDs.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                Glyph(pack.iconSymbol, 16)
                    .foregroundStyle(pack.tint)
                    .frame(width: 38, height: 38)
                    .background(pack.tint.opacity(0.14), in: M.shape(11))

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.t("\(pack.id).title"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(M.ink)
                    Text(appState.t("\(pack.id).sub"))
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
            }

            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(pack.pluginIDs, id: \.self) { pid in
                    let installed = host.installedPlugins[pid] != nil
                    let manifest = host.marketplaceEntries.first(where: { $0.id == pid })?.manifest
                    let name = manifest.map { L10n.localizedModuleMeta(id: pid, lang: appState.lang, fallback: $0).name } ?? pid
                    HStack(spacing: 4) {
                        if installed {
                            Glyph("checkmark.circle.fill", 10).foregroundStyle(M.ok)
                        }
                        Text(name)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(installed ? M.ink : M.sub)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(M.over, in: Capsule())
                }
            }

            HStack(spacing: 8) {
                StatusPill(
                    label: L10n.tf("store.saves_yr", lang: appState.lang, pack.annualSavingsUSD),
                    icon: "sparkles",
                    tone: .neutral
                )
                StatusPill(
                    label: "\(installedCount)/\(pack.pluginIDs.count)",
                    tone: allInstalled ? .ok : .accent
                )
                Spacer()
                if allInstalled {
                    Action("checkmark", appState.t("store.pack_installed"), kind: .soft) {
                        if let first = pack.pluginIDs.first {
                            appState.activePluginID = first
                            appState.selectedTab = .modules
                        }
                    }
                } else {
                    Primary(title: appState.t("store.pack_install"), icon: "arrow.down.circle") {
                        var added = 0
                        for pid in pack.pluginIDs where host.installedPlugins[pid] == nil {
                            if (try? host.installFromMarketplace(pluginID: pid)) != nil {
                                added += 1
                            }
                        }
                        appState.showToast("\(appState.t("\(pack.id).title")) · +\(added)")
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .elevatedCard(18)
    }
}

/// 홈/스토어 상단에 표시되는 1줄 고정 공지 배너 (미읽음 pinned 공지 또는 새 버전이 있을 때만 표시).
struct PinnedAnnouncementBanner: View {
    @ObservedObject var appState: ModivAppState
    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        if case .updateAvailable(let rel) = appState.updateState {
            HStack(spacing: 10) {
                Glyph("arrow.down.circle.fill", 14).foregroundStyle(M.accent)
                Text(L10n.tf("community.update_available", lang: appState.lang, rel.version))
                    .font(M.Fonts.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Action("arrow.down.circle", appState.t("common.details"), kind: .primary) {
                    appState.showCommunityCenter = true
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(M.accent.opacity(0.11), in: M.shape(12))
        } else if let banner = appState.activePinnedBanner {
            HStack(spacing: 10) {
                Glyph(severityIcon(banner.severity), 13.5).foregroundStyle(severityTint(banner.severity))
                Text(banner.title(isKo: isKo))
                    .font(M.Fonts.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Action("arrow.up.right", appState.t("common.details"), kind: .soft) {
                    appState.markAnnouncementRead(banner.id)
                    appState.showCommunityCenter = true
                }
                Tool("xmark", appState.t("common.dismiss"), side: 24) {
                    appState.dismissBanner(banner.id)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(severityTint(banner.severity).opacity(0.11), in: M.shape(12))
        }
    }

    private func severityIcon(_ s: ModivAnnouncementSeverity) -> String {
        switch s {
        case .release: return "sparkles"
        case .warning: return "exclamationmark.triangle.fill"
        case .event: return "megaphone.fill"
        case .info: return "bell.fill"
        }
    }

    private func severityTint(_ s: ModivAnnouncementSeverity) -> Color {
        switch s {
        case .release: return M.accent
        case .warning: return M.warn
        case .event: return FlagshipPalette.indigo
        case .info: return M.ok
        }
    }
}

/// 3개 이상 모듈을 설치해 실제 무료 절감 효과를 체감한 시점에만 한 번 표시되는 비침습적 GitHub Star 응원 배너.
/// 클릭하거나 '이미 눌렀어요'를 누르면 Vault에 영구 기록되어 다시 뜨지 않는다.
struct StoreStarSupportBanner: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    var body: some View {
        let installedIDs = Array(host.installedPlugins.keys)
        let savingsUSD = ModivCommunityConfig.estimatedAnnualSavingsUSD(for: installedIDs)
        if appState.shouldShowStarNudge(installedCount: installedIDs.count), savingsUSD > 0 {
            HStack(spacing: 12) {
                Glyph("star.fill", 16)
                    .foregroundStyle(M.warn)
                    .frame(width: 36, height: 36)
                    .background(M.warn.opacity(0.15), in: M.shape(10))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L10n.tf("star.nudge_title", lang: appState.lang, installedIDs.count, savingsUSD))
                            .font(M.Fonts.title)
                            .foregroundStyle(M.ink)
                        if let starBadge = appState.formattedStarCount {
                            StatusPill(label: starBadge, icon: "star.fill", tone: .warn)
                        }
                    }
                    Text(appState.t("star.nudge_sub"))
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Primary(title: appState.t("star.cta_button"), icon: "star.fill") {
                    appState.openGitHubStar()
                }
                Action("checkmark", appState.t("star.already_starred"), kind: .soft) {
                    appState.dismissStarNudge(starred: true)
                }
            }
            .padding(14)
            .elevatedCard(16)
        }
    }
}

/// 공지사항 · GitHub Releases 자동 업데이트 · 모듈 버그신고/신규모듈 신청 통합 센터 시트.
struct ModivCommunityCenterSheet: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let onDismiss: () -> Void

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Glyph("megaphone.fill", 16)
                    .foregroundStyle(M.accent)
                    .frame(width: 34, height: 34)
                    .background(M.accent.opacity(0.14), in: M.shape(10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.t("community.center_title"))
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundStyle(M.ink)
                    Text("Modiv v\(ModivCommunityConfig.currentAppVersion) · \(ModivCommunityConfig.macOSVersionString) · MIT Open Source")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                }
                Spacer()
                Tool("arrow.clockwise", appState.t("common.refresh"), side: 28) {
                    appState.refreshCommunityFeeds(checkUpdates: true)
                }
                Tool("xmark", appState.t("common.close"), side: 28) {
                    onDismiss()
                }
            }

            // 1. 앱 자동 업데이트 카드 (GitHub Releases 연동)
            appUpdateCard

            // 1.5 무료 오픈소스 GitHub Star 응원 카드
            starSupportCard

            // 2. 공지사항 피드 (catalog/announcements.json)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(appState.t("community.announcements"))
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    if appState.unreadAnnouncementCount > 0 {
                        StatusPill(label: "\(appState.unreadAnnouncementCount)", tone: .accent)
                    }
                    Spacer()
                    if appState.unreadAnnouncementCount > 0 {
                        Action("checkmark.circle", appState.t("community.mark_all_read"), kind: .soft) {
                            appState.markAllAnnouncementsRead()
                        }
                    }
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(appState.announcements) { item in
                            announcementRow(item)
                        }
                    }
                }
                .frame(maxHeight: 230)
            }

            // 3. 원클릭 피드백 · 신규 모듈 신청 · 오픈소스 링크
            VStack(alignment: .leading, spacing: 8) {
                Text(appState.t("community.feedback_section"))
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)

                FlowChipLayout(spacing: 8, rowSpacing: 8) {
                    Action("plus.app.fill", appState.t("store.request_module"), kind: .primary) {
                        appState.openFeedback(kind: .newModuleRequest)
                    }
                    Action("ant.fill", appState.t("community.report_bug"), kind: .soft) {
                        appState.openFeedback(kind: .bugReport)
                    }
                    Action("lightbulb.fill", appState.t("community.feature_request"), kind: .soft) {
                        appState.openFeedback(kind: .featureRequest)
                    }
                    Action("star.fill", appState.formattedStarCount.map { "GitHub Star (\($0))" } ?? appState.t("star.cta_button"), kind: .soft) {
                        appState.openGitHubStar()
                    }
                    Action("heart.fill", appState.t("community.sponsors"), kind: .soft) {
                        NSWorkspace.shared.open(ModivCommunityConfig.sponsorsWebURL)
                    }
                    Action("envelope.fill", appState.t("community.email_support"), kind: .soft) {
                        NSWorkspace.shared.open(ModivFeedbackRouter.supportMailURL(subject: "Modiv Feedback"))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(M.over, in: M.shape(14))
        }
        .padding(20)
        .frame(width: 580)
        .background(M.canvas)
        .onAppear {
            appState.refreshCommunityFeeds(checkUpdates: false)
        }
    }

    private var starSupportCard: some View {
        HStack(spacing: 10) {
            Glyph("star.fill", 14)
                .foregroundStyle(M.warn)
                .frame(width: 30, height: 30)
                .background(M.warn.opacity(0.15), in: M.shape(9))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(appState.t("star.hero_title"))
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    if let starBadge = appState.formattedStarCount {
                        StatusPill(label: starBadge, icon: "star.fill", tone: .warn)
                    }
                }
                Text(appState.t("star.hero_sub"))
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            if appState.hasStarredGitHub {
                StatusPill(label: appState.t("star.starred_badge"), icon: "checkmark.seal.fill", tone: .ok)
            } else {
                Primary(title: appState.t("star.cta_button"), icon: "star.fill") {
                    appState.openGitHubStar()
                }
            }
        }
        .padding(14)
        .background(M.over, in: M.shape(14))
    }

    private var appUpdateCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Glyph("arrow.triangle.2.circlepath", 14)
                    .foregroundStyle(M.accent)
                    .frame(width: 30, height: 30)
                    .background(M.accent.opacity(0.14), in: M.shape(9))

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.t("community.app_update_title"))
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    Text(updateStatusLine)
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                        .lineLimit(2)
                }

                Spacer(minLength: 6)

                switch appState.updateState {
                case .checking, .downloading:
                    ProgressView().controlSize(.small)
                case .updateAvailable(let rel):
                    Primary(title: L10n.tf("community.update_download", lang: appState.lang, rel.version), icon: "arrow.down.circle") {
                        appState.downloadAndOpenUpdate(rel)
                    }
                case .downloaded(let fileURL, _):
                    Primary(title: appState.t("community.update_open_installer"), icon: "folder.fill") {
                        NSWorkspace.shared.open(fileURL)
                    }
                default:
                    Action("arrow.clockwise", appState.t("community.update_check"), kind: .soft) {
                        Task { await appState.checkForAppUpdate(userInitiated: true) }
                    }
                }
            }

            if case .updateAvailable(let rel) = appState.updateState, !rel.releaseNotes.isEmpty {
                Text(rel.releaseNotes.prefix(240))
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(M.card, in: M.shape(10))
            }
        }
        .padding(14)
        .background(M.over, in: M.shape(14))
    }

    private var updateStatusLine: String {
        switch appState.updateState {
        case .idle:
            return "v\(ModivCommunityConfig.currentAppVersion) · \(appState.t("settings.auto_check_app"))"
        case .checking:
            return appState.t("community.update_checking")
        case .upToDate(let cur):
            return L10n.tf("community.update_latest", lang: appState.lang, cur)
        case .updateAvailable(let rel):
            return L10n.tf("community.update_available", lang: appState.lang, rel.version)
        case .downloading:
            return appState.t("community.update_downloading")
        case .downloaded(_, let verified):
            return "\(appState.t("community.update_open_installer"))\(verified ? " (SHA-256 OK)" : "")"
        case .failed(let msg):
            return msg
        }
    }

    private func announcementRow(_ item: ModivAnnouncement) -> some View {
        let isUnread = !appState.readAnnouncementIDs.contains(item.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if isUnread {
                    Circle().fill(M.accent).frame(width: 7, height: 7)
                }
                StatusPill(label: severityLabel(item.severity), tone: item.severity == .warning ? .warn : (item.severity == .release ? .accent : .ok))
                Text(item.title(isKo: isKo))
                    .font(M.Fonts.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.ink)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(item.publishedAt)
                    .font(M.Fonts.mono(10))
                    .foregroundStyle(M.quiet)
            }

            Text(item.body(isKo: isKo))
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)
                .fixedSize(horizontal: false, vertical: true)

            if let label = item.actionLabel(isKo: isKo),
               let urlStr = item.actionURL,
               let url = URL(string: urlStr) {
                HStack {
                    Action("arrow.up.right", label, kind: .soft) {
                        appState.markAnnouncementRead(item.id)
                        NSWorkspace.shared.open(url)
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(M.card, in: M.shape(13))
        .onTapGesture {
            appState.markAnnouncementRead(item.id)
        }
    }

    private func severityLabel(_ s: ModivAnnouncementSeverity) -> String {
        switch s {
        case .release: return appState.t("community.sev_release")
        case .warning: return appState.t("community.sev_warning")
        case .event: return appState.t("community.sev_event")
        case .info: return appState.t("community.sev_info")
        }
    }
}
