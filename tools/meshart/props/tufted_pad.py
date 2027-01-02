"""One buttoned wall pad, 2.6 wide, 10.55 tall, front toward -Z, back on z = 0.
GymPaint is the vinyl, GymLine the buttons."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, finish_all, loft, solids, spin, sweep

MAX_TRIS = 2600
HALF, HEIGHT, DEPTH = 1.3, 10.55, 0.95
BUTTONS = [1.5, 3.4, 5.28, 7.15, 9.05]
EDGE = 0.3
DIMPLE, REACH = 0.34, 0.62


def front(x, y):
    """How far the padding stands out: round at the edges, pulled in at the buttons."""
    edge = min(HALF - abs(x), y, HEIGHT - y)
    e = min(max(edge / EDGE, 0), 1)
    out = DEPTH * (0.45 + 0.55 * math.sqrt(1 - (1 - e) ** 2))
    for b in BUTTONS:
        d = math.hypot(x, (y - b))
        out -= DIMPLE * math.exp(-(d / REACH) ** 2 * 2.2)
        # the pleat running out from each button to the sides
        out -= 0.1 * math.exp(-((y - b) / 0.13) ** 2) * (1 - math.exp(-d * 2)) * e
    return -out


def build():
    m = solids("GymPaint", "GymLine")
    xs = [-HALF, -1.22, -1.05, -0.7, -0.35, 0, 0.35, 0.7, 1.05, 1.22, HALF]
    ys = {0, 0.08, 0.3, HEIGHT - 0.3, HEIGHT - 0.08, HEIGHT}
    for b in BUTTONS:
        ys |= {b - 0.5, b - 0.2, b, b + 0.2, b + 0.5}
    for a, b in zip(BUTTONS, BUTTONS[1:]):
        ys.add((a + b) / 2)
    ys = sorted(ys | {0.75, HEIGHT - 0.75})
    rings = [[Vector((x, y, front(x, y))) for x in xs] + [Vector((HALF, y, 0)), Vector((-HALF, y, 0))] for y in ys]
    loft(m["GymPaint"], rings)
    for b in BUTTONS:
        turn = Matrix.Translation((0, b, front(0, b))) @ Matrix.Rotation(math.radians(-90), 4, "X")
        spin(m["GymLine"], [(0.24, -0.06), (0.25, 0.04), (0.17, 0.13), (0, 0.16)], 12, turn)
    return finish_all(m)
