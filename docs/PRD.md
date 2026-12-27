# Modiv (모두) 제품 요구사항 정의서 (PRD)

- **작성일**: 2026-12-26
- **버전**: v1.0 (DEV-STANDARD 5절 표준 7항목 준수)
- **제품명**: Modiv (한국어: 모두) — macOS 모듈형 유틸리티 호스트 및 제로 레지듀(Zero-Residue) 플러그인 플랫폼
- **대상 플랫폼**: macOS 14.2+ (macOS 26 Tahoe / macOS 27 Golden Gate Liquid Glass 호환, Apple Silicon 및 Intel 지원; WASI/WIT 플러그인 규격은 Windows/Linux 이식 가능)

---

## 1. 목표 · 핵심 KPI · 비범위

### 1.1 해결할 문제 및 제품 비전
데스크톱 사용자가 창 관리, 클립보드 기록, 외장 모니터 밝기 제어, 앱별 볼륨 믹서, 파일 선반, AI 토큰 한도 추적 등 수십 개의 단일 목적 유틸리티를 개별 설치하면서 발생하는 4대 구조적 문제를 근본적으로 해결한다.
1. **메뉴바 공간 붕괴**: 14종 개별 유틸리티(~608 pt)가 14인치 MacBook Pro 가용 폭(~322 pt)을 초과해 노치 뒤로 가려짐.
2. **상주 메모리 비대화 및 이벤트 훅 충돌**: 14종 개별 프로세스 상주(726~1,650 MB)와 다중 이벤트 탭 충돌.
3. **삭제 후 잔여 쓰레기 누적**: 앱 삭제 후 `~/Library` 컨테이너·`cfprefsd` plist 캐시·고아 `LaunchAgents`/헬퍼 잔존.
4. **서드파티 보안 경계 부재**: 커뮤니티 플러그인의 무제한 파일·네트워크 접근.

Modiv는 **단일 네이티브 호스트 코어 + WASI/WIT 언어 중립적 샌드박스 + Zero-WebView 선언적 네이티브 UI + 단일 불투명 볼트(0-Byte 삭제)**로 이를 해결한다.

### 1.2 출시 1차 목표 (MVP) 및 핵심 KPI
- **MVP 범위**: Modiv 호스트 앱(`Modiv.app`) + Rust `wasmtime` 기반 WASI 샌드박스 런타임(`libmodiv_runtime.a`) + 공식 1호 번들 플러그인 `modiv.clipboard` (VaultClip & Pure Paste) + 공식 16종 카탈로그(P0/P1/P2 로드맵) + 6단계 0-Byte 삭제 엔진 + 자가 완전 제거(Self-Uninstall).
- **핵심 KPI (SLA)**:
  - 유휴 상주 메모리(Idle RAM): **<= 25 MB** (활성 사용 <= 70 MB)
  - 메뉴바 점유 폭: 기본 **34 pt** (인라인 배지 포함 **<= 82 pt**, 14종 개별 앱 대비 86.5~94.4% 절감)
  - 선언적 UI 렌더·패치 지연: **< 16 ms** (60fps 1프레임 이내)
  - 플러그인 삭제 후 호스트 관리 영역 잔여 데이터: **0 Bytes** 및 `~/Library/Preferences/` 내 플러그인 `.plist` **0건**
  - WASI 샌드박스 리소스 상한 강제: 기본 선형 메모리 **16 MB**(미디어 모듈 최대 64 MB), 호출당 CPU Fuel 및 실행 데드라인 **500 ms**

### 1.3 비범위 (Non-Goals)
- Mac App Store 배포 (강제 App Sandbox가 `CGEvent.post()` 및 전역 창 제어를 차단하므로 Developer ID 서명·Hardened Runtime·Apple 공증 직접 배포 및 Homebrew Cask 채택).
- 서명 주체가 다른 외부 네이티브 동적 라이브러리(`.dylib`)의 호스트 프로세스 직접 로딩 금지.
- 커널 확장(`kext`) 또는 SIP(System Integrity Protection) 비활성화를 요구하는 기능 제외.
- 무거운 독립형 창작 스위트(전문 영상 편집기, 풀스택 IDE, 수 GB급 로컬 LLM 번들링) 제외.

---

## 2. 인프라 배치 (0원 우선 원칙)

Modiv 호스트 앱과 `modiv.clipboard` 등 로컬 유틸리티는 **100% 온디바이스 로컬 우선(Local-First)**으로 동작하여 상시 백엔드 서버 비용이 **월 $0**이다.

| 계층 | 선택 인프라 | 역할 | 월 예상 비용 |
|---|---|---|---|
| 정적 랜딩 · 문서 · 약관 · 릴리스 메타 | **Cloudflare Pages** (Direct Upload) | `modiv.ezbuilder.app` 제품 소개, 다운로드 링크, 개인정보처리방침, 이용약관, 플러그인 카탈로그 정적 인덱스(`index.json`) | **$0** (무료 무제한 정적 대역폭) |
| 공증 바이너리 · `.wasm` 플러그인 배포 | **GitHub Releases** + Homebrew Cask | `Modiv.dmg`, `sha256_pin` 고정 공식 `.wasm` 번들 배포 | **$0** |
| 런타임 실행 · 저장 | **사용자 로컬 macOS** | 단일 불투명 볼트, SQLite3 가상 KV, OS 키체인 | **$0** |

향후 커뮤니티 플러그인 제출 자동화(재현 가능 빌드 CI 검증)가 필요할 경우 GitHub Actions 공개 저장소 무료 티어($0)를 우선 사용하며, 별도 상시 VPS(`ezbuilder.app`/`oci-free`) 배치는 불필요하다.

---

## 3. 데이터 · 캐시 · 큐 스키마 및 삭제 범위

### 3.1 로컬 단일 불투명 볼트 (Opaque Vault)
모든 플러그인은 OS 실제 경로를 볼 수 없으며, 호스트 루트(`~/Library/Application Support/app.ezbuilder.modiv/`) 아래 단일 볼트에만 격리된다.
- `Modules/<plugin_id>@<sha256>/`: 불변 `.wasm` 바이너리 및 `modiv.manifest.json`.
- `Vaults/<plugin_id>/data/`: 플러그인 영속 데이터 (WASI 가상 경로 `/data`로 사전 개방 마운트, 심볼릭 링크 탈출 차단).
- `Vaults/<plugin_id>/cache/`: 플러그인 임시 캐시 (WASI 가상 경로 `/cache`로 마운트).
- `modiv_config.sqlite`: macOS 시스템 SQLite3 기반 가상 KV 저장소 (`PRAGMA auto_vacuum = INCREMENTAL`, 삭제 시 `PRAGMA incremental_vacuum`). 플러그인은 `UserDefaults`에 접근 불가하므로 `~/Library/Preferences/`에 플러그인 `.plist`가 생성되지 않는다.
- OS 키체인(`modiv.plugin.<plugin_id>` 네임스페이스): `secret` 타입 환경설정 및 토큰 격리 보관.

### 3.2 서버 DB · 캐시 · 큐
- 서버 DB(PostgreSQL), Redis, RabbitMQ **미사용** (로컬 전용 아키텍처).

### 3.3 6단계 원자적 삭제 및 자가 완전 제거 범위
플러그인 삭제 시 `PurgeEngine`이 다음 6단계를 원자적으로 실행한다.
1. 활성 WASI 워커 종료 및 대기 IPC 취소.
2. 호스트 멀티플렉서(전역 단축키, 메뉴바/노치 슬롯, 클립보드 팬아웃, 스케줄러) 핸들 일괄 해제.
3. OS 키체인 `modiv.plugin.<plugin_id>` 시크릿 영구 파기.
4. `modiv_config.sqlite` 내 해당 `plugin_id` 레코드 소거 및 `PRAGMA incremental_vacuum` 실행.
5. `Modules/<id>@<sha256>/` 및 `Vaults/<id>/` 완전 삭제 (선택 시 `Restore-Info.json` 포함 단일 ZIP 아카이브를 OS 휴지통으로 이동).
6. 사후 0-Byte 무결성 감사(`PurgeAuditReport`) 실행으로 잔여 용량 0 Bytes 검증.

호스트 앱 자체 제거(`SelfUninstaller`) 시 `SMAppService` 해제 -> `UserDefaults.removePersistentDomain(forName: "app.ezbuilder.modiv")`로 `cfprefsd` 인메모리 캐시 정리 -> 볼트 및 앱 번들 휴지통 이동 -> `tccutil reset All app.ezbuilder.modiv` 원클릭 복사 안내를 제공한다.

---

## 4. 도메인 · Pages/Workers · 법적 문서 · 식별자

- **제품 도메인**: `https://modiv.ezbuilder.app` (Cloudflare Pages Direct Upload 배포)
- **포털 등록**: `https://www.ezbuilder.app` 제품 카드 및 법적 문서 링크 동기화
- **개인정보처리방침**: `https://modiv.ezbuilder.app/privacy`
- **이용약관**: `https://modiv.ezbuilder.app/terms`
- **macOS 번들 ID**: `app.ezbuilder.modiv`
- **문의 · 지원 · 스토어 이메일**: `builder.ez+modiv@gmail.com`

---

## 5. GA4 계측 스키마 (로컬 우선 면제 사유)

- **앱(Modiv.app)**: **GA4 / Firebase Analytics 미적용 (면제)**.
  - **면제 사유**: Modiv는 클립보드(`modiv.clipboard`), 창 정보, 로컬 포트 등 민감한 데스크톱 데이터를 다루는 **100% 로컬 우선(Local-First) · 무네트워크 텔레메트리** 원칙을 핵심 보안 가치로 삼는다. 앱 바이너리에 외부 분석 SDK나 네트워크 트래킹 코드를 일절 포함하지 않으며, `modiv.clipboard` 매니페스트의 `network_policy`도 기본 완전 차단 상태다.
- **웹 랜딩(`modiv.ezbuilder.app`)**: 정적 소개 페이지에 한해 필요 시 기본 OFF 옵트인(DNT/GPC 준수) 웹 계측만 검토하며, 앱 내 개인 데이터는 절대 수집하지 않는다.

---

## 6. 디자인 · 결제 · 보안 경계

### 6.1 디자인 경계
- `DESIGN-STANDARD.md` 및 [docs/DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) 준수.
- **이모지 절대 금지**: UI 크롬, 아이콘, 라벨, 알림, 문서, 로그, 코드 주석 전반에서 이모지 0건 강제(`DesignLintTests` 자동 검증).
- **보더리스 & Liquid Glass 5계층**: 장식선(`border`/`stroke`) 배제, 면의 명도 차·공간·타이포·SF Symbols·5계층 서피스(`.workspace`, `.tile`, `.floating`, `.command`, `.miniature`)로 위계 표현.
- **1px 검증**: `--screens` 헤드리스 결정론적 7종 PNG 캡처로 라이트/다크·한글/영문·고정 폭 숫자(`.monospacedDigit()`) 전수 검수.

### 6.2 결제 경계
- 1차 MVP는 무료 오픈 플랫폼으로 인앱 결제 미포함. 향후 유료 프로 기능 또는 스토어 정산 도입 시 `billing-integrity` 스킬 게이트 필수 적용.

### 6.3 보안 경계
- **2-Plane 격리**: 제1평면 WASI 컴포넌트 샌드박스(선형 메모리 격리, Capability 화이트리스트, Fuel/데드라인 제한) + 제2평면 특권 분리 XPC 시스템 브로커.
- **클립보드 개인정보 보호**: `org.nspasteboard.ConcealedType`, `AutoGeneratedType`, `TransientType` 및 비밀번호 관리 앱(1Password, Keychain, Bitwarden 등) 자동 제외.
- **경로 탈출 차단**: 모든 볼트 파일 연산 전 경로 정규화 및 Symlink 탈출 검증 강제.
- **일괄 기상 지터**: 향후 원격 카탈로그 갱신 도입 시 기기 해시 기반 `0~10분` 고정 지터 적용.

---

## 7. 검증 및 출시 계획

### 7.1 영향 테스트 및 자동 검증 명령
1. **Rust 런타임 & Wasm 플러그인 테스트**:
   `RUSTUP_HOME=/Users/ezbuilder/.rustup CARGO_HOME=/Users/ezbuilder/.cargo PATH="/Users/ezbuilder/.cargo/bin:/opt/homebrew/bin:$PATH" cargo test --manifest-path rust/Cargo.toml`
2. **Swift 코어 단위/통합/린트 테스트**:
   `swift test` (`VaultAndPurgeTests`, `WasmSandboxTests`, `DesignLintTests`)
3. **앱 번들 빌드 · 서명 · 스모크**:
   `bash scripts/build.sh` -> `codesign --verify --strict Modiv-Dev.app` -> `Modiv-Dev.app/Contents/MacOS/Modiv --smoke`
4. **SLA 및 제로 레지듀 실측**:
   `Modiv-Dev.app/Contents/MacOS/Modiv --ram-check` (유휴 RAM, 렌더 지연 ms, 6단계 삭제 잔여 0 Bytes, `~/Library/Preferences/modiv.clipboard*.plist` 0건)
5. **시각 QA**:
   `Modiv-Dev.app/Contents/MacOS/Modiv --screens <outDir>` (7종 PNG 전수 육안 검수)

### 7.2 출시 절차
- 기본 브랜치 `develop`에서 모든 테스트·스모크·1px 시각 검수 통과 후 오너 명시 승인을 거쳐 `main` 병합.
- 릴리스 빌드 시 Developer ID 서명, Hardened Runtime 활성화, Apple 공증(Notarization), Homebrew Cask 업데이트 및 `modiv.ezbuilder.app` Cloudflare Pages 배포.
