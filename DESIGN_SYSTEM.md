# Sievly 디자인 시스템 (2026-12-19 전면 재작업)

기준: 스토어 상위 유틸리티(Files·Things·Craft급 절제) 옆에 놔도 안 꿀리는가.
원칙: 시스템 컴포넌트 우선, 액센트 1개 예산, 장식 금지, 정보 위계로만 말한다.

## 근본 원인 기록 (재발 방지)
- 레터박스+거대 타이포+겹침의 단일 원인: Info.plist에 `UILaunchScreen`이 없어
  iOS가 앱을 320×568 호환 모드로 실행, 420pt 폭으로 스케일업됨.
  → `UILaunchScreen{UIColorName: LaunchBackground}` 추가, validate_app1.py가 강제.
- 캡처 기기 미고정: 이름 정렬 마지막 = iPhone Air(1260×2736)가 뽑혔다.
  → screenshots.yml이 1290×2796 기기(iPhone 16 Plus 등)를 명시 선택·생성하고
  상태바 9:41·라이트 모드·en 로케일·Dynamic Type Large를 고정한다.

## 색 — 액센트 1개 예산 (면적 10% 상한)
| 역할 | 라이트 | 다크 | 대비 (실측) |
|---|---|---|---|
| accent (텍스트·아이콘·선택) | #C2410C | #F08A4B | 흰 배경 5.18:1 / 검정 7.9:1 |
| accentFill (채운 버튼 배경, 흰 글자) | #C2410C | #C2410C | 흰 글자 5.18:1 |
| accentTint (선택 칩·아이콘 배경) | #FFF3E8 | rgba(194,65,12,.22) | accent 글자 4.74:1 |
| ink (본문) | #1C1C1E | #FFFFFF | 17.01:1 |
| secondary (보조 본문) | #636366 | #AEAEB2 | 흰 5.99:1 / 그룹배경 5.37:1 |
| tertiary (장식·큰 글자만) | #8E8E93 | #8E8E93 | 3.26:1 — 본문 금지 |
| background | systemGroupedBackground #F2F2F7 | #000000 | ink 15.25:1 |
| card | secondarySystemGroupedBackground #FFFFFF | #1C1C1E | — |
| destructive | #D70015 | #FF453A | 흰 5.38:1 |
| success (보관 표시, 최소 사용) | #248A3D | #30D158 | 흰 4.40:1 — 큰 아이콘만 |

구 액센트 #FF7A00은 흰 배경 2.61:1로 본문·버튼 모두 부적합해 폐기.
색만으로 정보 전달 금지: 선택=링+체크, 보관=북마크 아이콘, 삭제=휴지통 아이콘 병행.

## 타이포 — HIG 텍스트 스타일 (Dynamic Type 추종, 고정 pt 금지)
| 역할 | 스타일 | Large 기준 |
|---|---|---|
| 화면 제목 | largeTitle bold (네비게이션) | 34 |
| 페이월 제목 | title bold | 28 |
| 섹션 제목 | title3 semibold | 20 |
| 카드 제목·행 제목 | headline | 17 semibold |
| 본문 | body | 17 |
| 보조 본문·칩 | subheadline | 15 |
| 캡션·메타 | footnote | 13 |
| 배지 | caption semibold | 12 |
숫자(용량·가격)는 monospacedDigit. 자간은 시스템 기본(한글 -6% 규칙은 카드뉴스용, 앱은 SF 기본).

## 간격 — 8pt 스케일 (4는 하프 스텝)
4 아이콘-라벨 / 8 관련 요소 / 12 카드 내부 행 / 16 화면 여백·카드 패딩 /
24 섹션 간 / 32 큰 블록 간. 화면 좌우 여백 16, 그리드 간격 8, 카드 패딩 16.

## 컴포넌트 규격
- 카드: radius 16, card 배경, hairline 테두리(separator 0.5pt), 그림자 없음.
- 썸네일 셀: radius 14, hairline 테두리, 캡션(분류 footnote semibold + 날짜 caption secondary).
  선택: accent 링 2.5pt + 우상단 체크 배지(흰 원+accent 체크). 보관: 좌상단 북마크 배지.
- 칩: 높이 32, 좌우 패딩 12, subheadline medium. 선택=accentTint 배경+accent 글자+hairline accent,
  비선택=card 배경+secondary 글자. 채운 오렌지 칩 금지(액센트 예산).
- 주요 버튼: 높이 50, radius 14, accentFill, headline 흰 글자. 보조: card 배경+ink 글자+hairline.
- 탭바: 시스템 탭바 + accent 틴트. 커스텀 탭바 금지.
- 빈 상태·권한: ContentUnavailableView (아이콘+제목+설명+행동 1개).
- 목록: insetGrouped, 행 아이콘은 accentTint 둥근 사각형(30pt, radius 8) + accent 심볼.
  무지개 아이콘 금지.
- 페이월: 플랜 카드 선택형(라디오 링), CTA는 하단 고정(safeAreaInset), 가격은 스토어 실가격만.

## 데모 시드 이미지
실사 생성 이미지 16장(`app/DemoSeedAssets/*.jpg`, 원본 `launch/demo-seed-src/`).
앱 번들·pbxproj에 넣지 않는다 — screenshots.yml이 시뮬레이터 .app에 복사하는
DEBUG 캡처 경로에서만 쓰이고, 릴리스 번들에는 존재하지 않는다.
스크린샷처럼 보이게 상태바·문서 시트·말풍선 크롬을 렌더링으로 얹되,
사진 자체는 실사 질감을 유지한다. 읽히는 가짜 글자 금지(크롬 텍스트만 실제 글자).
