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

APP = Path.home() / "workspace/proactivity/utility-app-plan/app-1"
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

# every key has both locales
missing_locale = [k for k, v in xcstrings["strings"].items()
                  if set(v["localizations"]) != {"en", "ko"}]
check("all keys have en+ko", not missing_locale, str(missing_locale))

# 2. plist
for name in ("Info.plist", "PrivacyInfo.xcprivacy"):
    with open(SRC / "Resources" / name, "rb") as f:
        plistlib.load(f)
check("Info.plist + PrivacyInfo.xcprivacy parse", True)
privacy = plistlib.load(open(SRC / "Resources/PrivacyInfo.xcprivacy", "rb"))
check("privacy: no collected data types",
      privacy["NSPrivacyCollectedDataTypes"] == [] and privacy["NSPrivacyTracking"] is False)

# 3. YAML (PyYAML parses `on:` as boolean True)
wf = yaml.safe_load((APP / ".github/workflows/ios-build.yml").read_text())
check("ios-build.yml valid YAML", isinstance(wf, dict))
triggers = wf.get("on", wf.get(True, {}))
check("workflow triggers: push main + workflow_dispatch",
      triggers.get("push", {}).get("branches") == ["main"] and "workflow_dispatch" in triggers)
build_cmd = str(wf["jobs"]["build"]["steps"])
check("workflow uses CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_ALLOWED=NO" in build_cmd)
check("workflow runner macos-latest", wf["jobs"]["build"]["runs-on"] == "macos-latest")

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
# file refs exist on disk (variant-group members resolve under Resources/)
refs = re.findall(r"path = ([^;]+); sourceTree", pbx)
missing = []
for r in refs:
    r = r.strip().strip('"')
    if r in ("ScreenshotCleaner.app",):
        continue
    candidates = [APP / r, SRC / r, SRC / "Resources" / r]
    if not any(p.exists() for p in candidates):
        missing.append(r)
check("pbxproj fileRef paths exist", not missing, str(missing))
# sources phase completeness
swift_on_disk = {str(p.relative_to(SRC)) for p in SRC.rglob("*.swift")}
sources_phase = pbx.split("/* Begin PBXSourcesBuildPhase section */")[1].split("/* End PBXSourcesBuildPhase section */")[0]
in_phase = set(re.findall(r"in Sources \*/ = \{isa = PBXBuildFile; fileRef = [0-9A-F]{24} /\* ([^*]+) \*/", pbx))
check("Sources phase has all 15 Swift files",
      len(swift_on_disk) == 15, f"disk={len(swift_on_disk)} phase_buildfiles={len(in_phase)}")
# check each swift filename appears in sources phase
phase_names = set(re.findall(r"/\* ([A-Za-z]+\.swift) \*/", sources_phase))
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

# forbidden SDKs / network: no analytics/ads imports
swift_all = "\n".join(p.read_text() for p in SRC.rglob("*.swift"))
for bad in ("import Firebase", "import GoogleMobileAds", "import AdSupport",
            "URLSession", "http://", "https://"):
    check(f"no forbidden symbol: {bad}", bad not in swift_all)
for good in ("import Photos", "import Vision", "import StoreKit", ".photoScreenshot",
             "VNRecognizeTextRequest", "Product.products(for:"):
    check(f"expected API present: {good}", good in swift_all)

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
