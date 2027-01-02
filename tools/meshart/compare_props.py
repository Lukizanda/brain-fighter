"""Side-by-side render: the primitive prop (left) against the mesh (right).

The primitive versions are rebuilt from the numbers in the level-art Luau. Run:
  blender --background --factory-startup --python tools/meshart/compare_props.py -- <prop>
"""
import colorsys
import importlib
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]
sys.dont_write_bytecode = True

from meshkit import finish, to_blender  # noqa: E402

OUT = HERE.parents[1] / "build" / "meshart"
PANEL = 900
SAMPLES = 32
CYLINDER_SIDES = 32
CAMERA_REACH = 1.7  # camera distance over the pair's diagonal

PAL = {
    "Fang": (206, 200, 188), "FangDark": (128, 124, 120), "GymSteel": (70, 76, 90),
    "GymWainscot": (108, 142, 136), "GymTimberDark": (98, 80, 64), "GymMatDark": (180, 168, 146),
    "GymLampShade": (96, 128, 122), "GymDoor": (198, 196, 190), "GymDoorDark": (160, 160, 158),
}

_materials = {}


def shade(role, delta):
    h, s, v = colorsys.rgb_to_hsv(*(c / 255 for c in PAL[role]))
    return tuple(c * 255 for c in colorsys.hsv_to_rgb(h, s, min(max(v + delta, 0), 1)))


def linear(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material(rgb):
    key = tuple(round(c) for c in rgb)
    if key not in _materials:
        mat = bpy.data.materials.new(str(key))
        mat.use_nodes = True
        mat.use_backface_culling = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*map(linear, key), 1)
        bsdf.inputs["Roughness"].default_value = 0.6
        _materials[key] = mat
    return _materials[key]


# ---- Roblox primitives, as 4x4 matrices in Roblox axes ----

def cf(x=0, y=0, z=0):
    return Matrix.Translation((x, y, z))


def angles(x=0, y=0, z=0):
    return (Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(z, 4, "Z"))


def from_axes(pos, x, y):
    z = x.cross(y)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = pos
    return m


def solid(made, corners, faces, frame, rgb):
    bm = bmesh.new()
    verts = [bm.verts.new(to_blender(*(frame @ Vector(c)))) for c in corners]
    for face in faces:
        bm.faces.new([verts[i] for i in face])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = finish(bm, "Prim")
    obj.data.materials.append(material(rgb))
    made.append(obj)


def block(made, frame, size, rgb):
    x, y, z = (s / 2 for s in size)
    c = [(a, b, d) for a in (-x, x) for b in (-y, y) for d in (-z, z)]
    solid(made, c, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], frame, rgb)


def wedge(made, frame, size, rgb):
    x, y, z = (s / 2 for s in size)
    c = [(-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z), (-x, y, z), (x, y, z)]
    solid(made, c, [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)], frame, rgb)


def corner_wedge(made, frame, size, rgb):
    x, y, z = (s / 2 for s in size)
    c = [(-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z), (x, y, -z)]
    solid(made, c, [(0, 1, 2, 3), (0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)], frame, rgb)


def cylinder(made, frame, size, rgb):
    """Roblox cylinder: axis along X."""
    n, half, r = CYLINDER_SIDES, size[0] / 2, min(size[1], size[2]) / 2
    c = [(x, r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n))
         for x in (-half, half) for i in range(n)]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces += [tuple(range(n)), tuple(range(n, 2 * n))]
    solid(made, c, faces, frame, rgb)


def rod(made, a, b, dia, rgb):
    x = (b - a).normalized()
    side = Vector((0, 0, 1)) if abs(x.y) > 0.99 else Vector((0, 1, 0))
    z = x.cross(side).normalized()
    cylinder(made, from_axes((a + b) / 2, x, z.cross(x)), ((b - a).length, dia, dia), rgb)


# ---- the current props ----

PENCIL_SHAFT = 6


def pencil_body(made, w):
    block(made, cf(0, PENCIL_SHAFT / 2, 0), (w, PENCIL_SHAFT, w), PAL["GymWainscot"])
    block(made, cf(0, PENCIL_SHAFT, 0), (w + 0.4, 0.9, w + 0.4), PAL["FangDark"])
    return PENCIL_SHAFT + 0.45 - 0.04  # where the sharpened end starts


def old_pencil_tip(made):
    w = 3.5
    base_y = pencil_body(made, w)
    cone_w, cone_h = w * 0.94, w * 1.25

    def pyramid(base, width, height, rgb):
        for k in range(4):
            frame = base @ angles(y=k * math.pi / 2) @ cf(-width / 4, height / 2, width / 4)
            corner_wedge(made, frame, (width / 2, height, width / 2), rgb)

    pyramid(cf(0, base_y, 0), cone_w, cone_h, PAL["Fang"])
    tip = cone_h * 0.38
    pyramid(cf(0, base_y + cone_h - tip, 0), cone_w * 0.38 * 1.14, tip * 1.14, PAL["GymSteel"])


def old_rope_pile(made):
    dia, sides, role = 0.38, 16, "GymMatDark"
    flat = angles(x=math.pi / 2)
    for x, z, height, radius, delta in (
        (0, 0, 0.19, 1.65, -0.04), (0.25, 0.12, 0.47, 1.4, 0.02), (-0.12, -0.08, 0.73, 1.15, -0.01),
    ):
        for i in range(sides):
            p, q = (flat @ Vector((x + math.cos(a) * radius, z + math.sin(a) * radius, -height))
                    for a in (2 * math.pi * i / sides, 2 * math.pi * (i + 1) / sides))
            over = (q - p).normalized() * (dia / 4)
            rod(made, p - over, q + over, dia, shade(role, delta))
    tail = [Vector((x, dia / 2, z)) for x, z in ((1.62, 0), (2.35, 0.45), (2.55, 1.25), (3.15, 1.85), (3.95, 1.9))]
    for p, q in zip(tail, tail[1:]):
        over = (q - p).normalized() * (dia / 4)
        rod(made, p - over, q + over, dia, shade(role, -0.04))
    d = (tail[-1] - tail[-2]).normalized()
    rod(made, tail[-1] - d * 0.15, tail[-1] + d * 0.35, dia + 0.04, PAL["GymTimberDark"])


# yaw, lean from upright, stalk foot height, blade length, width, role, shade
PLANT_LEAVES = [
    (0, 46, 3.3, 3.1, 2, "GymWainscot", -0.05), (51, 40, 3.7, 3, 1.9, "GymLampShade", 0),
    (103, 50, 3.2, 3.1, 2, "GymWainscot", 0), (154, 42, 3.6, 3, 1.9, "GymLampShade", -0.04),
    (206, 48, 3.3, 3.1, 2, "GymWainscot", -0.02), (257, 39, 3.8, 2.9, 1.9, "GymLampShade", 0.02),
    (309, 49, 3.4, 3, 2, "GymWainscot", -0.04), (25, 20, 4.3, 3.1, 1.8, "GymWainscot", 0.04),
    (115, 24, 4.1, 3, 1.8, "GymLampShade", 0.04), (205, 18, 4.5, 3, 1.7, "GymWainscot", 0.02),
    (295, 23, 4.2, 3, 1.8, "GymLampShade", 0.02), (90, 3, 4.9, 2.8, 1.5, "GymWainscot", 0.06),
]


def old_potted_plant(made):
    def drum(role, dia, y0, y1):
        cylinder(made, cf(0, (y0 + y1) / 2, 0) @ angles(z=math.pi / 2), (y1 - y0, dia, dia), PAL[role])

    drum("GymTimberDark", 2.4, 0, 0.5)
    drum("GymDoorDark", 2.9, 0.5, 2.4)
    drum("GymDoor", 3.3, 2.4, 2.9)
    drum("GymTimberDark", 2.6, 2.6, 3.05)
    for yaw, lean, foot_y, length, width, role, delta in PLANT_LEAVES:
        yaw, lean = math.radians(yaw), math.radians(lean)
        flat = Vector((math.cos(yaw), 0, math.sin(yaw)))
        along = flat * math.sin(lean) + Vector((0, math.cos(lean), 0))
        side = Vector((-flat.z, 0, flat.x))
        foot = flat * 0.35 + Vector((0, foot_y, 0))
        rgb = shade(role, delta)
        rod(made, Vector((0, 2.85, 0)), foot + along * 0.2, 0.3, rgb)
        widest = foot + along * (length * 0.4)
        for end in (foot, foot + along * length):
            for s in (-1, 1):
                leg_a, leg_b = end - widest, side * (s * width / 2)
                y, z = leg_a.normalized(), -leg_b.normalized()
                frame = from_axes(widest + (leg_a + leg_b) / 2, y.cross(z), y)
                wedge(made, frame, (0.1, leg_a.length, leg_b.length), rgb)


def new_version(name, made):
    prop = importlib.import_module(name)
    parts = prop.build()
    for role, obj in parts.items():
        obj.data.materials.append(material(prop.PREVIEW_RGB[role]))
        made.append(obj)
    if name == "pencil_tip":
        lift = pencil_body(made, prop.REF_WIDTH)
        for obj in parts.values():
            obj.data.transform(Matrix.Translation((0, 0, lift)))


OLD = {"pencil_tip": old_pencil_tip, "rope_pile": old_rope_pile, "potted_plant": old_potted_plant}
# Camera direction per prop (Blender axes); the default matches build.py.
VIEWS = {"rope_pile": (0.5, -1.0, 1.05), "potted_plant": (0.5, -1.3, 0.45)}
# Further looks at the mesh alone: suffix to camera direction. "low" is a player's eye.
EXTRA_VIEWS = {"rope_pile": {"top": (0, -0.001, 1), "low": (0.25, -1.0, 0.45)}}


def set_stage(objs, view):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.render.resolution_x = scene.render.resolution_y = PANEL
    scene.view_settings.view_transform = "Standard"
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
    scene.camera = cam
    aim(objs, view)


def aim(objs, view):
    cam = bpy.context.scene.camera
    pts = [v.co for o in objs for v in o.data.vertices]
    lo, hi = Vector(map(min, zip(*pts))), Vector(map(max, zip(*pts)))
    target, reach = (lo + hi) / 2, (hi - lo).length
    cam.location = target + Vector(view).normalized() * reach * CAMERA_REACH
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def shot(path, show, hide):
    for objs, hidden in ((show, False), (hide, True)):
        for o in objs:
            o.hide_render = hidden
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(str(path))
    pixels = np.array(image.pixels[:], dtype=np.float32).reshape(PANEL, PANEL, 4)
    bpy.data.images.remove(image)
    path.unlink()
    return pixels


def save(path, pixels):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(path.stem, width, height, alpha=True)
    image.pixels = pixels.ravel()
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def main():
    name = sys.argv[sys.argv.index("--") + 1]
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    old, new = [], []
    OLD[name](old)
    new_version(name, new)
    set_stage(old + new, VIEWS.get(name, (0.7, -1.3, 0.75)))
    both = np.concatenate([shot(OUT / f"{name}_old.png", old, new),
                           shot(OUT / f"{name}_new.png", new, old)], axis=1)
    both[:, PANEL - 2:PANEL + 2] = (0, 0, 0, 1)
    save(OUT / f"{name}_compare.png", both)
    for suffix, view in EXTRA_VIEWS.get(name, {}).items():
        aim(new, view)
        path = OUT / f"{name}_{suffix}.png"
        save(path, shot(path, new, old))
    print(f"[meshart] {name}: old {len(old)} parts")


main()
