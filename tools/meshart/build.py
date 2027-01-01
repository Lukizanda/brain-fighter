"""Build one prop: GLB for upload, manifest for the level-art scripts, preview.

Run through build.sh. Fails if the prop is over its own MAX_TRIS, or if a mesh
has degenerate triangles or neighbouring faces wound opposite ways.
"""
import importlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]

MIN_FACE_AREA = 1e-6


def linear(channel):
    c = channel / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material(role, rgb):
    mat = bpy.data.materials.new(role)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*map(linear, rgb), 1)
    bsdf.inputs["Roughness"].default_value = 0.6
    return mat


def describe(obj):
    """Size and centre in Roblox axes, so a script can place the part exactly."""
    pts = [(v.co.x, v.co.z, -v.co.y) for v in obj.data.vertices]
    lo, hi = [min(a) for a in zip(*pts)], [max(a) for a in zip(*pts)]
    return {
        "tris": len(obj.data.polygons),
        "size": [round(h - l, 4) for l, h in zip(lo, hi)],
        "center": [round((h + l) / 2, 4) for l, h in zip(lo, hi)],
    }


def check(name, parts, max_tris):
    total = sum(len(o.data.polygons) for o in parts.values())
    if total > max_tris:
        raise SystemExit(f"{name}: {total} triangles, budget {max_tris}")
    for role, obj in parts.items():
        if any(p.area < MIN_FACE_AREA for p in obj.data.polygons):
            raise SystemExit(f"{name}/{role}: degenerate triangle")
        for edge_faces in _edge_directions(obj.data).values():
            if len(edge_faces) != len(set(edge_faces)):
                raise SystemExit(f"{name}/{role}: neighbouring faces wound opposite ways")
    return total


def _edge_directions(mesh):
    seen = {}
    for poly in mesh.polygons:
        vs = list(poly.vertices)
        for a, b in zip(vs, vs[1:] + vs[:1]):
            seen.setdefault((min(a, b), max(a, b)), []).append(a < b)
    return seen


def render(path, objs):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.render.resolution_x, scene.render.resolution_y = 900, 900
    scene.view_settings.view_transform = "Standard"
    for obj in objs:
        for mat in obj.data.materials:
            mat.use_backface_culling = True
    bpy.ops.mesh.primitive_plane_add(size=200)
    world = bpy.data.worlds.new("Preview")
    world.use_nodes = True
    next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[1].default_value = 0.6
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 2.5
    sun.rotation_euler = (math.radians(45), 0, math.radians(35))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    for o in (sun, cam):
        scene.collection.objects.link(o)
    pts = [v.co for o in objs for v in o.data.vertices]
    lo = Vector(map(min, zip(*pts)))
    hi = Vector(map(max, zip(*pts)))
    target, reach = (lo + hi) / 2, (hi - lo).length
    cam.location = target + Vector((0.7, -1.3, 0.75)).normalized() * reach * 2.2
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main():
    name, out = sys.argv[sys.argv.index("--") + 1:]
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    prop = importlib.import_module(name)
    parts = prop.build()
    total = check(name, parts, prop.MAX_TRIS)
    for role, obj in parts.items():
        obj.data.materials.append(material(role, prop.PREVIEW_RGB[role]))

    bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", export_yup=True)
    manifest = {"name": name, "tris": total, "parts": {r: describe(o) for r, o in parts.items()}}
    (out / f"{name}.json").write_text(json.dumps(manifest, indent=2) + "\n")
    render(out / f"{name}.png", list(parts.values()))
    print("[meshart]", json.dumps(manifest))


main()
