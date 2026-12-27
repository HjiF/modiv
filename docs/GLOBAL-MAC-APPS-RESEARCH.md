# 글로벌 macOS 유틸리티 딥리서치 및 Modiv 플래그십 12종 선정 보고서

- **작성일**: 2026-12-26
- **작성자**: Modiv 글로벌 리서치 워커 (`@researcher`)
- **목적**: 전 세계 macOS 사용자들이 실제로 매일 사용하고 기꺼이 유료 결제하거나 GitHub에서 열광적으로 채택하는 최상위 유틸리티를 실측·교차 검증하여, 기존 Modiv의 60종 얇은 JS 토이 카탈로그를 폐기하고 상용 앱과 오픈소스 인기 앱 양쪽을 모두 압도하는 **핵심 플래그십 12종**과 **48종 과감한 제거 목록**을 확정한다.
- **표기 원칙**: 근거(실측 데이터·공식 가격·공개 소스), 추론(통합 전략·차별화 판단), 미확인/주의(비공개 API·macOS 버전별 제약)를 구분해 표기한다.

---

## 1. 핵심 결론 요약 (Executive Summary)

1. **시장 실증 결론**: 전 세계 7대 채널(Setapp 인기 순위, Reddit `r/macapps` 티어 리스트, Hacker News Must-Have Mac Apps, GitHub `awesome-mac`·`open-source-mac-os-apps` 실측 스타 수, Product Hunt Golden Kitty, MacStories/9to5Mac 추천, 한국 클리앙 맥당·맥쓰사 필수 앱)의 교차 빈도를 분석한 결과, 맥 사용자가 실제로 지갑을 열거나 OS 설치 직후 최우선으로 까는 유틸리티는 **정확히 12개 핵심 도메인**에 수렴한다.
2. **경제적·시스템적 가치 (TCO 및 오버헤드 절감)**:
   - **금전 절감 (근거: 2025~2026 공식 스토어·웹 공개 가격 기준)**: 12개 도메인의 대표 유료 상용 앱을 개별 구매할 경우 1년차 **약 $414~$442 (한화 약 58만~62만원)**(구독형 연 ~$193 + 일회성 ~$221~$249), Setapp($119.88/년)과 미포함 필수 유료 앱을 병행해도 1년차 **약 $258 (한화 약 36만원)** 이상이 소요된다.
   - **시스템 오버헤드 절감 (근거: `docs/PRD.md` 실측 기반 + 오픈소스 조합 분석)**: 유료·무료 단일 목적 앱 15~20개를 따로 설치하면 상주 RAM **800 MB~1.8 GB**, 메뉴바 점유 폭 **600 pt+**(14인치 MacBook Pro 노치 우측 가용폭 ~322 pt 초과로 아이콘 증발), 다중 `CGEventTap` 입력 지연·충돌, TCC 권한 15회 개별 승인, 삭제 후 `~/Library` 잔여 쓰레기 누적 문제가 필연적으로 발생한다.
3. **기존 Modiv 60종 감사 결론**: 현재 코드베이스의 공식 16종 + 스타터 4종 + 확장 카탈로그 40종 중, **48종은 웹 도구 1페이지 수준의 얇은 JS 문자열 변환기·계산기·치트시트 또는 50줄짜리 정적 폼**에 불과하다. 기존 16종 공식 모듈조차 44~198줄 JS `render()`가 카드·버튼·목록 몇 개를 띄우는 수준이어서 상용 앱 대비 시각화·저수준 하드웨어 제어·실시간 상호작용이 절대적으로 부족하다.
4. **최종 전략**: 공식 카탈로그를 **60종 → 네이티브 플래그십 스튜디오 12종**으로 대폭 압축·전면 재설계하고, 나머지 **48종 토이 모듈은 공식 카탈로그에서 완전 제거**한다(필요 시 사용자가 AI 스튜디오에서 WASI/스크립트 커스텀 모듈로 직접 생성).

---

## 2. 글로벌 7대 소스 교차 검증 및 GitHub 실측 데이터

### 2.1 채널별 최다 언급·결제 상위 앱 합의

| 조사 채널 | 최상위 합의 유료 상용 앱 | 최상위 합의 무료·오픈소스 앱 | 핵심 사용자 지불·설치 동기 |
|---|---|---|---|
| **Setapp 인기 순위** | CleanMyMac, iStat Menus, Bartender, Paste, CleanShot X, BetterTouchTool, Session, Dato, Yoink, TextSniper | — (구독 번들 연 $119.88+) | 개별 구독 피로 해소, macOS 기본 기능의 구조적 결핍 보완 |
| **Reddit `r/macapps`** | CleanShot X(S-Tier), SoundSource, BetterDisplay Pro, Dropover, AlDente Pro, Clop, Alcove, Rectangle Pro | Shottr, Ice, AltTab, Loop, Pearcleaner, Maccy, AeroSpace, BoringNotch | "한 번 쓰면 기본 macOS로 못 돌아가는" 일일 마찰 제거 |
| **Hacker News** | Raycast Pro, CleanShot X, Magnet, BetterTouchTool, Little Snitch | Rectangle, AltTab, Maccy, Stats, AlDente, AppCleaner, Shottr, AeroSpace, Homebrew | 키보드 중심 워크플로, 경량·무구독·개발자 생산성 |
| **GitHub 오픈소스 (실측)** | BetterDisplay(오픈 코어+Pro), AlDente(오픈 코어+Pro), Clop(GPL+Pro) | Mole(79.1k), IINA(47.7k), Stats(44.2k), MonitorControl(35.1k), Rectangle(30.6k), Ice(30.3k), AeroSpace(24.2k), Karabiner(23.3k), Maccy(22.8k), Mos(22.2k) | 구독제 반감(Bartender 인수 논란 이후 Ice 급부상 등), 투명성·경량성 |
| **Product Hunt Golden Kitty** | Raycast, Screen Studio, Cursor, CleanShot X, Alcove | Loop, BoringNotch, OrbStack(개인 무료) | 네이티브 감성 UX, 노치·애니메이션·시각 완성도 |
| **MacStories / 9to5Mac** | Raycast, CleanShot X, Paste, Dropover, Dato, BetterDisplay | Rectangle, Maccy, Stats, AlDente, AppCleaner, Keka, Shottr | macOS 최신 기능(기본 타일링 등)을 능가하는 정교한 프로 기능 |
| **한국 맥 커뮤니티 (클리앙 맥당·맥쓰사)** | BetterTouchTool, CleanMyMac, Bartender, AlDente Pro, BetterDisplay Pro, Magnet | LinearMouse, Mos, Karabiner-Elements, Input Source Pro, MonitorControl, Maccy, AltTab, AppCleaner/Pearcleaner | **한영 전환 딜레이/오타 해결**, **외장 마우스 스크롤 방향·끊김 해결**, **배터리 80% 클램쉘 보호**, **외장 모니터 HiDPI·밝기** |

### 2.2 GitHub 인기·트렌딩 macOS 오픈소스 실측 스타 수 (2026-12-26 GitHub API 실측)

| 저장소 | 실측 Stars | 라이선스 | 최근 업데이트 | 핵심 킬러 가치 | Modiv 통합 대상 |
|---|---:|---|---|---|---|
| `localsend/localsend` | 106,393 | Apache-2.0 | 2026-12-25 | 크로스플랫폼 LAN 파일 전송 | 참고(플래그십 #5 LAN 공유 일부, 크로스 OS는 별도) |
| `tw93/Mole` | 79,092 | GPL-3.0 | 2026-12-26 | 초고속 딥 클린·언인스톨러·디스크 분석·최적화 | **플래그십 #3 (Mac 클리너·디스크 맵)** |
| `iina/iina` | 47,695 | GPL-3.0 | 2026-12-26 | 네이티브 모던 동영상 플레이어 | 비범위(독립 미디어 앱) |
| `exelban/stats` | 44,244 | MIT | 2026-12-24 | 메뉴바 실시간 CPU/GPU/RAM/디스크/네트워크/센서 그래프 | **플래그십 #2 (시스템 모니터·리소스 프로)** |
| `waydabber/BetterDisplay` | 35,113 | Custom/Pro | 2026-12-22 | HiDPI 스케일링·XDR 초고휘도·가상화면·DDC·PiP·EDID | **플래그십 #6 (디스플레이 프로)** |
| `MonitorControl/MonitorControl` | 35,100 | MIT | 2026-12-20 | 외장 모니터 키보드 밝기·볼륨 DDC 제어 + 네이티브 OSD | **플래그십 #6 (디스플레이 프로)** |
| `DevToys-app/DevToys` | 32,436 | MIT | 2026-09-29 | 오프라인 텍스트·포맷 개발자 변환 상자 | 제거된 토이 40종과 중복(공식 제외, AI 스튜디오 위임) |
| `rxhanson/Rectangle` | 30,568 | Custom | 2026-12-22 | 단축키·스냅 존 기반 초고속 창 분할 | **플래그십 #9 (윈도우·창 스위처)** |
| `jordanbaird/Ice` | 30,288 | GPL-3.0 | 2026-10-06 | Bartender 대체 오픈소스 메뉴바 아이콘 정리·숨김 | **플래그십 #5 (노치 허브·파일 선반 + 메뉴바)** |
| `asmvik/yabai` | 29,928 | MIT | 2026-12-03 | BSP 타일링 윈도우 매니저 (고급 기능 SIP 해제 필요) | 참고(무-SIP 패턴만 #9에 반영) |
| `nikitabobko/AeroSpace` | 24,209 | MIT | 2026-12-24 | 무-SIP i3 타일링·애니메이션 없는 즉시 가상 워크스페이스 | **플래그십 #9 (윈도우·창 스위처)** |
| `pqrs-org/Karabiner-Elements` | 23,296 | Unlicense | 2026-12-25 | 저수준 키보드 리매핑·한영키 지연 제거 | **플래그십 #11 (한영 입력기·마우스)** 핵심 UX 반영 |
| `p0deje/Maccy` | 22,792 | MIT | 2026-12-06 | 초경량 키보드 퍼스트 클립보드 히스토리·즉시 붙여넣기 | **플래그십 #1 (클립보드 프로)** |
| `Caldis/Mos` | 22,228 | Custom | 2026-12-24 | 외장 마우스 부드러운 관성 스크롤 & 방향 독립 분리 | **플래그십 #11 (한영 입력기·마우스)** |
| `lwouis/alt-tab-macos` | 16,692 | GPL-3.0 | 2026-12-15 | Windows식 창 단위 실시간 썸네일 스위처 | **플래그십 #9 (윈도우·창 스위처)** |
| `consolelabs/hidden` | 15,975 | MIT | 2026-12-25 | 초경량 메뉴바 아이콘 숨김 | **플래그십 #5 (노치 허브·메뉴바)** |
| `alienator88/Pearcleaner` | 15,357 | Fair-code | 2026-06-22 | 휴지통 Sentinel 감시·완전 삭제·고아 파일·Lipo·Brew 정리 | **플래그십 #3 (Mac 클리너·디스크 맵)** |
| `objective-see/LuLu` | 13,954 | GPL-3.0 | 2026-12-04 | 아웃바운드 네트워크 연결 감시·프로세스별 소켓 가시화 | **플래그십 #2·#12** 경량 아웃바운드 감시 반영 |
| `FelixKratz/SketchyBar` | 12,708 | GPL-3.0 | 2026-12-15 | 커스텀 모듈형 상태바 | Modiv 호스트 메뉴바 필(Pill) 영감 |
| `mrkai77/Loop` | 12,161 | GPL-3.0 | 2026-12-26 | 커서 추종 래디얼 원형 메뉴·실시간 프리뷰·가장자리 숨김 | **플래그십 #9 (윈도우·창 스위처)** |
| `TheBoredTeam/boring.notch` | 11,668 | GPL-3.0 | 2026-12-26 | 노치 Dynamic Island(미디어·파일 선반·HUD·캘린더) | **플래그십 #5 (노치 허브·파일 선반)** |
| `noah-nuebling/mac-mouse-fix` | 11,393 | Custom | 2026-12-26 | 일반 마우스 버튼·스크롤 제스처(Mission Control/Spaces) | **플래그십 #11 (한영 입력기·마우스)** |
| `ImageOptim/ImageOptim` | 10,070 | GPL-2.0 | 2026-07-13 | 무손실 이미지 압축·메타데이터 제거 | **플래그십 #4 (캡처·OCR·최적화)** |
| `orbstack/orbstack` | 9,712 | MIT(이슈/CLI) | 2025-08-15 | 초경량 Docker 컨테이너·Linux 머신 런타임 | **플래그십 #12 (개발자 로컬 허브)** 연동 |
| `AppHouseKitchen/AlDente` | 9,270 | Custom | 2026-12-01 | MacBook 최대 충전량 제한(80%)·배터리 수명 보호 | **플래그십 #8 (배터리 보호·전력)** |
| `sveinbjornt/Sloth` | 9,019 | BSD-3 | 2026-12-18 | 실행 프로세스별 열린 파일·TCP/UDP 소켓·파이프 GUI | **플래그십 #12 (개발자 로컬 허브)** |
| `sindresorhus/Gifski` | 8,641 | MIT | 2026-09-11 | 고화질 MP4/MOV → GIF 변환 | **플래그십 #4 (캡처·OCR·최적화)** |
| `linearmouse/linearmouse` | 7,385 | MIT | 2026-12-23 | 마우스/트랙패드 독립 스크롤·포인터 가속 비활성화·버튼 매핑 | **플래그십 #11 (한영 입력기·마우스)** |
| `actuallymentor/battery` | 7,218 | MIT | 2026-11-13 | Apple Silicon 전용 SMC 80% 충전 제한 CLI/GUI | **플래그십 #8 (배터리 보호·전력)** |
| `leits/MeetingBar` | 5,434 | Apache-2.0 | 2026-12-02 | 메뉴바 다음 회의 카운트다운 + 50종 화상회의 원클릭 참가 | **플래그십 #10 (캘린더·미팅바·집중)** |
| `mangerlahn/Latest` | 4,888 | GPL-3.0 | 2026-07-18 | MAS + Sparkle 피드 설치 앱 최신 업데이트 일괄 확인 | **플래그십 #3 (Mac 클리너·앱 관리)** 통합 |
| `sfsam/Itsycal` | 4,075 | MIT | 2026-12-25 | 초경량 메뉴바 미니 월간 캘린더·일정 미리보기 | **플래그십 #10 (캘린더·미팅바·집중)** |
| `runjuu/InputSourcePro` | 3,842 | GPL-3.0 | 2026-12-24 | 앱별·웹사이트 URL별 자동 입력기 전환 + 커서 인디케이터 | **플래그십 #11 (한영 입력기·마우스)** |
| `vladkens/macmon` | 2,282 | MIT | 2026-12-25 | 무-sudo Apple Silicon CPU/GPU/ANE 소비전력(W)·온도 모니터 | **플래그십 #2 (시스템 모니터·리소스 프로)** |
| `FuzzyIdeas/Clop` | 1,926 | GPL-3.0 | 2026-12-22 | 클립보드·감시 폴더 이미지/PDF/영상 자동 백그라운드 최적화 | **플래그십 #4 (캡처·OCR·최적화)** |
| `vashpan/xcode-dev-cleaner` | 1,629 | GPL-3.0 | 2026-12-25 | Xcode DerivedData·시뮬레이터·아카이브 수십 GB 안전 정리 | **플래그십 #3 (Mac 클리너·디스크 맵)** |
| `objective-see/OverSight` | 708 | GPL-3.0 | 2024-09-24 | 마이크·웹캠 활성화 프로세스 실시간 프라이버시 경보 | **플래그십 #2·#7** 프라이버시 경보 통합 |

---

## 3. 엄선된 Modiv 플래그십 12종 전체 맵 및 절감 비용 요약

| # | 플래그십 스튜디오 (모듈 ID) | 대체 상용 앱 (공개가 기준) | 통합 핵심 오픈소스 (실측 Stars) | 1년차 절감 추산 |
|---:|---|---|---|---:|
| 1 | **클립보드 프로** (`modiv.clipboard`) | Paste ($29.99/년), Raycast Pro 클립보드($96/년 일부) | Maccy (22.8k) | $29.99/년 |
| 2 | **시스템 모니터·리소스 프로** (`modiv.stats`) | iStat Menus 7 ($11.99), TG Pro ($10) | Stats (44.2k), macmon (2.3k), OverSight (0.7k) | $21.99 (일회성) |
| 3 | **Mac 클리너·완전 삭제·디스크 맵** (`modiv.cleaner`) | CleanMyMac ($39.95/년), DaisyDisk ($9.99) | Mole (79.1k), Pearcleaner (15.4k), Latest (4.9k), DevCleaner (1.6k) | $49.94 (연 $39.95 + $9.99) |
| 4 | **스크린샷·OCR·미디어 최적화** (`modiv.capture`) | CleanShot X ($35 + $19/년), TextSniper ($9.99), Clop (€15≈$16.2) | Shottr ($12 상업), Clop (1.9k), ImageOptim (10.1k), Gifski (8.6k) | $61.19 (이후 $19/년) |
| 5 | **파일 드롭 선반·노치 허브** (`modiv.shelf`) | Dropover ($7.99), Yoink ($8.99), Alcove ($14.99), Bartender ($16) | BoringNotch (11.7k), Ice (30.3k), Hidden Bar (16.0k) | $38.98~$47.97 |
| 6 | **디스플레이 밝기·해상도 프로** (`modiv.display`) | BetterDisplay Pro ($21.99), Lunar Pro ($23) | BetterDisplay (35.1k), MonitorControl (35.1k) | $21.99 (일회성) |
| 7 | **오디오 믹서·에어팟 마이크 고정** (`modiv.audio`) | SoundSource ($49.00), ToothFairy ($6.99) | CoreAudio Process Tap + 자동 입력 고정 | $55.99 (일회성) |
| 8 | **배터리 보호·전력·스마트 잠자기 방지** (`modiv.power`) | AlDente Pro ($13.99/년 또는 $24.99), Lungo ($4.99) | AlDente (9.3k), battery (7.2k), Amphetamine (무료) | $18.98 (연 $13.99+) |
| 9 | **윈도우 레이아웃·창 스위처** (`modiv.window`) | Rectangle Pro ($9.99), Magnet ($9.99), Swish ($16) | Rectangle (30.6k), AeroSpace (24.2k), AltTab (16.7k), Loop (12.2k) | $9.99~$25.99 |
| 10 | **캘린더·미팅바·집중 사운드스케이프** (`modiv.meeting`) | Dato ($18), Session Pro ($39.99/년), Endel ($49.99/년) | MeetingBar (5.4k), Itsycal (4.1k) | $107.98 (연 $89.98 + $18) |
| 11 | **앱별 한영 입력기·마우스 스크롤 분리** (`modiv.input`) | BetterMouse ($7.99), SteerMouse ($19.99) | Mos (22.2k), Mac Mouse Fix (11.4k), LinearMouse (7.4k), Input Source Pro (3.8k) | $7.99~$19.99 |
| 12 | **개발자 로컬 포트·Docker·Git 허브** (`modiv.devports`) | PortKiller/Portlivo ($9~19), OrbStack Pro 대시보드 보완 | Sloth (9.0k), LuLu (13.9k 가시화), OrbStack (9.7k) | $9.00~$19.00 |
| **합계** | **공식 플래그십 12종 (60종 → 12종 압축)** | **상용 앱 20+종 대체 (Setapp 단독 연 $119.88 초과 커버)** | **GitHub 총합 500,000+ Stars 오픈소스 킬러 집약** | **1년차 ~$434~$479 절감** |

*(주: 가격은 2025~2026 공개 USD/EUR 기준이며 지역 세금·프로모션·환율에 따라 변동될 수 있다. 2년차 이후에도 구독형 앱 5종만으로 매년 약 $193~$212가 지속적으로 절감된다.)*

---

## 4. 플래그십 12종 상세 스펙 (상용+오픈소스 통합 청사진)

---

### 플래그십 1. 클립보드 프로 (`modiv.clipboard` — Clipboard Pro Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **Paste** ($29.99/년 또는 영구 $89.99), **Pastebot** ($12.99), **Raycast Pro** 무제한 클립보드 히스토리($96/년 중 핵심 기능)
- **흡수 오픈소스**: **Maccy** (22,792 stars) — 초경량 키보드 퍼스트 UX, 퍼지 검색, 순수 텍스트 붙여넣기
- **연간 절감 비용**: **$29.99/년** (영구 대체 시 $89.99)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **멀티타입 리치 카드 뷰 (Paste급)**: 텍스트·코드(언어 자동 감지)·이미지 고해상도 썸네일·색상 코드(HEX/RGB/HSL 자동 컬러 스와치 렌더)·파일 경로(아이콘/크기)·URL(도메인/제목 메타)을 카드 그리드 및 콤팩트 리스트 양방향으로 즉시 탐색.
2. **무제한 핀보드(Pinboards) & 스마트 필터**: 프로젝트·업무별 핀보드(예: 자주 쓰는 서명, 프롬프트, 디자인 토큰) 고정 및 출처 앱별·타입별(`이미지`, `링크`, `색상`, `파일`, `코드`) 즉시 필터링.
3. **클립보드 이미지 원클릭 온디바이스 OCR**: 복사한 스크린샷·이미지 카드에서 즉시 `Vision` 한국어·영어 텍스트를 추출해 새 텍스트 항목으로 복사하거나 바로 붙여넣기.
4. **Pure Paste & 즉시 붙여넣기 (Maccy급)**: `Enter`로 원형 붙여넣기, `Shift+Enter`로 서식 완전 제거 순수 텍스트 붙여넣기(`CGEvent` Cmd+V 자동 송출), 숫자 단축키(`Cmd+1..9`) 0.1초 즉시 삽입.
5. **제로 트러스트 프라이버시 자동 제외**: `org.nspasteboard.ConcealedType`, `AutoGeneratedType`, `TransientType` 마커 및 비밀번호 관리자(1Password, Apple Passwords, Bitwarden, KeePassXC 등) 출처 복사본 자동 차단, 만료 시간 자동 소거 옵션.
6. **복사 후 자동 변환 파이프라인**: URL 추적 파라미터(`utm_*`, `fbclid`, `gclid`) 자동 스트립, 공백 트림, JSON/SQL 즉시 포맷 등 규칙 기반 복사 전처리.
7. **0-Byte 볼트 격리 및 풀텍스트·퍼지 검색**: SQLite FTS5 기반 수만 건 이력 <10ms 검색, 이미지 바이너리 볼트 압축 보관, 삭제 시 `PurgeEngine` 0-Byte 소거.

#### ③ macOS 네이티브 저수준 구현 API
- **감지·읽기/쓰기**: `NSPasteboard.general.changeCount` 저전력 폴링(또는 활성 전환 연동), `NSPasteboard.PasteboardType` 멀티 UTI 파싱(`public.png`, `public.tiff`, `public.file-url`, `public.rtf`, `public.html`, `public.utf8-plain-text`), `org.nspasteboard.*` 프라이버시 마커 필터.
- **출처 앱 추적**: `NSWorkspace.shared.frontmostApplication` (번들 ID, 아이콘 `NSRunningApplication.icon`).
- **즉시 붙여넣기 & 전역 호출**: `Carbon` `RegisterEventHotKey` (전역 호출 단축키), `CGEvent(keyboardEventSource:virtualKey:keyDown:)` Cmd+V 송출(Accessibility 권한 필요, 미허용 시 클립보드 복사로 안전 폴백), `NSPanel`(`.nonactivatingPanel`)으로 포커스 앱 유지.
- **이미지 OCR & 썸네일**: `Vision` (`VNRecognizeTextRequest`), `ImageIO` (`CGImageSourceCreateThumbnailAtIndex`).
- **기존 자산 연계**: `Sources/Modiv/ClipboardBroker.swift`(108줄, 현재 평문 전용)를 멀티타입 바이너리·이미지·파일·핀보드 지원 네이티브 브로커로 확장.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `ClipboardBroker.swift`는 `pb.string(forType: .string)` 평문 문자열만 0.6초 주기로 읽는 최소 데모 수준이며, 이미지·파일·색상 스와치·핀보드·OCR·즉시 Cmd+V 붙여넣기가 전무했다.
- 네이티브 스튜디오 전환 후에는 Paste의 시각적 리치 카드·핀보드 UX와 Maccy의 0.1초 키보드 퍼스트 속도, 그리고 Modiv 고유의 0-Byte 볼트 격리를 하나로 결합한다.

---

### 플래그십 2. 시스템 모니터·리소스 프로 (`modiv.stats` — Telemetry & Resource Pro Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **iStat Menus 7** ($11.99 일회성), **TG Pro** ($10.00 일회성), CleanMyMac 실시간 모니터 영역
- **흡수 오픈소스**: **Stats** (44,244 stars), **macmon** (2,282 stars — 무-sudo Apple Silicon 전력·온도), **OverSight** (708 stars — 마이크/웹캠 점유 경보)
- **연간 절감 비용**: **$21.99** (일회성 라이선스 합산; Setapp 구독 시 핵심 앵커 앱 대체)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **메뉴바 실시간 커스텀 스파크라인 그래프 (iStat Menus 7 + Stats급)**: CPU·GPU·RAM·네트워크 업/다운·디스크 I/O·온도 중 원하는 지표를 초소형 실시간 라인/바/원형 게이지로 메뉴바 필(Pill)에 고정.
2. **Apple Silicon P-코어 · E-코어 · GPU · ANE 분리 계측 (macmon급)**: 단순 총 CPU%가 아니라 성능 코어(P-Cluster)와 효율 코어(E-Cluster) 클럭·사용률, GPU 사용률, ANE/SoC 패키지 소비전력(W)을 무-sudo로 실시간 시각화.
3. **메모리 압박(Memory Pressure) 4계층 분해 + 원클릭 회수**: App Memory, Wired, Compressed, Swap Used를 실시간 도넛/스택 차트로 분해하고, 메모리 누수 상위 10개 프로세스를 즉시 표시.
4. **열(Thermal) · 온도 센서 · 팬 RPM 실시간 추적**: CPU 다이·GPU·배터리·SSD 온도 센서 목록, 팬 속도(RPM), macOS `ProcessInfo.thermalState`(Nominal/Fair/Serious/Critical) 스로틀링 경고 배지.
5. **실시간 네트워크 대역폭 & 프로세스별 트래픽·연결 모니터**: 초당 Upload/Download 실시간 그래프, 로컬/외부 IP, Wi-Fi RSSI/링크 속도, 대역폭 점유 상위 프로세스 표시.
6. **디스크 I/O 및 인터랙티브 프로세스 킬러**: SSD 초당 읽기/쓰기 MB/s, 누적 TBW(SMART 읽기 가능 범위) 표시, CPU/RAM/에너지 폭주 프로세스의 PID·경로·스레드·열린 파일 수 확인 및 안전 종료(`SIGTERM`/`SIGKILL`).
7. **마이크·웹캠 활성 프로세스 프라이버시 경보 (OverSight 킬러)**: 백그라운드 앱이 내장/외장 마이크나 카메라를 점유하는 순간 활성 프로세스 이름과 함께 즉시 시각 알림.

#### ③ macOS 네이티브 저수준 구현 API
- **CPU/코어/메모리**: `Darwin.Mach` `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` (코어별 User/System/Idle/Nice 틱), `host_statistics64(HOST_VM_INFO64)`, `sysctlbyname("vm.swapusage")`, `proc_pidinfo(PROC_PIDTASKINFO)` / `proc_pid_rusage` (`ri_phys_footprint`).
- **Apple Silicon 전력·클럭·온도 (무-sudo)**: `IOReport` (`IOReportCopyChannelsInGroup` — `CPU Stats`, `GPU Stats`, `Energy Model`, 미공개 심볼이므로 동적 로드+실패 시 안전 폴백 필수), `IOKit` `IOHIDEventSystemClient` 온도 센서, `AppleSMC` 팬 RPM 읽기, `ProcessInfo.processInfo.thermalState`.
- **네트워크/디스크 I/O**: `getifaddrs` (`struct if_data` `ifi_ibytes`/`ifi_obytes`), `IOKit` `IOBlockStorageDriver` (`Statistics` Read/Write Bytes), `libproc` + `nettop` 대체 소켓 카운트.
- **프라이버시 하드웨어 감시**: `CoreAudio` `kAudioDevicePropertyDeviceIsRunningSomewhere` 리스너, `CoreMediaIO` `kCMIODevicePropertyDeviceIsRunningSomewhere` 리스너.
- **기존 자산 연계**: `Sources/ModivBrokers/MachTelemetryBroker.swift`(506줄)에 코어별 배열·IOReport 전력·센서·네트워크/디스크 델타·프라이버시 리스너 추가.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `statsScript`(198줄)는 JS UITree 카드 몇 개에 CPU/RAM 스냅샷 숫자만 수동 갱신으로 나열해, iStat Menus/Stats 사용자가 기대하는 실시간 60fps 스파크라인·시계열 히스토리 차트·P/E 코어 분리·소비전력(W)·온도·네트워크 그래프·프라이버시 경보가 전무했다.
- 네이티브 SwiftUI `Canvas`/Charts 기반 스튜디오와 메뉴바 초저전력 스파크라인으로 상용 iStat Menus 7과 오픈소스 Stats/macmon의 장점만 단일 25MB 호스트 안에 통합한다.

---

### 플래그십 3. Mac 클리너·앱 완전 삭제·디스크 용량 시각화 (`modiv.cleaner` — Deep Cleaner & Disk Map Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **CleanMyMac** ($39.95/년 또는 일회성 $89.99~$119.95), **DaisyDisk** ($9.99 일회성), **Nektony App Cleaner & Uninstaller** ($19.95)
- **흡수 오픈소스**: **Mole** (79,092 stars — 2026년 GitHub 최다 스타 Mac 클리너), **Pearcleaner** (15,357 stars), **Latest** (4,888 stars — 앱 업데이트 일괄 확인), **DevCleaner** (1,629 stars — Xcode 수십 GB 정리)
- **연간 절감 비용**: **$39.95/년 + $9.99 일회성** (1년차 $49.94)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **DaisyDisk급 인터랙티브 방사형(Sunburst) / 트리맵(Treemap) 디스크 시각화**: 병렬 고속 스캔으로 전체 SSD 및 사용자 홈 폴더의 용량 점유를 계층형 방사형 차트로 렌더링하고, 클릭 드릴다운·우클릭 미리보기·드래그 수집함(Collector)으로 수십 GB 대용량 폴더를 안전하게 일괄 삭제.
2. **휴지통 자동 감시(Sentinel) + 앱 100% 완전 삭제 (Pearcleaner + CleanMyMac급)**: 사용자가 Finder에서 `.app`을 휴지통에 버리면 백그라운드에서 즉시 감지해 알림을 띄우고, `~/Library/Application Support`, `Caches`, `Preferences`, `Containers`, `Group Containers`, `LaunchAgents`, `Saved Application State`, `WebKit`, `HTTPStorages`의 연관 잔여물과 `cfprefsd` 캐시까지 0-Byte로 완전 소거.
3. **고아 파일(Orphaned Leftovers) 정밀 감사**: 과거에 이미 삭제한 앱의 번들 ID와 대조해 주인이 없는 잔여 폴더·`LaunchAgents`·오래된 `.plist`만 자동 분류해 안전 정리.
4. **개발자 대용량 캐시 원클릭 회수 (Mole + DevCleaner급)**: Xcode(`DerivedData`, 구버전 `iOS DeviceSupport`, 미사용 `CoreSimulator` 런타임, `Archives`), Homebrew 캐시, `npm`/`pnpm`/`yarn`/`CocoaPods`/`Cargo`/`Gradle`/Docker 미사용 이미지를 항목별 용량과 함께 안전하게 선택 삭제(기본 미선택 안전 가드 + SSD 마모 경고 표시).
5. **Universal 바이너리 아키텍처 다이어트(Lipo) & 불필요 언어팩 정리 (Pearcleaner급)**: Apple Silicon 전용 환경에서 불필요한 x86_64 슬라이스를 표시하고(코드 서명 무결성 경고·비서명/허용 대상만 안내), 대용량 언어 리소스 정리 옵션 제공.
6. **로그인 항목 · 백그라운드 데몬(`LaunchAgents`/`LaunchDaemons`) 제어판**: 부팅 시 몰래 실행되어 RAM과 배터리를 소모하는 백그라운드 에이전트를 한눈에 보고 원클릭 비활성화.
7. **설치 앱 최신 업데이트 일괄 허브 (Latest 통합)**: Mac App Store 및 Sparkle 피드(`SUFeedURL` in `Info.plist`)·Homebrew Cask를 스캔해 모든 설치 앱의 릴리스 노트와 업데이트 가능 여부를 한 화면에서 관리.

#### ③ macOS 네이티브 저수준 구현 API
- **초고속 병렬 파일시스템 스캔**: `FileManager.enumerator` 대비 압도적으로 빠른 `Darwin` `getattrlistbulk` (APFS 디렉터리 배치 메타데이터 조회, `ATTR_FILE_ALLOCSIZE`로 실제 디스크 점유 블록 크기 및 APFS 클론/스파스 파일 정확 계산), `URLResourceKey.totalFileAllocatedSizeKey`, `volumeAvailableCapacityForImportantUsageKey`.
- **휴지통 Sentinel 감시**: `FSEvents` (`FSEventStreamCreate` on `~/.Trash`) 또는 `DispatchSourceFileSystemObject`로 `.app` 이동 즉시 감지.
- **앱 잔여물 매핑 & 안전 삭제**: `Bundle(url:)` (`CFBundleIdentifier`, `CFBundleName`, `SUFeedURL`), `FileManager.default.trashItem(at:resultingItemURL:)` (복구 가능한 휴지통 이동 기본 원칙), `SMAppService` / `~/Library/LaunchAgents` plist 파싱.
- **시각화**: SwiftUI `Canvas` + Metal 가속(`.drawingGroup()`) 기반 60fps Sunburst / Squarified Treemap 레이아웃 엔진.
- **기존 자산 연계**: `Sources/ModivBrokers/CleanerAuditBroker.swift`(311줄)에 `getattrlistbulk` 트리 빌더, Sentinel 감시, 개발자 캐시 분석기, Sparkle 피드 스캐너 추가.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `cleanerScript`(142줄)는 얕은 앱 목록과 정적 캐시 경로 문자열 몇 줄만 표시해 디스크 어디에 용량이 쌓였는지 시각적으로 전혀 알 수 없었고, 휴지통 감시·고아 파일·Xcode/Brew 개발자 캐시·앱 업데이트 확인이 없었다.
- Modiv의 핵심 철학인 **Zero-Residue (0-Byte 삭제)**를 호스트 내부 플러그인뿐 아니라 맥 전체 앱 생태계로 확장해 CleanMyMac + DaisyDisk + Pearcleaner + Mole + Latest를 단일 네이티브 스튜디오로 완결한다.

---

### 플래그십 4. 스크린샷·Vision OCR·미디어 무손실 최적화 (`modiv.capture` — Capture, OCR & Media Optimizer Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **CleanShot X** ($35 초회 + $19/년 갱신), **TextSniper** ($9.99), **Clop Pro** (€15 ≈ $16.20)
- **흡수 오픈소스**: **Shottr** (무료/상업 $12 — 초고속 스크롤·픽셀 자·색상 스포이드), **Clop** (1,926 stars), **ImageOptim** (10,070 stars), **Gifski** (8,641 stars)
- **연간 절감 비용**: **초회 $61.19 + 이후 $19.00/년** (3개 앱 합산 대체)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **초고속 다중 모드 캡처 + 퀵 오버레이 (CleanShot X + Shottr급)**: 영역·창(투명 그림자/배경 패딩 자동 합성)·전체 화면·타이머·**자동 스크롤 캡처(긴 웹페이지/문서/채팅)** 지원, 캡처 직후 화면 좌하단 플로팅 썸네일에서 복사·저장·주석·핀·드래그 즉시 실행.
2. **프로급 즉시 주석 에디터 (내장 SwiftUI/Metal 캔버스)**: 화살표, 자동 증가 단계 번호(1-2-3), 형광펜, 텍스트 콜아웃, **민감정보 자동/수동 모자이크·가우시안 블러**, **픽셀 단위 거리 자(Ruler, Shottr 킬러)**, **화면 확대경 색상 스포이드(HEX/RGB/OKLCH/SwiftUI)**, 그라디언트 배경 패딩 프레젠테이션 합성.
3. **화면 최상단 핀 고정 (Pin to Screen)**: 캡처한 디자인 시안·에러 로그·참고 표를 반투명 조절 가능한 테두리 없는 플로팅 창으로 화면 위에 띄워두고 작업.
4. **원클릭 온디바이스 Vision OCR & QR/바코드 추출 (TextSniper급)**: 전역 단축키로 화면 어느 영역이든 드래그하면 유튜브 영상·PDF·이미지·오류 다이얼로그 속 복제 불가능한 한글·영문 텍스트를 0.3초 만에 클립보드로 추출(줄바꿈 유지/합치기 선택, QR 즉시 열기).
5. **클립보드 & 감시 폴더 자동 미디어 무손실 최적화 (Clop + ImageOptim급)**: 스크린샷을 찍거나 이미지를 복사하는 순간 백그라운드에서 PNG/JPEG/WebP/AVIF/PDF/MP4 용량을 40~80% 자동 절감(화질 손실 체감 제로, 절감 바이트 HUD 토스트 표시, 원클릭 원본 복원).
6. **화면 녹화 + 고화질 GIF/MP4 변환 (ScreenCaptureKit + Gifski급)**: 영역·특정 창 무음/시스템 오디오/마이크 포함 60fps 녹화, 마우스 클릭 하이라이트, 녹화 종료 즉시 트리밍 및 고화질 GIF/경량 MP4 내보내기.
7. **데스크톱 클러터 제로**: 캡처 전 바탕화면 아이콘 일시 숨김(CleanShot X 인기 기능) 및 볼트/지정 폴더 자동 정리.

#### ③ macOS 네이티브 저수준 구현 API
- **캡처·화면 녹화**: `ScreenCaptureKit` (`SCShareableContent`, `SCScreenshotManager.captureImage`, `SCStream` + `AVAssetWriter` / `VideoToolbox` 하드웨어 H.264/HEVC 인코딩 — macOS 14+ 레거시 `CGWindowListCreateImage` 완전 대체).
- **OCR & QR**: `Vision` (`VNRecognizeTextRequest` `.accurate`, `recognitionLanguages = ["ko-KR", "en-US"]`, `VNDetectBarcodesRequest`).
- **이미지/PDF/영상 최적화**: `ImageIO` (`CGImageDestination`), `CoreImage` (`CIFilter` 블러·크롭), `PDFKit` 리샘플링, `AVFoundation` (`AVAssetExportSession` / `AVAssetReader`+`Writer`), 경량 내장 코덱(libwebp/oxipng 또는 Apple 네이티브 HEIC/WebP).
- **픽셀 자 & 스포이드**: 캡처 프레임 버퍼 엣지 검출(Sobel/픽셀 델타 스캔으로 UI 요소 간 px 거리 측정) + 확대 루페 오버레이.
- **감시 폴더**: `FSEvents` + `NSPasteboard` 이미지 변경 감지 파이프라인.
- **기존 자산 연계**: `Sources/ModivBrokers/VisionCaptureBroker.swift`(141줄, 단순 클립보드 OCR/JPEG 압축뿐)을 `ScreenCaptureKit` 기반 풀 캡처·녹화·최적화 엔진으로 전면 승격.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `captureScript`(55줄)는 `screencapture` 결과나 클립보드 이미지 텍스트 1줄 추출 버튼 2개가 전부였고, 캡처 오버레이·주석 캔버스·스크롤 캡처·화면 핀·픽셀 자·화면 녹화·Clop급 자동 백그라운드 최적화가 전무했다.
- 이 모듈 하나로 `r/macapps` S-Tier 부동의 1위인 CleanShot X와 TextSniper, Clop, Shottr, Gifski의 핵심 기능을 모두 로컬 네이티브로 흡수하며, 기존 토이 모듈 `modiv.colorlab`의 화면 스포이드 기능까지 완벽히 통합한다.

---

### 플래그십 5. 파일 드롭 선반·노치 허브 (`modiv.shelf` — Notch Hub & Drop Shelf Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **Dropover Pro** ($7.99), **Yoink** ($8.99), **Alcove** ($14.99), **Bartender 5/7** ($16.00 — 메뉴바 아이콘 관리 통합)
- **흡수 오픈소스**: **BoringNotch** (11,668 stars), **Ice** (30,288 stars — Bartender 대체 최다 스타), **Hidden Bar** (15,975 stars)
- **연간 절감 비용**: **$38.98~$47.97** (일회성 3~4개 앱 합산 대체)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **마우스 흔들기(Shake) & 모서리 드래그 플로팅 파일 선반 (Dropover + Yoink급)**: Finder·브라우저·Slack에서 파일을 드래그하다 마우스를 살짝 흔들거나 화면 상단 노치/측면 모서리로 가져가면 즉시 Liquid Glass 선반이 열려 여러 위치의 파일을 임시 적재하고, 다른 스페이스·앱으로 이동해 한 번에 드롭.
2. **노치 인터랙티브 Dynamic Island 허브 (Alcove + BoringNotch급)**: MacBook 노치(외장 모니터는 상단 중앙 플로팅 필)에 마우스를 올리면 부드러운 스프링 애니메이션으로 확장되며, 파일 선반·Now Playing 미디어 컨트롤(앨범아트·파형 비주얼라이저·재생/스킵)·다음 회의 미니 배지·배터리 충전 상태를 한 곳에서 제공.
3. **선반 내 원클릭 파일 퀵 액션**: 적재된 파일 묶음에 대해 즉시 **ZIP 압축**, **이미지 일괄 리사이즈/WebP 최적화(#4 연계)**, **Quick Look 미리보기(Space)**, **AirDrop 전송**, **로컬 LAN 원클릭 다운로드 링크 생성(기존 `modiv.transfer` 흡수)** 실행.
4. **네이티브 볼륨·밝기 HUD 노치 통합 (Alcove + BoringNotch 킬러)**: 화면 중앙을 가리는 구식 반투명 사각 HUD 대신 노치 좌우로 매끄럽게 펼쳐지는 초슬림 볼륨·밝기·에어팟 연결 HUD.
5. **노치 뒤 가려진 메뉴바 아이콘 정리·세컨더리 바 (Ice + Bartender급, 기존 `modiv.menubar` 실기능화)**: 14인치 MacBook Pro에서 노치 뒤로 사라지는 서드파티 메뉴바 아이콘을 숨김/표시 섹션으로 분리하고, 호버/클릭 시 노치 아래 세컨더리 아이스바(Ice Bar)로 깔끔하게 노출.
6. **텍스트·URL·스크린샷 혼합 스택**: 파일뿐 아니라 드래그한 텍스트 조각·웹 링크·방금 찍은 스크린샷까지 선반에 임시 보관 후 타 앱에 드롭.
7. **드래그 완료 후 자동 정리 옵션**: 모든 파일을 목표 앱에 드롭하면 선반이 자동으로 닫히고, 참조만 보관해 원본 파일 중복 복사로 인한 SSD 쓰기를 방지.

#### ③ macOS 네이티브 저수준 구현 API
- **드래그 흔들기(Shake) & 전역 드래그 감지**: `NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged])` 속도/방향 반전 가속도 검출 알고리즘 + `NSPasteboard(name: .drag)` 변경 감지.
- **노치 지오메트리 & 플로팅 윈도우**: `NSScreen.auxiliaryTopLeftArea` / `auxiliaryTopRightArea` / `safeAreaInsets`로 노치 물리 좌표 정확 계산; `NSPanel` (`level = .statusBar + 1`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, `.nonactivatingPanel`) + `NSDraggingDestination` / `NSDraggingSource`.
- **Quick Look & AirDrop**: `Quartz.QLPreviewPanel`, `NSSharingService(named: .sendViaAirDrop)`.
- **미디어 Now Playing**: `MediaRemote` 사설 프레임워크 대안 또는 Apple Music/Spotify AppleEvents/ScriptingBridge + macOS 15.4+ 미디어 제어 제약 대응(미확인/주의: macOS 15.4 이후 `MediaRemote` 직접 접근 제한이 강화되어 `MRMediaRemote` 폴백 및 주요 플레이어 ScriptingBridge/AppleScript 하이브리드 필수).
- **메뉴바 아이콘 관리 (Ice 방식)**: `CGWindowListCopyWindowInfo` (메뉴바 윈도우 레이어 25 탐색) + `NSStatusItem` 가변 길이 스페이서(Separator) + `ScreenCaptureKit` 세컨더리 바 렌더링.
- **기존 자산 연계**: `MeetingTransferBroker.swift`의 선반·LAN IP·노치 계산 로직을 독립 `NotchShelfBroker` 및 `MenuBarManagerBroker`로 승격.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `shelfScript`(73줄)는 폼 안에서 경로 텍스트만 추가·열기 하는 무용지물이었고, `menubarScript`(53줄)는 실제 아이콘 숨김 없이 화면 폭 숫자만 표시하는 모형이었으며, `transferScript`(57줄)는 LAN IP 문자열만 출력했다.
- 이 3개의 빈 껍데기를 **Dropover + Alcove + BoringNotch + Ice** 수준의 살아 움직이는 노치 인터랙티브 허브 + 파일 드롭 선반 1개로 합쳐, 맥북을 켤 때마다 가장 먼저 체감하는 시그니처 플래그십으로 완성한다.

---

### 플래그십 6. 디스플레이 밝기·해상도·프로필 프로 (`modiv.display` — Display & DDC Pro Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **BetterDisplay Pro** ($21.99 / €19.99 일회성), **Lunar Pro** ($23.00)
- **흡수 오픈소스**: **BetterDisplay 코어** (35,113 stars), **MonitorControl** (35,100 stars — GitHub 디스플레이 분야 최상위)
- **연간 절감 비용**: **$21.99** (일회성 라이선스 대체)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **외장 모니터 하드웨어 DDC/CI 직접 제어 (Apple Silicon 완전 지원)**: 타사 LG·Dell·Samsung·BenQ 4K/QHD 모니터의 실제 백라이트 밝기, 명암(Contrast), 내장 스피커 볼륨을 감마 소프트웨어 꼼수가 아닌 하드웨어 DDC/CI 패킷으로 제어(DDC 미지원 모니터는 자동으로 소프트웨어 감마/오버레이 부드러운 디밍 폴백).
2. **Apple 키보드 밝기·볼륨 키 자동 라우팅 + 네이티브 OSD (MonitorControl 킬러)**: 맥북 키보드의 `F1/F2`(밝기)와 `F10/F11/F12`(음량) 키를 누르면 현재 마우스 커서가 있는 외장 모니터(또는 전체 동기화 그룹)의 밝기와 음량을 Apple Studio Display처럼 제어.
3. **원클릭 모니터 입력 소스(Input Source) 전환 (KVM 대체)**: 메뉴바 또는 단축키로 외장 모니터 입력을 `USB-C ↔ DisplayPort ↔ HDMI 1/2`로 즉시 전환(맥북 + Windows PC/콘솔 듀얼 유저 최애 기능).
4. **비레티나 외장 QHD/울트라와이드 HiDPI 해상도 활성화 & 주사율 제어 (BetterDisplay 킬러)**: macOS가 기본으로 숨겨놓은 HiDPI 스케일링 모드(예: 2560x1440 모니터에서 선명한 1920x1080 HiDPI) 및 60Hz/120Hz/144Hz ProMotion·VRR 빠른 전환.
5. **가상 디스플레이(Virtual Display) 생성 & PiP 스트리밍**: 4K/울트라와이드 모니터에서 화면 공유(Zoom/Meet) 시 16:9 가상 디스플레이를 띄워 깔끔하게 공유하거나, iPad Sidecar·원격 데스크톱용 맞춤형 가상 화면 생성.
6. **XDR/HDR 초고휘도 부스트 & 야간 초저휘도**: MacBook Pro Mini-LED XDR 패널의 SDR 상한(500~600 nits)을 넘어 야외 시인성을 높이는 HDR 오버레이 부스트 및 야간 눈 보호 초저휘도(0% 이하 소프트웨어 디밍).
7. **멀티 모니터 레이아웃·프로필 자동 저장/복원**: 사무실 듀얼 모니터, 집 울트라와이드, 카페 단독 모드를 감지해 해상도·밝기·색온도·메인 디스플레이 배치를 자동 복원.

#### ③ macOS 네이티브 저수준 구현 API
- **Apple Silicon DDC/CI**: `IOKit` `IOAVServiceCreateWithService` / `IOAVServiceReadI2C` / `IOAVServiceWriteI2C` (DCP `DCPAVServiceProxy` 매칭, VCP 코드 `0x10` 밝기, `0x12` 명암, `0x62` 볼륨, `0x60` 입력소스). *(주의: private IOKit 심볼이므로 런타임 `dlsym` 안전 바인딩 + Intel `IOI2CInterfaceOpen` 분기 + 미지원 시 `CGSetDisplayTransferByFormula` 소프트웨어 폴백 필수)*
- **내장 디스플레이 밝기**: `DisplayServices` (`DisplayServicesGetBrightness` / `DisplayServicesSetBrightness`).
- **해상도·주사율·배치**: `CoreGraphics` (`CGDisplayCopyAllDisplayModes`, `CGConfigureDisplayWithDisplayMode`, `CGCompleteDisplayConfiguration`, `CGConfigureDisplayOrigin`).
- **가상 디스플레이**: `CoreGraphics` `CGVirtualDisplay` / `CGVirtualDisplayDescriptor` (macOS 14+ 공개/반공개 프레임워크, 안전 래퍼로 구현).
- **하드웨어 미디어 키 가로채기**: `CGEventTapCreate` (`NX_SYSDEFINED` 키 이벤트 `NX_KEYTYPE_BRIGHTNESS_UP/DOWN`, `SOUND_UP/DOWN`).
- **기존 자산 연계**: `Sources/ModivBrokers/DisplayBroker.swift`(197줄, 내장 밝기·단순 모드 조회만 지원)에 Apple Silicon `IOAVService` DDC 엔진, 입력소스 전환, 미디어 키 라우터, 가상 디스플레이 매니저 통합.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `displayScript`(69줄)는 내장 패널 밝기 슬라이더와 해상도 텍스트 목록만 나열해 외장 모니터를 연결한 대부분의 맥북 유저에게 실질적으로 작동하지 않았다.
- Apple Silicon 하드웨어 DDC/CI + 키보드 `F1/F2` 자동 라우팅 + 입력소스 전환 + HiDPI/가상 화면을 결합하면 BetterDisplay(35.1k stars)와 MonitorControl(35.1k stars)을 단일 모듈로 완전히 대체한다.

---

### 플래그십 7. 오디오 기기 믹서·에어팟 마이크 고정 (`modiv.audio` — Audio Mixer & AirPods Guard Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **SoundSource** ($49.00 영구 — `r/macapps` 오디오 절대 강자), **ToothFairy** ($6.99 — 블루투스 원클릭 연결·음질 보호), **Boom 3D** ($16.99)
- **흡수 오픈소스**: macOS 14.2+ `AudioHardwareCreateProcessTap` 네이티브 탭 패턴, `cli-fix-my-mic` 자동 입력 가드, **OverSight** 마이크 활성 감지
- **연간 절감 비용**: **$55.99** (SoundSource $49 + ToothFairy $6.99, 단일 모듈 중 일회성 절감액 최상위)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **앱별 독립 볼륨 믹서 & 개별 뮤트 (SoundSource 핵심 킬러, 무-커널확장)**: 브라우저 탭·Spotify·Zoom·Slack·터미널 등 소리 내는 앱을 자동 감지해 앱마다 독립 볼륨 슬라이더(0~200% 부스트 포함), 원클릭 뮤트, 실시간 좌/우 VU 오디오 미터 제공.
2. **앱별 출력 기기 개별 라우팅**: Zoom/Meet 회의 음성은 에어팟으로, 배경 음악은 데스크톱 스피커로, 시스템 알림음은 맥북 내장 스피커로 앱마다 서로 다른 출력 장치를 지정.
3. **에어팟·블루투스 헤드셋 마이크 강제 분리(Output Only Lock — SoundSource + ToothFairy 킬러)**: 통화·웹앱이 에어팟 마이크를 활성화해 음질이 16kHz 모노(HFP/SCO "무전기 음질")로 추락하는 macOS 고질병을 CoreAudio 이벤트 훅으로 즉시 차단하고, 입력을 내장/외장 USB 마이크로 영구 고정해 고음질 AAC(A2DP) 사수.
4. **시스템 전체 10밴드 파라메트릭 EQ & AutoEq 헤드폰 보정**: 저음 부스트·보컬 명료화·야간 다이내믹 컴프레서 프리셋 및 AirPods Pro/Max·Sony WH-1000XM 등 인기 헤드폰 주파수 응답 보정 커브, `AudioUnit`(AU) 이펙트 체인 적용.
5. **멀티 출력 동시 재생 (Multi-Output Grouping)**: AirPods + 외장 스피커 또는 두 개의 오디오 인터페이스에 동시 출력(지연 보정 및 개별 볼륨 균형 조절).
6. **전역 단축키 하드웨어 마이크 음소거 & 푸시 투 토크(Push-to-Talk)**: 어떤 화상회의 앱을 쓰든 공통 단축키 1개로 시스템 마이크 입력을 하드웨어 레벨에서 즉시 음소거하고, 메뉴바·노치에 명확한 빨간/무채색 상태 배지 표시.
7. **기기 우선순위 자동 전환 규칙**: USB DAC이나 에어팟 연결 시 선호 출력·입력 기기로 자동 전환하고, 해제 시 지정 폴백 기기로 복귀.

#### ③ macOS 네이티브 저수준 구현 API
- **앱별 오디오 가로채기 & 믹싱 (macOS 14.2+ 공식 API)**: `CoreAudio` `AudioHardwareTapping.h` — `kAudioHardwarePropertyTranslatePIDToProcessObject` → `CATapDescription(stereoMixdownOfProcesses:)` → `AudioHardwareCreateProcessTap` → `AudioHardwareCreateAggregateDevice` + `AVAudioEngine` / `AUHAL` 실시간 게인·EQ·라우팅 처리. *(주의: `Info.plist`에 `NSAudioCaptureUsageDescription` 필수, 최초 1회 시스템 오디오 녹음 동의 필요 — 단, 커널 확장이나 서드파티 가상 드라이버 설치 불필요!)*
- **기기 제어 & 블루투스 가드**: `CoreAudio` `AudioObjectAddPropertyListenerBlock` (`kAudioHardwarePropertyDefaultInputDevice`, `kAudioHardwarePropertyDevices`, `kAudioDevicePropertyTransportType` == `kAudioDeviceTransportTypeBluetooth` 감지 시 0ms 내 선호 내장/USB 입력으로 즉시 복원).
- **EQ & 오디오 이펙트**: `AVFoundation` `AVAudioUnitEQ` (10밴드 바이쿼드 필터), `AVAudioUnitComponentManager` (시스템 설치 AU 플러그인 로드), 실시간 RMS/Peak 레벨 미터.
- **기존 자산 연계**: `Sources/ModivBrokers/AudioBroker.swift`(290줄, 이미 기본 기기 전환과 `enforceBluetoothMicGuard` 기초 구현 보유)에 Process Tap 앱별 믹서, 10밴드 EQ, 실시간 레벨 미터, 전역 마이크 음소거를 확장.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `audioScript`(82줄)는 전체 볼륨 슬라이더 1개와 기본 입출력 기기 라디오 버튼만 있어 macOS 제어 센터와 다를 바 없었다.
- macOS 14.2+ `AudioHardwareCreateProcessTap`을 활용해 서드파티 가상 드라이버 설치나 리부팅 없이 $49짜리 SoundSource의 핵심인 **앱별 볼륨·개별 출력 라우팅·10밴드 EQ**와 **에어팟 HFP 음질 저하 0ms 차단**을 네이티브로 구현한다.

---

### 플래그십 8. 배터리 보호·전력/온도·스마트 잠자기 방지 (`modiv.power` — Battery Guard & Power Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **AlDente Pro** ($13.99/년 또는 영구 $24.99), **Lungo** ($4.99), **Caffeinated** ($4.99)
- **흡수 오픈소스**: **AlDente 오픈소스 코어** (9,270 stars), **actuallymentor/battery** (7,218 stars), **Amphetamine** (Mac App Store 무료 최상위 잠자기 방지)
- **연간 절감 비용**: **$13.99/년 + $4.99** (영구 대체 시 $29.98; 한국·글로벌 클램쉘 유저 1순위 지불 품목)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **하드웨어 충전 상한 제한 (Charge Limiter — AlDente 핵심)**: 상시 어댑터 연결(클램쉘/데스크톱 모드) 시 배터리 충전 상한을 60~85%(권장 80%)로 고정해 리튬이온 과충전 열화 및 배터리 스웰링 원천 방지.
2. **세일링 모드(Sailing Mode) & 과열 충전 보호(Heat Protection)**: 충전 한계(예: 80%)에 도달한 뒤 75%까지 자연 방전될 때까지 재충전을 멈춰 미세 반복 충전을 방지하고, 배터리 온도가 설정 임계(예: 38~42°C)를 넘으면 충전을 자동 일시 중지.
3. **원클릭 Top Up(100% 급속 충전) · 강제 방전(Discharge) · 배터리 보정(Calibration)**: 외출 전 버튼 1번으로 100%까지 1회 충전, 충전기 연결 상태에서 배터리로 방전해 사이클 건전성 유지, 주기적 100%→15%→100% 캘리브레이션 가이드.
4. **실시간 전력 흐름 다이어그램(Power Flow) & 배터리 헬스 리포트**: 어댑터 입력 와트(W), 시스템 실제 소비전력(W), 배터리 순 충/방전 와트(W), 전압/전류, 설계 용량 대비 실제 최대 용량(%), 사이클 수, 온도 추이를 시각 다이어그램으로 표시.
5. **스마트 조건부 잠자기 방지 (Amphetamine 킬러)**: 단순 타이머(15분/1시간/무제한)를 넘어 **자동 트리거 규칙**(특정 앱 실행 중 예: Xcode 빌드/다운로드/발표, 특정 Wi-Fi 연결, 외장 모니터/전원 연결, 배터리 잔량 >20% 조건)으로 자동 활성/해제.
6. **화면만 절전 & 클램쉘(덮개 닫힘) 활성 유지 + Drive Alive**: 긴 빌드나 대용량 업로드 중 화면은 끄고 시스템만 깨워두거나, 외장 HDD/SSD의 불필요한 스핀다운(절전 멈춤)을 주기적 경량 핑으로 방지.
7. **저전력 모드 빠른 전환 & 전력 폭주 앱 식별**: 어댑터 분리 시 자동 저전력 모드 전환 추천 및 최근 1시간 에너지 소모 상위 앱 알림.

#### ③ macOS 네이티브 저수준 구현 API
- **배터리 정밀 텔레메트리**: `IOKit.ps` (`IOPSCopyPowerSourcesInfo`) + `IOServiceMatching("AppleSmartBattery")` 레지스트리(`MaxCapacity`, `DesignCapacity`, `CycleCount`, `Temperature`, `InstantAmperage`, `Voltage`, `AdapterDetails` Watts, `BatteryData`).
- **하드웨어 충전 상한 제어 (SMC)**: `IOKit` `AppleSMC` (`CH0B`/`CH0C` 충전 억제, `CH0I` 어댑터 억제, `BCLM`/`CHWA` 한계치 — Apple Silicon M1~M4/M5 키 매핑 분기). *(주의: SMC 쓰기에는 특권 헬퍼 `SMAppService.daemon` 설치가 필요하며, 비특권 모드에서는 macOS 기본 최적 충전 가이드 + 80% 도달 알림 + 소프트웨어 방전 안내로 안전 폴백)*
- **잠자기 방지 & 트리거**: `IOKit.pwr_mgt` `IOPMAssertionCreateWithName` (`kIOPMAssertionTypePreventUserIdleSystemSleep`, `kIOPMAssertionTypePreventUserIdleDisplaySleep`), `NSWorkspace.didLaunchApplicationNotification` / `didTerminateApplicationNotification`, `CoreWLAN` Wi-Fi SSID 감시, `CGDisplayRegisterReconfigurationCallback`.
- **기존 자산 연계**: `Sources/ModivBrokers/PowerBroker.swift`(262줄, 이미 `AppleSmartBattery` 읽기 + 기본 `IOPMAssertion` 보유)에 SMC 충전 제어 헬퍼 인터페이스, 전력 흐름 와트 산출, 세일링/온도 보호 로직, 조건부 트리거 엔진 추가.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `powerScript`(90줄)는 배터리 잔량 숫자와 "잠자기 방지 켜기/끄기" 버튼 1개뿐이어서, 맥북 유저가 실제로 돈을 내는 **충전 80% 제한·세일링 모드·과열 보호·전력 흐름(W) 그래프·조건부 자동 트리거**가 모두 빠져 있었다.
- AlDente Pro와 Amphetamine의 핵심을 결합해 MacBook 하드웨어 수명과 장시간 작업 안정성을 동시에 지키는 필수 하드웨어 가디언으로 완성한다.

---

### 플래그십 9. 윈도우 레이아웃·실시간 창 스위처·전역 단축키 (`modiv.window` — Window Layout & Live Switcher Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **Rectangle Pro** ($9.99), **Magnet** ($9.99), **Swish** ($16.00), **Contexts** ($9.99)
- **흡수 오픈소스**: **Rectangle** (30,568 stars), **AeroSpace** (24,209 stars — 무-SIP 타일링·가상 워크스페이스), **AltTab** (16,692 stars — 창 단위 실시간 썸네일 스위처), **Loop** (12,161 stars — 커서 추종 래디얼 메뉴)
- **연간 절감 비용**: **$9.99~$25.99** (일회성 2~3개 앱 합산 대체)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **AltTab급 창 단위 실시간 썸네일 스위처**: macOS 기본 `Cmd+Tab`이 앱 단위 전환만 지원해 같은 앱의 여러 창(예: Chrome 3창, Cursor 2창) 사이를 못 오가는 치명적 불편을 해결 — `Option+Tab`으로 모든 열린/최소화된 개별 창의 **실시간 미리보기 썸네일**을 표시하고 퍼지 타이핑 검색·즉시 전환·창 닫기(`W`)·최소화(`M`) 지원.
2. **Loop급 커서 추종 래디얼 원형 메뉴 + 실시간 프리뷰 보더**: 트리거 키(예: `Fn` 또는 커스텀 홀드)를 누르면 마우스 커서 아래 원형 래디얼 메뉴가 나타나고, 마우스를 살짝 튕기는 방향에 맞춰 반투명 Liquid Glass 미리보기 프레임이 즉시 표시되며 손을 떼면 스냅 완료(수십 개 단축키 암기 불필요).
3. **Rectangle Pro급 드래그 스냅 존 & 커서 던지기(Window Throw) + 고급 레이아웃**: 1/2, 1/3, 2/3, 1/4, 3등분 울트라와이드(좌/중/우), 중앙 집중, 최대화, 커스텀 창 간격(Gap/Padding), 비활성 창 위에서도 단축키로 즉시 리사이즈.
4. **멀티 모니터 워크스페이스 스냅샷 저장 & 자동 복원**: "코딩 모드(Cursor 좌 2/3 + Terminal 우 1/3)", "리서치 모드", "회의 모드" 등 다중 앱·창 위치 세트를 저장하고 단축키 1번 또는 외장 모니터 연결 감지 시 자동 배치 복원.
5. **화면 가장자리 창 숨기기(Window Stashing — Rectangle Pro + Loop 킬러)**: 자주 참조하는 메신저·메모·터미널 창을 화면 좌/우 가장자리에 슬쩍 밀어 숨겼다가, 마우스를 대면 부드럽게 슬라이드 아웃.
6. **무-SIP 키보드 타일링 & 모니터 간 즉시 이동 (AeroSpace 패턴)**: SIP 비활성화 없이 트리/그리드 자동 타일링, 인접 창 포커스 이동(`H/J/K/L` 또는 방향키), 다음/이전 모니터로 창 비율 유지 이동.
7. **앱별 자동 배치 규칙**: 특정 앱(예: Slack, Mail, Music)이 실행될 때 지정 모니터·지정 영역으로 자동 정렬.

#### ③ macOS 네이티브 저수준 구현 API
- **창 탐색·이동·리사이즈**: `ApplicationServices` `AXUIElementCreateApplication`, `AXUIElementCopyAttributeValue` (`kAXWindowsAttribute`, `kAXPositionAttribute`, `kAXSizeAttribute`, `kAXMinimizedAttribute`), `AXUIElementSetAttributeValue`, `AXIsProcessTrustedWithOptions`.
- **실시간 창 썸네일 캡처 (AltTab 스위처)**: `ScreenCaptureKit` (`SCShareableContent` + `SCScreenshotManager`) 및 `CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements])`로 창 목록·제목·아이콘·실시간 썸네일 확보(Screen Recording 권한 허용 시 라이브 썸네일, 미허용 시 앱 아이콘+제목 카드 안전 폴백).
- **전역 단축키 & 커서 트리거**: `CGEventTapCreate` (드래그 스냅 감지, `Option+Tab` 가로채기, Loop 트리거 홀드 감지), `Carbon` `RegisterEventHotKey`.
- **오버레이 렌더링**: 테두리 없는 투명 `NSPanel` (`ignoresMouseEvents = true`, Liquid Glass 스냅 프리뷰 및 래디얼 메뉴 120Hz ProMotion 렌더링).
- **기존 자산 연계**: `Sources/ModivBrokers/WindowBroker.swift`(215줄, 기본 8프리셋 `AXUIElement` 스냅만 구현)에 AltTab 실시간 스위처 패널, Loop 래디얼/스냅 프리뷰 오버레이, 워크스페이스 스냅샷 저장소, 가장자리 Stashing 엔진 구축.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `windowScript`(81줄)는 Modiv 창을 일부러 열어서 8개 버튼 중 하나를 클릭하고 텍스트 리스트의 "전환" 버튼을 누르는 방식이라 실사용성이 제로였다(창 정리하려고 다른 창을 띄우는 모순!).
- 전역 `Option+Tab` 라이브 썸네일 스위처 + 커서 아래 즉시 뜨는 Loop 래디얼 메뉴 + 드래그 스냅 + 멀티모니터 워크스페이스 자동 복원으로 진정한 백그라운드 상용 윈도우 매니저로 탈바꿈한다.

---

### 플래그십 10. 캘린더·미팅바·집중 사운드스케이프 (`modiv.meeting` — Calendar, MeetingBar & Focus Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **Dato** ($18.00 일회성), **Session Pro** ($39.99/년), **Endel** ($49.99/년) / **Portal** ($69.99/년)
- **흡수 오픈소스**: **MeetingBar** (5,434 stars), **Itsycal** (4,075 stars)
- **연간 절감 비용**: **$89.98/년 + $18.00 일회성** (1년차 $107.98 — 단일 모듈 중 연간 구독 절감액 최대)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **메뉴바 다음 회의 실시간 카운트다운 + 50종 화상회의 원클릭 참가 (MeetingBar + Dato 킬러)**: 메뉴바에 `"디자인 리뷰 · 12분 후"` 형태로 잔여 시간을 실시간 표시하고, 클릭 또는 전역 단축키 1번으로 Zoom·Google Meet·Microsoft Teams·Slack Huddle·Webex·Discord·Gather 링크를 자동 파싱해 즉시 브라우저/앱 실행.
2. **절대 놓치지 않는 전체화면/플로팅 미팅 알림 (Dato 최애 기능)**: 코딩이나 풀스크린 작업 중 작은 배너 알림을 놓치는 문제를 해결 — 회의 시작 1분 전 반투명 풀스크린 오버레이(또는 대형 중앙 모달)로 "지금 참가 / 5분 스누즈 / 닫기" 제공.
3. **미니 월간 캘린더 + 멀티 타임존 세계 시계 슬라이더 (Itsycal + Dato급, 기존 `modiv.worldclock` 흡수)**: 팝오버에서 월간 달력·일정 목록·빠른 일정 생성을 제공하고, 타임존 슬라이더를 드래그해 서울·도쿄·런던·샌프란시스코·뉴욕의 회의 가능 시각을 한눈에 조율.
4. **딥워크 포모도로 세션 타이머 + 주간 집중 분석 (Session급, 기존 `modiv.pomodoro` 승격)**: 25/50/90분 집중 세션과 휴식 주기를 메뉴바 라이브 진행 링으로 표시하고, 세션 종료 시 1줄 회고(Reflection) 기록 및 카테고리별 주간 딥워크 히트맵 제공.
5. **집중 중 방해 앱·알림 자동 차단**: 집중 세션 시작 시 지정한 방해 앱(메신저·SNS) 자동 숨김/차단 안내 및 macOS 집중 모드(Focus/Shortcuts) 연동, 회의 중에는 자동으로 방해금지.
6. **100% 온디바이스 생성형 집중 사운드스케이프 (Endel/Portal 연간 $50~70 대체)**: 외부 스트리밍·네트워크 없이 로컬 오디오 엔진(`AVAudioEngine`)으로 실시간 합성하는 **브라운/핑크/화이트 노이즈, 빗소리·파도·카페 앰비언스, 40Hz 감마/알파 바이노럴 비트** 멀티 레이어 믹서(포모도로 시작 시 자동 페이드 인, 회의 참가 시 자동 페이드 아웃!).
7. **빠른 캘린더 일정 생성 & 회의 메모 링크**: 자연어 시간 입력(`내일 오후 3시 30분 팀 싱크`)으로 `EventKit`에 즉시 이벤트 등록.

#### ③ macOS 네이티브 저수준 구현 API
- **캘린더 & 일정**: `EventKit` (`EKEventStore`, `requestFullAccessToEvents`, `predicateForEvents`, `EKEventStoreChanged` 실시간 옵저버) + 50종 화상회의 정규식 URL 추출기 (`location`, `url`, `notes` 스캔).
- **회의 참가 & 앱 제어**: `NSWorkspace.shared.open(_:)`, 집중 중 방해 앱 숨김(`NSRunningApplication.hide()`).
- **온디바이스 집중 사운드스케이프**: `AVFoundation` `AVAudioEngine` + `AVAudioSourceNode` 실시간 DSP(Voss-McCartney 핑크 노이즈, 브라운 노이즈 적분기, 바이노럴 사인파 오실레이터, 로우패스 필터링 빗소리/바람 합성 — 추가 MP3 번들 용량 0 MB 또는 초경량 심리스 루프).
- **풀스크린 미팅 알림**: `NSPanel` (`.screenSaver` 또는 `.floating` 레벨, `.canJoinAllSpaces`, Esc 즉시 해제).
- **기존 자산 연계**: `MeetingTransferBroker.swift`의 `EventKit` 스냅샷과 `StarterPlugins.swift`의 `modiv.pomodoro` 타이머를 단일 `CalendarFocusBroker` + 로컬 `SoundscapeEngine`으로 전면 통합.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `meetingScript`(49줄)는 단순 텍스트 리스트에 회의 1~2줄을 띄우는 수준이었고, `modiv.pomodoro`와 `modiv.worldclock`이 별개 장난감으로 파편화되어 있었다.
- **일정 확인 → 회의 참가 → 딥워크 타이머 → 집중 사운드 자동 재생 → 회의 시작 시 사운드 자동 페이드아웃**이라는 직장인·개발자의 실제 하루 흐름을 하나의 유기적 네이티브 스튜디오로 연결해 Dato + Session + Endel을 통째로 대체한다.

---

### 플래그십 11. 앱별 한영 입력기·마우스 스크롤 분리 (`modiv.input` — Input & Pointer Precision Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **BetterMouse** ($7.99), **SteerMouse** ($19.99), 유료 한영 인디케이터 앱
- **흡수 오픈소스**: **Mos** (22,228 stars — 부드러운 스크롤·방향 분리), **Mac Mouse Fix** (11,393 stars — 일반 마우스 제스처), **LinearMouse** (7,385 stars — 기기별 스크롤·가속 제거), **Input Source Pro** (3,842 stars — 앱별·URL별 자동 입력기 전환), **Karabiner-Elements** (23,296 stars — 한영키 전환 UX)
- **연간 절감 비용**: **$7.99~$19.99** (일회성 + 한국/동아시아·다국어 맥 유저의 절대 필수 4종 오픈소스 통합)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **앱별 · 브라우저 URL별 자동 한영(다국어) 입력기 전환 (Input Source Pro 핵심 킬러)**: 터미널·VS Code·Cursor·Xcode로 포커스가 옮겨가면 즉시 영문(ABC)으로 자동 전환하고, 카카오톡·Slack·Notion·특정 한국어 웹사이트(URL 도메인 규칙)에서는 한글로 자동 복원.
2. **커서/캐럿 추종 실시간 한영 상태 플로팅 인디케이터**: 앱 전환·입력기 전환 순간 텍스트 커서(AX 캐럿 위치) 또는 마우스 커서 옆에 0.8초간 `한` / `A` 초슬림 Liquid Glass 배지를 띄워, "한글 치려다 영타 치는" 한국 맥 유저 고질 스트레스를 원천 차단.
3. **외장 마우스 vs 트랙패드 스크롤 방향 완전 독립 분리 (LinearMouse + Mos 핵심)**: 맥북 내장 트랙패드는 '자연스러운 스크롤(Natural)'을 유지하면서, 외장 USB/블루투스 마우스 휠만 Windows 방식의 정방향 스크롤로 독립 반전.
4. **일반 마우스 휠 트랙패드급 부드러운 관성 스크롤 (Mos 킬러)**: 저가·게이밍·사무용 마우스의 뚝뚝 끊기는 휠 스크롤을 120Hz 보간 물리 곡선(관성·가속·스텝 크기 커스텀)으로 트랙패드처럼 매끄럽게 변환(특정 앱 예: 게임/3D 툴 예외 목록 지원).
5. **포인터 가속(Pointer Acceleration) 완전 제어 & 기기별 프로필 (LinearMouse 킬러)**: macOS 특유의 이질적인 마우스 가속 곡선을 외장 마우스에 한해 비활성화(1:1 리니어 이동)하고 마우스 모델별(VendorID/ProductID) 속도·스크롤 프로필 자동 적용.
6. **일반 마우스 측면 버튼(Button 4/5)·미들 클릭 macOS 제스처 매핑 (Mac Mouse Fix 킬러)**: 1만원대 5버튼 마우스의 측면 버튼으로 브라우저/Finder 뒤로·앞으로, Mission Control, 스페이스 좌우 이동, 스마트 줌 실행.
7. **Caps Lock 지연 없는 즉시 한영 전환 보조**: macOS 기본 Caps Lock 한영 전환의 씹힘·지연 현상을 줄이는 키 이벤트 패스트트랙 옵션(단, 저수준 드라이버 대체가 아닌 안전한 `CGEventTap` 범위 내 제공).

#### ③ macOS 네이티브 저수준 구현 API
- **입력기 제어 & 앱/URL 감지**: `Carbon` Text Input Sources (`TISCopyCurrentKeyboardInputSource`, `TISCreateInputSourceList`, `TISSelectInputSource`, `kTISNotifySelectedKeyboardInputSourceChanged`), `NSWorkspace.didActivateApplicationNotification`, `AXUIElement` (`kAXFocusedUIElementAttribute`, `kAXBoundsForRangeParameterizedAttribute`로 텍스트 캐럿 화면 좌표 취득; 브라우저 URL은 `AXDocument`/`AXValue` 또는 제한적 AppleEvents).
- **외장 마우스 vs 트랙패드 판별 & 스크롤/버튼 후킹**: `CGEventTapCreate` (`scrollWheel`, `otherMouseDown/Up`, `mouseMoved`) — 이벤트 필드 `CGEventField.scrollWheelEventIsContinuous` (`0` = 휠 마우스, `1` = 트랙패드/매직마우스!)로 하드웨어 즉시 구분 후 휠 이벤트만 부호 반전 및 `CVDisplayLink`/`CADisplayLink` 기반 부드러운 관성 프레임 보간 생성.
- **기기별 포인터 가속/식별**: `IOKit.hid` (`IOHIDManager`로 연결 마우스 VendorID/ProductID 식별), `IOHIDSetAccelerationWithKey` (또는 macOS 14+ 시스템 마우스 가속 비활성화 설정 연계).
- **기존 자산 연계**: `Sources/ModivBrokers/InputSourceBroker.swift`(124줄, 수동 입력기 전환 + 전역 내추럴 스크롤 1개만 지원)을 `CGEventTap` 마우스 엔진 + `NSWorkspace`/`AX` 자동 입력기 규칙 엔진 + 커서 배지 오버레이로 전면 재구축.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `inputScript`(51줄)는 `defaults write`로 트랙패드와 마우스 전체 방향을 같이 뒤집는 쓸모없는 토글과 수동 입력기 버튼 2개뿐이었다.
- 한국 맥 커뮤니티(클리앙·맥쓰사) 및 글로벌 다국어/외장 마우스 유저가 맥북을 사자마자 무조건 깔아야 하는 **Input Source Pro + LinearMouse + Mos + Mac Mouse Fix** 4개 상주 데몬을 단일 `CGEventTap` 멀티플렉서로 통합해 입력 지연·충돌 없이 완결한다.

---

### 플래그십 12. 개발자 로컬 포트·프로세스·Docker/Git 실전 허브 (`modiv.devports` — DevOps Local Control Studio)

#### ① 대체 유료 상용 앱 및 흡수 오픈소스
- **대체 상용 앱**: **PortKiller / Portlivo / PortRadar** 유료 메뉴바 툴 ($9~$19), **OrbStack Pro** ($96/년 상업용 런타임의 제어/모니터링 UI 보완), **Tower/Fork** 경량 상태 확인
- **흡수 오픈소스**: **Sloth** (9,019 stars — 프로세스별 열린 파일·소켓 GUI), **LuLu** (13,954 stars — 아웃바운드 연결 가시화 패턴), **OrbStack** (9,712 stars), **Homebrew Services** GUI
- **연간 절감 비용**: **$9.00~$19.00** (+ 개발자 일일 터미널 `lsof`/`kill`/`docker ps`/`brew services` 반복 시간 대폭 절감)

#### ② 실제 맥 사용자가 열광하는 상용+오픈소스 킬러 기능 (7개)
1. **실시간 로컬 리스닝 포트 → 프로젝트·Git 브랜치 자동 매핑**: `localhost:3000`, `5173`, `8080`, `5432` 등 모든 활성 TCP/UDP 포트를 프로세스 CWD와 역추적해 **프로젝트 폴더명, 런타임(Node/Vite/Next/Python/Go/Rust/Postgres), 현재 Git 브랜치, CPU/RAM 점유**와 함께 카드 리스트로 즉시 표시.
2. **`EADDRINUSE` 포트 충돌 원클릭 안전 종료 & 빠른 브라우저 열기**: 좀비 개발 서버를 `SIGTERM` →(무응답 시) `SIGKILL` 2단계로 안전하게 정리하고, 원클릭 `http://localhost:<port>` 브라우저 열기·주소 복사·터미널/에디터 열기 지원.
3. **Docker / OrbStack 컨테이너 실시간 컨트롤 타워**: 실행·중지된 컨테이너와 Compose 스택을 그룹화해 CPU/RAM 사용량, 매핑 포트, 상태 배지를 표시하고 원클릭 Start/Stop/Restart/실시간 로그 테일(Streaming Log Viewer)/터미널 Shell 접속 제공(Docker Desktop/OrbStack 소켓 자동 감지).
4. **Homebrew 백그라운드 서비스 & `launchctl` 로컬 데몬 원클릭 토글**: PostgreSQL, Redis, MySQL, Nginx, Caddy 등 로컬 개발 DB/서비스의 기동 상태를 실시간 감시하고 1클릭 시작·중지·재시작.
5. **프로세스별 열린 소켓·파일·아웃바운드 연결 인스펙터 (Sloth + LuLu 경량 가시화)**: 특정 프로세스가 열고 있는 네트워크 소켓(원격 IP:포트, ESTABLISHED/LISTEN 상태)과 파일 디스크립터를 검색·필터링해 의심스러운 백그라운드 연결이나 파일 잠금 원인을 즉시 진단.
6. **로컬 활성 프로젝트 Git 상태 미니 대시보드**: 현재 포트가 떠 있거나 즐겨찾기한 로컬 저장소의 브랜치, 미커밋(Dirty) 파일 수, Ahead/Behind 상태를 한눈에 확인(무거운 풀 Git 클라이언트를 대체하는 게 아닌 빠른 상태·워크트리 전환 허브).
7. **개발 환경 진단 & 원클릭 정리 연동**: 현재 점유 포트 스냅샷과 함께, 디스크 정리(#3)의 Xcode/npm/Docker 캐시 회수로 원클릭 점프.

#### ③ macOS 네이티브 저수준 구현 API
- **포트·소켓·열린 파일 (무-서브프로세스 우선)**: `Darwin` `libproc` (`proc_listallpids`, `proc_pidinfo(PROC_PIDLISTFDS)`, `proc_pidfdinfo(PROC_PIDFDSOCKETINFO)`로 TCP/UDP 리스닝 및 ESTABLISHED 소켓을 `lsof` 스폰 없이 밀리초 단위로 직접 열거! `PROC_PIDVNODEPATHINFO`로 프로세스 CWD 직접 획득).
- **프로세스 안전 제어**: `kill(pid, SIGTERM)` → 비동기 대기 → 필요 시 `kill(pid, SIGKILL)` (현재 사용자 UID 소유 프로세스만 허용하는 소유권 가드 유지).
- **Docker/OrbStack 직접 통신**: Unix Domain Socket (`/var/run/docker.sock` 또는 `~/.orbstack/run/docker.sock`)에 `NWConnection`/POSIX 소켓으로 경량 HTTP-over-UDS 요청 (`/containers/json`, `/containers/{id}/start|stop|logs`) — `docker` CLI 폴링 오버헤드 제거 및 실패 시 CLI 안전 폴백.
- **Git & Homebrew**: `git status --porcelain=v2 --branch` 비동기 경량 호출(저장소 `.git/HEAD` `DispatchSource` 변경 감지 기반), `brew services list --json`.
- **기존 자산 연계**: `Sources/ModivBrokers/DevOpsBroker.swift`(217줄, `lsof` 파싱 및 단순 PID 종료 보유)를 `libproc` 네이티브 소켓 열거 + Docker/OrbStack UDS 클라이언트 + Homebrew Services 제어기로 고도화.

#### ④ 기존 Modiv 대비 압도적 차별화 포인트
- 기존 `devportsScript`(59줄)는 `lsof` 결과 줄만 나열하고 `modiv.gitcheat`, `modiv.dockerpad`, `modiv.devurls`가 각각 명령어 문자열만 복사하는 3개 토이 모듈로 쪼개져 있었다.
- `libproc` 네이티브 실시간 포트·소켓 열거 + Git 프로젝트 컨텍스트 매핑 + 실제 Docker/OrbStack 컨테이너 제어·라이브 로그 + Homebrew 서비스 토글을 하나의 프로 개발자 컨트롤 타워로 통합한다.

---

## 5. 과감한 제거 목록: 기존 60종 중 48종 전면 철거 명세

기존 Modiv의 60종 모듈은 **공식 16종 + 스타터 4종 + 확장 카탈로그 40종**으로 구성되어 있었다. 글로벌 딥리서치와 실제 코드 감사를 토대로, **플래그십 12종만 남기고 아래 48종을 공식 카탈로그에서 완전 제거**한다.

### 5.1 기존 공식(Official) 16종 중 제거·통폐합 대상 (4종)

| 제거 모듈 ID | 기존 구현 실태 (코드 감사 근거) | 제거·통폐합 사유 및 이관 위치 |
|---|---|---|
| `modiv.menubar` | 53줄 JS, 실제 아이콘 숨김 없이 화면 폭 숫자만 표시 | **플래그십 #5 (노치 허브·파일 선반)**의 Ice급 메뉴바 오버플로 관리 + 호스트 기본 메뉴바 필로 실기능 통합 후 단독 폐기 |
| `modiv.toggles` | 68줄 JS, 다크모드·숨김파일·데스크탑 토글 3개뿐 | 상용 앱 가치 전무. 호스트 전역 커맨드 팔레트(`Cmd+K`) 내장 시스템 액션으로 흡수하고 단독 모듈 폐기 |
| `modiv.transfer` | 57줄 JS, LAN IP 주소 문자열 출력 수준 | **플래그십 #5 (노치 허브·파일 선반)**의 AirDrop/LAN 원클릭 공유 액션으로 흡수(본격 크로스 OS 전송은 `LocalSend` 영역) |
| `modiv.aiquota` | 44줄 JS, 얇은 AI 토큰 한도 텍스트 표시 | 일반 맥 사용자 필수 12대 유틸리티가 아닌 특정 AI 헤비유저 니치. 공식 12종에서 제외하고 AI 스튜디오/커뮤니티 선택 플러그인으로 이관 |

### 5.2 기존 스타터(Starter) 4종 전면 제거 (4종)

| 제거 모듈 ID | 기존 명칭 | 제거·흡수 사유 |
|---|---|---|
| `modiv.devforge` | DevForge 개발자 변환기 (JSON·Base64·URL·UUID·Unix) | 브라우저·IDE 내장·DevToys로 대체되는 전형적 텍스트 변환 장난감. 공식 쇼케이스 품질 저하의 주범 |
| `modiv.pomodoro` | FocusPulse 집중 타이머 | 단순 카운트다운 토이 폐기 → **플래그십 #10 (캘린더·미팅바·집중 사운드스케이프)**의 Session+Endel급 딥워크 엔진으로 전면 재구축 |
| `modiv.colorlab` | ColorLab 색상·명암비 | 색상 계산 토이 폐기 → 실제 가치 있는 화면 스포이드는 **플래그십 #4 (스크린샷·OCR·미디어 최적화)**에, 색상 스와치는 **#1 (클립보드 프로)**에 흡수 |
| `modiv.quicknotes` | ScratchPad 볼트 메모 | Apple Notes·Obsidian·Craft·Raycast Notes 영역과 경쟁할 이유 없는 허접 메모장. 전면 삭제 |

### 5.3 기존 확장 카탈로그(Expanded Catalog) 40종 전면 제거 (40종)

| 분류 | 제거 대상 모듈 ID (전부 제거) | 개수 | 일괄 철거 근거 |
|---|---|---:|---|
| **개발자 토이** (`CatalogDeveloperModules.swift`) | `modiv.jwt`, `modiv.regex`, `modiv.cron`, `modiv.httpstatus`, `modiv.hashlab`, `modiv.sqlformat`, `modiv.diffcheck`, `modiv.chmod`, `modiv.ipsubnet`, `modiv.envmask` | 10종 | 100% 정적 JS 문자열 처리·치트시트. macOS 네이티브 API를 전혀 쓰지 않으며, 유료 결제·상시 설치 가치 0원 |
| **생산성 토이** (`CatalogProductivityModules.swift`) | `modiv.wordcount`, `modiv.caseconv`, `modiv.snippets`, `modiv.worldclock`, `modiv.countdown`, `modiv.stopwatch`, `modiv.quickcalc`, `modiv.unitconv`, `modiv.markdown`, `modiv.lineclean` | 10종 | Spotlight/계산기/웹페이지 1초 대체 토이(`worldclock`만 **#10** 타임존 슬라이더로, `snippets` 개념은 **#1** 핀보드로 흡수) |
| **보안·시스템 토이** (`CatalogSecuritySystemModules.swift`) | `modiv.passgen`, `modiv.totp`, `modiv.yamljson`, `modiv.slugify`, `modiv.timecalc`, `modiv.bandwidth`, `modiv.macshortcuts`, `modiv.gitcheat`, `modiv.dockerpad`, `modiv.devurls` | 10종 | 치트시트·명령 복사기·계산기류(`gitcheat`/`dockerpad`/`devurls`는 실전 제어가 가능한 **#12 개발자 로컬 허브**로 완전 대체; `passgen`/`totp`는 1Password/Apple Passwords 영역) |
| **디자인·미디어 토이** (`CatalogDesignMediaModules.swift`) | `modiv.sfsymbols`, `modiv.pxrem`, `modiv.aspect`, `modiv.palette`, `modiv.gradient`, `modiv.shadowlab`, `modiv.svgclean`, `modiv.lorem`, `modiv.screensize`, `modiv.fontscale` | 10종 | CSS/디자인 스니펫 생성기류. Figma/웹 도구로 충분하며 macOS 시스템 유틸리티 정체성과 무관 |

- **철거 총계**: `4 (Official) + 4 (Starter) + 40 (Catalog) = 정확히 48종 제거`.
- **생태계 보존 방침**: 제거된 48종은 공식 마켓플레이스와 번들에서 완전히 삭제하되, Modiv의 **AI 스튜디오 커스텀 플러그인 생성기**가 사용자가 원할 때 즉석으로 1회성 변환기·계산기 WASI/스크립트 플러그인을 생성해 쓸 수 있도록 플랫폼 정체성을 명확히 분리한다(**공식 12종 = 상용 앱 이상급 네이티브 하드웨어/OS 플래그십**, **커스텀/AI 스튜디오 = 개인화 미니 플러그인**).

---

## 6. 글로벌 인기 앱 중 의도적 비범위 (Non-Goals)

리서치 상위권에 올랐으나 Modiv의 경량 유틸리티 호스트 철학(`docs/PRD.md` 1.3절: 유휴 RAM <= 25 MB, 무-커널확장, 무-SIP 해제)에 비추어 **의도적으로 플래그십에서 제외한 카테고리**를 명시한다.

1. **비밀번호 관리자 (1Password, Bitwarden, Apple Passwords)**: 크로스플랫폼 암호화 동기화·브라우저 패스키 통합·외부 보안 감사가 본질이므로 대체 대상이 아니다(대신 `#1 클립보드 프로`가 이 앱들의 복사 항목을 자동 제외해 공존).
2. **풀스크린 창작·노트·미디어 스위트 (Cursor, Ulysses, Craft, Things 3, Affinity Suite, IINA, Screen Studio)**: 독립 워크스페이스 앱으로, 메뉴바/유틸리티 허브로 흡수하면 앱 정체성과 메모리 SLA가 붕괴한다.
3. **가상머신 & 컨테이너 하이퍼바이저 본체 (UTM, OrbStack 런타임)**: 리눅스 VM/컨테이너 엔진 자체를 구현하지 않고, `#12 개발자 로컬 허브`가 설치된 Docker/OrbStack 소켓을 직접 제어하는 컨트롤 플레인 역할에 집중한다.
4. **System Extension 기반 커널/패킷 차단 방화벽 (Little Snitch, LuLu 차단 엔진)**: `NEFilterDataProvider` 시스템 확장 승인·공증 복잡도와 네트워크 장애 리스크가 크므로 패킷 차단 대신 `#2`/`#12`에서 프로세스별 실시간 연결·대역폭·마이크/카메라 **가시화 및 경보**에 집중한다.
5. **SIP 해제 필수 타일링 매니저 (yabai 고급 기능)**: `docs/PRD.md`의 무-SIP 원칙에 따라 `#9`는 AeroSpace·Loop·Rectangle Pro 방식의 100% SIP 안전 API만 사용한다.

---

## 7. 아키텍트(`@architect`) 설계 전달 핵심 요구사항

`docs/FLAGSHIP-ARCHITECTURE.md` 작성 시 아래 리서치 도출 제약과 우선순위를 반영할 것을 권고한다.

1. **얇은 JS UITree 전면 탈피**: 공식 플래그십 12종은 `OfficialModules.swift`의 JS 스크립트 폼을 폐기하고, 각각 전용 **네이티브 SwiftUI 스튜디오 뷰**(`Sources/Modiv/Flagships/<Name>StudioView.swift`) + 전용 **저수준 네이티브 브로커**로 직결한다.
2. **백그라운드 상시 데몬 4대 축 멀티플렉싱 (메모리 <= 25 MB 사수)**:
   - 단일 `CGEventTap` 허브: `#6`(밝기/볼륨 키 라우팅) + `#9`(AltTab·Loop 트리거·스냅) + `#11`(마우스 스크롤 분리·관성 보간·측면 버튼)을 **하나의 이벤트 탭 파이프라인**으로 통합해 다중 앱 충돌과 입력 지연을 제거한다.
   - 단일 플로팅 오버레이/노치 윈도우 매니저: `#4`(캡처/핀/루페), `#5`(노치 허브·파일 선반·커스텀 HUD), `#9`(AltTab 스위처·Loop 래디얼·스냅 프리뷰), `#10`(풀스크린 미팅 알림), `#11`(커서 한영 배지)이 공통 `NSPanel` 레이어 규약을 공유한다.
   - 단일 저전력 텔레메트리·감시 스케줄러: `#2`(Mach/IOReport), `#3`(휴지통 Sentinel), `#8`(배터리/트리거), `#12`(`libproc`/Docker UDS)가 스튜디오가 닫혀 있을 때는 유휴 폴링을 최소화하고 활성 시에만 60fps/1Hz로 부스트한다.
   - 단일 TCC 권한 온보딩 & 안전 폴백: Accessibility, Screen Recording, Audio Capture, Calendar, Full Disk Access 권한을 각 플래그십 진입 시점에 정중히 요청하되, 미승인 상태에서도 크래시 없이 읽기/대체 모드로 우아하게 동작하도록 설계한다.
3. **비공개 API 격리 원칙**: `#2`(`IOReport`), `#6`(`IOAVService`), `#8`(`AppleSMC` 쓰기), `#5`(`MediaRemote`) 등 macOS 버전에 따라 변동 가능한 저수준 심볼은 별도 안전 어댑터에 격리하고, 심볼 부재 시 즉시 공개 API 폴백으로 전환한다.
4. **모듈화 및 디자인 규율**: 단일 파일 1,500줄 이내 권고(2,000줄 절대 초과 금지), 보더리스·Liquid Glass 5계층·무녹색 고대비(`DESIGN-STANDARD.md`) 및 이모지 0건 규칙을 12종 스튜디오 전부에 적용한다.
