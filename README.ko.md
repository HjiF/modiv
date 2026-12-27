<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv 앱 아이콘" width="112" height="112" />

# Modiv (모디브)

**100% 무료 오픈소스 macOS 네이티브 플랫폼 · 26종 플래그십 스튜디오 · 삭제 잔여 0 Byte**

*연간 $1,228 상당의 전 세계 유료·무료 Mac 유틸리티 36종을 단 하나의 초경량 Swift + Rust 네이티브 앱으로 통합했습니다.*

**[English](README.md)** &nbsp;|&nbsp; **한국어** &nbsp;|&nbsp; **[日本語](README.ja.md)** &nbsp;|&nbsp; **[简体中文](README.zh-CN.md)**

<br />

[![GitHub Stars](https://img.shields.io/github/stars/ezBuilder/modiv?style=for-the-badge&color=F59E0B&label=GitHub%20Star)](https://github.com/ezBuilder/modiv/stargazers)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-0EA5E9?style=for-the-badge)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://github.com/ezBuilder/modiv/releases)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/공식_큐레이션_스토어-26종_스튜디오-0284C7?style=for-the-badge)](#26종-네이티브-플래그십-스튜디오)
[![Languages](https://img.shields.io/badge/다국어-8개국어_지원-334155?style=for-the-badge)](#다국어-지원-8개국어)
[![Zero Residue](https://img.shields.io/badge/삭제_잔여물-0_Bytes-1E293B?style=for-the-badge)](#zero-residue-0-byte-단일-볼트-및-코어-엔진-분리)
[![Sponsors](https://img.shields.io/badge/후원-GitHub_Sponsors-DB2777?style=for-the-badge)](https://github.com/sponsors/ezBuilder)

<br />

[최신 릴리스 다운로드](https://github.com/ezBuilder/modiv/releases) &nbsp;&middot;&nbsp;
[GitHub Star 누르기](https://github.com/ezBuilder/modiv) &nbsp;&middot;&nbsp;
[스토어 신규 모듈 신청](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) &nbsp;&middot;&nbsp;
[모듈 버그 신고](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml) &nbsp;&middot;&nbsp;
[기능 추가 요청](https://github.com/ezBuilder/modiv/issues/new?template=feature-request.yml)

<br />

> **Modiv가 유료 Mac 앱을 하나라도 대체했거나 RAM을 아껴주었다면 우측 상단 `Star`를 한 번 눌러주세요 — 1초면 Modiv를 계속 100% 무료로 유지하고 더 많은 Mac 사용자에게 알리는 데 큰 힘이 됩니다.**

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento 대시보드" width="100%" />
</picture>

</div>

---

## 왜 Modiv인가?

대부분의 Mac 사용자는 클립보드, 창 스냅, 외장 모니터 DDC 밝기, MX Master 마우스 설정, 배터리 보호, 디스크 정리, 오디오 믹서를 위해 **10~20개의 상주 앱과 백그라운드 데몬**을 설치합니다. 그 결과 메모리는 수 GB씩 낭비되고, 앱을 지워도 `~/Library` 곳곳에 잔여 `.plist`와 캐시가 남습니다.

**Modiv**는 이 모든 기능을 누구나 소스를 검증할 수 있는 **100% 무료 GPL-3.0 오픈소스 단일 네이티브 앱**으로 통합했습니다.

| 비교 항목 | 기존 개별 유틸리티 20~36종 설치 | **Modiv (모디브)** |
|---|---:|---:|
| **상주 백그라운드 데몬** | 12~20개+ (예: Logi Options+ 단독 829 MB) | **선택형 단일 코어 엔진 1개** (창 닫아도 무중단) |
| **실측 메모리 (`phys_footprint`)** | 1.5 GB ~ 3.0 GB+ | **약 47 MB** |
| **모듈 삭제 시 잔여 파일** | `~/Library/Preferences`, `Caches` 산재 | **0 Bytes** (단일 불투명 볼트 격리) |
| **네트워크 · 프라이버시** | 클라우드 계정 · 텔레메트리 강제 | **100% 로컬 · 투명한 오픈소스** |
| **연간 소프트웨어 비용** | **$1,228 / 년** | **$0 영구 무료 (GPL-3.0 라이선스)** |
| **스토어 품질 관리** | 파편화된 설치 · 들쭉날쭉한 UI | **공식 검수 큐레이션 스토어 + 원클릭 추천 팩** |

---

## 공식 큐레이션 스토어 · 공지 · 자동 업데이트

필요한 스튜디오만 원클릭으로 설치하거나 **Mac 필수 스타터 팩 · 개발자 프로 팩 · 하드웨어 데스크셋업 팩 · 크리에이터 집중 팩**을 한 번에 설치할 수 있습니다. 쓰지 않는 모듈은 0-Byte로 즉시 깔끔하게 제거됩니다.

- **원클릭 자동 업데이트**: GitHub Releases 최신 버전 자동 감지, SHA-256 무결성 검증, 앱 내 바로 다운로드.
- **앱 내 공지사항 센터**: 출시 소식·업데이트 안내·신규 모듈 추가 소식을 앱 타이틀바에서 즉시 확인.
- **원클릭 버그 신고 · 신규 모듈 신청**: 모든 모듈 헤더와 스토어에서 버튼 한 번으로 macOS·칩셋·모듈 버전이 자동 입력된 접수 창을 열어 버그 신고·기능 제안·신규 모듈을 신청할 수 있습니다.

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
      <p align="center"><strong>#13 MX 마우스 프로 (HID++ 2.0)</strong><br />Logi Options+ 없이 MX Master 3/3S 하드웨어 DPI · MagSpeed SmartShift · 저속 10x 스크롤 부스트 · 5방향 엄지 제스처 1:1 정밀 제어</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-clipboard.png" alt="클립보드 프로 스튜디오" width="100%" />
      <p align="center"><strong>#1 클립보드 프로 (FTS5 · Vision OCR)</strong><br />멀티 UTI 핀보드 · 0.3초 온디바이스 OCR · Pure Paste · 비밀번호 앱 11종 자동 차단</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-stats.png" alt="시스템 모니터 프로 스튜디오" width="100%" />
      <p align="center"><strong>#2 시스템 모니터 프로 (Apple Silicon)</strong><br />P/E 코어 실시간 부하 · IOReport 전력(W) · 온도 · 네트워크/SSD · 마이크/웹캠 프라이버시 감시</p>
    </td>
    <td width="50%">
      <img src="docs/assets/hero-home-light.png" alt="Bento 대시보드 및 디스플레이 DDC Pro" width="100%" />
      <p align="center"><strong>Bento 대시보드 · 디스플레이 DDC Pro</strong><br />1px 정밀 정렬 자율 대시보드, Apple Silicon IOAVService 1:1 실측 DDC 동기화, RGB·ColorSync ICC·HDR·회전·미러링·공장 초기화</p>
    </td>
  </tr>
</table>

---

## 26종 네이티브 플래그십 스튜디오

### 생산성 · 워크플로우
| # | 플래그십 스튜디오 | 대체 상용 · 오픈소스 앱 | 핵심 macOS 네이티브 기술 | 연간 절감 |
|---:|---|---|---|---:|
| 1 | **클립보드 프로** (`modiv.clipboard`) | Paste, Pure Paste / Maccy | 멀티 UTI 핀보드, SQLite FTS5, Vision OCR, ConcealedType 차단 | $30/년 |
| 5 | **파일 선반 · 노치 허브** (`modiv.shelf`) | Dropover, Yoink, Alcove, Bartender / BoringNotch, Ice | 드래그 흔들기 선반, 노치 미디어 HUD, LAN 공유, 메뉴바 정리 | $48/년 |
| 9 | **윈도우 · 라이브 스위처** (`modiv.window`) | Rectangle Pro / Rectangle, AeroSpace, AltTab, Loop | 가장자리 드래그 글래스 스냅, 17종 단축키, 무-SIP `AXUIElement` | $10/년 |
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
| 6 | **디스플레이 DDC 프로** (`modiv.display`) | BetterDisplay Pro / MonitorControl | `IOAVService` 1:1 버스 매칭, 실측 VCP 동기화, RGB/HDR/ICC, 회전, 공장 초기화 | $22/년 |
| 7 | **오디오 믹서 · 에어팟 가드** (`modiv.audio`) | SoundSource, ToothFairy / CoreAudio | macOS 14.2+ 네이티브 `ProcessTap`(커널 확장 0), 10밴드 EQ, BT 마이크 가드 | $56/년 |
| 8 | **배터리 가드 · 전력 프로** (`modiv.power`) | AlDente Pro, Lungo / Amphetamine | 실시간 Power Flow(W), 충전 세일링, 영속 `IOPMAssertion` 잠자기 방지 | $19/년 |
| 11 | **한영 입력 · 마우스 정밀** (`modiv.input`) | BetterMouse / Mos, LinearMouse, Input Source Pro | 앱·URL별 한영 자동 전환, 커서 배지, 관성 스크롤 | $8/년 |
| 13 | **MX 마우스 프로** (`modiv.mxmouse`) | Logi Options+, SteerMouse / logiops | 직접 HID++ 2.0 드라이버, 1:1 DPI/스크롤, MagSpeed, 저속 부스트, 제스처 | $30/년 |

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
| 3 | **Mac 클리너 · 디스크 맵** (`modiv.cleaner`) | CleanMyMac, DaisyDisk / Mole, Pearcleaner, Latest | 60fps 방사형 Sunburst 맵, 백그라운드 에이전트 완전 정리, 휴지통 Sentinel | $50/년 |
| 12 | **로컬 포트 · Docker · Git 허브** (`modiv.devports`) | PortKiller / Sloth, OrbStack, Homebrew Services | `libproc` 포트 조회, Docker/OrbStack UDS, 본인 UID 종료 | $15/년 |
| 20 | **네트워크 · 보안 감사 가드** (`modiv.netguard`) | Little Snitch, WiFi Explorer / LuLu, KnockKnock | 외부 소켓 감시, `SecStaticCode` 시작 프로그램, CoreWLAN | $96/년 |

---

## Zero-Residue 0-Byte 단일 볼트 및 코어 엔진 분리

- **0-Byte 단일 볼트**: 모든 모듈 상태는 단일 볼트 안에 격리되며, 삭제 시 잔여 0 Bytes를 검증합니다.
- **코어 엔진 분리 (`Modiv --core-daemon`)**: 설정에서 원클릭으로 활성화하면 메인 UI 창을 닫아도 창 스냅·MX 마우스·잠자기 방지·클립보드 엔진이 백그라운드에서 무중단 동작합니다.

```text
~/Library/Application Support/Modiv/Vault/
  ├── vault.sqlite           # 통합 WAL 데이터베이스 (KV, FTS5, 텔레메트리)
  └── plugins/<plugin_id>/   # 모듈 격리 저장소 (삭제 시 잔여 0 Bytes)
```

---

## 소스에서 빌드 및 검증

```bash
# 1. 단위 · 린트 테스트
swift test

# 2. 개발 빌드 + 26종 플래그십 & 벤토 1px E2E 스모크 검증
bash scripts/build.sh

# 3. Developer ID 서명 릴리스 빌드
bash scripts/build.sh --developer-id "Developer ID Application: 이름 (TEAMID)"
```

---

## 다국어 지원 (8개국어)

macOS 시스템 언어를 자동 감지하며, 타이틀바 또는 설정에서 **8개국어**로 즉시 전환할 수 있습니다:
**한국어** · **English** · **日本語** · **简体中文** · **繁體中文** · **Español** · **Deutsch** · **Français**.

---

## 커뮤니티 · Star 응원 · 신규 모듈 신청

- **GitHub Star로 응원하기**: 우측 상단 **Star** 클릭 한 번이 무료 오픈소스 개발을 지속하는 가장 큰 힘입니다.
- **Mac 사용자에게 공유하기**: [Threads 공유](https://www.threads.net/intent/post?text=%EC%97%B0%EA%B0%84%20%241%2C228%20%EC%83%81%EB%8B%B9%20Mac%20%EC%9C%A0%EB%A3%8C%20%EC%95%B1%2036%EC%A2%85%EC%9D%84%2047MB%20%EB%AC%B4%EB%A3%8C%20%EC%98%A4%ED%94%88%EC%86%8C%EC%8A%A4%20Swift%2BRust%20%EC%95%B1%20%ED%95%98%EB%82%98%EB%A1%9C%20%ED%86%B5%ED%95%A9%ED%95%9C%20Modiv%20https%3A%2F%2Fgithub.com%2FezBuilder%2Fmodiv) &nbsp;&middot;&nbsp; [X 공유](https://twitter.com/intent/tweet?text=Modiv%20-%20%EC%97%B0%EA%B0%84%20%241%2C228%20%EC%83%81%EB%8B%B9%20Mac%20%EC%9C%A0%ED%8B%B8%EB%A6%AC%ED%8B%B0%2036%EC%A2%85%EC%9D%84%20%ED%95%98%EB%82%98%EB%A1%9C%20%ED%86%B5%ED%95%A9%ED%95%9C%20100%25%20%EB%AC%B4%EB%A3%8C%20%EC%98%A4%ED%94%88%EC%86%8C%EC%8A%A4%20macOS%20%ED%94%8C%EB%9E%AB%ED%8F%BC&url=https%3A%2F%2Fgithub.com%2FezBuilder%2Fmodiv)
- **스토어 신규 모듈 신청**: [신규 모듈 신청 폼](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) (투표가 많은 모듈부터 네이티브로 개발해 공식 스토어에 추가합니다)
- **모듈 버그 신고**: [버그 신고 폼](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml)
- **기여 가이드**: [CONTRIBUTING.md](CONTRIBUTING.md)
- **개발 후원**: [GitHub Sponsors](https://github.com/sponsors/ezBuilder)
- **보안 · 직접 문의**: `builder.ez+modiv@gmail.com`

---

## Star History

<div align="center">
<a href="https://star-history.com/#ezBuilder/modiv&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" width="100%" />
 </picture>
</a>
</div>

---

<div align="center">
  <sub>GPL-3.0 License &middot; Swift · SwiftUI · AppKit · CoreGraphics · IOKit · CoreAudio · Rust로 제작된 무료 오픈소스 macOS 플랫폼</sub>
</div>
