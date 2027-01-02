"""python tools/meshart/brain_looks.py

Bakes the Brain's shading (shade.png, the one texture to upload) and renders
him flat, shaded, and shaded in other colours, into build/meshart/brain/looks/.
"""
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from brain_build import FONT_SIZE, LABEL_AT, OUT, blender, outlined, run_all  # noqa: E402

LOOKS_OUT = OUT / "looks"
RED = "214,48,40"  # phase 1
COMPARE = {"Flat (today)": f"flat:{RED}", "Shaded": f"shaded:{RED}"}
COMPARE_VIEWS = ("front", "side", "back", "open")
# Examples only: none of these is in the game.
VARIANTS = {
    "Red (today)": f"shaded:{RED}", "Pink": "shaded:238,140,160", "Green": "shaded:110,170,80",
    "Ice": "shaded:130,190,225", "Purple": "shaded:130,80,180", "Gold": "shaded:226,170,60",
}
COLUMNS = 3


def sheet(raw, view, looks, columns, path):
    font = ImageFont.load_default(FONT_SIZE)
    pictures = [outlined(raw, f"{view}.{i}") for i in range(len(looks))]
    w, h = pictures[0].size
    both = Image.new("RGB", (w * columns, h * -(-len(looks) // columns)))
    draw = ImageDraw.Draw(both)
    for i, (label, picture) in enumerate(zip(looks, pictures)):
        x, y = i % columns * w, i // columns * h
        both.paste(picture, (x, y))
        draw.text((x + LABEL_AT[0], y + LABEL_AT[1]), label, "white", font, stroke_width=2, stroke_fill="black")
    both.save(path)


def main():
    LOOKS_OUT.mkdir(parents=True, exist_ok=True)
    texture = LOOKS_OUT / "shade.png"
    run_all([blender("brain_shade.py", "bake", texture)])
    with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
        def job(raw, view, looks):
            return blender("brain_shade.py", "render", texture, raw, view, *(f"{i}={r}" for i, r in enumerate(looks.values())))
        run_all([job(a, view, COMPARE) for view in COMPARE_VIEWS] + [job(b, "front", VARIANTS)])
        for view in COMPARE_VIEWS:
            sheet(Path(a), view, COMPARE, len(COMPARE), LOOKS_OUT / f"{view}.png")
        sheet(Path(b), "front", VARIANTS, COLUMNS, LOOKS_OUT / "variants.png")


if __name__ == "__main__":
    main()
