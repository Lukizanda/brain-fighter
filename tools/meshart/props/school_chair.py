"""A classroom chair, front toward -Z. 2.4 wide, 5 tall, seat at 2.4."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, curve, finish_all, loft, solids, sweep

MAX_TRIS = 1700


def sheet(bm, rows, thick):
    """Bent plywood: each row is a list of points across, thickened along `thick`."""
    up = Vector(thick)
    loft(bm, [row + [p - up for p in reversed(row)] for row in rows])


def build():
    m = solids("GymTimber", "GymSteel", "GymPaint")
    wood, tube, cap = (m[r] for r in m)
    across = [-1.15, -1.0, -0.5, 0, 0.5, 1.0, 1.15]
    seat = [(-1.2, 2.18, 0.9), (-1.1, 2.33, 0.98), (-0.7, 2.4, 1), (0, 2.36, 1), (0.6, 2.36, 0.98), (0.95, 2.44, 0.9)]
    sheet(wood, [[Vector((x * w, y - 0.09 * (1 - (x / 1.15) ** 2), z)) for x in across] for z, y, w in seat], (0, 0.14, 0))
    back = [(3.35, 0.72, 0.86), (3.45, 0.74, 0.97), (4.1, 0.84, 1), (4.75, 0.95, 0.97), (4.9, 0.98, 0.84)]
    sheet(wood, [[Vector((x * w, y, z + 0.2 * (1 - (x / 1.15) ** 2))) for x in across] for y, z, w in back], (0, 0, 0.13))
    for s in (-1, 1):
        # one tube: front foot, under the seat, back up to the backrest
        x = s * 0.98
        sweep(tube, curve([(x * 1.06, 0.06, -1.15), (x, 1.7, -0.95), (x * 0.97, 2.14, -0.7), (x * 0.95, 2.18, 0.2),
                           (x * 0.95, 2.35, 0.72), (x * 0.92, 3.2, 0.9), (x * 0.88, 4.6, 1.1)], 4), (0.1, 7))
        sweep(tube, [Vector((x * 1.06, 0.06, 1.2)), Vector((x, 2.15, 0.35))], (0.1, 7))
        for z in (-1.15, 1.2):
            sweep(cap, [Vector((x * 1.06, 0, z)), Vector((x * 1.06, 0.2, z * 0.98))], (0.15, 7))
    sweep(tube, [Vector((-0.98, 1.1, 0.78)), Vector((0.98, 1.1, 0.78))], (0.08, 6))
    return finish_all(m)
