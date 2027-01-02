"""A panelled practice ball, 1 across, standing on its origin. GymVinyl is the
skin, GymLine the seams."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, finish_all, loft, pillow, solids

MAX_TRIS = 1700
CENTER = Vector((0, 0.5, 0))
STEPS = 24
TILT = Matrix.Translation(CENTER) @ Matrix.Rotation(math.radians(24), 4, "Z") @ Matrix.Rotation(math.radians(20), 4, "X")
# a low ridge: wide at its buried foot, flat on top
SEAM = [(-0.02, -0.012), (0.02, -0.012), (0.011, 0.006), (-0.011, 0.006)]


def seam(bm, at):
    """A closed seam; `at(t)` is a direction from the ball's centre."""
    points = [at(2 * math.pi * i / STEPS).normalized() * 0.5 for i in range(STEPS)]
    rings = []
    for i, p in enumerate(points):
        out = p.normalized()
        along = (points[(i + 1) % STEPS] - points[i - 1]).normalized()
        side = along.cross(out)
        rings.append([p + side * u + out * v for u, v in SEAM])
    loft(bm, rings, TILT, closed=True)


def build():
    m = solids("GymVinyl", "GymLine")
    pillow(m["GymVinyl"], (0, 0, 0), (0.5, 0.5, 0.5), 1.0, 16, 24, TILT)
    line = m["GymLine"]
    seam(line, lambda t: Vector((math.cos(t), math.sin(t), 0)))
    seam(line, lambda t: Vector((math.cos(t), 0, math.sin(t))))
    for s in (-1, 1):
        # the curved pair, bowing away from the middle seam
        seam(line, lambda t: Vector((s * (0.62 + 0.16 * math.cos(2 * t)), 0.78 * math.cos(t), 0.78 * math.sin(t))))
    return finish_all(m)
