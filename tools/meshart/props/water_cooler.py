"""A bottle water cooler, taps toward -Z. 2.7 wide, 7.8 tall. Crystal is the
bottle: place it see-through."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, solids, spin, sweep

MAX_TRIS = 2400

BOTTLE = [(0.5, 4.55), (0.55, 4.75), (1.02, 5.05), (1.15, 5.25), (1.15, 5.65), (1.06, 5.75), (1.06, 5.85),
          (1.15, 5.95), (1.15, 6.45), (1.06, 6.55), (1.06, 6.65), (1.15, 6.75), (1.15, 7.45), (1.05, 7.68),
          (0.8, 7.8), (0, 7.72)]


def build():
    m = solids("GymSteel", "GymDoor", "GymPaint", "GymSteelLight", "GymWainscot", "Crystal")
    block(m["GymSteel"], -1.2, 1.2, 0, 0.4, -1.05, 1.1, 0.06)
    # cabinet: a full lower half, a recessed bay for the taps, a brow over it
    white = m["GymDoor"]
    block(white, -1.3, 1.3, 0.35, 2.25, -1.25, 1.2, 0.16, 2)
    block(white, -1.24, 1.24, 2.1, 4.1, -0.55, 1.14, 0.08)
    for s in (-1, 1):
        block(white, min(s * 0.98, s * 1.27), max(s * 0.98, s * 1.27), 2.0, 4.0, -1.18, 0, 0.06)
    block(white, -1.3, 1.3, 3.5, 4.3, -1.25, 1.2, 0.16, 2)
    block(m["GymPaint"], -1.0, 1.0, 2.2, 3.6, -0.64, -0.5, 0.03)
    spin(white, [(0.95, 4.2), (0.95, 4.42), (0.78, 4.62), (0, 4.62)], 20)
    block(m["GymSteelLight"], -0.85, 0.85, 2.22, 2.36, -1.42, -0.6, 0.05)
    for i in range(5):
        x = -0.6 + 0.3 * i
        block(m["GymSteel"], x - 0.05, x + 0.05, 2.34, 2.39, -1.34, -0.72, 0.01)
    for x, role in ((-0.45, "GymWainscot"), (0.45, "GymPaint")):
        sweep(m["GymSteelLight"], curve([(x, 3.25, -0.55), (x, 3.25, -0.9), (x, 3.0, -1.0)], 3), (0.12, 8))
        block(m[role], x - 0.16, x + 0.16, 3.28, 3.48, -1.2, -0.72, 0.06, 2)
    # a pressed panel and its vent
    block(white, -1.0, 1.0, 0.65, 1.95, -1.31, -1.2, 0.05)
    for y in (0.95, 1.2, 1.45):
        block(m["GymSteel"], -0.6, 0.6, y, y + 0.09, -1.34, -1.28, 0.02)
    spin(m["Crystal"], BOTTLE, 24)
    return finish_all(m)
