"""python tools/meshart/brain_build.py [shot ...]

Builds the Brain's lobes (GLB, manifest) and the renders of the
current look, the previous version (brain_lobes_v1.glb, if there) and the new into build/meshart/brain/. Name shots to redo only those.
"""
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from brain_constants import C  # noqa: E402

OUT = HERE.parents[1] / "build/meshart/brain"
BLENDER = os.environ.get("BLENDER", "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe")
SHOTS = ("front", "side", "top", "back", "open", "squash_hit", "squash_landing")
AT_ONCE, THREADS = 4, 3  # Blenders, and cores for each
LOOKS = {"current": "Current", "previous": "Previous version", "new": "New"}
BACKDROP = (150, 166, 184, 255)
OUTLINE_PX = 5  # an odd window: about 2 pixels each side of the edge
FONT_SIZE, LABEL_AT = 34, (24, 20)


def blender(script, *args):
    return [BLENDER, "--background", "--factory-startup", "-t", str(THREADS), "--python-exit-code", "1",
            "--python", str(HERE / script), "--", *map(str, args)]


def run_all(commands):
    """A few at a time; raises if any of them failed."""
    with ThreadPoolExecutor(AT_ONCE) as pool:
        runs = list(pool.map(lambda c: subprocess.run(c, capture_output=True, text=True), commands))
    for run in runs:
        if run.returncode:
            raise SystemExit(run.stderr)


def outlined(raw, name):
    """Dark line wherever face, body and backdrop meet."""
    beauty = Image.open(raw / f"{name}.beauty.png").convert("RGBA")
    picture = Image.alpha_composite(Image.new("RGBA", beauty.size, BACKDROP), beauty).convert("RGB")
    mask = np.array(Image.open(raw / f"{name}.mask.png").convert("RGB")).astype(int)
    kind = np.where(mask[..., 0] > 200, 2, np.where(mask[..., 1] > 200, 1, 0)).astype(np.uint8)
    spread = Image.fromarray(kind * 100)
    grown, shrunk = (np.array(spread.filter(f(OUTLINE_PX))) for f in (ImageFilter.MaxFilter, ImageFilter.MinFilter))
    line = Image.fromarray(((grown != shrunk) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    picture.paste(C.OUTLINE_COLOR, mask=line)
    return picture


def sheet(raw, shot):
    looks = [look for look in LOOKS if (raw / f"{shot}.{look}.beauty.png").exists()]
    pictures = [outlined(raw, f"{shot}.{look}") for look in looks]
    width, height = pictures[0].size
    both = Image.new("RGB", (width * len(pictures), height))
    draw, font = ImageDraw.Draw(both), ImageFont.load_default(FONT_SIZE)
    for i, (picture, look) in enumerate(zip(pictures, looks)):
        both.paste(picture, (i * width, 0))
        draw.text((i * width + LABEL_AT[0], LABEL_AT[1]), LOOKS[look], "white", font, stroke_width=2, stroke_fill="black")
    both.save(OUT / f"{shot}.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    shots = sys.argv[1:] or SHOTS
    for shot in shots:  # so that a failed build leaves no old picture behind
        (OUT / f"{shot}.png").unlink(missing_ok=True)
    with tempfile.TemporaryDirectory() as raw:
        run_all([blender("build.py", "brain_lobes", OUT)] + [blender("brain_scene.py", raw, s) for s in shots])
        for shot in shots:
            sheet(Path(raw), shot)
    (OUT / "brain_lobes.png").unlink()  # build.py's preview sinks them in its floor


if __name__ == "__main__":
    main()
