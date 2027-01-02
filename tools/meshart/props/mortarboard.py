"""A graduation cap, standing on its band. Board 12.4 square, set cornerwise and
level; the tassel hangs at +X. GymPaint is the cloth, GymLine the tassel."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, pillow, solids, spin, sweep

MAX_TRIS = 1900
BOARD_Y = 4.1
TURN = Matrix.Rotation(math.radians(45), 4, "Y")


def build():
    m = solids("GymPaint", "GymLine")
    cloth, cord = m["GymPaint"], m["GymLine"]
    # the skullcap: a stiff band, easing in to meet the board
    spin(cloth, [(4.15, 0), (4.3, 0.1), (4.3, 1.1), (4.15, 1.25), (4.1, 2.4), (3.6, 3.5), (2.8, BOARD_Y), (0, BOARD_Y)], 32)
    block(cloth, -6.2, 6.2, BOARD_Y - 0.1, BOARD_Y + 0.6, -6.2, 6.2, 0.22, 2, TURN)
    top = BOARD_Y + 0.6
    spin(cord, [(0.95, top - 0.05), (1.0, top + 0.15), (0.75, top + 0.45), (0, top + 0.58)], 16)
    sweep(cord, curve([(0, top + 0.4, 0), (2.2, top + 0.2, 0.5), (5, top + 0.17, 0.35), (7.6, top + 0.17, 0),
                       (8.75, top - 0.15, 0), (8.95, top - 1.2, 0), (8.95, top - 2.9, 0)], 5), (0.17, 6))
    spin(cord, [(0.3, -0.35), (0.5, -0.2), (0.5, 0.2), (0.3, 0.35)], 12, Matrix.Translation((8.95, top - 2.9, 0)))
    # the tassel's skirt, cut into strands
    for ring, count, r in ((0, 1, 0), (1, 7, 0.36)):
        for k in range(count):
            a = 2 * math.pi * k / count
            at = Vector((8.95 + r * math.cos(a), 0, r * math.sin(a)))
            flare = Vector((math.cos(a), 0, math.sin(a))) * (0.28 if ring else 0)
            sweep(cord, [at * 1 + Vector((0, top - 3.1, 0)), at + flare * 0.6 + Vector((0, top - 4.2, 0)),
                         at + flare + Vector((0, top - 5.6, 0))], (0.21, 6))
    return finish_all(m)
