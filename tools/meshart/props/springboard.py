"""A gymnastics springboard, high end toward +Z. 4.8 wide, 3.3 deep."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, solids, sweep

MAX_TRIS = 1900


def slab(half, thick):
    return [(-half, -thick), (half, -thick), (half, thick), (-half, thick)]


def build():
    m = solids("GymSteel", "GymSteelLight", "GymTimber", "GymPaint", "GymLine")
    base, spring, wood, grip, line = (m[r] for r in m)
    for x in (-1.9, 1.9):
        block(base, x - 0.22, x + 0.22, 0, 0.22, -1.5, 1.6, 0.06)
    for z in (-1.3, 1.4):
        block(base, -2.0, 2.0, 0.02, 0.2, z - 0.18, z + 0.18, 0.05)
    deck = [(0, 0.3, -1.6), (0, 0.5, -0.9), (0, 0.85, 0), (0, 1.2, 0.9), (0, 1.38, 1.65)]
    sweep(wood, curve(deck, 4), slab(2.4, 0.1), up=(0, 1, 0))
    sweep(grip, [p + Vector((0, 0.1, 0)) for p in curve(deck[1:], 4)], slab(2.05, 0.05), up=(0, 1, 0))
    tip = curve(deck[3:], 4)
    sweep(line, [p + Vector((0, 0.13, 0)) for p in tip[1:3]], slab(2.05, 0.04), up=(0, 1, 0))
    # four coil springs under the high end
    for x in (-1.5, -0.5, 0.5, 1.5):
        coil = []
        for i in range(4 * 10 + 1):
            a = 2 * math.pi * i / 10
            coil.append(Vector((x + 0.27 * math.cos(a), 0.15 + 0.95 * i / 40, 0.95 + 0.27 * math.sin(a))))
        sweep(spring, coil, (0.06, 4))
    return finish_all(m)
