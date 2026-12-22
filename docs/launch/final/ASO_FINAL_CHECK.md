# ASO_FINAL_CHECK — Sievly 메타데이터 최종 점검 (2026-12-22)

상태: 원고 완성. 발행·제출 없음. 원본: `launch/ASO_METADATA.md`, 수치 원본 `launch/aso_counts.json`.
검증 스크립트: `launch/verify_aso.py` (신규 — 이름 30·부제 30·키워드 100·프로모션 170·설명 4000 한도,
키워드 중복 토큰·공백 낭비, JSON 기록값과 실측값 대조). 기존 `launch/build_launch.py`도 같은 날 재실행해
`FAIL: none | locales: 11` 확인.

## 실행 증거 (2026-12-22, `python3 launch/verify_aso.py`, exit 0)

```
en-US    name 26/30 subtitle 25/30 keywords  85/100
es-MX    name 24/30 subtitle 25/30 keywords  90/100
pt-BR    name 23/30 subtitle 24/30 keywords  85/100
fr-FR    name 25/30 subtitle 24/30 keywords  86/100
ar-SA    name 25/30 subtitle 16/30 keywords  89/100
zh-Hans  name 12/30 subtitle  8/30 keywords  87/100
zh-Hant  name 12/30 subtitle  8/30 keywords  88/100
vi       name 29/30 subtitle 20/30 keywords  84/100
ko       name 15/30 subtitle 13/30 keywords  88/100
ru       name 26/30 subtitle 26/30 keywords  89/100
ja       name 19/30 subtitle 11/30 keywords  39/100
promo 155/170 (en) · 80/170 (ko) · 70/170 (ja)
description 1254/4000 (en) · 634/4000 (ko) · 535/4000 (ja)
locales: 11 | FAIL: none
```
원출력 파일: `launch/final/aso_verify_output.txt`.

## 이번 점검에서 고친 것 (문서 표기 ≠ 실측)

- `ASO_METADATA.md` 표의 이름 자수가 11로케일 전부 실측보다 2자 적게 적혀 있었음
  (예: en-US 24→26, vi 27→29). 실측값으로 전부 정정. 한도 초과는 원래도 없었음.
- en 프로모션 텍스트 표기 157자 → 실측 155자로 정정.
- ja 설명문의 깨진 문자(スクリーン�ョット) → スクリーンショット로 정정.
- 과제 표기는 "10로케일"이나 실제 자산은 미국 색인 10(en-US+보조 9) + ja 별도 = 11로케일.
  11개 전부 검증했다.

## 판정

- 이름·부제·키워드·프로모션·설명 전부 한도 내, 키워드 중복 토큰 0, 공백 낭비 0.
- 경쟁사명·상표·"free" 남용 없음 (zh-Hans 키워드의 free는 "free up space" 구의 일부).
- 남은 제출 전 게이트(원고 밖): 상표 검색 확정, 실제 UI 캡처 대조, 개인정보/지원 URL 라이브 확인.
  `REVIEW_NOTES.md` §6 체크리스트와 동일 — 이 문서에서 완료로 표시하지 않는다.
