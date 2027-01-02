"""Lobby potted plant, an agave: same pot footprint and height as `plant` in
levelart/lobby/furniture.luau. Instances turn by yaw.

Thick creased blades in three rings, curving up to a point.
"""
import math

from mathutils import Vector

from meshkit import PALETTE, finish_all, loft, solids, spin

MAX_TRIS = 1500
ROLES = ("GymTimberDark", "GymDoorDark", "GymDoor", "GymWainscot", "GymLampShade")
PREVIEW_RGB = {role: PALETTE[role] for role in ROLES}
LEAF_ROLES = ("GymWainscot", "GymLampShade")

POT_SIDES = 12
SOIL_TOP = 3.1

# Share of a blade's length, then of its width
PROFILE = [(0, 0.55), (0.14, 0.86), (0.34, 1.0), (0.55, 0.92), (0.74, 0.68), (0.89, 0.38), (1, 0.03)]
THICK = 0.34  # at the foot, thinning to the tip
FOLD = 0.24  # how far the edges stand above the midrib, over the half width
# count, first yaw, lean from upright, bend over the length, length, width, foot radius
RINGS = [
    (7, 0, 64, -30, 3.0, 1.5, 0.55),
    (6, 27, 40, -20, 3.5, 1.4, 0.35),
    (4, 58, 18, -10, 3.9, 1.18, 0.18),
    (1, 0, 3, 0, 4.6, 1.05, 0),
]
# Per-blade differences, so no ring looks stamped out
JITTER = [(0, 1.0), (7, 0.9), (-5, 1.06), (3, 0.95), (-8, 1.0), (5, 1.08), (-3, 0.92)]


def pot(meshes):
    spin(meshes["GymTimberDark"], [(1.08, 0), (1.22, 0.14), (1.22, 0.42), (1.05, 0.5)], POT_SIDES)
    spin(meshes["GymDoorDark"], [(1.08, 0.45), (1.25, 0.8), (1.52, 2.42)], POT_SIDES)
    spin(meshes["GymDoor"], [(1.5, 2.36), (1.65, 2.5), (1.65, 2.82), (1.53, 2.94), (1.34, 2.94),
                             (1.26, 2.82), (1.26, 2.6)], POT_SIDES, closed=True)
    spin(meshes["GymTimberDark"], [(1.3, 2.6), (1.28, 2.84), (0.7, SOIL_TOP), (0, SOIL_TOP + 0.04)],
         POT_SIDES)


def blade(bm, yaw, lean, bend, length, width, radius, profile=PROFILE, thick=THICK,
          fold=FOLD, twist=0):
    yaw = math.radians(yaw)
    flat = Vector((math.cos(yaw), 0, math.sin(yaw)))
    side = Vector((-flat.z, 0, flat.x))
    point = flat * radius + Vector((0, SOIL_TOP - 0.2, 0))
    rings, last = [], 0
    for t, w in profile:
        angle = math.radians(lean + bend * (t + last) / 2)
        point = point + (flat * math.sin(angle) + Vector((0, math.cos(angle), 0))) * length * (t - last)
        last = t
        angle = math.radians(lean + bend * t)
        along = flat * math.sin(angle) + Vector((0, math.cos(angle), 0))
        face = side.cross(along).normalized()
        if face.dot(-flat) + face.y < 0:
            face = -face
        turn = math.radians(twist * t)
        across = side * math.cos(turn) + face * math.sin(turn)
        inward = face * math.cos(turn) - side * math.sin(turn)
        half = width / 2 * w
        deep = max(thick * (1 - t), 0.04) / 2
        rise = inward * (fold * half + deep)
        rings.append([point + across * half + rise, point + inward * deep,
                      point - across * half + rise, point - inward * deep])
    loft(bm, rings)


def crisp(parts):
    """Flat facets on the leaves, so each blade keeps its crease and edges."""
    for role in LEAF_ROLES:
        for edge in parts[role].data.edges:
            edge.use_edge_sharp = True
        for poly in parts[role].data.polygons:
            poly.use_smooth = False
    return parts


def build():
    meshes = solids(*ROLES)
    pot(meshes)
    n = 0
    for count, start, lean, bend, length, width, radius in RINGS:
        for i in range(count):
            tilt, scale = JITTER[n % len(JITTER)]
            blade(meshes[LEAF_ROLES[n % 2]], start + 360 / count * i + tilt, lean + tilt / 2,
                  bend, length * scale, width, radius)
            n += 1
    return crisp(finish_all(meshes))
