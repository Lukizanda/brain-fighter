"""Paint the school-gym skybox: a clean gradient by elevation, no photo detail.

The colour depends only on how far above or below the horizon a direction
points, so the four side faces are one image and the top and bottom faces are
round. Three files come out: side.png, up.png, down.png.

Usage: python tools/sky/make_gym_sky.py <out_dir>
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024
DITHER = 1.5  # in 8-bit steps; hides banding in the slow gradients
SEED = 7

# (elevation in degrees, colour). Straight down is -90, the horizon 0, the
# zenith 90. The hues are the gym palette's: cream wall at the horizon, the
# wainscot's grey-green above it, the painted key's slate navy overhead.
STOPS = [
    (-90, (58, 74, 96)),
    (-30, (96, 118, 134)),
    (-8, (176, 184, 180)),
    (0, (240, 226, 200)),
    (6, (226, 222, 204)),
    (18, (176, 200, 200)),
    (40, (122, 162, 178)),
    (90, (72, 108, 142)),
]


def colour_at(elevation_deg: np.ndarray) -> np.ndarray:
    xs = np.array([s[0] for s in STOPS], dtype=np.float64)
    out = np.empty(elevation_deg.shape + (3,), dtype=np.float64)
    for channel in range(3):
        ys = np.array([s[1][channel] for s in STOPS], dtype=np.float64)
        out[..., channel] = np.interp(elevation_deg, xs, ys)
    return out


def save(rgb: np.ndarray, path: Path, rng: np.random.Generator) -> None:
    noisy = rgb + rng.uniform(-DITHER, DITHER, rgb.shape[:2] + (1,))
    Image.fromarray(np.clip(noisy, 0, 255).astype(np.uint8), "RGB").save(path)


def main() -> None:
    out_dir = Path(sys.argv[1])
    out_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)

    # Pixel centres across a cube face, -1..1. Row 0 is the top of the image.
    axis = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    u, v = np.meshgrid(axis, -axis)

    side = np.degrees(np.arctan2(v, np.sqrt(1 + u * u)))
    cap = np.degrees(np.arctan2(1, np.sqrt(u * u + v * v)))

    save(colour_at(side), out_dir / "side.png", rng)
    save(colour_at(cap), out_dir / "up.png", rng)
    save(colour_at(-cap), out_dir / "down.png", rng)

    # A strip for looking at: straight down to straight up, left to right.
    strip = colour_at(np.tile(np.linspace(-90, 90, 900), (120, 1)))
    save(strip, out_dir / "preview_strip.png", rng)


if __name__ == "__main__":
    main()
