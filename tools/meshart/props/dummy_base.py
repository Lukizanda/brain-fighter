"""The training dummy's weighted foot, 4.4 across, 2 tall with its foot plate."""
import math

from mathutils import Matrix

from meshkit import PALETTE as PREVIEW_RGB, block, finish_all, solids, spin

MAX_TRIS = 1500


def build():
    m = solids("GymSteel", "GymWainscot", "GymSteelLight")
    steel, ring, light = (m[r] for r in m)
    spin(steel, [(2.05, 0), (2.2, 0.12), (2.2, 0.5), (2.05, 0.68), (1.75, 0.8), (1.2, 1.05), (0.75, 1.22), (0, 1.25)], 32)
    spin(ring, [(1.72, 0.76), (1.95, 0.72), (2.0, 0.82), (1.88, 0.94), (1.62, 0.98), (1.5, 0.9)], 32, closed=True)
    spin(light, [(0.55, 1.1), (0.55, 1.36), (0.36, 1.46), (0.36, 1.75), (0, 1.75)], 16)
    for k in range(6):
        turn = Matrix.Rotation(2 * math.pi * k / 6, 4, "Y") @ Matrix.Translation((1.2, 1.05, 0))
        spin(light, [(0.13, -0.05), (0.13, 0.07), (0.08, 0.11), (0, 0.11)], 6, turn)
    block(steel, -0.95, 0.95, 1.7, 1.98, -1.3, 1.3, 0.09, 2)
    return finish_all(m)
