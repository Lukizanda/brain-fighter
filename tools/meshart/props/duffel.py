"""A stuffed gym bag lying along X, 4.4 long, 2.5 tall with its handles. GymVinyl
is the cloth."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, loft, pillow, solids, sweep

MAX_TRIS = 2500
COLUMNS = 24
STRAP = [(-0.14, -0.04), (0.14, -0.04), (0.14, 0.04), (-0.14, 0.04)]

# x, radius: fuller in the middle, nipped at the end panels
BODY = [(-2.14, 0.55), (-2.1, 0.8), (-1.95, 0.9), (-1.5, 0.98), (-0.7, 1.02), (0, 1.0), (0.7, 1.03),
        (1.5, 0.97), (1.95, 0.9), (2.1, 0.8), (2.14, 0.55)]


def section(x, r, grow=0.0):
    """A round bag sat on the floor: flat underneath, a little wide."""
    ring = []
    for k in range(COLUMNS):
        a = 2 * math.pi * k / COLUMNS
        y = 0.95 + (r + grow) * 0.98 * math.sin(a)
        ring.append(Vector((x, max(y, 0.02 - grow), (r + grow) * 1.06 * math.cos(a))))
    return ring


def build():
    m = solids("GymVinyl", "GymPaint", "GymLine", "GymSteelLight")
    cloth, strap, piping, metal = m["GymVinyl"], m["GymPaint"], m["GymLine"], m["GymSteelLight"]
    loft(cloth, [section(x, r) for x, r in BODY])
    for s in (-1, 1):
        sweep(piping, section(s * 1.98, 0.9), (0.06, 5), closed=True)
        loft(strap, [section(s * 2.1, 0.66), section(s * 2.17, 0.66), section(s * 2.2, 0.58)])
        # webbing round the bag, then up into the handle
        loft(strap, [section(s * 0.85 - 0.16, 0.9), section(s * 0.85 - 0.16, 1.02, 0.03),
                     section(s * 0.85 + 0.16, 1.02, 0.03), section(s * 0.85 + 0.16, 0.9)])
        sweep(strap, curve([(-0.85, 1.72, s * 0.62), (-0.72, 2.1, s * 0.42), (-0.35, 2.42, s * 0.2),
                            (0.35, 2.42, s * 0.2), (0.72, 2.1, s * 0.42), (0.85, 1.72, s * 0.62)], 4),
              STRAP, up=(0, 0.5, s))
        pillow(cloth, (0, 0.85, s * 0.98), (0.6, 0.5, 0.2), 0.4, 6, 14)
    block(strap, -0.42, 0.42, 2.3, 2.52, -0.3, 0.3, 0.09, 2)
    block(metal, -1.75, 1.75, 1.9, 1.99, -0.06, 0.06, 0.02)
    block(metal, 1.3, 1.62, 1.95, 2.06, -0.1, 0.1, 0.03)
    return finish_all(m)
