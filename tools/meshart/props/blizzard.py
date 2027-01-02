"""Blizzard's storm: the cloud, its wind, and its ice, drawn by client/Vfx/StormVfx.

One mesh per shape. The storm stacks tinted, turning copies of them. Only the mesh
ids are used in game, so the shapes stand side by side here for the preview.
"""
import math
import random

import bmesh
import bpy

from meshkit import finish, to_blender

MAX_TRIS = 4400
PREVIEW_RGB = {
    "Cloud": (28, 78, 190), "Wind": (140, 214, 255), "Snowflake": (232, 248, 255),
    "Icicle": (90, 170, 255), "Crystal": (36, 124, 255),
}
SPOTS = {"Cloud": 0, "Wind": 22, "Snowflake": 34, "Icicle": 38, "Crystal": 43}

MERGE_STUDS = 0.01
SEED = 7

# Cloud: a body round an open eye, and arms that curl away to wisps.
CLOUD_TRIS = 2900
CLOUD_VOXEL = 0.17
CLOUD_SMOOTH_PASSES = 2
BODY_PUFFS, BODY_RADIUS = 9, 4.3
ARMS, ARM_PUFFS, ARM_TURN = 4, 24, 1.6  # turn in radians from root to wisp
ARM_FROM, ARM_TO = 4.0, 10.6
ARM_FAT, ARM_THIN = 2.1, 0.5
BUDS_PER_PUFF = 2  # small puffs on top, the cauliflower look

# Wind: a flat blade winding up a cone, pointed at both ends.
WIND_STEPS, WIND_SIDES = 44, 6
WIND_TURNS = 0.95
WIND_LOW_R, WIND_HIGH_R, WIND_RISE = 2.6, 8.6, 8.5
WIND_TALL, WIND_THICK = 0.95, 0.24


def puff(bm, x, y, z, radius, squash=0.82):
    made = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)["verts"]
    for v in made:
        v.co.z *= squash
    bmesh.ops.translate(bm, verts=made, vec=to_blender(x, y, z))


def melt(bm, name, voxel, passes, tris):
    """Fuse overlapping shapes into one skin, then thin it to `tris`."""
    mesh = bpy.data.meshes.new(name + "Raw")
    bm.to_mesh(mesh)
    bm.free()
    raw = bpy.data.objects.new(name + "Raw", mesh)
    bpy.context.scene.collection.objects.link(raw)
    fuse = raw.modifiers.new("Fuse", "REMESH")
    fuse.mode, fuse.voxel_size = "VOXEL", voxel
    smooth = raw.modifiers.new("Smooth", "SMOOTH")
    smooth.factor, smooth.iterations = 0.5, passes
    raw.modifiers.new("Triangulate", "TRIANGULATE")
    count = len(raw.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons)
    thin = raw.modifiers.new("Thin", "DECIMATE")
    thin.ratio = tris / count
    out = bmesh.new()
    out.from_mesh(raw.evaluated_get(bpy.context.evaluated_depsgraph_get()).data)
    bpy.data.objects.remove(raw)
    # Decimating can leave a face with no area, or two folded flat on each other.
    bmesh.ops.dissolve_degenerate(out, edges=out.edges, dist=MERGE_STUDS)
    bmesh.ops.triangulate(out, faces=out.faces)
    same = {}
    for face in out.faces:
        same.setdefault(frozenset(face.verts), []).append(face)
    bmesh.ops.delete(out, geom=[f for twins in same.values() if len(twins) > 1 for f in twins], context="FACES")
    return out


def cloud():
    roll, bm = random.Random(SEED), bmesh.new()

    def billow(x, y, z, radius):
        puff(bm, x, y, z, radius)
        for _ in range(BUDS_PER_PUFF):
            a, up = roll.uniform(0, 2 * math.pi), roll.uniform(0.15, 1.1)
            reach = radius * 0.8
            puff(bm, x + reach * math.cos(a) * math.cos(up), y + reach * 0.85 * math.sin(up),
                 z + reach * math.sin(a) * math.cos(up), radius * roll.uniform(0.5, 0.72))

    for i in range(BODY_PUFFS):
        a = 2 * math.pi * i / BODY_PUFFS + roll.uniform(-0.15, 0.15)
        r = BODY_RADIUS * roll.uniform(0.85, 1.12)
        billow(r * math.cos(a), roll.uniform(-0.2, 0.7), r * math.sin(a), roll.uniform(2.0, 2.8))
    for arm in range(ARMS):
        root, length = 2 * math.pi * arm / ARMS + roll.uniform(-0.3, 0.3), roll.uniform(0.82, 1.0)
        for i in range(ARM_PUFFS):
            t = i / (ARM_PUFFS - 1)
            a = root - ARM_TURN * t
            r = ARM_FROM + (ARM_TO - ARM_FROM) * t * length
            # Fat and thin by turns, so an arm is a string of billows, not a tube.
            size = (ARM_FAT + (ARM_THIN - ARM_FAT) * t ** 0.8) * (1.12 if i % 3 == 0 else 0.72)
            place = (r * math.cos(a), -0.3 * t + roll.uniform(-0.15, 0.15), r * math.sin(a))
            if i % 3 == 0 and t < 0.8:
                billow(*place, size)
            else:
                puff(bm, *place, size)
    return melt(bm, "Cloud", CLOUD_VOXEL, CLOUD_SMOOTH_PASSES, CLOUD_TRIS)


def wind():
    bm, rings = bmesh.new(), []

    def spine(t):
        a = -2 * math.pi * WIND_TURNS * t
        r = WIND_LOW_R + (WIND_HIGH_R - WIND_LOW_R) * t ** 1.15
        return r * math.cos(a), WIND_RISE * t, r * math.sin(a), a

    for i in range(1, WIND_STEPS):
        t = i / WIND_STEPS
        x, y, z, a = spine(t)
        swell = math.sin(math.pi * t) ** 0.75 * (0.65 + 0.5 * t)
        ring = []
        for s in range(WIND_SIDES):
            turn = 2 * math.pi * s / WIND_SIDES
            out, up = WIND_THICK * swell * math.cos(turn), WIND_TALL * swell * math.sin(turn)
            ring.append(bm.verts.new(to_blender(x + out * math.cos(a), y + up, z + out * math.sin(a))))
        rings.append(ring)
    for low, high in zip(rings, rings[1:]):
        for s in range(WIND_SIDES):
            n = (s + 1) % WIND_SIDES
            bm.faces.new((low[s], low[n], high[n], high[s]))
    for ring, t in ((rings[0], 0), (rings[-1], 1)):
        tip = bm.verts.new(to_blender(*spine(t)[:3]))
        for s in range(WIND_SIDES):
            bm.faces.new((ring[s], ring[(s + 1) % WIND_SIDES], tip))
    return bm


def bar(bm, start, end, wide, thick):
    """A flat bar with pointed ends, in the plane that faces along Z."""
    (x0, y0), (x1, y1) = start, end
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)
    dx, dy = dx / length, dy / length
    outline = [(0, 0)] + [(length * 0.12, 1), (length * 0.8, 1)] + [(length, 0)] + [(length * 0.8, -1), (length * 0.12, -1)]
    sides = []
    for z in (-thick, thick):
        sides.append([bm.verts.new(to_blender(
            x0 + dx * along - dy * side * wide, y0 + dy * along + dx * side * wide, z)) for along, side in outline])
    back, front = sides
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        bm.faces.new((back[i], back[j], front[j], front[i]))


def snowflake():
    bm = bmesh.new()
    for arm in range(6):
        a = math.pi / 3 * arm

        def at(r, side):
            return r * math.cos(a) - side * math.sin(a), r * math.sin(a) + side * math.cos(a)

        bar(bm, at(-0.1, 0), at(1, 0), 0.1, 0.1)
        for side in (1, -1):
            bar(bm, at(0.45, 0), at(0.78, 0.34 * side), 0.08, 0.085)
    return bm


def crystal(bm, foot, tip, radius, sides, shoulder, roll):
    """A faceted prism from `foot`, leaning to a point at `tip`."""
    (fx, fy, fz), (tx, ty, tz) = foot, tip
    rings = []
    for share, width in ((0, 0.8), (shoulder, 1)):
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides
            r = radius * width * roll.uniform(0.86, 1.1)
            ring.append(bm.verts.new(to_blender(
                fx + (tx - fx) * share + r * math.cos(a), fy + (ty - fy) * share, fz + (tz - fz) * share - r * math.sin(a))))
        rings.append(ring)
    low, high = rings
    top = bm.verts.new(to_blender(tx, ty, tz))
    for s in range(sides):
        n = (s + 1) % sides
        bm.faces.new((low[s], low[n], high[n], high[s]))
        bm.faces.new((high[s], high[n], top))
    bm.faces.new(list(reversed(low)))


def icicle():
    """Point up like every other piece; the storm turns it over."""
    roll, bm = random.Random(SEED), bmesh.new()
    crystal(bm, (0, 0, 0), (0.12, 4, 0.05), 0.55, 7, 0.22, roll)
    crystal(bm, (0.42, 0, 0.1), (0.62, 2.1, 0.15), 0.34, 6, 0.25, roll)
    crystal(bm, (-0.38, 0, -0.15), (-0.5, 1.5, -0.25), 0.32, 6, 0.25, roll)
    return bm


def cluster():
    roll, bm = random.Random(SEED + 1), bmesh.new()
    crystal(bm, (0, 0, 0), (0.25, 3.2, 0.1), 0.62, 6, 0.68, roll)
    crystal(bm, (0.55, 0, 0.1), (1.35, 2.0, 0.3), 0.42, 6, 0.66, roll)
    crystal(bm, (-0.5, 0, -0.05), (-1.1, 1.6, 0.1), 0.4, 6, 0.64, roll)
    crystal(bm, (0.05, 0, 0.5), (0.0, 1.2, 1.1), 0.33, 5, 0.62, roll)
    return bm


def build():
    parts = {}
    for name, made, flat in (
        ("Cloud", cloud, False), ("Wind", wind, False), ("Snowflake", snowflake, True),
        ("Icicle", icicle, True), ("Crystal", cluster, True),
    ):
        bm = made()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(SPOTS[name], 0, 0))
        obj = finish(bm, name)
        for poly in obj.data.polygons:
            poly.use_smooth = not flat
        if not flat:
            for edge in obj.data.edges:
                edge.use_edge_sharp = False
        if obj.data.validate(verbose=True):
            raise SystemExit(f"{name}: Blender had to repair the mesh")
        parts[name] = obj
    return parts
