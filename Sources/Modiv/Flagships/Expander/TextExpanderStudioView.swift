import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - TextExpanderFlagshipModule (#15 TextExpander + Espanso Replacement)

@MainActor
public struct TextExpanderFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.expanderID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(TextExpanderStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(TextExpanderPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let st = TextExpanderBroker.shared.currentSettings()
        return st.enabled ? "스니펫 · \(st.totalSavedKeystrokes)타 절약" : "스니펫 · 꺼짐"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        TextExpanderBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        TextExpanderBroker.shared.onPersistState = { json in
            try? vault.setKV(pluginID: pid, key: "expander_state_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "expander_state_json"), !json.isEmpty {
            TextExpanderBroker.shared.importJSON(json)
        }
        TextExpanderBroker.shared.start()
    }

    public func suspend() {
        TextExpanderBroker.shared.stop()
    }

    public func teardown() {
        TextExpanderBroker.shared.teardown()
    }
}

// MARK: - TextExpanderStudioView

struct TextExpanderStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var snippets: [TextSnippet] = TextExpanderBroker.shared.currentSnippets()
    @State private var settings: TextExpanderSettings = TextExpanderBroker.shared.currentSettings()
    @State private var selectedID: UUID?
    @State private var testInput: String = ""
    @State private var testOutput: String = ""

    private var isKo: Bool { appState.lang == .ko }

    private var selectedIndex: Int? {
        guard let id = selectedID ?? snippets.first?.id else { return nil }
        return snippets.firstIndex(where: { $0.id == id })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FlagshipKPITile(
                    icon: "text.cursor",
                    tint: M.accent,
                    title: isKo ? "등록된 스니펫" : "Snippets",
                    value: "\(snippets.count)",
                    subtitle: isKo ? "보안 입력 자동 차단" : "Secure input guarded"
                )
                FlagshipKPITile(
                    icon: "bolt.fill",
                    tint: M.ok,
                    title: isKo ? "절약한 타수" : "Keystrokes Saved",
                    value: "\(settings.totalSavedKeystrokes)",
                    subtitle: isKo ? "확장 \(settings.totalExpansions)회 실행" : "\(settings.totalExpansions) expansions"
                )
            }

            HStack(alignment: .top, spacing: 14) {
                // 좌측 스니펫 목록
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(isKo ? "스니펫 목록" : "Library").font(M.Fonts.title).foregroundStyle(M.ink)
                        Spacer()
                        Tool("plus", isKo ? "새 스니펫" : "New", side: 26) {
                            let item = TextSnippet(trigger: ";new", title: isKo ? "새 스니펫" : "New Snippet", body: "내용을 입력하세요")
                            snippets.insert(item, at: 0)
                            selectedID = item.id
                            TextExpanderBroker.shared.updateSnippets(snippets)
                        }
                    }

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(snippets) { item in
                                let active = (selectedID ?? snippets.first?.id) == item.id
                                Button { selectedID = item.id } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.trigger)
                                                .font(M.Fonts.mono(12))
                                                .fontWeight(.semibold)
                                                .foregroundStyle(active ? .white : M.accent)
                                            Text(item.title)
                                                .font(M.Fonts.caption)
                                                .foregroundStyle(active ? Color.white.opacity(0.86) : M.sub)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(active ? M.primaryFill : M.over, in: M.shape(10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(12)
                .frame(width: 210)
                .elevatedCard(14)

                // 우측 에디터 & 테스트 샌드박스
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        FlagshipToggleRow(
                            icon: "keyboard",
                            title: isKo ? "전역 텍스트 확장 엔진" : "Global Text Expansion",
                            subtitle: isKo ? "비밀번호 입력창 및 터미널 자동 제외" : "Auto-excluded in password fields",
                            isOn: Binding(
                                get: { settings.enabled },
                                set: { v in
                                    settings.enabled = v
                                    TextExpanderBroker.shared.updateSettings { $0.enabled = v }
                                }
                            )
                        )

                        if let idx = selectedIndex {
                            FlagshipSectionCard(
                                title: isKo ? "스니펫 편집" : "Edit Snippet",
                                icon: "pencil.line",
                                tint: M.accent
                            ) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 8) {
                                        TextField(isKo ? "트리거 (예: ;today)" : "Trigger", text: Binding(
                                            get: { snippets[idx].trigger },
                                            set: { snippets[idx].trigger = $0; saveSnippets() }
                                        ))
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 140)

                                        TextField(isKo ? "설명" : "Title", text: Binding(
                                            get: { snippets[idx].title },
                                            set: { snippets[idx].title = $0; saveSnippets() }
                                        ))
                                        .textFieldStyle(.roundedBorder)
                                    }

                                    TextEditor(text: Binding(
                                        get: { snippets[idx].body },
                                        set: { snippets[idx].body = $0; saveSnippets() }
                                    ))
                                    .font(M.Fonts.mono(12))
                                    .frame(height: 108)
                                    .padding(6)
                                    .background(M.over, in: M.shape(10))

                                    HStack(spacing: 6) {
                                        ForEach(["{{date}}", "{{time}}", "{{clipboard}}", "{{cursor}}", "{{uuid}}"], id: \.self) { token in
                                            Button {
                                                snippets[idx].body += token
                                                saveSnippets()
                                            } label: {
                                                Text(token)
                                                    .font(M.Fonts.mono(10.5))
                                                    .foregroundStyle(M.accent)
                                                    .padding(.horizontal, 8)
                                                    .frame(height: 24)
                                                    .background(M.accent.opacity(0.12), in: Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }

                                    HStack {
                                        Action("doc.on.clipboard", isKo ? "Espanso YAML 복사" : "Copy Espanso YAML", kind: .soft) {
                                            let yaml = TextExpanderMatcher.exportEspansoYAML(snippets)
                                            ClipboardProBroker.shared.copyPlainString(yaml)
                                            appState.showToast(isKo ? "Espanso YAML이 클립보드에 복사되었습니다" : "Copied Espanso YAML")
                                        }
                                        Spacer()
                                        if snippets.count > 1 {
                                            Tool("trash", isKo ? "삭제" : "Delete", side: 28) {
                                                snippets.remove(at: idx)
                                                selectedID = snippets.first?.id
                                                saveSnippets()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        FlagshipSectionCard(
                            title: isKo ? "즉시 확장 테스트 샌드박스" : "Live Expansion Sandbox",
                            icon: "play.rectangle",
                            tint: M.ok
                        ) {
                            VStack(alignment: .leading, spacing: 8) {
                                TextField(isKo ? "예: ;today 또는 ;mail 입력 후 엔터" : "Type trigger e.g. ;today", text: $testInput)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: testInput) { _, newVal in
                                        var m = TextExpanderMatcher()
                                        for ch in newVal {
                                            if let hit = m.appendCharacter(ch, snippets: snippets) {
                                                let out = TextExpanderMatcher.expand(snippet: hit, clipboardText: "샘플 클립보드")
                                                testOutput = out.text
                                                return
                                            }
                                        }
                                    }
                                if !testOutput.isEmpty {
                                    Text(testOutput)
                                        .font(M.Fonts.mono(11.5))
                                        .foregroundStyle(M.ink)
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(M.over, in: M.shape(9))
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            snippets = TextExpanderBroker.shared.currentSnippets()
            settings = TextExpanderBroker.shared.currentSettings()
            if selectedID == nil { selectedID = snippets.first?.id }
        }
    }

    private func saveSnippets() {
        TextExpanderBroker.shared.updateSnippets(snippets)
    }
}

struct TextExpanderPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var snippets = TextExpanderBroker.shared.currentSnippets()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("text.cursor", 15).foregroundStyle(M.accent)
                Text(isKo ? "텍스트 확장 · 스니펫" : "Text Expander").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
                StatusPill(label: "\(snippets.count)", tone: .accent)
            }
            ForEach(snippets.prefix(5)) { item in
                Button {
                    let expanded = TextExpanderMatcher.expand(snippet: item)
                    ClipboardProBroker.shared.copyPlainString(expanded.text)
                    appState.showToast(isKo ? "\(item.trigger) 확장 결과 복사됨" : "Copied \(item.trigger)")
                } label: {
                    HStack {
                        Text(item.trigger).font(M.Fonts.mono(11.5)).foregroundStyle(M.accent)
                        Text(item.title).font(M.Fonts.caption).foregroundStyle(M.ink).lineLimit(1)
                        Spacer()
                        Glyph("doc.on.doc", 11).foregroundStyle(M.sub)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(M.over, in: M.shape(9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .onAppear { snippets = TextExpanderBroker.shared.currentSnippets() }
    }
}
