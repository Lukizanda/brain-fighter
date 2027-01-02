"""Blender side of brain_build.py: builds the Brain as he is today ("current"),
with the last version of the modelled lobes ("previous", from its GLB) and with
this one ("new"), and renders them all from the same cameras.

Lit like the game: flat ambient plus lights that the folds do not shadow. A
second, flat-colour pass lets brain_build.py draw the dark outline, which
follows what a Highlight does (one round the face, one round the body).
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]

import brain_lobes  # noqa: E402
from brain_constants import C, angles, crown, look_at, mirrored, move  # noqa: E402
from meshkit import to_blender  # noqa: E402

PREVIOUS = HERE.parents[1] / "build/meshart/brain/brain_lobes_v1.glb"
SIDES = (-1, 1)
TAU = 2 * math.pi
RESOLUTION = 900
SAMPLES = 24
LENS = 50
DISTANCE = 23
AIM = (0, 0.6, 0)
# Where each camera stands, as a direction from AIM.
VIEWS = {
    "front": (0.62, 0.22, -1),
    "side": (1, 0.08, 0),
    "top": (0.25, 1.5, -0.55),
    "back": (-0.55, 0.35, 1),
}
OPEN_RADIANS = math.radians(38)  # ExposedConstants.LOBE_OPEN_RADIANS
CAP_MAX_SINK = 0.75              # BossPuppetConstants
FACE_DEPTH, CAP_HEIGHT = 4.6, 4  # BossPuppetConstants


def squashed(amount):
    return np.array((1 + amount / 2, 1 - amount, 1 + amount / 2))


# BREATH_SCALE and WOBBLE_SQUASH at their peaks together; then the hardest
# squash any pose asks for, CeremonyConstants.LANDING_SQUASH.
HIT = squashed(0.12) * (1 - 0.035)
LANDING = squashed(0.38)
# Shot name: view, lobes open (radians), lobe scale, cap worn.
SHOTS = {
    "front": ("front", 0, np.ones(3), True),
    "side": ("side", 0, np.ones(3), True),
    "top": ("top", 0, np.ones(3), False),
    "back": ("back", 0, np.ones(3), True),
    "open": ("front", OPEN_RADIANS, np.ones(3), True),
    "squash_hit": ("front", 0, HIT, True),
    "squash_landing": ("front", 0, LANDING, True),
}

AMBIENT = 0.42
ROUGHNESS, SPECULAR = 0.5, 0.25
KEY_LIGHT = (2.1, (50, 0, 28))
FILL_LIGHT = (0.55, (70, 0, -60))
MASK_BODY, MASK_FACE = (0, 255, 0), (255, 0, 0)
FACE_ROLES = {"White", "Pupil", "Glint", "Hair"}
BALL_SEGMENTS, BALL_RINGS = 32, 16


def linear(rgb):
    c = np.array(rgb) / 255
    return (*np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4), 1)


def emission(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    glow, out = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
    glow.inputs["Color"].default_value = linear(rgb)
    mat.node_tree.links.new(glow.outputs[0], out.inputs[0])
    return mat


def plastic(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = linear(rgb)
    bsdf.inputs["Roughness"].default_value = ROUGHNESS
    bsdf.inputs["Specular IOR Level"].default_value = SPECULAR
    bsdf.inputs["Emission Color"].default_value = linear(rgb)
    bsdf.inputs["Emission Strength"].default_value = AMBIENT
    return mat


class Scene:
    """Collects objects, each with its role's material, and can clear them."""

    def __init__(self):
        rgb = {
            **brain_lobes.GROUP_RGB,
            "White": C.EYE_COLOR, "Pupil": C.PUPIL_COLOR, "Glint": C.GLINT_COLOR, "Hair": C.HAIR_COLOR,
            "Cap": C.CAP_COLOR, "Gold": C.TASSEL_COLOR, "Core": C.CORE_COLOR,
        }
        glowing = {"Pupil", "Glint", "Core"}
        self.materials = {r: (emission if r in glowing else plastic)(r, c) for r, c in rgb.items()}
        self.masks = {
            r: emission(r + "Mask", MASK_FACE if r in FACE_ROLES else MASK_BODY) for r in rgb
        }
        self.objects = []

    def add(self, obj, role):
        obj.data.materials.clear()
        obj.data.materials.append(self.materials[role])
        self.objects.append((obj, role))

    def mesh(self, role, points, faces, smooth=True, uvs=None):
        mesh = bpy.data.meshes.new(role)
        mesh.from_pydata([to_blender(*p) for p in points], [], faces)
        mesh.shade_smooth() if smooth else mesh.shade_flat()
        if uvs is not None:
            mesh.uv_layers.new().data.foreach_set("uv", uvs)
        obj = bpy.data.objects.new(role, mesh)
        bpy.context.scene.collection.objects.link(obj)
        self.add(obj, role)

    def ellipsoid(self, role, size, at):
        points, faces = BALL
        self.mesh(role, apply(at, points * np.asarray(size) / 2), faces)

    def cylinder(self, role, diameter, length, at):
        ring = np.linspace(0, TAU, BALL_SEGMENTS, endpoint=False)
        points = [(math.cos(a) * diameter / 2, y, math.sin(a) * diameter / 2) for y in (-length / 2, length / 2) for a in ring]
        n = BALL_SEGMENTS
        faces = [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        faces += [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        self.mesh(role, apply(at, np.array(points)), faces, smooth=False)

    def box(self, role, size, at):
        points = np.array([(x, y, z) for x in SIDES for y in SIDES for z in SIDES]) * np.asarray(size) / 2
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self.mesh(role, apply(at, points), faces, smooth=False)

    def clear(self):
        for obj, _ in self.objects:
            bpy.data.objects.remove(obj)
        self.objects = []


def apply(frame, points):
    return points @ np.asarray(frame)[:3, :3].T + np.asarray(frame)[:3, 3]


def _ball():
    points, faces = [(0, -1, 0)], []
    for r in range(1, BALL_RINGS):
        tilt = math.pi * r / BALL_RINGS
        for s in range(BALL_SEGMENTS):
            a = TAU * s / BALL_SEGMENTS
            points.append((math.sin(tilt) * math.cos(a), -math.cos(tilt), -math.sin(tilt) * math.sin(a)))
    points.append((0, 1, 0))
    top, n = len(points) - 1, BALL_SEGMENTS
    for s in range(n):
        t = (s + 1) % n
        faces.append((0, 1 + t, 1 + s))
        for r in range(BALL_RINGS - 2):
            low, high = 1 + r * n, 1 + (r + 1) * n
            faces.append((low + s, low + t, high + t, high + s))
        faces.append((1 + (BALL_RINGS - 2) * n + s, 1 + (BALL_RINGS - 2) * n + t, top))
    return np.array(points), faces


BALL = _ball()


# ── The brain as it is today: BrainDress.luau, in Python ─────────────

def lobe_frame(side, opened):
    hinge, centre = mirrored(C.LOBE_HINGE, side), np.array((C.LOBE_CENTRE_X * side, 0, 0))
    return move(*hinge) * angles(0, 0, -side * opened) * move(*(centre - hinge))


def current_folds(side):
    """(size, frame in the lobe, band) of each of a lobe's fold ellipsoids."""
    for band in range(1, C.FOLD_BANDS + 1):
        def point(i):
            t = C.FOLD_REACH * (2 * i / C.FOLD_SEGMENTS - 1)
            angle = (band - 1) * TAU / C.FOLD_BANDS + C.FOLD_WIGGLE_RADIANS * math.sin(
                C.FOLD_WAVES * math.pi * t + band * C.FOLD_PHASE_STEP)
            ring = math.sqrt(1 - t * t)
            return C.LOBE_RADII * (side * ring * math.cos(angle), ring * math.sin(angle), t)
        for i in range(C.FOLD_SEGMENTS):
            a, b = point(i), point(i + 1)
            thickness = 2 * crown((a[2] + b[2]) / 2)
            yield (thickness, thickness, np.linalg.norm(b - a) * C.FOLD_OVERLAP), look_at((a + b) / 2, b), band


def stretched(frame, scale):
    """BossPuppet.scaleFolds: moved by the squash, stretched along its own axes."""
    turn = np.asarray(frame)[:3, :3]
    at = np.array(frame)
    at[:3, 3] *= scale
    return at, np.linalg.norm(turn.T * scale, axis=1)


def add_current_lobes(scene, opened, scale):
    for side in SIDES:
        lobe = lobe_frame(side, opened)
        scene.ellipsoid("Groove", C.LOBE_RADII * 2 * scale, lobe)
        for size, frame, band in current_folds(side):
            at, grow = stretched(frame, scale)
            scene.ellipsoid("FoldDark" if band % 2 == 0 else "FoldLight", size * grow, lobe * at)


def add_modelled_lobes(scene, objects, opened, scale):
    for obj in objects:
        side = -1 if obj.name.startswith("Left") else 1
        points = np.array([(v.co.x, v.co.z, -v.co.y) for v in obj.data.vertices]) * scale
        faces = [tuple(f.vertices) for f in obj.data.polygons]
        layer = obj.data.uv_layers.active
        uvs = [c for loop in layer.data for c in loop.uv] if layer else None
        role = obj.name.removeprefix("Left").removeprefix("Right")
        scene.mesh(role, apply(lobe_frame(side, opened), points), faces, uvs=uvs)
        bpy.data.objects.remove(obj)


def add_new_lobes(scene, opened, scale):
    add_modelled_lobes(scene, list(brain_lobes.build().values()), opened, scale)


def add_previous_lobes(scene, opened, scale):
    bpy.ops.import_scene.gltf(filepath=str(PREVIOUS))
    add_modelled_lobes(scene, [o for o in bpy.context.selected_objects if o.type == "MESH"], opened, scale)


def add_stand_ins(scene, opened, scale, cap):
    scene.ellipsoid("Core", np.full(3, C.CORE_DIAMETER), move(*C.CORE_OFFSET))
    scene.ellipsoid("Groove", C.CEREBELLUM_SIZE, move(*C.CEREBELLUM_OFFSET))
    scene.ellipsoid("FoldDark", C.STEM_SIZE, C.STEM_CFRAME)
    face = move(0, 0, -FACE_DEPTH * (scale[2] - 1))
    for side in SIDES:
        eye = face * move(*mirrored(C.EYE_CENTRE, side))
        gaze = mirrored(C.GAZE, side) / np.linalg.norm(C.GAZE)
        scene.ellipsoid("White", np.full(3, C.EYE_DIAMETER), eye)
        scene.ellipsoid("Pupil", np.full(3, C.PUPIL_DIAMETER), eye * move(*gaze * C.PUPIL_FORWARD))
        scene.ellipsoid("Glint", np.full(3, C.GLINT_DIAMETER), eye * move(*(gaze * C.GLINT_FORWARD + C.GLINT_OFFSET)))
        scene.ellipsoid("Hair", C.BROW_SIZE, face * move(*mirrored(C.BROW_CENTRE, side)) * angles(0, 0, C.BROW_TILT_RADIANS * side))
        for i in range(C.MUSTACHE_SEGMENTS):
            ua, ub = i / C.MUSTACHE_SEGMENTS, (i + 1) / C.MUSTACHE_SEGMENTS
            a, b = whisker(side, ua), whisker(side, ub)
            thick = C.MUSTACHE_THICKNESS * (1 - (ua + ub) / 2) ** C.MUSTACHE_TAPER_POWER + C.MUSTACHE_TIP_THICKNESS
            size = (thick * C.MUSTACHE_FLATTEN, thick, np.linalg.norm(b - a) * C.MUSTACHE_OVERLAP)
            scene.ellipsoid("Hair", size, face * look_at((a + b) / 2, b))
    if cap:
        sink = CAP_HEIGHT * (scale[1] - 1) - (CAP_MAX_SINK if opened else 0)
        add_cap(scene, move(0, max(sink, -CAP_MAX_SINK), 0) * C.CAP_CFRAME)


def whisker(side, u):
    flick = max(0, u - C.MUSTACHE_FLICK_FROM) / (1 - C.MUSTACHE_FLICK_FROM)
    return C.MUSTACHE_START + (
        side * C.MUSTACHE_HALF_WIDTH * u,
        -C.MUSTACHE_DROP * u**C.MUSTACHE_DROP_POWER + C.MUSTACHE_FLICK * flick * flick,
        C.MUSTACHE_WRAP * u * u,
    )


def add_cap(scene, worn):
    def cord(a, b, diameter):
        scene.cylinder("Gold", diameter, np.linalg.norm(b - a), worn * look_at((a + b) / 2, b) * angles(math.pi / 2, 0, 0))

    scene.cylinder("Cap", C.SKULLCAP_DIAMETER, C.SKULLCAP_HEIGHT, worn * move(0, C.SKULLCAP_Y, 0))
    scene.box("Cap", C.BOARD_SIZE, worn * move(0, C.BOARD_Y, 0) * angles(0, C.BOARD_TURN_RADIANS, 0))
    scene.cylinder("Gold", C.BUTTON_DIAMETER, C.BUTTON_HEIGHT, worn * move(0, C.BUTTON_Y, 0))
    knot = C.CORD_CORNER - (0, C.CORD_DROP, 0)
    cord(C.CORD_START, C.CORD_CORNER, C.CORD_DIAMETER)
    cord(C.CORD_CORNER + (1e-3, 0, 0), knot, C.CORD_DIAMETER)  # lookAt needs a hint of a side
    scene.ellipsoid("Gold", np.full(3, C.KNOT_DIAMETER), worn * move(*knot))
    cord(knot + (1e-3, 0, 0), knot - (0, C.TASSEL_LENGTH, 0), C.TASSEL_DIAMETER)


# ── Cameras and passes ──────────────────────────────────────────────

def set_up():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = RESOLUTION
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = True  # brain_build.py puts the backdrop in
    for energy, turn in (KEY_LIGHT, FILL_LIGHT):
        light = bpy.data.objects.new("Light", bpy.data.lights.new("Light", "SUN"))
        light.data.energy, light.data.use_shadow = energy, False
        light.rotation_euler = [math.radians(a) for a in turn]
        scene.collection.objects.link(light)
    scene.camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.camera.data.lens = LENS
    scene.collection.objects.link(scene.camera)


def aim(view):
    from mathutils import Vector
    camera = bpy.context.scene.camera
    target = Vector(to_blender(*AIM))
    direction = Vector(to_blender(*VIEWS[view])).normalized()
    camera.location = target + direction * DISTANCE
    camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()


def shoot(scene, out, name):
    render = bpy.context.scene
    for pass_name, materials, samples in (("beauty", scene.materials, SAMPLES), ("mask", scene.masks, 1)):
        for obj, role in scene.objects:
            obj.data.materials[0] = materials[role]
        render.eevee.taa_render_samples = samples
        render.render.filepath = str(out / f"{name}.{pass_name}.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out, wanted = Path(args[0]), args[1:] or list(SHOTS)
    set_up()
    scene = Scene()
    looks = {"current": add_current_lobes, "new": add_new_lobes}
    if PREVIOUS.exists():
        looks["previous"] = add_previous_lobes
    for shot in wanted:
        view, opened, scale, cap = SHOTS[shot]
        aim(view)
        for look, add_lobes in looks.items():
            add_lobes(scene, opened, scale)
            add_stand_ins(scene, opened, scale, cap)
            shoot(scene, out, f"{shot}.{look}")
            scene.clear()


if __name__ == "__main__":
    main()
