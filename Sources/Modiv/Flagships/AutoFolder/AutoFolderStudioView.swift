import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - AutoFolderFlagshipModule (#14 Hazel + A Better Finder Rename Replacement)

@MainActor
public struct AutoFolderFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.autoFolderID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(AutoFolderStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(AutoFolderPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let active = AutoFolderBroker.shared.currentRules().filter(\.enabled).count
        return "폴더 · \(active)규칙"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        AutoFolderBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        AutoFolderBroker.shared.onPersistRules = { json in
            try? vault.setKV(pluginID: pid, key: "autofolder_rules_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "autofolder_rules_json"), !json.isEmpty {
            AutoFolderBroker.shared.importRulesJSON(json)
        }
        AutoFolderBroker.shared.startWatchingEnabledRules()
    }

    public func suspend() {
        AutoFolderBroker.shared.stopAllWatchers()
    }

    public func teardown() {
        AutoFolderBroker.shared.teardown()
    }
}

// MARK: - AutoFolderStudioView

private enum AutoFolderTab: String, CaseIterable, Identifiable {
    case rules
    case batchRename
    case history

    var id: String { rawValue }
    func title(isKo: Bool) -> String {
        switch self {
        case .rules: return isKo ? "자동 정리 규칙" : "Auto Rules"
        case .batchRename: return isKo ? "일괄 리네임" : "Batch Rename"
        case .history: return isKo ? "실행 · 롤백 기록" : "History & Undo"
        }
    }
}

struct AutoFolderStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var tab: AutoFolderTab = .rules
    @State private var rules: [AutoFolderRule] = AutoFolderBroker.shared.currentRules()
    @State private var previews: [AutoFolderPreviewItem] = []
    @State private var selectedRuleID: UUID?
    @State private var undoLog: [AutoFolderUndoEntry] = AutoFolderBroker.shared.recentUndoLog()
    @State private var renameURLs: [URL] = []
    @State private var renameSpec = BatchRenameSpec(includeDatePrefix: true, sequenceStart: 1, sequencePadding: 3)
    @State private var showRuleBuilder: Bool = false
    @State private var newRuleName: String = ""
    @State private var newWatchPath: String = (NSHomeDirectory() as NSString).appendingPathComponent("Downloads")
    @State private var newDestPath: String = (NSHomeDirectory() as NSString).appendingPathComponent("Downloads/Sorted")
    @State private var newExtensionsCSV: String = "pdf, png, jpg"
    @State private var newRegex: String = ""
    @State private var newActionKind: AutoFolderActionKind = .moveToFolder

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FlagshipKPITile(
                    icon: "folder.badge.gearshape",
                    tint: M.accent,
                    title: isKo ? "활성 규칙" : "Active Rules",
                    value: "\(rules.filter(\.enabled).count) / \(rules.count)",
                    subtitle: isKo ? "FSEvents 실시간 감시" : "Live FSEvents watch"
                )
                FlagshipKPITile(
                    icon: "arrow.uturn.backward.circle",
                    tint: M.ok,
                    title: isKo ? "실행 · 복원 가능" : "Undoable Actions",
                    value: "\(undoLog.count)",
                    subtitle: isKo ? "원클릭 100% 롤백" : "1-click safe rollback"
                )
            }

            HStack(spacing: 6) {
                ForEach(AutoFolderTab.allCases) { item in
                    let active = tab == item
                    Button { tab = item } label: {
                        Text(item.title(isKo: isKo))
                            .font(M.Fonts.label)
                            .fontWeight(.semibold)
                            .foregroundStyle(active ? .white : M.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(active ? M.primaryFill : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if !undoLog.isEmpty {
                    Action("arrow.uturn.backward", isKo ? "최근 실행 취소" : "Undo Last", kind: .soft) {
                        let restored = AutoFolderBroker.shared.undoLast(count: 10)
                        undoLog = AutoFolderBroker.shared.recentUndoLog()
                        appState.showToast(isKo ? "\(restored)개 항목을 원래 위치로 복원했습니다" : "Restored \(restored) items")
                    }
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                switch tab {
                case .rules:
                    rulesSection
                case .batchRename:
                    batchRenameSection
                case .history:
                    historySection
                }
            }
        }
        .onAppear {
            rules = AutoFolderBroker.shared.currentRules()
            undoLog = AutoFolderBroker.shared.recentUndoLog()
        }
    }

    private var rulesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "스마트 폴더 자동 정리 규칙 (Hazel 대체)" : "Smart Folder Rules",
                icon: "wand.and.stars",
                tint: M.accent
            ) {
                VStack(spacing: 8) {
                    HStack {
                        Spacer()
                        Action(showRuleBuilder ? "chevron.up" : "plus.circle.fill", isKo ? "새 규칙 만들기" : "New Rule", kind: .soft) {
                            showRuleBuilder.toggle()
                        }
                    }

                    if showRuleBuilder {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TextField(isKo ? "규칙 이름 (예: 다운로드 PDF 정리)" : "Rule name", text: $newRuleName)
                                    .textFieldStyle(.roundedBorder)
                                TextField(isKo ? "확장자 CSV (예: pdf, zip)" : "Extensions CSV", text: $newExtensionsCSV)
                                    .textFieldStyle(.roundedBorder)
                            }
                            HStack(spacing: 8) {
                                TextField(isKo ? "감시 폴더 경로" : "Watch path", text: $newWatchPath)
                                    .textFieldStyle(.roundedBorder)
                                Action("folder", isKo ? "선택" : "Pick", kind: .soft) {
                                    let p = NSOpenPanel()
                                    p.canChooseFiles = false; p.canChooseDirectories = true
                                    if p.runModal() == .OK, let u = p.url { newWatchPath = u.path }
                                }
                            }
                            HStack(spacing: 8) {
                                ForEach(AutoFolderActionKind.allCases) { kind in
                                    let active = newActionKind == kind
                                    Button { newActionKind = kind } label: {
                                        Text(isKo ? kind.titleKo : kind.titleEn)
                                            .font(M.Fonts.caption)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(active ? .white : M.ink)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 26)
                                            .background(active ? M.primaryFill : M.over, in: M.shape(7))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            HStack(spacing: 8) {
                                TextField(isKo ? "대상 폴더 경로" : "Destination path", text: $newDestPath)
                                    .textFieldStyle(.roundedBorder)
                                TextField(isKo ? "이름 정규식 (선택)" : "Regex (optional)", text: $newRegex)
                                    .textFieldStyle(.roundedBorder)
                                Action("plus", isKo ? "규칙 추가" : "Add Rule", kind: .primary) {
                                    let exts = newExtensionsCSV.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
                                    let title = newRuleName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    let rule = AutoFolderRule(
                                        name: title.isEmpty ? (isKo ? "사용자 규칙 \(rules.count + 1)" : "Custom Rule \(rules.count + 1)") : title,
                                        watchPath: newWatchPath,
                                        matchExtensions: exts,
                                        nameRegex: newRegex,
                                        actionKind: newActionKind,
                                        destinationPath: newDestPath
                                    )
                                    rules.append(rule)
                                    AutoFolderBroker.shared.setRules(rules)
                                    AutoFolderBroker.shared.startWatchingEnabledRules()
                                    newRuleName = ""
                                    showRuleBuilder = false
                                    appState.showToast(isKo ? "새 자동 정리 규칙이 추가되었습니다" : "Added auto-folder rule")
                                }
                            }
                        }
                        .padding(10)
                        .background(M.over, in: M.shape(11))
                    }

                    ForEach(Array(rules.enumerated()), id: \.element.id) { idx, rule in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(rule.name)
                                    .font(M.Fonts.title)
                                    .foregroundStyle(M.ink)
                                Text("\(rule.watchPath)  |  \(rule.actionKind.titleKo)")
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.sub)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Action("eye", isKo ? "미리보기" : "Dry-Run", kind: .soft) {
                                selectedRuleID = rule.id
                                previews = AutoFolderBroker.shared.dryRun(rule: rule)
                                appState.showToast(isKo ? "매칭 파일 \(previews.count)건 확인됨" : "\(previews.count) files matched")
                            }
                            Action("play.fill", isKo ? "실행" : "Run", kind: .primary) {
                                let res = AutoFolderBroker.shared.execute(rule: rule)
                                undoLog = AutoFolderBroker.shared.recentUndoLog()
                                previews = AutoFolderBroker.shared.dryRun(rule: rule)
                                appState.showToast(isKo ? "\(res.count)건 정리 완료" : "Organized \(res.count) items")
                            }
                            Button {
                                rules[idx].enabled.toggle()
                                AutoFolderBroker.shared.setRules(rules)
                                AutoFolderBroker.shared.startWatchingEnabledRules()
                            } label: {
                                ModivSwitch(isOn: rule.enabled)
                            }
                            .buttonStyle(.plain)
                            Button {
                                rules.removeAll { $0.id == rule.id }
                                AutoFolderBroker.shared.setRules(rules)
                            } label: {
                                Glyph("trash", 12).foregroundStyle(M.sub)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(11)
                        .background(M.over, in: M.shape(11))
                    }
                }
            }

            if !previews.isEmpty {
                FlagshipSectionCard(
                    title: isKo ? "드라이런 미리보기 (\(previews.count)건)" : "Dry-Run Preview (\(previews.count))",
                    icon: "doc.text.magnifyingglass",
                    tint: M.ok
                ) {
                    VStack(spacing: 6) {
                        ForEach(previews.prefix(12)) { item in
                            HStack {
                                Text(URL(fileURLWithPath: item.sourcePath).lastPathComponent)
                                    .font(M.Fonts.label)
                                    .foregroundStyle(M.ink)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.targetDescription)
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(M.accent)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(M.over.opacity(0.6), in: M.shape(8))
                        }
                    }
                }
            }
        }
    }

    private var batchRenameSection: some View {
        let previewRows = AutoFolderBroker.previewBatchRename(urls: renameURLs, spec: renameSpec)
        return VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "대량 파일 일괄 리네임 (정규식 · 날짜 · 시퀀스)" : "Batch File Rename",
                icon: "character.cursor.ibeam",
                tint: FlagshipPalette.indigo
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Action("folder.badge.plus", isKo ? "파일 선택..." : "Choose Files...", kind: .soft) {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = true
                            panel.canChooseDirectories = false
                            panel.allowsMultipleSelection = true
                            if panel.runModal() == .OK {
                                renameURLs = panel.urls
                            }
                        }
                        Text(isKo ? "\(renameURLs.count)개 선택됨" : "\(renameURLs.count) selected")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                        Spacer()
                        Action("checkmark.circle.fill", isKo ? "일괄 이름 변경 적용" : "Apply Rename", kind: .primary) {
                            let res = AutoFolderBroker.shared.applyBatchRename(urls: renameURLs, spec: renameSpec)
                            undoLog = AutoFolderBroker.shared.recentUndoLog()
                            renameURLs.removeAll()
                            appState.showToast(isKo ? "\(res.count)개 파일 이름 변경 완료" : "Renamed \(res.count) files")
                        }
                    }

                    HStack(spacing: 8) {
                        TextField(isKo ? "찾을 문자열 / 정규식" : "Find pattern", text: $renameSpec.findPattern)
                            .textFieldStyle(.roundedBorder)
                        TextField(isKo ? "바꿀 문자열" : "Replace with", text: $renameSpec.replaceWith)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: 8) {
                        TextField(isKo ? "접두사" : "Prefix", text: $renameSpec.prefix)
                            .textFieldStyle(.roundedBorder)
                        TextField(isKo ? "접미사" : "Suffix", text: $renameSpec.suffix)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: 12) {
                        FlagshipToggleRow(
                            icon: "calendar",
                            title: isKo ? "날짜 접두사 (YYYY-MM-DD)" : "Date Prefix",
                            subtitle: isKo ? "파일명 앞에 오늘 날짜 추가" : "Prepend today date",
                            isOn: $renameSpec.includeDatePrefix
                        )
                        FlagshipToggleRow(
                            icon: "textformat.abc",
                            title: isKo ? "정규식 모드" : "Regex Mode",
                            subtitle: isKo ? "NSRegularExpression 치환" : "Regex replace",
                            isOn: $renameSpec.useRegex
                        )
                    }

                    if !previewRows.isEmpty {
                        VStack(spacing: 5) {
                            ForEach(previewRows.prefix(10)) { row in
                                HStack {
                                    Text(row.originalName).font(M.Fonts.caption).foregroundStyle(M.sub).lineLimit(1)
                                    Glyph("arrow.right", 10).foregroundStyle(M.accent)
                                    Text(row.proposedName).font(M.Fonts.label).foregroundStyle(M.ink).lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(M.over, in: M.shape(8))
                            }
                        }
                    }
                }
            }
        }
    }

    private var historySection: some View {
        FlagshipSectionCard(
            title: isKo ? "최근 실행 및 원클릭 롤백 기록" : "Recent Execution Log",
            icon: "clock.arrow.circlepath",
            tint: M.ok
        ) {
            if undoLog.isEmpty {
                Text(isKo ? "아직 실행된 정리 작업이 없습니다. 규칙에서 미리보기 후 실행해 보세요." : "No actions executed yet.")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
            } else {
                VStack(spacing: 6) {
                    ForEach(undoLog.prefix(20)) { entry in
                        HStack {
                            Text(entry.ruleName).font(M.Fonts.label).foregroundStyle(M.ink)
                            Spacer()
                            Text(URL(fileURLWithPath: entry.originalPath).lastPathComponent)
                                .font(M.Fonts.mono(10.5))
                                .foregroundStyle(M.sub)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(M.over, in: M.shape(8))
                    }
                }
            }
        }
    }
}

struct AutoFolderPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var rules = AutoFolderBroker.shared.currentRules()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Glyph("folder.badge.gearshape", 15).foregroundStyle(M.accent)
                Text(isKo ? "오토 폴더 · 리네임" : "Auto Folder")
                    .font(M.Fonts.title)
                    .foregroundStyle(M.ink)
                Spacer()
                StatusPill(label: "\(rules.filter(\.enabled).count) 활성", tone: .ok)
            }
            Action("play.fill", isKo ? "활성 규칙 전체 지금 실행" : "Run All Active Rules", kind: .primary, expand: true) {
                var total = 0
                for r in rules where r.enabled {
                    total += AutoFolderBroker.shared.execute(rule: r).count
                }
                appState.showToast(isKo ? "총 \(total)개 파일 정리 완료" : "Organized \(total) files")
            }
            Action("arrow.uturn.backward", isKo ? "최근 작업 롤백" : "Undo Last Batch", kind: .soft, expand: true) {
                let n = AutoFolderBroker.shared.undoLast(count: 10)
                appState.showToast(isKo ? "\(n)개 복원됨" : "Restored \(n)")
            }
        }
        .padding(14)
        .onAppear { rules = AutoFolderBroker.shared.currentRules() }
    }
}
