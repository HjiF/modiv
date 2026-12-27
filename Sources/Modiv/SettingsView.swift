import ModivBrokers
import ModivCore
import ServiceManagement
import SwiftUI

/// macOS Tahoe 감성의 비주얼 환경설정 스튜디오 — 라이브 테마 프리뷰 카드 · 2열 권한 그리드 · 0-Byte 관리.
struct SettingsView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    var availableWidth: CGFloat = 1040
    var onCopyPlain: (String) -> Void = { _ in }

    @State private var copiedTCC = false
    @State private var savedRegistry = false
    @State private var showUninstallConfirm = false
    @State private var uninstallReport: SelfUninstallReport?
    @State private var permissionStatuses: [TCCPermissionStatus] = PermissionCenter.shared.allStatuses()

    @Environment(\.colorScheme) private var scheme
    private let uninstaller = SelfUninstaller()
    private var isKo: Bool { appState.lang == .ko }
    private var isCompact: Bool { availableWidth < 700 }

    var body: some View {
        let hPad: CGFloat = availableWidth < 660 ? 14 : 24

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // 1. 비주얼 테마 프리뷰 스테이지 (라이트 · 다크 · 시스템 미니 윈도우 카드)
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(
                        icon: "paintbrush.fill",
                        tint: M.accent,
                        title: isKo ? "화면 테마 및 언어" : "Appearance & Language"
                    )

                    HStack(spacing: 12) {
                        ForEach(AppearanceMode.allCases, id: \.self) { mode in
                            themePreviewCard(mode: mode)
                        }
                    }

                    // 언어 + 메모리 절약 + 자동 실행 콤팩트 카드 그리드
                    LazyVGrid(
                        columns: isCompact
                            ? [GridItem(.flexible())]
                            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                        spacing: 12
                    ) {
                        // 언어 선택 카드
                        HStack(spacing: 12) {
                            iconBadge("globe", tint: M.categoryTint("입력"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(appState.t("settings.language"))
                                    .font(M.Fonts.title)
                                    .foregroundStyle(M.ink)
                                Text(isKo ? "26종 모듈 즉시 전환" : "Instant bilingual switch")
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.sub)
                            }
                            Spacer(minLength: 4)
                            ModivSegmentedControl(
                                items: AppLanguage.allCases,
                                selection: Binding(
                                    get: { appState.language },
                                    set: { appState.setLanguage($0, host: host) }
                                )
                            ) { option in
                                option == .system
                                    ? (isKo ? "자동" : "Auto")
                                    : (option == .ko ? "한" : "EN")
                            }
                        }
                        .padding(14)
                        .elevatedCard(16)

                        // 메모리 절약 + 로그인 자동 실행 통합 카드
                        HStack(spacing: 12) {
                            iconBadge("leaf.fill", tint: M.ok)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isKo ? "초절전 메모리 모드" : "Memory Saver")
                                    .font(M.Fonts.title)
                                    .foregroundStyle(M.ink)
                                Text(isKo ? "글래스 단순화 · 상주 RAM 최소화" : "Simplify glass for ultra-low RAM")
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.sub)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Button {
                                appState.savingMemory.toggle()
                            } label: {
                                ModivSwitch(isOn: appState.savingMemory)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .elevatedCard(16)
                    }
                }

                // 2. 핵심 제어 2열 벤토 (단축키·메뉴바 | 자동 업데이트·자동 실행)
                LazyVGrid(
                    columns: isCompact
                        ? [GridItem(.flexible())]
                        : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    // 단축키 및 메뉴바 카드
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            iconBadge("command", tint: FlagshipPalette.indigo)
                            Text(isKo ? "단축키 · 메뉴바" : "Shortcuts & Menu Bar")
                                .font(M.Fonts.title)
                                .foregroundStyle(M.ink)
                            Spacer()
                            if !host.pinnedMenuBarPluginIDs.isEmpty {
                                Action("xmark.circle", isKo ? "고정 해제" : "Unpin", kind: .soft) {
                                    for id in host.pinnedMenuBarPluginIDs {
                                        host.toggleMenuBarPin(pluginID: id)
                                    }
                                }
                            }
                        }

                        compactMetricRow(
                            title: isKo ? "빠른 검색 팔레트" : "Command Palette",
                            trailing: { KeyCap(label: "⌘K") }
                        )
                        compactMetricRow(
                            title: isKo ? "서식 제거 Pure Paste" : "Plain Text Paste",
                            trailing: { KeyCap(label: "⌥⏎") }
                        )
                        compactMetricRow(
                            title: isKo ? "상태바 고정 도구" : "Menu Bar Pinned",
                            trailing: {
                                Text(host.pinnedMenuBarPluginIDs.isEmpty
                                     ? (isKo ? "없음" : "None")
                                     : "\(host.pinnedMenuBarPluginIDs.count)/3")
                                    .font(M.Fonts.metric)
                                    .foregroundStyle(M.accent)
                            }
                        )
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .elevatedCard(16)

                    // 자동 업데이트 및 로그인 실행 카드
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            iconBadge("arrow.triangle.2.circlepath", tint: M.accent)
                            Text(isKo ? "업데이트 · 자동 실행" : "Updates & Startup")
                                .font(M.Fonts.title)
                                .foregroundStyle(M.ink)
                            Spacer()
                            Action("arrow.clockwise", isKo ? "확인" : "Check", kind: .soft) {
                                runUpdateCheck()
                            }
                        }

                        compactMetricRow(
                            title: isKo ? "모듈 SemVer 자동 업데이트" : "Auto-Update Modules",
                            trailing: {
                                Button {
                                    host.setAutoUpdateEnabled(!host.autoUpdateEnabled)
                                } label: {
                                    ModivSwitch(isOn: host.autoUpdateEnabled)
                                }
                                .buttonStyle(.plain)
                            }
                        )

                        compactMetricRow(
                            title: isKo ? "Mac 시작 시 자동 실행" : "Launch at Login",
                            trailing: {
                                Action("arrow.up.right", isKo ? "설정" : "Open", kind: .soft) {
                                    SMAppService.openSystemSettingsLoginItems()
                                }
                            }
                        )

                        compactMetricRow(
                            title: isKo ? "설치된 모듈 상태" : "Installed Modules",
                            trailing: {
                                StatusPill(
                                    label: host.availableUpdates.isEmpty
                                        ? (isKo ? "\(host.installedPlugins.count)개 최신" : "\(host.installedPlugins.count) Latest")
                                        : (isKo ? "\(host.availableUpdates.count)개 대기" : "\(host.availableUpdates.count) Pending"),
                                    tone: host.availableUpdates.isEmpty ? .ok : .accent
                                )
                            }
                        )
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .elevatedCard(16)
                }

                // 3. macOS 시스템 권한 2열 그리드 (한눈에 허용/미승인 판별)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionHeader(
                            icon: "lock.shield.fill",
                            tint: M.ok,
                            title: isKo ? "macOS 시스템 권한" : "macOS System Permissions"
                        )
                        Spacer()
                        let grantedCount = permissionStatuses.filter(\.isGranted).count
                        StatusPill(
                            label: "\(grantedCount)/\(permissionStatuses.count)",
                            tone: grantedCount == permissionStatuses.count ? .ok : .accent
                        )
                        Action("wand.and.stars", isKo ? "권한 설정 튜토리얼" : "Setup Tutorial", kind: .soft) {
                            appState.showPermissionOnboarding = true
                        }
                        Tool("arrow.clockwise", appState.t("common.refresh"), side: 26) {
                            permissionStatuses = PermissionCenter.shared.allStatuses()
                        }
                    }

                    LazyVGrid(
                        columns: isCompact
                            ? [GridItem(.flexible())]
                            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                        spacing: 10
                    ) {
                        ForEach(permissionStatuses) { status in
                            Button {
                                PermissionCenter.shared.openSystemSettings(for: status.kind)
                            } label: {
                                HStack(spacing: 10) {
                                    Glyph(status.iconSymbol, 13.5)
                                        .foregroundStyle(status.isGranted ? M.ok : M.warn)
                                        .frame(width: 30, height: 30)
                                        .background((status.isGranted ? M.ok : M.warn).opacity(0.14), in: M.shape(9))

                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(isKo ? status.titleKo : status.titleEn)
                                            .font(M.Fonts.label)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(M.ink)
                                            .lineLimit(1)
                                        Text(isKo ? status.detailKo : status.detailEn)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(M.sub)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 4)

                                    Text(status.isGranted ? (isKo ? "허용" : "OK") : (isKo ? "열기" : "Set"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(status.isGranted ? M.ok : M.warn)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3.5)
                                        .background((status.isGranted ? M.ok : M.warn).opacity(0.13), in: Capsule())
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .elevatedCard(13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 4. AI 엔진 & 원격 스토어 + 0-Byte 완전 제거
                LazyVGrid(
                    columns: isCompact
                        ? [GridItem(.flexible())]
                        : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    // AI & 원격 레지스트리
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            iconBadge("sparkles", tint: M.categoryTint("디자인"))
                            Text(isKo ? "AI 스튜디오 · 원격 스토어" : "AI Studio & Registry")
                                .font(M.Fonts.title)
                                .foregroundStyle(M.ink)
                            Spacer()
                            if savedRegistry {
                                StatusPill(label: isKo ? "저장됨" : "Saved", tone: .ok)
                            }
                        }

                        HStack(spacing: 8) {
                            Text(isKo ? "기본 AI 엔진" : "AI Engine")
                                .font(M.Fonts.label)
                                .foregroundStyle(M.sub)
                            Spacer()
                            Picker("", selection: $appState.selectedAIProvider) {
                                ForEach(AIProviderKind.allCases) { provider in
                                    Text(provider.rawValue).tag(provider)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 150)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 36)
                        .background(M.over, in: M.shape(10))

                        HStack(spacing: 6) {
                            Field(hint: "https://modiv.ezbuilder.app", value: $appState.marketplaceRegistryURL, icon: "globe")
                            Action("checkmark", appState.t("common.save"), kind: .soft) {
                                host.saveRemoteRegistryURL(appState.marketplaceRegistryURL)
                                savedRegistry = true
                                appState.showToast(isKo ? "원격 스토어 주소 저장됨" : "Remote registry URL saved")
                            }
                        }
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .elevatedCard(16)

                    // 0-Byte 안전 완전 제거
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            iconBadge("trash.slash", tint: M.danger)
                            Text(appState.t("settings.self_uninstall"))
                                .font(M.Fonts.title)
                                .foregroundStyle(M.ink)
                            Spacer()
                            StatusPill(label: "0 Bytes", tone: .ok)
                        }

                        Text(isKo
                             ? "단일 볼트 구조로 삭제 시 Mac에 찌꺼기 파일이나 plist를 남기지 않습니다."
                             : "Single-vault architecture leaves zero leftover files or plists.")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)

                        Text(uninstaller.tccResetSnippet)
                            .font(M.Fonts.mono(10.5))
                            .foregroundStyle(M.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(M.over, in: M.shape(9))

                        HStack(spacing: 8) {
                            Action(
                                copiedTCC ? "checkmark" : "doc.on.doc",
                                copiedTCC ? appState.t("common.copied") : (isKo ? "명령 복사" : "Copy TCC"),
                                kind: .soft
                            ) {
                                onCopyPlain(uninstaller.tccResetSnippet)
                                copiedTCC = true
                            }
                            Action("xmark.bin", isKo ? "제거 점검" : "Dry-Run Purge", kind: .destructive) {
                                uninstallReport = uninstaller.prepareCleanUninstall(vaultRootURL: host.vault.rootURL, dryRun: true)
                                showUninstallConfirm = true
                            }
                        }

                        if showUninstallConfirm, let report = uninstallReport {
                            StatusPill(
                                label: "\(report.bundleID) · " + (isKo ? "완전 제거 준비됨" : "Ready"),
                                icon: "checkmark.shield.fill",
                                tone: .ok
                            )
                        }
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .elevatedCard(16)
                }
            }
            .padding(.horizontal, hPad)
            .padding(.top, 0)
            .padding(.bottom, 22)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .onAppear {
            if appState.marketplaceRegistryURL.isEmpty {
                appState.marketplaceRegistryURL = host.loadRemoteRegistryURL()
            }
            permissionStatuses = PermissionCenter.shared.allStatuses()
        }
    }

    // MARK: - Visual Theme Preview Card

    private func themePreviewCard(mode: AppearanceMode) -> some View {
        let selected = appState.appearanceMode == mode
        return Button {
            withAnimation(.easeOut(duration: 0.16)) {
                appState.appearanceMode = mode
            }
        } label: {
            VStack(spacing: 8) {
                // 미니 데스크탑 윈도우 프리뷰
                ZStack {
                    if mode == .system {
                        HStack(spacing: 0) {
                            miniDesktopCanvas(isDark: false)
                            miniDesktopCanvas(isDark: true)
                        }
                    } else {
                        miniDesktopCanvas(isDark: mode == .dark)
                    }
                }
                .frame(height: 68)
                .clipShape(M.shape(11))

                HStack(spacing: 5) {
                    if selected {
                        Glyph("checkmark.circle.fill", 12).foregroundStyle(M.accent)
                    }
                    Text(mode.label(lang: appState.lang))
                        .font(M.Fonts.label)
                        .fontWeight(selected ? .bold : .medium)
                        .foregroundStyle(selected ? M.accent : M.ink)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(
                selected ? M.accent.opacity(scheme == .dark ? 0.22 : 0.12) : M.card,
                in: M.shape(16)
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.16 : 0.05), radius: 8, y: 2)
            .contentShape(M.shape(16))
        }
        .buttonStyle(.plain)
    }

    private func miniDesktopCanvas(isDark: Bool) -> some View {
        let bg = isDark ? M.tint(0x0F1522) : M.tint(0xEEF3FA)
        let card = isDark ? M.tint(0x1D2840) : Color.white
        return ZStack(alignment: .topLeading) {
            bg
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 3) {
                    Circle().fill(M.danger.opacity(0.85)).frame(width: 5, height: 5)
                    Circle().fill(M.warn.opacity(0.85)).frame(width: 5, height: 5)
                    Circle().fill(M.ok.opacity(0.85)).frame(width: 5, height: 5)
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 4).fill(M.primaryFill).frame(width: 24, height: 32)
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4).fill(card).frame(height: 14)
                        RoundedRectangle(cornerRadius: 4).fill(card.opacity(0.8)).frame(height: 14)
                    }
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

    private func sectionHeader(icon: String, tint: Color, title: String) -> some View {
        HStack(spacing: 7) {
            Glyph(icon, 13).foregroundStyle(tint)
            Text(title)
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(M.ink)
        }
    }

    private func iconBadge(_ icon: String, tint: Color) -> some View {
        Glyph(icon, 13.5)
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.14), in: M.shape(9))
    }

    private func compactMetricRow<T: View>(title: String, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(M.Fonts.label)
                .foregroundStyle(M.sub)
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(M.over, in: M.shape(10))
    }

    private func runUpdateCheck() {
        Task { @MainActor in
            let cnt = await host.checkForUpdates(includeRemote: true)
            if cnt > 0 && host.autoUpdateEnabled {
                let applied = host.updateAllPlugins()
                appState.showToast(isKo ? "\(applied)개 모듈 자동 업데이트 완료" : "Auto-updated \(applied) tools")
            } else if cnt > 0 {
                appState.showToast(isKo ? "업데이트 가능 \(cnt)개 발견" : "\(cnt) updates available")
            } else {
                appState.showToast(isKo ? "모든 모듈이 최신 버전입니다" : "All tools are up to date")
            }
        }
    }
}
