"""Builds the artist-review icon candidate and the comparison sheet.

    python make_candidate.py

Inputs (this folder): icon_candidate_raw.jpg    the beauty capture
                      icon_candidate_matte.jpg  the same shot with PASS = "matte"
Outputs (this folder): icon-candidate.png (512x512), compare.png

The matte (backdrop blue, body black, brows red, other face features white)
cuts the Brain out
of the capture, so the backdrop can be a gold glow and a heavy dark line can
go round the body, round the eyes and mustache, and round each brow (so a
brow that overlaps its eye keeps its own line). Every pixel of the
character is still the Studio capture.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFont
from scipy import ndimage

HERE = Path(__file__).resolve().parent
CURRENT_ICON = HERE.parent / "icon" / "icon.png"
FONT = "C:/Windows/Fonts/seguisb.ttf"

SCALE = 2  # work at twice the capture size so the lines come out smooth
OUT = 512
MARGIN = 0.035  # empty backdrop round the outlined subject, as a share of the icon
BODY_LINE = 7.5  # outline widths in icon pixels (at 512)
FACE_LINE = 4.5
LINE_COLOR = np.array([48, 10, 18.0])
GLOW_CENTRE = np.array([255, 232, 120.0])
GLOW_EDGE = np.array([240, 158, 22.0])
MATTE_BLUE_SPAN = 150.0  # how much bluer than red/green the matte backdrop is
MATTE_WHITE = 170
MATTE_RED_SPAN = 110  # how much redder than green/blue a brow is in the matte
V1 = HERE / "icon-candidate-v1.png"
SHEET_BG = (245, 245, 245)


def load(name):
    img = Image.open(HERE / name).convert("RGB")
    return img.resize((img.width * SCALE, img.height * SCALE), Image.LANCZOS)


def grow(mask, px):
    """Round dilation with a soft edge: 1 inside the mask, fading out at px."""
    dist = ndimage.distance_transform_edt(~mask)
    return np.clip(px + 1 - dist, 0, 1)


def candidate():
    beauty = ImageEnhance.Contrast(ImageEnhance.Color(load("icon_candidate_raw.jpg")).enhance(1.18)).enhance(1.06)
    matte = np.asarray(load("icon_candidate_matte.jpg"), dtype=np.float64)
    blue = matte[..., 2] - np.maximum(matte[..., 0], matte[..., 1])
    alpha = 1 - np.clip(blue / MATTE_BLUE_SPAN, 0, 1)
    subject = alpha > 0.5
    face = (matte.min(axis=2) > MATTE_WHITE) & subject
    face = ndimage.binary_opening(face, iterations=2)
    brow = (matte[..., 0] - np.maximum(matte[..., 1], matte[..., 2]) > MATTE_RED_SPAN) & subject
    brow = ndimage.binary_opening(brow, iterations=2)

    ys, xs = np.nonzero(subject)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    span = max(x1 - x0, y1 - y0)
    px = span / (OUT * (1 - 2 * MARGIN) - 2 * BODY_LINE)  # working pixels per icon pixel
    side = round(OUT * px)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    left, top = round(cx - side / 2), round(cy - side / 2)

    # Paste everything into a square canvas, which may reach past the capture.
    h, w = subject.shape

    def window(arr, fill=0.0):
        out = np.full((side, side) + arr.shape[2:], fill, dtype=np.float64)
        sx0, sy0 = max(left, 0), max(top, 0)
        sx1, sy1 = min(left + side, w), min(top + side, h)
        out[sy0 - top : sy1 - top, sx0 - left : sx1 - left] = arr[sy0:sy1, sx0:sx1]
        return out

    rgb = window(np.asarray(beauty, dtype=np.float64))
    a = window(alpha)
    body_line = grow(window(subject.astype(float)) > 0.5, BODY_LINE * px)
    face_mask = window(face.astype(float)) > 0.5
    brow_mask = window(brow.astype(float)) > 0.5
    brow_soft = grow(brow_mask, 0)
    face_line = grow(face_mask, FACE_LINE * px) * (1 - grow(face_mask, 0)) * (1 - brow_soft)
    brow_line = grow(brow_mask, FACE_LINE * px) * (1 - brow_soft)
    face_line = np.maximum(face_line, brow_line)

    gy, gx = np.mgrid[0:side, 0:side]
    d = np.sqrt((gx - side / 2) ** 2 + (gy - side * 0.52) ** 2) / (side * 0.72)
    t = np.clip(d, 0, 1)[..., None] ** 1.6
    img = GLOW_CENTRE * (1 - t) + GLOW_EDGE * t

    img = img * (1 - body_line[..., None]) + LINE_COLOR * body_line[..., None]
    img = img * (1 - a[..., None]) + rgb * a[..., None]
    img = img * (1 - face_line[..., None]) + LINE_COLOR * face_line[..., None]
    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize((OUT, OUT), Image.LANCZOS)
    out.save(HERE / "icon-candidate.png", optimize=True)
    return out


def compare(new):
    old = Image.open(CURRENT_ICON).convert("RGB")
    columns = [("Current icon", old), ("Artist candidate", new)]
    if V1.exists():
        columns.insert(1, ("First candidate", Image.open(V1).convert("RGB")))
    sizes = (320, 150, 64)
    pad, label_h = 24, 34
    col_w = sum(sizes) + pad * (len(sizes) - 1)
    sheet = Image.new("RGB", (pad + (col_w + pad) * len(columns), pad * 2 + label_h + sizes[0]), SHEET_BG)
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(FONT, 22)
    for i, (label, img) in enumerate(columns):
        x = pad + i * (col_w + pad)
        draw.text((x, pad - 6), label, font=font, fill=(30, 30, 30))
        for size in sizes:
            sheet.paste(img.resize((size, size), Image.LANCZOS), (x, pad + label_h))
            x += size + pad
    sheet.save(HERE / "compare.png")


if __name__ == "__main__":
    compare(candidate())
