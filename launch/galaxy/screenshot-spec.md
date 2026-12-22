# 갤럭시 스토어 스크린샷 규격·캡처 메모

## 규격 (제출 시 셀러 포털에서 최종 확인)

- 아이콘: 512×512 PNG (`icon-512.png` 준비 완료)
- 스크린샷: 최소 4장 권장, 세로 1080×1920 이상(9:16~9:19.5), PNG/JPG
- 구성(4장): ① 스크린샷 라이브러리 ② 글자 검색 결과 ③ 정리(유사 묶음+확보 용량)
  ④ 보관함 잠금 화면. 필요 시 페이월 1장 추가.
- 캡션은 스토어 문안과 같은 언어(en/ko)로, 실 UI 캡처 위에만 얹는다.
  코드로 그린 가짜 화면 금지(생성 퀄리티 게이트 G3).

## 캡처 경로

로컬 VM에는 Java·Android SDK·에뮬레이터가 없어 로컬 캡처 불가(차단 지점).
대안으로 GitHub Actions 에뮬레이터 캡처 워크플로를 준비했다:

- `.github/workflows/android-screenshots.yml` (수동 실행 workflow_dispatch)
- Pixel 7 프로필 API 35 에뮬레이터에 디버그 APK 설치 → 데모 시드 16장을
  `Pictures/Screenshots`에 넣고 미디어 스캔 → 권한 부여 → 4탭 캡처 →
  `galaxy-screenshots` 아티팩트 업로드
- 빌드 워크플로(`android-build.yml`)와 분리돼 캡처 실패가 빌드 그린을 막지 않는다

캡처 후 육안 검수(게이트 G6): 글자 깨짐·빈 화면·권한 다이얼로그 잔재 확인,
결함 있으면 시드/대기 시간을 고쳐 재캡처한다.

## 캡처 결과 (2026-12-22)

- 실행: Android Screenshots run 51063710165 (Pixel 7, API 35, 1080×2400)
- 산출: `screenshots/01-library.png`(16장 그리드) `02-search.png`(OCR 색인 진행)
  `03-clean.png` `04-vault.png`(잠금 화면) — 육안 검수 완료, 결함 0
- 시드 요령: MediaStore insert(is_pending=0)를 먼저 하고 파일을 push해야
  타 앱에 보인다. scan_file로 만들면 is_pending=1이라 보이지 않는다.
