#!/usr/bin/env python3
"""Generate resources for ScreenshotCleaner (app-1):
- Localizable.xcstrings (en + ko)
- Info.plist, PrivacyInfo.xcprivacy
- InfoPlist.strings (en/ko)
- Assets.xcassets contents + AppIcon PNGs (PIL)
"""
import json
import plistlib
from pathlib import Path

from PIL import Image, ImageDraw

BASE = Path(__file__).resolve().parent.parent / "ScreenshotCleaner" / "Resources"

STRINGS = {
    "tab.library": ("Library", "보관함"),
    "tab.search": ("Search", "검색"),
    "tab.settings": ("Settings", "설정"),
    "library.title": ("Screenshots", "스크린샷"),
    "library.count_format": ("%lld screenshots", "스크린샷 %lld장"),
    "library.measuring": ("measuring…", "계산 중…"),
    "library.no_permission": (
        "This app needs access to your photo library to show your screenshots. Nothing leaves your device.",
        "스크린샷을 보여주려면 사진첩 접근이 필요해요. 사진은 기기 밖으로 나가지 않아요.",
    ),
    "library.grant_permission": ("Allow Photo Access", "사진 접근 허용하기"),
    "library.empty": ("No screenshots yet.", "스크린샷이 아직 없어요."),
    "library.filter": ("Filter", "필터"),
    "library.filter.all": ("All", "전체"),
    "library.filter.unreviewed": ("To review", "정리할 것"),
    "library.filter.kept": ("Kept", "보관됨"),
    "library.review": ("Review", "정리하기"),
    "category.all": ("All", "전체"),
    "category.receipt": ("Receipts", "영수증"),
    "category.ticket": ("Tickets", "티켓"),
    "category.code": ("Codes", "코드"),
    "category.chat": ("Chats", "채팅"),
    "category.other": ("Other", "기타"),
    "action.select": ("Select", "선택"),
    "action.done": ("Done", "완료"),
    "action.delete": ("Delete", "삭제"),
    "action.delete_count_format": ("Delete %lld", "삭제 (%lld장)"),
    "action.cancel": ("Cancel", "취소"),
    "action.keep": ("Keep", "보관"),
    "action.unkeep": ("Unkeep", "보관 취소"),
    "action.ok": ("OK", "확인"),
    "action.close": ("Close", "닫기"),
    "delete.confirm_title": ("Delete screenshots?", "스크린샷을 삭제할까요?"),
    "delete.confirm_message_format": (
        "Delete %lld screenshots from your photo library? This can't be undone.",
        "사진첩에서 스크린샷 %lld장을 삭제할까요? 되돌릴 수 없어요.",
    ),
    "delete.confirm_message_single": (
        "Delete this screenshot from your photo library? This can't be undone.",
        "사진첩에서 이 스크린샷을 삭제할까요? 되돌릴 수 없어요.",
    ),
    "delete.failed": ("Couldn't delete. Please try again.", "삭제하지 못했어요. 다시 시도해 주세요."),
    "review.title": ("Review", "정리하기"),
    "review.remaining_format": ("%lld left", "남은 %lld장"),
    "review.swipe_delete": ("Swipe left: delete", "왼쪽으로 밀면 삭제"),
    "review.swipe_keep": ("Swipe right: keep", "오른쪽으로 밀면 보관"),
    "review.delete": ("Delete", "삭제"),
    "review.skip": ("Skip", "건너뛰기"),
    "review.keep": ("Keep", "보관"),
    "review.done": ("All reviewed!", "전부 정리했어요!"),
    "review.pending_delete_format": ("%lld marked for deletion", "삭제 대기 %lld장"),
    "review.confirm_delete_format": ("Delete %lld screenshots", "스크린샷 %lld장 삭제"),
    "search.title": ("Search", "검색"),
    "search.placeholder": ("Search text inside screenshots", "스크린샷 속 글자 검색"),
    "search.indexing": ("Indexing…", "색인 중…"),
    "search.unindexed_format": ("%lld not indexed yet", "아직 색인 안 된 장수: %lld장"),
    "search.index_now": ("Index now", "지금 색인"),
    "search.indexed_all": ("All screenshots indexed", "모든 스크린샷 색인 완료"),
    "search.free_remaining_format": ("Free OCR left this month: %lld", "이번 달 무료 OCR 남은 횟수: %lld회"),
    "search.hint": (
        "Search finds words inside your screenshots — receipts, tickets, codes. Everything is read on your device.",
        "영수증, 티켓, 인증 코드 — 스크린샷 속 글자를 검색해요. 모든 인식은 기기 안에서만 이뤄져요.",
    ),
    "search.no_results": (
        "No matches. Try another word, or index more screenshots.",
        "검색 결과가 없어요. 다른 단어로 시도하거나, 색인할 스크린샷을 늘려보세요.",
    ),
    "detail.title": ("Screenshot", "스크린샷"),
    "detail.size_format": ("%lld × %lld px", "%lld × %lld px"),
    "detail.ocr_title": ("Text in this screenshot", "이 스크린샷 속 글자"),
    "detail.ocr_empty": ("No text found in this screenshot.", "이 스크린샷에서 글자를 찾지 못했어요."),
    "detail.recognize": ("Read text", "글자 읽기"),
    "ocr.quota_exceeded": (
        "You've used your 20 free OCR reads this month. Upgrade to Pro for unlimited search.",
        "이번 달 무료 OCR 20회를 다 썼어요. Pro로 바꾸면 검색을 무제한으로 쓸 수 있어요.",
    ),
    "ocr.no_image": ("Couldn't read this image.", "이 이미지를 읽지 못했어요."),
    "ocr.failed": ("Text recognition failed. Please try again.", "글자 인식에 실패했어요. 다시 시도해 주세요."),
    "store.purchase_pending": (
        "Purchase is pending. It will complete in the App Store.",
        "결제가 대기 중이에요. App Store에서 완료될 거예요.",
    ),
    "store.purchase_failed": ("Purchase failed. Please try again.", "결제에 실패했어요. 다시 시도해 주세요."),
    "store.restore_failed": ("Couldn't restore purchases. Please try again.", "구매 복원에 실패했어요. 다시 시도해 주세요."),
    "paywall.title": ("Go Pro", "Pro로 업그레이드"),
    "paywall.subtitle": (
        "Unlimited on-device search, with honest pricing. No weekly subscription.",
        "무제한 온디바이스 검색, 정직한 가격으로. 주간 구독은 없어요.",
    ),
    "paywall.benefit_ocr": ("Unlimited OCR search", "OCR 검색 무제한"),
    "paywall.benefit_free": ("Sorting and deleting stay free, forever", "분류·삭제는 평생 무료"),
    "paywall.benefit_privacy": ("No account, no server, no tracking", "계정 없음, 서버 없음, 추적 없음"),
    "paywall.benefit_no_weekly": ("No weekly subscription — ever", "주간 구독은 없어요"),
    "paywall.yearly_title": ("Pro Yearly", "Pro 연간"),
    "paywall.yearly_detail": ("Unlimited search for a year", "1년 동안 무제한 검색"),
    "paywall.lifetime_title": ("Pro Lifetime", "Pro 평생"),
    "paywall.lifetime_detail": ("Pay once, keep it forever", "한 번만 내고 평생 사용"),
    "paywall.store_unavailable": (
        "Store products aren't set up yet. Prices shown are the planned prices.",
        "스토어 상품이 아직 등록되지 않았어요. 표시된 가격은 출시 예정 가격이에요.",
    ),
    "paywall.already_pro": ("You're already Pro. Thank you!", "이미 Pro예요. 고마워요!"),
    "paywall.restore": ("Restore purchases", "구매 복원"),
    "paywall.footnote": (
        "Payment is handled by the App Store. Prices include taxes where applicable.",
        "결제는 App Store에서 이뤄져요. 표시 가격은 부가세 포함 여부가 국가별로 다를 수 있어요.",
    ),
    "paywall.upgrade": ("Upgrade to Pro", "Pro로 업그레이드"),
    "settings.title": ("Settings", "설정"),
    "settings.pro_status": ("Pro status", "Pro 상태"),
    "settings.pro_active": ("Pro", "Pro"),
    "settings.upgrade": ("Upgrade", "업그레이드"),
    "settings.ocr_free": ("Free OCR this month", "이번 달 무료 OCR"),
    "settings.ocr_free_format": ("%lld of %lld left", "%lld회 / %lld회 남음"),
    "settings.storage_title": ("Storage", "용량"),
    "settings.screenshots": ("Screenshots", "스크린샷"),
    "settings.privacy_title": ("Privacy", "개인정보"),
    "settings.privacy_body": (
        "Everything happens on your device. Your photos and recognized text never leave your iPhone. "
        "This app collects no data — no account, no analytics, no ads.",
        "모든 처리는 기기 안에서만 이뤄져요. 사진과 인식된 글자는 아이폰 밖으로 나가지 않아요. "
        "이 앱은 데이터를 수집하지 않아요 — 계정, 분석, 광고 모두 없어요.",
    ),
    "settings.restore": ("Restore purchases", "구매 복원"),
    "settings.version": ("Version", "버전"),
}


def build_xcstrings():
    strings = {}
    for key, (en, ko) in STRINGS.items():
        strings[key] = {
            "localizations": {
                "en": {"stringUnit": {"state": "translated", "value": en}},
                "ko": {"stringUnit": {"state": "translated", "value": ko}},
            }
        }
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def write_json(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main():
    # SUPERSEDED (2026-12-22): resources are now hand-maintained canonical files
    # (174 keys en/ko/ja, Sievly display name, Face ID strings, PrivacyInfo
    # UserDefaults CA92.1). This generator still holds the pre-Sievly en/ko-only
    # string table; running it would wipe ja, the vault/Face ID strings, and
    # the required-reason API declaration. Refuse instead of destroying data.
    raise SystemExit(
        "build_resources.py is superseded: edit Localizable.xcstrings / "
        "Info.plist / PrivacyInfo.xcprivacy directly, then run "
        "tools/validate_app1.py"
    )
    # 1. Localizable.xcstrings
    write_json(BASE / "Localizable.xcstrings", build_xcstrings())

    # 2. Info.plist
    info = {
        "CFBundleDevelopmentRegion": "en",
        "CFBundleDisplayName": "Screenshot Cleaner",
        "CFBundleExecutable": "$(EXECUTABLE_NAME)",
        "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": "$(PRODUCT_NAME)",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0",
        "CFBundleVersion": "1",
        "ITSAppUsesNonExemptEncryption": False,
        "LSRequiresIPhoneOS": True,
        "NSPhotoLibraryUsageDescription": (
            "This app reads only your screenshots, on your device, to organize and search them."
        ),
        "UIApplicationSceneManifest": {
            "UIApplicationSupportsMultipleScenes": False,
        },
        "UISupportedInterfaceOrientations": [
            "UIInterfaceOrientationPortrait",
            "UIInterfaceOrientationLandscapeLeft",
            "UIInterfaceOrientationLandscapeRight",
        ],
        "UISupportedInterfaceOrientations~ipad": [
            "UIInterfaceOrientationPortrait",
            "UIInterfaceOrientationPortraitUpsideDown",
            "UIInterfaceOrientationLandscapeLeft",
            "UIInterfaceOrientationLandscapeRight",
        ],
    }
    with open(BASE / "Info.plist", "wb") as f:
        plistlib.dump(info, f)

    # 3. PrivacyInfo.xcprivacy — Data Not Collected
    privacy = {
        "NSPrivacyTracking": False,
        "NSPrivacyCollectedDataTypes": [],
        "NSPrivacyAccessedAPITypes": [],
        "NSPrivacyTrackingDomains": [],
    }
    with open(BASE / "PrivacyInfo.xcprivacy", "wb") as f:
        plistlib.dump(privacy, f)

    # 4. InfoPlist.strings
    (BASE / "en.lproj" / "InfoPlist.strings").write_text(
        '"NSPhotoLibraryUsageDescription" = "This app reads only your screenshots, on your device, to organize and search them.";\n'
        '"CFBundleDisplayName" = "Screenshot Cleaner";\n',
        encoding="utf-8",
    )
    (BASE / "ko.lproj" / "InfoPlist.strings").write_text(
        '"NSPhotoLibraryUsageDescription" = "이 앱은 스크린샷 정리·검색을 위해 사진첩의 스크린샷만 기기 안에서 읽어요.";\n'
        '"CFBundleDisplayName" = "스크린샷 정리";\n',
        encoding="utf-8",
    )

    # 5. Assets.xcassets
    assets = BASE / "Assets.xcassets"
    write_json(assets / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    write_json(
        assets / "AccentColor.colorset" / "Contents.json",
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {"alpha": "1.000", "blue": "0.000", "green": "0.478", "red": "1.000"},
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )

    # 6. AppIcon — placeholder motif (orange bg, white screenshot frame).
    #    Replace with the final brand icon before submission.
    orange = (255, 122, 0, 255)
    white = (255, 255, 255, 255)
    base = Image.new("RGBA", (1024, 1024), orange)
    d = ImageDraw.Draw(base)
    # outer frame (rounded rect outline)
    d.rounded_rectangle([152, 190, 872, 770], radius=64, outline=white, width=44)
    # top bar dot (camera)
    d.ellipse([716, 246, 788, 318], fill=white)
    # text lines inside
    d.rounded_rectangle([232, 420, 792, 452], radius=16, fill=white)
    d.rounded_rectangle([232, 500, 660, 532], radius=16, fill=white)
    d.rounded_rectangle([232, 580, 740, 612], radius=16, fill=white)

    slots = [
        ("iphone", "20x20", "2x", 40),
        ("iphone", "20x20", "3x", 60),
        ("iphone", "29x29", "2x", 58),
        ("iphone", "29x29", "3x", 87),
        ("iphone", "40x40", "2x", 80),
        ("iphone", "40x40", "3x", 120),
        ("iphone", "60x60", "2x", 120),
        ("iphone", "60x60", "3x", 180),
        ("ipad", "20x20", "1x", 20),
        ("ipad", "20x20", "2x", 40),
        ("ipad", "29x29", "1x", 29),
        ("ipad", "29x29", "2x", 58),
        ("ipad", "40x40", "1x", 40),
        ("ipad", "40x40", "2x", 80),
        ("ipad", "76x76", "1x", 76),
        ("ipad", "76x76", "2x", 152),
        ("ipad", "83.5x83.5", "2x", 167),
    ]
    images = []
    iconset = assets / "AppIcon.appiconset"
    for idiom, size, scale, px in slots:
        name = f"AppIcon-{px}.png"
        base.resize((px, px), Image.LANCZOS).convert("RGB").save(iconset / name)
        images.append({"filename": name, "idiom": idiom, "scale": scale, "size": size})
    base.convert("RGB").save(iconset / "AppIcon-1024.png")
    images.append(
        {"filename": "AppIcon-1024.png", "idiom": "ios-marketing", "scale": "1x", "size": "1024x1024"}
    )
    write_json(
        iconset / "Contents.json",
        {"images": images, "info": {"author": "xcode", "version": 1}},
    )
    print(f"xcstrings keys: {len(STRINGS)}")
    print(f"icon files: {len(slots) + 1}")


if __name__ == "__main__":
    main()
