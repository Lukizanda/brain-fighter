"""A gym pommel horse along X, 7.8 long, 6.3 tall. GymVinyl is the padding."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, loft, solids, sweep

MAX_TRIS = 2800
COLUMNS = 24
# x, half height, half depth
BODY = [(-3.9, 0.55, 0.6), (-3.82, 0.8, 0.85), (-3.6, 0.98, 1.05), (-3.2, 1.08, 1.18), (-1.5, 1.12, 1.25),
        (1.5, 1.12, 1.25), (3.2, 1.08, 1.18), (3.6, 0.98, 1.05), (3.82, 0.8, 0.85), (3.9, 0.55, 0.6)]


def section(x, hy, hz, grow=0.0):
    def power(v, e):
        return math.copysign(abs(v) ** e, v) if abs(v) > 1e-9 else 0.0
    ring = []
    for k in range(COLUMNS):
        a = 2 * math.pi * (k + 0.5) / COLUMNS
        ring.append(Vector((x, 4 + (hy + grow) * power(math.sin(a), 0.75), (hz + grow) * power(math.cos(a), 0.75))))
    return ring


def build():
    m = solids("GymVinyl", "GymVinylLight", "GymTimber", "GymSteel", "GymSteelLight")
    hide, band, wood, steel, foot = (m[r] for r in m)
    loft(hide, [section(*row) for row in BODY])
    for s in (-1, 1):
        # the saddle's edge, and a welt round each end
        for x, w, hy, hz in ((2.05, 0.14, 1.12, 1.24), (3.3, 0.09, 1.06, 1.16)):
            loft(band, [section(s * x - w, hy, hz, -0.05), section(s * x - w * 0.7, hy, hz, 0.06),
                        section(s * x + w * 0.7, hy, hz, 0.06), section(s * x + w, hy, hz, -0.05)])
        x = s * 1.1
        sweep(wood, curve([(x - 0.72, 5.0, 0), (x - 0.7, 5.6, 0), (x - 0.45, 6.05, 0), (x, 6.16, 0),
                           (x + 0.45, 6.05, 0), (x + 0.7, 5.6, 0), (x + 0.72, 5.0, 0)], 3), (0.2, 8))
        for dx in (-0.72, 0.72):
            block(foot, x + dx - 0.3, x + dx + 0.3, 5.02, 5.24, -0.34, 0.34, 0.06)
        # splayed legs on a wide foot, with the height screw between
        lx = s * 2.45
        sweep(steel, [Vector((lx - s * 0.15, 3.1, 0)), Vector((lx, 1.2, 0))], (0.34, 8))
        sweep(foot, [Vector((lx - s * 0.02, 1.9, 0)), Vector((lx + s * 0.05, 0.2, 0))], (0.25, 8))
        block(steel, lx - 0.42, lx + 0.42, 1.1, 1.4, -0.42, 0.42, 0.08)
        block(steel, lx - 0.75, lx + 0.75, 2.75, 3.05, -0.75, 0.75, 0.1)
        sweep(steel, [Vector((lx + 0.3 * s, 1.25, 0)), Vector((lx + s * 0.85, 1.25, 0))], (0.1, 6))
        sweep(steel, curve([(lx, 0.16, -1.6), (lx, 0.3, -1.1), (lx, 0.42, 0), (lx, 0.3, 1.1), (lx, 0.16, 1.6)], 3),
              [(-0.26, -0.13), (0.26, -0.13), (0.26, 0.13), (-0.26, 0.13)], up=(0, 1, 0))
        for z in (-1.5, 1.5):
            block(steel, lx - 0.36, lx + 0.36, 0, 0.3, z - 0.28, z + 0.28, 0.07)
    return finish_all(m)
