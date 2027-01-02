"""One school locker, 3 wide and 9.4 tall: a run of them stands side by side.
GymPaint is the painted steel, recoloured locker by locker."""
import math

from mathutils import Matrix

from meshkit import PALETTE as PREVIEW_RGB, block, finish_all, solids

MAX_TRIS = 1500

DOOR_Z = -1.48


def louver(bm, y, half):
    """A pressed slat, its lower edge leaning out of the door."""
    tilt = Matrix.Translation((0, y, DOOR_Z - 0.02)) @ Matrix.Rotation(math.radians(28), 4, "X")
    block(bm, -half, half, -0.1, 0.1, -0.06, 0.06, 0.03, matrix=tilt)


def build():
    m = solids("GymPaint", "GymSteel", "GymSteelLight")
    paint, steel, light = m["GymPaint"], m["GymSteel"], m["GymSteelLight"]
    block(steel, -1.45, 1.45, 0, 0.62, -1.15, 1.35, 0.05)
    block(paint, -1.49, 1.49, 0.6, 8.95, -1.3, 1.4, 0.07)
    block(steel, -1.5, 1.5, 8.93, 9.4, -1.58, 1.55, 0.12)
    # the door, with a raised rim round a pressed panel
    x, y0, y1 = 1.28, 0.9, 8.68
    block(paint, -x, x, y0, y1, DOOR_Z + 0.04, -1.2, 0.05)
    for a, b, c, d in ((-x, -x + 0.24, y0, y1), (x - 0.24, x, y0, y1),
                       (-x + 0.2, x - 0.2, y0, y0 + 0.24), (-x + 0.2, x - 0.2, y1 - 0.24, y1),
                       (-x + 0.2, x - 0.2, 2.5, 2.72), (-x + 0.2, x - 0.2, 6.0, 6.22)):
        block(paint, a, b, c, d, DOOR_Z - 0.1, DOOR_Z + 0.1, 0.05)
    for y in (6.75, 7.2, 7.65, 8.1):
        louver(steel, y, 0.78)
    for y in (1.45, 1.9):
        louver(steel, y, 0.78)
    # number plate
    block(light, -0.5, 0.5, 5.2, 5.65, DOOR_Z - 0.06, DOOR_Z + 0.1, 0.04)
    # recessed latch: a dark cup with the lever across it
    block(steel, 0.42, 0.98, 3.75, 5.05, DOOR_Z - 0.07, DOOR_Z + 0.1, 0.06)
    block(light, 0.58, 0.82, 3.95, 4.85, DOOR_Z - 0.24, DOOR_Z - 0.02, 0.07)
    for y in (1.7, 4.4, 7.1):
        block(steel, -1.42, -1.24, y, y + 0.7, DOOR_Z - 0.14, -1.25, 0.05)
    return finish_all(m)
