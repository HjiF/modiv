import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - DialogJumpFlagshipModule (#26 Default Folder X Replacement)

@MainActor
public struct DialogJumpFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.dialogJumpID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(DialogJumpStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(DialogJumpPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let count = DialogJumpBroker.shared.currentSettings().favorites.count
        return "폴더 점프 · \(count)"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        DialogJumpBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        DialogJumpBroker.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "dialogjump_settings_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "dialogjump_settings_json"), !json.isEmpty {
            DialogJumpBroker.shared.importSettingsJSON(json)
        }
        DialogJumpBroker.shared.start()
    }

    public func suspend() { DialogJumpBroker.shared.stop() }
    public func teardown() { DialogJumpBroker.shared.teardown() }
}

// MARK: - DialogJumpStudioView

struct DialogJumpStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var settings: DialogJumpSettings = DialogJumpBroker.shared.currentSettings()
    @State private var finderWindows: [FinderWindowSnapshot] = []
    @State private var activeDialog: ActiveDialogInfo?

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "folder.badge.questionmark",
                        tint: M.accent,
                        title: isKo ? "즐겨찾기 폴더" : "Favorite Folders",
                        value: "\(settings.favorites.count)개",
                        subtitle: isKo ? "⌘1~⌘9 즉시 이동" : "⌘1~⌘9 quick jump"
                    )
                    FlagshipKPITile(
                        icon: "macwindow.on.rectangle",
                        tint: M.ok,
                        title: isKo ? "열린 Finder 창" : "Open Finder Windows",
                        value: "\(finderWindows.count)개",
                        subtitle: activeDialog.map { $0.appName } ?? (isKo ? "대화상자 대기" : "Dialog standby")
                    )
                }

                FlagshipToggleRow(
                    icon: "arrow.uturn.right.circle.fill",
                    title: isKo ? "열기 · 저장 대화상자 자동 부착 (Default Folder X 대체)" : "Auto-Attach to Open/Save Dialogs",
                    subtitle: isKo ? "AXUIElement로 파일 대화상자 감지 시 빠른 점프 바 표시" : "Detects NSOpenPanel/NSSavePanel via Accessibility",
                    isOn: Binding(
                        get: { settings.autoAttachEnabled },
                        set: { v in update { $0.autoAttachEnabled = v } }
                    )
                )

                // 즐겨찾기 폴더 빠른 점프
                FlagshipSectionCard(
                    title: isKo ? "즐겨찾기 폴더 빠른 점프" : "Favorite Folders",
                    icon: "star.fill",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Action("folder.badge.plus", isKo ? "즐겨찾기 폴더 추가..." : "Add Favorite Folder...", kind: .primary) {
                                let panel = NSOpenPanel()
                                panel.canChooseFiles = false
                                panel.canChooseDirectories = true
                                if panel.runModal() == .OK, let dir = panel.url {
                                    let idx = min(9, settings.favorites.count + 1)
                                    let fav = FavoriteFolder(name: dir.lastPathComponent, path: dir.path, hotkeyIndex: idx)
                                    update { $0.favorites.append(fav) }
                                    appState.showToast(isKo ? "즐겨찾기에 추가되었습니다" : "Added favorite folder")
                                }
                            }
                            Action("doc.on.clipboard", isKo ? "클립보드 경로로 점프" : "Jump to Clipboard Path", kind: .soft) {
                                let raw = NSPasteboard.general.string(forType: .string) ?? ""
                                if DialogJumpBroker.shared.jumpToFolder(path: raw) {
                                    settings = DialogJumpBroker.shared.currentSettings()
                                    appState.showToast(isKo ? "폴더로 이동했습니다" : "Jumped to folder")
                                } else {
                                    appState.showToast(isKo ? "클립보드에 유효한 폴더 경로가 없습니다" : "No valid folder path in clipboard")
                                }
                            }
                            Spacer()
                        }

                        ForEach(settings.favorites) { fav in
                            HStack(spacing: 10) {
                                Text("⌘\(fav.hotkeyIndex)")
                                    .font(M.Fonts.mono(10.5))
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .frame(height: 22)
                                    .background(M.primaryFill, in: M.shape(6))

                                Glyph(fav.iconSymbol, 13).foregroundStyle(M.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fav.name).font(M.Fonts.title).foregroundStyle(M.ink)
                                    Text(fav.path).font(M.Fonts.mono(10)).foregroundStyle(M.sub).lineLimit(1)
                                }
                                Spacer()
                                Action("arrow.right.circle.fill", isKo ? "점프" : "Jump", kind: .soft) {
                                    if DialogJumpBroker.shared.jumpToFolder(path: fav.path) {
                                        settings = DialogJumpBroker.shared.currentSettings()
                                        appState.showToast(isKo ? "\(fav.name) 폴더 열기 완료" : "Opened \(fav.name)")
                                    }
                                }
                                Button {
                                    update { $0.favorites.removeAll { $0.id == fav.id } }
                                } label: {
                                    Glyph("trash", 11).foregroundStyle(M.sub)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(10)
                            .background(M.over, in: M.shape(10))
                        }
                    }
                }

                // 열린 Finder 창 + 최근 폴더
                FlagshipSectionCard(
                    title: isKo ? "열린 Finder 창 · 최근 방문 폴더" : "Open Finder Windows & Recent",
                    icon: "clock.arrow.circlepath",
                    tint: FlagshipPalette.indigo
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(isKo ? "현재 열려 있는 Finder 경로로 즉시 점프할 수 있습니다" : "Jump to any open Finder window path")
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.sub)
                            Spacer()
                            Action("arrow.clockwise", isKo ? "새로고침" : "Refresh", kind: .soft) {
                                finderWindows = DialogJumpBroker.shared.discoverOpenFinderWindows()
                                activeDialog = DialogJumpBroker.shared.detectActiveFileDialog()
                            }
                        }

                        if finderWindows.isEmpty && settings.recentPaths.isEmpty {
                            Text(isKo ? "열린 Finder 창이 없거나 최근 점프 기록이 아직 없습니다." : "No open Finder windows or recent folders yet.")
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.sub)
                        } else {
                            ForEach(finderWindows) { win in
                                HStack {
                                    Glyph("folder.fill", 12).foregroundStyle(M.accent)
                                    Text(win.title).font(M.Fonts.label).foregroundStyle(M.ink)
                                    Text(win.path).font(M.Fonts.mono(10)).foregroundStyle(M.sub).lineLimit(1)
                                    Spacer()
                                    Action("arrow.right", isKo ? "열기" : "Open", kind: .soft) {
                                        _ = DialogJumpBroker.shared.jumpToFolder(path: win.path)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(M.over, in: M.shape(8))
                            }
                            ForEach(settings.recentPaths.prefix(6), id: \.self) { recent in
                                HStack {
                                    Glyph("clock", 11).foregroundStyle(M.sub)
                                    Text(recent).font(M.Fonts.mono(10.5)).foregroundStyle(M.ink).lineLimit(1)
                                    Spacer()
                                    Action("arrow.right", isKo ? "열기" : "Open", kind: .soft) {
                                        _ = DialogJumpBroker.shared.jumpToFolder(path: recent)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(M.over.opacity(0.7), in: M.shape(8))
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            settings = DialogJumpBroker.shared.currentSettings()
        }
    }

    private func update(_ mutate: (inout DialogJumpSettings) -> Void) {
        DialogJumpBroker.shared.updateSettings(mutate)
        settings = DialogJumpBroker.shared.currentSettings()
    }
}

struct DialogJumpPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var settings = DialogJumpBroker.shared.currentSettings()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Glyph("folder.badge.questionmark", 15).foregroundStyle(M.accent)
                Text(isKo ? "대화상자 빠른 점프" : "Dialog Jump").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            ForEach(settings.favorites.prefix(5)) { fav in
                Button {
                    _ = DialogJumpBroker.shared.jumpToFolder(path: fav.path)
                } label: {
                    HStack {
                        Glyph(fav.iconSymbol, 12).foregroundStyle(M.accent)
                        Text(fav.name).font(M.Fonts.label).foregroundStyle(M.ink)
                        Spacer()
                        Text("⌘\(fav.hotkeyIndex)").font(M.Fonts.mono(10)).foregroundStyle(M.sub)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(M.over, in: M.shape(8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .onAppear { settings = DialogJumpBroker.shared.currentSettings() }
    }
}
