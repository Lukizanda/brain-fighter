"""A varsity jacket on a peg: cloth body, pale sleeves, ribbed hem and cuffs.
Origin: 3.2 under the peg, as coat_hooded. GymVinyl is the cloth."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, loft, solids, sweep

MAX_TRIS = 2200
COLUMNS = 28
RIB_COLUMNS = 28

BODY = [(0.95, 0.8, 0.34, 0.02, 0.05), (1.1, 0.94, 0.42, 0.02, 0.06), (1.5, 0.9, 0.41, 0.02, 0.045),
        (2.1, 0.84, 0.39, 0.05, 0.02), (2.6, 0.78, 0.36, 0.08, 0.0), (2.88, 0.6, 0.31, 0.1, 0.0),
        (3.02, 0.4, 0.26, 0.12, 0.0)]


def cloth_ring(y, hx, hz, z, fold):
    ring = []
    for k in range(COLUMNS):
        a = 2 * math.pi * k / COLUMNS
        r = 1 + fold * math.cos(6 * a + 0.3)
        ring.append(Vector((hx * r * math.cos(a), y, z + hz * (1 + (r - 1) * 1.6) * math.sin(a))))
    return ring


def band(bm, center, hx, hz, y0, y1, columns):
    """Ribbed knit: every other column stands proud."""
    rows = []
    for y, grow in ((y0, 0.9), (y0 + 0.04, 1.0), (y1 - 0.04, 1.0), (y1, 0.9)):
        rows.append([center + Vector((hx * grow * (1 if k % 2 else 0.94) * math.cos(t), y,
                                      hz * grow * (1 if k % 2 else 0.94) * math.sin(t)))
                     for k, t in ((k, 2 * math.pi * k / columns) for k in range(columns))])
    loft(bm, rows)


def build():
    m = solids("GymVinyl", "GymLine", "GymPaint")
    cloth, pale, dark = m["GymVinyl"], m["GymLine"], m["GymPaint"]
    loft(cloth, [cloth_ring(*row) for row in BODY])
    band(dark, Vector((0, 0, 0.02)), 0.83, 0.37, 0.6, 1.0, RIB_COLUMNS)
    for s in (-1, 1):
        path = curve([(s * 0.55, 2.7, 0.06), (s * 0.92, 2.25, 0.04), (s * 1.1, 1.4, -0.02), (s * 1.12, 0.62, -0.1)], 4)
        rings = []
        for i, p in enumerate(path):
            r = (0.34 - 0.005 * i) * (0.55 if i == 0 else 1) * (1 + 0.05 * math.cos(i * 1.9))
            rings.append([p + Vector((math.cos(t) * r, -0.1 * s * math.cos(t) * r, math.sin(t) * r))
                          for t in (2 * math.pi * k / 10 for k in range(10))])
        loft(pale, rings)
        band(dark, path[-1], 0.27, 0.27, -0.28, 0.06, 14)
        block(dark, s * 0.46 - 0.05, s * 0.46 + 0.05, 1.3, 1.85, -0.47, -0.3, 0.03)
    # snaps down the closed front
    sweep(dark, curve([(0, 1.02, -0.43), (0, 1.5, -0.42), (0, 2.1, -0.38), (0, 2.72, -0.3)], 2),
          [(-0.05, -0.04), (0.05, -0.04), (0.05, 0.04), (-0.05, 0.04)], up=(0, 0, -1))
    for y, z in ((1.2, -0.48), (1.65, -0.46), (2.1, -0.43), (2.5, -0.4)):
        block(pale, -0.07, 0.07, y - 0.07, y + 0.07, z - 0.04, z + 0.04, 0.03)
    # the chest letter's patch, left blank
    block(pale, 0.3, 0.62, 2.0, 2.36, -0.42, -0.28, 0.05)
    # ribbed stand-up collar
    band(dark, Vector((0, 0, 0.1)), 0.44, 0.3, 2.92, 3.24, 20)
    return finish_all(m)
