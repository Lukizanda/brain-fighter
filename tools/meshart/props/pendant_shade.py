"""An enamel pendant lampshade, hollow, 6.2 across the rim, 2.6 tall. The glowing
disc sits just inside the rim."""
from meshkit import PALETTE as PREVIEW_RGB, finish_all, solids, spin

MAX_TRIS = 900

OUTSIDE = [(3.0, 0.0), (3.1, 0.06), (3.1, 0.22), (2.95, 0.34), (2.75, 0.75), (2.3, 1.2), (1.65, 1.5), (1.05, 1.66),
           (0.82, 1.85), (0.78, 2.3), (0.55, 2.5), (0.3, 2.6), (0, 2.6)]
INSIDE = [(0, 1.3), (1.5, 1.25), (2.2, 0.95), (2.65, 0.5), (2.85, 0.1)]


def build():
    m = solids("GymLampShade")
    spin(m["GymLampShade"], INSIDE + OUTSIDE, 28)
    return finish_all(m)
