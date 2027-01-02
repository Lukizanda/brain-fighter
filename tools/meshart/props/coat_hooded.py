"""A hooded school coat on a peg, seen from the front. Origin: 3.2 under the peg.
GymVinyl is the cloth."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, loft, pillow, solids, sweep

MAX_TRIS = 2400
COLUMNS = 28

# y, half width, half depth, z of the middle, how deep the folds run
BODY = [(0.0, 0.92, 0.36, 0.02, 0.085), (0.06, 0.98, 0.41, 0.02, 0.085), (0.7, 0.92, 0.4, 0.02, 0.07),
        (1.4, 0.84, 0.38, 0.03, 0.045), (2.1, 0.82, 0.38, 0.05, 0.02), (2.6, 0.78, 0.36, 0.08, 0.0),
        (2.88, 0.62, 0.31, 0.1, 0.0), (3.05, 0.36, 0.24, 0.12, 0.0)]


def cloth_ring(y, hx, hz, z, fold):
    ring = []
    for k in range(COLUMNS):
        a = 2 * math.pi * k / COLUMNS
        r = 1 + fold * math.cos(7 * a + 0.6)
        ring.append(Vector((hx * r * math.cos(a), y, z + hz * (1 + (r - 1) * 2) * math.sin(a))))
    return ring


def sleeve(bm, side, cuff):
    path = curve([(side * 0.55, 2.68, 0.06), (side * 0.9, 2.25, 0.04), (side * 1.08, 1.35, -0.02),
                  (side * 1.1, 0.42, -0.1)], 4)
    rings_at = [0.3, 0.33, 0.31, 0.3, 0.29, 0.29, 0.28, 0.28, 0.27, 0.27, 0.26, 0.27, 0.27]
    rings = []
    for i, p in enumerate(path):
        r = rings_at[i] * (1 + 0.05 * math.cos(i * 1.9))
        rings.append([p + Vector((math.cos(t) * r, 0.1 * math.cos(t) * -side * r, math.sin(t) * r))
                      for t in (2 * math.pi * k / 10 for k in range(10))])
    loft(bm, rings)
    end = path[-1]
    loft(cuff, [[end + Vector((math.cos(t) * r, y, math.sin(t) * r)) for t in
                 (2 * math.pi * k / 10 for k in range(10))] for r, y in ((0.26, -0.16), (0.3, -0.12), (0.3, 0.1), (0.26, 0.13))])


def build():
    m = solids("GymVinyl", "GymLine", "GymPaint")
    cloth, trim, dark = m["GymVinyl"], m["GymLine"], m["GymPaint"]
    loft(cloth, [cloth_ring(*row) for row in BODY])
    for s in (-1, 1):
        sleeve(cloth, s, dark)
        # slanted pocket with a welt along its mouth
        block(cloth, s * 0.45 - 0.24, s * 0.45 + 0.24, 0.62, 1.22, -0.46, -0.28, 0.07, 2)
        block(dark, s * 0.45 - 0.26, s * 0.45 + 0.26, 1.14, 1.24, -0.48, -0.3, 0.03)
    # front placket and its toggles
    sweep(dark, curve([(0, 0.06, -0.43), (0, 1.0, -0.41), (0, 2.0, -0.37), (0, 2.75, -0.3)], 3),
          [(-0.07, -0.05), (0.07, -0.05), (0.07, 0.05), (-0.07, 0.05)], up=(0, 0, -1))
    for y, z in ((0.75, -0.47), (1.35, -0.45), (1.95, -0.43), (2.45, -0.4)):
        block(trim, -0.17, 0.17, y - 0.045, y + 0.045, z - 0.05, z + 0.04, 0.03)
    # the hood, slumped over the peg, with a rolled edge and its dark inside
    pillow(cloth, (0, 3.05, 0.1), (0.62, 0.48, 0.46), 0.85, 8, 16)
    rim = [Vector((0.42 * math.cos(t), 2.98 + 0.34 * math.sin(t), -0.3 - 0.06 * math.sin(t)))
           for t in (2 * math.pi * k / 16 for k in range(16))]
    sweep(cloth, rim, (0.1, 6), closed=True)
    pillow(dark, (0, 2.98, -0.27), (0.4, 0.32, 0.1), 1.0, 6, 14)
    for s in (-1, 1):
        sweep(trim, curve([(s * 0.16, 2.68, -0.4), (s * 0.18, 2.4, -0.44), (s * 0.15, 2.12, -0.45)], 3), (0.035, 5))
    return finish_all(m)
