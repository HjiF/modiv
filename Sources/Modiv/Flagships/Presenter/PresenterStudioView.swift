import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - PresenterFlagshipModule (#17 HazeOver + Presentify + KeyCastr Replacement)

@MainActor
public struct PresenterFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.presenterID

    public init() {}

    public func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView {
        AnyView(PresenterStudioView(host: host, appState: appState, availableWidth: availableWidth))
    }

    public func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView {
        AnyView(PresenterPopoverCompactView(host: host, appState: appState))
    }

    public func liveMenuBarSummary() -> String {
        let st = PresenterOverlayBroker.shared.currentSettings()
        if st.dimEnabled && st.keycasterEnabled { return "발표 · 디밍+키" }
        if st.dimEnabled { return "집중 디밍 ON" }
        if st.keycasterEnabled { return "키캐스터 ON" }
        return "발표 스튜디오"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        PresenterOverlayBroker.shared.estimatedMemoryBytes()
    }

    public func activate(host: PluginHost) {
        let vault = host.vault
        let pid = Self.pluginID
        PresenterOverlayBroker.shared.onPersistSettings = { json in
            try? vault.setKV(pluginID: pid, key: "presenter_settings_json", value: json)
        }
        if let json = try? vault.getKV(pluginID: pid, key: "presenter_settings_json"), !json.isEmpty {
            PresenterOverlayBroker.shared.importSettingsJSON(json)
        }
        PresenterOverlayBroker.shared.start()
    }

    public func suspend() {
        PresenterOverlayBroker.shared.stop()
    }

    public func teardown() {
        PresenterOverlayBroker.shared.teardown()
    }
}

// MARK: - PresenterStudioView

struct PresenterStudioView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var settings: PresenterSettings = PresenterOverlayBroker.shared.currentSettings()
    @State private var recentKeys: [KeycastEvent] = PresenterOverlayBroker.shared.recentEvents()
    @State private var canvasState = AnnotationCanvasState()
    @State private var activeStrokePoints: [CGPoint] = []
    @State private var selectedTool: ModivBrokers.AnnotationToolKind = .freehand

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FlagshipKPITile(
                        icon: "moon.stars.fill",
                        tint: FlagshipPalette.indigo,
                        title: isKo ? "배경 집중 디밍" : "Focus Dimming",
                        value: settings.dimEnabled ? "\(Int((settings.dimOpacity * 100).rounded()))%" : (isKo ? "꺼짐" : "Off"),
                        subtitle: settings.dimTone.titleKo
                    )
                    FlagshipKPITile(
                        icon: "keyboard.badge.eye",
                        tint: M.accent,
                        title: isKo ? "실시간 키캐스터" : "KeyCastr HUD",
                        value: settings.keycasterEnabled ? (isKo ? "활성" : "Active") : (isKo ? "대기" : "Idle"),
                        subtitle: settings.keycasterPosition.titleKo
                    )
                }

                // 1. HazeOver 배경 집중 디밍
                FlagshipSectionCard(
                    title: isKo ? "배경 집중 디밍 (HazeOver 대체)" : "Background Focus Dimming",
                    icon: "circle.lefthalf.filled",
                    tint: FlagshipPalette.indigo
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        FlagshipToggleRow(
                            icon: "sparkles.tv",
                            title: isKo ? "활성 창 제외 배경 어둡게 하기" : "Dim Inactive Windows",
                            subtitle: isKo ? "멀티 모니터 클릭-스루 오버레이" : "Multi-display click-through dim",
                            isOn: Binding(
                                get: { settings.dimEnabled },
                                set: { v in update { $0.dimEnabled = v } }
                            )
                        )
                        HStack {
                            Text(isKo ? "디밍 강도" : "Dim Intensity").font(M.Fonts.label).foregroundStyle(M.ink)
                            Spacer()
                            Text("\(Int((settings.dimOpacity * 100).rounded()))%").font(M.Fonts.metric).foregroundStyle(M.accent)
                        }
                        Slider(value: Binding(
                            get: { settings.dimOpacity },
                            set: { v in update { $0.dimOpacity = v } }
                        ), in: 0.15...0.80, step: 0.05)
                        .tint(M.accent)

                        HStack(spacing: 8) {
                            ForEach(DimTonePreset.allCases) { tone in
                                let active = settings.dimTone == tone
                                Button { update { $0.dimTone = tone } } label: {
                                    Text(tone.titleKo)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 30)
                                        .background(active ? M.primaryFill : M.over, in: M.shape(9))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // 2. KeyCastr 실시간 단축키 HUD + 커서 스포트라이트
                FlagshipSectionCard(
                    title: isKo ? "실시간 단축키 HUD · 커서 스포트라이트 (KeyCastr 대체)" : "Live Shortcut HUD & Spotlight",
                    icon: "command.square.fill",
                    tint: M.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        FlagshipToggleRow(
                            icon: "keyboard",
                            title: isKo ? "단축키 플로팅 HUD 켜기" : "Enable Floating Keycast HUD",
                            subtitle: isKo ? "단축키 입력 시 화면에 1.6초 자동 표시 · 비밀번호 차단" : "Auto-fades in 1.6s · Secure input safe",
                            isOn: Binding(
                                get: { settings.keycasterEnabled },
                                set: { v in update { $0.keycasterEnabled = v } }
                            )
                        )

                        HStack(spacing: 6) {
                            ForEach(KeycastPosition.allCases) { pos in
                                let active = settings.keycasterPosition == pos
                                Button { update { $0.keycasterPosition = pos } } label: {
                                    Text(pos.titleKo)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 28)
                                        .background(active ? M.primaryFill : M.over, in: M.shape(8))
                                }
                                .buttonStyle(.plain)
                            }
                            Action("sparkles", isKo ? "HUD 테스트" : "Test HUD", kind: .soft) {
                                PresenterOverlayBroker.shared.triggerSampleKeycast("⌘⇧4")
                            }
                        }

                        FlagshipToggleRow(
                            icon: "scope",
                            title: isKo ? "커서 스포트라이트 오버레이" : "Cursor Spotlight Overlay",
                            subtitle: isKo ? "마우스 커서 주변만 밝게 강조" : "Highlights area around pointer",
                            isOn: Binding(
                                get: { settings.spotlightEnabled },
                                set: { v in update { $0.spotlightEnabled = v } }
                            )
                        )
                        if settings.spotlightEnabled {
                            HStack {
                                Text(isKo ? "스포트라이트 반경" : "Spotlight Radius").font(M.Fonts.caption).foregroundStyle(M.sub)
                                Slider(value: Binding(get: { settings.spotlightRadius }, set: { v in update { $0.spotlightRadius = v } }), in: 60...220, step: 10)
                                    .tint(M.accent)
                                Text("\(Int(settings.spotlightRadius))pt").font(M.Fonts.mono(11)).foregroundStyle(M.accent)
                            }
                        }
                    }
                }

                // 3. Presentify 전체화면 판서 오버레이 + 로컬 캔버스
                FlagshipSectionCard(
                    title: isKo ? "화면 위 실시간 판서 (Presentify 대체)" : "Live Screen Annotation",
                    icon: "pencil.tip.crop.circle",
                    tint: FlagshipPalette.cyan
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Action("pencil.and.outline", isKo ? "화면 위 실시간 판서 시작 (ESC 종료)" : "Start Live Screen Draw (ESC)", kind: .primary) {
                                PresenterOverlayBroker.shared.toggleAnnotationOverlay()
                                appState.showToast(isKo ? "전체화면 판서 오버레이를 전환했습니다 (ESC로 종료)" : "Toggled screen annotation overlay")
                            }
                            Spacer()
                            ForEach(ModivBrokers.AnnotationToolKind.allCases) { tool in
                                let active = selectedTool == tool
                                Button { selectedTool = tool } label: {
                                    Text(tool.titleKo)
                                        .font(M.Fonts.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(active ? .white : M.ink)
                                        .padding(.horizontal, 10)
                                        .frame(height: 26)
                                        .background(active ? M.primaryFill : M.over, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack {
                            Text(isKo ? "로컬 판서 연습 패드" : "Local Draw Pad")
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.sub)
                            Spacer()
                            Action("arrow.uturn.backward", isKo ? "실행 취소" : "Undo", kind: .soft) { canvasState.undo() }
                            Action("trash", isKo ? "지우기" : "Clear", kind: .soft) { canvasState.clear() }
                        }

                        Canvas { ctx, _ in
                            for s in canvasState.strokes where s.points.count >= 2 {
                                var p = Path()
                                p.addLines(s.points)
                                ctx.stroke(p, with: .color(M.accent), style: StrokeStyle(lineWidth: s.lineWidth, lineCap: .round, lineJoin: .round))
                            }
                            if activeStrokePoints.count >= 2 {
                                var p = Path()
                                p.addLines(activeStrokePoints)
                                ctx.stroke(p, with: .color(M.primaryFill), style: StrokeStyle(lineWidth: settings.annotationWidth, lineCap: .round, lineJoin: .round))
                            }
                        }
                        .frame(height: 104)
                        .background(M.over, in: M.shape(12))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in activeStrokePoints.append(val.location) }
                                .onEnded { _ in
                                    if activeStrokePoints.count >= 2 {
                                        canvasState.addStroke(AnnotationStroke(points: activeStrokePoints, colorHex: settings.annotationColorHex, lineWidth: settings.annotationWidth, kind: selectedTool))
                                    }
                                    activeStrokePoints.removeAll()
                                }
                        )
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            settings = PresenterOverlayBroker.shared.currentSettings()
            PresenterOverlayBroker.shared.onKeycastFired = { ev in
                DispatchQueue.main.async {
                    recentKeys.append(ev)
                    if recentKeys.count > 8 { recentKeys.removeFirst() }
                }
            }
        }
    }

    private func update(_ mutate: (inout PresenterSettings) -> Void) {
        PresenterOverlayBroker.shared.updateSettings(mutate)
        settings = PresenterOverlayBroker.shared.currentSettings()
    }
}

struct PresenterPopoverCompactView: View {
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    @State private var settings = PresenterOverlayBroker.shared.currentSettings()

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Glyph("sparkles.tv", 15).foregroundStyle(M.accent)
                Text(isKo ? "집중 디밍 · 발표" : "Presenter").font(M.Fonts.title).foregroundStyle(M.ink)
                Spacer()
            }
            FlagshipToggleRow(
                icon: "moon.stars.fill",
                title: isKo ? "배경 집중 디밍" : "Focus Dim",
                subtitle: "\(Int((settings.dimOpacity * 100).rounded()))%",
                isOn: Binding(
                    get: { settings.dimEnabled },
                    set: { v in PresenterOverlayBroker.shared.updateSettings { $0.dimEnabled = v }; settings = PresenterOverlayBroker.shared.currentSettings() }
                )
            )
            FlagshipToggleRow(
                icon: "keyboard",
                title: isKo ? "단축키 키캐스터" : "Keycaster",
                subtitle: isKo ? "단축키 전용 HUD" : "Shortcuts HUD",
                isOn: Binding(
                    get: { settings.keycasterEnabled },
                    set: { v in PresenterOverlayBroker.shared.updateSettings { $0.keycasterEnabled = v }; settings = PresenterOverlayBroker.shared.currentSettings() }
                )
            )
            Action("pencil.and.outline", isKo ? "화면 위 판서 시작" : "Screen Draw", kind: .primary, expand: true) {
                PresenterOverlayBroker.shared.toggleAnnotationOverlay()
            }
        }
        .padding(14)
        .onAppear { settings = PresenterOverlayBroker.shared.currentSettings() }
    }
}
