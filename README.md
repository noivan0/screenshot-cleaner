# Screenshot Cleaner — 유틸리티 앱 1호 (스크린샷 정리·검색)

MVP 스펙: `../MVP_SPEC.md` · 기획안: `../PLAN.md`

## 이 앱이 하는 일

- 사진첩에서 **스크린샷만** 모아 보여준다 (PhotoKit, 온디바이스)
- 스와이프로 **삭제 / 보관** 분류, 일괄 삭제 (정리 모드)
- 온디바이스 OCR(Vision)로 스크린샷 속 텍스트 **검색** (한국어+영어)
- "스크린샷 N장이 X MB 차지 중" 용량 표시

## 하지 않는 일 (의도적으로)

- 계정, 서버, 광고 SDK, 분석 SDK 없음 → 개인정보 라벨 **Data Not Collected**
- 주간 구독 없음. Pro는 **연 ₩29,000 / 평생 ₩49,000** 하이브리드만 있다
- 무료 범위: 분류·삭제 전부, OCR 검색 **월 20회**

## 프로젝트 구조

```
ScreenshotCleaner.xcodeproj/     Xcode 프로젝트 (xcodebuild 빌드 가능)
ScreenshotCleaner/
  ScreenshotCleanerApp.swift     진입점 (@main)
  Models/
    ScreenshotItem.swift         스크린샷 1장 (PHAsset 래퍼)
    ScreenshotCategory.swift     목적별 분류 (영수증/티켓/코드/채팅/기타, 키워드 판정)
  Services/
    PhotoLibraryService.swift    권한·목록·썸네일·삭제·보관·용량 합계
    OCRService.swift             Vision OCR + 샌드박스 캐시 + 색인
    StoreService.swift           StoreKit 2 (연간/평생 상품 ID 정의, 스토어 없이도 컴파일)
    UsageLimits.swift            무료 OCR 월 20회 추적 (UserDefaults)
  Views/
    ContentView.swift            탭 (보관함/검색/설정)
    LibraryView.swift            그리드 + 필터 + 일괄 삭제
    ReviewView.swift             정리 모드 (스와이프 분류 카드)
    SearchView.swift             OCR 텍스트 검색
    ScreenshotDetailView.swift   상세 (원본 + OCR 텍스트 + 삭제/보관)
    PaywallView.swift            Pro 페이월 (연/평생)
    SettingsView.swift           설정 (Pro 상태·용량·개인정보·복원)
    Components/ScreenshotCell.swift
  Resources/
    Info.plist                   사진첩 접근 문구 등
    PrivacyInfo.xcprivacy        수집 데이터 없음 선언
    Localizable.xcstrings        한국어+영어 (90개 키)
    Assets.xcassets/             AppIcon(플레이스홀더 모티프)·AccentColor #FF7A00
.github/workflows/ios-build.yml  GitHub Actions — 시뮬레이터 빌드 (서명 없음)
tools/generate_project.py        project.pbxproj 재생성 스크립트
```

## 로컬에서 빌드하려면 (Mac 필요)

```sh
# 시뮬레이터 빌드 (서명 없이)
xcodebuild -project ScreenshotCleaner.xcodeproj \
  -scheme ScreenshotCleaner -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO build
```

이 환경(Linux VM)에는 Mac·Xcode가 없어 로컬 빌드는 검증하지 못했다.
대신 파일 구조·plist·JSON·YAML·pbxproj 참조 무결성은 정적 검증했다 (아래 검증 항목 참조).

## CI 연결 방법 (나중에 GitHub 레포를 만들면)

1. GitHub에서 새 레포를 만든다 (공개면 macOS 러너 무료·무제한,
   비공개면 Free 플랜 월 약 193 macOS분까지 무료).
2. 이 `app-1/` 폴더 **내용물 전체**를 레포 루트에 올린다
   (`.github/workflows/ios-build.yml`이 레포 루트 기준 경로라서,
   폴더 자체를 통째로 올리면 워크플로우가 동작하지 않는다).
   ```sh
   cd app-1
   git init && git add -A && git commit -m "Screenshot Cleaner MVP"
   git remote add origin <레포 URL>
   git push -u origin main
   ```
3. `main`에 푸시하거나 Actions 탭에서 **Run workflow**를 누르면
   `macos-latest` 러너가 시뮬레이터 빌드를 돌린다.
4. 비용 절약: 트리거가 main 푸시 + 수동 실행만이라, 작업 브랜치 푸시는
   빌드를 소모하지 않는다. 동시에 실행 중인 이전 빌드는 자동 취소된다.

## 출시 전 남은 일 ($99 결정 이후)

- [ ] Apple Developer Program 가입 (연 $99) + Small Business Program 가입 (수수료 15%)
- [ ] App Store Connect에 StoreKit 상품 2개 등록
      (`com.kimdoosi.screenshotcleaner.pro.yearly` /
      `com.kimdoosi.screenshotcleaner.pro.lifetime`)
- [ ] 서명 워크플로우 추가 (App Store Connect API 키로 자동 서명,
      `xcodebuild -exportArchive` + TestFlight 업로드)
- [ ] AppIcon 최종 교체 (지금은 플레이스홀더 모티프)
- [ ] 개인정보처리방침 페이지 게시 (스토어 제출 필수) + 스토어 메타데이터 현지화 (한국어·영어 먼저)
- [ ] 실기기 TestFlight 테스트 (시뮬레이터 빌드만으로는 사진첩·OCR 실측 불가)

## 정적 검증 (이 환경에서 한 것 / 못 한 것)

한 것:
- `Localizable.xcstrings` JSON 유효성 + Swift에서 쓰는 로컬라이즈 키 90개 전수 대조
- `Info.plist`·`PrivacyInfo.xcprivacy` plist 파싱
- `ios-build.yml` YAML 파싱
- `project.pbxproj` 구조 검사: 중괄호 균형, 참조 ID 전수 존재,
  Sources/Resources 페이즈에 파일 20개 전부 포함, 디스크 파일 존재 확인
- Swift 파일 괄호 균형 검사

못 한 것 (Mac·Xcode 없음):
- `xcodebuild` 빌드 (시뮬레이터 빌드 미검증 — CI에서 첫 실행 시 확인 필요)
- Swift 컴파일 (swiftc 없음)
- 앱 실행·사진첩·OCR 실측
