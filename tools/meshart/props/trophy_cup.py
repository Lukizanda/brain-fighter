"""A two-handled cup on a turned foot. 2.35 tall, 2.3 across the handles."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, curve, finish_all, solids, spin, sweep

MAX_TRIS = 1500

CUP = [(0.48, 0.34), (0.5, 0.42), (0.3, 0.52), (0.15, 0.68), (0.13, 0.82), (0.24, 0.9), (0.24, 0.97), (0.14, 1.03),
       (0.34, 1.14), (0.58, 1.38), (0.7, 1.7), (0.74, 2.05), (0.84, 2.27), (0.86, 2.33), (0.8, 2.35),
       (0.68, 2.05), (0.6, 1.65), (0.35, 1.3), (0, 1.2)]


def build():
    m = solids("GymSteelLight", "GymTimberDark")
    spin(m["GymTimberDark"], [(0.62, 0), (0.65, 0.04), (0.65, 0.24), (0.55, 0.36), (0, 0.36)], 20)
    spin(m["GymSteelLight"], CUP, 20)
    for s in (-1, 1):
        sweep(m["GymSteelLight"], curve([(s * 0.55, 1.36, 0), (s * 0.95, 1.38, 0), (s * 1.12, 1.72, 0),
                                         (s * 1.02, 2.05, 0), (s * 0.74, 2.06, 0)], 4), (0.075, 6))
    return finish_all(m)
