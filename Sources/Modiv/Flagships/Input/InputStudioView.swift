import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - InputFlagshipModule (FlagshipStudioModule Contract)

@MainActor
public struct InputFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.inputID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(InputStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(InputPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let id = InputSourceBroker.shared.currentInputSourceID()
        let name = InputSourceBroker.shared.currentInputSourceName()
        let badge = InputSourceBroker.badgeSymbol(for: id, localizedName: name)
        let ptr = PointerInertiaEngine.shared.currentSettings()
        if ptr.smoothScrollEnabled {
            return "\(badge.symbol) · 120Hz"
        }
        if ptr.reverseExternalMouseWheel {
            return "\(badge.symbol) · Rev"
        }
        return badge.symbol
    }

    public func estimatedMemoryBytes() -> UInt64 {
        InputSourceBroker.shared.estimatedMemoryBytes() + PointerInertiaEngine.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID

        if let appJSON = try? vault.getKV(pluginID: pid, key: "app_input_rules_json") {
            InputSourceBroker.shared.loadAppRulesJSON(appJSON)
        }
        if let urlJSON = try? vault.getKV(pluginID: pid, key: "url_input_rules_json") {
            InputSourceBroker.shared.loadURLRulesJSON(urlJSON)
        }
        if let imeSettingsJSON = try? vault.getKV(pluginID: pid, key: "ime_settings_json") {
            InputSourceBroker.shared.loadSettingsJSON(imeSettingsJSON)
        }
        if let ptrJSON = try? vault.getKV(pluginID: pid, key: "pointer_settings_json") {
            PointerInertiaEngine.shared.importSettingsJSON(ptrJSON)
        }

        InputSourceBroker.shared.onPersistAppRules = { json in
            try? vault.setKV(pluginID: pid, key: "app_input_rules_json", value: json)
        }
        InputSourceBroker.shared.onPersistURLRules = { json in
            try? vault.setKV(pluginID: pid, key: "url_input_rules_json", value: json)
        }
        InputSourceBroker.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "ime_settings_json", value: json)
        }
        PointerInertiaEngine.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "pointer_settings_json", value: json)
        }

        InputSourceBroker.shared.onInputBadgeEvent = { event in
            Task { @MainActor in
                CaretIndicatorPresenter.shared.present(event)
            }
        }
        PointerInertiaEngine.shared.onCapsLockFastSwitch = {
            let sources = InputSourceBroker.shared.listKeyboardInputSources()
            let current = InputSourceBroker.shared.currentInputSourceID()
            if let next = sources.first(where: { $0.id != current }) {
                _ = InputSourceBroker.shared.selectInputSource(id: next.id)
                InputSourceBroker.shared.emitBadgeForCurrentInput()
            }
        }

        InputSourceBroker.shared.startMonitoring()
        PointerInertiaEngine.shared.start()
    }

    public func suspend() {
        InputSourceBroker.shared.stopMonitoring()
        PointerInertiaEngine.shared.stop()
        CaretIndicatorPresenter.shared.hide()
        DemandDrivenScheduler.shared.unregister(owner: Self.pluginID)
    }

    public func teardown() {
        InputSourceBroker.shared.teardown()
        PointerInertiaEngine.shared.teardown()
        CaretIndicatorPresenter.shared.hide()
    }
}

// MARK: - Studio Tabs

private enum InputStudioTab: String, CaseIterable, Identifiable {
    case imeRules
    case scrollPhysics
    case buttonsHID

    var id: String { rawValue }
}

// MARK: - InputStudioView (Hub Full Studio)

struct InputStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var selectedTab: InputStudioTab = .imeRules
    @State private var sources: [InputSourceEntry] = InputSourceBroker.shared.listKeyboardInputSources()
    @State private var currentSourceID: String = InputSourceBroker.shared.currentInputSourceID()
    @State private var imeSettings: InputAutomationSettings = InputSourceBroker.shared.currentSettings()
    @State private var appRules: [AppInputRule] = InputSourceBroker.shared.appRulesSnapshot()
    @State private var urlRules: [URLInputRule] = InputSourceBroker.shared.urlRulesSnapshot()
    @State private var pointerSettings: PointerSettings = PointerInertiaEngine.shared.currentSettings()
    @State private var hidMice: [HIDMouseDevice] = PointerInertiaEngine.shared.connectedHIDMice()

    // Builders
    @State private var selectedAppBundle: String = ""
    @State private var selectedAppSourceID: String = ""
    @State private var urlPatternInput: String = ""
    @State private var selectedURLSourceID: String = ""
    @State private var excludedAppInput: String = ""

    // Permission & Interactive Pad
    @State private var axTrusted: Bool = PermissionCenter.shared.isGranted(.accessibility)
    @State private var inputTrusted: Bool = PermissionCenter.shared.isGranted(.inputMonitoring)
    @State private var simulatedImpulseCount: Int = 0

    private var isKo: Bool { appState.lang == .ko }
    private var isCompact: Bool { availableWidth < 680 }

    private var runningRegularApps: [(bundleID: String, name: String)] {
        let myPID = ProcessInfo.processInfo.processIdentifier
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != myPID }
            .compactMap { app -> (String, String)? in
                guard let bid = app.bundleIdentifier, !bid.isEmpty, !seen.contains(bid) else { return nil }
                seen.insert(bid)
                return (bid, app.localizedName ?? bid)
            }
            .sorted { $0.1 < $1.1 }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if !inputTrusted {
                    FlagshipPermissionBanner(kind: .inputMonitoring, lang: appState.lang) {
                        refreshPermissions()
                    }
                } else if !axTrusted {
                    FlagshipPermissionBanner(kind: .accessibility, lang: appState.lang) {
                        refreshPermissions()
                    }
                }

                topBar
                kpiStrip

                switch selectedTab {
                case .imeRules:
                    imeRulesTab
                case .scrollPhysics:
                    scrollPhysicsTab
                case .buttonsHID:
                    buttonsHIDTab
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            refreshAll()
            DemandDrivenScheduler.shared.setActiveForegroundOwner(FlagshipCatalog.inputID)
        }
        .onDisappear {
            if DemandDrivenScheduler.shared.currentForegroundOwner() == FlagshipCatalog.inputID {
                DemandDrivenScheduler.shared.setActiveForegroundOwner(nil)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            FlagshipTabBar(items: InputStudioTab.allCases, selection: $selectedTab) { tab in
                switch tab {
                case .imeRules: return isKo ? "한영 규칙 · 커서 배지" : "IME Rules & Caret"
                case .scrollPhysics: return isKo ? "외장 휠 · 120Hz 관성" : "Wheel & 120Hz Inertia"
                case .buttonsHID: return isKo ? "측면 버튼 · 기기" : "Buttons & HID"
                }
            }

            Spacer(minLength: 6)

            Action("character.cursor.ibeam", isKo ? "배지 미리보기" : "Preview Badge", kind: .selected) {
                InputSourceBroker.shared.emitBadgeForCurrentInput(appName: "Modiv")
            }
        }
    }

    private var kpiStrip: some View {
        let cols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: isCompact ? 1 : 3)
        let currentName = sources.first { $0.id == currentSourceID }?.localizedName ?? currentSourceID
        let badge = InputSourceBroker.badgeSymbol(for: currentSourceID, localizedName: currentName)
        let externalCount = hidMice.filter { !$0.isBuiltInTrackpad }.count

        return LazyVGrid(columns: cols, spacing: 10) {
            FlagshipKPITile(
                icon: "globe",
                tint: badge.isKorean ? FlagshipPalette.primary : FlagshipPalette.cyan,
                title: isKo ? "현재 입력기 (Carbon TIS)" : "Active Input (Carbon TIS)",
                value: "\(badge.symbol) · \(String(currentName.prefix(10)))",
                subtitle: isKo ? "앱 규칙 \(appRules.count) · URL 규칙 \(urlRules.count)" : "\(appRules.count) app · \(urlRules.count) URL rules"
            )
            FlagshipKPITile(
                icon: "computermouse.fill",
                tint: FlagshipPalette.indigo,
                title: isKo ? "외장 마우스 휠 분리" : "External Wheel Split",
                value: pointerSettings.reverseExternalMouseWheel
                    ? (isKo ? "독립 반전 ON" : "Reverse ON")
                    : (isKo ? "시스템 기본" : "System Default"),
                subtitle: pointerSettings.smoothScrollEnabled
                    ? (isKo ? "120Hz 관성 보간 · 트랙패드 보존" : "120Hz Inertia · Trackpad Intact")
                    : (isKo ? "즉시 스텝 스크롤" : "Discrete Step Scroll")
            )
            FlagshipKPITile(
                icon: "cable.connector",
                tint: FlagshipPalette.secondary,
                title: isKo ? "감지된 외장 마우스 (HID)" : "HID External Mice",
                value: "\(externalCount)",
                subtitle: pointerSettings.disablePointerAcceleration
                    ? (isKo ? "1:1 리니어 포인터 활성" : "1:1 Linear Pointer Active")
                    : (isKo ? "표준 macOS 가속 곡선" : "Standard macOS Curve")
            )
        }
    }

    // MARK: - Tab 1: App/URL Auto IME Rules & 0.8s Caret Badge

    private var imeRulesTab: some View {
        let apps = runningRegularApps
        let currentName = sources.first { $0.id == currentSourceID }?.localizedName ?? "ABC"
        let badge = InputSourceBroker.badgeSymbol(for: currentSourceID, localizedName: currentName)

        return VStack(alignment: .leading, spacing: 14) {
            // Active Input Switcher + Caret Badge Live Preview
            FlagshipSectionCard(
                title: isKo ? "입력기 즉시 전환 · 0.8초 커서 추종 배지" : "Instant Input Switch & 0.8s Caret Badge",
                icon: "character.cursor.ibeam",
                tint: FlagshipPalette.primary
            ) {
                HStack(spacing: 8) {
                    CaretIndicatorView(
                        symbol: badge.symbol,
                        subtitle: badge.isKorean ? "한글" : "ABC",
                        isKorean: badge.isKorean
                    )
                    .frame(width: 84, height: 30)
                }
            } content: {
                VStack(alignment: .leading, spacing: 10) {
                    FlowChipLayout(spacing: 8, rowSpacing: 8) {
                        ForEach(sources) { src in
                            let selected = src.id == currentSourceID
                            let b = InputSourceBroker.badgeSymbol(for: src.id, localizedName: src.localizedName)
                            Button {
                                _ = InputSourceBroker.shared.selectInputSource(id: src.id)
                                currentSourceID = InputSourceBroker.shared.currentInputSourceID()
                                sources = InputSourceBroker.shared.listKeyboardInputSources()
                                InputSourceBroker.shared.emitBadgeForCurrentInput(appName: "Modiv")
                            } label: {
                                HStack(spacing: 6) {
                                    Text(b.symbol)
                                        .font(M.Fonts.small)
                                        .foregroundStyle(selected ? .white : M.accent)
                                        .frame(width: 20, height: 20)
                                        .background(selected ? M.primaryFill : M.accent.opacity(0.14), in: Circle())
                                    Text(src.localizedName)
                                        .font(M.Fonts.label)
                                        .foregroundStyle(selected ? M.selectedInk : M.ink)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? M.selectedRow : M.over, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    FlagshipToggleRow(
                        icon: "arrow.triangle.2.circlepath",
                        tint: FlagshipPalette.primary,
                        title: isKo ? "앱·URL 전환 시 자동 한영(다국어) 전환" : "Auto-Switch Input Source per App & URL",
                        subtitle: isKo ? "NSWorkspace 앱 활성 감지 + 브라우저 도메인 우선 매칭" : "NSWorkspace observer with browser domain priority",
                        isOn: Binding(
                            get: { imeSettings.autoSwitchEnabled },
                            set: { v in updateIMESettings { $0.autoSwitchEnabled = v } }
                        )
                    )

                    FlagshipToggleRow(
                        icon: "bubble.left.fill",
                        tint: FlagshipPalette.cyan,
                        title: isKo ? "커서/캐럿 옆 초슬림 한영 배지 표시" : "Show Floating Caret Input Badge",
                        subtitle: isKo ? "클릭 관통(ignoresMouseEvents) · 전환 후 자동 소멸" : "Click-through Liquid Glass pill auto-dismisses",
                        isOn: Binding(
                            get: { imeSettings.caretBadgeEnabled },
                            set: { v in updateIMESettings { $0.caretBadgeEnabled = v } }
                        )
                    )

                    FlagshipSliderRow(
                        icon: "timer",
                        tint: FlagshipPalette.cyan,
                        title: isKo ? "배지 표시 유지 시간" : "Badge Display Duration",
                        valueLabel: String(format: "%.1f s", imeSettings.badgeDurationSeconds),
                        value: Binding(
                            get: { imeSettings.badgeDurationSeconds },
                            set: { v in updateIMESettings { $0.badgeDurationSeconds = v } }
                        ),
                        range: 0.4...2.0,
                        step: 0.1
                    )
                }
            }

            // App Input Rules Builder
            FlagshipSectionCard(
                title: isKo ? "앱별 자동 입력기 규칙 (Input Source Pro)" : "Per-App Input Rules (Input Source Pro)",
                icon: "app.badge.checkmark",
                tint: FlagshipPalette.indigo
            ) {
                Action("wand.and.stars", isKo ? "개발자 추천 세트" : "Dev Presets", kind: .soft) {
                    applyRecommendedDevRules()
                }
            } content: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Picker(isKo ? "앱" : "App", selection: $selectedAppBundle) {
                            Text(isKo ? "앱 선택..." : "Select App...").tag("")
                            ForEach(apps, id: \.bundleID) { app in
                                Text(app.name).tag(app.bundleID)
                            }
                        }
                        .labelsHidden()

                        Picker(isKo ? "입력기" : "Input", selection: $selectedAppSourceID) {
                            ForEach(sources) { src in
                                Text(src.localizedName).tag(src.id)
                            }
                        }
                        .labelsHidden()

                        Primary(title: isKo ? "추가" : "Add", icon: "plus") {
                            guard !selectedAppBundle.isEmpty, !selectedAppSourceID.isEmpty else { return }
                            let appName = apps.first { $0.bundleID == selectedAppBundle }?.name ?? selectedAppBundle
                            let srcName = sources.first { $0.id == selectedAppSourceID }?.localizedName ?? selectedAppSourceID
                            InputSourceBroker.shared.upsertAppRule(AppInputRule(
                                bundleID: selectedAppBundle,
                                appName: appName,
                                inputSourceID: selectedAppSourceID,
                                inputSourceName: srcName
                            ))
                            appRules = InputSourceBroker.shared.appRulesSnapshot()
                        }
                    }

                    if !appRules.isEmpty {
                        VStack(spacing: 6) {
                            ForEach(appRules) { rule in
                                HStack(spacing: 10) {
                                    AppGlyph(bundle: rule.bundleID, size: 20)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(rule.appName).font(M.Fonts.body).fontWeight(.medium)
                                        Text(rule.inputSourceName).font(M.Fonts.caption).foregroundStyle(M.accent)
                                    }
                                    Spacer()
                                    Button {
                                        var r = rule
                                        r.enabled.toggle()
                                        InputSourceBroker.shared.upsertAppRule(r)
                                        appRules = InputSourceBroker.shared.appRulesSnapshot()
                                    } label: {
                                        ModivSwitch(isOn: rule.enabled)
                                    }
                                    .buttonStyle(.plain)
                                    Tool("trash", isKo ? "삭제" : "Delete", side: 24) {
                                        InputSourceBroker.shared.deleteAppRule(id: rule.id)
                                        appRules = InputSourceBroker.shared.appRulesSnapshot()
                                    }
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(M.over, in: M.shape(11))
                            }
                        }
                    }
                }
            }

            // URL Domain Input Rules Builder
            FlagshipSectionCard(
                title: isKo ? "브라우저 URL 도메인별 자동 입력기 규칙" : "Browser URL Domain Input Rules",
                icon: "safari",
                tint: FlagshipPalette.secondary
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Field(hint: "github.com, notion.so...", value: $urlPatternInput, icon: "globe")
                        Picker(isKo ? "입력기" : "Input", selection: $selectedURLSourceID) {
                            ForEach(sources) { src in
                                Text(src.localizedName).tag(src.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 150)

                        Action("plus", isKo ? "추가" : "Add", kind: .primary) {
                            let clean = urlPatternInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty, !selectedURLSourceID.isEmpty else { return }
                            let srcName = sources.first { $0.id == selectedURLSourceID }?.localizedName ?? selectedURLSourceID
                            InputSourceBroker.shared.upsertURLRule(URLInputRule(
                                domainPattern: clean,
                                inputSourceID: selectedURLSourceID,
                                inputSourceName: srcName
                            ))
                            urlPatternInput = ""
                            urlRules = InputSourceBroker.shared.urlRulesSnapshot()
                        }
                    }

                    if !urlRules.isEmpty {
                        VStack(spacing: 6) {
                            ForEach(urlRules) { rule in
                                HStack(spacing: 10) {
                                    Glyph("globe", 14).foregroundStyle(FlagshipPalette.secondary)
                                    Text(rule.domainPattern).font(M.Fonts.mono(12)).foregroundStyle(M.ink)
                                    Spacer()
                                    StatusPill(label: rule.inputSourceName, tone: .accent)
                                    Tool("trash", isKo ? "삭제" : "Delete", side: 24) {
                                        InputSourceBroker.shared.deleteURLRule(id: rule.id)
                                        urlRules = InputSourceBroker.shared.urlRulesSnapshot()
                                    }
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(M.over, in: M.shape(11))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: External Mouse Scroll Inversion + 120Hz Inertia Test Pad

    private var scrollPhysicsTab: some View {
        let curveSamples = InertiaPhysicsState.simulateCurve(
            impulse: 1.0,
            stepPx: pointerSettings.smoothStepPx,
            friction: pointerSettings.smoothFriction,
            speedMultiplier: pointerSettings.smoothSpeedMultiplier,
            frames: 56
        )

        return VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "외장 마우스 독립 스크롤 반전 · 120Hz 물리 관성 (Mos · LinearMouse)" : "Independent Wheel Reverse & 120Hz Inertia (Mos · LinearMouse)",
                icon: "arrow.up.arrow.down.circle.fill",
                tint: FlagshipPalette.primary
            ) {
                VStack(spacing: 10) {
                    FlagshipToggleRow(
                        icon: "computermouse.fill",
                        tint: FlagshipPalette.primary,
                        title: isKo ? "외장 마우스 휠만 독립 반전 (트랙패드 자연 스크롤 유지)" : "Reverse External Mouse Wheel Only (Keep Trackpad Natural)",
                        subtitle: isKo ? "scrollWheelEventIsContinuous == 0 하드웨어 실시간 판별" : "Detects discrete external wheel hardware in real time",
                        isOn: Binding(
                            get: { pointerSettings.reverseExternalMouseWheel },
                            set: { v in updatePointerSettings { $0.reverseExternalMouseWheel = v } }
                        )
                    )

                    FlagshipToggleRow(
                        icon: "waveform.path",
                        tint: FlagshipPalette.indigo,
                        title: isKo ? "120Hz 트랙패드급 부드러운 관성 스크롤 보간" : "120Hz Trackpad-Grade Smooth Inertia Interpolation",
                        subtitle: isKo ? "유휴 시 타이머 자동 종료(CPU 0%) · 급반전 시 즉시 제동" : "Zero idle CPU timer · Instant braking on direction flip",
                        isOn: Binding(
                            get: { pointerSettings.smoothScrollEnabled },
                            set: { v in updatePointerSettings { $0.smoothScrollEnabled = v } }
                        )
                    )

                    if pointerSettings.smoothScrollEnabled {
                        FlagshipSliderRow(
                            icon: "ruler",
                            tint: FlagshipPalette.primary,
                            title: isKo ? "스텝 크기 (Step Distance)" : "Step Distance",
                            valueLabel: "\(Int(pointerSettings.smoothStepPx.rounded())) px",
                            value: Binding(
                                get: { pointerSettings.smoothStepPx },
                                set: { v in updatePointerSettings { $0.smoothStepPx = v } }
                            ),
                            range: 14...80,
                            step: 2
                        )
                        FlagshipSliderRow(
                            icon: "wind",
                            tint: FlagshipPalette.cyan,
                            title: isKo ? "관성 감쇠 계수 (Inertia Friction)" : "Inertia Damping",
                            valueLabel: String(format: "%.2f", pointerSettings.smoothFriction),
                            value: Binding(
                                get: { pointerSettings.smoothFriction },
                                set: { v in updatePointerSettings { $0.smoothFriction = v } }
                            ),
                            range: 0.80...0.96,
                            step: 0.01
                        )
                        FlagshipSliderRow(
                            icon: "speedometer",
                            tint: FlagshipPalette.indigo,
                            title: isKo ? "스크롤 속도 배율" : "Speed Multiplier",
                            valueLabel: String(format: "%.2fx", pointerSettings.smoothSpeedMultiplier),
                            value: Binding(
                                get: { pointerSettings.smoothSpeedMultiplier },
                                set: { v in updatePointerSettings { $0.smoothSpeedMultiplier = v } }
                            ),
                            range: 0.5...2.5,
                            step: 0.05
                        )
                    }
                }
            }

            // Live 120Hz Physics Curve + Scrollable Interactive Test Pad
            FlagshipSectionCard(
                title: isKo ? "120Hz 관성 감쇠 곡선 & 인터랙티브 스크롤 테스트 패드" : "120Hz Deceleration Curve & Live Scroll Test Pad",
                icon: "chart.xyaxis.line",
                tint: FlagshipPalette.cyan
            ) {
                StatusPill(
                    label: isKo ? "후킹 \(PointerInertiaEngine.shared.statsInterceptedCount())틱" : "\(PointerInertiaEngine.shared.statsInterceptedCount()) ticks",
                    tone: .accent
                )
            } content: {
                VStack(alignment: .leading, spacing: 12) {
                    // Functional Physics Curve Canvas
                    Canvas { ctx, size in
                        let peak = max(1.0, curveSamples.max() ?? 1.0)
                        let stepX = size.width / CGFloat(max(1, curveSamples.count - 1))
                        var path = Path()
                        for (idx, val) in curveSamples.enumerated() {
                            let x = CGFloat(idx) * stepX
                            let y = size.height - 8 - (size.height - 16) * CGFloat(val / peak)
                            if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        var area = path
                        area.addLine(to: CGPoint(x: size.width, y: size.height))
                        area.addLine(to: CGPoint(x: 0, y: size.height))
                        area.closeSubpath()
                        ctx.fill(area, with: .linearGradient(
                            Gradient(colors: [FlagshipPalette.cyan.opacity(0.28), FlagshipPalette.cyan.opacity(0.02)]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: size.height)
                        ))
                        ctx.stroke(path, with: .color(FlagshipPalette.cyan), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    }
                    .frame(height: 82)
                    .background(M.over, in: M.shape(12))

                    // Interactive Scrollable Test Surface
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 6) {
                            ForEach(1...18, id: \.self) { idx in
                                HStack {
                                    Text(String(format: "#%02d", idx))
                                        .font(M.Fonts.mono(11))
                                        .foregroundStyle(FlagshipPalette.primary)
                                    Text(isKo ? "외장 마우스 휠로 이 영역을 스크롤해 방향 반전과 120Hz 관성을 확인하세요" : "Scroll this pad with an external mouse to test direction & 120Hz glide")
                                        .font(M.Fonts.caption)
                                        .foregroundStyle(M.sub)
                                    Spacer()
                                    Text("\(idx * 48) px")
                                        .font(M.Fonts.mono(10))
                                        .foregroundStyle(M.quiet)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(M.card, in: M.shape(9))
                            }
                        }
                        .padding(8)
                    }
                    .frame(height: 152)
                    .background(M.over, in: M.shape(12))

                    // Excluded apps (Games / 3D)
                    HStack(spacing: 8) {
                        Field(hint: isKo ? "예외 앱 번들 ID (게임·3D 툴)..." : "Excluded app bundle ID...", value: $excludedAppInput, icon: "nosign")
                        Action("plus", isKo ? "예외 추가" : "Exclude", kind: .soft) {
                            let bid = excludedAppInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !bid.isEmpty else { return }
                            updatePointerSettings { cfg in
                                if !cfg.excludedBundleIDs.contains(bid) {
                                    cfg.excludedBundleIDs.append(bid)
                                }
                            }
                            excludedAppInput = ""
                        }
                    }

                    if !pointerSettings.excludedBundleIDs.isEmpty {
                        FlowChipLayout(spacing: 6, rowSpacing: 6) {
                            ForEach(pointerSettings.excludedBundleIDs, id: \.self) { bid in
                                HStack(spacing: 5) {
                                    Text(bid).font(M.Fonts.mono(10.5))
                                    Button {
                                        updatePointerSettings { $0.excludedBundleIDs.removeAll { $0 == bid } }
                                    } label: {
                                        Glyph("xmark", 9).foregroundStyle(M.sub)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(M.over, in: Capsule())
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Side Button Gestures & IOHIDManager External Mouse Profiles

    private var buttonsHIDTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "측면 버튼(4/5) · 미들 클릭 제스처 매핑 (Mac Mouse Fix)" : "Side Buttons (4/5) & Middle Click Gestures",
                icon: "computermouse",
                tint: FlagshipPalette.primary
            ) {
                VStack(spacing: 10) {
                    sideButtonPickerRow(
                        icon: "arrow.backward.circle",
                        title: isKo ? "측면 버튼 4 (Back)" : "Side Button 4",
                        selection: Binding(
                            get: { pointerSettings.button4Action },
                            set: { v in updatePointerSettings { $0.button4Action = v } }
                        )
                    )
                    sideButtonPickerRow(
                        icon: "arrow.forward.circle",
                        title: isKo ? "측면 버튼 5 (Forward)" : "Side Button 5",
                        selection: Binding(
                            get: { pointerSettings.button5Action },
                            set: { v in updatePointerSettings { $0.button5Action = v } }
                        )
                    )
                    sideButtonPickerRow(
                        icon: "circle.grid.2x2",
                        title: isKo ? "휠 미들 클릭 (Button 3)" : "Middle Wheel Click",
                        selection: Binding(
                            get: { pointerSettings.middleButtonAction },
                            set: { v in updatePointerSettings { $0.middleButtonAction = v } }
                        )
                    )

                    FlagshipToggleRow(
                        icon: "scope",
                        tint: FlagshipPalette.indigo,
                        title: isKo ? "외장 마우스 포인터 가속 비활성화 (1:1 리니어)" : "Disable Pointer Acceleration (1:1 Linear)",
                        subtitle: isKo ? "IOKit HIDMouseAcceleration = -1.0 · FPS/정밀 작업용" : "Applies linear raw pointer response via IOKit",
                        isOn: Binding(
                            get: { pointerSettings.disablePointerAcceleration },
                            set: { v in updatePointerSettings { $0.disablePointerAcceleration = v } }
                        )
                    )

                    FlagshipToggleRow(
                        icon: "capslock.fill",
                        tint: FlagshipPalette.cyan,
                        title: isKo ? "Caps Lock 한영 즉시 전환 패스트트랙" : "Caps Lock Instant IME Fast-Track",
                        subtitle: isKo ? "macOS Caps Lock 지연·씹힘 완화 보조" : "Reduces macOS Caps Lock switch lag via EventTap",
                        isOn: Binding(
                            get: { pointerSettings.capsLockFastTrack },
                            set: { v in updatePointerSettings { $0.capsLockFastTrack = v } }
                        )
                    )
                }
            }

            FlagshipSectionCard(
                title: isKo ? "연결된 HID 포인팅 기기 (IOHIDManager)" : "Connected HID Pointing Devices (IOHIDManager)",
                icon: "cable.connector.horizontal",
                tint: FlagshipPalette.secondary
            ) {
                Tool("arrow.clockwise", isKo ? "기기 재스캔" : "Rescan HID", side: 26) {
                    hidMice = PointerInertiaEngine.shared.connectedHIDMice()
                }
            } content: {
                if hidMice.isEmpty {
                    FlagshipEmptyState(
                        icon: "computermouse",
                        title: isKo ? "외장 USB/블루투스 마우스가 감지되지 않았습니다" : "No External HID Mice Detected",
                        subtitle: isKo ? "USB 또는 블루투스 마우스를 연결하면 VendorID/ProductID 프로필이 자동 표시됩니다." : "Connect a USB or Bluetooth mouse to view its Vendor/Product ID profile."
                    )
                } else {
                    VStack(spacing: 6) {
                        ForEach(hidMice) { dev in
                            HStack(spacing: 10) {
                                Glyph(dev.isBuiltInTrackpad ? "rectangle.and.hand.point.up.left" : "computermouse.fill", 15)
                                    .foregroundStyle(dev.isBuiltInTrackpad ? M.sub : FlagshipPalette.primary)
                                    .frame(width: 30, height: 30)
                                    .background(M.over, in: M.shape(8))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(dev.productName).font(M.Fonts.body).fontWeight(.medium)
                                    Text(dev.manufacturer).font(M.Fonts.caption).foregroundStyle(M.sub)
                                }
                                Spacer()
                                Text(dev.id)
                                    .font(M.Fonts.mono(11))
                                    .foregroundStyle(M.sub)
                                StatusPill(
                                    label: dev.isBuiltInTrackpad
                                        ? (isKo ? "트랙패드 보존" : "Trackpad Kept")
                                        : (isKo ? "외장 규칙 적용" : "External Profile"),
                                    tone: dev.isBuiltInTrackpad ? .neutral : .ok
                                )
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(M.over, in: M.shape(11))
                        }
                    }
                }
            }
        }
    }

    private func sideButtonPickerRow(
        icon: String,
        title: String,
        selection: Binding<SideButtonAction>
    ) -> some View {
        HStack(spacing: 10) {
            Glyph(icon, 14)
                .foregroundStyle(FlagshipPalette.primary)
                .frame(width: 28, height: 28)
                .background(FlagshipPalette.primary.opacity(0.14), in: M.shape(8))
            Text(title)
                .font(M.Fonts.body)
                .fontWeight(.medium)
                .foregroundStyle(M.ink)
            Spacer()
            Picker(title, selection: selection) {
                ForEach(SideButtonAction.allCases) { act in
                    Text(isKo ? act.titleKo : act.titleEn).tag(act)
                }
            }
            .labelsHidden()
            .frame(width: 190)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(M.over, in: M.shape(11))
    }

    // MARK: - Helpers

    private func refreshAll() {
        refreshPermissions()
        sources = InputSourceBroker.shared.listKeyboardInputSources()
        currentSourceID = InputSourceBroker.shared.currentInputSourceID()
        if selectedAppSourceID.isEmpty { selectedAppSourceID = sources.first?.id ?? "" }
        if selectedURLSourceID.isEmpty { selectedURLSourceID = sources.first?.id ?? "" }
        imeSettings = InputSourceBroker.shared.currentSettings()
        appRules = InputSourceBroker.shared.appRulesSnapshot()
        urlRules = InputSourceBroker.shared.urlRulesSnapshot()
        pointerSettings = PointerInertiaEngine.shared.currentSettings()
        hidMice = PointerInertiaEngine.shared.connectedHIDMice()
    }

    private func refreshPermissions() {
        axTrusted = PermissionCenter.shared.isGranted(.accessibility)
        inputTrusted = PermissionCenter.shared.isGranted(.inputMonitoring)
        GlobalEventTapHub.shared.restartTapIfNeeded()
    }

    private func updateIMESettings(_ mutate: (inout InputAutomationSettings) -> Void) {
        InputSourceBroker.shared.updateSettings(mutate)
        imeSettings = InputSourceBroker.shared.currentSettings()
    }

    private func updatePointerSettings(_ mutate: (inout PointerSettings) -> Void) {
        PointerInertiaEngine.shared.updateSettings(mutate)
        pointerSettings = PointerInertiaEngine.shared.currentSettings()
    }

    private func applyRecommendedDevRules() {
        let abc = sources.first { !InputSourceBroker.badgeSymbol(for: $0.id, localizedName: $0.localizedName).isKorean } ?? sources.first
        let kor = sources.first { InputSourceBroker.badgeSymbol(for: $0.id, localizedName: $0.localizedName).isKorean }

        if let abc {
            let devApps: [(String, String)] = [
                ("com.apple.Terminal", "Terminal"),
                ("com.apple.dt.Xcode", "Xcode"),
                ("com.microsoft.VSCode", "VS Code"),
                ("com.todesktop.230313mzl4w4u92", "Cursor")
            ]
            for (bid, name) in devApps {
                InputSourceBroker.shared.upsertAppRule(AppInputRule(
                    bundleID: bid,
                    appName: name,
                    inputSourceID: abc.id,
                    inputSourceName: abc.localizedName
                ))
            }
            InputSourceBroker.shared.upsertURLRule(URLInputRule(
                domainPattern: "github.com",
                inputSourceID: abc.id,
                inputSourceName: abc.localizedName
            ))
        }
        if let kor {
            InputSourceBroker.shared.upsertAppRule(AppInputRule(
                bundleID: "com.kakao.KakaoTalkMac",
                appName: "KakaoTalk",
                inputSourceID: kor.id,
                inputSourceName: kor.localizedName
            ))
            InputSourceBroker.shared.upsertURLRule(URLInputRule(
                domainPattern: "naver.com",
                inputSourceID: kor.id,
                inputSourceName: kor.localizedName
            ))
        }
        appRules = InputSourceBroker.shared.appRulesSnapshot()
        urlRules = InputSourceBroker.shared.urlRulesSnapshot()
        appState.showToast(isKo ? "개발자 추천 한영 규칙이 적용되었습니다." : "Applied recommended developer IME rules.")
    }
}

// MARK: - InputPopoverCompactView (376x590)

struct InputPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var sources: [InputSourceEntry] = InputSourceBroker.shared.listKeyboardInputSources()
    @State private var currentID: String = InputSourceBroker.shared.currentInputSourceID()
    @State private var imeSettings: InputAutomationSettings = InputSourceBroker.shared.currentSettings()
    @State private var pointerSettings: PointerSettings = PointerInertiaEngine.shared.currentSettings()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isKo ? "키보드 입력기 즉시 전환" : "Keyboard Input Sources")
                .font(M.Fonts.caption)
                .foregroundStyle(M.sub)

            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(sources) { src in
                    let active = src.id == currentID
                    let b = InputSourceBroker.badgeSymbol(for: src.id, localizedName: src.localizedName)
                    Button {
                        _ = InputSourceBroker.shared.selectInputSource(id: src.id)
                        currentID = InputSourceBroker.shared.currentInputSourceID()
                        InputSourceBroker.shared.emitBadgeForCurrentInput(appName: "Modiv")
                    } label: {
                        HStack(spacing: 5) {
                            Text(b.symbol).font(M.Fonts.small)
                            Text(src.localizedName).font(M.Fonts.caption).lineLimit(1)
                        }
                        .foregroundStyle(active ? M.selectedInk : M.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(active ? M.selectedRow : M.over, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            FlagshipToggleRow(
                icon: "bubble.left.fill",
                tint: FlagshipPalette.cyan,
                title: isKo ? "커서 한영 배지 (0.8초)" : "Caret IME Badge (0.8s)",
                isOn: Binding(
                    get: { imeSettings.caretBadgeEnabled },
                    set: { v in
                        InputSourceBroker.shared.updateSettings { $0.caretBadgeEnabled = v }
                        imeSettings = InputSourceBroker.shared.currentSettings()
                    }
                )
            )

            FlagshipToggleRow(
                icon: "computermouse.fill",
                tint: FlagshipPalette.primary,
                title: isKo ? "외장 마우스 휠 독립 반전" : "Reverse External Wheel",
                isOn: Binding(
                    get: { pointerSettings.reverseExternalMouseWheel },
                    set: { v in
                        PointerInertiaEngine.shared.updateSettings { $0.reverseExternalMouseWheel = v }
                        pointerSettings = PointerInertiaEngine.shared.currentSettings()
                    }
                )
            )

            FlagshipToggleRow(
                icon: "waveform.path",
                tint: FlagshipPalette.indigo,
                title: isKo ? "120Hz 부드러운 관성 스크롤" : "120Hz Smooth Inertia Scroll",
                isOn: Binding(
                    get: { pointerSettings.smoothScrollEnabled },
                    set: { v in
                        PointerInertiaEngine.shared.updateSettings { $0.smoothScrollEnabled = v }
                        pointerSettings = PointerInertiaEngine.shared.currentSettings()
                    }
                )
            )

            Spacer(minLength: 2)

            Action("character.cursor.ibeam", isKo ? "커서 배지 지금 테스트" : "Test Caret Badge Now", kind: .selected, expand: true) {
                InputSourceBroker.shared.emitBadgeForCurrentInput(appName: "Modiv")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(16))
        .onAppear {
            sources = InputSourceBroker.shared.listKeyboardInputSources()
            currentID = InputSourceBroker.shared.currentInputSourceID()
            imeSettings = InputSourceBroker.shared.currentSettings()
            pointerSettings = PointerInertiaEngine.shared.currentSettings()
        }
    }
}
