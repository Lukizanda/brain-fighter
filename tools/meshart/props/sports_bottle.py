"""A squeeze bottle, 0.85 across, 1.95 tall. GymVinyl is the bottle."""
from meshkit import PALETTE as PREVIEW_RGB, finish_all, solids, spin

MAX_TRIS = 800


def build():
    m = solids("GymVinyl", "GymPaint", "GymLine")
    spin(m["GymVinyl"], [(0.36, 0), (0.41, 0.06), (0.42, 0.5), (0.35, 0.68), (0.34, 0.9), (0.41, 1.06), (0.42, 1.3),
                         (0.36, 1.42), (0, 1.42)], 18)
    spin(m["GymLine"], [(0.4, 0.2), (0.435, 0.22), (0.435, 0.44), (0.4, 0.46)], 18, closed=True)
    spin(m["GymPaint"], [(0.36, 1.38), (0.38, 1.42), (0.38, 1.56), (0.3, 1.68), (0.13, 1.74), (0.11, 1.84), (0.15, 1.87),
                         (0.14, 1.96), (0, 1.97)], 18)
    return finish_all(m)
