# Modiv 상용급 플래그십 아키텍처 및 병렬 구현 설계서 (FLAGSHIP-ARCHITECTURE)

- **작성일**: 2026-12-26
- **작성자**: Modiv 상용급 플래그십 아키텍트 (`@architect`)
- **근거 문서**: [docs/GLOBAL-MAC-APPS-RESEARCH.md](GLOBAL-MAC-APPS-RESEARCH.md), [docs/PRD.md](PRD.md), [docs/DESIGN_SYSTEM.md](DESIGN_SYSTEM.md), `~/workspace/vera-studio/src/core/hub/DESIGN-STANDARD.md`, `~/workspace/DEV-STANDARD.md`
- **설계 목표**: 기존 60종 얇은 JS UITree 토이 카탈로그를 전면 철거(48종 삭제)하고, 글로벌 상용 앱과 GitHub 오픈소스(500,000+ stars 합산) 킬러 기능을 압도하는 **공식 네이티브 플래그십 스튜디오 12종**으로 전면 재설계한다. 동시에 Zero-Residue 단일 불투명 볼트, 6단계 0-Byte 삭제, SemVer 자동 업데이트, 메뉴바 뱃지, Liquid Glass 보더리스 DS, 그리고 AI 스튜디오/WASI/스크립트 커스텀 플러그인 생태계를 100% 보존한다.
- **표기 구분**: `[근거]` 코드베이스 실측 및 공식 API 사실, `[추론]` 아키텍처 설계 결정, `[주의/미확인]` 비공개 API 폴백 및 TCC·macOS 버전별 제약.

---

## 1. 코드베이스 감사 결과: 재사용 자산 vs 전면 철거 대상 `[근거]`

2026-12-26 기준 `/Users/ezbuilder/workspace/vera-tools` 전체 Swift 소스 50개 파일(총 20,469줄)과 Rust 런타임(`rust/modiv-runtime`), 테스트 9개 파일(1,075줄)을 전수 감사한 결과는 아래와 같다.

### 1.1 100% 보존 · 계승할 핵심 자산

| 계층 | 파일 경로 (실측 줄 수) | 보존할 핵심 역량 | Phase 2 처리 방침 |
|---|---|---|---|
| **볼트 · 0-Byte 삭제** | `Sources/ModivCore/VaultStorage.swift` (350L)<br>`Sources/ModivCore/PurgeEngine.swift` (231L)<br>`Sources/ModivCore/KeychainVault.swift` (131L)<br>`Sources/ModivCore/SelfUninstaller.swift` (73L) | 단일 불투명 볼트(`~/Library/Application Support/app.ezbuilder.modiv`), SQLite3 가상 KV(`PRAGMA incremental_vacuum`), 심볼릭 링크 탈출 차단, 6단계 원자적 0-Byte 삭제 및 `PurgeAuditReport`, 키체인 네임스페이스 격리, 호스트 자가 완전 제거(`SMAppService` + `cfprefsd`) | **무변경 유지** (모든 12종 네이티브 플래그십이 이 볼트/KV/키체인만 사용하도록 강제) |
| **WASI · 스크립트 · AI 생태계** | `Sources/ModivCore/WasmBridge.swift` (283L)<br>`Sources/ModivCore/ScriptSandbox.swift` (503L)<br>`Sources/ModivCore/UITree.swift` (510L)<br>`Sources/ModivCore/AIPluginGenerator.swift` (575L)<br>`Sources/Modiv/NativeReconciler.swift` (675L)<br>`Sources/Modiv/AIStudioView.swift` (391L)<br>`rust/modiv-runtime/` | Rust `wasmtime` WASI 샌드박스(메모리/Fuel/데드라인 제한), JavaScriptCore 격리 샌드박스(정적 보안 감사·SSRF 차단), 선언적 UITree 리컨실러, 1-Prompt AI 커스텀 도구 생성 및 `.modivpkg` Ed25519 서명·공유 | **100% 보존** (커뮤니티·사용자 맞춤형 커스텀 플러그인 계층으로 명확히 역할 분리) |
| **호스트 멀티플렉서 · 텔레메트리** | `Sources/ModivCore/Multiplexer.swift` (179L)<br>`Sources/ModivCore/ModuleTelemetry.swift` (85L)<br>`Sources/Modiv/VaultAuditView.swift` (229L)<br>`Sources/Modiv/SettingsView.swift` (335L) | 단축키·리더키·더블탭·클립보드 팬아웃·타이머 일괄 해제, `phys_footprint` 및 모듈별 메모리·지연 실측, 0-Byte 삭제 영수증 UI, 테마/언어/자동업데이트/자가제거 설정 | **경량 확장** (네이티브 플래그십 런타임 라벨·실측 메모리 보고 연동) |
| **디자인 시스템 (Liquid Glass)** | `Sources/Modiv/Design.swift` (772L)<br>`Sources/Modiv/Glass.swift` (266L)<br>`Sources/Modiv/VisualPrimitives.swift` (529L)<br>`Sources/Modiv/WindowToolbar.swift` (230L) | 보더리스 `.elevatedCard()`, 5계층 `.crystal(...)`, 무녹색 고대비 토큰(`M.ok = 0x0369A1 / 0x38BDF8`, `M.accent`, `M.primaryFill`, `M.selectedRow`), `Glyph`(SF Symbols), `AppGlyph` 캐시, `ModivSwitch`, `ModivSegmentedControl`, `GaugeRing`/`Sparkline`/`SplitBar` 캔버스 | **유지 + 공용 플래그십 프리미티브 추가** (`Sources/Modiv/Shared/FlagshipPrimitives.swift`) |
| **호스트 셸 · 업데이트 · 메뉴바** | `Sources/ModivCore/Manifest.swift` (562L)<br>`Sources/ModivCore/PluginHost.swift` (994L)<br>`Sources/ModivCore/Marketplace.swift` (554L)<br>`Sources/ModivCore/Localization.swift` (403L)<br>`Sources/Modiv/HubWindow.swift` (777L)<br>`Sources/Modiv/HomeView.swift` (504L)<br>`Sources/Modiv/MarketplaceView.swift` (650L)<br>`Sources/Modiv/MenuBarPill.swift` (402L)<br>`Sources/Modiv/CommandPalette.swift` (275L)<br>`Sources/Modiv/App.swift` (252L)<br>`Sources/Modiv/AppState.swift` (160L) | SemVer 자동 업데이트(`ModivSemVer`), 즐겨찾기, CoreText 실측 폭 메뉴바 필(`ModivStatusItem`), 44~82pt 겹침 0px 보장, 즉각 한/영 전환, 투명 통합 타이틀바 + 사이드바 셸 | **플래그십 12종 네이티브 라우팅 및 48종 자동 마이그레이션 리팩터링** |
| **기존 저수준 브로커 11종** | `Sources/ModivBrokers/*.swift` (12개 파일, 2,717L)<br>`Sources/Modiv/ClipboardBroker.swift` (108L) | Mach CPU/RAM/Swap/Top Process, CoreAudio 기기/BT 가드, DisplayServices 밝기, AXUIElement 8프리셋, IOKit SmartBattery/IOPMAssertion, Vision OCR/JPEG, Carbon TIS, Cleaner 보호경로, lsof/UID 종료 가드, EventKit/LAN IP/노치 폭, SkyLight 다크모드·UF_HIDDEN | **상용 앱 이상급 엔진으로 전면 승격** (4장 상세 명세 참조) |

### 1.2 전면 철거 대상 (토이 48종 · 4,784줄 + 레거시 테스트 229줄)

| 처리 구분 | 파일 경로 (실측 줄 수) | 철거 사유 |
|---|---|---|
| **파일 완전 삭제** | `Sources/ModivCore/Catalog/ExpandedCatalog.swift` (97L) | 40종 정적 JS 토이 카탈로그 로더 |
| **파일 완전 삭제** | `Sources/ModivCore/Catalog/CatalogDeveloperModules.swift` (734L) | 10종 토이(`jwt`, `regex`, `cron`, `httpstatus`, `hashlab`, `sqlformat`, `diffcheck`, `chmod`, `ipsubnet`, `envmask`) |
| **파일 완전 삭제** | `Sources/ModivCore/Catalog/CatalogProductivityModules.swift` (682L) | 10종 토이(`wordcount`, `caseconv`, `snippets`, `worldclock`, `countdown`, `stopwatch`, `quickcalc`, `unitconv`, `markdown`, `lineclean`) |
| **파일 완전 삭제** | `Sources/ModivCore/Catalog/CatalogDesignMediaModules.swift` (722L) | 10종 토이(`sfsymbols`, `pxrem`, `aspect`, `palette`, `gradient`, `shadowlab`, `svgclean`, `lorem`, `screensize`, `fontscale`) |
| **파일 완전 삭제** | `Sources/ModivCore/Catalog/CatalogSecuritySystemModules.swift` (743L) | 10종 토이(`passgen`, `totp`, `yamljson`, `slugify`, `timecalc`, `bandwidth`, `macshortcuts`, `gitcheat`, `dockerpad`, `devurls`) |
| **파일 완전 삭제** | `Sources/ModivCore/StarterPlugins.swift` (591L) | 4종 스타터 토이(`devforge`, `pomodoro` -> #10 흡수, `colorlab` -> #1/#4 흡수, `quicknotes`) |
| **파일 완전 삭제 후 대체** | `Sources/ModivCore/OfficialModules.swift` (1,215L) | 15종 얇은 JS UITree 폼 전면 폐기 -> `Sources/ModivCore/FlagshipCatalog.swift`로 대체 (4종 `menubar`/`toggles`/`transfer`/`aiquota` 통폐합·제거) |
| **파일 대체(Stage 2C)** | `Sources/ModivBrokers/MeetingTransferBroker.swift` (291L)<br>`Sources/Modiv/ClipboardBroker.swift` (108L) | `CalendarFocusBroker.swift` + `NotchShelfBroker.swift` 및 `ClipboardProBroker.swift`로 책임 분리 승격 |
| **레거시 테스트 대체** | `Tests/ModivCoreTests/All60ModulesE2ETests.swift` (136L)<br>`Tests/ModivCoreTests/All16ModulesE2ETests.swift` (93L) | `Flagship12E2ETests.swift` 및 도메인별 4개 플래그십 테스트 스위트로 전면 교체 |

### 1.3 기존 사용자 볼트 자동 마이그레이션 정책 `[추론]`

기존 60종 버전을 설치했던 사용자가 업데이트 시 혼란이나 잔여 파일이 남지 않도록 `PluginHost.restoreOrBootstrap()`에서 다음 마이그레이션을 1회 원자적으로 실행한다.
1. `retired48IDs`(48개 ID 전체)에 해당하는 설치 디렉터리가 볼트에 있으면 `purgePlugin(pluginID:, backupBeforeDelete: false)`로 0-Byte 소거한다.
2. 기능 이관 매핑: `modiv.menubar` 또는 `modiv.transfer`가 설치돼 있었으면 `modiv.shelf`를 자동 설치하고, `modiv.pomodoro`가 설치돼 있었으면 `modiv.meeting`을 자동 설치한다.
3. `modiv.toggles`의 핵심 기능(다크 모드, 바탕화면 비파괴 숨김, Finder 숨김 파일, 잠자기 방지)은 `SystemToggleBroker`를 유지한 채 호스트 `CommandPalette`(`Cmd+K`) 및 `HomeView` 빠른 제어에 내장 액션으로 승격한다.
4. 신규 설치 부트스트랩(`host.bootstrapped_v4`)은 유휴 RAM 25 MB SLA를 지키면서 즉각적 상용 가치를 체감하도록 핵심 3종(`modiv.clipboard`, `modiv.stats`, `modiv.window`)만 기본 설치한다.
5. **WASM 런타임 보존**: `rust/modiv-runtime` 및 `Resources/BundledPlugins/modiv.clipboard/modiv_clipboard.wasm`는 `WasmSandboxTests`와 서드파티 WASI 플러그인 실행 파이프라인 검증용 픽스처로 보존하되, 사용자가 설치하는 공식 `modiv.clipboard`는 `.nativeFlagship` 런타임으로 동작한다.

---

## 2. 핵심 아키텍처: Native Flagship Module Studio 패턴 `[추론]`

### 2.1 듀얼 런타임 통합 구조 (공식 12종 네이티브 + AI/커뮤니티 샌드박스)

공식 플래그십 12종은 얇은 JS `render()` 직렬화 오버헤드와 9종 선언적 위젯 제약을 벗어던지고 **전용 네이티브 SwiftUI 스튜디오 + 저수준 macOS 브로커**로 직결한다. 반면 라이프사이클(마켓플레이스 설치·제거·0-Byte 삭제·볼트 격리·메모리 계측·상태바 고정·즐겨찾기·SemVer 버전 관리·다국어)은 `PluginHost` 단일 계층을 100% 공유한다.

```mermaid
flowchart TD
    Host["Modiv.app Host (App.swift / PluginHost)"]
    Shell["Unified Surfaces (HubWindow / MenuBarPill / CommandPalette / OverlayPanelManager)"]
    Router["FlagshipStudioRouter (RuntimeKind 분기)"]
    Native["Native Flagship Studios 12종 (Sources/Modiv/Flagships/)"]
    Reconciler["NativeReconcilerView (AI Studio / Community WASI & Script)"]
    SharedInfra["4대 공유 멀티플렉서 (GlobalEventTapHub / DemandDrivenScheduler / PermissionCenter / PrivateAPIGuards)"]
    Brokers["ModivBrokers 12개 네이티브 엔진 (Mach / IOKit / CoreAudio / ScreenCaptureKit / Vision / AX / libproc)"]
    Vault["Zero-Residue Vault (VaultStorage / SQLite3 Virtual KV / KeychainVault / 6-Step PurgeEngine)"]

    Host --> Shell
    Shell --> Router
    Router -- "RuntimeKind.nativeFlagship" --> Native
    Router -- "RuntimeKind.wasm / .script" --> Reconciler
    Native --> Brokers
    Native --> SharedInfra
    Brokers --> SharedInfra
    Native --> Vault
    Reconciler --> Vault
    Host --> Vault
```

### 2.2 `RuntimeKind` 확장 및 `FlagshipCatalog` 계약

`Sources/ModivCore/Manifest.swift`의 `RuntimeKind`를 3종으로 확장한다.

```swift
public enum RuntimeKind: String, Codable, Sendable, CaseIterable {
    case nativeFlagship = "native_flagship"
    case wasm           = "wasm"
    case script         = "script"
}
```

`ModivManifest`는 기존 Codable 필드를 100% 하위 호환 유지하되 선택 메타(`annualSavingsUSD: Int?`, `replacesOSS: [String]?`)를 `decodeIfPresent`로 확장해 스토어 카드와 상세 시트에서 상용+오픈소스 대체 가치를 투명하게 표시한다.

- **설치 (`PluginHost.installFromMarketplace`)**: `manifest.runtimeKind == .nativeFlagship`인 경우 JS/WASM 페이로드 실행 없이 즉시:
  1. `Modules/<id>@<version>/modiv.manifest.json` 기록
  2. `Vaults/<id>/{data,cache}/` 디렉터리 생성
  3. `modiv_config.sqlite` 가상 KV에 `installed_version`, `state = active` 저장
  4. `onFlagshipLifecycle?(id, .activate)` 콜백으로 해당 플래그십의 이벤트 구독·스케줄러 활성화
  5. `installedPlugins[id]` 등록 (초기 `lastMemoryBytes`는 브로커/스튜디오 실측 캐시 바이트 반영)
- **일시 중지 (`toggleRestrictedMode`)**: `.restricted` 전환 시 해당 플래그십의 `GlobalEventTapHub` 구독, 백그라운드 타이머, 플로팅 패널을 즉시 정지한다.
- **0-Byte 완전 삭제 (`purgePlugin`)**:
  1. `onFlagshipLifecycle?(id, .teardown)` 호출 -> ViewModel 메모리 해제, 브로커 스트림/오버레이/FSEvents/AudioTap 정지
  2. `multiplexer.unbindAll(for: id)` + `GlobalEventTapHub.shared.unregister(owner: id)`
  3. `keychain.deleteAllSecrets(for: id)`
  4. `vault.purgeKV(for: id)` + `PRAGMA incremental_vacuum`
  5. `Modules/<id>@*` 및 `Vaults/<id>/` 완전 삭제 (선택 시 `Restore-Info.json` ZIP 휴지통 백업)
  6. `PurgeAuditReport`: 잔여 0 Bytes, KV 0건, 키체인 0건, `~/Library/Preferences/modiv.*.plist` 0건 검증.
- **절대 불변식 (Zero-Residue Rule for Native Flagships)**: 12종 네이티브 스튜디오와 브로커는 **절대 `UserDefaults.standard`나 `~/Library/Preferences/`에 모듈 설정을 저장하지 않는다**. 모든 설정·규칙·스냅샷·캐시·썸네일은 반드시 `VaultStorage` (`vault.setKV(pluginID:...)`, `vault.writeVaultData(..., pluginID:...)`) 또는 `KeychainVault`에만 기록한다.

### 2.3 3-서피스 스튜디오 계약 (`FlagshipStudioProviding`)

모든 12종 플래그십은 아래 단일 프로토콜을 구현해 메인 허브, 메뉴바 팝오버, 상태바 필, 0-Byte 정리에 일관되게 연결된다.

```swift
@MainActor
public protocol FlagshipStudioModule {
    static var pluginID: String { get }
    /// 메인 허브 전용 풀 스튜디오 뷰 (1280x800 ~ 640x480 반응형)
    func makeHubStudioView(host: PluginHost, appState: ModivAppState, availableWidth: CGFloat) -> AnyView
    /// 메뉴바 팝오버 전용 컴팩트 제어 뷰 (376x590 최적화)
    func makePopoverCompactView(host: PluginHost, appState: ModivAppState) -> AnyView
    /// 상태바 필에 고정 시 표시할 경량 요약 문자열 (<= 24자, 메인 스레드 블로킹 금지)
    func liveMenuBarSummary() -> String
    /// 현재 스튜디오/브로커가 점유 중인 인메모리 캐시 바이트 실측치
    func estimatedMemoryBytes() -> UInt64
    /// 활성화 / 제한 모드 일시정지 / 0-Byte 삭제 시 리소스 완전 해제
    func activate(host: PluginHost)
    func suspend()
    func teardown()
}
```

---

## 3. 4대 공유 멀티플렉서 · 비공개 API 격리 · 메모리 SLA 설계

### 3.1 유휴 RAM `<= 25 MB` 및 무충돌을 사수하는 4대 공유 인프라

1. **단일 `GlobalEventTapHub`** (`Sources/ModivBrokers/Shared/GlobalEventTapHub.swift`)
   - `#6 디스플레이`(F1/F2/F10~12 미디어 키), `#9 윈도우`(`Option+Tab`, Loop 트리거 키, 드래그 스냅), `#11 입력/마우스`(외장 마우스 휠 반전·관성, 측면 버튼 4/5, Caps Lock 패스트트랙), `#5 파일 선반`(드래그 흔들기 가속도)이 **단 하나의 `CGEventTap`**을 공유한다.
   - 구독자(설치·활성 플래그십)가 0개이면 이벤트 탭 자체를 생성하지 않고, 구독 이벤트 마스크만 최소 비트OR로 합성한다.
   - `tapDisabledByTimeout` / `tapDisabledByUserInput` 수신 시 즉시 `CGEvent.tapEnable` 자동 복구를 수행해 macOS 입력 먹통을 원천 차단한다.
   - 모든 핸들러는 마이크로초 단위로 동작하며 무거운 작업은 즉시 전용 직렬 큐로 넘긴다.

2. **단일 `OverlayPanelManager`** (`Sources/Modiv/Shared/OverlayPanelManager.swift`)
   - 모든 플로팅 창을 `NSPanel`(`.borderless`, `.nonactivatingPanel`) 풀로 중앙 관리하며 고정 Z-레벨 계층을 강제한다:
     - `OverlaySlot.notchHub` (`.statusBar + 1`): `#5` 노치 허브·파일 선반·볼륨/밝기/에어팟 초슬림 HUD
     - `OverlaySlot.captureHUD` (`.screenSaver`): `#4` 영역 선택·픽셀 자·색상 루페·화면 핀 고정
     - `OverlaySlot.windowOverlay` (`.popUpMenu`): `#9` AltTab 라이브 스위처·Loop 래디얼 메뉴·스냅 고스트 프레임
     - `OverlaySlot.meetingAlert` (`.screenSaver`, Esc 즉시 닫기): `#10` 풀스크린/중앙 미팅 1분 전 알림
     - `OverlaySlot.caretIndicator` (`.popUpMenu`, `ignoresMouseEvents = true`): `#11` 0.8초 커서 추종 한/영 배지
   - 패널이 숨겨질 때 `contentView = nil`로 백킹 스토어를 즉시 해제해 유휴 GPU/RAM 점유를 0 MB로 유지한다.

3. **단일 `DemandDrivenScheduler`** (`Sources/ModivBrokers/Shared/DemandDrivenScheduler.swift`)
   - 3단계 전력 계층으로 폴링을 통제한다:
     - **Foreground Studio Active**: 현재 화면에 열린 스튜디오 1개만 1 Hz(또는 캔버스 60fps) 부스트. 다른 11개 스튜디오의 타이머는 자동 일시정지.
     - **MenuBar Pinned Background**: 최대 3개 고정 모듈만 초경량 경로(`lightSnapshot()` ~0.08ms, `tolerance: 0.5s` E-코어 병합)로 2~5초 주기 갱신.
     - **Event-Driven Idle (0-Polling)**: `FSEvents`(휴지통 Sentinel), `CoreAudio` 프로퍼티 리스너(BT 마이크 가드, 마이크/카메라 프라이버시), `NSWorkspace` 앱 활성 옵저버(입력기·창·전원 규칙), `EKEventStoreChanged`(일정), `CGDisplayRegisterReconfigurationCallback`(모니터 프로필)로 폴링 없이 즉각 반응.

4. **단일 `PermissionCenter` & `PrivateAPIGuards`** (`Sources/ModivBrokers/Shared/PermissionCenter.swift`, `PrivateAPIGuards.swift`)
   - **TCC 권한 6종 통합 진단 및 안전 폴백**:
     - 손쉬운 사용(`Accessibility`): 미승인 시 `#1`은 클립보드 복사 유지(자동 Cmd+V만 대기), `#9`는 창 목록/포커스 전환 유지(AX 리사이즈만 안내), `#11`은 TIS 수동 전환 유지.
     - 화면 녹화(`Screen Recording`): 미승인 시 `#4`는 `screencapture` 폴백, `#5`는 메뉴바 폭 측정 모드, `#9`는 앱 아이콘+제목 카드 스위처로 자동 폴백.
     - 시스템 오디오 캡처(`NSAudioCaptureUsageDescription`): 미승인 시 `#7`은 마스터 볼륨·입출력 전환·BT 마이크 가드 정상 동작(앱별 ProcessTap만 권한 안내 배너 표시).
     - 캘린더(`NSCalendarsFullAccessUsageDescription`): 미승인 시 `#10`은 포모도로·사운드스케이프·세계 시계 정상 동작(일정 영역만 권한 버튼 표시).
     - 전체 디스크 접근(`Full Disk Access`): 미승인 시 `#3`은 사용자 홈/앱/일반 `~/Library` 스캔 정상 동작(보호 영역만 안내).
   - **비공개 API 격리 (`PrivateAPIGuards.swift`) `[주의/미확인]`**:
     - `IOReport` (`libIOReport.dylib`): `dlopen`/`dlsym` 실패 시 Mach CPU/Thermal 폴백.
     - `IOAVService` (`IOKit` Apple Silicon DDC/CI): 심볼 부재 또는 DDC 미지원 모니터 시 Intel I2C -> `CGSetDisplayTransferByFormula` 소프트웨어 감마 디밍 폴백.
     - `AppleSMC` 쓰기: 비특권 실행 시 충전 상한 하드웨어 쓰기를 차단하지 않고 안전히 읽기 전용 텔레메트리 + 80% 도달 알림 + macOS 최적 충전 가이드로 폴백(특권 `SMAppService.daemon` 설치 시 하드웨어 제한 활성).
     - `MediaRemote`: macOS 15.4+ 제한 시 Apple Music / Spotify `ScriptingBridge` 메타데이터 조회로 자동 전환.

### 3.2 메모리 SLA (`<= 25 MB` 유휴) 예산 배분 `[추론]`

| 구성 요소 | 유휴 목표 (허브 창 닫힘) | 활성 목표 (허브 스튜디오 열림) | 통제 기법 |
|---|---:|---:|---|
| SwiftUI/AppKit 호스트 + `MenuBarPill` | 11.0 MB | 24.0 MB | 창 닫힘 시 `Wallpaper.discard()`, `OverlayPanelManager` 뷰 해제 |
| `VaultStorage` (SQLite3 WAL) + `PluginHost` | 3.0 MB | 5.0 MB | `PRAGMA cache_size = -1000` (1MB 상한), 지연 로드 |
| 4대 공유 멀티플렉서 (`EventTap`/`Scheduler`) | 2.5 MB | 4.0 MB | 구독자 0일 때 미기동, 링버퍼 고정 크기(60샘플) |
| 설치 플래그십 3종 백그라운드 상태 | 4.5 MB | 18.0 MB | 스튜디오 ViewModel은 뷰 진입 시 지연 생성, 이탈 시 썸네일/이미지 캐시 `NSCache` 상한(8MB) 회수 |
| 여유 버퍼 | 4.0 MB | 19.0 MB | `Diagnostics --ram-check` CI 게이트 검증 |
| **합계** | **<= 25.0 MB** | **<= 70.0 MB** | `docs/PRD.md` SLA 100% 준수 |

### 3.3 디자인 규율 및 파일 크기 상한 계약

- **보더리스(Borderless)**: 모든 12종 스튜디오의 카드·행·입력·패널·탭에 `.border()`, 장식용 `.stroke()`, `Divider()` 헤어라인을 절대 사용하지 않는다. 면의 명도 차(`M.canvas` -> `.elevatedCard()` / `M.over` / `M.raised`), 여백(`12 / 16 / 20 / 26 pt`), 타이포그래피, Liquid Glass `.crystal(...)`로만 구분한다. 단, 차트 축·스파크라인 곡선·게이지 링·Sunburst 호·픽셀 자 눈금·스냅 고스트 경계는 **기능선**으로 허용한다.
- **무녹색 고대비(No-Green High Contrast)**: `M.ok`는 코발트/스카이 블루(`0x0369A1` 라이트 / `0x38BDF8` 다크)를 사용한다. 12종 스튜디오의 모든 상태·차트·게이지·토글·진행바에서 `.green` / `Color.green` / 녹색 계열 HEX를 원천 금지하며, 다중 시리즈 차트는 `M.accent`, `M.ok`, `M.tintDev`(인디고), `M.tintDesign`(로즈), `M.tintAudio`(앰버), `M.tintWindow`(시안) 6색 팔레트만 사용한다.
- **이모지 0건**: UI 크롬·아이콘·문서·코드 주석·테스트 문자열 전반에서 `0x1F300...0x1FAFF` 및 `0x2600...0x27BF` 유니코드 문자 0건을 `DesignLintTests`로 강제한다(단, 사용자가 클립보드에 복사한 실제 데이터는 훼손 금지).
- **단일 아이콘 & 고정 폭 숫자**: SF Symbols(`Glyph`)와 `NSWorkspace` 앱 아이콘(`AppGlyph`)만 사용하며, 모든 동적 수치(CPU%, GB, W, RPM, ms, Bytes, 카운트다운, px, 포트 번호)에 `.monospacedDigit()`를 적용한다.
- **단일 파일 크기 제한**: 모든 신규/수정 `.swift` 파일은 **300~900줄**을 표준 목표로 삼으며, **1,500줄 이내 권고 · 2,000줄 초과 절대 금지**(`DesignLintTests.testSingleSourceFileMaxLineLimit()` 검증).

---

## 4. 공식 네이티브 플래그십 스튜디오 12종 상세 설계

모든 12종은 `Sources/Modiv/Flagships/<Domain>/` 하위 디렉터리와 `Sources/ModivBrokers/`의 전용 네이티브 브로커로 구성된다.

### 4.1 플래그십 #1: 클립보드 프로 (`modiv.clipboard` — Clipboard Pro Studio)
- **대체 상용 + 오픈소스**: Paste ($29.99/년) + Maccy (22.8k stars) + Pure Paste
- **스튜디오 파일**: `Sources/Modiv/Flagships/Clipboard/ClipboardStudioView.swift` (~480L), `ClipboardCardViews.swift` (~380L)
- **브로커 파일**: `Sources/ModivBrokers/ClipboardProBroker.swift` (~480L, 기존 `Sources/Modiv/ClipboardBroker.swift` 108L 승격 대체)
- **저수준 API & 기능**:
  - 멀티 UTI 캡처: 텍스트·코드(언어 휴리스틱 감지)·이미지(`public.png`/`public.tiff` -> `ImageIO` 썸네일 + 볼트 저장)·색상(HEX/RGB/HSL 자동 스와치)·파일 URL(아이콘/크기)·웹 URL(도메인 메타).
  - 무제한 핀보드(Pinboards: 전체, 고정됨, 사용자 커스텀 보드) + 타입별 칩 필터(`전체/텍스트/이미지/색상/링크/파일/코드`) + SQLite FTS5 `<10ms` 퍼지 검색.
  - 이미지 카드 원클릭 `Vision` 온디바이스 OCR(한/영) -> 텍스트 복사/붙여넣기.
  - Pure Paste(`Shift+Enter` 서식 제거) + `CGEvent` `Cmd+V` 즉시 붙여넣기(`Cmd+1..9`, 미허용 시 복사 폴백) + URL 추적 파라미터(`utm_*`, `fbclid`, `gclid`) 자동 제거 파이프라인.
  - 프라이버시 자동 차단: `org.nspasteboard.ConcealedType`/`AutoGeneratedType`/`TransientType` + 비밀번호 관리자 11종 번들 ID + 만료 시간 자동 소거.
- **볼트 스키마**: `Vaults/modiv.clipboard/data/clipboard.sqlite`(FTS5 항목/핀보드), `Vaults/modiv.clipboard/cache/thumbs/<sha>.jpg`, KV 키 `pure_paste`, `strip_utm`, `retention_days`.
- **3-서피스 UX**: 허브(좌측 핀보드+검색+타입 필터, 중앙 리치 카드 그리드/리스트 전환, 우측 상세 프리뷰·OCR·변환 액션) / 팝오버(376x590 키보드 퍼스트 Maccy 콤팩트 리스트 + `Cmd+1..9`) / 메뉴바 배지(`Clip <N>`).

### 4.2 플래그십 #2: 시스템 모니터·리소스 프로 (`modiv.stats` — Telemetry & Resource Pro Studio)
- **대체 상용 + 오픈소스**: iStat Menus 7 ($11.99) + TG Pro ($10) + Stats (44.2k) + macmon (2.3k) + OverSight (0.7k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Stats/StatsStudioView.swift` (~520L), `StatsViewModel.swift` (~280L)
- **브로커 파일**: `Sources/ModivBrokers/MachTelemetryBroker.swift` (기존 506L -> ~780L 확장), `Sources/ModivBrokers/HardwarePrivacyMonitor.swift` (~220L 신규)
- **저수준 API & 기능**:
  - `host_processor_info` 코어별 배열(Apple Silicon P-코어 / E-코어 클러스터 분리 막대·사용률).
  - `PrivateAPIGuards` 경유 무-sudo `IOReport`(CPU/GPU/ANE 소비전력 W, 클럭) + `IOHIDEventSystemClient` 온도 센서 + `AppleSMC` 팬 RPM + `ProcessInfo.thermalState` 경보(심볼 부재 시 안전 폴백).
  - 메모리 4계층 분해(App Active / Wired / Compressed / Swap) + 60샘플 실시간 `Canvas` 스파크라인.
  - `getifaddrs`(`if_data` 델타) 실시간 Up/Down MB/s 네트워크 그래프 + `IOBlockStorageDriver` SSD Read/Write MB/s.
  - CPU/RAM/에너지 상위 프로세스 테이블 + UID 소유권/보호 목록 가드 기반 안전 `SIGTERM` 종료.
  - `HardwarePrivacyMonitor`: `CoreAudio` `kAudioDevicePropertyDeviceIsRunningSomewhere` 및 `CoreMediaIO` `kCMIODevicePropertyDeviceIsRunningSomewhere` 리스너로 마이크/웹캠 점유 프로세스 실시간 프라이버시 알림.
- **볼트 스키마**: KV 키 `menubar_metrics`, `privacy_alert_enabled`, `sample_interval_sec`.
- **3-서피스 UX**: 허브(4탭: 대시보드·코어/전력·네트워크/디스크·프로세스/하드웨어 스펙) / 팝오버(실시간 스파크라인 3종 + 상위 5 프로세스 + 마이크/웹캠 활성 표시) / 메뉴바 배지(`CPU 12% 14G` 또는 선택 지표).

### 4.3 플래그십 #3: Mac 클리너·앱 완전 삭제·디스크 맵 (`modiv.cleaner` — Deep Cleaner & Disk Map Studio)
- **대체 상용 + 오픈소스**: CleanMyMac ($39.95/년) + DaisyDisk ($9.99) + Mole (79.1k) + Pearcleaner (15.4k) + Latest (4.9k) + DevCleaner (1.6k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Cleaner/CleanerStudioView.swift` (~520L), `CleanerSunburstView.swift` (~420L)
- **브로커 파일**: `Sources/ModivBrokers/CleanerAuditBroker.swift` (기존 311L -> ~650L 확장), `Sources/ModivBrokers/DiskMapScanner.swift` (~380L 신규)
- **저수준 API & 기능**:
  - `DiskMapScanner`: `Darwin` `getattrlistbulk` (`ATTR_FILE_ALLOCSIZE`) 병렬 APFS 스캐너 -> 60fps SwiftUI `Canvas` 인터랙티브 **방사형 Sunburst + 트리맵** 드릴다운 & 하단 수집함(Collector) 안전 휴지통 이동.
  - 휴지통 Sentinel(`FSEvents` `~/.Trash` 감시): Finder에서 `.app`을 휴지통에 버리면 즉시 연관 `~/Library` 8개 영역 잔여물 감사 알림.
  - 고아 파일(Orphaned Leftovers) 감사: 미설치 번들 ID의 잔여 폴더·`LaunchAgents` 분류.
  - 개발자 대용량 캐시 스캐너(Xcode `DerivedData`/`DeviceSupport`/`CoreSimulator`, Homebrew, npm/pnpm/Cargo/Gradle/Docker 캐시 — 기본 미선택 안전 가드 + SSD 재생성 경고 안내).
  - 로그인 항목·`LaunchAgents` 조회 및 토글 + `SUFeedURL` Sparkle 피드·Homebrew Cask 기반 **설치 앱 업데이트 일괄 확인(Latest 통합)**.
  - 보호 불변식: `Group Containers`, `Documents`, `Desktop`, `Downloads` 삭제 원천 차단 유지, 삭제는 항상 복구 가능한 `FileManager.trashItem` 기본 적용.
- **볼트 스키마**: `Vaults/modiv.cleaner/cache/disk_scan_cache.json`, KV 키 `sentinel_enabled`, `exclude_paths`.
- **3-서피스 UX**: 허브(4탭: 디스크 맵 Sunburst·앱 완전 삭제·개발자/시스템 캐시·앱 업데이트/로그인 항목) / 팝오버(회수 가능 용량 요약 + 최근 휴지통 감지 + 원클릭 스캔) / 메뉴바 배지(`Free 142G`).

### 4.4 플래그십 #4: 스크린샷·Vision OCR·미디어 최적화 (`modiv.capture` — Capture, OCR & Media Optimizer Studio)
- **대체 상용 + 오픈소스**: CleanShot X ($35+$19/년) + TextSniper ($9.99) + Clop (€15, 1.9k) + Shottr + ImageOptim (10.1k) + Gifski (8.6k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Capture/CaptureStudioView.swift` (~480L), `CaptureAnnotatorView.swift` (~520L)
- **브로커 파일**: `Sources/ModivBrokers/VisionCaptureBroker.swift` (기존 141L -> ~480L 확장), `Sources/ModivBrokers/MediaOptimizerBroker.swift` (~380L 신규)
- **저수준 API & 기능**:
  - `ScreenCaptureKit`(`SCShareableContent`, `SCScreenshotManager.captureImage`, `SCStream` + `AVAssetWriter` H.264/HEVC 녹화) 기반 영역·창(배경 패딩/그림자 합성)·전체화면·타이머·스크롤 캡처.
  - 캡처 직후 좌하단 퀵 오버레이(`OverlayPanelManager.captureHUD`) + **화면 최상단 반투명 핀 고정(Pin to Screen)**.
  - 내장 주석 캔버스(`CaptureAnnotatorView`): 화살표, 자동 단계 번호(1-2-3), 형광펜, 텍스트 콜아웃, **민감정보 모자이크/가우시안 블러(`CoreImage`)**, **픽셀 거리 자(Ruler, 엣지 검출)**, **확대경 스포이드(`NSColorSampler` + HEX/RGB/OKLCH/SwiftUI 복사)**, 프레젠테이션 그라디언트 패딩.
  - `Vision` (`VNRecognizeTextRequest` `ko-KR`/`en-US`, `VNDetectBarcodesRequest`) 0.3초 화면 OCR/QR 추출.
  - `MediaOptimizerBroker`: 클립보드 이미지 및 감시 폴더(`FSEvents`) PNG/JPEG/HEIC/WebP/PDF/MP4 무손실·고효율 자동 압축 + 절감 바이트 HUD + 원본 1클릭 복원 + MP4->GIF 변환(`ImageIO` / `AVAssetReader`).
  - 캡처 전 바탕화면 아이콘 일시 비파괴 숨김(`SystemToggleBroker` 연계).
- **볼트 스키마**: `Vaults/modiv.capture/data/captures/`, `Vaults/modiv.capture/cache/originals/`, KV 키 `auto_optimize_clipboard`, `watch_folder`, `hide_desktop_on_capture`, `jpeg_quality`.
- **3-서피스 UX**: 허브(캡처 런처 바·최근 캡처 갤러리·주석 캔버스·OCR 결과함·미디어 최적화 통계/규칙) / 팝오버(원클릭 영역 캡처·창 캡처·OCR 스냅·스포이드·클립보드 압축) / 메뉴바 배지(`OCR` 또는 최근 절감 `%`).

### 4.5 플래그십 #5: 파일 드롭 선반·노치 허브 (`modiv.shelf` — Notch Hub & Drop Shelf Studio)
- **대체 상용 + 오픈소스**: Dropover ($7.99) + Yoink ($8.99) + Alcove ($14.99) + Bartender ($16) + BoringNotch (11.7k) + Ice (30.3k) + Hidden Bar (16.0k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Shelf/ShelfStudioView.swift` (~450L), `NotchFloatingPanelView.swift` (~450L)
- **브로커 파일**: `Sources/ModivBrokers/NotchShelfBroker.swift` (~420L 신규), `Sources/ModivBrokers/MenuBarManagerBroker.swift` (~320L 신규)
- **저수준 API & 기능**:
  - `GlobalEventTapHub` 드래그 흔들기(Shake 가속도 반전 감지) & 화면 노치/측면 모서리 호버 시 `OverlayPanelManager.notchHub` 스프링 애니메이션 전개(비노치 외장 모니터는 상단 중앙 플로팅 필 자동 대응).
  - 참조 전용 파일·텍스트·URL·스크린샷 다중 적재(SSD 중복 복사 0) + 드래그 완료 후 자동 비우기.
  - 선반 내 원클릭 액션: ZIP 압축(`ditto`), Quick Look(`QLPreviewPanel`), AirDrop(`NSSharingService.sendViaAirDrop`), 이미지 최적화(#4 연계), **로컬 LAN 원클릭 파일 공유 주소(기존 `modiv.transfer` 흡수, `getifaddrs` + 경량 로컬 HTTP 일회용 공유)**.
  - Dynamic Island 노치 미디어 컨트롤(`PrivateAPIGuards` `MediaRemote` / Apple Music·Spotify `ScriptingBridge`) + 초슬림 볼륨·밝기·에어팟 HUD.
  - `MenuBarManagerBroker`(Ice 패턴, 기존 `modiv.menubar` 실기능화): `NSScreen.auxiliaryTopRightArea` 노치 폭 계산 + `CGWindowListCopyWindowInfo` 레이어 25 메뉴바 아이콘 분석 + `NSStatusItem` 접이식 구분선(Separator) 및 세컨더리 바 표시.
- **볼트 스키마**: KV 키 `shake_to_open`, `notch_hover_enabled`, `auto_clear_after_drop`, `menubar_hide_enabled`, `shelf_items_json`.
- **3-서피스 UX**: 허브(노치·선반 동작 설정, 라이브 드롭존, 선반 적재 스택, LAN 공유 카드, 메뉴바 오버플로 섹션 에디터) / 노치 플로팅 오버레이(확장형 Dynamic Island) / 팝오버(빠른 드롭존 + 메뉴바 숨김 토글).

### 4.6 플래그십 #6: 디스플레이 밝기·해상도·프로필 프로 (`modiv.display` — Display & DDC Pro Studio)
- **대체 상용 + 오픈소스**: BetterDisplay Pro ($21.99) + MonitorControl (35.1k) + BetterDisplay (35.1k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Display/DisplayStudioView.swift` (~540L)
- **브로커 파일**: `Sources/ModivBrokers/DisplayBroker.swift` (기존 197L -> ~480L 확장), `Sources/ModivBrokers/DisplayDDCAdapter.swift` (~340L 신규)
- **저수준 API & 기능**:
  - `DisplayDDCAdapter`: `PrivateAPIGuards` 경유 Apple Silicon `IOAVServiceReadI2C`/`IOAVServiceWriteI2C`(VCP `0x10` 밝기, `0x12` 명암, `0x62` 스피커 볼륨, `0x60` 입력 소스 `USB-C/DP/HDMI1/HDMI2`), Intel I2C 폴백, 미지원 모니터 시 `CGSetDisplayTransferByFormula` 부드러운 소프트웨어 디밍(0% 이하 야간 초저휘도 포함).
  - `GlobalEventTapHub` 미디어 키(`F1/F2`, `F10/11/12`) 커서 위치 모니터(또는 동기화 그룹) 자동 라우팅 + 노치/HUD OSD 표시.
  - `CGDisplayCopyAllDisplayModes` + `CGConfigureDisplayWithDisplayMode`로 HiDPI 스케일링 모드·주사율(60/120/144Hz) 원클릭 전환.
  - `CGVirtualDisplay` 안전 래퍼로 화면 공유용 16:9 가상 디스플레이 생성/해제(미지원 시 안내 폴백).
  - 멀티 모니터 토폴로지 시각화(드래그 가능한 모니터 배치 카드) + 환경별 프로필(사무실/집/카페) 저장 및 `CGDisplayRegisterReconfigurationCallback` 자동 복원.
- **볼트 스키마**: KV 키 `keyboard_routing_enabled`, `sync_brightness`, `profiles_json`, `input_presets_json`.
- **3-서피스 UX**: 허브(모니터 비주얼 토폴로지 카드·디스플레이별 밝기/명암/볼륨 슬라이더·입력 소스 원클릭 전환·HiDPI/주사율 매트릭스·가상 화면·프로필) / 팝오버(연결 모니터별 컴팩트 밝기+입력 소스 스위치) / 메뉴바 배지(`Disp 80%`).

### 4.7 플래그십 #7: 오디오 믹서·에어팟 마이크 고정 (`modiv.audio` — Audio Mixer & AirPods Guard Studio)
- **대체 상용 + 오픈소스**: SoundSource ($49.00) + ToothFairy ($6.99) + CoreAudio ProcessTap
- **스튜디오 파일**: `Sources/Modiv/Flagships/Audio/AudioStudioView.swift` (~560L)
- **브로커 파일**: `Sources/ModivBrokers/AudioBroker.swift` (기존 290L -> ~520L 확장), `Sources/ModivBrokers/AudioProcessTapEngine.swift` (~420L 신규)
- **저수준 API & 기능**:
  - `AudioProcessTapEngine`(macOS 14.2+ 공식 API, 무-커널확장): `kAudioHardwarePropertyTranslatePIDToProcessObject` -> `CATapDescription(stereoMixdownOfProcesses:)` -> `AudioHardwareCreateProcessTap` -> `AudioHardwareCreateAggregateDevice` + `AVAudioEngine`로 앱별 독립 볼륨(0~200% 부스트), 개별 뮤트, 개별 출력 장치 라우팅, 실시간 L/R RMS/Peak VU 미터 제공.
  - 10밴드 파라메트릭 EQ(`AVAudioUnitEQ`) + 프리셋(Flat / Vocal Clarity / Bass Boost / Late Night Compressor / AutoEq 커브).
  - 에어팟·블루투스 Output Only Lock: `AudioObjectAddPropertyListenerBlock`으로 기본 입력 변경 감지 시 0ms 내 지정 내장/USB 마이크로 자동 복원해 HFP 16kHz 음질 추락 완전 차단.
  - 전역 단축키 하드웨어 마이크 입력 음소거 & Push-to-Talk + 기기 연결 우선순위 자동 전환 규칙.
- **볼트 스키마**: KV 키 `bt_mic_guard_enabled`, `preferred_mic_uid`, `app_mix_rules_json`, `eq_preset`, `eq_gains_json`, `device_priority_json`.
- **3-서피스 UX**: 허브(상단 마스터 출력/입력/BT 가드/전역 마이크 뮤트 바 + 앱별 실시간 VU 믹서 리스트 + 10밴드 인터랙티브 EQ 커브) / 팝오버(마스터 볼륨 + 앱별 슬라이더 4개 + 출력/입력 원클릭 + BT 가드 스위치) / 메뉴바 배지(`Vol 65%` / `Mic Off`).

### 4.8 플래그십 #8: 배터리 보호·전력/온도·스마트 잠자기 방지 (`modiv.power` — Battery Guard & Power Studio)
- **대체 상용 + 오픈소스**: AlDente Pro ($13.99/년) + AlDente (9.3k) + battery (7.2k) + Amphetamine + Lungo ($4.99)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Power/PowerStudioView.swift` (~480L), `PowerFlowCanvas.swift` (~320L)
- **브로커 파일**: `Sources/ModivBrokers/PowerBroker.swift` (기존 262L -> ~580L 확장)
- **저수준 API & 기능**:
  - `AppleSmartBattery` 레지스트리 정밀 계측: 어댑터 입력(W), 시스템 실제 소비(W), 배터리 순 충/방전(W), 전압(mV), 전류(mA), 사이클 수, 설계 대비 건강도(%), 배터리 온도(C).
  - `PowerFlowCanvas`: 어댑터 -> 시스템 / 배터리 간 실시간 전력 흐름 애니메이션 다이어그램(와트 수치 고정폭 표시, 보더리스).
  - 충전 상한(60~85% 슬라이더), 세일링 모드(예: 80% 도달 후 75%까지 자연 방전 대기), 과열 충전 차단(임계 온도 설정), 원클릭 Top Up(100%), 보정 가이드(`PrivateAPIGuards` 경유 SMC 쓰기 지원 시 하드웨어 억제, 비특권 시 80% 알림+최적 충전 안전 폴백).
  - 스마트 조건부 잠자기 방지(`IOPMAssertionCreateWithName`): 프리셋 타이머(15m/1h/3h/무제한), 화면만 절전·시스템 유지, **자동 트리거 규칙**(특정 실행 앱 감지 `NSWorkspace`, AC 전원 연결, 배터리 잔량 > N%, 외장 모니터 연결), 외장 디스크 Drive Alive 주기적 경량 핑.
- **볼트 스키마**: KV 키 `charge_limit_pct`, `sailing_delta_pct`, `heat_limit_c`, `awake_triggers_json`, `drive_alive_paths`.
- **3-서피스 UX**: 허브(실시간 Power Flow 다이어그램 + 충전 보호 제어판 + 조건부 Keep Awake 트리거 빌더 + 건강도/사이클 히스토리) / 팝오버(배터리 %·와트·온도 + 80% 가드 토글 + 원클릭 Keep Awake 타이머) / 메뉴바 배지(`80% 14W` 또는 `Awake 42m`).

### 4.9 플래그십 #9: 윈도우 레이아웃·실시간 창 스위처·전역 단축키 (`modiv.window` — Window Layout & Live Switcher Studio)
- **대체 상용 + 오픈소스**: Rectangle Pro ($9.99) + Rectangle (30.6k) + AeroSpace (24.2k) + AltTab (16.7k) + Loop (12.2k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Window/WindowStudioView.swift` (~500L), `WindowOverlayViews.swift` (~480L)
- **브로커 파일**: `Sources/ModivBrokers/WindowBroker.swift` (기존 215L -> ~540L 확장), `Sources/ModivBrokers/WindowSwitcherEngine.swift` (~360L 신규)
- **저수준 API & 기능**:
  - **AltTab 라이브 창 썸네일 스위처**: `GlobalEventTapHub` `Option+Tab` -> `OverlayPanelManager.windowOverlay`에 모든 열린/최소화 개별 창의 실시간 썸네일(`ScreenCaptureKit` 또는 미허용 시 앱 아이콘+제목 카드) 표시, 퍼지 검색·전환·닫기(`W`)·최소화(`M`).
  - **Loop 커서 추종 래디얼 메뉴 & 고스트 프리뷰**: 트리거 키 홀드 시 커서 위치에 원형 래디얼 메뉴 표시, 마우스 방향에 맞춰 투명 Liquid Glass 프리뷰 프레임 렌더 후 릴리스 시 즉시 `AXUIElement` 스냅.
  - **20종 레이아웃 + 커스텀 간격(Gap) + 드래그 스냅 존 + 가장자리 창 숨기기(Window Stashing)**: 1/2, 1/3, 2/3, 1/4, 1/6, 중앙, 최대화, 다음/이전 모니터 비율 유지 이동, 화면 좌/우 가장자리 스태시.
  - **멀티 모니터 워크스페이스 스냅샷 저장/복원 + 앱별 자동 배치 규칙**: 현재 모든 앱·창의 상대 좌표를 프로필로 저장하고 단축키 또는 모니터 변경 시 1클릭 복원(100% 무-SIP).
- **볼트 스키마**: KV 키 `window_gap_px`, `alttab_enabled`, `loop_trigger_key`, `workspaces_json`, `app_rules_json`.
- **3-서피스 UX**: 허브(인터랙티브 비주얼 레이아웃 프리셋 그리드·실시간 열린 창 썸네일/제어·워크스페이스 스냅샷 저장/복원·앱 자동 배치·단축키 설정) / 플로팅 오버레이(AltTab + Loop 래디얼 + 스냅 고스트) / 팝오버(원클릭 레이아웃·워크스페이스 전환).

### 4.10 플래그십 #10: 캘린더·미팅바·집중 사운드스케이프 (`modiv.meeting` — Calendar, MeetingBar & Focus Studio)
- **대체 상용 + 오픈소스**: Dato ($18) + Session Pro ($39.99/년) + Endel ($49.99/년) + MeetingBar (5.4k) + Itsycal (4.1k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Meeting/MeetingStudioView.swift` (~520L), `FocusSoundscapeView.swift` (~420L)
- **브로커 파일**: `Sources/ModivBrokers/CalendarFocusBroker.swift` (~460L 신규), `Sources/ModivBrokers/SoundscapeEngine.swift` (~340L 신규)
- **저수준 API & 기능**:
  - `EventKit` 실시간 동기화(`EKEventStoreChanged`) + **50종 화상회의 링크 자동 파싱**(Zoom, Google Meet, Teams, Slack Huddle, Webex, Discord, Gather, Whereby 등) 원클릭 참가 + 자연어 빠른 일정 등록.
  - **절대 놓치지 않는 미팅 1분 전 플로팅/풀스크린 알림**(`OverlayPanelManager.meetingAlert`, Esc 즉시 해제, 참가/5분 스누즈).
  - 미니 월간 달력(Itsycal급) + **멀티 타임존 인터랙티브 시간 슬라이더**(서울/도쿄/런던/뉴욕/SF 동시 비교 — 기존 `worldclock` 흡수).
  - 딥워크 포모도로 타이머(25/50/90분 + 휴식 + 세션 종료 1줄 회고 + 주간 히트맵 + 집중 중 방해 앱 `NSRunningApplication.hide()`).
  - `SoundscapeEngine`: 외부 네트워크·MP3 번들 용량 0 MB의 100% 온디바이스 `AVAudioEngine` + `AVAudioSourceNode` 실시간 DSP 합성(브라운 노이즈, 핑크 노이즈, 화이트 노이즈, 필터링 빗소리, 40Hz 감마/10Hz 알파 바이노럴 비트 멀티 레이어 믹서; 포모도로 시작 시 자동 페이드 인, 회의 참가 시 자동 페이드 아웃).
- **볼트 스키마**: `Vaults/modiv.meeting/data/focus_sessions.json`, KV 키 `selected_calendar_ids`, `alert_lead_minutes`, `timezones_json`, `soundscape_mix_json`, `distraction_apps_json`.
- **3-서피스 UX**: 허브(좌측 미니 월간 달력+오늘 일정+타임존 슬라이더, 우측 딥워크 포모도로 링+온디바이스 사운드스케이프 믹서+주간 집중 통계) / 팝오버(다음 회의 원클릭 참가 + 미니 달력 + 포모도로/사운드 빠른 토글) / 메뉴바 배지(`리뷰 12m` 또는 `24:50`).

### 4.11 플래그십 #11: 앱별 한영 입력기·마우스 스크롤 분리 (`modiv.input` — Input & Pointer Precision Studio)
- **대체 상용 + 오픈소스**: BetterMouse ($7.99) + Mos (22.2k) + Mac Mouse Fix (11.4k) + LinearMouse (7.4k) + Input Source Pro (3.8k)
- **스튜디오 파일**: `Sources/Modiv/Flagships/Input/InputStudioView.swift` (~520L), `CaretIndicatorView.swift` (~240L)
- **브로커 파일**: `Sources/ModivBrokers/InputSourceBroker.swift` (기존 124L -> ~440L 확장), `Sources/ModivBrokers/PointerInertiaEngine.swift` (~380L 신규)
- **저수준 API & 기능**:
  - `NSWorkspace.didActivateApplicationNotification` + `Carbon` TIS(`TISSelectInputSource`) 기반 **앱별·브라우저 URL 도메인별 자동 한영(다국어) 입력기 전환** (예: Terminal/Cursor/Xcode -> ABC, KakaoTalk/Notion -> 두벌식 한글).
  - `CaretIndicatorView`: 입력기 또는 앱 전환 시 `AXUIElement`(`kAXFocusedUIElementAttribute` -> `kAXBoundsForRangeParameterizedAttribute`, 실패 시 마우스 커서 위치 폴백) 옆에 `OverlayPanelManager.caretIndicator`로 0.8초간 `한` / `A` 초슬림 Liquid Glass 배지 표시.
  - `PointerInertiaEngine` (`GlobalEventTapHub` 연동): `CGEventField.scrollWheelEventIsContinuous == 0` 판별로 **트랙패드 자연 스크롤을 유지한 채 외장 마우스 휠만 독립 반전** + 120Hz 물리 보간 부드러운 관성 스크롤(강도/속도/예외 앱 설정).
  - `IOHIDManager` 외장 마우스 VendorID/ProductID 프로필 + 포인터 가속 비활성화(1:1 리니어) + 측면 버튼(Button 4/5)·미들 클릭 제스처 매핑(뒤로/앞으로, Mission Control, 스페이스 전환) + Caps Lock 패스트트랙 옵션.
- **볼트 스키마**: KV 키 `app_input_rules_json`, `url_input_rules_json`, `caret_badge_enabled`, `reverse_mouse_wheel`, `smooth_scroll_enabled`, `smooth_scroll_step`, `disable_pointer_accel`, `side_button_actions_json`.
- **3-서피스 UX**: 허브(3탭: 앱/URL 한영 규칙 & 커서 배지 프리뷰 · 외장 마우스 스크롤/관성 테스트 패드 · 버튼 제스처/기기 프로필) / 팝오버(현재 입력기 원클릭 전환 + 외장 휠 반전/관성 토글 + 커서 배지 토글) / 메뉴바 배지(`한` / `EN`).

### 4.12 플래그십 #12: 개발자 로컬 포트·프로세스·Docker/Git 허브 (`modiv.devports` — DevOps Local Control Studio)
- **대체 상용 + 오픈소스**: PortKiller ($9~19) + Sloth (9.0k) + LuLu (13.9k 가시화) + OrbStack (9.7k) + Homebrew Services
- **스튜디오 파일**: `Sources/Modiv/Flagships/DevOps/DevOpsStudioView.swift` (~560L)
- **브로커 파일**: `Sources/ModivBrokers/DevOpsBroker.swift` (기존 217L -> ~540L 확장), `Sources/ModivBrokers/DockerSocketClient.swift` (~360L 신규)
- **저수준 API & 기능**:
  - `libproc` 네이티브 소켓 열거(`proc_listallpids` + `PROC_PIDLISTFDS` + `PROC_PIDFDSOCKETINFO` + `PROC_PIDVNODEPATHINFO`): `lsof` 스폰 없이 밀리초 단위로 모든 리스닝 TCP/UDP 포트 및 ESTABLISHED 아웃바운드 연결을 추출하고, 프로젝트 디렉터리·런타임(Node/Vite/Python/Go/Rust/Postgres)·Git 브랜치/Dirty 파일 수를 자동 매핑(`lsof` 파서는 호환/폴백용 유지).
  - 원클릭 `localhost:<port>` 브라우저 열기, 주소 복사, `SIGTERM` -> `SIGKILL` 2단계 안전 종료(현재 UID 소유 프로세스 전용 가드 유지).
  - `DockerSocketClient`: POSIX `AF_UNIX` 소켓(`/var/run/docker.sock` 및 `~/.orbstack/run/docker.sock` 자동 감지) HTTP-over-UDS로 Docker/OrbStack 컨테이너 목록·Compose 그룹·CPU/상태 조회 및 Start/Stop/Restart/실시간 로그 스트리밍 제공(미실행 시 깔끔한 대기 상태 표시).
  - Homebrew Services(`brew services list --json`) 실시간 상태 조회 및 원클릭 Start/Stop/Restart.
  - 프로세스별 열린 소켓/아웃바운드 연결 인스펙터(Sloth + LuLu 경량 가시화) 및 즐겨찾기 Git 저장소 미니 대시보드.
- **볼트 스키마**: KV 키 `watched_git_repos_json`, `docker_socket_override`, `pinned_ports_json`.
- **3-서피스 UX**: 허브(4탭: 로컬 포트 & Git 컨텍스트 · Docker/OrbStack 컨테이너 · Homebrew 서비스 · 열린 소켓/아웃바운드 인스펙터) / 팝오버(활성 개발 포트 목록 + 원클릭 열기/종료 + Docker 컨테이너 퀵 토글) / 메뉴바 배지(`Port 4 · Dk 2`).

---

## 5. 호스트 UI · 카탈로그 · 테스트 개편 명세

1. **`HomeView.swift`**:
   - "60개 도구" 문구 및 토이 팩 제거 -> **공식 플래그십 12종** 기준 3대 추천 팩으로 재편:
     - `Mac 필수 코어 4종`: `modiv.clipboard`, `modiv.stats`, `modiv.window`, `modiv.shelf`
     - `하드웨어·미디어 프로 4종`: `modiv.display`, `modiv.audio`, `modiv.power`, `modiv.capture`
     - `업무·개발 파워 4종`: `modiv.cleaner`, `modiv.meeting`, `modiv.input`, `modiv.devports`
   - 하단 빠른 제어에 `CommandPalette` 내장 시스템 액션(Pure Paste, 다크 테마, 잠자기 방지, 바탕화면 숨김) 직결.
2. **`MarketplaceView.swift`**:
   - 상단 필터를 `플래그십 12` / `설치됨` / `커스텀(AI·커뮤니티)` 3종으로 명쾌하게 정리.
   - 각 플래그십 카드에 **대체 상용+오픈소스 배지**(예: `Paste · Maccy 대체`)와 `Native Studio` 뱃지 표시.
   - AI 스튜디오·`.modivpkg` 드래그 업로드·Ed25519 서명·원격 동기화는 100% 그대로 유지.
3. **`HubWindow.swift` & `MenuBarPill.swift`**:
   - `activeModuleWorkspace` 및 `livePluginSurface`가 `rec.manifest.runtimeKind == .nativeFlagship`이면 `FlagshipStudioRouter`로 전용 네이티브 SwiftUI 스튜디오/컴팩트 뷰를 렌더하고, `.wasm`/`.script`이면 기존 `NativeReconcilerView`로 렌더한다.
   - 사이드바에 `Flagship 12`가 깔끔히 보이도록 카테고리 정렬·즐겨찾기·상태바 고정·업데이트 배지를 유지한다.
4. **`Resources/Info.plist`**:
   - 신규 필수 TCC 설명 키 추가: `NSAudioCaptureUsageDescription`, `NSCalendarsFullAccessUsageDescription`, `NSCalendarsUsageDescription`, `NSLocalNetworkUsageDescription`.
5. **테스트 개편**:
   - `DesignLintTests.swift`: `OfficialCatalog.all.count == 12`, 전 플래그십 `runtimeKind == .nativeFlagship`, 이모지 0건, 2,000줄 상한, 가짜 다운로드 수 0건 검증.
   - `LocalizationTests.swift`: 12종 플래그십 KO/EN 키 100% 패리티 및 즉각 언어 전환 검증.
   - `Flagship12E2ETests.swift`: 12종 전수 설치 -> 브로커 실행 -> 볼트 격리 확인 -> 재시작 복원 -> 6단계 0-Byte 삭제(`0 Bytes`, `0 KV`, `0 plist`) + 구 48종 토이 자동 마이그레이션 검증.
   - `WasmSandboxTests.swift`, `VaultAndPurgeTests.swift`, `AIStudioAndMarketplaceE2ETests.swift`: WASI/스크립트/AI 스튜디오 생태계 회귀 0건 확인.

---

## 6. Phase 2 병렬 구현 계획 (워커 5명 · 파일 충돌 0건 매트릭스)

### 6.1 실행 스테이지 설계 (충돌 원천 봉쇄)

```mermaid
flowchart LR
    S2A["Stage 2A: Worker 1 (core-host)<br/>48종 토이 철거 · FlagshipCatalog 12종 · 4대 공유 인프라 · 호스트 셸 계약 확정"]
    S2B2["Stage 2B: Worker 2 (flagship-system-hw)<br/>#2 Stats · #3 Cleaner · #8 Power"]
    S2B3["Stage 2B: Worker 3 (flagship-av-display)<br/>#4 Capture · #6 Display · #7 Audio"]
    S2B4["Stage 2B: Worker 4 (flagship-workspace-input)<br/>#5 Shelf · #9 Window · #11 Input"]
    S2B5["Stage 2B: Worker 5 (flagship-productivity-dev)<br/>#1 Clipboard · #10 Meeting · #12 DevOps"]
    S2C["Stage 2C: Worker 1 (core-host)<br/>12종 라우터 최종 바인딩 · 구 브로커 2건 삭제 · E2E/RAM SLA/1px 시각 QA"]

    S2A --> S2B2
    S2A --> S2B3
    S2A --> S2B4
    S2A --> S2B5
    S2B2 --> S2C
    S2B3 --> S2C
    S2B4 --> S2C
    S2B5 --> S2C
```

- **왜 3스테이지(2A -> 4-Way 병렬 2B -> 2C)인가**:
  - Stage 2A에서 `Worker 1`이 공유 계약(`RuntimeKind.nativeFlagship`, `FlagshipCatalog`, `FlagshipStudioModule` 프로토콜, `Shared/` 인프라 4종, `FlagshipPrimitives`)을 고정하고 토이 48종을 철거해 빌드가 통과하는 깨끗한 베이스라인을 만든다.
  - Stage 2B에서 `Worker 2, 3, 4, 5`가 **각자 정확히 3개 플래그십(브로커 + SwiftUI 스튜디오 + 전용 단위 테스트)**을 100% 독립 파일 집합에서 동시에 구현한다. 공유 파일(`NativeBrokerHub.swift`, `FlagshipStudioRouter.swift`, `App.swift`, `PluginHost.swift`)은 Stage 2B 워커들이 절대 수정하지 않는다.
  - Stage 2C에서 `Worker 1`이 완성된 12종 스튜디오·브로커를 `FlagshipStudioRouter.swift`와 `NativeBrokerHub.swift`에 최종 등록하고, 레거시 파일 2건(`MeetingTransferBroker.swift`, `Sources/Modiv/ClipboardBroker.swift`)을 삭제한 뒤 전체 빌드·스모크·RAM SLA(`<= 25 MB`)·12종 라이브 캡처 1px 검수를 완결한다.

### 6.2 충돌 0건 파일 소유권 매트릭스 (모든 파일에 정확히 1명의 소유자만 배정)

| 소유 워커 | 작업 구분 | 독점 소유 파일 경로 (타 워커 수정 절대 금지) | 예상 줄 수/파일 |
|---|---|---|---|
| **Worker 1**<br>`core-host` | **삭제 (토이 48종 + 레거시)** | `Sources/ModivCore/Catalog/ExpandedCatalog.swift`<br>`Sources/ModivCore/Catalog/CatalogDeveloperModules.swift`<br>`Sources/ModivCore/Catalog/CatalogProductivityModules.swift`<br>`Sources/ModivCore/Catalog/CatalogDesignMediaModules.swift`<br>`Sources/ModivCore/Catalog/CatalogSecuritySystemModules.swift`<br>`Sources/ModivCore/StarterPlugins.swift`<br>`Sources/ModivCore/OfficialModules.swift`<br>`Tests/ModivCoreTests/All60ModulesE2ETests.swift`<br>`Tests/ModivCoreTests/All16ModulesE2ETests.swift`<br>`Sources/ModivBrokers/MeetingTransferBroker.swift` (Stage 2C 삭제)<br>`Sources/Modiv/ClipboardBroker.swift` (Stage 2C 삭제) | 삭제 (-5,412L) |
| **Worker 1**<br>`core-host` | **신규 (코어 · 공유 인프라)** | `Sources/ModivCore/FlagshipCatalog.swift`<br>`Sources/ModivBrokers/Shared/GlobalEventTapHub.swift`<br>`Sources/ModivBrokers/Shared/PermissionCenter.swift`<br>`Sources/ModivBrokers/Shared/PrivateAPIGuards.swift`<br>`Sources/ModivBrokers/Shared/DemandDrivenScheduler.swift`<br>`Sources/Modiv/Shared/OverlayPanelManager.swift`<br>`Sources/Modiv/Shared/FlagshipPrimitives.swift`<br>`Sources/Modiv/Shared/FlagshipStudioRouter.swift`<br>`Tests/ModivCoreTests/Flagship12E2ETests.swift` | 각 180~450L |
| **Worker 1**<br>`core-host` | **수정 (호스트 셸 · 통합)** | `Package.swift`<br>`Resources/Info.plist`<br>`Sources/ModivBrokers/NativeBrokerHub.swift`<br>`Sources/ModivCore/Manifest.swift`<br>`Sources/ModivCore/PluginHost.swift`<br>`Sources/ModivCore/Marketplace.swift`<br>`Sources/ModivCore/Localization.swift`<br>`Sources/ModivCore/ModuleTelemetry.swift`<br>`Sources/Modiv/App.swift`<br>`Sources/Modiv/AppState.swift`<br>`Sources/Modiv/HubWindow.swift`<br>`Sources/Modiv/HomeView.swift`<br>`Sources/Modiv/MarketplaceView.swift`<br>`Sources/Modiv/MenuBarPill.swift`<br>`Sources/Modiv/CommandPalette.swift`<br>`Sources/Modiv/VaultAuditView.swift`<br>`Sources/Modiv/SettingsView.swift`<br>`Sources/Modiv/Diagnostics.swift`<br>`Tests/ModivCoreTests/DesignLintTests.swift`<br>`Tests/ModivCoreTests/LocalizationTests.swift`<br>`Tests/ModivCoreTests/MarketplaceAndAITests.swift`<br>`Tests/ModivCoreTests/NativeBrokersTests.swift` | 모두 < 1,000L 유지 |
| **Worker 2**<br>`flagship-system-hw` | **#2 Stats · #3 Cleaner · #8 Power** | `Sources/ModivBrokers/MachTelemetryBroker.swift` (수정)<br>`Sources/ModivBrokers/HardwarePrivacyMonitor.swift` (신규)<br>`Sources/ModivBrokers/CleanerAuditBroker.swift` (수정)<br>`Sources/ModivBrokers/DiskMapScanner.swift` (신규)<br>`Sources/ModivBrokers/PowerBroker.swift` (수정)<br>`Sources/Modiv/Flagships/Stats/StatsStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Stats/StatsViewModel.swift` (신규)<br>`Sources/Modiv/Flagships/Cleaner/CleanerStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Cleaner/CleanerSunburstView.swift` (신규)<br>`Sources/Modiv/Flagships/Power/PowerStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Power/PowerFlowCanvas.swift` (신규)<br>`Tests/ModivCoreTests/FlagshipSystemHWTests.swift` (신규) | 각 220~780L |
| **Worker 3**<br>`flagship-av-display` | **#4 Capture · #6 Display · #7 Audio** | `Sources/ModivBrokers/VisionCaptureBroker.swift` (수정)<br>`Sources/ModivBrokers/MediaOptimizerBroker.swift` (신규)<br>`Sources/ModivBrokers/DisplayBroker.swift` (수정)<br>`Sources/ModivBrokers/DisplayDDCAdapter.swift` (신규)<br>`Sources/ModivBrokers/AudioBroker.swift` (수정)<br>`Sources/ModivBrokers/AudioProcessTapEngine.swift` (신규)<br>`Sources/Modiv/Flagships/Capture/CaptureStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Capture/CaptureAnnotatorView.swift` (신규)<br>`Sources/Modiv/Flagships/Display/DisplayStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Audio/AudioStudioView.swift` (신규)<br>`Tests/ModivCoreTests/FlagshipAVDisplayTests.swift` (신규) | 각 340~560L |
| **Worker 4**<br>`flagship-workspace-input` | **#5 Shelf · #9 Window · #11 Input** | `Sources/ModivBrokers/NotchShelfBroker.swift` (신규)<br>`Sources/ModivBrokers/MenuBarManagerBroker.swift` (신규)<br>`Sources/ModivBrokers/WindowBroker.swift` (수정)<br>`Sources/ModivBrokers/WindowSwitcherEngine.swift` (신규)<br>`Sources/ModivBrokers/InputSourceBroker.swift` (수정)<br>`Sources/ModivBrokers/PointerInertiaEngine.swift` (신규)<br>`Sources/Modiv/Flagships/Shelf/ShelfStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Shelf/NotchFloatingPanelView.swift` (신규)<br>`Sources/Modiv/Flagships/Window/WindowStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Window/WindowOverlayViews.swift` (신규)<br>`Sources/Modiv/Flagships/Input/InputStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Input/CaretIndicatorView.swift` (신규)<br>`Tests/ModivCoreTests/FlagshipWorkspaceInputTests.swift` (신규) | 각 240~540L |
| **Worker 5**<br>`flagship-productivity-dev` | **#1 Clipboard · #10 Meeting · #12 DevOps** | `Sources/ModivBrokers/ClipboardProBroker.swift` (신규)<br>`Sources/ModivBrokers/CalendarFocusBroker.swift` (신규)<br>`Sources/ModivBrokers/SoundscapeEngine.swift` (신규)<br>`Sources/ModivBrokers/DevOpsBroker.swift` (수정)<br>`Sources/ModivBrokers/DockerSocketClient.swift` (신규)<br>`Sources/Modiv/Flagships/Clipboard/ClipboardStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Clipboard/ClipboardCardViews.swift` (신규)<br>`Sources/Modiv/Flagships/Meeting/MeetingStudioView.swift` (신규)<br>`Sources/Modiv/Flagships/Meeting/FocusSoundscapeView.swift` (신규)<br>`Sources/Modiv/Flagships/DevOps/DevOpsStudioView.swift` (신규)<br>`Tests/ModivCoreTests/FlagshipProductivityDevTests.swift` (신규) | 각 340~560L |

**비수정 보존 파일 (전 워커 무변경 원칙)**: `VaultStorage.swift`, `PurgeEngine.swift`, `KeychainVault.swift`, `SelfUninstaller.swift`, `Multiplexer.swift`, `WasmBridge.swift`, `ScriptSandbox.swift`, `UITree.swift`, `AIPluginGenerator.swift`, `NativeReconciler.swift`, `AIStudioView.swift`, `Design.swift`, `Glass.swift`, `VisualPrimitives.swift`, `WindowToolbar.swift`, `SystemToggleBroker.swift`, `SystemBroker.swift`, `rust/**`, `Tests/ModivCoreTests/VaultAndPurgeTests.swift`, `Tests/ModivCoreTests/WasmSandboxTests.swift`, `Tests/ModivCoreTests/AIStudioAndMarketplaceE2ETests.swift`.
*(주: `Design.swift`에 신규 토큰이 정말 필요한 경우에도 Worker 2~5가 직접 수정하지 않고, `FlagshipPrimitives.swift`에 공용 확장을 요청하거나 Worker 1에게 위임해 충돌 0건을 보장한다.)*

### 6.3 워커 간 인터페이스 사전 고정 규칙 (Stage 2B 병렬 컴파일 보장)

1. 각 플래그십 스튜디오는 최상위 `struct <Name>FlagshipModule: FlagshipStudioModule`을 노출한다:
   - Worker 2: `StatsFlagshipModule`, `CleanerFlagshipModule`, `PowerFlagshipModule`
   - Worker 3: `CaptureFlagshipModule`, `DisplayFlagshipModule`, `AudioFlagshipModule`
   - Worker 4: `ShelfFlagshipModule`, `WindowFlagshipModule`, `InputFlagshipModule`
   - Worker 5: `ClipboardFlagshipModule`, `MeetingFlagshipModule`, `DevOpsFlagshipModule`
2. 각 브로커는 `public static let shared` 싱글턴을 제공해 Stage 2B 동안 `NativeBrokerHub.swift`를 건드리지 않고도 스튜디오와 테스트에서 즉시 컴파일·검증할 수 있게 한다(Stage 2C에서 `NativeBrokerHub`가 각 브로커 프로퍼티를 동일 인스턴스로 연결).
3. Stage 2B 각 워커는 자기 도메인 테스트만 실행해 검증한다(최소 변경분 테스트 원칙):
   - Worker 2: `swift test --filter FlagshipSystemHWTests`
   - Worker 3: `swift test --filter FlagshipAVDisplayTests`
   - Worker 4: `swift test --filter FlagshipWorkspaceInputTests`
   - Worker 5: `swift test --filter FlagshipProductivityDevTests`

---

## 7. Phase 2 완료 검증 게이트 (Acceptance Criteria)

Stage 2C 통합 완료 후 아래 5대 게이트를 모두 통과해야 출시 준비 완료로 판정한다.

1. **정적 디자인 · 규율 린트 (`DesignLintTests`)**:
   - `OfficialCatalog.all.count == 12`, 전 항목 `runtimeKind == .nativeFlagship`, 가짜 다운로드 0건
   - `Sources/`, `docs/`, `rust/` 이모지(`0x1F300...0x1FAFF`, `0x2600...0x27BF`) 0건
   - 단일 파일 2,000줄 초과 0건(모든 신규 파일 <= 1,500줄)
   - 장식 `border`/`stroke` 및 녹색 상태색(`Color.green` / `.green`) 0건
2. **단위 · 통합 테스트 (`swift test`)**:
   - 기존 코어 3종(`VaultAndPurgeTests`, `WasmSandboxTests`, `AIStudioAndMarketplaceE2ETests`) 100% 통과
   - 신규 5종(`FlagshipSystemHWTests`, `FlagshipAVDisplayTests`, `FlagshipWorkspaceInputTests`, `FlagshipProductivityDevTests`, `Flagship12E2ETests`) 100% 통과
   - 12종 플래그십 개별 6단계 0-Byte 삭제 후 `totalRemainingBytes == 0`, `remainingKVRows == 0`, `userPreferencesPluginPlistCount == 0`
3. **앱 번들 빌드 · 서명 · 스모크**:
   - `bash scripts/build.sh` -> `codesign --verify --strict Modiv-Dev.app` -> `Modiv-Dev.app/Contents/MacOS/Modiv --smoke`
4. **메모리 · 지연 SLA 실측 (`--ram-check`)**:
   - 유휴 `PHYS_FOOTPRINT_MB <= 25.0 MB` (활성 `<= 70.0 MB`), 잔여 `0 Bytes`, `PREFERENCES_PLUGIN_PLISTS=0`
5. **1px 시각 검수 (`--live-capture`)**:
   - 홈(라이트/다크), 스토어(플래그십 12 + 커스텀), 메뉴바 팝오버, AI 스튜디오, 성능·볼트 감사, 그리고 **12종 플래그십 스튜디오 전체**(라이트/다크 + 한/영 + 소형 680x540 반응형) 실창 PNG를 육안 검수해 텍스트 잘림·겹침·보더리스 위반·녹색 잔존·고정폭 숫자 틀어짐 0건을 확인한다.
