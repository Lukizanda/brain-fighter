"""Inferno's flames: three clumps of curling tongues, drawn by Vfx/SolidBurst.

Each shape is one mesh, laid out so an image's bottom row is its foot and the
top row its tip: Inferno puts one colour fade on all three (texture_looks.py
paints it). Without an image a shape takes a plain tint. Only the mesh ids
are used in game, so the shapes stand side by side here for the preview.
"""
import math

import bmesh
import bpy

from meshkit import finish, to_blender

MAX_TRIS = 2100
PREVIEW_RGB = {"Lick": (230, 66, 8), "Fork": (255, 128, 10), "Blaze": (230, 66, 8)}

HEIGHT = 10.0  # of the tallest tongue, before the remesh rounds its tip
SIDES, RINGS = 14, 26
BELLY_AT = 0.2  # share of the height where a tongue is fattest
FOOT_SHARE = 0.7  # radius at the floor, against the belly's
TAPER = 1.15  # over 1 hollows the sides toward a drawn-out tip
VOXEL = 0.09
SMOOTH_PASSES = 5
TRIS_EACH = 680
MERGE_STUDS = 0.01
SPACING = 8.0

# foot x, foot z, height share, belly radius, lean x, lean z, curl, curl heading (deg)
SHAPES = {
    "Lick": [
        (0, 0, 1.0, 1.5, 0.3, 0.0, 1.7, 0),
        (0.9, 0.4, 0.5, 0.95, 1.5, 0.6, -0.8, 20),
    ],
    "Fork": [
        (0, 0, 1.0, 1.7, -0.3, 0.2, 1.8, 10),
        (1.15, 0.3, 0.66, 1.15, 1.7, 0.4, -1.1, 15),
        (-1.0, -0.4, 0.5, 1.1, -1.7, -0.6, 0.9, 40),
    ],
    "Blaze": [
        (0, 0, 1.0, 1.8, 0.2, -0.2, -1.9, 30),
        (1.3, 0.5, 0.74, 1.2, 1.4, 0.8, 1.3, -20),
        (-1.25, 0.5, 0.58, 1.15, -1.7, 0.8, 1.0, 60),
        (0.2, -1.3, 0.48, 0.95, 0.3, -1.6, -0.5, 80),
        (-0.5, 1.4, 0.36, 0.8, -0.5, 1.4, 0.4, 0),
    ],
}


def radius_at(t, belly):
    if t < BELLY_AT:
        rise = math.sin(t / BELLY_AT * math.pi / 2)
        return belly * (FOOT_SHARE + (1 - FOOT_SHARE) * rise)
    return belly * (1 - ((t - BELLY_AT) / (1 - BELLY_AT))) ** TAPER


def tongue(bm, fx, fz, share, belly, lean_x, lean_z, curl, heading):
    height, turn = HEIGHT * share, math.radians(heading)
    rings = []
    for i in range(RINGS):
        t = i / RINGS
        # An S: out one way at mid height, back past the middle at the tip.
        sway = curl * math.sin(t * math.pi * 1.55) * t ** 0.6
        x = fx + lean_x * t ** 1.4 + sway * math.cos(turn)
        z = fz + lean_z * t ** 1.4 + sway * math.sin(turn)
        r = radius_at(t, belly)
        rings.append([bm.verts.new(to_blender(
            x + r * math.cos(a), t * height, z - r * math.sin(a)))
            for a in (2 * math.pi * s / SIDES for s in range(SIDES))])
    sway = curl * math.sin(math.pi * 1.55)
    tip = bm.verts.new(to_blender(
        fx + lean_x + sway * math.cos(turn), height, fz + lean_z + sway * math.sin(turn)))
    for low, high in zip(rings, rings[1:]):
        for i in range(SIDES):
            j = (i + 1) % SIDES
            bm.faces.new((low[i], low[j], high[j], high[i]))
    for i in range(SIDES):
        bm.faces.new((rings[-1][i], rings[-1][(i + 1) % SIDES], tip))
    bm.faces.new(list(reversed(rings[0])))


def melt(bm, name):
    """Fuse the tongues into one skin, then thin it to the triangle budget."""
    mesh = bpy.data.meshes.new(name + "Raw")
    bm.to_mesh(mesh)
    bm.free()
    raw = bpy.data.objects.new(name + "Raw", mesh)
    bpy.context.scene.collection.objects.link(raw)
    fuse = raw.modifiers.new("Fuse", "REMESH")
    fuse.mode, fuse.voxel_size = "VOXEL", VOXEL
    smooth = raw.modifiers.new("Smooth", "SMOOTH")
    smooth.factor, smooth.iterations = 0.5, SMOOTH_PASSES
    raw.modifiers.new("Triangulate", "TRIANGULATE")
    fused = raw.evaluated_get(bpy.context.evaluated_depsgraph_get())
    count = len(fused.data.polygons)
    thin = raw.modifiers.new("Thin", "DECIMATE")
    thin.ratio = TRIS_EACH / count
    done = raw.evaluated_get(bpy.context.evaluated_depsgraph_get())
    out = bmesh.new()
    out.from_mesh(done.data)
    # Decimating can leave a face with no area.
    bmesh.ops.dissolve_degenerate(out, edges=out.edges, dist=MERGE_STUDS)
    bmesh.ops.triangulate(out, faces=out.faces)
    # Two faces on the same corners are a flap folded flat: both go.
    same = {}
    for face in out.faces:
        same.setdefault(frozenset(face.verts), []).append(face)
    flaps = [face for twins in same.values() if len(twins) > 1 for face in twins]
    bmesh.ops.delete(out, geom=flaps, context="FACES")
    bpy.data.objects.remove(raw)
    return out


def lay_out(obj):
    """Seen from the front: u across the shape, v from foot to tip."""
    points = [v.co for v in obj.data.vertices]
    left, low = min(p.x for p in points), min(p.z for p in points)
    wide, tall = max(p.x for p in points) - left, max(p.z for p in points) - low
    uv = obj.data.uv_layers.new(name="UV").data
    for loop in obj.data.loops:
        p = points[loop.vertex_index]
        uv[loop.index].uv = (p.x - left) / wide, (p.z - low) / tall


def build():
    parts = {}
    for index, (name, tongues) in enumerate(SHAPES.items()):
        bm = bmesh.new()
        for spec in tongues:
            tongue(bm, *spec)
        fused = melt(bm, name)
        bmesh.ops.translate(fused, verts=fused.verts, vec=((index - 1) * SPACING, 0, 0))
        obj = finish(fused, name)
        for edge in obj.data.edges:
            edge.use_edge_sharp = False
        if obj.data.validate(verbose=True):
            raise SystemExit(f"{name}: Blender had to repair the mesh")
        lay_out(obj)
        parts[name] = obj
    return parts
