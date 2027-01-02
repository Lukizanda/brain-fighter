"""A school backpack, front pocket toward -Z. 2.1 wide, 2.6 tall. GymWainscot is
the cloth, GymVinylLight the pockets."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, arc, block, curve, finish_all, pillow, solids, sweep

MAX_TRIS = 2200
STRAP = [(-0.13, -0.045), (0.13, -0.045), (0.13, 0.045), (-0.13, 0.045)]


def build():
    m = solids("GymWainscot", "GymVinylLight", "GymPaint", "GymSteelLight")
    cloth, pocket, strap, metal = m["GymWainscot"], m["GymVinylLight"], m["GymPaint"], m["GymSteelLight"]
    pillow(cloth, (0, 1.2, 0.1), (0.98, 1.2, 0.62), 0.42, 12, 28)
    pillow(pocket, (0, 0.72, -0.5), (0.74, 0.6, 0.36), 0.4, 8, 20)
    for s in (-1, 1):
        pillow(pocket, (s * 0.95, 0.62, 0.1), (0.2, 0.5, 0.42), 0.5, 6, 12)
    # zips: the big one arches over the top, the small one crosses the pocket
    sweep(strap, curve([(-0.86, 1.15, -0.4), (-0.82, 1.9, -0.37), (-0.5, 2.22, -0.3), (0, 2.28, -0.28),
                        (0.5, 2.22, -0.3), (0.82, 1.9, -0.37), (0.86, 1.15, -0.4)], 4), (0.055, 5))
    block(strap, -0.6, 0.6, 1.08, 1.17, -0.84, -0.66, 0.03)
    block(metal, 0.42, 0.52, 0.86, 1.14, -0.9, -0.82, 0.03)
    block(metal, 0.8, 0.9, 1.0, 1.28, -0.5, -0.4, 0.03)
    # carry loop, and the shoulder straps falling down the back
    sweep(strap, arc((0, 2.3, 0.3), (0.3, 0, 0), (0, 0.32, 0), 0, 180, 8), STRAP, up=(0, 0, 1))
    for s in (-1, 1):
        sweep(strap, curve([(s * 0.35, 2.3, 0.5), (s * 0.5, 2.05, 0.85), (s * 0.58, 1.3, 0.98),
                            (s * 0.66, 0.6, 0.85), (s * 0.7, 0.2, 0.55)], 4), STRAP, up=(s * 0.2, 0.1, 1))
    return finish_all(m)
