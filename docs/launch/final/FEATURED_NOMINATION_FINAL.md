# FEATURED_NOMINATION_FINAL — Apple 피처드 노미네이션 답안 최종본 (en, 2026-12-22)

상태: 원고 완성. 제출 없음. 원본 초안: `launch/OPS_SUPPORT_FEATURED.md` §2.1.
제출 시점에만 대괄호 항목(출시일·접근성 실측)을 실제 사실로 채운다. 과장·미구현 기능 기재 금지 —
편집팀은 실제 빌드로 확인한다.

---

**Nomination name:** Sievly 1.0 — Find screenshots by the words inside them

**Type:** App launch (v1.0)

**What makes this app noteworthy:**

Most screenshot cleaners only delete. Sievly starts from the opposite problem: the
screenshot you saved months ago — a receipt, an address, a recipe, a boarding pass — is
impossible to find again. Sievly reads the text inside your screenshots entirely on-device
and lets you search it like notes, free and unlimited. Only after finding comes tidying:
similar photos and large files are reviewed by you before anything is deleted, favorites
are protected by default, and private photos can move into an encrypted on-device vault
opened with Face ID — copied and verified before originals are touched, exportable back
at any time. There is no account, no server, no ads, and no tracking: the privacy label
is Data Not Collected, and it is true by architecture, not by policy. Pricing is equally
plain. Search is free forever, the free plan includes 50 deletions a month and 10 vault
photos, and Pro is $39.99 once or $19.99 a year. There is no weekly subscription.

**Story angles for editors:**

1. "Your screenshots are a second memory — now they're searchable." Search, not deletion,
   is the first screen and the free feature.
2. "A cleaner that refuses to delete without you." Every deletion passes a review queue;
   favorites are protected; deleted photos stay recoverable in Recently Deleted for 30 days.
3. "No account, no server, no weekly subscription." Privacy by architecture and pricing
   without tricks, in a category known for the opposite.

**Platform technologies:** Vision (on-device text recognition), PhotoKit, CryptoKit
AES-GCM with Keychain, LocalAuthentication (Face ID), StoreKit 2. Apple frameworks only;
no third-party SDKs, no analytics, no ads.

**Accessibility and localization:** Localized in English, Korean, and Japanese, with store
pages in 11 locales. [Before submitting: add only what has been verified on a real device —
VoiceOver labels on core flows, Dynamic Type behavior. Do not claim unverified support.]

**Why now:** [One sentence tied to a real fact at submission time — launch date, or the
specific update being nominated. No invented tie-ins.]

**Supporting links:** [Marketing page URL] · [Privacy policy URL] · [Support URL]
— fill after the pages are live and verified; do not submit dead links.

---

## 제출 전 체크 (원고 밖)

- [ ] 대괄호 3곳(접근성 실측·Why now·링크)을 실제 사실로 교체
- [ ] 노미네이션 제출 시점 = 출시일 확정 후 (편집팀 리드타임 고려, OPS_SUPPORT_FEATURED §2.2)
- [ ] 답안의 모든 주장이 제출 빌드에서 실제로 동작하는지 실기기 확인
