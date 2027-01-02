"""A bank of six court floodlights on a post, facing -Z. 11.6 wide, 10 tall.
Crystal is the lenses."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, arc, block, finish_all, loft, solids, spin, sweep

MAX_TRIS = 5200
HEAD = Matrix.Translation((0, 7.6, -0.2)) @ Matrix.Rotation(math.radians(-12), 4, "X")
FORWARD = Matrix.Rotation(math.radians(-90), 4, "X")  # a spin's +Y to -Z


def build():
    m = solids("GymSteel", "GymSteelLight", "Crystal")
    steel, light, lens = (m[r] for r in m)
    block(steel, -2.6, 2.6, 0, 0.6, -2.2, 2.2, 0.15)
    spin(steel, [(1.5, 0.55), (1.5, 0.85), (1.0, 1.3), (0.75, 2.2), (0.55, 3.2), (0.5, 7.6), (0, 7.6)], 16,
         Matrix.Translation((0, 0, 0.6)))
    for sx in (-1, 1):
        for sz in (-1, 1):
            spin(light, [(0.28, 0.55), (0.28, 0.75), (0.18, 0.82), (0, 0.82)], 6, Matrix.Translation((sx * 2, 0, sz * 1.65)))
    # the cross frame behind the lamps
    for y in (-1.05, 1.05):
        sweep(steel, [Vector((-5.5, y, 0.75)), Vector((5.5, y, 0.75))], (0.2, 8), matrix=HEAD)
    for x in (-3.8, 0, 3.8):
        sweep(steel, [Vector((x, -1.5, 0.75)), Vector((x, 1.5, 0.75))], (0.16, 6), matrix=HEAD)
    block(steel, -0.85, 0.85, -0.7, 0.7, 0.55, 1.05, 0.12, matrix=HEAD)
    for y in (-1.08, 1.08):
        for x in (-3.8, 0, 3.8):
            at = HEAD @ Matrix.Translation((x, y, 0)) @ FORWARD @ Matrix.Diagonal((1.75, 1, 1, 1))
            # reflector bowl, wide and shallow, hollow toward the court
            spin(light, [(0, -0.62), (0.3, -0.6), (0.62, -0.35), (0.86, 0.3), (0.95, 0.5), (0.97, 0.62), (0.88, 0.62),
                         (0.8, 0.38), (0, 0.3)], 20, at)
            spin(lens, [(0.82, 0.36), (0.82, 0.48), (0.5, 0.56), (0, 0.6)], 20, at)
            # a visor over the top half
            hood = [Vector((1.72 * math.cos(t), 0.99 * math.sin(t), 0)) for t in
                    (math.radians(20 + 140 * i / 10) for i in range(11))]
            rows = [[p * k + Vector((0, 0, z)) for p in hood] + [p * (k - 0.06) + Vector((0, 0, z)) for p in reversed(hood)]
                    for k, z in ((1.0, -0.45), (1.04, -1.15))]
            loft(steel, rows, HEAD @ Matrix.Translation((x, y, 0)))
    return finish_all(m)
