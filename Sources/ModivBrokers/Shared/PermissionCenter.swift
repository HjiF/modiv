import AppKit
import ApplicationServices
import CoreGraphics
import EventKit
import Foundation
import IOKit.hid

/// Modiv 플래그십 12종이 사용하는 macOS TCC 권한 6종 열거형.
public enum TCCPermissionKind: String, CaseIterable, Sendable, Identifiable {
    case accessibility
    case screenRecording
    case audioCapture
    case calendar
    case fullDiskAccess
    case inputMonitoring

    public var id: String { rawValue }

    public var settingsURL: URL {
        let raw: String
        switch self {
        case .accessibility:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .screenRecording:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case .audioCapture:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture"
        case .calendar:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        case .fullDiskAccess:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        case .inputMonitoring:
            raw = "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
        }
        return URL(string: raw)!
    }

    public var iconSymbol: String {
        switch self {
        case .accessibility: return "hand.raised.fill"
        case .screenRecording: return "rectangle.dashed.badge.record"
        case .audioCapture: return "waveform.badge.mic"
        case .calendar: return "calendar"
        case .fullDiskAccess: return "internaldrive.fill"
        case .inputMonitoring: return "keyboard"
        }
    }

    public var titleKo: String {
        switch self {
        case .accessibility: return "손쉬운 사용"
        case .screenRecording: return "화면 및 시스템 오디오 녹화"
        case .audioCapture: return "시스템 오디오 캡처"
        case .calendar: return "캘린더 전체 접근"
        case .fullDiskAccess: return "전체 디스크 접근"
        case .inputMonitoring: return "입력 모니터링"
        }
    }

    public var titleEn: String {
        switch self {
        case .accessibility: return "Accessibility"
        case .screenRecording: return "Screen Recording"
        case .audioCapture: return "System Audio Capture"
        case .calendar: return "Full Calendar Access"
        case .fullDiskAccess: return "Full Disk Access"
        case .inputMonitoring: return "Input Monitoring"
        }
    }

    public var detailKo: String {
        switch self {
        case .accessibility:
            return "창 스냅·커서 옆 한영 배지·자동 붙여넣기에 사용합니다. 미승인 시에도 읽기·복사는 정상 동작합니다."
        case .screenRecording:
            return "스크린샷·OCR·열린 창 실시간 썸네일 스위처에 사용합니다. 미승인 시 아이콘 카드로 폴백합니다."
        case .audioCapture:
            return "앱별 볼륨 믹서(ProcessTap)에 사용합니다. 미승인 시 마스터 음량·BT 마이크 가드는 정상 동작합니다."
        case .calendar:
            return "다음 회의 카운트다운·미팅 1분 전 알림·미니 달력에 사용합니다."
        case .fullDiskAccess:
            return "보호 영역 잔여물 정밀 감사에 사용합니다. 미승인 시 일반 홈·앱·라이브러리 스캔이 동작합니다."
        case .inputMonitoring:
            return "외장 마우스 휠 독립 반전·관성 스크롤·미디어 키 라우팅에 사용합니다."
        }
    }

    public var detailEn: String {
        switch self {
        case .accessibility:
            return "Used for window snapping, caret IME badge, and auto-paste. Copy & list still work without it."
        case .screenRecording:
            return "Used for ScreenCaptureKit shots, Vision OCR, and live window thumbnails. Falls back to app icon cards."
        case .audioCapture:
            return "Used for per-app audio ProcessTap mixing. Master volume and Bluetooth mic lock still work without it."
        case .calendar:
            return "Used for upcoming meeting alerts, one-click join links, and the mini calendar."
        case .fullDiskAccess:
            return "Used for deep protected library audits. Standard home and app cleanup works without it."
        case .inputMonitoring:
            return "Used for independent mouse wheel reverse, smooth inertia, and display media key routing."
        }
    }
}

public enum TCCPermissionState: String, Sendable, Equatable {
    case granted
    case denied
    case notDetermined
    case unavailable
}

public struct TCCPermissionStatus: Identifiable, Sendable, Equatable {
    public let kind: TCCPermissionKind
    public let state: TCCPermissionState
    public let settingsURL: URL
    public let iconSymbol: String
    public let titleKo: String
    public let titleEn: String
    public let detailKo: String
    public let detailEn: String

    public var id: String { kind.rawValue }
    public var isGranted: Bool { state == .granted }

    public init(kind: TCCPermissionKind, state: TCCPermissionState) {
        self.kind = kind
        self.state = state
        self.settingsURL = kind.settingsURL
        self.iconSymbol = kind.iconSymbol
        self.titleKo = kind.titleKo
        self.titleEn = kind.titleEn
        self.detailKo = kind.detailKo
        self.detailEn = kind.detailEn
    }
}

/// TCC 권한 6종 통합 상태 진단 및 시스템 설정 딥링크 관리자.
public final class PermissionCenter: @unchecked Sendable {
    public static let shared = PermissionCenter()

    public init() {}

    /// 지정 권한의 현재 상태를 비침습적(시스템 팝업 없음)으로 조회한다.
    public func status(for kind: TCCPermissionKind) -> TCCPermissionStatus {
        TCCPermissionStatus(kind: kind, state: checkState(for: kind))
    }

    /// TCC 6종 전체 상태 스냅샷을 반환한다.
    public func allStatuses() -> [TCCPermissionStatus] {
        TCCPermissionKind.allCases.map { status(for: $0) }
    }

    public func isGranted(_ kind: TCCPermissionKind) -> Bool {
        checkState(for: kind) == .granted
    }

    /// 권한 요청(명시적 사용자 클릭 시에만 호출). 미지원 또는 딥링크 전용 항목은 시스템 설정을 연다.
    @discardableResult
    public func request(_ kind: TCCPermissionKind, prompt: Bool = true) async -> TCCPermissionState {
        guard prompt else { return checkState(for: kind) }
        switch kind {
        case .accessibility:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            let opts = [key: true] as CFDictionary
            let ok = AXIsProcessTrustedWithOptions(opts)
            return ok ? .granted : .denied
        case .screenRecording:
            let ok = CGRequestScreenCaptureAccess()
            return ok ? .granted : .denied
        case .inputMonitoring:
            let ok = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            return ok ? .granted : .denied
        case .calendar:
            let store = EKEventStore()
            if #available(macOS 14.0, *) {
                let granted = (try? await store.requestFullAccessToEvents()) ?? false
                return granted ? .granted : .denied
            } else {
                return checkState(for: .calendar)
            }
        case .audioCapture, .fullDiskAccess:
            openSystemSettings(for: kind)
            return checkState(for: kind)
        }
    }

    /// macOS 시스템 설정의 정확한 개인정보 보호 패널로 딥링크 이동한다.
    public func openSystemSettings(for kind: TCCPermissionKind) {
        let url = kind.settingsURL
        if Thread.isMainThread {
            NSWorkspace.shared.open(url)
        } else {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func checkState(for kind: TCCPermissionKind) -> TCCPermissionState {
        switch kind {
        case .accessibility:
            return AXIsProcessTrusted() ? .granted : .denied

        case .screenRecording:
            return CGPreflightScreenCaptureAccess() ? .granted : .denied

        case .inputMonitoring:
            let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
            switch access {
            case kIOHIDAccessTypeGranted:
                return .granted
            case kIOHIDAccessTypeDenied:
                return .denied
            default:
                return .notDetermined
            }

        case .calendar:
            let auth = EKEventStore.authorizationStatus(for: .event)
            if #available(macOS 14.0, *) {
                switch auth {
                case .fullAccess, .writeOnly:
                    return .granted
                case .notDetermined:
                    return .notDetermined
                case .denied, .restricted:
                    return .denied
                @unknown default:
                    return .denied
                }
            } else {
                switch auth {
                case .authorized:
                    return .granted
                case .notDetermined:
                    return .notDetermined
                default:
                    return .denied
                }
            }

        case .fullDiskAccess:
            return probeFullDiskAccess() ? .granted : .denied

        case .audioCapture:
            if #available(macOS 14.2, *) {
                // CoreAudio ProcessTap은 별도 프리플라이트 API가 없어 화면/시스템 오디오 권한 상태를 참조 폴백
                return CGPreflightScreenCaptureAccess() ? .granted : .notDetermined
            }
            return .unavailable
        }
    }

    private func probeFullDiskAccess() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let protectedProbes = [
            home.appendingPathComponent("Library/Safari/Bookmarks.plist").path,
            home.appendingPathComponent("Library/Mail").path,
            "/Library/Application Support/com.apple.TCC/TCC.db"
        ]
        for path in protectedProbes where FileManager.default.fileExists(atPath: path) {
            if Darwin.access(path, R_OK) == 0 {
                return true
            }
            return false
        }
        return false
    }
}
