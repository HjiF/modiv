import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - SmartCalcFlagshipModule (#16 Soulver 3 + Numi Replacement)

@MainActor
public struct SmartCalcFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.soulverID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(SmartCalcStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(SmartCalcPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        if let first = SmartMathEngine.shared.currentSheets().first {
            let ev = SmartMathEngine.shared.evaluateSheet(content: first.content)
            return "계산 · \(SmartMathEngine.formatNumber(ev.grandTotal))"
        }
        return "스마트 계산"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        SmartMathEngine.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        SmartMathEngine.shared.onPersistSheets = { json in
            try? vault.setKV(pluginID: pid, key: "soulver_sheets_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "soulver_sheets_json"), !json.isEmpty {
            SmartMathEngine.shared.importSheetsJSON(json)
        }
    }

    public func suspend() {}
    public func teardown() {}
}

// MARK: - SmartCalcStudioView

struct SmartCalcStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var sheets: [CalcSheet] = SmartMathEngine.shared.currentSheets()
    @State private var selectedID: UUID?

    private var isKo: Bool { appState.lang == .ko }

    private var selectedIndex: Int {
        if let id = selectedID, let idx = sheets.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return 0
    }

    var body: some View {
        let currentSheet = sheets.indices.contains(selectedIndex) ? sheets[selectedIndex] : CalcSheet.builtInSamples[0]
        let eval = SmartMathEngine.shared.evaluateSheet(content: currentSheet.content)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(sheets) { sheet in
                    let active = sheet.id == currentSheet.id
                    Button { selectedID = sheet.id } label: {
                        Text(sheet.title)
                            .font(M.Fonts.label)
                            .fontWeight(.semibold)
                            .foregroundStyle(active ? .white : M.ink)
                            .padding(.horizontal, 11)
                            .frame(height: 29)
                            .background(active ? M.primaryFill : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Tool("plus", isKo ? "새 시트" : "New Sheet", side: 28) {
                    let s = CalcSheet(title: isKo ? "메모 \(sheets.count + 1)" : "Sheet \(sheets.count + 1)", content: "100000 + 10%\n")
                    sheets.append(s)
                    selectedID = s.id
                    SmartMathEngine.shared.setSheets(sheets)
                }
                Spacer()
                Action("doc.on.clipboard", isKo ? "마크다운 복사" : "Copy Markdown", kind: .soft) {
                    let md = SmartMathEngine.shared.exportMarkdown(sheet: currentSheet)
                    ClipboardProBroker.shared.copyPlainString(md)
                    appState.showToast(isKo ? "계산 노트를 마크다운으로 복사했습니다" : "Copied Markdown")
                }
            }

            // 2컬럼 실시간 계산 노트 (좌: 자연어 수식, 우: 정렬된 실시간 결과)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isKo ? "자연어 수식 · 변수 · 단위 · 환율 · 날짜" : "Natural Math, Units, FX & Dates")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                    TextEditor(text: Binding(
                        get: { sheets.indices.contains(selectedIndex) ? sheets[selectedIndex].content : "" },
                        set: { newVal in
                            guard sheets.indices.contains(selectedIndex) else { return }
                            sheets[selectedIndex].content = newVal
                            sheets[selectedIndex].updatedAt = Date()
                            SmartMathEngine.shared.setSheets(sheets)
                        }
                    ))
                    .font(M.Fonts.mono(13))
                    .frame(minHeight: 310, maxHeight: .infinity)
                    .padding(8)
                    .background(M.over.opacity(0.65), in: M.shape(12))
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .trailing, spacing: 6) {
                    Text(isKo ? "실시간 결과 (클릭 복사)" : "Live Results (Click to Copy)")
                        .font(M.Fonts.caption)
                        .foregroundStyle(M.sub)
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .trailing, spacing: 5) {
                            ForEach(eval.lines) { line in
                                Button {
                                    guard !line.formatted.isEmpty else { return }
                                    ClipboardProBroker.shared.copyPlainString(line.formatted)
                                    appState.showToast(isKo ? "복사됨: \(line.formatted)" : "Copied: \(line.formatted)")
                                } label: {
                                    HStack {
                                        Spacer()
                                        Text(line.formatted.isEmpty ? " " : line.formatted)
                                            .font(M.Fonts.mono(13))
                                            .fontWeight(.semibold)
                                            .foregroundStyle(M.accent)
                                            .lineLimit(1)
                                    }
                                    .frame(height: 20)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                    }
                    .frame(width: 210)
                    .frame(minHeight: 310)
                    .background(M.over, in: M.shape(12))
                }
            }
            .padding(14)
            .elevatedCard(16)

            // 하단 합계 · 평균 · 빠른 삽입 바
            HStack(spacing: 12) {
                StatusPill(label: isKo ? "합계 \(SmartMathEngine.formatNumber(eval.grandTotal))" : "Sum \(SmartMathEngine.formatNumber(eval.grandTotal))", tone: .accent)
                StatusPill(label: isKo ? "평균 \(SmartMathEngine.formatNumber(eval.average))" : "Avg \(SmartMathEngine.formatNumber(eval.average))", tone: .neutral)
                Spacer()
                ForEach(["32평 to m2", "199 USD to KRW", "오늘 + 30일"], id: \.self) { sample in
                    Button {
                        guard sheets.indices.contains(selectedIndex) else { return }
                        sheets[selectedIndex].content += "\n\(sample)"
                        SmartMathEngine.shared.setSheets(sheets)
                    } label: {
                        Text(sample)
                            .font(M.Fonts.mono(10.5))
                            .foregroundStyle(M.ink)
                            .padding(.horizontal, 9)
                            .frame(height: 25)
                            .background(M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear {
            sheets = SmartMathEngine.shared.currentSheets()
            if selectedID == nil { selectedID = sheets.first?.id }
        }
    }
}

struct SmartCalcPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var quickExpr: String = "199 USD to KRW"

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        let ev = SmartMathEngine.shared.evaluateSheet(content: quickExpr)
        let answer = ev.lines.last?.formatted ?? ""
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("function", 15).foregroundStyle(M.accent)
                Text(isKo ? "자연어 스마트 계산" : "Smart Calc").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            TextField(isKo ? "예: 80000에서 15% 할인, 32평 to m2" : "e.g. 199 USD to KRW", text: $quickExpr)
                .textFieldStyle(.roundedBorder)
            HStack {
                Text(answer.isEmpty ? "-" : answer)
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(M.accent)
                Spacer()
                if !answer.isEmpty {
                    Action("doc.on.doc", isKo ? "복사" : "Copy", kind: .soft) {
                        ClipboardProBroker.shared.copyPlainString(answer)
                        appState.showToast(isKo ? "복사됨: \(answer)" : "Copied")
                    }
                }
            }
            .padding(12)
            .elevatedCard(12)
        }
        .padding(14)
    }
}
