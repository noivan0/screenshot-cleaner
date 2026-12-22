# 갤럭시 스토어 등록 자산 (Sievly Android)

상태: 준비 완료, **실제 제출은 하지 않음** (사용자 승인 후).
개발자 등록 무료, 수익 배분 개발자 80%, APK/AAB 제출.

## 파일

- `description-en.md` / `description-ko.md` — 스토어 설명문 (제목·짧은 설명·긴 설명·키워드)
- `privacy.md` — 개인정보 문안 (데이터 수집 0, 권한 사유)
- `screenshot-spec.md` — 스크린샷 규격 + 캡처 절차/차단 지점
- `icon-512.png` — 스토어 아이콘 512×512 (매트 황동 체, iOS 확정 아이콘과 동일)

## 제출 전 체크 (사용자 단계 포함)

1. 갤럭시 스토어 셀러 포털 개발자 등록 (무료, 본인인증은 사용자 단계)
2. 릴리스 서명 키 생성·보관 (키스토어는 레포에 넣지 않는다)
3. Samsung IAP 상품 등록: `com.kimdoosi.sievly.pro.lifetime` ₩49,000 /
   `com.kimdoosi.sievly.pro.yearly` ₩29,000 → `data/Billing.kt` 구현 교체
4. AAB 빌드(`./gradlew bundleRelease`) + 스크린샷 업로드 + 심사 제출
