# Sievly Android (갤럭시 스토어)

iOS판과 동일한 3축: **찾기**(ML Kit 온디바이스 OCR, 한국어+영어, 무료 무제한) →
**비우기**(dHash 유사·중복·큰 파일, 삭제 월 50장 무료) →
**보관**(AES-256-GCM 금고 + 생체인증, 무료 10장).
Pro 평생 $39.99(₩49,000) / 연간 $19.99(₩29,000), 주간 구독 없음.
데이터 수집 0 — 매니페스트에 INTERNET 권한이 없고 ML Kit 모델은 APK에 번들된다.

## 구조

- Kotlin + Jetpack Compose (Material 3), minSdk 26 / targetSdk 35
- `core/PureLogic.kt` — iOS `PureLogic.swift`와 판정 1:1 (한도·dHash·클러스터링·분류·검색)
- `data/` — MediaStore 조회, ML Kit OCR + 색인, 중복 엔진, 금고(AndroidKeyStore), 사용량, 과금 경계
- `ui/` — 디자인 시스템(DESIGN_SYSTEM.md 동일 색·타이포·간격) 기반 4탭 + 상세·페이월·설정
- 삭제는 API 30+ 시스템 휴지통 요청(30일 보관), 확인 전에는 아무것도 지워지지 않는다

## 과금 상태

갤럭시 스토어 IAP 연동 전 단계다. `data/Billing.kt`의 인터페이스·상품 ID만
확정했고 실제 결제는 만들지 않았다(허위 결제 금지). 페이월 CTA는 정직한
안내만 띄운다. 출시 시 Samsung IAP SDK 구현으로 교체한다.

## 빌드

```bash
./gradlew testDebugUnitTest assembleDebug
```

CI: `.github/workflows/android-build.yml` (단위테스트 + APK 아티팩트).
스토어 자산: `launch/galaxy/` (설명문 en/ko, 개인정보 문안, 스크린샷 규격).
실제 스토어 제출은 하지 않는다 — 준비·빌드까지.
