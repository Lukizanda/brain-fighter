"""Pootunia put together and posed, as it is in the game now and as the mesh kit.

  blender --background --factory-startup --python tools/meshart/pootunia_looks.py

Writes build/meshart/pootunia/*.png. "now" is Vfx/PootuniaRig's own maths on
Vfx/PootuniaBody's numbers, and the poses are PootuniaConstants.ShotShape's.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]
sys.dont_write_bytecode = True

import pootunia  # noqa: E402
from meshkit import to_blender  # noqa: E402

OUT = HERE.parents[1] / "build" / "meshart" / "pootunia"
TAU = 2 * math.pi
SPACING = 7.6

PALETTES = {
    "friend": {"skin": [(204, 88, 170), (166, 58, 138)], "flesh": [(246, 206, 230), (232, 178, 212)],
               "root": (226, 208, 160), "leaf": (90, 170, 60), "bloom": (255, 130, 200), "heart": (255, 240, 200)},
    "rival": {"skin": [(86, 78, 128), (44, 40, 68)], "flesh": [(190, 190, 218), (160, 158, 192)],
              "root": (150, 150, 130), "leaf": (120, 170, 50), "bloom": (176, 220, 72), "heart": (206, 236, 130)},
}
LAYERS, ROOTS, PETALS, SPIKES = 8, 5, 5, 6
PEEL_ORDER = (5, 6, 4, 1, 8, 7, 3, 2)
TIP_HEIGHT, TIP_AT_STRETCH = 6.4, 8.6
FLESH_WIDE, FLESH_HIGH = 0.8, 0.9
HURT_SAG, BARE_AT_HEALTH = 0.2, 0.44
SHUT_SCALE = 0.35

# low, mid, top, high, lean away, open, tip held at TIP_AT_STRETCH
POSES = {
    "rest": (1, 1, 1, 1, 0, 1, False),
    "swell": (1.42, 1.45, 1.15, 1.08, 0.2, 0.8, False),
    "squash": (1.55, 1.55, 1.35, 0.58, 0.5, 0.6, False),
    "stretch": (0.76, 0.76, 0.95, 1, 0, 1.5, True),
}


def linear(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


_mats = {}


def material(rgb):
    if rgb not in _mats:
        mat = bpy.data.materials.new(str(rgb))
        mat.use_nodes = True
        mat.use_backface_culling = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*map(linear, rgb), 1)
        bsdf.inputs["Roughness"].default_value = 0.5
        _mats[rgb] = mat
    return _mats[rgb]


def move(x, y, z):
    return Matrix.Translation((x, y, z))


def rot(x=0, y=0, z=0):
    return Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(z, 4, "Z")


def grow(x, y, z):
    return Matrix.Diagonal((x, y, z, 1))


def turn_of(index, count):
    return rot(y=TAU * (index - 1) / count)


TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def place(mesh, frame, rgb):
    obj = bpy.data.objects.new("Piece", mesh.copy())
    obj.data.materials.clear()
    obj.data.materials.append(material(rgb))
    obj.data.transform(TO_BLENDER @ frame @ TO_BLENDER.inverted())
    obj.data.update()
    bpy.context.scene.collection.objects.link(obj)


def ball_mesh():
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=32, ring_count=16)
    obj = bpy.context.object
    obj.data.shade_smooth()
    mesh = obj.data
    bpy.data.objects.remove(obj)
    return mesh


def lerp(a, b, t):
    return a + (b - a) * t


def posed(name, bared, palette):
    low, mid, top, high, lean, opened, held = POSES[name]
    skins = [0 if i + 1 in PEEL_ORDER[:bared] else 1 for i in range(LAYERS)]
    share = lerp(FLESH_HIGH, 1, sum(skins) / LAYERS)
    health = 1 - bared / LAYERS * (1 - BARE_AT_HEALTH)
    high *= 1 - (1 - health) * HURT_SAG
    if held:
        high = TIP_AT_STRETCH / (TIP_HEIGHT * share)
    colour = [palette["skin" if skins[i] else "flesh"][i % 2] for i in range(LAYERS)]
    return low, mid, top, high, lean, opened, skins, share, colour


# ---- as it is now ----

def squeezed(size, tilt_deg, wide, high):
    tilt = math.radians(tilt_deg)
    cos, sin = math.cos(tilt), math.sin(tilt)
    long, thick = size[1] ** 2, size[2] ** 2
    upward = high * high * (long * cos * cos + thick * sin * sin)
    outward = wide * wide * (long * sin * sin + thick * cos * cos)
    mixed = high * wide * cos * sin * (long - thick)
    middle = (upward + outward) / 2
    spread = math.sqrt(((upward - outward) / 2) ** 2 + mixed * mixed)
    return (size[0] * wide, math.sqrt(middle + spread), math.sqrt(max(middle - spread, 0))), \
        math.atan2(2 * mixed, upward - outward) / 2


LOWER = (0.89, 2.09, (2, 3.45, 2.87), 14.6)
UPPER = (1.12, 3.68, (1.6, 4.35, 1.15), -27.4)
NECK = (0, 5, (1.26, 3.31, 1.26), 0)


def draw_now(ball, base, pose, bared, side):
    palette = PALETTES[side]
    low, mid, top, high, lean, opened, skins, share, colour = posed(pose, bared, palette)
    height = TIP_HEIGHT * high

    def bend(up):
        z = lean * (max(up / height, 0)) ** 2
        return move(0, up, z) @ rot(x=z * 2 / max(up, 0.05))

    def put(size, frame, rgb):
        place(ball, base @ frame @ grow(*size), rgb)

    def piece(spec, turn, wide, tall, rgb):
        out, up, size, tilt_deg = spec
        size, tilt = squeezed(size, tilt_deg, wide, tall)
        put(size, bend(up * tall) @ turn @ move(0, 0, out * wide) @ rot(x=tilt), rgb)

    for i in range(LAYERS):
        wide, tall = lerp(FLESH_WIDE, 1, skins[i]), lerp(FLESH_HIGH, 1, skins[i]) * high
        piece(LOWER, turn_of(i + 1, LAYERS), wide * low, tall, colour[i])
        piece(UPPER, turn_of(i + 1, LAYERS), wide * mid, tall, colour[i])
    piece(NECK, Matrix(), lerp(FLESH_WIDE, 1, sum(skins) / LAYERS) * top, share * high, palette["skin"][0])
    for i in range(ROOTS):
        put((0.65, 2.9, 0.5), turn_of(i + 1.5, ROOTS) @ move(0, 0.42, 2) @ rot(x=math.radians(103)), palette["root"])
    tip, shown = bend(TIP_HEIGHT * share * high), lerp(SHUT_SCALE, 1, opened)
    if side == "rival":
        for i in range(SPIKES):
            tilt = math.radians((44, 14)[i % 2] * opened)
            put((0.56 * shown, 1.75 * shown, 0.38 * shown),
                tip @ turn_of(i + 1, SPIKES) @ rot(x=tilt) @ move(0, 1.75 * shown * 0.42, 0),
                palette["bloom" if i % 2 == 0 else "leaf"])
        return
    for i in range(2):
        put((0.7 * shown, 1.55 * shown, 0.2 * shown),
            tip @ rot(y=math.radians(70) + math.pi * i) @ rot(x=math.radians(36 * opened)) @ move(0, 0.775 * shown, 0),
            palette["leaf"])
    bloom = tip @ move(0, 0, -0.42) @ rot(x=math.radians(-48))
    put((0.54 * shown, 0.4 * shown, 0.54 * shown), bloom @ move(0, 0.1, 0), palette["heart"])
    fold = math.radians(lerp(75, 14, opened))
    for i in range(PETALS):
        put((0.95 * shown, 0.26 * shown, 1.05 * shown),
            bloom @ turn_of(i + 1.5, PETALS) @ rot(x=-fold) @ move(0, 0, 0.6 * shown), palette["bloom"])


# ---- the mesh kit ----

NEW_BLOOM_AT, NEW_BLOOM_NOD_DEG = (0, 0.1, -0.5), -62
NEW_PETAL_DEG = (62, 16)
# Behind the flower: in front of it the two read as eyebrows over an eye.
NEW_LEAF_AT, NEW_LEAF_TILT_DEG, NEW_LEAF_TURN_DEG = (0, 0.1, 0.3), 24, 62
NEW_SPIKE_TILT_DEG = (38, 8)


def draw_mesh(kit, ball, base, pose, bared, side, loose=0):
    palette = PALETTES[side]
    low, mid, _, high, lean, opened, skins, share, colour = posed(pose, bared, palette)
    tall = share * high
    bent = base @ rot(x=math.atan2(lean, TIP_HEIGHT * tall))

    for i in range(LAYERS):
        wide = lerp(FLESH_WIDE, 1, skins[i]) * (low + mid) / 2
        place(kit["Layer"], bent @ turn_of(i + 1, LAYERS) @ grow(wide, tall, wide), colour[i])
    for i in range(ROOTS):
        place(kit["Root"], base @ turn_of(i + 1.5, ROOTS), palette["root"])
    tip, shown = bent @ move(0, TIP_HEIGHT * tall, 0), lerp(SHUT_SCALE, 1, opened)
    size = grow(shown, shown, shown)
    if side == "rival":
        for i in range(SPIKES):
            tilt = math.radians(NEW_SPIKE_TILT_DEG[i % 2] * opened)
            place(kit["Spike"], tip @ turn_of(i + 1, SPIKES) @ rot(x=tilt) @ move(0, 0, 0.08) @ size,
                  palette["bloom" if i % 2 == 0 else "leaf"])
    else:
        for i in range(2):
            turn = rot(y=math.radians(NEW_LEAF_TURN_DEG) * (1 - 2 * i))
            place(kit["Leaf"], tip @ move(*NEW_LEAF_AT) @ turn @ rot(x=math.radians(NEW_LEAF_TILT_DEG * opened)) @ size, palette["leaf"])
        bloom = tip @ move(*NEW_BLOOM_AT) @ rot(x=math.radians(NEW_BLOOM_NOD_DEG))
        place(ball, bloom @ move(0, 0.12 * shown, 0) @ size @ grow(0.5, 0.42, 0.5), palette["heart"])
        fold = math.radians(lerp(*NEW_PETAL_DEG, opened))
        for i in range(PETALS):
            place(kit["Petal"], bloom @ turn_of(i + 1.5, PETALS) @ rot(x=-fold) @ size, palette["bloom"])
    # Husks just come away, the last to go nearest the bulb.
    flights = [move(0, -0.2, 0.75) @ rot(x=0.22), move(0.5, 0.3, 1.5) @ rot(x=0.5, z=-0.35)]
    for n in range(loose):
        layer = PEEL_ORDER[bared - 1 - n]
        frame = turn_of(layer, LAYERS) @ flights[n] @ grow(1, tall, 1)
        place(kit["Skin"], base @ frame, palette["skin"][(layer - 1) % 2])


def draw_baby(kit, at, side):
    palette = PALETTES[side]
    for role, rgb in (("BabyLight", palette["skin"][0]), ("BabyDark", palette["skin"][1]), ("BabyTip", palette["bloom"])):
        place(kit[role], at, rgb)


def draw_baby_now(ball, at, side):
    palette = PALETTES[side]
    for i in range(6):
        place(ball, at @ turn_of(i + 1, 6) @ move(0, -0.2, 0.36) @ rot(x=math.radians(-20)) @ grow(1.1, 1.7, 1.1),
              palette["skin"][i % 2])
    place(ball, at @ move(0, 0.5, 0) @ grow(0.75, 1.6, 0.75), palette["bloom"])


# ---- pictures ----

def stage():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    back = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    back.inputs[0].default_value = (0.75, 0.8, 0.9, 1)
    back.inputs[1].default_value = 0.65
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle = 2.2, 0.1
    sun.rotation_euler = (math.radians(42), 0, math.radians(215))
    scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=300)
    bpy.context.object.data.materials.append(material((196, 160, 116)))
    kit = {role: obj.data.copy() for role, obj in pootunia.build().items()}
    for obj in [o for o in scene.objects if o.name in pootunia.PREVIEW_RGB]:
        bpy.data.objects.remove(obj)
    return kit, ball_mesh()


def shoot(name, target, direction, distance, size):
    scene = bpy.context.scene
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    cam.data.lens = 60
    at, toward = Vector(to_blender(*target)), Vector(to_blender(*direction)).normalized()
    cam.location = at + toward * distance
    cam.rotation_euler = (-toward).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = str(OUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)


# The front is -Z, so seen from there +X is on the left.
def slots(count):
    return [move(SPACING * ((count - 1) / 2 - i), 0, 0) for i in range(count)]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    shots = [("rest", 0), ("swell", 0), ("squash", 0), ("stretch", 0), ("rest", 4)]
    for look in ("now", "mesh"):
        kit, ball = stage()
        for at, (pose, bared) in zip(slots(len(shots)), shots):
            if look == "now":
                draw_now(ball, at, pose, bared, "friend")
            else:
                draw_mesh(kit, ball, at, pose, bared, "friend", loose=2 if bared else 0)
        shoot(f"poses_{look}", (0, 4.7, 0), (0, 0.22, -1), 66, (1800, 620))

        kit, ball = stage()
        left, right = slots(2)
        for at, side in ((left, "friend"), (right, "rival")):
            bomb = at @ move(-3.3, 1.35, -2.2) @ rot(x=-0.25, z=0.3)
            if look == "now":
                draw_now(ball, at, "rest", 0, side)
                draw_baby_now(ball, bomb, side)
            else:
                draw_mesh(kit, ball, at, "rest", 0, side)
                draw_baby(kit, bomb, side)
        shoot(f"sides_{look}", (-0.8, 3.9, 0), (0.12, 0.2, -1), 32, (1200, 760))

    kit, ball = stage()
    draw_mesh(kit, ball, slots(2)[0], "rest", 4, "friend", loose=2)
    draw_mesh(kit, ball, slots(2)[1], "rest", 7, "rival", loose=2)
    shoot("peeled_mesh", (0, 3.6, 0), (0.1, 0.25, -1), 32, (1200, 760))


main()
