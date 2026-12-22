#!/usr/bin/env python3
"""Sievly store screenshots per STORE_SCREENSHOT_PLAN.md framing spec."""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CAP = ROOT.parent / "screenshots"
FONTS = ROOT / "fonts"
W, H = 1290, 2796
BG = (7, 51, 47); CREAM = (255, 247, 232); AMBER = (255, 180, 58)
SUB = (199, 216, 213); BEZEL = (16, 32, 31)

def font(lang, weight, size):
    if lang == "ko":
        name = {"bold": "Pretendard-Bold.otf", "semi": "Pretendard-SemiBold.otf",
                "med": "Pretendard-Medium.otf"}[weight]
        return ImageFont.truetype(str(FONTS / name), size)
    f = ImageFont.truetype(str(FONTS / "Inter-Bold.ttf"), size)
    try:
        f.set_variation_by_axes([32, {"bold": 700, "semi": 600, "med": 500}[weight]])
    except Exception:
        pass
    return f

def text_w(draw, s, f, tracking):
    return sum(draw.textlength(c, font=f) + tracking for c in s) - (tracking if s else 0)

def draw_tracked(draw, cx, y, segments, f, tracking):
    """segments: [(text, color)]; centered at cx, y = top."""
    total = sum(text_w(draw, t, f, tracking) for t, _ in segments)
    x = cx - total / 2
    for t, color in segments:
        for c in t:
            draw.text((x, y), c, font=f, fill=color)
            x += draw.textlength(c, font=f) + tracking
    return total

# (capture, headline lines [(pre, accent, post)], sub lines, chip or None, ring box in capture coords)
EN = [
    ("02-search.png", [("Find it by", "", ""), ("its ", "words", "")],
     ["Search inside your screenshots.", "Free and unlimited, on your iPhone."],
     "Free unlimited search", (40, 515, 1250, 670)),
    ("03-duplicates.png", [("Clear duplicates.", "", ""), ("Keep the ", "best.", "")],
     ["Similar shots and big files, grouped for", "your review. Nothing deletes itself."], None, None),
    ("04-vault.png", [("Private photos,", "", ""), ("", "locked", " on your phone")],
     ["Only Face ID opens your vault.", "Export everything back anytime."], None, None),
    ("01-library.png", [("Receipts, tickets,", "", ""), ("codes — ", "sorted", "")],
     ["Your screenshots, grouped by what they are."], None, None),
    ("05-settings.png", [("No account.", "", ""), ("No server. No ", "tracking.", "")],
     ["Your photos never leave your iPhone."], "Data Not Collected", None),
    ("06-paywall.png", [("Pay ", "once.", ""), ("Or yearly. That's it.", "", "")],
     ["No weekly subscription, no surprise charges."], "No weekly subscription", None),
]
KO = [
    ("ko-02-search.png", [("글자만 기억나도", "", ""), ("", "바로 찾기", "")],
     ["스크린샷 속 글자를 검색하세요.", "무료·무제한, 폰 안에서만."],
     "검색 무료 무제한", (40, 515, 1250, 670)),
    ("ko-03-duplicates.png", [("비슷한 사진은 묶고", "", ""), ("좋은 ", "한 장만", "")],
     ["중복·비슷한 사진·큰 파일을 모아,", "직접 검토한 뒤 비우세요."], None, None),
    ("ko-04-vault.png", [("소중한 사진은", "", ""), ("폰 안에 ", "잠그기", "")],
     ["Face ID로만 여는 보관함.", "언제든 다시 내보낼 수 있어요."], None, None),
    ("ko-01-library.png", [("영수증·티켓·코드까지", "", ""), ("종류별로 ", "한눈에", "")],
     ["스크린샷을 종류별로 모아 보여드려요."], None, None),
    ("ko-05-settings.png", [("계정도 서버도", "", ""), ("추적도 ", "없어요", "")],
     ["사진은 폰 밖으로 나가지 않습니다.", "데이터 수집 없음."], "데이터 수집 없음", None),
    ("ko-06-paywall.png", [("", "평생", " 한 번,"), ("또는 연간으로", "", "")],
     ["주간 구독도, 예상 못 한 과금도 없어요."], "주간 구독 없음", None),
]

def compose(lang, idx, spec):
    cap_name, lines, sub, chip, ring = spec
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img, "RGBA")
    hsize = 118 if idx == 0 else 104
    hf = font(lang, "bold", hsize)
    tracking = -0.015 * hsize
    y = 132
    for pre, acc, post in lines:
        segs = [(pre, CREAM), (acc, AMBER), (post, CREAM)]
        segs = [(t, c) for t, c in segs if t]
        draw_tracked(d, W / 2, y, segs, hf, tracking)
        y += int(hsize * 1.08)
    y += 30
    sf = font(lang, "med", 52)
    for line in sub:
        draw_tracked(d, W / 2, y, [(line, SUB)], sf, -0.5)
        y += 65
    if chip:
        y += 34
        cf = font(lang, "semi", 40)
        tw = text_w(d, chip, cf, -0.5)
        cw, ch = tw + 72, 72
        d.rounded_rectangle([(W - cw) / 2, y, (W + cw) / 2, y + ch], 36,
                            fill=(255, 247, 232, 31))
        draw_tracked(d, W / 2, y + 13, [(chip, CREAM)], cf, -0.5)
        y += ch
    # 2026-12-22 quality gate: no fixed 980/1080 floor (left a 430-530px void
    # under the subhead); phone follows the copy and is wider for thumbnail legibility.
    phone_y = y + 64
    # phone frame
    pw = 1040
    px = (W - pw) // 2
    cap_w = pw - 28
    ph = int(cap_w * 2796 / 1290) + 28
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([px, phone_y + 24, px + pw, phone_y + ph + 24], 110,
                         fill=(0, 0, 0, 89))
    img.paste(Image.alpha_composite(img.convert("RGBA"),
              shadow.filter(ImageFilter.GaussianBlur(60))).convert("RGB"), (0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    d.rounded_rectangle([px, phone_y, px + pw, phone_y + ph], 110, fill=BEZEL)
    cap = Image.open(CAP / cap_name).convert("RGB").resize((cap_w, int(cap_w * 2796 / 1290)),
                                                           Image.LANCZOS)
    mask = Image.new("L", cap.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, cap.size[0], cap.size[1]], 96, fill=255)
    img.paste(cap, (px + 14, phone_y + 14), mask)
    if ring:
        s = cap_w / 1290
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([px + 14 + ring[0] * s, phone_y + 14 + ring[1] * s,
                             px + 14 + ring[2] * s, phone_y + 14 + ring[3] * s],
                            24, outline=AMBER, width=6)
    out = ROOT / f"{lang}-{idx+1:02d}.png"
    img.save(out)
    print(out.name, img.size, "phone_y", phone_y)

for lang, specs in (("en", EN), ("ko", KO)):
    for i, spec in enumerate(specs):
        compose(lang, i, spec)

# first-3 sheet (en top row, ko bottom row), each 430 wide
sheet = Image.new("RGB", (430 * 3 + 40, 930 * 2 + 30), (24, 24, 24))
for row, lang in enumerate(("en", "ko")):
    for i in range(3):
        im = Image.open(ROOT / f"{lang}-{i+1:02d}.png").resize((430, 932), Image.LANCZOS)
        sheet.paste(im, (10 + i * 440, 10 + row * 942))
sheet.save(ROOT / "first3-sheet.png")
print("first3-sheet.png", sheet.size)
