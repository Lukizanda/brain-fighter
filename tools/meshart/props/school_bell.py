"""A cast school bell, mouth down and hollow. Hangs over the Boss Fight door and
lies as a ruin on the island. 10 across the mouth."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, arc, finish_all, solids, spin, sweep

MAX_TRIS = 2600
SEGMENTS = 32

OUTSIDE = [(4.75, 0.3), (5.0, 0.55), (5.0, 0.95), (4.6, 1.35), (4.1, 2.1), (3.65, 3.1), (3.35, 4.2),
           (3.15, 5.3), (2.95, 6.1), (2.55, 6.75), (1.9, 7.2), (1.0, 7.42), (0, 7.48)]
INSIDE = [(0, 6.9), (1.7, 6.7), (2.5, 6.0), (2.8, 5.0), (3.05, 4.0), (3.4, 2.9), (3.9, 1.8), (4.4, 0.8)]
# y of each cast ring, its reach past the wall, and its half height
RINGS = [(3.72, 2.9, 0.16), (3.0, 5.85, 0.14)]


def build():
    m = solids("GymSteel", "GymSteelLight")
    steel, light = m["GymSteel"], m["GymSteelLight"]
    spin(steel, INSIDE + OUTSIDE, SEGMENTS)
    for r, y, h in RINGS:
        spin(light, [(r - 0.15, y - h), (r + 0.14, y - h * 0.5), (r + 0.14, y + h * 0.5), (r - 0.15, y + h)],
             SEGMENTS, closed=True)
    # the sound bow: a bright band where the clapper strikes
    spin(light, [(4.6, 0.5), (5.1, 0.55), (5.1, 0.95), (4.6, 1.05)], SEGMENTS, closed=True)
    # the crown's casting loops
    spin(steel, [(1.3, 7.2), (1.3, 7.6), (1.1, 7.75), (0, 7.75)], 16)
    for yaw in (0, 90):
        sweep(steel, arc((0, 7.5, 0), (0.95, 0, 0), (0, 1.0, 0), 0, 180, 8), (0.26, 6),
              matrix=Matrix.Rotation(math.radians(yaw), 4, "Y"))
    # clapper: an iron tongue and its ball
    sweep(steel, [Vector((0, 6.8, 0)), Vector((0, 0.9, 0))], (0.22, 6))
    spin(light, [(0, -0.35), (0.55, -0.15), (0.85, 0.35), (0.7, 0.9), (0.3, 1.3), (0, 1.35)], 14)
    return finish_all(m)
