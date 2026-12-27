import Foundation

public enum ResolvedLanguage: String, Codable, Sendable, CaseIterable {
    case ko
    case en

    public var shortLabel: String {
        switch self {
        case .ko: return "한"
        case .en: return "EN"
        }
    }
}

public enum AppLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case system
    case ko
    case en

    public var id: String { rawValue }

    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .ko: return .ko
        case .en: return .en
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("ko") {
                return .ko
            }
            return .en
        }
    }
}

public struct LocalizedModuleMeta: Sendable, Equatable {
    public let name: String
    public let subtitle: String
    public let category: String

    public init(name: String, subtitle: String, category: String) {
        self.name = name
        self.subtitle = subtitle
        self.category = category
    }
}

public enum L10n {
    public static let koTable: [String: String] = [
        // Tabs & Navigation
        "tab.home": "홈",
        "tab.modules": "내 도구",
        "tab.marketplace": "스토어",
        "tab.ai_studio": "AI 스튜디오",
        "tab.monitor": "성능 · 정리",
        "tab.settings": "설정",
        "sidebar.explore": "탐색",
        "sidebar.my_tools": "내 도구",
        "sidebar.search_hint": "빠른 검색...",

        // Home Command Center
        "home.greeting": "26종 네이티브 플래그십으로 Mac을 한곳에서",
        "home.subtitle": "필요한 플래그십 스튜디오만 가볍게 설치하고, 삭제할 때는 0 Byte로 완벽 정리됩니다",
        "home.health_ok": "Mac 상태 양호 · 잔여 파일 없음",
        "home.starter_packs": "5대 플래그십 추천 팩",
        "home.my_tools": "설치된 도구 바로 열기",
        "home.quick_controls": "내장 시스템 빠른 제어",
        "home.browse_store": "플래그십 26 둘러보기",
        "home.make_with_ai": "AI로 도구 만들기",

        // Common
        "common.install": "설치",
        "common.open": "열기",
        "common.open_now": "바로 열기",
        "common.remove": "제거",
        "common.delete": "삭제",
        "common.cancel": "취소",
        "common.save": "저장",
        "common.copy": "복사",
        "common.copied": "복사됨",
        "common.refresh": "새로고침",
        "common.search": "검색",
        "common.all": "전체",
        "common.active": "활성",
        "common.paused": "꺼짐",
        "common.pause": "잠시 끄기",
        "common.resume": "다시 켜기",
        "common.close": "닫기",
        "common.zero_byte": "0-Byte",
        "common.clean": "안전 · 잔여 0B",
        "common.installed": "설치됨",
        "common.installs_count": "설치 %d회",
        "common.add_tool": "새 도구 추가",
        "common.fast": "빠름",
        "common.safe": "안전",
        "common.open_settings": "시스템 설정 열기",

        // Runtime Labels
        "runtime.native_flagship": "네이티브 스튜디오",
        "runtime.wasm": "WASI 샌드박스",
        "runtime.script": "커스텀 스크립트",

        // Hub
        "hub.installed_modules": "설치된 도구",
        "hub.empty_title": "설치된 도구가 없습니다",
        "hub.empty_subtitle": "스토어에서 공식 플래그십 26종이나 커스텀 도구를 원클릭으로 설치하세요",
        "hub.quick_install": "빠른 설치",
        "hub.select_module": "좌측에서 도구를 선택하세요",
        "hub.memory": "메모리",
        "hub.latency": "지연",
        "hub.vault": "저장소",
        "hub.purge_zero_byte": "흔적 없이 삭제",
        "hub.backup_and_purge": "백업 후 삭제",

        // Marketplace & Detail Sheet
        "marketplace.title": "스토어",
        "marketplace.search_placeholder": "플래그십, 기능, 대체 앱 검색...",
        "marketplace.upload_pkg": "패키지 업로드",
        "marketplace.create_with_ai": "AI로 만들기",
        "marketplace.sync_remote": "원격 동기화",
        "marketplace.official": "플래그십",
        "marketplace.community": "커스텀",
        "marketplace.tab_flagships": "플래그십 26",
        "marketplace.tab_installed": "설치됨",
        "marketplace.tab_custom": "커스텀",
        "marketplace.empty": "검색 결과가 없습니다",
        "store.detail_replaces": "대체하는 상용 · 오픈소스 앱",
        "store.detail_safety": "보안 및 안전성 검증",
        "store.pack_install": "한 번에 설치",
        "store.pack_installed": "모두 설치됨",

        // AI Studio
        "ai.title": "AI 스튜디오",
        "ai.engine": "AI 엔진",
        "ai.prompt_placeholder": "원하는 도구를 한 문장으로 말해보세요...",
        "ai.generate": "도구 만들기",
        "ai.generating": "만드는 중...",
        "ai.refine_placeholder": "어떻게 고칠지 말해보세요...",
        "ai.refine": "수정 반영",
        "ai.preview_stage": "미리보기",
        "ai.install_now": "내 Mac에 설치",
        "ai.publish_market": "스토어에 올리기",
        "ai.export_pkg": "파일로 내보내기",
        "ai.scorecard": "안전성 검사",
        "ai.view_code": "코드 보기",
        "ai.security_checks": "자동 보안 검증",

        // Monitor & Vault
        "monitor.title": "성능 · 정리",
        "monitor.host_memory": "Modiv 메모리 사용량",
        "monitor.vault_size": "통합 보관함 용량",
        "monitor.plist_count": "시스템 잔여 설정 파일",
        "monitor.plist_zero": "0건 (완전 청정)",
        "monitor.per_module": "도구별 실시간 리소스",
        "monitor.purge_receipt": "최근 0-Byte 완전 삭제 기록",
        "monitor.no_purge_yet": "아직 삭제 기록이 없습니다",

        // Settings
        "settings.title": "설정",
        "settings.appearance": "화면 테마",
        "settings.theme_system": "시스템",
        "settings.theme_light": "라이트",
        "settings.theme_dark": "다크",
        "settings.language": "표시 언어",
        "settings.lang_system": "시스템",
        "settings.lang_ko": "한국어",
        "settings.lang_en": "English",
        "settings.memory_saver": "메모리 절약 모드",
        "settings.launch_at_login": "로그인 시 자동 시작",
        "settings.ai_keys": "AI API 키 (키체인 보관)",
        "settings.remote_registry": "원격 스토어 주소",
        "settings.self_uninstall": "Modiv 완전 제거",
        "settings.copy_tcc": "권한 초기화 명령 복사",

        // Popover & Palette
        "popover.open_hub": "허브 열기",
        "popover.pure_paste_on": "서식 제거 켜짐",
        "popover.pure_paste_off": "서식 제거 꺼짐",
        "palette.placeholder": "플래그십, 시스템 제어, 클립보드 검색...",
        "palette.empty": "일치하는 항목이 없습니다"
    ]

    public static let enTable: [String: String] = [
        // Tabs & Navigation
        "tab.home": "Home",
        "tab.modules": "My Tools",
        "tab.marketplace": "Store",
        "tab.ai_studio": "AI Studio",
        "tab.monitor": "Performance",
        "tab.settings": "Settings",
        "sidebar.explore": "Explore",
        "sidebar.my_tools": "My Tools",
        "sidebar.search_hint": "Quick Search...",

        // Home Command Center
        "home.greeting": "26 Native Flagship Studios, cleanly in one place",
        "home.subtitle": "Install only the flagship studios you need and remove them anytime with 0 Bytes left behind",
        "home.health_ok": "Mac healthy · Zero leftover files",
        "home.starter_packs": "5 Flagship Suites",
        "home.my_tools": "Quick Launch",
        "home.quick_controls": "Built-in Quick Controls",
        "home.browse_store": "Explore 26 Flagships",
        "home.make_with_ai": "Build with AI",

        // Common
        "common.install": "Install",
        "common.open": "Open",
        "common.open_now": "Open Now",
        "common.remove": "Remove",
        "common.delete": "Delete",
        "common.cancel": "Cancel",
        "common.save": "Save",
        "common.copy": "Copy",
        "common.copied": "Copied",
        "common.refresh": "Refresh",
        "common.search": "Search",
        "common.all": "All",
        "common.active": "Active",
        "common.paused": "Paused",
        "common.pause": "Pause",
        "common.resume": "Resume",
        "common.close": "Close",
        "common.zero_byte": "0-Byte",
        "common.clean": "Clean · 0B",
        "common.installed": "Installed",
        "common.installs_count": "%d installs",
        "common.add_tool": "Add Tool",
        "common.fast": "Fast",
        "common.safe": "Safe",
        "common.open_settings": "Open System Settings",

        // Runtime Labels
        "runtime.native_flagship": "Native Studio",
        "runtime.wasm": "WASI Sandbox",
        "runtime.script": "Custom Script",

        // Hub
        "hub.installed_modules": "Installed Tools",
        "hub.empty_title": "No tools installed yet",
        "hub.empty_subtitle": "Install any of the 26 flagship studios or custom plugins in one click",
        "hub.quick_install": "Quick Install",
        "hub.select_module": "Select a tool from the sidebar",
        "hub.memory": "Memory",
        "hub.latency": "Latency",
        "hub.vault": "Storage",
        "hub.purge_zero_byte": "Clean Uninstall",
        "hub.backup_and_purge": "Backup & Remove",

        // Marketplace & Detail Sheet
        "marketplace.title": "Store",
        "marketplace.search_placeholder": "Search flagships, features, replaced apps...",
        "marketplace.upload_pkg": "Import Package",
        "marketplace.create_with_ai": "Build with AI",
        "marketplace.sync_remote": "Sync Remote",
        "marketplace.official": "Flagship",
        "marketplace.community": "Custom",
        "marketplace.tab_flagships": "Flagship 26",
        "marketplace.tab_installed": "Installed",
        "marketplace.tab_custom": "Custom",
        "marketplace.empty": "No matching tools",
        "store.detail_replaces": "Replaces Commercial & OSS Apps",
        "store.detail_safety": "Privacy & Safety Check",
        "store.pack_install": "Install Suite",
        "store.pack_installed": "All Installed",

        // AI Studio
        "ai.title": "AI Studio",
        "ai.engine": "AI Engine",
        "ai.prompt_placeholder": "Describe the tool you want in one sentence...",
        "ai.generate": "Create Tool",
        "ai.generating": "Creating...",
        "ai.refine_placeholder": "Describe what to adjust...",
        "ai.refine": "Apply",
        "ai.preview_stage": "Preview",
        "ai.install_now": "Install on Mac",
        "ai.publish_market": "Publish to Store",
        "ai.export_pkg": "Export Package",
        "ai.scorecard": "Safety Check",
        "ai.view_code": "Source",
        "ai.security_checks": "Automatic Security Audit",

        // Monitor & Vault
        "monitor.title": "Performance",
        "monitor.host_memory": "Modiv Memory Footprint",
        "monitor.vault_size": "Vault Storage Used",
        "monitor.plist_count": "System Leftover Plists",
        "monitor.plist_zero": "0 files (Clean)",
        "monitor.per_module": "Per-Tool Resources",
        "monitor.purge_receipt": "Last 0-Byte Clean Removal Receipt",
        "monitor.no_purge_yet": "No removal receipts yet",

        // Settings
        "settings.title": "Settings",
        "settings.appearance": "Appearance",
        "settings.theme_system": "System",
        "settings.theme_light": "Light",
        "settings.theme_dark": "Dark",
        "settings.language": "Language",
        "settings.lang_system": "System",
        "settings.lang_ko": "한국어",
        "settings.lang_en": "English",
        "settings.memory_saver": "Memory Saver Mode",
        "settings.launch_at_login": "Launch at Login",
        "settings.ai_keys": "AI API Keys (Keychain)",
        "settings.remote_registry": "Remote Store URL",
        "settings.self_uninstall": "Clean Uninstall Modiv",
        "settings.copy_tcc": "Copy Reset Command",

        // Popover & Palette
        "popover.open_hub": "Open Hub",
        "popover.pure_paste_on": "Plain Paste On",
        "popover.pure_paste_off": "Plain Paste Off",
        "palette.placeholder": "Search flagships, quick actions, clipboard...",
        "palette.empty": "No matching results"
    ]

    public static func t(_ key: String, lang: ResolvedLanguage) -> String {
        switch lang {
        case .ko: return koTable[key] ?? enTable[key] ?? key
        case .en: return enTable[key] ?? koTable[key] ?? key
        }
    }

    public static func tf(_ key: String, lang: ResolvedLanguage, _ args: CVarArg...) -> String {
        let format = t(key, lang: lang)
        return String(format: format, arguments: args)
    }

    public static func localizedModuleMeta(id: String, lang: ResolvedLanguage, fallback: ModivManifest? = nil) -> LocalizedModuleMeta {
        let table: [String: (ko: LocalizedModuleMeta, en: LocalizedModuleMeta)] = [
            FlagshipCatalog.clipboardID: (
                LocalizedModuleMeta(
                    name: "클립보드 프로",
                    subtitle: "멀티 UTI 핀보드 · FTS5 즉시 검색 · Vision OCR · Pure Paste",
                    category: "생산성"
                ),
                LocalizedModuleMeta(
                    name: "Clipboard Pro",
                    subtitle: "Multi-UTI pinboards, FTS5 search, Vision OCR & Pure Paste",
                    category: "Productivity"
                )
            ),
            FlagshipCatalog.statsID: (
                LocalizedModuleMeta(
                    name: "시스템 모니터 프로",
                    subtitle: "P/E 코어 · 전력(W)·온도 · 네트워크·SSD · 마이크/웹캠 프라이버시",
                    category: "시스템"
                ),
                LocalizedModuleMeta(
                    name: "Stats Pro",
                    subtitle: "P/E cores, power & thermals, net/SSD & mic/camera privacy",
                    category: "System"
                )
            ),
            FlagshipCatalog.cleanerID: (
                LocalizedModuleMeta(
                    name: "Mac 클리너·디스크 맵",
                    subtitle: "Sunburst 디스크 맵 · 휴지통 Sentinel · 개발자 캐시 · 앱 업데이트",
                    category: "시스템"
                ),
                LocalizedModuleMeta(
                    name: "Deep Cleaner",
                    subtitle: "Sunburst disk map, Trash Sentinel, dev caches & app updates",
                    category: "System"
                )
            ),
            FlagshipCatalog.captureID: (
                LocalizedModuleMeta(
                    name: "캡처·Vision OCR",
                    subtitle: "화면 캡처·주석·핀 고정 · 0.3초 OCR·스포이드 · 자동 미디어 압축",
                    category: "미디어"
                ),
                LocalizedModuleMeta(
                    name: "Capture & OCR",
                    subtitle: "ScreenCaptureKit annotations, Vision OCR & media optimizer",
                    category: "Media"
                )
            ),
            FlagshipCatalog.shelfID: (
                LocalizedModuleMeta(
                    name: "파일 선반·노치 허브",
                    subtitle: "드래그 흔들기 선반 · 노치 미디어 HUD · LAN 공유 · 메뉴바 정리",
                    category: "생산성"
                ),
                LocalizedModuleMeta(
                    name: "Notch & Shelf",
                    subtitle: "Shake drop shelf, Dynamic Island HUD, LAN share & menu bar",
                    category: "Productivity"
                )
            ),
            FlagshipCatalog.displayID: (
                LocalizedModuleMeta(
                    name: "디스플레이 DDC",
                    subtitle: "외장 모니터 밝기·명암·입력 전환 · 키 라우팅 · HiDPI · 가상 화면",
                    category: "하드웨어"
                ),
                LocalizedModuleMeta(
                    name: "Display DDC Pro",
                    subtitle: "External DDC/CI brightness, inputs, HiDPI & virtual display",
                    category: "Hardware"
                )
            ),
            FlagshipCatalog.audioID: (
                LocalizedModuleMeta(
                    name: "오디오 믹서 프로",
                    subtitle: "앱별 ProcessTap 볼륨·VU 미터 · 10밴드 EQ · 에어팟 마이크 고정",
                    category: "오디오"
                ),
                LocalizedModuleMeta(
                    name: "Audio Mixer Pro",
                    subtitle: "Per-app ProcessTap mixer, 10-band EQ & AirPods mic lock",
                    category: "Audio"
                )
            ),
            FlagshipCatalog.powerID: (
                LocalizedModuleMeta(
                    name: "배터리·전력 프로",
                    subtitle: "실시간 Power Flow(W) · 충전 상한·세일링 · 조건부 잠자기 방지",
                    category: "하드웨어"
                ),
                LocalizedModuleMeta(
                    name: "Battery Guard",
                    subtitle: "Live Power Flow, charge limit sailing & smart Keep Awake",
                    category: "Hardware"
                )
            ),
            FlagshipCatalog.windowID: (
                LocalizedModuleMeta(
                    name: "윈도우·스위처",
                    subtitle: "AltTab 라이브 썸네일 · Loop 래디얼 · 20종 스냅 · 워크스페이스",
                    category: "창 관리"
                ),
                LocalizedModuleMeta(
                    name: "Window Studio",
                    subtitle: "Live AltTab thumbnails, Loop radial menu & 20 snap layouts",
                    category: "Windows"
                )
            ),
            FlagshipCatalog.meetingID: (
                LocalizedModuleMeta(
                    name: "캘린더·미팅·집중",
                    subtitle: "50종 화상회의 참가 · 1분 전 알림 · 타임존 · 포모도로·사운드스케이프",
                    category: "협업"
                ),
                LocalizedModuleMeta(
                    name: "Calendar & Focus",
                    subtitle: "50+ meeting links, 1-min alerts, Pomodoro & DSP soundscapes",
                    category: "Collaboration"
                )
            ),
            FlagshipCatalog.inputID: (
                LocalizedModuleMeta(
                    name: "한영·마우스 정밀",
                    subtitle: "앱·URL별 한영 자동 전환 · 커서 배지 · 외장 휠 반전·관성 스크롤",
                    category: "입력"
                ),
                LocalizedModuleMeta(
                    name: "Input Precision",
                    subtitle: "Per-app/URL IME switch, caret badge & mouse scroll inertia",
                    category: "Input"
                )
            ),
            FlagshipCatalog.devportsID: (
                LocalizedModuleMeta(
                    name: "로컬 포트·Docker",
                    subtitle: "libproc 포트·Git 컨텍스트 · Docker/OrbStack · Homebrew · 소켓",
                    category: "개발자"
                ),
                LocalizedModuleMeta(
                    name: "DevOps Hub",
                    subtitle: "libproc ports, Git context, Docker/OrbStack & Brew services",
                    category: "Developer"
                )
            ),
            FlagshipCatalog.mxMouseID: (
                LocalizedModuleMeta(
                    name: "MX 마우스 프로",
                    subtitle: "MX Master 3/3S HID++ 2.0 하드웨어 DPI · MagSpeed · 엄지 제스처 · Logi 대체",
                    category: "하드웨어"
                ),
                LocalizedModuleMeta(
                    name: "MX Mouse Pro",
                    subtitle: "MX Master 3/3S HID++ 2.0 DPI, MagSpeed, thumb gestures & Logi replacement",
                    category: "Hardware"
                )
            ),
            FlagshipCatalog.autoFolderID: (
                LocalizedModuleMeta(name: "오토 폴더 · 리네임", subtitle: "FSEvents 폴더 자동 정리 · 정규식 일괄 리네임 · 원클릭 롤백", category: "생산성"),
                LocalizedModuleMeta(name: "Auto Folder", subtitle: "FSEvents folder automation, regex batch rename & 1-click undo", category: "Productivity")
            ),
            FlagshipCatalog.expanderID: (
                LocalizedModuleMeta(name: "텍스트 확장 · 스니펫", subtitle: "키워드 트리거 즉시 확장 · 동적 변수 매크로 · Espanso 호환", category: "생산성"),
                LocalizedModuleMeta(name: "Text Expander", subtitle: "Instant keyword expansion, dynamic macros & Espanso YAML", category: "Productivity")
            ),
            FlagshipCatalog.soulverID: (
                LocalizedModuleMeta(name: "자연어 계산 노트", subtitle: "변수 · 퍼센트 할인 · 평수/단위 · 오프라인 환율 · 날짜 계산", category: "생산성"),
                LocalizedModuleMeta(name: "Smart Calc Note", subtitle: "Natural-language math, variables, units, FX & date notepad", category: "Productivity")
            ),
            FlagshipCatalog.presenterID: (
                LocalizedModuleMeta(name: "집중 디밍 · 발표", subtitle: "HazeOver 배경 디밍 · KeyCastr 단축키 HUD · 화면 판서", category: "미디어"),
                LocalizedModuleMeta(name: "Presenter Studio", subtitle: "Background focus dimming, shortcut KeyCastr & screen drawing", category: "Media")
            ),
            FlagshipCatalog.wellnessID: (
                LocalizedModuleMeta(name: "미러 · 눈 휴식 · 타건음", subtitle: "즉석 웹캠 거울 · 20-20-20 눈 휴식 · 0MB 기계식 타건음 DSP", category: "협업"),
                LocalizedModuleMeta(name: "Wellness Studio", subtitle: "Instant webcam mirror, 20-20-20 eye breaks & mechanical DSP", category: "Collaboration")
            ),
            FlagshipCatalog.timeTrackID: (
                LocalizedModuleMeta(name: "자동 타임 트래커", subtitle: "100% 로컬 자동 시간 추적 · 유휴 절단 · 집중 점수 · CSV", category: "생산성"),
                LocalizedModuleMeta(name: "Time Tracker", subtitle: "Private auto activity tracking, focus score & CSV reports", category: "Productivity")
            ),
            FlagshipCatalog.netGuardID: (
                LocalizedModuleMeta(name: "네트워크 · 보안 가드", subtitle: "외부 소켓 감시 · LaunchAgent 서명 감사 · Wi-Fi SNR 진단", category: "보안"),
                LocalizedModuleMeta(name: "NetGuard Pro", subtitle: "Outbound socket monitor, startup code-sign audit & Wi-Fi SNR", category: "Security")
            ),
            FlagshipCatalog.linkRouterID: (
                LocalizedModuleMeta(name: "스마트 링크 라우터", subtitle: "도메인별 브라우저 분기 · 30종 이상 URL 트래커 세탁", category: "생산성"),
                LocalizedModuleMeta(name: "Link Router", subtitle: "Route URLs by domain & strip 30+ tracking parameters", category: "Productivity")
            ),
            FlagshipCatalog.pdfStudioID: (
                LocalizedModuleMeta(name: "PDF 프로 스튜디오", subtitle: "PDFKit 온디바이스 병합 · 분할 · 72~200 DPI 압축 · AES 암호화", category: "미디어"),
                LocalizedModuleMeta(name: "PDF Studio", subtitle: "On-device PDF merge, split, squeeze compression & AES lock", category: "Media")
            ),
            FlagshipCatalog.mediaConvID: (
                LocalizedModuleMeta(name: "미디어 · 아카이브 · 트윅", subtitle: "이미지·MP4 변환 · EXIF 제거 · 클린 ZIP · Mac 슈퍼차지 트윅", category: "미디어"),
                LocalizedModuleMeta(name: "Media & Archive", subtitle: "Fast media conversion, clean ZIP archives & Mac tweaks", category: "Media")
            ),
            FlagshipCatalog.popActionsID: (
                LocalizedModuleMeta(name: "선택 텍스트 팝업 액션", subtitle: "드래그 선택 팝업 바 · 즉시 계산 · URL 세탁 · TTS", category: "생산성"),
                LocalizedModuleMeta(name: "Pop Actions", subtitle: "Floating selection bar, Smart Calc, URL clean & TTS", category: "Productivity")
            ),
            FlagshipCatalog.voiceNoteID: (
                LocalizedModuleMeta(name: "온디바이스 음성 · 자막", subtitle: "오프라인 음성 받아쓰기 · 파일 전사 · SRT/VTT 내보내기", category: "미디어"),
                LocalizedModuleMeta(name: "VoiceNote & Subtitles", subtitle: "On-device dictation, audio transcription & SRT/VTT export", category: "Media")
            ),
            FlagshipCatalog.dialogJumpID: (
                LocalizedModuleMeta(name: "대화상자 빠른 폴더 점프", subtitle: "열기·저장 대화상자 감지 · ⌘1~⌘9 즐겨찾기 · Finder 점프", category: "생산성"),
                LocalizedModuleMeta(name: "Dialog Quick Jump", subtitle: "Open/Save dialog favorites, ⌘1-9 shortcuts & Finder jump", category: "Productivity")
            )
        ]

        if let pair = table[id] {
            return lang == .ko ? pair.ko : pair.en
        }
        return LocalizedModuleMeta(
            name: fallback?.name ?? id,
            subtitle: fallback?.subtitle ?? "",
            category: fallback?.category ?? (lang == .ko ? "커스텀" : "Custom")
        )
    }
}
