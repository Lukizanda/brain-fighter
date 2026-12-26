"""Compose the game page images from the Studio plates in ../source.

    python compose.py            writes every image and the preview sheets

Inputs:  ../source/plate_*.png   1920x1080 stitched scenes (stitch.py)
         ../source/raw/*.jpg     single 934x631 booth captures
Outputs: ../icon, ../thumbnails, ../badges, ../previews

Nothing here draws game content: every character, block and room is a
Studio capture. This script crops, grades lightly, and adds captions,
frames and badge rings.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "source"
RAW = SOURCE / "raw"
FONT = "C:/Windows/Fonts/seguibl.ttf"  # Segoe UI Black

NAVY = (20, 34, 74)
WHITE = (255, 255, 255)
YELLOW = (255, 210, 63)
RED = (220, 38, 38)
GREEN = (22, 163, 74)
BLUE = (37, 99, 235)
GOLD = (234, 179, 8)

THUMB = (1920, 1080)
MAX_THUMB_BYTES = 3 * 1024 * 1024  # Roblox: home page thumbnails under 3 MB
DOOR_LABEL_SIZE = 56
DOOR_LABEL_Y = 478
BADGE_PAD = 140


def font(size):
    return ImageFont.truetype(FONT, size)


def grade(img, color=1.12, contrast=1.05):
    img = ImageEnhance.Color(img).enhance(color)
    return ImageEnhance.Contrast(img).enhance(contrast)


def vignette(img, strength=0.22):
    w, h = img.size
    ys, xs = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xs - w / 2) / (w / 2)) ** 2 + ((ys - h / 2) / (h / 2)) ** 2) / np.sqrt(2)
    mask = 1 - strength * np.clip(d, 0, 1) ** 2.2
    arr = np.asarray(img, dtype=np.float64) * mask[..., None]
    return Image.fromarray(arr.astype(np.uint8))


def text_width(segments, size):
    f = font(size)
    return sum(f.getlength(text) for text, _ in segments)


def caption(img, segments, size, y, x=None, stroke=None):
    """Draws coloured text segments on one line, centred unless x is given."""
    f = font(size)
    stroke = stroke or max(6, size // 9)
    width = text_width(segments, size)
    x0 = (img.width - width) / 2 if x is None else x
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    cx = x0
    for text, _ in segments:
        sd.text((cx, y + size * 0.09), text, font=f, fill=(8, 14, 36, 170), stroke_width=stroke, stroke_fill=(8, 14, 36, 170))
        cx += f.getlength(text)
    shadow = shadow.filter(ImageFilter.GaussianBlur(size * 0.07))
    out = Image.alpha_composite(img.convert("RGBA"), shadow)
    draw = ImageDraw.Draw(out)
    cx = x0
    for text, fill in segments:
        draw.text((cx, y), text, font=f, fill=fill, stroke_width=stroke, stroke_fill=NAVY)
        cx += f.getlength(text)
    return out.convert("RGB")


def save_thumb(img, name):
    assert img.size == THUMB, img.size
    path = ROOT / "thumbnails" / name
    path.parent.mkdir(exist_ok=True)
    img.save(path, quality=92, subsampling=0, optimize=True)
    assert path.stat().st_size < MAX_THUMB_BYTES, (name, path.stat().st_size)
    return path


def plate(name):
    return vignette(grade(Image.open(SOURCE / f"plate_{name}.png").convert("RGB")))


def raw(name):
    return Image.open(RAW / f"{name}.jpg").convert("RGB")


def pad(img, px):
    """Grows the canvas by px on every side, repeating the backdrop at the edge."""
    arr = np.pad(np.asarray(img), ((px, px), (px, px), (0, 0)), mode="edge")
    return Image.fromarray(arr)


def square(img, cx, cy, side, out=512):
    half = side / 2
    box = (round(cx - half), round(cy - half), round(cx + half), round(cy + half))
    assert box[0] >= 0 and box[1] >= 0 and box[2] <= img.width and box[3] <= img.height, box
    return img.crop(box).resize((out, out), Image.LANCZOS)


# ---------------------------------------------------------------- thumbnails


def thumbnails():
    made = []
    boss = caption(plate("boss"), [("SPELL WORDS. ", WHITE), ("BEAT THE BRAIN!", YELLOW)], 100, 34)
    made.append(save_thumb(boss, "thumb-1-boss.jpg"))

    duel = caption(plate("duel"), [("1v1 ", YELLOW), ("SPELLING DUELS", WHITE)], 112, 40)
    made.append(save_thumb(duel, "thumb-2-duel.jpg"))

    hub = caption(plate("hub"), [("3 WAYS ", YELLOW), ("TO PLAY", WHITE)], 116, 44)
    # One label per lobby door, left to right: the duel, the bot duel, the boss fight.
    for label, door_x in (("DUEL", 234), ("PRACTICE", 960), ("BOSS FIGHT", 1686)):
        width = text_width([(label, YELLOW)], DOOR_LABEL_SIZE)
        hub = caption(hub, [(label, YELLOW)], DOOR_LABEL_SIZE, DOOR_LABEL_Y, x=door_x - width / 2)
    save_thumb(hub, "spare-lobby.jpg")  # not picked for the page; kept as a boss-free spare

    made.append(save_thumb(howto(), "thumb-3-how-to-play.jpg"))
    return made


def panel(img, crop, size):
    """Crop, fit to the panel width, and pad top and bottom with the backdrop."""
    w, h = size
    part = img.crop(crop)
    part = part.resize((w, round(part.height * w / part.width)), Image.LANCZOS)
    out = Image.new("RGB", size)
    top = (h - part.height) // 2
    out.paste(part.crop((0, 0, w, 1)).resize((w, max(top, 1))), (0, 0))
    out.paste(part.crop((0, part.height - 1, w, part.height)).resize((w, h - top - part.height + 1)), (0, top + part.height - 1))
    out.paste(part, (0, top))
    return grade(out)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius, fill=255)
    return mask


def howto():
    w, h = THUMB
    ys = np.linspace(0, 1, h)[:, None, None]
    top, bottom = np.array([34, 58, 120.0]), np.array([14, 24, 56.0])
    canvas = Image.fromarray(np.broadcast_to(top * (1 - ys) + bottom * ys, (h, w, 3)).astype(np.uint8))
    canvas = caption(canvas, [("SPELL WORDS TO ", WHITE), ("CAST SPELLS", YELLOW)], 104, 22)
    size = (570, 640)
    steps = [
        ("how_1", (190, 0, 760, 631), "TAP LETTERS", RED),
        ("how_2", (117, 0, 817, 631), "SPELL A WORD", GREEN),
        ("how_3", (150, 0, 790, 631), "CAST A SPELL", BLUE),
    ]
    for i, (name, crop, label, color) in enumerate(steps):
        x = 60 + i * (size[0] + 45)
        y = 300
        tile = panel(raw(name), crop, size)
        frame = Image.new("RGB", (size[0] + 16, size[1] + 16), WHITE)
        canvas.paste(frame, (x - 8, y - 8), rounded(frame, 44))
        canvas.paste(tile, (x, y), rounded(tile, 36))
        draw = ImageDraw.Draw(canvas)
        draw.ellipse((x + 6, y - 122, x + 96, y - 32), fill=color, outline=WHITE, width=6)
        f = font(60)
        num = str(i + 1)
        draw.text((x + 51 - f.getlength(num) / 2, y - 119), num, font=f, fill=WHITE)
        canvas = caption(canvas, [(label, WHITE)], 62, y - 118, x=x + 116, stroke=7)
    return canvas


# --------------------------------------------------------------------- icons


def glow(img, strength=0.35):
    """Lightens the middle of the backdrop so the subject separates from it."""
    w, h = img.size
    ys, xs = np.mgrid[0:h, 0:w]
    d = np.sqrt((xs - w / 2) ** 2 + (ys - h / 2) ** 2) / (w / 2)
    lift = strength * np.clip(1 - d, 0, 1) ** 1.5
    arr = np.asarray(img, dtype=np.float64)
    arr = arr + (255 - arr) * lift[..., None] * 0.6
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))


def icons():
    # icon.png is the pick (user, 2026-12-26): the polished Brain from
    # polished_brain.luau. The rest are the options that were not picked.
    specs = [
        ("icon.png", "icon_h", (470, 367, 520)),
        ("options/icon-b-letter-blocks.png", "icon_b", (462, 331, 600)),
        ("options/icon-d-zap-blocks.png", "icon_d", (467, 315.5, 631)),
        ("options/icon-e-star-block.png", "icon_e", (467, 318, 570)),
        ("options/icon-f-spell-caster.png", "icon_f", (444, 315.5, 631)),
        ("options/icon-g-block-and-orbs.png", "icon_g", (467, 302, 600)),
    ]
    made = []
    (ROOT / "icon").mkdir(exist_ok=True)
    for name, source, (cx, cy, side) in specs:
        img = vignette(grade(square(raw(source), cx, cy, side), 1.15, 1.06), 0.3)
        path = ROOT / "icon" / name
        path.parent.mkdir(exist_ok=True)
        img.save(path, optimize=True)
        made.append(path)
    return made


# -------------------------------------------------------------------- badges


def ring(img, color):
    """Coloured ring just inside the circle Roblox crops a badge to."""
    scale = 4
    big = Image.new("RGBA", (img.width * scale, img.height * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(big)
    edge = 6 * scale
    draw.ellipse((edge, edge, big.width - edge, big.height - edge), outline=(255, 255, 255, 255), width=26 * scale)
    inner = 11 * scale
    draw.ellipse((inner, inner, big.width - inner, big.height - inner), outline=color + (255,), width=16 * scale)
    overlay = big.resize(img.size, Image.LANCZOS)
    return Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")


def badges():
    # The two Brain badges are padded so the whole subject fits inside the ring.
    specs = [
        ("badge-1-brain-beater.png", pad(raw("badge_1"), BADGE_PAD), (492 + BADGE_PAD, 366 + BADGE_PAD, 780), GOLD),
        ("badge-2-duel-winner.png", raw("badge_2"), (467, 300, 590), BLUE),
        ("badge-3-seven-letters.png", raw("badge_3"), (484, 306, 520), GREEN),
        ("badge-4-team-brainstorm.png", pad(raw("badge_4"), BADGE_PAD), (467 + BADGE_PAD, 316 + BADGE_PAD, 716), RED),
    ]
    made = []
    (ROOT / "badges").mkdir(exist_ok=True)
    for name, img, (cx, cy, side), color in specs:
        out = ring(glow(grade(square(img, cx, cy, side), 1.15, 1.06), 0.3), color)
        path = ROOT / "badges" / name
        out.save(path, optimize=True)
        made.append(path)
    return made


# ------------------------------------------------------------------ previews


def circle(img):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, img.width - 1, img.height - 1), fill=255)
    out = Image.new("RGB", img.size, (245, 245, 245))
    out.paste(img, (0, 0), mask)
    return out


def previews(icon_paths, badge_paths, thumb_paths):
    out = ROOT / "previews"
    out.mkdir(exist_ok=True)
    # Icons large and at the sizes Roblox shrinks them to: the pick, then the rest.
    for name, paths in (("icon.png", icon_paths[:1]), ("icon-options-not-picked.png", icon_paths[1:])):
        cell = 340
        sheet = Image.new("RGB", (len(paths) * cell + 20, 320 + 170 + 60), (245, 245, 245))
        for i, path in enumerate(paths):
            img = Image.open(path)
            x = 20 + i * cell
            sheet.paste(img.resize((320, 320), Image.LANCZOS), (x, 20))
            sheet.paste(img.resize((150, 150), Image.LANCZOS), (x, 360))
            sheet.paste(img.resize((64, 64), Image.LANCZOS), (x + 170, 360))
        sheet.save(out / name)
    # Badges as the circular crop shows them, large and small.
    sheet = Image.new("RGB", (4 * 276 + 20, 256 + 110 + 40), (245, 245, 245))
    for i, path in enumerate(badge_paths):
        img = circle(Image.open(path))
        x = 20 + i * 276
        sheet.paste(img.resize((256, 256), Image.LANCZOS), (x, 20))
        sheet.paste(img.resize((75, 75), Image.LANCZOS), (x, 296))
    sheet.save(out / "badges.png")
    sheet = Image.new("RGB", (1920 + 30, 1080 + 30), (245, 245, 245))
    for i, path in enumerate(thumb_paths):
        img = Image.open(path).resize((960, 540), Image.LANCZOS)
        sheet.paste(img, (10 + (i % 2) * 970, 10 + (i // 2) * 550))
    sheet.save(out / "thumbnails.jpg", quality=90)


def main():
    thumb_paths = thumbnails()
    icon_paths = icons()
    badge_paths = badges()
    previews(icon_paths, badge_paths, thumb_paths)
    for path in thumb_paths + icon_paths + badge_paths:
        img = Image.open(path)
        print(f"{path.relative_to(ROOT)}  {img.width}x{img.height}  {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
