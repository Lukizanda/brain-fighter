"""Shared helpers for props modelled in headless Blender. See README.md.

Author in studs, in Roblox axes: +Y up, origin at the middle of the prop's
underside. One mesh per palette role, no textures: Studio colours each part from
ART.PAL, so a prop stays recolourable and copies can batch.
"""
import math

import bmesh
import bpy

SMOOTH_ANGLE = math.radians(40)  # edges sharper than this stay hard


def to_blender(x, y, z):
    """Roblox (+Y up) to Blender (+Z up); the glTF exporter turns it back."""
    return (x, -z, y)


def lathe(bm, profile, segments):
    """Revolve [(radius, y), ...] about the Y axis, listed bottom to top on the
    outside. A radius of 0 at either end closes it with a fan."""
    rings = []
    for radius, y in profile:
        if radius == 0:
            rings.append([bm.verts.new(to_blender(0, y, 0))])
            continue
        ring = []
        for i in range(segments):
            a = 2 * math.pi * i / segments
            ring.append(bm.verts.new(to_blender(radius * math.cos(a), y, -radius * math.sin(a))))
        rings.append(ring)
    _skin(bm, rings)


def rounded_plate(bm, layers, corner_segments):
    """Stack rounded squares [(half_width, corner_radius, y), ...], bottom to
    top, and cap the top. The underside stays open: it sits on the floor."""
    rings = []
    for half, radius, y in layers:
        ring = []
        for quarter in range(4):
            cx = (half - radius) * (1 if quarter in (0, 3) else -1)
            cz = (half - radius) * (1 if quarter in (0, 1) else -1)
            for i in range(corner_segments + 1):
                a = math.pi / 2 * (quarter + i / corner_segments)
                ring.append(bm.verts.new(to_blender(
                    cx + radius * math.cos(a), y, -(cz + radius * math.sin(a)))))
        rings.append(ring)
    _skin(bm, rings)
    bm.faces.new(rings[-1])


def _skin(bm, rings):
    for low, high in zip(rings, rings[1:]):
        count = max(len(low), len(high))
        for i in range(count):
            j = (i + 1) % count
            if len(low) == 1:
                bm.faces.new((low[0], high[j], high[i]))
            elif len(high) == 1:
                bm.faces.new((low[i], low[j], high[0]))
            else:
                bm.faces.new((low[i], low[j], high[j], high[i]))


def finish(bm, name):
    """Triangulate, shade, and link the mesh as an object called `name`."""
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for face in bm.faces:
        face.smooth = True
    for edge in bm.edges:
        if len(edge.link_faces) == 2 and edge.calc_face_angle(0) > SMOOTH_ANGLE:
            edge.smooth = False
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj
