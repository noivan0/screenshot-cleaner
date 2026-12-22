# Sievly: Screenshot Cleaner

Find, free up space, keep. Everything runs on-device: no account, no server,
no ads, no analytics or tracking SDKs — privacy label **Data Not Collected**.

## What it does

1. **Find** — on-device OCR (Vision) makes the text inside screenshots
   searchable. Search is free and unlimited.
2. **Free up space** — similar/duplicate photos and large files are grouped
   for review; nothing is deleted without the user confirming item by item,
   and favorites are protected. Free plan: 50 deletions/month.
3. **Keep** — private photos move into an AES-GCM encrypted on-device vault
   unlocked with Face ID/passcode. Copy is hash-verified before the user may
   remove the original; export back to the library is always available.
   Free plan: 10 vault photos.

## Pricing

No weekly subscription. Pro removes the cleanup/vault limits:

- Lifetime (non-consumable) **$39.99** — `com.kimdoosi.sievly.pro.lifetime`
- Yearly (auto-renewable) **$19.99/year** — `com.kimdoosi.sievly.pro.yearly`

Bundle ID: `com.kimdoosi.screenshotcleaner` (product IDs intentionally differ).
Privacy: https://kimdoosi.com/sievly/privacy · Terms:
https://kimdoosi.com/sievly/terms · Support: https://kimdoosi.com/sievly/support

## Layout

```
ScreenshotCleaner.xcodeproj/   Xcode project (app + XCTest targets)
ScreenshotCleaner/
  ScreenshotCleanerApp.swift   @main entry
  Core/PureLogic.swift         testable pure logic (limits, grouping, search)
  Models/                      ScreenshotItem, ScreenshotCategory
  Services/                    PhotoLibrary, OCR, DuplicateEngine, Vault
                               (AES-GCM + Keychain), Store (StoreKit 2),
                               UsageLimits (UserDefaults)
  Views/                       Search, Library, Duplicates, Review, Vault,
                               Paywall, Settings, Detail, Components
  Resources/                   Info.plist, PrivacyInfo.xcprivacy,
                               Localizable.xcstrings (174 keys, en/ko/ja),
                               en/ko/ja InfoPlist.strings, Assets.xcassets
Tests/PureLogicTests.swift     34 XCTest cases
tools/validate_app1.py         static validation (152+ checks, ALL PASS gate)
tools/generate_project.py      regenerates project.pbxproj
tools/build_resources.py       SUPERSEDED — refuses to run (see file header);
                               resources are hand-maintained canonical files
.github/workflows/             ios-build.yml (build + test), screenshots.yml
DemoSeedAssets/                DEBUG-only demo seed for store screenshots
```

Version/build come from `MARKETING_VERSION` (1.0) / `CURRENT_PROJECT_VERSION`
in the project; `Info.plist` references them as build-setting variables so CI
can inject the run number as the build number.

## Build & verify

CI (GitHub Actions, macOS runner) builds for the iOS Simulator with
`CODE_SIGNING_ALLOWED=NO` and runs the XCTest suite on every push to `main`.
Locally on a Mac:

```sh
xcodebuild -project ScreenshotCleaner.xcodeproj -scheme ScreenshotCleaner \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO build
python3 tools/validate_app1.py   # static gate, no Mac needed
```

## Remaining before launch

- [ ] Apple Developer Program ($99/yr) + Small Business Program enrollment
- [ ] App Store Connect: app record, the two product IDs above, privacy
      label (Data Not Collected), metadata/screenshots (en/ko/ja)
- [ ] Signed archive + TestFlight upload; real-device photo/OCR check
- [ ] Publish https://kimdoosi.com/sievly/{privacy,terms,support} and
      verify HTTP 200 before registering the URLs
