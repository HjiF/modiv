import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

/// Stage 2B Flagship #1 Studio Module (`modiv.clipboard`).
@MainActor
public struct ClipboardFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.clipboardID

    public init() {}

    public func makeHubStudioView(
        host: PluginHost,
        appState: ModivAppState,
        availableWidth: CGFloat
    ) -> AnyView {
        AnyView(
            ClipboardHubStudioView(
                store: ClipboardStudioStore.shared,
                host: host,
                appState: appState,
                availableWidth: availableWidth
            )
        )
    }

    public func makePopoverCompactView(
        host: PluginHost,
        appState: ModivAppState
    ) -> AnyView {
        AnyView(
            ClipboardPopoverCompactView(
                store: ClipboardStudioStore.shared,
                host: host,
                appState: appState
            )
        )
    }

    public func liveMenuBarSummary() -> String {
        let count = ClipboardStudioStore.shared.cachedTotalCount
        if ClipboardProBroker.shared.purePasteDefault {
            return "Clip \(count) · Pure"
        }
        return "Clip \(count)"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        ClipboardProBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        ClipboardStudioStore.shared.activate(host: host)
    }

    public func suspend() {
        ClipboardStudioStore.shared.suspend()
    }

    public func teardown() {
        ClipboardStudioStore.shared.teardown()
    }
}

// MARK: - Observable Store

@MainActor
final class ClipboardStudioStore: ObservableObject {
    static let shared = ClipboardStudioStore()

    @Published var entries: [ClipboardEntry] = []
    @Published var pinboards: [ClipboardPinboard] = []
    @Published var query: String = ""
    @Published var selectedKind: ClipboardItemKind? = nil
    @Published var selectedPinboardID: String = ClipboardPinboard.allBoardID
    @Published var selectedEntryID: String? = nil
    @Published var isGridMode: Bool = true
    @Published var purePaste: Bool = true
    @Published var stripUTM: Bool = true
    @Published var lastSearchMs: Double = 0.0
    @Published var cachedTotalCount: Int = 0
    @Published var isRunningOCR: Bool = false
    @Published var blockedCount: Int = 0
    @Published var accessibilityGranted: Bool = false

    private weak var boundHost: PluginHost?
    private var isActive: Bool = false

    private init() {}

    func activate(host: PluginHost) {
        boundHost = host
        if let dirs = try? host.vault.ensurePluginVault(pluginID: FlagshipCatalog.clipboardID) {
            ClipboardProBroker.shared.configureVault(dataDirectory: dirs.data, cacheDirectory: dirs.cache)
        }
        loadPreferences(from: host)
        ClipboardProBroker.shared.setChangeHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.reload()
            }
        }
        ClipboardProBroker.shared.startMonitoring(captureInitial: true)
        isActive = true
        refreshPermissions()
        reload()
    }

    func suspend() {
        isActive = false
        ClipboardProBroker.shared.stopMonitoring()
    }

    func teardown() {
        isActive = false
        ClipboardProBroker.shared.teardown()
        entries = []
        pinboards = []
        selectedEntryID = nil
        cachedTotalCount = 0
        boundHost = nil
    }

    func ensureActivated(host: PluginHost) {
        if !isActive || boundHost !== host {
            activate(host: host)
        }
    }

    func refreshPermissions() {
        accessibilityGranted = PermissionCenter.shared.isGranted(.accessibility)
    }

    func reload() {
        let res = ClipboardProBroker.shared.search(
            query: query,
            kind: selectedKind,
            pinboardID: selectedPinboardID,
            limit: 180
        )
        entries = res.entries
        lastSearchMs = res.elapsedMs
        cachedTotalCount = res.totalCount
        pinboards = ClipboardProBroker.shared.listPinboards()
        blockedCount = ClipboardProBroker.shared.blockedCaptureCount

        if let sel = selectedEntryID, !entries.contains(where: { $0.id == sel }) {
            selectedEntryID = entries.first?.id
        } else if selectedEntryID == nil {
            selectedEntryID = entries.first?.id
        }
    }

    func togglePurePaste() {
        purePaste.toggle()
        ClipboardProBroker.shared.purePasteDefault = purePaste
        try? boundHost?.vault.setKV(pluginID: FlagshipCatalog.clipboardID, key: "pure_paste", value: purePaste ? "true" : "false")
    }

    func toggleStripUTM() {
        stripUTM.toggle()
        ClipboardProBroker.shared.autoStripTrackingParams = stripUTM
        try? boundHost?.vault.setKV(pluginID: FlagshipCatalog.clipboardID, key: "strip_utm", value: stripUTM ? "true" : "false")
    }

    func captureNow() {
        _ = ClipboardProBroker.shared.captureCurrentPasteboard()
        reload()
    }

    func paste(entry: ClipboardEntry, plain: Bool, appState: ModivAppState) {
        let outcome = ClipboardProBroker.shared.pasteEntry(entry, asPlainText: plain)
        let isKo = appState.lang == .ko
        switch outcome {
        case .pastedViaCGEvent:
            appState.showToast(plain ? (isKo ? "순수 텍스트 붙여넣기 완료" : "Pure Paste sent") : (isKo ? "즉시 붙여넣기 완료" : "Pasted immediately"))
        case .copiedFallbackNoAccessibility:
            appState.showToast(plain ? (isKo ? "순수 텍스트로 복사됨" : "Copied as plain text") : (isKo ? "클립보드에 복사됨" : "Copied to clipboard"))
        case .failed:
            appState.showToast(isKo ? "복사 실패" : "Copy failed")
        }
    }

    func runOCR(for entry: ClipboardEntry, appState: ModivAppState) {
        guard !isRunningOCR else { return }
        isRunningOCR = true
        Task { @MainActor [weak self] in
            let text = await ClipboardProBroker.shared.performOCR(entryID: entry.id)
            guard let self else { return }
            self.isRunningOCR = false
            self.reload()
            let isKo = appState.lang == .ko
            if let text, !text.isEmpty {
                appState.showToast(isKo ? "OCR 추출 완료 (\(text.count)자)" : "OCR extracted (\(text.count) chars)")
            } else {
                appState.showToast(isKo ? "인식된 텍스트가 없습니다" : "No text recognized")
            }
        }
    }

    func createPinboard(name: String) {
        let nextTint = pinboards.count % FlagshipPalette.all.count
        _ = ClipboardProBroker.shared.createPinboard(name: name, tintIndex: nextTint)
        reload()
    }

    func deletePinboard(id: String) {
        if selectedPinboardID == id {
            selectedPinboardID = ClipboardPinboard.allBoardID
        }
        ClipboardProBroker.shared.deletePinboard(id: id)
        reload()
    }

    private func loadPreferences(from host: PluginHost) {
        if let v = try? host.vault.getKV(pluginID: FlagshipCatalog.clipboardID, key: "pure_paste") {
            purePaste = (v != "false")
        } else {
            purePaste = host.purePasteEnabled
        }
        if let v = try? host.vault.getKV(pluginID: FlagshipCatalog.clipboardID, key: "strip_utm") {
            stripUTM = (v != "false")
        }
        if let d = try? host.vault.getKV(pluginID: FlagshipCatalog.clipboardID, key: "retention_days"),
           let days = Int(d) {
            ClipboardProBroker.shared.retentionDays = max(1, days)
        }
        ClipboardProBroker.shared.purePasteDefault = purePaste
        ClipboardProBroker.shared.autoStripTrackingParams = stripUTM
    }
}

// MARK: - Main Hub Studio View

struct ClipboardHubStudioView: View {
    @ObservedObject var store: ClipboardStudioStore
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var newPinboardName: String = ""
    @State private var isCreatingPinboard: Bool = false

    private var isKo: Bool { appState.lang == .ko }
    private var showSideInspector: Bool { availableWidth >= 940 }
    private var showPinboardRail: Bool { availableWidth >= 700 }

    private var selectedEntry: ClipboardEntry? {
        store.entries.first { $0.id == store.selectedEntryID } ?? store.entries.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topToolbar
            typeFilterBar

            if !store.accessibilityGranted {
                FlagshipPermissionBanner(kind: .accessibility, lang: appState.lang) {
                    store.refreshPermissions()
                }
            }

            mainContentArea
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { store.ensureActivated(host: host) }
        .onChange(of: store.query) { _, _ in store.reload() }
        .onChange(of: store.selectedKind) { _, _ in store.reload() }
        .onChange(of: store.selectedPinboardID) { _, _ in store.reload() }
    }

    private var topToolbar: some View {
        HStack(spacing: 8) {
            Field(
                hint: isKo ? "즉시 검색 (텍스트 · 코드 · 색상 · OCR · 앱)" : "Instant search (text, code, color, OCR, app)",
                value: $store.query
            )
            .frame(minWidth: 150, maxWidth: .infinity)

            if availableWidth >= 780 {
                StatusPill(
                    label: String(format: "%.1f ms", store.lastSearchMs),
                    icon: "bolt.fill",
                    tone: .ok
                )
            }

            Button {
                store.toggleStripUTM()
                appState.showToast(
                    store.stripUTM
                        ? (isKo ? "URL 추적 파라미터 자동 제거 켜짐" : "Auto UTM strip enabled")
                        : (isKo ? "URL 추적 파라미터 자동 제거 꺼짐" : "Auto UTM strip disabled")
                )
            } label: {
                StatusPill(
                    label: isKo ? "UTM 제거" : "Strip UTM",
                    icon: "link",
                    tone: store.stripUTM ? .accent : .neutral
                )
            }
            .buttonStyle(.plain)

            if availableWidth >= 860 {
                StatusPill(
                    label: availableWidth >= 1040
                        ? (isKo ? "비밀번호 앱 11종 차단" : "11 Vaults Blocked")
                        : (isKo ? "보안 차단" : "Vault Safe"),
                    icon: "lock.shield.fill",
                    tone: .neutral
                )
            }

            Tool(
                store.isGridMode ? "list.bullet" : "square.grid.2x2",
                store.isGridMode ? (isKo ? "리스트 보기" : "List View") : (isKo ? "그리드 보기" : "Grid View"),
                side: 30
            ) {
                withAnimation(.easeOut(duration: 0.16)) {
                    store.isGridMode.toggle()
                }
            }

            Tool("arrow.clockwise", isKo ? "현재 클립보드 캡처" : "Capture Now", side: 30) {
                store.captureNow()
            }

            Action("trash", isKo ? "비고정 비우기" : "Clear", kind: .soft) {
                let removed = ClipboardProBroker.shared.clearUnpinnedHistory()
                store.reload()
                appState.showToast(isKo ? "\(removed)건 정리 완료" : "Cleared \(removed) items")
            }
        }
        .padding(12)
        .elevatedCard(16)
    }

    private var typeFilterBar: some View {
        FlowChipLayout(spacing: 6, rowSpacing: 6) {
            filterChip(label: isKo ? "전체 (\(store.cachedTotalCount))" : "All (\(store.cachedTotalCount))", icon: "tray.full", selected: store.selectedKind == nil) {
                store.selectedKind = nil
            }
            ForEach(ClipboardItemKind.allCases) { kind in
                filterChip(label: kind.label(isKo: isKo), icon: kind.iconSymbol, selected: store.selectedKind == kind) {
                    store.selectedKind = (store.selectedKind == kind) ? nil : kind
                }
            }
        }
    }

    private func filterChip(label: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Glyph(icon, 11)
                Text(label)
                    .font(M.Fonts.label.monospacedDigit())
                    .fontWeight(selected ? .semibold : .medium)
            }
            .foregroundStyle(selected ? M.selectedInk : M.sub)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(selected ? M.selectedRow : M.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var mainContentArea: some View {
        HStack(alignment: .top, spacing: 12) {
            if showPinboardRail {
                pinboardSideRail
                    .frame(width: 176)
            }

            cardsFeed
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showSideInspector, let entry = selectedEntry {
                ClipboardDetailInspectorView(
                    entry: entry,
                    pinboards: store.pinboards,
                    isRunningOCR: store.isRunningOCR,
                    isKo: isKo,
                    onPaste: { plain in store.paste(entry: entry, plain: plain, appState: appState) },
                    onRunOCR: { store.runOCR(for: entry, appState: appState) },
                    onCopyText: { text in
                        ClipboardProBroker.shared.copyPlainString(text)
                        appState.showToast(isKo ? "복사 완료" : "Copied")
                    },
                    onCleanURL: {
                        let cleaned = ClipboardProBroker.cleanTrackingParameters(from: entry.rawText).cleaned
                        ClipboardProBroker.shared.copyPlainString(cleaned)
                        appState.showToast(isKo ? "클린 URL 복사 완료" : "Clean URL copied")
                    },
                    onTogglePin: {
                        ClipboardProBroker.shared.togglePin(entryID: entry.id)
                        store.reload()
                    },
                    onAssignPinboard: { boardID, assigned in
                        ClipboardProBroker.shared.assign(entryID: entry.id, toPinboard: boardID, assigned: assigned)
                        store.reload()
                    },
                    onDelete: {
                        ClipboardProBroker.shared.deleteEntry(id: entry.id)
                        store.reload()
                    }
                )
                .frame(width: 310)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pinboardSideRail: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(isKo ? "핀보드" : "Pinboards")
                    .font(M.Fonts.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(M.sub)
                Spacer()
                Tool("plus", isKo ? "새 핀보드" : "New Pinboard", side: 22) {
                    isCreatingPinboard.toggle()
                }
            }
            .padding(.horizontal, 6)

            if isCreatingPinboard {
                HStack(spacing: 4) {
                    TextField(isKo ? "보드 이름" : "Board name", text: $newPinboardName)
                        .textFieldStyle(.plain)
                        .font(M.Fonts.label)
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                        .background(M.over, in: M.shape(8))
                        .onSubmit { commitNewPinboard() }
                    Tool("checkmark", isKo ? "추가" : "Add", selected: true, side: 24) {
                        commitNewPinboard()
                    }
                }
            }

            pinboardRow(id: ClipboardPinboard.allBoardID, title: isKo ? "전체 히스토리" : "All History", icon: "clock.arrow.circlepath", tint: M.accent, removable: false)
            pinboardRow(id: ClipboardPinboard.pinnedBoardID, title: isKo ? "고정 항목" : "Pinned", icon: "pin.fill", tint: FlagshipPalette.amber, removable: false)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(store.pinboards) { board in
                        pinboardRow(
                            id: board.id,
                            title: board.name,
                            icon: "folder.fill",
                            tint: FlagshipPalette.series(board.tintIndex),
                            removable: true
                        )
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 4) {
                Text(isKo ? "프라이버시 가드" : "Privacy Guard")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                Text(isKo ? "차단됨: \(store.blockedCount)건" : "Blocked: \(store.blockedCount)")
                    .font(M.Fonts.metric)
                    .foregroundStyle(M.ink)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(M.over, in: M.shape(10))
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .elevatedCard(16)
    }

    private func pinboardRow(id: String, title: String, icon: String, tint: Color, removable: Bool) -> some View {
        let selected = store.selectedPinboardID == id
        return HStack(spacing: 7) {
            Button {
                store.selectedPinboardID = id
            } label: {
                HStack(spacing: 7) {
                    Glyph(icon, 11.5)
                        .foregroundStyle(selected ? M.selectedInk : tint)
                    Text(title)
                        .font(M.Fonts.label)
                        .fontWeight(selected ? .semibold : .medium)
                        .foregroundStyle(selected ? M.selectedInk : M.ink)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                }
                .padding(.horizontal, 8)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if removable {
                Tool("xmark", isKo ? "삭제" : "Delete", side: 20) {
                    store.deletePinboard(id: id)
                }
                .padding(.trailing, 4)
            }
        }
        .background(selected ? M.selectedRow : Color.clear, in: M.shape(9))
    }

    @ViewBuilder
    private var cardsFeed: some View {
        if store.entries.isEmpty {
            FlagshipEmptyState(
                icon: "doc.on.clipboard",
                title: isKo ? "저장된 클립보드 항목이 없습니다" : "No clipboard items yet",
                subtitle: isKo
                    ? "텍스트, 코드, 색상(#HEX), 이미지, 링크, 파일을 복사하면 자동으로 분류되어 볼트에 격리 저장됩니다."
                    : "Copy text, code, colors (#HEX), images, links, or files to capture them into your isolated vault.",
                actionTitle: isKo ? "현재 클립보드 가져오기" : "Capture Current Pasteboard",
                actionIcon: "arrow.down.doc"
            ) {
                store.captureNow()
            }
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                if store.isGridMode {
                    let cols = [GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 10)]
                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(Array(store.entries.enumerated()), id: \.element.id) { idx, entry in
                            cardView(entry: entry, index: idx)
                        }
                    }
                    .padding(.bottom, 12)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(store.entries.enumerated()), id: \.element.id) { idx, entry in
                            cardView(entry: entry, index: idx)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func cardView(entry: ClipboardEntry, index: Int) -> some View {
        ClipboardEntryCard(
            entry: entry,
            isSelected: store.selectedEntryID == entry.id,
            isGrid: store.isGridMode,
            shortcutIndex: index < 9 ? index + 1 : nil,
            isKo: isKo,
            onSelect: { store.selectedEntryID = entry.id },
            onPrimaryPaste: { store.paste(entry: entry, plain: store.purePaste, appState: appState) },
            onPurePaste: { store.paste(entry: entry, plain: true, appState: appState) },
            onTogglePin: {
                ClipboardProBroker.shared.togglePin(entryID: entry.id)
                store.reload()
            },
            onDelete: {
                ClipboardProBroker.shared.deleteEntry(id: entry.id)
                store.reload()
            }
        )
    }

    private func commitNewPinboard() {
        let name = newPinboardName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        store.createPinboard(name: name)
        newPinboardName = ""
        isCreatingPinboard = false
    }
}

// MARK: - Popover Keyboard-First Compact View (Maccy Style Cmd+1..9)

struct ClipboardPopoverCompactView: View {
    @ObservedObject var store: ClipboardStudioStore
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Field(hint: isKo ? "클립보드 즉시 검색..." : "Instant search...", value: $store.query)
                Tool("doc.plaintext", "Pure Paste", selected: store.purePaste, side: 30) {
                    store.togglePurePaste()
                }
            }

            // Compact type pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    compactChip(label: isKo ? "전체" : "All", selected: store.selectedKind == nil) {
                        store.selectedKind = nil
                    }
                    ForEach(ClipboardItemKind.allCases) { kind in
                        compactChip(label: kind.label(isKo: isKo), selected: store.selectedKind == kind) {
                            store.selectedKind = (store.selectedKind == kind) ? nil : kind
                        }
                    }
                }
            }

            // Keyboard-first Cmd+1..9 list
            if store.entries.isEmpty {
                Spacer()
                VStack(spacing: 6) {
                    Glyph("doc.on.clipboard", 22).foregroundStyle(M.quiet)
                    Text(isKo ? "복사한 항목이 여기에 표시됩니다" : "Copied items appear here")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(Array(store.entries.prefix(25).enumerated()), id: \.element.id) { idx, entry in
                            compactRow(entry: entry, index: idx)
                        }
                    }
                }
            }

            // Footer
            HStack {
                StatusPill(
                    label: String(format: "FTS5 %.1fms", store.lastSearchMs),
                    tone: .ok
                )
                Spacer()
                Text(isKo ? "⌘1~9 즉시 붙여넣기" : "⌘1-9 Quick Paste")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.quiet)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(14))
        .onAppear { store.ensureActivated(host: host) }
        .onChange(of: store.query) { _, _ in store.reload() }
        .onChange(of: store.selectedKind) { _, _ in store.reload() }
    }

    private func compactChip(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(M.Fonts.caption)
                .fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? M.selectedInk : M.sub)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(selected ? M.selectedRow : M.over, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func compactRow(entry: ClipboardEntry, index: Int) -> some View {
        let button = Button {
            store.paste(entry: entry, plain: store.purePaste, appState: appState)
        } label: {
            HStack(spacing: 8) {
                if entry.kind == .color, let c = entry.colorInfo {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color(red: c.r, green: c.g, blue: c.b))
                        .frame(width: 22, height: 22)
                } else {
                    Glyph(entry.kind.iconSymbol, 11.5)
                        .foregroundStyle(M.accent)
                        .frame(width: 22, height: 22)
                        .background(M.accent.opacity(0.12), in: M.shape(6))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                        .font(M.Fonts.label)
                        .foregroundStyle(M.ink)
                        .lineLimit(1)
                    Text("\(entry.sourceAppName ?? "macOS") · \(ClipboardEntryCard.relativeTimestamp(entry.updatedAt, isKo: isKo))")
                        .font(M.Fonts.caption.monospacedDigit())
                        .foregroundStyle(M.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if entry.isPinned {
                    Glyph("pin.fill", 10).foregroundStyle(M.accent)
                }
                if index < 9 {
                    KeyCap(label: "⌘\(index + 1)")
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(M.over, in: M.shape(9))
        }
        .buttonStyle(.plain)

        return Group {
            if index < 9, let keyChar = Character("\(index + 1)") as Character? {
                button.keyboardShortcut(KeyEquivalent(keyChar), modifiers: .command)
            } else {
                button
            }
        }
    }
}
