# REVIEW_NOTES_FINAL — Sievly 심사 제출 원고 최종본 (2026-12-22)

상태: 원고 완성. 제출 없음. 원본 `launch/REVIEW_NOTES.md`에서 오타(WHAT SIFT IS→SIEVLY) 정정 후
데모 계정 불필요 사유·IAP 심사 메모·권한 사유를 제출 양식 단위로 분리해 확정했다.

## 1. App Review Notes (en — Connect에 그대로 붙여넣기)

```
Hello, and thank you for reviewing Sievly.

WHAT SIEVLY IS
Sievly combines three things that existing apps do separately: (1) search the text inside
your screenshots, (2) review and clear duplicate/similar photos and large files, and
(3) keep private photos in an on-device encrypted vault. The first screen leads with
search, not deletion.

NO DEMO ACCOUNT IS NEEDED — AND WHY
Sievly has no accounts at all: no sign-up, no sign-in, no server. Every feature is
reachable immediately after granting photo access, so there are no credentials to provide.
If the review device has few screenshots, taking one screenshot of any text screen is
enough to test search end to end (steps below).

HOW IT DIFFERS FROM GENERIC PHOTO CLEANERS (Guideline 4.3)
- Search-first: on-device text recognition makes screenshots searchable by their words
  (receipts, addresses, booking codes). This is the core feature and is free and unlimited.
- No automatic deletion: every photo passes through a review queue the user confirms
  item by item. Favorites are protected by default. Deletion uses the system photo
  library, so items remain recoverable in Recently Deleted for 30 days.
- Vault with zero-loss design: a photo is copied into the vault, the copy is verified,
  and only then may the user choose to remove the original. Export back to the library
  is always available.
- No account, no server, no ads, no analytics or tracking SDKs.
  Privacy label: Data Not Collected.
- No weekly subscription. Pro is a one-time lifetime purchase ($39.99), with an optional
  yearly plan ($19.99/year). Prices, period, renewal terms, Restore, Terms, and Privacy
  links are all on the paywall; the close button is visible immediately.

HOW TO TEST
1. Grant photo access (full or limited both work; limited shows guidance).
2. Search tab: type a word that appears in any screenshot on the device — matching
   screenshots appear with the matched line highlighted. If the device has no
   screenshots, take one of any text screen and search a word from it.
3. Clean tab: duplicate/similar groups and large files are listed. Select items, open
   the review queue, confirm — the system deletion prompt appears. Nothing is deleted
   without this confirmation.
4. Vault tab: unlock with Face ID or passcode, add a photo, confirm the verified copy,
   then optionally remove the original. Export returns it to the library.
5. Paywall: reachable from Settings and when a free limit is reached (50 deletions/month,
   10 vault photos). Restore Purchases is in Settings and on the paywall.

PERMISSIONS AND WHY EACH IS REQUESTED
- Photo library (read/write): required to index screenshot text for search, group
  duplicate/similar photos, delete only the items the user confirms, and copy photos
  into the vault. All processing is on-device; nothing is uploaded.
- Face ID: used only to unlock the vault. The device passcode is the fallback.
No other permissions are requested. The app makes no network calls for user data.

IN-APP PURCHASES
- Sievly Pro Lifetime (com.kimdoosi.sievly.pro.lifetime, non-consumable, $39.99):
  removes the monthly deletion limit and the vault photo limit.
- Sievly Pro Yearly (com.kimdoosi.sievly.pro.yearly, auto-renewable, $19.99/year):
  same unlock, for users who prefer a yearly plan.
Search is free and unlimited without any purchase. The free plan includes 50 deletions
per month and 10 vault photos, so every feature can be reviewed without buying.
The paywall shows price, period, and renewal terms next to the purchase button, with
Restore, Terms, and Privacy links, and a close button visible immediately. The purchase
button stays disabled until products load — no fallback prices are shown.

Thank you for your time.
```

## 2. IAP 심사 메모 (상품별, Connect IAP 심사 노트란)

- Lifetime: "One-time purchase that removes the free limits (50 deletions/month,
  10 vault photos). Search is free and unlimited for all users. No subscription."
- Yearly: "Auto-renewable yearly plan with the same unlock as the lifetime purchase,
  offered as an alternative. Renewal terms, Restore, Terms, and Privacy are shown on
  the paywall before purchase. There is no weekly plan."
- 첫 IAP는 앱 버전과 함께 제출. Family Sharing(평생 상품)은 선택 사항 — 제출 시 결정.

## 3. 권한 사유 문구 (Info.plist 사용 설명과 일치시킬 것)

- 사진 라이브러리: "Sievly searches the words inside your screenshots, groups similar
  photos, and copies photos into your vault — all on your device. Nothing is uploaded."
- Face ID: "Face ID unlocks your Sievly vault. Only you can open it."
- 그 외 권한 요청 없음. 카메라·위치·연락처·알림 미사용.

## 4. 연령등급·수출규정·개인정보 라벨 답안 (원본 유지, 재확인)

- 연령등급: 폭력·성적 콘텐츠·욕설·도박·의료·약물·공포·UGC·메시징·웹 브라우징 전부 없음 → 예상 4+.
  제출 시 Connect 문항으로 확정한다.
- 수출규정: `ITSAppUsesNonExemptEncryption=false` (Info.plist 설정됨). OS 표준 암호
  (CryptoKit AES-GCM, Keychain)만 사용 → 면제.
- App Privacy: **Data Not Collected** — 수집·추적·사용자 연결 데이터 없음.
  전제(광고·분석·크래시 SDK 0, 네트워크 전송 0)와 PrivacyInfo required-reason 대조는
  제출 전 게이트로 남긴다. 완료로 표시하지 않는다.

## 5. 제출 전 게이트 (원고 밖, 미완료로 명시)

- [ ] 상표 검색(Sievly) 확정
- [ ] 실제 UI 캡처로 스토어 스크린샷 대조(2.3 정확성, 예시 수치 포함)
- [ ] PrivacyInfo required-reason API 사유 코드 대조, SDK 0 재확인
- [ ] 개인정보/지원/약관 페이지 라이브 200 확인 후 URL 등록
- [ ] EU DSA 트레이더 선언·공개 연락처
- [ ] Xcode 26/iOS 26 SDK 빌드 요건 확인
- [ ] 공식 심사 가이드라인 원문 대조
