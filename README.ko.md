<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv 앱 아이콘" width="112" height="112" />

# Modiv (모디브)

**26종 네이티브 macOS 플래그십 스튜디오 · 상주 데몬 0개 · 삭제 시 잔여 0 Byte**

*연간 $1,228 상당의 전 세계 유료·무료 Mac 유틸리티 36종을 단 하나의 초경량 네이티브 앱으로 통합했습니다.*

**[English](README.md)** &nbsp;|&nbsp; **한국어**

<br />

[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://www.apple.com/macos/)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust_Wasm-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/공식_플래그십-26종_스튜디오-0284C7?style=for-the-badge)](#26종-네이티브-플래그십-스튜디오)
[![Footprint](https://img.shields.io/badge/실측_메모리-46.8_MB-1E293B?style=for-the-badge)](#아키텍처-및-성능-실측)
[![Zero Residue](https://img.shields.io/badge/삭제_잔여물-0_Bytes-0EA5E9?style=for-the-badge)](#zero-residue-0-byte-단일-볼트)
[![Languages](https://img.shields.io/badge/다국어-한국어_%2F_English-334155?style=for-the-badge)](README.md)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento 대시보드" width="100%" />
</picture>

</div>

---

## 왜 Modiv인가?

대부분의 Mac 사용자는 클립보드, 창 정리, 모니터 밝기, 배터리 보호, 마우스 드라이버, PDF 압축, 음성 받아쓰기를 위해 **10~20개의 상주 앱과 백그라운드 데몬**을 설치합니다. 그 결과 메모리는 수 GB씩 낭비되고, 앱을 지워도 `~/Library` 곳곳에 잔여 `.plist`와 캐시가 남습니다.

**Modiv**는 이 문제를 아키텍처 수준에서 해결했습니다.

| 비교 항목 | 기존 개별 유틸리티 20~36종 설치 | **Modiv (모디브)** |
|---|---:|---:|
| **상주 백그라운드 데몬** | 12~20개+ (예: Logi Options+ 단독 829 MB) | **0개** (단일 온디맨드 호스트) |
| **실측 메모리 (`phys_footprint`)** | 1.5 GB ~ 3.0 GB+ | **46.8 MB** |
| **모듈 삭제 시 잔여 파일** | `~/Library/Preferences`, `Caches` 산재 | **0 Bytes** (단일 불투명 볼트 격리) |
| **네트워크 · 프라이버시** | 클라우드 계정 · 텔레메트리 강제 | **100% 오프라인 · 온디바이스** |
| **연간 소프트웨어 구독/구매 비용** | **$1,228 / 년** | **$0** (로컬 네이티브 통합) |
| **커스텀 확장성** | 불가 또는 수동 스크립트 | **내장 AI 스튜디오 + Rust Wasm 샌드박스** |

---

## 내장 스토어: 26종 네이티브 플래그십

필요한 스튜디오만 원클릭으로 설치하고, 쓰지 않는 모듈은 0-Byte로 즉시 깔끔하게 제거할 수 있습니다.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/store-26-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/store-26-light.png" />
  <img src="docs/assets/store-26-dark.png" alt="Modiv 플래그십 26종 스토어" width="100%" />
</picture>
</div>

---

## 핵심 플래그십 하이라이트

<table>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-mxmouse.png" alt="MX 마우스 프로 스튜디오" width="100%" />
      <p align="center"><strong>#13 MX 마우스 프로 (HID++ 2.0)</strong><br />Logi Options+ 없이 MX Master 3/3S 하드웨어 DPI · MagSpeed SmartShift · 5방향 엄지 제스처 1:1 정밀 제어</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-clipboard.png" alt="클립보드 프로 스튜디오" width="100%" />
      <p align="center"><strong>#1 클립보드 프로 (FTS5 · Vision OCR)</strong><br />멀티 UTI 핀보드 · 0.3초 온디바이스 OCR · Pure Paste · 비밀번호 앱 11종 자동 차단</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-stats.png" alt="시스템 모니터 프로 스튜디오" width="100%" />
      <p align="center"><strong>#2 시스템 모니터 프로 (Apple Silicon)</strong><br />P/E 코어 실시간 부하 · 전력(W) · 온도 · 네트워크/SSD · 마이크/웹캠 프라이버시 감시</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-ai.png" alt="AI 스튜디오" width="100%" />
      <p align="center"><strong>내장 AI 스튜디오 (Rust Wasm 샌드박스)</strong><br />자연어 프롬프트 한 줄로 나만의 도구를 생성하고 Ed25519·보안 게이트 검증 후 즉시 설치·배포</p>
    </td>
  </tr>
</table>

---

## 26종 네이티브 플래그십 스튜디오

전 세계 인기 유료·무료 macOS 앱 **36종**의 핵심 기능을 중복 없이 26개 네이티브 스튜디오로 통합했습니다.

### 생산성 · 워크플로우
| # | 플래그십 스튜디오 | 대체 상용 · 오픈소스 앱 | 핵심 macOS 네이티브 기술 | 연간 절감 |
|---:|---|---|---|---:|
| 1 | **클립보드 프로** (`modiv.clipboard`) | Paste, Pure Paste / Maccy | 멀티 UTI 핀보드, SQLite FTS5, Vision OCR, ConcealedType 차단 | $30/년 |
| 5 | **파일 선반 · 노치 허브** (`modiv.shelf`) | Dropover, Yoink, Alcove, Bartender / BoringNotch, Ice | 드래그 흔들기 선반, 노치 미디어 HUD, LAN 공유, 메뉴바 정리 | $48/년 |
| 9 | **윈도우 · 라이브 스위처** (`modiv.window`) | Rectangle Pro / Rectangle, AeroSpace, AltTab, Loop | 무-SIP `AXUIElement`, 라이브 썸네일, 20종 스냅 레이아웃 | $10/년 |
| 14 | **오토 폴더 · 일괄 리네임** (`modiv.autofolder`) | Hazel, A Better Finder Rename / Transnomino | `DispatchSource` FSEvents, 정규식/날짜 리네임, 100% Undo | $70/년 |
| 15 | **텍스트 확장 · 스니펫 프로** (`modiv.expander`) | TextExpander, Typinator / Espanso | `GlobalEventTapHub`, 동적 매크로, Espanso YAML 호환 | $40/년 |
| 16 | **자연어 스마트 계산 노트** (`modiv.soulver`) | Soulver 3, Calca / Numi | 자연어 수식, 변수, 평수/단위 변환, 오프라인 환율, 날짜 | $35/년 |
| 19 | **자동 타임 트래커** (`modiv.timetrack`) | Timing, Rize / ActivityWatch | 로컬 5초 샘플링, 유휴 절단, 24시간 타임라인, 집중 점수 | $108/년 |
| 21 | **스마트 링크 · 브라우저 라우터** (`modiv.linkrouter`) | OpenIn, Choosy / Velja, Finicky | 도메인/정규식 라우팅, 30종 이상 URL 트래커 자동 세탁 | $22/년 |
| 24 | **선택 텍스트 팝업 액션** (`modiv.popactions`) | PopClip / Easydict | `AXUIElement` 선택 팝업 바, 즉시 계산, URL 세탁, TTS | $24/년 |
| 26 | **대화상자 빠른 폴더 점프** (`modiv.dialogjump`) | Default Folder X / Finder Favorites | 열기/저장 대화상자 감지, `⌘1~⌘9` 즐겨찾기, Finder 점프 | $40/년 |

### 하드웨어 · 오디오 · 입력
| # | 플래그십 스튜디오 | 대체 상용 · 오픈소스 앱 | 핵심 macOS 네이티브 기술 | 연간 절감 |
|---:|---|---|---|---:|
| 6 | **디스플레이 DDC 프로** (`modiv.display`) | BetterDisplay Pro / MonitorControl | Apple Silicon `IOAVService` DDC/CI, HiDPI, 가상 화면 | $22/년 |
| 7 | **오디오 믹서 · 에어팟 가드** (`modiv.audio`) | SoundSource, ToothFairy / CoreAudio | macOS 14.2+ 네이티브 `ProcessTap`(커널 확장 0), 10밴드 EQ | $56/년 |
| 8 | **배터리 가드 · 전력 프로** (`modiv.power`) | AlDente Pro, Lungo / Amphetamine | 실시간 Power Flow(W), 충전 세일링, `IOPMAssertion` | $19/년 |
| 11 | **한영 입력 · 마우스 정밀** (`modiv.input`) | BetterMouse / Mos, LinearMouse, Input Source Pro | 앱·URL별 한영 자동 전환, 커서 배지, 관성 스크롤 | $8/년 |
| 13 | **MX 마우스 프로** (`modiv.mxmouse`) | Logi Options+, SteerMouse / logiops | 직접 HID++ 2.0 드라이버, 1:1 DPI/스크롤, MagSpeed, 제스처 | $30/년 |

### 미디어 · 발표 · 협업
| # | 플래그십 스튜디오 | 대체 상용 · 오픈소스 앱 | 핵심 macOS 네이티브 기술 | 연간 절감 |
|---:|---|---|---|---:|
| 4 | **캡처 · Vision OCR · 최적화** (`modiv.capture`) | CleanShot X, TextSniper, Clop / Shottr, ImageOptim | `ScreenCaptureKit`, 주석, 온디바이스 OCR, 자동 압축 | $61/년 |
| 10 | **캘린더 · 미팅 · 집중** (`modiv.meeting`) | Dato, Session Pro, Endel / MeetingBar, Itsycal | 50종 화상회의 링크, 1분 전 알림, 0 MB 프로시저럴 DSP | $108/년 |
| 17 | **집중 디밍 · 발표 · 키캐스터** (`modiv.presenter`) | HazeOver, Presentify, Keystroke Pro / KeyCastr | 멀티 모니터 디밍, 단축키 HUD, 전체화면 판서, 스포트라이트 | $45/년 |
| 18 | **웹캠 미러 · 눈 휴식 · 타건음** (`modiv.wellness`) | Hand Mirror, LookAway, Klack / Time Out | 0ms 소등 `AVCaptureSession`, 20-20-20 오버레이, 스위치 DSP | $26/년 |
| 22 | **PDF 프로 스튜디오** (`modiv.pdfstudio`) | PDF Squeezer, PDF Expert / PDFgear | `PDFKit` 병합/분할/회전, 72~200 DPI 압축, 워터마크, OCR | $90/년 |
| 23 | **미디어 변환 · 클린 아카이브** (`modiv.mediaconv`) | Permute, BetterZip, Supercharge / Keka, OnyX | `ImageIO`/`AVFoundation` MP4/M4A, 클린 ZIP, Zip-Slip 차단 | $56/년 |
| 25 | **온디바이스 음성 · 자막** (`modiv.voicenote`) | MacWhisper, Superwhisper / Whisper.cpp | 오프라인 `SFSpeechRecognizer`, 실시간 받아쓰기, SRT/VTT | $96/년 |

### 시스템 · 보안 · 개발자
| # | 플래그십 스튜디오 | 대체 상용 · 오픈소스 앱 | 핵심 macOS 네이티브 기술 | 연간 절감 |
|---:|---|---|---|---:|
| 2 | **시스템 모니터 프로** (`modiv.stats`) | iStat Menus 7, TG Pro / Stats, macmon, OverSight | Mach 텔레메트리, P/E 코어, 전력/온도, 마이크/웹캠 감시 | $22/년 |
| 3 | **Mac 클리너 · 디스크 맵** (`modiv.cleaner`) | CleanMyMac, DaisyDisk / Mole, Pearcleaner, Latest | 60fps 방사형 Sunburst 맵, 휴지통 Sentinel, 개발 캐시 | $50/년 |
| 12 | **로컬 포트 · Docker · Git 허브** (`modiv.devports`) | PortKiller / Sloth, OrbStack, Homebrew Services | `libproc` 포트 조회, Docker/OrbStack UDS, 본인 UID 종료 | $15/년 |
| 20 | **네트워크 · 보안 감사 가드** (`modiv.netguard`) | Little Snitch, WiFi Explorer / LuLu, KnockKnock | 외부 소켓 감시, `SecStaticCode` 시작 프로그램, CoreWLAN | $96/년 |

> **기본 내장 플랫폼 기능**: 자율 드래그·리사이즈 **Bento 대시보드**, 전역 **커맨드 팔레트(`⌘K`)**, **AI 스튜디오**(자연어 플러그인 생성), Ed25519·SHA-256 검증 **Rust Wasm 샌드박스**.

---

## 아키텍처 및 성능 실측

### Zero-Residue 0-Byte 단일 볼트
Modiv의 모든 플래그십과 커스텀 플러그인은 `~/Library/Preferences`, `~/Library/LaunchAgents`, 시스템 캐시에 직접 쓰지 않고 단일 불투명 볼트 안에 격리됩니다.

```text
~/Library/Application Support/Modiv/Vault/
  ├── vault.sqlite           # 통합 WAL 데이터베이스 (KV, FTS5, 텔레메트리)
  └── plugins/<plugin_id>/   # 모듈 격리 저장소
                             # -> 6단계 삭제 시 잔여 0 Bytes 실측 검증
```

### Apple Silicon 릴리스 빌드 실측 지표
- **물리 메모리 점유 (`phys_footprint`)**: `46.84 MB`
- **상주 메모리 (`RAM_RSS`)**: `81.05 MB`
- **UI 렌더 지연 (`RENDER_LATENCY_MS`)**: `0.200 ms`
- **삭제 후 잔여 바이트 (`PURGE_REMAINING_BYTES`)**: `0 Bytes`
- **시스템 잔여 Plist (`PREFERENCES_PLUGIN_PLISTS`)**: `0개`
- **자동화 테스트 스위트**: `97 / 97 XCTests 통과` (디자인 린트, 볼트 격리, 26종 라이프사이클, Bento UI E2E, Wave 1–4)

---

## 소스에서 빌드 및 검증

### 요구 환경
- macOS 14.0+ (Sonoma / Sequoia / Tahoe)
- Xcode 16+ / Swift 5.10+
- Rust 툴체인 (`rustup target add wasm32-unknown-unknown`)

### 1. 전체 테스트 실행
```bash
swift test
```

### 2. 개발용 앱 번들 (`Modiv-Dev.app`) 빌드 + 26종 스모크 E2E
```bash
bash scripts/build.sh
```

### 3. Developer ID 정식 서명 릴리스 빌드
```bash
bash scripts/build.sh --developer-id "Developer ID Application: 이름 (TEAMID)"
```

### 4. 내장 진단 · 벤치마크 실행
```bash
# 26종 라이프사이클, Bento 리사이즈 E2E, AI 생성 및 0-Byte 삭제 스모크 검증
./Modiv-Dev.app/Contents/MacOS/Modiv --smoke

# 실시간 phys_footprint, RSS, 렌더 지연 및 0-Byte 삭제 실측
./Modiv-Dev.app/Contents/MacOS/Modiv --ram-check
```

---

<div align="center">
  <sub>Swift · SwiftUI · AppKit · CoreGraphics · CoreAudio · Rust WebAssembly로 제작된 macOS 네이티브 플랫폼</sub>
</div>
