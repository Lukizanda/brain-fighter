"""Pootunia, the Stink Onion: the pieces Vfx/PootuniaRig poses each frame.

A kit, not one model, because the plant peels, squashes and opens: each piece is in
its own frame and copies of it make the plant. pootunia_looks.py renders it put together.

  Layer              an eighth of the bulb, root to neck, standing on the floor, facing +Z
  Skin               the husk that comes off a Layer, in the Layer's own frame
  Root               runs out along +Z from under the bulb
  Petal              hinged at the origin, out along +Z, its face up
  Leaf, Spike        foot at the origin, standing up, leaning back toward +Z
  BabyLight, BabyDark, BabyTip   the bomb, about its middle, tip up
"""
import math

import bmesh
from mathutils import Matrix, Vector

from meshkit import catmull, finish_all, loft, solids, spin

MAX_TRIS = 2500
PREVIEW_RGB = {
    "Layer": (204, 88, 170), "Skin": (166, 58, 138), "Root": (226, 208, 160),
    "Petal": (255, 130, 200), "Leaf": (90, 170, 60), "Spike": (176, 220, 72),
    "BabyLight": (204, 88, 170), "BabyDark": (166, 58, 138), "BabyTip": (255, 130, 200),
}

# The onion's outline, (radius, height): a flat-bottomed belly drawn up into a neck.
OUTLINE = [(0.7, 0.05), (1.5, 0.3), (2.12, 0.95), (2.34, 1.75), (2.16, 2.65), (1.68, 3.5),
           (1.14, 4.3), (0.74, 5.1), (0.52, 5.9), (0.44, 6.6)]
LAYERS = 8
LAYER_ROWS_PER_SPAN = 2
LAYER_COLUMNS = 6
GROOVE = 0.11            # how far the seam between two layers sinks, of the radius
GROOVE_POWER = 2.4       # higher: flatter layer, tighter seam
SWIRL_DEG = 20           # the ribs turn this far from root to neck
CORE = 0.02              # a Layer's inner edge, just off the axis

BABY_LAYERS = 6
BABY_SCALE = Vector((0.43, 0.34, 0.43))
BABY_MIDDLE = 2.9        # of the outline's height, put at the baby's origin
BABY_COLUMNS = 4


def outline(per_span):
    return [(p.x, p.y) for p in catmull([Vector((r, y, 0)) for r, y in OUTLINE], per_span)]


def radius_at(height):
    line = outline(12)
    for (r0, y0), (r1, y1) in zip(line, line[1:]):
        if y0 <= height <= y1:
            return r0 + (r1 - r0) * (height - y0) / (y1 - y0)
    return line[0][0] if height < line[0][1] else line[-1][0]


def swirl_at(height):
    return math.radians(SWIRL_DEG) * (height / OUTLINE[-1][1] - 0.35)


def layer(bm, count, columns, per_span, matrix=None):
    """One wedge of the bulb. It has sides, since its neighbours shrink when bared."""
    half = math.pi / count
    rings = []
    for r, y in outline(per_span):
        turn = swirl_at(y)
        ring = [Vector((math.sin(turn) * CORE, y, math.cos(turn) * CORE))]
        for i in range(columns + 1):
            u = 2 * i / columns - 1
            reach = r * (1 - GROOVE * abs(u) ** GROOVE_POWER)
            a = turn + u * half
            ring.append(Vector((math.sin(a) * reach, y, math.cos(a) * reach)))
        rings.append(ring)
    loft(bm, rings, matrix)


def sheet(bm, surface, rows, columns, thickness, matrix=None):
    """A thin solid leaf of a shape: surface(u, v), u from -1 to 1 across, v 0 to 1 along."""
    step = 1e-3
    front, back = [], []
    for j in range(rows + 1):
        v = j / rows
        line = []
        for i in range(columns + 1):
            u = 2 * i / columns - 1
            across = surface(u + step, v) - surface(u - step, v)
            along = surface(u, min(v + step, 1)) - surface(u, max(v - step, 0))
            normal = across.cross(along).normalized()
            line.append((surface(u, v), normal * thickness / 2))
        front.append([p + n for p, n in line])
        back.append([p - n for p, n in reversed(line)])
    loft(bm, [f + b for f, b in zip(front, back)], matrix)


def husk(u, v):
    """Papery: pointed at both ends, its edges and its top curling off the bulb."""
    low, high = 0.5, 5.6
    y = low + (high - low) * v
    width = 0.06 + 0.94 * math.sin(math.pi * (0.04 + 0.92 * v)) ** 0.7
    a = swirl_at(y) + u * width * math.pi / LAYERS * 1.12
    lift = 0.06 + 0.3 * abs(u) ** 3 * width + 0.75 * max(v - 0.7, 0) ** 2 / 0.09
    reach = radius_at(y) + lift
    return Vector((math.sin(a) * reach, y, math.cos(a) * reach))


def petal(u, v):
    """A petunia's: a narrow throat opening into a broad round lobe, creased down the
    middle and waved at the rim. Five stay apart enough to count."""
    width = 0.12 + 0.42 * math.sin(math.pi / 2 * min(v / 0.72, 1)) ** 1.4
    length = 1.2 * v * (1 - 0.3 * u * u * v)
    wave = 0.07 * math.cos(u * math.pi * 2) * v ** 3
    crease = -0.1 * max(1 - abs(u) * 2.5, 0) * math.sin(math.pi * v)
    return Vector((u * width, 0.32 * v * (1 - v) - 0.2 * v ** 3 + wave + crease, length))


def leaf(u, v):
    width = 0.05 + 0.4 * math.sin(math.pi * (0.06 + 0.92 * v)) ** 0.85 * (1 - 0.25 * v)
    fold = 0.3 * abs(u) * width
    return Vector((u * width, 1.75 * v, 0.55 * v ** 2 - fold))


def taper(bm, points, radii, sides, flatten=1):
    """A tube along `points` in the YZ plane (and a little X), thinning as it goes."""
    rings = []
    for i, (p, r) in enumerate(zip(points, radii)):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side = along.cross(Vector((1, 0, 0))).normalized()
        across = side.cross(along)
        rings.append([p + across * math.cos(a) * r + side * math.sin(a) * r * flatten
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    loft(bm, rings)


def root(bm):
    main = catmull([Vector(p) for p in ((0, 0.62, 0.5), (0.05, 0.6, 1.5), (-0.14, 0.34, 2.3),
                                        (0.1, 0.16, 3), (0.02, 0.05, 3.7))], 3)
    knuckle = [1, 1.04, 1.02, 0.96, 0.98, 1.06, 1, 0.9, 0.95, 1.05, 0.95, 0.9, 1]
    last = len(main) - 1
    taper(bm, main, [(0.5 * (1 - i / last) ** 0.8 + 0.05) * knuckle[i] for i in range(last + 1)], 10)
    branch = catmull([Vector(p) for p in ((-0.05, 0.36, 2.05), (0.4, 0.2, 2.5), (0.62, 0.05, 3.05))], 3)
    taper(bm, branch, [0.2 * (1 - i / (len(branch) - 1)) + 0.04 for i in range(len(branch))], 10)


def spike(bm):
    points = catmull([Vector((0, y, z)) for y, z in ((0, 0), (0.7, 0.05), (1.4, 0.22), (1.95, 0.52))], 2)
    taper(bm, points, (0.2, 0.28, 0.29, 0.25, 0.18, 0.1, 0.02), 6, flatten=0.7)


def build():
    bms = solids(*PREVIEW_RGB)
    layer(bms["Layer"], LAYERS, LAYER_COLUMNS, LAYER_ROWS_PER_SPAN)
    sheet(bms["Skin"], husk, 12, 6, 0.1)
    root(bms["Root"])
    sheet(bms["Petal"], petal, 6, 10, 0.1)
    sheet(bms["Leaf"], leaf, 7, 4, 0.09)
    spike(bms["Spike"])
    small = Matrix.Diagonal((*BABY_SCALE, 1)) @ Matrix.Translation((0, -BABY_MIDDLE, 0))
    for i in range(BABY_LAYERS):
        turn = Matrix.Rotation(2 * math.pi * i / BABY_LAYERS, 4, "Y")
        layer(bms["BabyDark" if i % 2 else "BabyLight"], BABY_LAYERS, BABY_COLUMNS, 1, small @ turn)
    spin(bms["BabyTip"], [(0, 1.0), (0.2, 1.1), (0.27, 1.3), (0.17, 1.6), (0, 1.95)], 8)
    return finish_all(bms)
