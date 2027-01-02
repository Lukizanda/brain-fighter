"""A reception call bell, 1.2 across."""
from meshkit import PALETTE as PREVIEW_RGB, finish_all, solids, spin

MAX_TRIS = 800


def build():
    m = solids("GymSteel", "GymSteelLight")
    spin(m["GymSteel"], [(0.58, 0), (0.6, 0.04), (0.6, 0.12), (0.52, 0.2), (0, 0.2)], 20)
    spin(m["GymSteelLight"], [(0.5, 0.26), (0.53, 0.3), (0.5, 0.38), (0.45, 0.55), (0.34, 0.7), (0.17, 0.79), (0, 0.81)], 20)
    spin(m["GymSteel"], [(0.06, 0.78), (0.06, 0.9), (0.14, 0.92), (0.14, 0.99), (0.08, 1.03), (0, 1.03)], 12)
    return finish_all(m)
