"""A hank of rope hung over a peg: origin where it hangs, falling toward -Y.
2.9 wide, 3.6 long. GymMatDark is the rope."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, catmull, finish_all, resample, solids, spin, sweep

MAX_TRIS = 3400
ROPE_R = 0.2
TURNS = 4
# half width, drop of the bottom, z: each loop hangs a little differently
LOOPS = [(1.12, 3.2, -0.3), (1.3, 3.45, 0.08), (1.2, 3.0, -0.12), (1.38, 3.6, 0.28), (1.16, 3.25, 0.0)]


def path():
    points = []
    steps = 20
    for i in range(TURNS * steps + 1):
        turn = i / steps
        k = min(int(turn), TURNS - 1)
        f = turn - k
        f = f * f * (3 - 2 * f)
        w, drop, z = (a + (b - a) * f for a, b in zip(LOOPS[k], LOOPS[k + 1]))
        a = 2 * math.pi * turn
        # a hanging loop: narrow over the peg, full at the bottom
        depth = (1 - math.cos(a)) / 2
        x = w * math.sin(a) * (0.72 + 0.4 * depth)
        points.append(Vector((x, -drop * depth ** 0.92, z * (0.35 + 0.65 * depth))))
    # the loose end drops out of the back of the hank
    last = points[-1]
    points += [last + Vector((0.55, -0.35, 0.05)), last + Vector((0.95, -1.3, 0.1)), last + Vector((0.9, -2.7, 0.05))]
    return resample(catmull(points, 3), 0.2)


def build():
    m = solids("GymMatDark", "GymTimberDark")
    points = path()
    sweep(m["GymMatDark"], points, (ROPE_R, 4), twist=math.radians(22.5))
    out = (points[-1] - points[-2]).normalized()
    sweep(m["GymTimberDark"], [points[-1] - out * 0.3, points[-1] + out * 0.1], (0.24, 8))
    return finish_all(m)
