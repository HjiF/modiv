import AppKit
import ModivCore
import SwiftUI

/// 누구나 3초 만에 커스텀 Mac 모듈을 제작(AI 프롬프트 · 노코드 조립 · 직접 코드)하고,
/// 설치·마켓 배포·내보내기 직전 7단계 필수 보안 게이트를 반드시 통과시키는 모듈 제작 스튜디오.
struct AIStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    var availableWidth: CGFloat = 1040

    enum CreationMode: CaseIterable, Hashable {
        case aiPrompt
        case noCode
        case codeEditor

        func label(ko: Bool) -> String {
            switch self {
            case .aiPrompt: return ko ? "AI 프롬프트" : "AI Prompt"
            case .noCode: return ko ? "노코드 조립" : "No-Code"
            case .codeEditor: return ko ? "코드 편집" : "Code"
            }
        }
    }

    enum RightMode: CaseIterable, Hashable {
        case livePreview
        case securityGate
        case sourceCode

        func label(ko: Bool) -> String {
            switch self {
            case .livePreview: return ko ? "미리보기" : "Preview"
            case .securityGate: return ko ? "보안 게이트" : "Security Gate"
            case .sourceCode: return ko ? "코드" : "Source"
            }
        }
    }

    @State private var creationMode: CreationMode = .aiPrompt
    @State private var promptText: String = AIPluginGenerator.inspirationPrompts.first ?? ""
    @State private var refineText: String = ""
    @State private var noCodeSpec: NoCodeModuleSpec = NoCodeModuleSpec()
    @State private var editableCode: String = ""
    @State private var isGenerating: Bool = false
    @State private var draft: GeneratedPluginDraft?
    @State private var previewTree: UITree?
    @State private var previewStateJSON: String = "{}"
    @State private var selectedPreviewID: String?
    @State private var rightMode: RightMode = .livePreview
    @State private var securityReport: SecurityGateReport?

    init(host: PluginHost, appState: ModivAppState, initialDraft: GeneratedPluginDraft? = nil, availableWidth: CGFloat = 1040) {
        self.host = host
        self.appState = appState
        self.availableWidth = availableWidth
        _draft = State(initialValue: initialDraft)
        _previewTree = State(initialValue: initialDraft?.previewTree)
        _editableCode = State(initialValue: initialDraft?.package.scriptSource ?? "")
    }

    private var isKo: Bool { appState.lang == .ko }

    /// 현재 편집 중인 드래프트 패키지의 SHA-256과 마지막 보안 게이트 통과 해시가 정확히 일치해야만 배포/설치 잠금 해제!
    private var isCurrentDraftSecurityCleared: Bool {
        guard let draft, let report = securityReport, report.passed else { return false }
        let liveHash = MarketplaceClient.sha256Hex(of: draft.package.payloadData)
        return report.sha256Hex == liveHash
    }

    var body: some View {
        let hPad: CGFloat = availableWidth < 660 ? 14 : 26
        let twoCol = availableWidth >= 820

        Group {
            if twoCol {
                let leftW = min(416, max(330, (availableWidth - hPad * 2) * 0.42))
                HStack(spacing: 14) {
                    leftBuilderPanel
                        .frame(width: leftW)
                        .frame(maxHeight: .infinity)
                        .elevatedCard(18)

                    rightPreviewPanel(stacked: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .elevatedCard(18)
                }
                .padding(.horizontal, hPad)
                .padding(.top, 0)
                .padding(.bottom, 18)
                .frame(maxWidth: 1120, maxHeight: .infinity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 14) {
                        leftBuilderPanel
                            .frame(maxWidth: .infinity)
                            .elevatedCard(18)

                        rightPreviewPanel(stacked: true)
                            .frame(maxWidth: .infinity, minHeight: 400)
                            .elevatedCard(18)
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, 0)
                    .padding(.bottom, 16)
                }
                .clipped()
            }
        }
    }

    // MARK: - Left 3-Mode Creator Panel

    private var leftBuilderPanel: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Glyph("sparkles", 15).foregroundStyle(M.accent)
                    Text(isKo ? "모듈 제작 스튜디오" : "Module Creator Studio")
                        .font(.system(size: 17, weight: .bold))
                    Spacer()
                    StatusPill(
                        label: isKo ? "보안 게이트 필수" : "Security Required",
                        icon: "lock.shield.fill",
                        tone: .accent
                    )
                }

                ModivSegmentedControl(items: CreationMode.allCases, selection: $creationMode) { mode in
                    mode.label(ko: isKo)
                }

                switch creationMode {
                case .aiPrompt:
                    aiPromptComposer
                case .noCode:
                    noCodeComposer
                case .codeEditor:
                    directCodeComposer
                }
            }
            .padding(16)
        }
        .clipped()
    }

    private var aiPromptComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(appState.t("ai.engine"))
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                Picker("", selection: $appState.selectedAIProvider) {
                    ForEach(AIProviderKind.allCases) { provider in
                        Text(provider.rawValue).tag(provider)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible(minimum: 0)), GridItem(.flexible(minimum: 0))], spacing: 6) {
                ForEach(AIPluginGenerator.inspirationPrompts(lang: appState.lang), id: \.self) { idea in
                    Button {
                        promptText = idea
                        Task { await runGenerate() }
                    } label: {
                        Text(idea)
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.ink)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(promptText == idea ? M.selectedRow : M.over, in: M.shape(10))
                    }
                    .buttonStyle(.plain)
                }
            }

            TextEditor(text: $promptText)
                .font(M.Fonts.body)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .padding(10)
                .frame(height: 82)
                .background(M.over, in: M.shape(12))

            HStack(spacing: 8) {
                Primary(title: isGenerating ? appState.t("ai.generating") : appState.t("ai.generate"), icon: "wand.and.stars") {
                    Task { await runGenerate() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(isGenerating || promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                KeyCap(label: "⌘⏎")
                Spacer()
            }

            if let draft {
                HStack(spacing: 8) {
                    Field(hint: isKo ? "대화형 수정 (예: 복사 버튼 추가)" : "Follow-up refinement...", value: $refineText, icon: "text.bubble")
                    Action("arrow.triangle.2.circlepath", appState.t("ai.refine"), kind: .soft) {
                        Task { await runRefine(existing: draft.package) }
                    }
                    .disabled(isGenerating || refineText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var noCodeComposer: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 5) {
                Text(isKo ? "블루프린트 유형" : "Blueprint Type")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                FlowChipLayout(spacing: 6, rowSpacing: 6) {
                    ForEach(NoCodeBlueprintKind.allCases) { kind in
                        let selected = noCodeSpec.blueprint == kind
                        Button {
                            noCodeSpec.blueprint = kind
                            noCodeSpec.iconSymbol = kind.defaultIcon
                            noCodeSpec.category = kind.defaultCategory
                        } label: {
                            HStack(spacing: 5) {
                                Glyph(kind.defaultIcon, 11)
                                Text(kind.title(isKo: isKo))
                                    .font(M.Fonts.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? M.selectedInk : M.ink)
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(selected ? M.selectedRow : M.over, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Field(hint: isKo ? "모듈 이름" : "Module Name", value: $noCodeSpec.name, icon: "tag")
            Field(hint: isKo ? "한 줄 설명" : "Short subtitle", value: $noCodeSpec.subtitle, icon: "text.alignleft")
            Field(hint: isKo ? "기본 예시 입력값" : "Sample input", value: $noCodeSpec.sampleInput, icon: "doc.text")

            VStack(alignment: .leading, spacing: 5) {
                Text(isKo ? "아이콘" : "Icon")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(NoCodeModuleCompiler.iconChoices, id: \.self) { sym in
                        let active = noCodeSpec.iconSymbol == sym
                        Button {
                            noCodeSpec.iconSymbol = sym
                        } label: {
                            Glyph(sym, 13)
                                .foregroundStyle(active ? .white : M.ink)
                                .frame(maxWidth: .infinity, minHeight: 30)
                                .background(active ? M.primaryFill : M.over, in: M.shape(8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Glyph("doc.on.clipboard", 12.5).foregroundStyle(M.accent)
                Text(isKo ? "클립보드 복사 권한 허용" : "Allow Clipboard Copy")
                    .font(M.Fonts.label)
                Spacer()
                Button { noCodeSpec.allowClipboard.toggle() } label: {
                    ModivSwitch(isOn: noCodeSpec.allowClipboard)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(M.over, in: M.shape(10))

            Primary(title: isKo ? "노코드 모듈 즉시 조립" : "Build No-Code Module", icon: "hammer.fill") {
                buildNoCodeDraft()
            }
        }
    }

    private var directCodeComposer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("plugin.js (initialState · handleAction · render)")
                    .font(M.Fonts.mono(10.5))
                    .foregroundStyle(M.sub)
                Spacer()
                if draft == nil {
                    Action("doc.badge.plus", isKo ? "기본 템플릿" : "Starter", kind: .soft) {
                        buildNoCodeDraft()
                    }
                }
            }

            TextEditor(text: $editableCode)
                .font(M.Fonts.mono(11.5))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 240)
                .background(M.canvas, in: M.shape(12))
                .onChange(of: editableCode) { _, _ in
                    // 코드가 1바이트라도 수정되면 기존 보안 통과 상태를 즉시 무효화해 재검사 강제!
                    securityReport = nil
                }

            HStack(spacing: 8) {
                Primary(title: isKo ? "코드 반영 · 미리보기" : "Apply & Preview", icon: "play.fill") {
                    applyEditedCode()
                }
                .disabled(editableCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
        }
    }

    // MARK: - Right Preview & Mandatory Final Security Gate Panel

    private func rightPreviewPanel(stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let draft {
                    Glyph(draft.package.manifest.iconSymbol, 16).foregroundStyle(M.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(draft.package.manifest.name)
                            .font(M.Fonts.heading)
                            .lineLimit(1)
                        Text(verbatim: "\(draft.package.manifest.id) · v\(draft.package.manifest.version)")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                    }
                } else {
                    Text(isKo ? "실시간 미리보기" : "Live Preview")
                        .font(M.Fonts.heading)
                }
                Spacer(minLength: 4)
                ModivSegmentedControl(items: RightMode.allCases, selection: $rightMode) { mode in
                    mode.label(ko: isKo)
                }
            }

            if let draft, let tree = previewTree {
                switch rightMode {
                case .livePreview:
                    NativeReconcilerView(
                        tree: tree,
                        selectedItemID: $selectedPreviewID,
                        compact: stacked
                    ) { actionID, payload in
                        runPreviewAction(package: draft.package, actionID: actionID, payload: payload)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: stacked ? 240 : 0, maxHeight: .infinity, alignment: .top)
                    .background(M.canvas, in: M.shape(14))

                case .securityGate:
                    securityGateDetailView(draft: draft, stacked: stacked)

                case .sourceCode:
                    ScrollView {
                        Text(draft.package.scriptSource ?? "")
                            .font(M.Fonts.mono(11.5))
                            .foregroundStyle(M.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: stacked ? 240 : 0, maxHeight: .infinity)
                    .background(M.canvas, in: M.shape(14))
                }

                // 하단 필수 최종 보안 게이트 + 설치/배포 바
                mandatoryGateFooter(draft: draft)
            } else {
                VStack(spacing: 10) {
                    Glyph("wand.and.stars", 30).foregroundStyle(M.accent)
                    Text(isKo ? "AI 프롬프트 · 노코드 · 코드 중 원하는 방식으로 모듈을 만드세요" : "Build with AI Prompt, No-Code Blueprint, or Direct Code")
                        .font(M.Fonts.title)
                        .multilineTextAlignment(.center)
                    Text(isKo ? "모든 모듈은 마지막 7단계 필수 보안 게이트 통과 후에만 설치·배포됩니다" : "Every module must pass the mandatory 7-stage Security Gate before install or publish")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: stacked ? 220 : 0, maxHeight: .infinity)
                .background(M.canvas, in: M.shape(14))
            }
        }
        .padding(16)
    }

    private func securityGateDetailView(draft: GeneratedPluginDraft, stacked: Bool) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                if let report = securityReport {
                    HStack(spacing: 8) {
                        StatusPill(
                            label: report.passed
                                ? (isKo ? "7단계 보안 통과 · \(report.grade)" : "7/7 Passed · \(report.grade)")
                                : (isKo ? "보안 위반 차단" : "Blocked"),
                            icon: report.passed ? "checkmark.shield.fill" : "xmark.shield.fill",
                            tone: report.passed ? .ok : .danger
                        )
                        if report.renderLatencyMs > 0 {
                            StatusPill(label: String(format: "%.2f ms", report.renderLatencyMs), icon: "bolt.fill", tone: .accent)
                        }
                        Spacer()
                        Text(verbatim: "SHA \(report.sha256Hex.prefix(12))")
                            .font(M.Fonts.mono(10.5))
                            .foregroundStyle(M.sub)
                    }

                    ForEach(report.checks) { check in
                        HStack(alignment: .top, spacing: 9) {
                            Glyph(
                                check.status == .passed ? "checkmark.circle.fill" : (check.status == .warning ? "exclamationmark.triangle.fill" : "xmark.octagon.fill"),
                                13.5
                            )
                            .foregroundStyle(check.status == .passed ? M.ok : (check.status == .warning ? M.warn : M.danger))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isKo ? check.titleKo : check.titleEn)
                                    .font(M.Fonts.label)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(M.ink)
                                Text(check.detail)
                                    .font(M.Fonts.caption)
                                    .foregroundStyle(check.status == .failed ? M.danger : M.sub)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(M.card, in: M.shape(11))
                    }
                } else {
                    VStack(spacing: 10) {
                        Glyph("lock.shield", 28).foregroundStyle(M.accent)
                        Text(isKo ? "아직 최종 보안 검사를 실행하지 않았습니다" : "Final Security Gate Not Run Yet")
                            .font(M.Fonts.title)
                        Text(isKo ? "하단의 [최종 보안 검사 실행]을 눌러 7단계 보안·속도 검증을 통과해야 설치·배포 잠금이 해제됩니다." : "Run the mandatory 7-stage security & speed check below to unlock Install & Publish.")
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.sub)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, minHeight: stacked ? 240 : 0, maxHeight: .infinity)
        .background(M.canvas, in: M.shape(14))
    }

    private func mandatoryGateFooter(draft: GeneratedPluginDraft) -> some View {
        let cleared = isCurrentDraftSecurityCleared
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Glyph(cleared ? "checkmark.shield.fill" : "lock.shield.fill", 13)
                    .foregroundStyle(cleared ? M.ok : M.warn)
                Text(cleared
                     ? (isKo ? "최종 보안 검사 통과 완료 — 설치 및 스토어 배포 가능" : "Security Gate Passed — Ready to Install & Publish")
                     : (isKo ? "마지막 단계 필수: 설치·배포 전 7단계 보안 검사를 실행하세요" : "Mandatory final step: Run 7-stage Security Gate before installing"))
                    .font(M.Fonts.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(cleared ? M.ok : M.ink)
                    .lineLimit(1)
                Spacer()
                if let r = securityReport, !r.passed {
                    Text(isKo ? "차단 \(r.blockingReasons.count)건" : "\(r.blockingReasons.count) blocked")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.danger)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background((cleared ? M.ok : M.warn).opacity(0.11), in: M.shape(10))

            HStack(spacing: 8) {
                if !cleared {
                    Primary(title: isKo ? "최종 보안 검사 실행 (필수)" : "Run Security Gate (Required)", icon: "checkmark.shield") {
                        runMandatorySecurityGate(for: draft.package)
                    }
                } else {
                    Primary(title: appState.t("ai.install_now"), icon: "arrow.down.circle") {
                        do {
                            _ = try host.installPackage(draft.package)
                            appState.activePluginID = draft.package.id
                            appState.selectedTab = .modules
                            appState.showToast("\(draft.package.manifest.name) \(appState.t("common.installed"))")
                        } catch {
                            appState.showToast(error.localizedDescription)
                        }
                    }
                    Action("icloud.and.arrow.up", appState.t("ai.publish_market"), kind: .soft) {
                        do {
                            let published = try host.publishToMarketplace(draft.package)
                            appState.showToast(isKo ? "\(published.entry.manifest.name) 스토어 배포 완료" : "Published \(published.entry.manifest.name)")
                        } catch {
                            appState.showToast(error.localizedDescription)
                        }
                    }
                    Action("square.and.arrow.down", appState.t("ai.export_pkg"), kind: .soft) {
                        exportPackage(draft.package)
                    }
                    Tool("arrow.clockwise", isKo ? "보안 재검사" : "Re-run Audit", side: 30) {
                        runMandatorySecurityGate(for: draft.package)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Actions

    private func runGenerate() async {
        isGenerating = true
        defer { isGenerating = false }
        do {
            let generated = try await host.aiGenerator.generatePlugin(
                prompt: promptText,
                provider: appState.selectedAIProvider
            )
            draft = generated
            previewTree = generated.previewTree
            editableCode = generated.package.scriptSource ?? ""
            securityReport = nil // 최종 보안 게이트는 마지막 단계에서 명시 검증!
            if let src = generated.package.scriptSource {
                previewStateJSON = (try? host.scriptSandbox.initialState(script: src)) ?? "{}"
            }
            rightMode = .livePreview
            appState.showToast(isKo ? "\(generated.package.manifest.name) 초안 완성 — 마지막 보안 검사를 실행하세요" : "Draft ready — run final Security Gate")
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }

    private func runRefine(existing: ModivPackage) async {
        isGenerating = true
        defer { isGenerating = false }
        do {
            let updated = try await host.aiGenerator.refinePlugin(
                existing: existing,
                instruction: refineText,
                provider: appState.selectedAIProvider
            )
            draft = updated
            previewTree = updated.previewTree
            editableCode = updated.package.scriptSource ?? ""
            securityReport = nil
            refineText = ""
            appState.showToast(isKo ? "수정 반영 완료 — 보안 재검사 필요" : "Refined — re-run Security Gate")
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }

    private func buildNoCodeDraft() {
        let start = CFAbsoluteTimeGetCurrent()
        let pkg = NoCodeModuleCompiler.compile(spec: noCodeSpec)
        editableCode = pkg.scriptSource ?? ""
        securityReport = nil
        do {
            let src = pkg.scriptSource ?? ""
            let st = try host.scriptSandbox.initialState(script: src, manifest: pkg.manifest, lang: appState.lang)
            let res = try host.scriptSandbox.render(script: src, manifest: pkg.manifest, stateJSON: st, surface: .commandBar, lang: appState.lang)
            previewStateJSON = st
            previewTree = res.tree
            draft = GeneratedPluginDraft(
                package: pkg,
                previewTree: res.tree,
                providerUsed: .instantBuilder,
                generationMs: (CFAbsoluteTimeGetCurrent() - start) * 1000.0,
                auditChecks: []
            )
            rightMode = .livePreview
            appState.showToast(isKo ? "\(pkg.manifest.name) 조립 완료 — 보안 검사 후 설치하세요" : "Blueprint built — run Security Gate")
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }

    private func applyEditedCode() {
        let baseManifest = draft?.package.manifest ?? NoCodeModuleCompiler.compile(spec: noCodeSpec).manifest
        let sha = MarketplaceClient.sha256Hex(of: Data(editableCode.utf8))
        let updatedPkg = ModivPackage(manifest: baseManifest, scriptSource: editableCode, sha256Hex: sha)
        securityReport = nil
        do {
            let st = try host.scriptSandbox.initialState(script: editableCode, manifest: baseManifest, lang: appState.lang)
            let res = try host.scriptSandbox.render(script: editableCode, manifest: baseManifest, stateJSON: st, surface: .commandBar, lang: appState.lang)
            previewStateJSON = st
            previewTree = res.tree
            draft = GeneratedPluginDraft(
                package: updatedPkg,
                previewTree: res.tree,
                providerUsed: .instantBuilder,
                generationMs: res.latencyMs,
                auditChecks: []
            )
            rightMode = .livePreview
            appState.showToast(isKo ? "코드 미리보기 갱신됨 (설치 전 보안 검사 필수)" : "Preview updated (Security Gate required)")
        } catch {
            draft = GeneratedPluginDraft(
                package: updatedPkg,
                previewTree: previewTree ?? UITree(surface: SurfaceKind.commandBar.rawValue, root: UINode(id: "err", type: .text, content: error.localizedDescription)),
                providerUsed: .instantBuilder,
                generationMs: 0,
                auditChecks: []
            )
            runMandatorySecurityGate(for: updatedPkg)
        }
    }

    private func runMandatorySecurityGate(for package: ModivPackage) {
        let report = host.runSecurityGate(for: package)
        securityReport = report
        rightMode = .securityGate
        if report.passed {
            appState.showToast(isKo ? "7단계 필수 보안 게이트 통과 (\(String(format: "%.2f ms", report.renderLatencyMs)))" : "7/7 Security Gate Passed")
        } else {
            appState.showToast(isKo ? "보안 위반 감지: \(report.blockingReasons.first ?? "")" : "Security Blocked")
        }
    }

    private func runPreviewAction(package: ModivPackage, actionID: String, payload: [String: JSONValue]) {
        guard let src = package.scriptSource else { return }
        if let result = try? host.scriptSandbox.handleAction(
            script: src,
            manifest: package.manifest,
            stateJSON: previewStateJSON,
            actionID: actionID,
            payload: payload,
            surface: .commandBar,
            lang: appState.lang
        ) {
            previewStateJSON = result.stateJSON
            previewTree = result.tree
            for effect in result.effects where effect.kind == "copy_clipboard" {
                if let text = effect.text {
                    host.onCopyToClipboard?(text)
                    appState.showToast(appState.t("common.copied"))
                }
            }
        }
    }

    private func exportPackage(_ package: ModivPackage) {
        let panel = NSSavePanel()
        panel.title = appState.t("ai.export_pkg")
        panel.nameFieldStringValue = "\(package.id).modivpkg"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try host.marketplace.exportModivPkg(package, to: url)
            appState.showToast(url.lastPathComponent)
        } catch {
            appState.showToast(error.localizedDescription)
        }
    }
}
