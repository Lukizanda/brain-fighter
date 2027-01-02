"""Two folded towels in a stack, 2.2 by 1.7, fold toward -Z."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, finish_all, solids, sweep

MAX_TRIS = 900
CLOTH = 0.075


def folded(bm, y, width, depth, layers):
    """A cloth laid back and forth on itself, `width` along X."""
    path, gap = [], CLOTH * 2.1
    for i in range(layers):
        ends = [(depth / 2, 0), (-depth / 2, 0)] if i % 2 == 0 else [(-depth / 2, 0), (depth / 2, 0)]
        row = y + CLOTH + i * gap
        path += [Vector((0, row, z)) for z, _ in ends]
        if i < layers - 1:
            s = -1 if i % 2 == 0 else 1
            path.append(Vector((0, row + gap / 2, s * (depth / 2 + gap * 0.5))))
    h = width / 2
    sweep(bm, path, [(-h, -CLOTH), (-h, CLOTH), (h, CLOTH), (h, -CLOTH)], up=None)
    return y + layers * gap


def build():
    m = solids("GymWainscot", "GymLine")
    top = folded(m["GymWainscot"], 0, 2.2, 1.6, 3)
    folded(m["GymLine"], top, 1.9, 1.35, 2)
    return finish_all(m)
