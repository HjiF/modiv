# Modiv 디자인 시스템 (DESIGN_SYSTEM)

- **계승 기준**: `mac-workspace`(FrameDeck)의 Liquid Glass 5계층·보더리스 공간 위계 및 `vera-studio/src/core/hub/DESIGN-STANDARD.md`
- **적용 대상**: Modiv 호스트 앱(`Modiv.app`), 선언적 네이티브 UI 리컨실러 9종 프리미티브, 메뉴바 필·팝오버, 메인 허브, 커맨드 팔레트, 자가 제거 시트

---

## 1. 양보하지 않는 원칙

1. **이모지 절대 금지**: UI 크롬, 아이콘, 라벨, 상태 배지, 알림, 문서, 로그에 이모지 및 컬러 그림문자 사용을 원천 금지한다(`DesignLintTests`에서 `Sources/`, `docs/`, `rust/` 전수 자동 검사). 단, 사용자가 클립보드에 복사한 실제 텍스트 데이터는 훼손하지 않는다.
2. **보더리스(Borderless)**: 카드·행·입력·패널을 장식선(`border`, `stroke`, 헤어라인)으로 가두지 않는다. 면의 명도 차, 여백, 타이포그래피, 선택 면, 절제된 깊이로만 영역을 구분한다.
3. **단일 아이콘 체계**: 시스템 **SF Symbols**(`Glyph` 래퍼 + 폴백)와 `NSWorkspace` 설치 앱 아이콘(`AppGlyph` 캐시)만 사용한다.
4. **Zero-WebView 네이티브 일관성**: 모든 플러그인은 HTML/CSS 대신 선언적 9종 프리미티브 트리만 반환하며, 호스트 `NativeReconciler`가 Modiv DS 토큰으로 직접 렌더링한다.
5. **고정 폭 숫자 및 한글 조판**: RAM(MB), Fuel, 지연(ms), 잔여 바이트, 시각 등 수시로 변하는 수치는 반드시 `.monospacedDigit()`를 적용해 열 흔들림을 차단한다.

---

## 2. 디자인 토큰 (M)

| 범주 | 토큰 역할 | 기준 값 / 규칙 |
|---|---|---|
| **색상** | 강조(Accent) | 시스템 파랑(주 행동·선택), 상태: 초록(정상/0-Byte), 주황(제한 모드/주의), 빨강(위험/삭제) |
| **색상** | 표면 명도 | 라이트/다크 자동 대응, 카드 안 카드 중첩 금지 |
| **타이포** | 서체 | macOS 시스템 산세리프(한글 Apple SD Gothic Neo / 영문 SF Pro), 코드·해시·수치는 모노스페이스/고정폭 숫자 |
| **간격** | 여백 스케일 | `4 / 8 / 12 / 16 / 20 / 26 pt` (허브 좌우 26pt, 내부 12pt, 좁은 모드 16pt) |
| **반경** | 모서리 반경 | 워크스페이스 `28 pt`, 타일/카드 `16 pt`, 팝오버 `20 pt`, 필/버튼 `10~12 pt` |
| **치수** | 창 규격 | 메인 허브 `1280x800` (최소 `940x620`), 메뉴바 팝오버 `376x590`, 메뉴바 필 `34 pt` (인라인 배지 포함 `<= 82 pt`) |

---

## 3. Liquid Glass 5계층 (`Crystal`)

FrameDeck(`Glass.swift`)의 5계층 재질 체계를 계승한다.

| 계층 | 용도 | macOS 26/27 | macOS 14/15 폴백 | 메모리 절약 / 투명도 줄이기 |
|---|---|---|---|---|
| `.workspace` | 메인 허브 Refraction 캔버스 배경 | `.glassEffect` + OpticalGroup | 시스템 윈도우 소재 | 단색/저비용 그라데이션 고정 배경 |
| `.tile` | 모듈 카드, VaultClip 분할 패널 | 투명도 높은 내부 유리 | `.thinMaterial` | 불투명 명도 차 서피스 |
| `.floating` | 메뉴바 팝오버, 노치 선반 | `.glassEffect` 플로팅 | `.regularMaterial` | 고대비 불투명 패널 |
| `.command` | `Cmd+K` 통합 커맨드 팔레트 | `.glassEffect` 강조 | `.ultraThickMaterial` | 불투명 다크/라이트 서피스 |
| `.miniature` | 상태 필, 인라인 배지, 칩 | 경량 반투명 필 | `.ultraThinMaterial` | 단색 틴트 필 |

---

## 4. 4계층 통합 서피스 (Unified Surfaces)

1. **어댑티브 단일 메뉴바 필 (`menubar_pill`)**: 기본 34pt 마스터 아이콘 1개 + 선택적 인라인 배지(총 폭 82pt 이내). 클릭 시 `376x590` Liquid Glass 팝오버 호출.
2. **메인 허브 (`hub`)**: `1280x800` 투명 타이틀바 창 — 내 모듈(VaultClip 라이브 분할 워크스페이스), 스토어(안전성 스코어카드 + 16종 카탈로그), 볼트 감사(실측 바이트·0-Byte 영수증), 환경설정(자가 완전 제거 시트 포함).
3. **통합 커맨드 팔레트 (`command_bar`)**: `Cmd+K` 즉시 호출, 방향키·Enter·Esc 완결 키보드 제어.
4. **다이나믹 노치 및 플로팅 선반 (`notch_shelf` / `hud`)**: 파일 드롭 선반 및 비침습적 상태 HUD.

---

## 5. 선언적 네이티브 UI 9종 프리미티브

플러그인(`ModivCore.UINode`)은 아래 9종 프리미티브와 컨테이너(`vstack`, `hstack`, `section`, `scroll`)로 UI를 선언한다.

1. `menuBarPill`: 메뉴바 아이콘·인라인 배지 상태
2. `toggleSwitch`: 이진 설정 스위치 (예: Pure Paste, Restricted Mode)
3. `smoothSlider`: 연속 값 조절 슬라이더 (밝기, 볼륨 등)
4. `commandList`: 키보드 탐색 가능 항목 목록 (출처 앱 아이콘, HEX 색상 칩, 고정 배지, 시각)
5. `thumbnailGrid`: 이미지/창 썸네일 격자
6. `markdownDetail`: 선택 항목 리치 프리뷰 및 메타데이터 상세
7. `preferenceForm`: 매니페스트 기반 자동 환경설정 폼
8. `notchCard`: 노치·플로팅 선반 카드
9. `dropShelfZone`: 드래그 앤 드롭 파일 보관 영역

---

## 6. 브랜드 마크 및 1px 검증 기준

- **ModivMark**: 3개의 모듈이 기하학적으로 결합된 Modiv 고유 청색 마크(도구 막대 및 `1024px` 앱 아이콘 `ModivAppIcon` 공유).
- **1px 시각 검수 게이트**: `Modiv --screens <outDir>`로 `NSHostingView.cacheDisplay` 기반 결정론적 7종 PNG(`ds-showcase.png`, `hub-light.png`, `hub-dark.png`, `popover-light.png`, `popover-dark.png`, `palette-light.png`, `vault-audit.png`)를 생성해 다음 항목을 전수 육안 검수한다.
  - 텍스트 잘림·겹침·말줄임 오작동 없음
  - 라이트/다크 명암비 확보 및 장식 `border`/`stroke` 0건
  - 이모지 0건, 고정 폭 숫자 열 정렬, 1px 오차 없음
