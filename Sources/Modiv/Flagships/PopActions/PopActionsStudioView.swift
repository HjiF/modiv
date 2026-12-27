import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - PopActionsFlagshipModule (#24 PopClip + Easydict Replacement)

@MainActor
public struct PopActionsFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.popActionsID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(PopActionsStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(PopActionsPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let on = PopActionsBroker.shared.currentSettings().enabled
        return on ? "팝업 액션 ON" : "팝업 액션"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        PopActionsBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        PopActionsBroker.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "popactions_settings_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "popactions_settings_json"), !json.isEmpty {
            PopActionsBroker.shared.importSettingsJSON(json)
        }
        PopActionsBroker.shared.start()
    }

    public func suspend() { PopActionsBroker.shared.stop() }
    public func teardown() { PopActionsBroker.shared.teardown() }
}

// MARK: - PopActionsStudioView

struct PopActionsStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var settings: PopActionsSettings = PopActionsBroker.shared.currentSettings()
    @State private var sampleText: String = "https://modiv.ezbuilder.app/store?utm_source=demo&fbclid=abc123"
    @State private var lastResult: PopActionExecutionResult?
    @State private var newExcludedBundleID: String = ""

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        let available = PopTextTransformEngine.availableActions(for: sampleText, enabledActions: settings.enabledActions)
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "cursorarrow.click.2",
                        tint: M.accent,
                        title: isKo ? "활성 팝업 액션" : "Active Actions",
                        value: "\(settings.enabledActions.count)종",
                        subtitle: settings.enabled ? (isKo ? "드래그 선택 시 자동 팝업" : "Live on drag-select") : (isKo ? "대기 중" : "Standby")
                    )
                    FlagshipKPITile(
                        icon: "lock.shield.fill",
                        tint: M.ok,
                        title: isKo ? "보안 · 제외 앱" : "Protected Apps",
                        value: "\(settings.excludedBundleIDs.count)개",
                        subtitle: isKo ? "비밀번호 입력 자동 차단" : "Secure input blocked"
                    )
                }

                FlagshipToggleRow(
                    icon: "sparkles.rectangle.stack",
                    title: isKo ? "텍스트 드래그 선택 시 팝업 액션 바 표시 (PopClip 대체)" : "Show Floating Action Bar on Text Selection",
                    subtitle: isKo ? "손쉬운 사용 AXUIElement 기반 · 비밀번호 앱 자동 제외" : "Accessibility AX-powered · Auto-excluded in password apps",
                    isOn: Binding(
                        get: { settings.enabled },
                        set: { v in update { $0.enabled = v } }
                    )
                )

                // 실시간 선택 텍스트 액션 테스트 샌드박스
                FlagshipSectionCard(
                    title: isKo ? "실시간 선택 텍스트 액션 테스트 샌드박스" : "Live Selection Action Sandbox",
                    icon: "text.badge.checkmark",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            samplePresetChip(isKo ? "URL 세탁 샘플" : "URL Sample", "https://modiv.ezbuilder.app/store?utm_source=demo&fbclid=abc123")
                            samplePresetChip(isKo ? "즉시 계산 샘플" : "Math Sample", "199 USD to KRW")
                            samplePresetChip(isKo ? "영문 텍스트 샘플" : "Text Sample", "modiv zero residue native macos studio")
                            Spacer()
                        }

                        TextField(isKo ? "테스트할 텍스트를 입력하거나 붙여넣으세요..." : "Type or paste sample text...", text: $sampleText)
                            .textFieldStyle(.roundedBorder)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(available) { act in
                                    Button {
                                        lastResult = PopActionsBroker.shared.executeAction(act, on: sampleText, performSideEffects: true)
                                        if let res = lastResult {
                                            appState.showToast(res.summary)
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Glyph(act.iconSymbol, 11)
                                            Text(isKo ? act.titleKo : act.titleEn)
                                                .font(M.Fonts.label)
                                                .fontWeight(.semibold)
                                        }
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 11)
                                        .frame(height: 30)
                                        .background(M.primaryFill, in: M.shape(9))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if let res = lastResult {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    StatusPill(label: res.summary, tone: .ok)
                                    if res.copiedToClipboard {
                                        StatusPill(label: isKo ? "클립보드 복사됨" : "Copied", tone: .accent)
                                    }
                                }
                                Text(res.outputText)
                                    .font(M.Fonts.mono(11.5))
                                    .foregroundStyle(M.ink)
                                    .textSelection(.enabled)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(M.over, in: M.shape(10))
                        }
                    }
                }

                // 10종 액션 활성화 그리드
                FlagshipSectionCard(
                    title: isKo ? "팝업 바 액션 구성 (10종)" : "Action Bar Configuration",
                    icon: "square.grid.2x2",
                    tint: FlagshipPalette.indigo
                ) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(PopActionKind.allCases) { act in
                            let active = settings.enabledActions.contains(act)
                            Button {
                                update { st in
                                    if st.enabledActions.contains(act) {
                                        st.enabledActions.removeAll { $0 == act }
                                    } else {
                                        st.enabledActions.append(act)
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Glyph(act.iconSymbol, 12).foregroundStyle(active ? .white : M.accent)
                                    Text(isKo ? act.titleKo : act.titleEn).font(M.Fonts.label).fontWeight(.semibold)
                                    Spacer()
                                    Glyph(active ? "checkmark.circle.fill" : "circle", 12)
                                }
                                .foregroundStyle(active ? .white : M.ink)
                                .padding(.horizontal, 11)
                                .frame(height: 34)
                                .background(active ? M.primaryFill : M.over, in: M.shape(10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 제외 앱 관리
                FlagshipSectionCard(
                    title: isKo ? "팝업 제외 앱 (Bundle ID)" : "Excluded Applications",
                    icon: "nosign",
                    tint: FlagshipPalette.amber
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField("com.example.app", text: $newExcludedBundleID)
                                .textFieldStyle(.roundedBorder)
                            Action("plus", isKo ? "제외 추가" : "Exclude", kind: .soft) {
                                let b = newExcludedBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !b.isEmpty else { return }
                                update { if !$0.excludedBundleIDs.contains(b) { $0.excludedBundleIDs.append(b) } }
                                newExcludedBundleID = ""
                            }
                        }
                        ForEach(settings.excludedBundleIDs, id: \.self) { bid in
                            HStack {
                                Text(bid).font(M.Fonts.mono(11)).foregroundStyle(M.ink)
                                Spacer()
                                Button {
                                    update { $0.excludedBundleIDs.removeAll { $0 == bid } }
                                } label: {
                                    Glyph("trash", 11).foregroundStyle(M.sub)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(M.over, in: M.shape(8))
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear { settings = PopActionsBroker.shared.currentSettings() }
    }

    private func samplePresetChip(_ title: String, _ text: String) -> some View {
        Button {
            sampleText = text
            lastResult = nil
        } label: {
            Text(title)
                .font(M.Fonts.caption)
                .fontWeight(.semibold)
                .foregroundStyle(M.ink)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(M.over, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func update(_ mutate: (inout PopActionsSettings) -> Void) {
        PopActionsBroker.shared.updateSettings(mutate)
        settings = PopActionsBroker.shared.currentSettings()
    }
}

struct PopActionsPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var settings = PopActionsBroker.shared.currentSettings()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("cursorarrow.click.2", 15).foregroundStyle(M.accent)
                Text(isKo ? "선택 텍스트 팝업 액션" : "Pop Actions").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            FlagshipToggleRow(
                icon: "sparkles.rectangle.stack",
                title: isKo ? "드래그 팝업 바" : "Selection Bar",
                subtitle: "\(settings.enabledActions.count)종 활성",
                isOn: Binding(
                    get: { settings.enabled },
                    set: { v in PopActionsBroker.shared.updateSettings { $0.enabled = v }; settings = PopActionsBroker.shared.currentSettings() }
                )
            )
        }
        .padding(14)
        .onAppear { settings = PopActionsBroker.shared.currentSettings() }
    }
}
