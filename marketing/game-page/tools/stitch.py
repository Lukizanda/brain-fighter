"""Stitch a grid of narrow-angle Studio captures into one large frame.

The Studio viewport is smaller than a 1920x1080 thumbnail, so each shot is
taken as a grid of tiles from one camera position, each tile looking at a
different part of the final picture with a narrower field of view. All tiles
share the camera position, so each maps onto the final image plane exactly
(a pure rotation), and this script reprojects and feather-blends them.

    python stitch.py plan  <px,py,pz> <lx,ly,lz> <fov> [--size 1920x1080]
                           [--grid 2x2] [--viewport 934x631]
        prints the tile field of view and one look-at point per tile

    python stitch.py build <px,py,pz> <lx,ly,lz> <fov> <out.png> <tile files...>
                           [--size ...] [--grid ...]
        tiles in the order `plan` printed them (row by row, left to right)

Roblox cameras: FieldOfView is vertical, in degrees; the camera looks down
its -Z axis; `CFrame.lookAt` keeps world +Y up.
"""

import argparse
import math
import sys

import numpy as np
from PIL import Image

MARGIN = 1.06  # tile field of view beyond the bare minimum, for the blend
FAR = 1000.0  # studs from the camera to each look-at point
WORLD_UP = np.array([0.0, 1.0, 0.0])


def vec(text):
    return np.array([float(v) for v in text.split(",")])


def pair(text):
    a, b = text.lower().split("x")
    return int(a), int(b)


def frame(pos, look):
    """Camera basis (forward, right, up) of CFrame.lookAt(pos, look)."""
    f = look - pos
    f = f / np.linalg.norm(f)
    r = np.cross(f, WORLD_UP)
    r = r / np.linalg.norm(r)
    u = np.cross(r, f)
    return f, r, u


def rays(basis, fov, width, height, xs, ys):
    """World directions through output pixels (xs, ys) of the final frame."""
    f, r, u = basis
    t = math.tan(math.radians(fov) / 2)
    dx = (xs + 0.5 - width / 2) / (height / 2) * t
    dy = -(ys + 0.5 - height / 2) / (height / 2) * t
    return f + dx[..., None] * r + dy[..., None] * u


def cells(width, height, cols, rows):
    for j in range(rows):
        for i in range(cols):
            yield (i * width / cols, j * height / rows, (i + 1) * width / cols, (j + 1) * height / rows)


def plan(pos, look, fov, size, grid, viewport):
    width, height = size
    cols, rows = grid
    basis = frame(pos, look)
    aspect = viewport[0] / viewport[1]
    targets = []
    need = 0.0
    for x0, y0, x1, y1 in cells(width, height, cols, rows):
        centre = rays(basis, fov, width, height, np.array([(x0 + x1) / 2 - 0.5]), np.array([(y0 + y1) / 2 - 0.5]))[0]
        target = pos + centre / np.linalg.norm(centre) * FAR
        tf, tr, tu = frame(pos, target)
        cx = np.array([x0, x1, x0, x1, (x0 + x1) / 2, (x0 + x1) / 2, x0, x1])
        cy = np.array([y0, y0, y1, y1, y0, y1, (y0 + y1) / 2, (y0 + y1) / 2])
        d = rays(basis, fov, width, height, cx, cy)
        z = d @ tf
        need = max(need, np.max(np.abs(d @ tu) / z), np.max(np.abs(d @ tr) / z) / aspect)
        targets.append(target)
    tile_fov = math.degrees(2 * math.atan(need * MARGIN))
    return tile_fov, targets


def sample(img, px, py):
    """Bilinear sample of img (h, w, 3 float) at float pixel coords."""
    h, w = img.shape[:2]
    px = np.clip(px - 0.5, 0, w - 1.001)
    py = np.clip(py - 0.5, 0, h - 1.001)
    x0 = px.astype(np.int32)
    y0 = py.astype(np.int32)
    fx = (px - x0)[..., None]
    fy = (py - y0)[..., None]
    top = img[y0, x0] * (1 - fx) + img[y0, x0 + 1] * fx
    bottom = img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x0 + 1] * fx
    return top * (1 - fy) + bottom * fy


def build(pos, look, fov, size, grid, files, out, tile_fov_used=None):
    width, height = size
    first = Image.open(files[0])
    viewport = first.size
    tile_fov, targets = plan(pos, look, fov, size, grid, viewport)
    if tile_fov_used:
        if tile_fov_used < tile_fov / MARGIN:
            sys.exit(f"tiles shot at {tile_fov_used} cannot cover the frame; need {tile_fov / MARGIN:.3f}")
        tile_fov = tile_fov_used
    if len(files) != len(targets):
        sys.exit(f"expected {len(targets)} tiles, got {len(files)}")
    basis = frame(pos, look)
    ys, xs = np.mgrid[0:height, 0:width].astype(np.float64)
    d = rays(basis, fov, width, height, xs, ys)
    t = math.tan(math.radians(tile_fov) / 2)
    total = np.zeros((height, width, 3))
    weight = np.zeros((height, width, 1))
    for path, target in zip(files, targets):
        img = np.asarray(Image.open(path).convert("RGB"), dtype=np.float64)
        th, tw = img.shape[:2]
        tf, tr, tu = frame(pos, target)
        z = d @ tf
        px = tw / 2 + (d @ tr) / z / t * (th / 2)
        py = th / 2 - (d @ tu) / z / t * (th / 2)
        edge = np.minimum(np.minimum(px, tw - px), np.minimum(py, th - py))
        w = np.clip(edge / (0.08 * th), 0, 1)[..., None] ** 2
        w = np.where((z > 0)[..., None], w, 0)
        total += sample(img, px, py) * w
        weight += w
    if weight.min() <= 0:
        print("warning: some pixels are not covered by any tile", file=sys.stderr)
    result = total / np.maximum(weight, 1e-6)
    Image.fromarray(np.clip(result + 0.5, 0, 255).astype(np.uint8)).save(out)
    print(f"wrote {out} {width}x{height} from {len(files)} tiles of {viewport[0]}x{viewport[1]}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["plan", "build"])
    parser.add_argument("pos", type=vec)
    parser.add_argument("look", type=vec)
    parser.add_argument("fov", type=float)
    parser.add_argument("rest", nargs="*")
    parser.add_argument("--size", type=pair, default=(1920, 1080))
    parser.add_argument("--grid", type=pair, default=(2, 2))
    parser.add_argument("--viewport", type=pair, default=(934, 631))
    parser.add_argument("--tile-fov", type=float, help="the field of view the tiles were shot at, if not the planned one")
    args = parser.parse_args()
    if args.mode == "plan":
        tile_fov, targets = plan(args.pos, args.look, args.fov, args.size, args.grid, args.viewport)
        print(f"tile_fov {tile_fov:.3f}")
        for target in targets:
            print("[" + ", ".join(f"{v:.2f}" for v in target) + "]")
    else:
        build(args.pos, args.look, args.fov, args.size, args.grid, args.rest[1:], args.rest[0], args.tile_fov)


if __name__ == "__main__":
    main()
