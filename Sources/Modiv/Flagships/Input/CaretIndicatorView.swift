import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

// MARK: - CaretIndicatorPresenter (OverlayPanelManager.caretIndicator)

/// 0.8초 커서/캐럿 추종 한영 배지 프레젠터.
/// - `OverlayPanelManager.caretIndicator` 슬롯 사용 (`ignoresMouseEvents = true`, 클릭 완전 관통).
/// - 숨김 시 즉시 `contentView = nil`로 유휴 RAM/GPU 0 MB 유지.
@MainActor
final class CaretIndicatorPresenter: ObservableObject {
    static let shared = CaretIndicatorPresenter()

    @Published var lastEvent: InputBadgeEvent? = nil
    private var dismissTask: Task<Void, Never>?

    private init() {}

    func present(_ event: InputBadgeEvent) {
        lastEvent = event
        dismissTask?.cancel()

        let badgeW: CGFloat = event.localizedName.count > 12 ? 96 : 84
        let badgeH: CGFloat = 30
        let anchorFrame = Self.computeBadgeFrame(
            caretRect: event.caretScreenRect,
            cursorLocation: event.cursorLocation,
            badgeSize: CGSize(width: badgeW, height: badgeH),
            screenFrame: targetScreenFrame(caretRect: event.caretScreenRect, cursor: event.cursorLocation)
        )

        OverlayPanelManager.shared.show(
            slot: .caretIndicator,
            frame: anchorFrame,
            activates: false,
            ignoresMouseEvents: true
        ) {
            CaretIndicatorView(
                symbol: event.shortSymbol,
                subtitle: event.isKorean ? "한글" : "ABC",
                isKorean: event.isKorean
            )
        }

        let duration = max(0.35, min(2.5, event.durationSeconds))
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        dismissTask?.cancel()
        OverlayPanelManager.shared.hide(slot: .caretIndicator)
    }

    private func targetScreenFrame(caretRect: CGRect?, cursor: CGPoint) -> CGRect {
        let probe = caretRect?.origin ?? cursor
        let screen = NSScreen.screens.first { $0.frame.contains(probe) } ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// 캐럿 상단 또는 커서 우상단에 화면 경계 클램핑된 배지 좌표 계산.
    static func computeBadgeFrame(
        caretRect: CGRect?,
        cursorLocation: CGPoint,
        badgeSize: CGSize,
        screenFrame: CGRect
    ) -> CGRect {
        let rawX: CGFloat
        let rawY: CGFloat
        if let caret = caretRect {
            rawX = caret.minX + 4
            rawY = caret.maxY + 6
        } else {
            rawX = cursorLocation.x + 14
            rawY = cursorLocation.y + 14
        }
        let clampedX = min(screenFrame.maxX - badgeSize.width - 8, max(screenFrame.minX + 8, rawX))
        let clampedY = min(screenFrame.maxY - badgeSize.height - 8, max(screenFrame.minY + 8, rawY))
        return CGRect(x: clampedX.rounded(), y: clampedY.rounded(), width: badgeSize.width, height: badgeSize.height)
    }
}

// MARK: - CaretIndicatorView (Ultra-Slim Liquid Glass Pill)

struct CaretIndicatorView: View {
    let symbol: String
    let subtitle: String
    let isKorean: Bool

    private var accent: Color {
        isKorean ? M.primaryFill : FlagshipPalette.cyan
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(symbol)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(accent, in: Circle())

            Text(subtitle)
                .font(M.Fonts.small)
                .foregroundStyle(M.ink)
                .lineLimit(1)
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .crystal(.floating, 15)
        .shadow(color: accent.opacity(0.24), radius: 10, y: 4)
    }
}
