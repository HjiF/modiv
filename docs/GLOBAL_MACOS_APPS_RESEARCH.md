# 전 세계 macOS 유료·무료 인기 앱 딥리서치 및 Modiv 26종 플래그십 마스터 카탈로그

- 작성일: 2026-12-27
- 조사 범위: Setapp TOP 유료 앱, Reddit `r/macapps` God-Tier 추천 목록, GitHub `awesome-mac` / `awesome-mac-open-source` 최다 스타 프로젝트 (2025-2026 기준)
- 설계 원칙: 중복 0%, 단순 토이 유틸 0%, 100% 로컬 오프라인 네이티브 프레임워크 기반, 삭제 시 잔여 0-Byte 볼트 격리

---

## 1. 전 세계 인기 유료·무료 macOS 앱 36종 후보 풀

| 번호 | 대표 유료 앱 (연간/라이선스 가치) | 대표 무료·오픈소스 앱 | 핵심 사용자 가치 | Modiv 매핑 상태 |
|---:|---|---|---|---|
| 1 | Paste ($30/yr), Pure Paste | Maccy | 멀티 UTI 클립보드·서식 제거·OCR | 기존 #1 `modiv.clipboard` |
| 2 | iStat Menus 7 ($22), TG Pro | Stats, macmon, OverSight | CPU/GPU/온도/전력/프라이버시 감시 | 기존 #2 `modiv.stats` |
| 3 | CleanMyMac ($40/yr), DaisyDisk ($10) | Mole, Pearcleaner, Latest | 방사형 디스크 맵·캐시·0-Byte 삭제 | 기존 #3 `modiv.cleaner` |
| 4 | CleanShot X ($29/yr), TextSniper ($12), Clop ($20) | Shottr, ImageOptim, Gifski | 화면 캡처·주석·OCR·미디어 압축 | 기존 #4 `modiv.capture` |
| 5 | Dropover ($6), Yoink ($9), Alcove ($15), Bartender ($18) | BoringNotch, Ice, Hidden Bar | 드래그 선반·노치 허브·메뉴바 정리 | 기존 #5 `modiv.shelf` |
| 6 | BetterDisplay Pro ($22) | MonitorControl | 외장 모니터 DDC 밝기·입력·HiDPI | 기존 #6 `modiv.display` |
| 7 | SoundSource ($44), ToothFairy ($12) | CoreAudio ProcessTap | 앱별 볼륨 믹서·10밴드 EQ·에어팟 가드 | 기존 #7 `modiv.audio` |
| 8 | AlDente Pro ($19/yr), Lungo ($5) | AlDente Free, Amphetamine | 80% 충전 상한·전력 흐름·잠자기 방지 | 기존 #8 `modiv.power` |
| 9 | Rectangle Pro ($10), BetterSnapTool | Rectangle, AeroSpace, AltTab, Loop | 창 스냅·실시간 썸네일 스위처·워크스페이스 | 기존 #9 `modiv.window` |
| 10 | Dato ($16), Session Pro ($48/yr), Endel ($44/yr) | MeetingBar, Itsycal | 화상회의 원클릭·포모도로·DSP 사운드 | 기존 #10 `modiv.meeting` |
| 11 | BetterMouse ($8) | Mos, Mac Mouse Fix, LinearMouse, Input Source Pro | 앱별 한영 자동 전환·외장 휠 반전 | 기존 #11 `modiv.input` |
| 12 | PortKiller ($15) | Sloth, OrbStack, Homebrew Services | 로컬 포트·Docker 소켓·Homebrew 관리 | 기존 #12 `modiv.devports` |
| 13 | Logi Options+ (829 MB 상주), SteerMouse ($20) | logiops | MX Master HID++ 2.0 하드웨어 DPI·SmartShift | 기존 #13 `modiv.mxmouse` |
| 14 | **Hazel** ($42) | Watchman, fswatch | 규칙 기반 폴더 감시·자동 분류·정리 | **신규 #14 `modiv.autofolder`** |
| 15 | **A Better Finder Rename** ($28) | Transnomino | 정규식·날짜·시퀀스 대량 파일 리네임 | **신규 #14 `modiv.autofolder` 통합** |
| 16 | **TextExpander** ($40/yr), Typinator ($30) | **Espanso** (11K+ Stars) | 키워드 트리거 텍스트 확장·동적 매크로 | **신규 #15 `modiv.expander`** |
| 17 | **Soulver 3** ($35), Calca | **Numi** (15K+ Stars) | 자연어 계산 노트·변수·단위·환율·날짜 | **신규 #16 `modiv.soulver`** |
| 18 | **HazeOver** ($15) | - | 활성 창 외 비활성 배경 자동 집중 디밍 | **신규 #17 `modiv.presenter`** |
| 19 | **Presentify** ($10), ScreenBrush | - | 화면 위 실시간 판서·화살표·스포트라이트 | **신규 #17 `modiv.presenter` 통합** |
| 20 | **Keystroke Pro** ($20) | **KeyCastr** (6K+ Stars) | 실시간 단축키 HUD 오버레이 (보안 입력 차단) | **신규 #17 `modiv.presenter` 통합** |
| 21 | **Hand Mirror** ($6) | - | 메뉴바 원클릭 즉석 웹캠 거울 프리뷰 | **신규 #18 `modiv.wellness`** |
| 22 | **LookAway** ($15) | Time Out | 20-20-20 눈 휴식 가드·유휴 자동 일시정지 | **신규 #18 `modiv.wellness` 통합** |
| 23 | **Klack** ($5) | - | 기계식 키보드 스위치 타건음 실시간 DSP | **신규 #18 `modiv.wellness` 통합** |
| 24 | **Timing** ($108/yr), Rize ($120/yr) | **ActivityWatch** (13K+ Stars) | 로컬 자동 활동 시간 추적·집중 점수 분석 | **신규 #19 `modiv.timetrack`** |
| 25 | **Little Snitch** ($59), TripMode ($17) | **LuLu** (10K+ Stars) | 프로세스별 외부 네트워크 소켓 실시간 감시 | **신규 #20 `modiv.netguard`** |
| 26 | - | **KnockKnock**, **BlockBlock** | LaunchAgent/Daemon 퍼시스턴스 서명 감사 | **신규 #20 `modiv.netguard` 통합** |
| 27 | **WiFi Explorer** ($20) | CoreWLAN 진단 | Wi-Fi RSSI·Noise·SNR·채널·보안 등급 진단 | **신규 #20 `modiv.netguard` 통합** |
| 28 | **OpenIn** ($12), **Choosy** ($10) | **Velja**, **Finicky** (6K+ Stars) | 도메인별 브라우저 라우팅·30종 트래커 세탁 | **신규 #21 `modiv.linkrouter`** |
| 29 | **PDF Squeezer** ($10), **PDF Expert** ($80/yr) | **PDFgear** | PDF 병합·분할·회전·압축·워터마크·암호화·OCR | **신규 #22 `modiv.pdfstudio`** |
| 30 | **Permute** ($15) | HandBrake | 이미지/오디오/비디오 로컬 고속 포맷 변환 | **신규 #23 `modiv.mediaconv`** |
| 31 | **BetterZip** ($25) | **Keka** (5K+ Stars) | `.DS_Store` 제외 클린 아카이브·미리보기·안전 해제 | **신규 #23 `modiv.mediaconv` 통합** |
| 32 | **Supercharge** ($16), TinkerTool | **OnyX** | macOS 숨김 고급 설정 트윅 및 원클릭 원복 | **신규 #23 `modiv.mediaconv` 통합** |
| 33 | Raycast Pro ($96/yr), Alfred Powerpack | Raycast Core | 전역 커맨드 팔레트·빠른 실행 | Modiv 내장 `CommandPalette` (Cmd+K) |
| 34 | **Default Folder X** ($40) | Finder Favorites | 열기/저장 대화상자 자동 감지·⌘1~⌘9 빠른 폴더 점프 | **신규 #26 `modiv.dialogjump` 구현 완료** |
| 35 | **MacWhisper** ($30), **Superwhisper** ($96/yr) | **Whisper.cpp** | 100% 온디바이스 Apple Speech 받아쓰기·SRT/VTT 자막 | **신규 #25 `modiv.voicenote` 구현 완료** |
| 36 | **PopClip** ($24) | **Easydict** | 텍스트 드래그 선택 팝업 액션 바·즉시 계산·URL 세탁·TTS | **신규 #24 `modiv.popactions` 구현 완료** |

---

## 2. 신규 13종 플래그십(#14-#26) 아키텍처 및 네이티브 프레임워크 매트릭스

| 번호 | 모듈 ID | 한국어 이름 | 카테고리 | 핵심 macOS 네이티브 기술 | 연간 절감 가치 |
|---:|---|---|---|---|---:|
| #14 | `modiv.autofolder` | 오토 폴더 · 일괄 리네임 | 생산성 | `DispatchSource` FSEvents, `FileManager`, `URLResourceValues.tagNames`, Undo 롤백 | $70 |
| #15 | `modiv.expander` | 텍스트 확장 · 스니펫 프로 | 생산성 | `GlobalEventTapHub`, `IsSecureEventInputEnabled`, 동적 매크로, Espanso YAML | $40 |
| #16 | `modiv.soulver` | 자연어 스마트 계산 노트 | 생산성 | 재귀 하강 자연어·변수·단위·한국 평수·통화·날짜 평가기 | $35 |
| #17 | `modiv.presenter` | 집중 디밍 · 발표 · 키캐스터 | 미디어 | 멀티 디스플레이 `NSPanel` 딤 레이어, `CGKeyCode` 단축키 HUD, 판서 캔버스 | $45 |
| #18 | `modiv.wellness` | 웹캠 미러 · 눈 휴식 · 타건음 | 협업 | `AVCaptureSession` 즉시 소등 미러, 20-20-20 상태머신, `AVAudioEngine` PCM DSP | $26 |
| #19 | `modiv.timetrack` | 자동 타임 트래커 · 집중 분석 | 생산성 | `NSWorkspace` 전면 앱 추적, `CGEventSource` 유휴 감지, 집중 점수·CSV/MD | $108 |
| #20 | `modiv.netguard` | 네트워크 · 보안 감사 가드 | 보안 | 소켓 감시, `SecStaticCode` 퍼시스턴스 서명 감사, `CoreWLAN` Wi-Fi SNR 진단 | $96 |
| #21 | `modiv.linkrouter` | 스마트 링크 · 브라우저 라우터 | 생산성 | `NSWorkspace` 브라우저 탐지, 도메인/정규식 라우팅, 30+ 트래커 세탁 | $22 |
| #22 | `modiv.pdfstudio` | PDF 프로 · 병합·압축·변환 | 미디어 | `PDFKit`, `CoreGraphics` DPI 압축, AES 암호화, 워터마크, `Vision` OCR | $90 |
| #23 | `modiv.mediaconv` | 미디어 변환 · 클린 아카이브 | 미디어 | `ImageIO`/`AVFoundation` MP4·M4A 변환, Clean ZIP·Zip-Slip 차단, Mac 트윅 원복 | $56 |
| #24 | `modiv.popactions` | 선택 텍스트 팝업 액션 | 생산성 | `AXUIElement` 선택 텍스트, `GlobalEventTapHub` 플로팅 액션 바, `AVSpeechSynthesizer` | $24 |
| #25 | `modiv.voicenote` | 온디바이스 음성 · 자막 | 미디어 | `SFSpeechRecognizer` 온디바이스 전사, `AVAudioEngine` 받아쓰기, SRT/VTT/MD 내보내기 | $96 |
| #26 | `modiv.dialogjump` | 대화상자 빠른 폴더 점프 | 생산성 | `AXUIElement` 열기/저장 대화상자 감지, 즐겨찾기 ⌘1~⌘9, 열린 Finder 창 점프 | $40 |

- 기존 13종 연간 절감 가치: **$480/년**
- 신규 13종 연간 절감 가치: **$748/년**
- **Modiv 26종 통합 연간 절감 가치: $1,228/년** (전 세계 인기 앱 36종 100% 커버 · 보류 0건 · 상주 데몬 0개 · 삭제 시 잔여 0 Byte)
