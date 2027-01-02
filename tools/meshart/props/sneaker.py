"""One canvas high-top, toe toward -Z. 0.95 wide, 1.95 long. GymPaint is the canvas."""
import math

from mathutils import Matrix, Vector

from meshkit import PALETTE as PREVIEW_RGB, block, curve, finish_all, loft, solids, spin, sweep

MAX_TRIS = 1500
COLUMNS = 24


def outline(y, half_w, front, back, grow=0.0, tip=0.0):
    """A foot-shaped ring: broad at the ball, narrow at the heel. `tip` lifts
    the front of the ring."""
    ring = []
    mid, reach = (front + back) / 2, (back - front) / 2
    for k in range(COLUMNS):
        a = 2 * math.pi * k / COLUMNS
        c, s = math.cos(a), math.sin(a)
        z = mid + math.copysign(abs(s) ** 0.8, s) * (reach + grow)
        ahead = (back - z) / (back - front)  # 0 at the heel, 1 at the toe
        w = half_w * (0.8 + 0.28 * math.sin(math.pi * min(max(ahead, 0), 1) ** 1.5))
        ring.append(Vector((math.copysign(abs(c) ** 0.8, c) * (w + grow), y + tip * max(ahead, 0) ** 3, z)))
    return ring


def toe(ring, limit):
    """The part of a ring ahead of `limit`, closed straight across."""
    return [Vector((p.x, p.y, min(p.z, limit + 0.002 * i))) for i, p in enumerate(ring)]


def build():
    m = solids("GymPaint", "GymLine")
    canvas, rubber = m["GymPaint"], m["GymLine"]
    f, b = -1.22, 0.68
    loft(rubber, [outline(0, 0.42, f, b, -0.03, 0.06), outline(0.04, 0.42, f, b, 0.02, 0.06),
                  outline(0.25, 0.42, f, b, 0.02, 0.05), outline(0.29, 0.42, f, b, -0.02, 0.05)])
    # canvas: over the foot, in to the ankle, then down inside the collar
    loft(canvas, [outline(0.24, 0.41, f + 0.04, b - 0.04), outline(0.4, 0.41, f + 0.05, b - 0.04),
                  outline(0.56, 0.38, f + 0.22, b - 0.05), outline(0.7, 0.34, f + 0.62, b - 0.06),
                  outline(0.9, 0.31, f + 0.88, b - 0.06), outline(1.25, 0.31, f + 0.95, b - 0.03),
                  outline(1.3, 0.28, f + 0.98, b - 0.06), outline(1.25, 0.24, f + 1.02, b - 0.1),
                  outline(0.85, 0.22, f + 1.02, b - 0.14)])
    # rubber toe cap
    loft(rubber, [toe(outline(0.26, 0.41, f + 0.02, b - 0.04, 0.02), f + 0.44), toe(outline(0.43, 0.41, f + 0.03, b - 0.04, 0.02), f + 0.42),
                  toe(outline(0.55, 0.36, f + 0.2, b - 0.05), f + 0.4)])
    # laces up the front of the ankle
    for y, z, w in ((0.69, f + 0.56, 0.2), (0.82, f + 0.74, 0.18), (0.96, f + 0.86, 0.17), (1.1, f + 0.89, 0.16)):
        block(rubber, -w, w, y - 0.035, y + 0.035, z - 0.05, z + 0.07, 0.025)
    for s in (-1, 1):
        sweep(rubber, curve([(0, 1.12, f + 0.84), (s * 0.13, 1.2, f + 0.78), (s * 0.2, 1.1, f + 0.78),
                             (s * 0.06, 1.1, f + 0.84)], 3), (0.025, 4))
    # ankle patch and heel stay
    for s in (-1, 1):
        turn = Matrix.Translation((s * 0.29, 0.98, 0.25)) @ Matrix.Rotation(math.radians(90 * -s), 4, "Z")
        spin(rubber, [(0.13, -0.03), (0.13, 0.03), (0, 0.035)], 12, turn)
    block(rubber, -0.07, 0.07, 0.3, 1.22, b - 0.12, b - 0.01, 0.03)
    return finish_all(m)
