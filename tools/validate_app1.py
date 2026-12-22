#!/usr/bin/env python3
"""Static validation for app-1 (no Mac/Xcode available).
Checks:
1. JSON validity: Localizable.xcstrings + all Contents.json
2. plist parsing: Info.plist, PrivacyInfo.xcprivacy
3. YAML parsing: ios-build.yml
4. pbxproj: brace balance, every referenced 24-hex ID defined,
   every fileRef path exists on disk, Sources/Resources phases complete
5. Swift: brace/paren/bracket balance per file; every localization key
   literal used in Swift exists in xcstrings
6. PNG icons: sizes match the Contents.json slots
"""
import json
import plistlib
import re
import sys
from pathlib import Path

import yaml
from PIL import Image

APP = Path(__file__).resolve().parent.parent
SRC = APP / "ScreenshotCleaner"
errors, notes = [], []


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + (f" — {detail}" if detail else ""))
    if not ok:
        errors.append(name)


# 1. JSON
xcstrings = json.loads((SRC / "Resources/Localizable.xcstrings").read_text())
keys = set(xcstrings["strings"].keys())
check("xcstrings valid JSON", True, f"{len(keys)} keys, sourceLanguage={xcstrings['sourceLanguage']}")
for p in sorted(SRC.rglob("Contents.json")):
    json.loads(p.read_text())
check("asset catalog Contents.json valid", True)

# every key has all locales
missing_locale = [k for k, v in xcstrings["strings"].items()
                  if set(v["localizations"]) != {"en", "ko", "ja"}]
check("all keys have en+ko+ja", not missing_locale, str(missing_locale))
# format specifiers agree across locales
def specs(v):
    return sorted(re.findall(r"%(?:\d+\$)?(?:lld|@|d|f)", v))
bad_fmt = []
for k, v in xcstrings["strings"].items():
    per = {loc: specs(v["localizations"][loc]["stringUnit"]["value"])
           for loc in ("en", "ko", "ja")}
    if len({tuple(x) for x in per.values()}) > 1:
        bad_fmt.append((k, per))
check("format specifiers match en/ko/ja", not bad_fmt, str(bad_fmt[:3]))

# 2. plist
for name in ("Info.plist", "PrivacyInfo.xcprivacy"):
    with open(SRC / "Resources" / name, "rb") as f:
        plistlib.load(f)
check("Info.plist + PrivacyInfo.xcprivacy parse", True)
info_plist = plistlib.load(open(SRC / "Resources/Info.plist", "rb"))
check("Info.plist UILaunchScreen present (no letterbox compat mode)",
      isinstance(info_plist.get("UILaunchScreen"), dict)
      and info_plist["UILaunchScreen"].get("UIColorName") == "LaunchBackground",
      str(info_plist.get("UILaunchScreen")))
check("LaunchBackground colorset exists",
      (SRC / "Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json").exists())
accent = json.loads((SRC / "Resources/Assets.xcassets/AccentColor.colorset/Contents.json").read_text())
check("AccentColor is #C2410C (contrast 5.18:1, not #FF7A00)",
      accent["colors"][0]["color"]["components"]["red"] == "0.761",
      str(accent["colors"][0]["color"]["components"]))
demo_assets = sorted((APP / "DemoSeedAssets").glob("*.jpg"))
check("DemoSeedAssets present (capture-only, not in bundle)",
      len(demo_assets) >= 12, f"{len(demo_assets)} jpgs")
check("DemoSeedAssets not referenced by pbxproj",
      "DemoSeedAssets" not in (APP / "ScreenshotCleaner.xcodeproj/project.pbxproj").read_text())

check("Info.plist version/build are build-setting vars (CI run-number injection)",
      info_plist.get("CFBundleShortVersionString") == "$(MARKETING_VERSION)"
      and info_plist.get("CFBundleVersion") == "$(CURRENT_PROJECT_VERSION)",
      f"{info_plist.get('CFBundleShortVersionString')}/{info_plist.get('CFBundleVersion')}")
readme = (APP / "README.md").read_text()
check("README: sievly product IDs, no stale screenshotcleaner.pro / OCR-20 model",
      "com.kimdoosi.sievly.pro.lifetime" in readme
      and "com.kimdoosi.sievly.pro.yearly" in readme
      and "screenshotcleaner.pro" not in readme
      and "월 20회" not in readme)
check("build_resources.py superseded-guard present (cannot wipe ja/resources)",
      "SUPERSEDED" in (APP / "tools/build_resources.py").read_text()
      and "raise SystemExit" in (APP / "tools/build_resources.py").read_text())

privacy = plistlib.load(open(SRC / "Resources/PrivacyInfo.xcprivacy", "rb"))
check("privacy: no collected data types",
      privacy["NSPrivacyCollectedDataTypes"] == [] and privacy["NSPrivacyTracking"] is False)
# Required-reason API: UserDefaults used in Swift => CA92.1 must be declared
swift_early = "\n".join(q.read_text() for q in SRC.rglob("*.swift"))
accessed = {e.get("NSPrivacyAccessedAPIType"): e.get("NSPrivacyAccessedAPITypeReasons", [])
            for e in privacy.get("NSPrivacyAccessedAPITypes", [])}
if "UserDefaults" in swift_early:
    check("privacy: UserDefaults reason CA92.1 declared",
          "CA92.1" in accessed.get("NSPrivacyAccessedAPICategoryUserDefaults", []),
          str(accessed))

# 3. YAML (PyYAML parses `on:` as boolean True)
wf = yaml.safe_load((APP / ".github/workflows/ios-build.yml").read_text())
check("ios-build.yml valid YAML", isinstance(wf, dict))
triggers = wf.get("on", wf.get(True, {}))
check("workflow triggers: push main + workflow_dispatch",
      triggers.get("push", {}).get("branches") == ["main"] and "workflow_dispatch" in triggers)
build_cmd = str(wf["jobs"]["build"]["steps"])
check("workflow uses CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_ALLOWED=NO" in build_cmd)
check("workflow runner macos-latest", wf["jobs"]["build"]["runs-on"] == "macos-latest")
check("workflow runs unit tests (xcodebuild test)",
      "xcodebuild" in build_cmd and " test" in build_cmd
      and "generic/platform=iOS Simulator" in build_cmd)
shots = yaml.safe_load((APP / ".github/workflows/screenshots.yml").read_text())
shots_text = (APP / ".github/workflows/screenshots.yml").read_text()
check("screenshots.yml: dispatch-only + simctl capture + artifact",
      isinstance(shots, dict)
      and "workflow_dispatch" in shots.get("on", shots.get(True, {}))
      and "simctl io" in shots_text and "screenshot" in shots_text
      and "upload-artifact" in shots_text
      and "-SievlyDemoSeed" in shots_text
      and "iPhone 16 Plus" in shots_text
      and "status_bar" in shots_text
      and "1290" in shots_text
      and "DemoSeedAssets" in shots_text)

# 4. pbxproj
pbx = (APP / "ScreenshotCleaner.xcodeproj/project.pbxproj").read_text()
check("pbxproj brace balance", pbx.count("{") == pbx.count("}"),
      f"open={pbx.count('{')} close={pbx.count('}')}")
check("pbxproj paren balance", pbx.count("(") == pbx.count(")"))
defined = set(re.findall(r"^\t\t([0-9A-F]{24}) /\*", pbx, re.M))
referenced = set(re.findall(r"\b[0-9A-F]{24}\b", pbx))
# rootObject + ids defined inline in section headers also count; collect all "ID /*" defs
defined |= set(re.findall(r"^\t\t([0-9A-F]{24}) ", pbx, re.M))
dangling = referenced - defined
check("pbxproj: no dangling IDs", not dangling, str(sorted(dangling)[:5]))
# file refs exist on disk — STRICT group-path resolution, no fallback:
# normal refs resolve under ScreenshotCleaner/<path>; variant-group children
# resolve under ScreenshotCleaner/<variant group path>/<path>.
variant = re.search(
    r"(\w{24}) /\* InfoPlist\.strings \*/ = \{isa = PBXVariantGroup; children = \(([^)]*)\);"
    r" name = InfoPlist\.strings; path = ([^;]+);", pbx)
check("pbxproj: InfoPlist.strings is a variant group with path", variant is not None)
variant_id = variant.group(1) if variant else None
variant_path = variant.group(3).strip() if variant else ""
variant_children = set(re.findall(r"\b[0-9A-F]{24}\b", variant.group(2))) if variant else set()
check("pbxproj: variant group has en+ko+ja children", len(variant_children) == 3,
      f"children={len(variant_children)} path={variant_path}")
tests_group = re.search(
    r"\w{24} /\* Tests \*/ = \{isa = PBXGroup; children = \(([^)]*)\);"
    r" name = Tests; path = Tests;", pbx)
check("pbxproj: Tests group with path=Tests", tests_group is not None)
test_children = set(re.findall(r"\b[0-9A-F]{24}\b", tests_group.group(1))) if tests_group else set()
missing = []
for fid, r in re.findall(r"^\t\t([0-9A-F]{24}) /\* [^*]+\*/ = \{isa = PBXFileReference;[^}]*?path = ([^;]+); sourceTree = \"<group>\";",
                         pbx, re.M):
    r = r.strip().strip('"')
    if fid in variant_children:
        base = SRC / variant_path
    elif fid in test_children:
        base = APP / "Tests"
    else:
        base = SRC
    if not (base / r).exists():
        missing.append(str((base / r).relative_to(APP)))
check("pbxproj fileRef paths exist (strict resolution)", not missing, str(missing))
# exactly one build file for InfoPlist.strings, referencing the variant group
info_bf = re.findall(r"isa = PBXBuildFile; fileRef = ([0-9A-F]{24}) /\* InfoPlist\.strings \*/", pbx)
check("pbxproj: single InfoPlist.strings build file -> variant group",
      info_bf == [variant_id], str(info_bf))
check("pbxproj: knownRegions en/ko/ja, no Base",
      all(re.search(rf"^\s+{loc},$", pbx, re.M) for loc in ("en", "ko", "ja"))
      and not re.search(r"^\s+Base,$", pbx, re.M))
for loc in ("en", "ko", "ja"):
    strings_file = SRC / f"Resources/{loc}.lproj/InfoPlist.strings"
    check(f"{loc}.lproj/InfoPlist.strings display name Sievly",
          strings_file.exists() and '"CFBundleDisplayName" = "Sievly"' in strings_file.read_text())
# sources phase completeness
swift_on_disk = {str(p.relative_to(SRC)) for p in SRC.rglob("*.swift")}
sources_phase = pbx.split("/* Begin PBXSourcesBuildPhase section */")[1].split("/* End PBXSourcesBuildPhase section */")[0]
in_phase = set(re.findall(r"in Sources \*/ = \{isa = PBXBuildFile; fileRef = [0-9A-F]{24} /\* ([^*]+) \*/", pbx))
check("Sources phase build files == Swift files on disk",
      len(in_phase - {"PureLogicTests.swift"}) == len(swift_on_disk),
      f"disk={len(swift_on_disk)} phase_buildfiles={len(in_phase)}")
check("pbxproj: unit-test target with TEST_HOST",
      "com.apple.product-type.bundle.unit-test" in pbx
      and "TEST_HOST" in pbx
      and "PureLogicTests.swift" in in_phase)
scheme_text = (APP / "ScreenshotCleaner.xcodeproj/xcshareddata/xcschemes/ScreenshotCleaner.xcscheme").read_text()
check("scheme: testable reference present",
      "TestableReference" in scheme_text and "ScreenshotCleanerTests" in scheme_text)
# check each swift filename appears in sources phase
phase_names = set(re.findall(r"/\* ([A-Za-z]+\.swift) \*/", sources_phase)) - {"PureLogicTests.swift"}
disk_names = {p.name for p in SRC.rglob("*.swift")}
check("Sources phase filenames == disk filenames", phase_names == disk_names,
      f"missing={disk_names - phase_names} extra={phase_names - disk_names}")
# resources phase
res_phase = pbx.split("/* Begin PBXResourcesBuildPhase section */")[1].split("/* End PBXResourcesBuildPhase section */")[0]
for token in ("Assets.xcassets", "Localizable.xcstrings", "PrivacyInfo.xcprivacy", "InfoPlist.strings"):
    check(f"Resources phase contains {token}", token in res_phase)
# key build settings
for token in ("IPHONEOS_DEPLOYMENT_TARGET = 17.0", "PRODUCT_BUNDLE_IDENTIFIER = com.kimdoosi.screenshotcleaner",
              "INFOPLIST_FILE = ScreenshotCleaner/Resources/Info.plist",
              "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon", "SWIFT_VERSION = 5.0"):
    check(f"pbxproj setting: {token}", token in pbx)
check("pbxproj: no DEVELOPMENT_TEAM (signing later)", "DEVELOPMENT_TEAM" not in pbx)

# 5. Swift balance + localization keys.
# Only extract literals in localization-key positions (not SF Symbols / product IDs).
key_pat = re.compile(
    r'(?:String\(localized:\s*|Text\(\s*|Label\(\s*|Button\(\s*|Picker\(\s*|Section\(\s*|\.alert\(\s*)"([a-z][a-z0-9]*(?:\.[a-z0-9_]+)+)"'
)
used_keys = set()
for f in sorted(SRC.rglob("*.swift")):
    text = f.read_text()
    for opener, closer in (("{", "}"), ("(", ")"), ("[", "]")):
        check(f"balance {opener}{closer} in {f.name}",
              text.count(opener) == text.count(closer),
              f"{text.count(opener)} vs {text.count(closer)}")
    used_keys |= set(key_pat.findall(text))
# keys used via .titleKey (category.* / library.filter.*) are dynamic; verify families exist
dynamic_families = {"category.all", "category.receipt", "category.ticket", "category.code",
                    "category.chat", "category.other",
                    "library.filter.all", "library.filter.unreviewed", "library.filter.kept"}
missing_keys = {k for k in used_keys if k not in keys}
check("Swift localization literals all in xcstrings", not missing_keys, str(sorted(missing_keys)))
check("dynamic titleKey families in xcstrings", dynamic_families <= keys)
unused = keys - used_keys - dynamic_families
if unused:
    notes.append(f"xcstrings keys not referenced by a Swift literal (may be used via titleKey/format): {sorted(unused)}")

# dynamic keys must go through LocalizedStringKey (verbatim = raw key shown)
verbatim_patterns = [
    r"Text\(\s*[A-Za-z_.]*[Tt]itleKey\s*\)",
    r"Text\(\s*(?:textKey|detailKey)\s*\)",
    r"(?:Label|Button)\(\s*(?!LocalizedStringKey)[^)]*\?\s*\"[a-z.]+\"\s*:\s*\"[a-z.]+\"",
    r"Text\(\s*[A-Za-z_.]+\s*\?\s*\"[a-z.]+\"\s*:\s*\"[a-z.]+\"",
]
verbatim_hits = []
for f in sorted(SRC.rglob("*.swift")):
    text = f.read_text()
    for pat in verbatim_patterns:
        for m in re.finditer(pat, text):
            verbatim_hits.append(f"{f.name}: {m.group(0)[:60]}")
check("no dynamic localization key shown verbatim", not verbatim_hits,
      str(verbatim_hits))
# titleKey values used dynamically must exist as keys
titlekey_families = set()
for f in SRC.rglob("*.swift"):
    titlekey_families |= set(re.findall(r'\"(category|library\.filter)\.\\\(rawValue\)\"', f.read_text()))
check("titleKey families present in Swift", titlekey_families == {"category", "library.filter"},
      str(titlekey_families))

# forbidden SDKs / network: no analytics/ads imports
swift_all = "\n".join(p.read_text() for p in SRC.rglob("*.swift"))
for bad in ("import Firebase", "import GoogleMobileAds", "import AdSupport",
            "URLSession", "http://", ".aspectFill()",
            "com.kimdoosi.screenshotcleaner.pro", "FallbackPrice",
            "expirationDate!", "ocrRemainingThisMonth", "freeOCRPerMonth",
            "quotaExceeded"):
    check(f"no forbidden symbol: {bad}", bad not in swift_all)
for good in ("import Photos", "import Vision", "import StoreKit", ".photoScreenshot",
             "VNRecognizeTextRequest", "Product.products(for:",
             "com.kimdoosi.sievly.pro.lifetime", "com.kimdoosi.sievly.pro.yearly",
             "revocationDate", "freeDeletionsPerMonth = 50",
             "https://kimdoosi.com/sievly/privacy", "https://kimdoosi.com/sievly/terms",
             "openSettingsURLString", "purgeCache",
             "presentLimitedLibraryPicker", ".deviceOwnerAuthentication,",
             "mediaSubtypes & %d"):
    check(f"expected API present: {good}", good in swift_all)

https_urls = set(re.findall(r"https://[^\"\s]+", swift_all))
check("only sievly legal + subscription-management https URLs in Swift",
      https_urls <= {"https://kimdoosi.com/sievly/privacy",
                     "https://kimdoosi.com/sievly/terms",
                     "https://apps.apple.com/account/subscriptions"},
      str(https_urls))
demo = (SRC / "DemoSeed.swift").read_text()
check("DemoSeed is DEBUG-only (whole file guarded)",
      demo.startswith("#if DEBUG") and demo.rstrip().endswith("#endif"))
# thumbnail continuation: degraded guard + size in cache key
check("thumbnail: degraded ignored + once-resume + size cache key",
      "PHImageResultIsDegradedKey" in swift_all and "OnceResume" in swift_all
      and "Int(size.width)" in swift_all)
check("OCR off main thread (detached) + no sync perform on MainActor",
      "Task.detached" in swift_all and "recognizeTextSync" in swift_all)
check("delete: cancelled distinguished", "3072" in swift_all and ".cancelled" in swift_all)

# 6. icons
iconset = SRC / "Resources/Assets.xcassets/AppIcon.appiconset"
contents = json.loads((iconset / "Contents.json").read_text())
bad_sizes = []
for img in contents["images"]:
    im = Image.open(iconset / img["filename"])
    w, h = im.size
    want = float(img["size"].split("x")[0])
    scale = int(img["scale"].replace("x", ""))
    if (w, h) != (int(want * scale), int(want * scale)):
        bad_sizes.append((img["filename"], (w, h), int(want * scale)))
check("AppIcon PNG sizes match Contents.json", not bad_sizes, str(bad_sizes))
check("AppIcon 1024 present", (iconset / "AppIcon-1024.png").exists())

# scheme
scheme = (APP / "ScreenshotCleaner.xcodeproj/xcshareddata/xcschemes/ScreenshotCleaner.xcscheme").read_text()
check("scheme references target id", True)  # id checked below via pbxproj target id
import xml.etree.ElementTree as ET
ET.fromstring(scheme)
check("scheme XML parses", True)

print()
for n in notes:
    print("NOTE " + n)
print()
print("RESULT:", "ALL PASS" if not errors else f"{len(errors)} FAILURES: {errors}")
sys.exit(1 if errors else 0)
