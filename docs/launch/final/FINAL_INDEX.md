# FINAL_INDEX — Sievly 출시 자산 최종본 목록 (2026-12-22)

상태: 전부 원고 완성. 발행·게시·제출·영상 생성 없음.

| # | 자산 | 파일 | 검증 |
|---|---|---|---|
| ① | ASO 메타데이터 최종 점검 | `launch/final/ASO_FINAL_CHECK.md` (+원출력 `aso_verify_output.txt`, 스크립트 `launch/verify_aso.py`) | 11로케일(이름≤29/30·부제≤26/30·키워드≤90/100), 프로모션 en 155/170, 설명 en 1254/4000, FAIL none, exit 0 |
| ② | 심사 노트 최종본 | `launch/final/REVIEW_NOTES_FINAL.md` | 데모 계정 불필요 사유·IAP 상품별 심사 메모·권한 사유 문구 포함 |
| ③ | 피처드 노미네이션 답안 (en) | `launch/final/FEATURED_NOMINATION_FINAL.md` | 대괄호 3곳(접근성 실측·Why now·링크)은 제출 시 실제 사실로 교체 |
| ④ | SEO 가이드 첫 10편 | `launch/seo/01-*.md` ~ `10-*.md` (스크립트 `launch/verify_seo.py`) | 10편, 편당 679~860단어, 첫 줄 고객 질문 후킹, 내부링크 편당 4개(전부 1~10편 상호 연결), 앱 링크 자리표시자 `ct=guide-<slug>` 명시, 내부 용어 0, FAIL none |
| ⑤ | 쇼츠 1호 제작 브리프 | `launch/final/SHORTS_01_BRIEF_FINAL.md` | muse-video §0 게이트: 소스·스토리·기획→컷 5개 스토리보드(세트·카메라·조명·인물 고정·초 단위 행동·오디오·부정 프롬프트)→검수 게이트. 생성 안 함 |

## 원본 파일 정정 (같은 작업에서 반영)

- `launch/ASO_METADATA.md`: 이름 자수 표기 11로케일 정정(실측 대비 -2자), en 프로모션 157→155자,
  ja 설명문 깨진 문자 정정.
- `launch/REVIEW_NOTES.md`: "WHAT SIFT IS" → "WHAT SIEVLY IS".

## SEO 10편 구성

1~3편은 `SEO_SAMPLE_3.md` 검수본(질문 후킹 첫 줄 추가, 내부링크 경로화, 자리표시자 형식 통일,
"Tested on iOS 17" 미검증 표기를 실기기 확인 전제 문구로 교체). 4~10편 신규:
저장공간 부족 / 영수증 찾기 / Face ID 금고 / 비슷한 사진 / 탑승권 찾기 / 금고 소실 신뢰 / 스크린샷 일괄 삭제.
전편 공통 틀: 질문 후킹 → 직접답 → 비교표 → 기본 기능 방법 → 기본 기능이 멈추는 지점 →
Sievly 방법 → 안전 체크 → FAQ 4 → CTA 1회(자리표시자) → Related guides.

## 남은 게이트 (원고 밖, 미완료 명시)

상표 검색 확정, 실제 UI 캡처 대조, PrivacyInfo 대조, 개인정보/지원 URL 라이브 확인,
EU DSA 선언, Xcode 26 SDK 빌드, SEO·쇼츠 발행은 출시 신호 + App Store 링크 확정 후.
