"""A pennant flying toward +X from a pole on the origin. 8.9 tall to the finial,
flag 8 long. The pole stands through the origin; GymPaint is the flag."""
import math

from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, finish_all, loft, solids, spin

MAX_TRIS = 1500
FLAG_Y, HALF, RUN = 5.1, 3.2, 8.0
START = 0.28
THICK = 0.11
STRIPE = (0.16, 0.25)  # along the flag
BORDER = 0.3


def point(t, v):
    """t along the flag, v from -1 (foot) to 1 (head)."""
    half = HALF * (1 - t) + 0.14
    droop = -0.55 * t * t
    wave = math.sin(t * 2.2 * math.pi) * 0.55 * t ** 0.7 + 0.12 * v * math.sin(t * 9)
    return Vector((START + RUN * t, FLAG_Y + v * half + droop, wave))


def panel(bm, t0, t1, steps, v0=-1, v1=1, rows=1, grow=0.0):
    """A closed slab of cloth between two places along the flag."""
    rings = []
    for i in range(steps + 1):
        t = t0 + (t1 - t0) * i / steps
        ahead = (point(min(t + 0.01, 1), 0) - point(max(t - 0.01, 0), 0)).normalized()
        out = ahead.cross(Vector((0, 1, 0))).normalized() * (THICK + grow)
        face = [point(t, v0 + (v1 - v0) * k / rows) for k in range(rows + 1)]
        rings.append([p + out for p in face] + [p - out for p in reversed(face)])
    loft(bm, rings)


def build():
    m = solids("GymSteelLight", "GymPaint", "GymLine")
    steel, flag, line = m["GymSteelLight"], m["GymPaint"], m["GymLine"]
    spin(steel, [(0.55, 0), (0.55, 0.25), (0.36, 0.4), (0.33, 0.5), (0.28, 8.35), (0.42, 8.42), (0.42, 8.55),
                 (0.25, 8.62), (0.48, 8.85), (0.5, 9.05), (0.36, 9.35), (0, 9.6)], 14)
    for y in (2.2, 8.0):
        spin(steel, [(0.28, y - 0.12), (0.42, y - 0.1), (0.42, y + 0.1), (0.28, y + 0.12)], 14, closed=True)
    panel(flag, 0, STRIPE[0], 3)
    panel(line, STRIPE[0], STRIPE[1], 2, grow=0.02)
    panel(flag, STRIPE[1], 1, 16)
    # the sleeve that holds it to the pole
    spin(flag, [(0.3, 2.3), (0.4, 2.35), (0.4, 7.85), (0.3, 7.9)], 12, closed=True)
    return finish_all(m)
