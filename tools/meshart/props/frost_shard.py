"""Frost Nip's ice: one jagged shard, drawn in rings and bursts by Vfx/SolidBurst.

A single blade where Blizzard's crystal is a cluster, so a ring of them stays readable.
Pinched at the foot with a long crooked point: a straight prism reads as a pencil.
"""
import math
import random

import bmesh

from meshkit import finish, to_blender

MAX_TRIS = 80
PREVIEW_RGB = {"Shard": (36, 124, 255)}

SEED = 11
SIDES = 5
UNEVEN = (0.8, 1.15)  # each corner's reach, against the ring's radius
FLATTEN = 0.72  # depth against width, so it is a blade and not a post

# Rings as (height, radius, x, z), then the point as (height, x, z).
BLADE = ([(0, 0.38, 0, 0), (1.25, 0.86, -0.08, 0.04), (2.5, 0.5, 0.06, 0)], (4.0, 0.34, -0.1))
SPUR = ([(0.3, 0.2, 0.3, 0.1), (0.95, 0.36, 0.72, 0.16)], (2.0, 1.25, 0.24))


def spike(bm, rings, point, roll):
    loops = []
    for height, radius, x, z in rings:
        loop = []
        for s in range(SIDES):
            a = 2 * math.pi * s / SIDES
            r = radius * roll.uniform(*UNEVEN)
            loop.append(bm.verts.new(to_blender(x + r * math.cos(a), height, z - r * FLATTEN * math.sin(a))))
        loops.append(loop)
    height, x, z = point
    tip = bm.verts.new(to_blender(x, height, z))
    for s in range(SIDES):
        n = (s + 1) % SIDES
        for low, high in zip(loops, loops[1:]):
            bm.faces.new((low[s], low[n], high[n], high[s]))
        bm.faces.new((loops[-1][s], loops[-1][n], tip))
    bm.faces.new(list(reversed(loops[0])))


def build():
    roll, bm = random.Random(SEED), bmesh.new()
    spike(bm, *BLADE, roll)
    spike(bm, *SPUR, roll)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shard = finish(bm, "Shard")
    for poly in shard.data.polygons:
        poly.use_smooth = False
    return {"Shard": shard}
