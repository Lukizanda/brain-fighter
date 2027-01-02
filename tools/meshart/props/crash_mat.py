"""A three-panel folding crash mat, 12.1 square, 1.45 thick. GymPaint is the
vinyl; the panels hinge along X."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, catmull, curve, finish_all, loft, solids, sweep

MAX_TRIS = 3600
HALF, TOP = 6.05, 1.45
PANEL = 2 * HALF / 3


def ring(half_x, half_z, r, y, steps=5):
    out = []
    for q, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(steps + 1):
            a = math.pi / 2 * (q + i / steps)
            out.append(Vector((sx * (half_x - r) + r * math.cos(a), y, sz * (half_z - r) + r * math.sin(a))))
    return out


def wrap(bm, sx, sz):
    """A corner patch: the mat's own rounded corner, a little larger."""
    size, g = 1.5, 0.07
    profile = [(0.0, 0.02), (0.0, 1.1), (0.1, 1.33), (0.24, 1.42), (0.34, TOP)]  # inset, y
    rows = []
    for inset, y in profile:
        out = HALF + g - inset
        r = 0.32
        rows.append([Vector((sx * x, y + g * 0.6, sz * z)) for x, z in
                     [(out, HALF - size)] +
                     [(out - r + r * math.cos(a), out - r + r * math.sin(a)) for a in
                      (math.pi / 2 * i / 4 for i in range(5))] + [(HALF - size, out)]])
    inner = [Vector((sx * (HALF - size), y + g * 0.6, sz * (HALF - size))) for _, y in profile]
    loft(bm, [row + [c] for row, c in zip(rows, inner)])


def build():
    m = solids("GymPaint", "GymLine", "GymWainscot", "GymSteelLight")
    vinyl, line, patch, steel = (m[r] for r in m)
    for i in (-1, 0, 1):
        z = i * PANEL
        block(vinyl, -HALF, HALF, 0, TOP, z - PANEL / 2, z + PANEL / 2, 0.3, 3)
    # piping round the top edge and the foot, and a stitched line by each fold
    for half, y, r in ((HALF - 0.17, TOP - 0.07, 0.3), (HALF - 0.01, 0.42, 0.3)):
        sweep(line, ring(half, half, r, y), (0.085, 6), closed=True)
    for s in (-1, 1):
        for d in (-0.42, 0.42):
            z = s * PANEL / 2 + d
            block(line, -HALF + 0.4, HALF - 0.4, TOP - 0.03, TOP + 0.025, z - 0.05, z + 0.05, 0.02)
        for sz in (-1, 1):
            wrap(patch, s, sz)
    # webbing handles, two to a side
    strap = [(-0.16, -0.04), (0.16, -0.04), (0.16, 0.04), (-0.16, 0.04)]
    for s in (-1, 1):
        for a in (-2.6, 2.6):
            for flip in (False, True):
                pts = [(a - 1, 0.75, HALF - 0.03), (a - 0.75, 0.74, HALF + 0.2), (a, 0.7, HALF + 0.34),
                       (a + 0.75, 0.74, HALF + 0.2), (a + 1, 0.75, HALF - 0.03)]
                pts = [(x, y, s * z) for x, y, z in pts]
                out = (0, 0, s)
                if flip:
                    pts, out = [(z, y, x) for x, y, z in pts], (s, 0, 0)
                sweep(steel, curve(pts, 2), strap, up=out)
    return finish_all(m)
