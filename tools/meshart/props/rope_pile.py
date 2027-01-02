"""Coiled rope on the floor: the loops and tail of `ropePile` in
levelart/lobby/furniture.luau, as one continuous twisted rope.

The path runs from the whipped end, along the tail, then up the coil.
"""
import math

import bmesh
from mathutils import Vector

from meshkit import finish, to_blender

MAX_TRIS = 1500
PREVIEW_RGB = {"GymMatDark": (180, 168, 146), "GymTimberDark": (98, 80, 64)}

ROPE_R = 0.21
# x, z, height of the rope's middle, radius
LOOPS = [(0.0, 0.0, 0.19, 1.65), (0.25, 0.12, 0.47, 1.4), (-0.12, -0.08, 0.73, 1.15)]
TAIL = [(1.62, 0.0), (2.35, 0.45), (2.55, 1.25), (3.15, 1.85), (3.95, 1.9)]
TAIL_Y = 0.19
# Share of each turn spent on its own loop before easing up into the next
HOLD = 0.6
# The top turn stops short: further round it would run into the rope's own climb
# onto that loop and crumple.
END_TURN = 2.72

SAMPLES_PER_TURN = 90
SECTION = 4  # a twisted square reads as laid rope at this size
STEP = 0.18  # studs between cross-sections
TWIST = math.radians(22.5)  # per step
WHIP_LEN, WHIP_R, WHIP_SIDES = 0.45, 0.24, 8


def smooth(t):
    return t * t * (3 - 2 * t)


def loop_at(turn):
    """Point on the coil `turn` revolutions from where the tail joins."""
    i = min(int(turn), len(LOOPS) - 1)
    here, there = LOOPS[i], LOOPS[min(i + 1, len(LOOPS) - 1)]
    k = smooth(min(max((turn - i - HOLD) / (1 - HOLD), 0), 1))
    x, z, y, r = (a + (b - a) * k for a, b in zip(here, there))
    angle = -2 * math.pi * turn
    return Vector((x + r * math.cos(angle), y, z + r * math.sin(angle)))


def catmull(points, per_span=12):
    out = []
    pts = [points[0] * 2 - points[1]] + points + [points[-1] * 2 - points[-2]]
    for p0, p1, p2, p3 in zip(pts, pts[1:], pts[2:], pts[3:]):
        for s in range(per_span):
            t = s / per_span
            out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(points[-1])
    return out


def path():
    tail = [Vector((x, TAIL_Y, z)) for x, z in reversed(TAIL)]
    tail[-1] = loop_at(0)
    dense = catmull(tail)[:-1]
    samples = round(END_TURN * SAMPLES_PER_TURN)
    dense += [loop_at(END_TURN * i / samples) for i in range(samples + 1)]
    return resample(dense, STEP)


def resample(points, step):
    length = sum((b - a).length for a, b in zip(points, points[1:]))
    gap = length / round(length / step)
    out, carried = [points[0]], 0
    for a, b in zip(points, points[1:]):
        span = (b - a).length
        while carried + span >= gap - 1e-9 and len(out) <= round(length / step):
            a = a.lerp(b, (gap - carried) / span)
            span = (b - a).length
            carried = 0
            out.append(a)
        carried += span
    return out


def point(v):
    return to_blender(v.x, v.y, v.z)


def tube(bm, points, radius, sides, twist):
    rings, side = [], None
    for i, p in enumerate(points):
        tangent = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        # Keep the frame level so only `twist` turns the section.
        side = tangent.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(tangent)
        rings.append([bm.verts.new(point(p + (side * math.cos(a) + up * math.sin(a)) * radius))
                      for a in (i * twist + 2 * math.pi * k / sides for k in range(sides))])
    for low, high in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            # Split along the shorter diagonal, which follows the lay of the rope.
            a, b, c, d = low[k], low[j], high[j], high[k]
            if (a.co - c.co).length <= (b.co - d.co).length:
                bm.faces.new((a, b, c))
                bm.faces.new((a, c, d))
            else:
                bm.faces.new((a, b, d))
                bm.faces.new((b, c, d))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    # The rings run clockwise seen from outside, which leaves the faces inside out.
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.normal_update()


def build():
    rope, whip = bmesh.new(), bmesh.new()
    points = path()
    tube(rope, points, ROPE_R, SECTION, TWIST)
    out = (points[0] - points[1]).normalized()
    tube(whip, [points[0] - out * (WHIP_LEN / 2), points[0] + out * (WHIP_LEN / 2)],
         WHIP_R, WHIP_SIDES, 0)
    return {"GymMatDark": finish(rope, "GymMatDark"), "GymTimberDark": finish(whip, "GymTimberDark")}
