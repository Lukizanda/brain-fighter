"""Bakes the school bell's wear and the flames' colour fade, and renders each
beside its flat version. Nothing is uploaded. Run with Blender:

    blender --background --factory-startup --python tools/meshart/texture_looks.py -- <bell|flame> <out dir>

The bell's image is grey and is tinted in Roblox. The flames' is real colour.
"""
import importlib
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]

BAKE_SAMPLES, RENDER_SAMPLES, MARGIN_PX = 24, 48, 8
RENDER_SIZE = (1400, 800)

BELL_SIZE = 1024
STEEL, STEEL_LIGHT = (70, 76, 90), (150, 156, 170)
PLAIN = 0.6  # the clean surface; the tint is brightened to match, so wear can go lighter
CREASE_DARK = 0.5
BLOTCH, STREAK, RIM_WEAR = 0.07, 0.11, 0.26
RIM_TOP = 1.5      # studs up from the mouth
CRACK_TOP, CRACK_WIDTH, CRACK_STEPS = 4.6, 0.2, 6
CRACK_WANDER = 0.1  # radians

FLAME_SIZE = 256
FADE = [(0.0, (255, 214, 64)), (0.22, (255, 176, 30)), (0.5, (250, 104, 10)), (0.8, (222, 52, 10)), (1.0, (186, 30, 8))]
LICKS, LICK_REACH = 3, 0.06  # waves across the image, and how far they move the fade
# What Inferno stacks today (Effects/Red.luau FLAME_LAYERS): colour, width, height, turn
LAYERS = [((222, 52, 10), 1, 1, 0), ((255, 128, 10), 1.14, 0.74, 40), ((255, 206, 50), 1.26, 0.5, 86)]


def linear(c):
    c = np.asarray(c) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def shader(name, build):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    links.new(build(nodes, links), out.inputs[0])
    return mat


def bake(obj, size, build):
    """One emitted value per texel, as a (size, size, 3) array with row 0 at the bottom."""
    image = bpy.data.images.new("Bake", size, size, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"

    def emit(nodes, links):
        glow = nodes.new("ShaderNodeEmission")
        links.new(build(nodes, links), glow.inputs[0])
        target = nodes.new("ShaderNodeTexImage")
        target.image = image
        nodes.active = target
        return glow.outputs[0]

    obj.data.materials.clear()
    obj.data.materials.append(shader("Bake", emit))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="EMIT", margin=MARGIN_PX)
    return np.array(image.pixels[:]).reshape(size, size, 4)[..., :3]


def occlusion(reach):
    def build(nodes, links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.inputs["Distance"].default_value, node.samples = reach, 16
        return node.outputs["AO"]
    return build


def noise(scale, stretch=(1, 1, 1), detail=1):
    def build(nodes, links):
        where, squash, node = (nodes.new(k) for k in ("ShaderNodeNewGeometry", "ShaderNodeVectorMath", "ShaderNodeTexNoise"))
        squash.operation = "MULTIPLY"
        squash.inputs[1].default_value = stretch
        node.inputs["Scale"].default_value, node.inputs["Detail"].default_value = scale, detail
        links.new(where.outputs["Position"], squash.inputs[0])
        links.new(squash.outputs[0], node.inputs["Vector"])
        return node.outputs["Fac"]
    return build


def position(nodes, links):
    return nodes.new("ShaderNodeNewGeometry").outputs["Position"]


def ramp(x, low, high):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def save(pixels, path):
    size = pixels.shape[0]
    image = bpy.data.images.new(path.stem, size, size)
    image.pixels = np.dstack([pixels, np.ones((size, size))]).astype(np.float32).ravel()
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()
    return bpy.data.images.load(str(path))


def unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")


def bell_wear(obj):
    at = bake(obj, BELL_SIZE, position)
    near, wide = (bake(obj, BELL_SIZE, occlusion(d))[..., 0] for d in (0.5, 3.0))
    blotch = bake(obj, BELL_SIZE, noise(0.35))[..., 0]
    streak = bake(obj, BELL_SIZE, noise(1.1, (1, 1, 0.1)))[..., 0]
    fine = bake(obj, BELL_SIZE, noise(1.2))[..., 0]

    height, angle = at[..., 2], np.arctan2(at[..., 1], at[..., 0])
    radius = np.hypot(at[..., 0], at[..., 1])
    grey = np.full(height.shape, PLAIN)
    grey -= BLOTCH * ramp(blotch, 0.4, 0.65)
    grey -= STREAK * ramp(streak, 0.42, 0.68)
    grey += RIM_WEAR * ramp(-height, -RIM_TOP, -0.5) * ramp(fine, 0.3, 0.6)
    light = ramp(0.5 * near + 0.5 * wide, 0, 0.9)
    grey *= CREASE_DARK + (1 - CREASE_DARK) * light

    # A jagged crack up from the mouth, thinning as it climbs.
    steps = np.random.default_rng(4).uniform(-CRACK_WANDER, CRACK_WANDER, CRACK_STEPS + 1)
    path = -math.pi / 2 + np.interp(height, np.linspace(0, CRACK_TOP, CRACK_STEPS + 1), steps)
    off = np.abs(angle - path) * radius
    width = CRACK_WIDTH * np.clip(1 - height / CRACK_TOP, 0, 1) + 0.012
    wall = (height < CRACK_TOP) & (radius > 2.4)
    grey = np.where(wall & (off < width * 1.7), np.minimum(grey + 0.14, 1), grey)
    grey = np.where(wall & (off < width), 0.06, grey)
    return np.repeat(np.clip(grey, 0.04, 1)[..., None], 3, axis=2)


def painted(name, image, tint=(255, 255, 255), metallic=0.0, rough=0.6, glow=0.0, flat=None):
    def build(nodes, links):
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Metallic"].default_value, bsdf.inputs["Roughness"].default_value = metallic, rough
        bsdf.inputs["Emission Strength"].default_value = glow
        if flat:
            for slot in ("Base Color", "Emission Color"):
                bsdf.inputs[slot].default_value = (*linear(flat), 1)
            return bsdf.outputs[0]
        texture, tinted = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeVectorMath")
        texture.image, tinted.operation = image, "MULTIPLY"
        tinted.inputs[1].default_value = linear(tint)
        links.new(texture.outputs["Color"], tinted.inputs[0])
        for slot in ("Base Color", "Emission Color"):
            links.new(tinted.outputs[0], bsdf.inputs[slot])
        return bsdf.outputs[0]
    return shader(name, build)


def copy(obj, mat, shift, tilt=None, scale=(1, 1, 1), turn=0):
    new = bpy.data.objects.new(obj.name + mat.name, obj.data.copy())
    new.data.materials.clear()
    new.data.materials.append(mat)
    new.location, new.scale = shift, scale
    new.rotation_euler = tilt or (0, 0, math.radians(turn))
    bpy.context.scene.collection.objects.link(new)


def shoot(path, target, distance, direction):
    scene = bpy.context.scene
    scene.cycles.samples = RENDER_SAMPLES
    scene.render.resolution_x, scene.render.resolution_y = RENDER_SIZE
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (*linear((170, 190, 205)), 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle = 2.5, 0.1
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    for o in (sun, cam):
        scene.collection.objects.link(o)
    cam.location = Vector(target) + Vector(direction).normalized() * distance
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def bell(out):
    parts = importlib.import_module("school_bell").build()
    steel, light = parts["GymSteel"], parts["GymSteelLight"]
    unwrap(steel)
    image = save(bell_wear(steel), out / "bell_wear.png")
    light_mat = painted("Light", None, metallic=0.7, rough=0.4, flat=STEEL_LIGHT)
    tint = [min(255, c / PLAIN) for c in STEEL]
    looks = [painted("Flat", None, metallic=0.7, rough=0.4, flat=STEEL), painted("Worn", image, tint, metallic=0.5, rough=0.5)]
    # upright, then lying as on the island
    for side, look in zip((-1, 1), looks):
        for shift, tilt in (((side * 12.5 - 6, 0, 0), None), ((side * 12.5 + 6, 6, 5), (math.radians(-70), 0, 0))):
            for obj, mat in ((steel, look), (light, light_mat)):
                copy(obj, mat, shift, tilt)
    for obj in parts.values():
        bpy.data.objects.remove(obj)
    shoot(out / "bell_compare.png", (0, 0, 4), 74, (0, -1, 0.18))


def flame_fade():
    v, u = np.mgrid[0:FLAME_SIZE, 0:FLAME_SIZE] / (FLAME_SIZE - 1)
    bend = np.sin(u * 2 * np.pi * LICKS) + 0.5 * np.sin(u * 2 * np.pi * (2 * LICKS + 1) + 1)
    v = np.clip(v + LICK_REACH * bend * np.sin(np.pi * v), 0, 1)
    stops, colors = zip(*FADE)
    return np.dstack([np.interp(v, stops, [c[i] / 255 for c in colors]) for i in range(3)])


def flame(out):
    parts = importlib.import_module("flame").build()
    image = save(flame_fade(), out / "flame_fade.png")
    faded = painted("Faded", image, glow=0.35)
    layers = [painted(f"L{i}", None, glow=0.35, flat=c) for i, (c, *_) in enumerate(LAYERS)]
    spot = -28
    for obj in parts.values():
        co = np.array([v.co for v in obj.data.vertices])
        low, high = co.min(axis=0), co.max(axis=0)
        middle = (low + high) / 2
        obj.data.transform(Matrix.Translation((-middle[0], -middle[1], -low[2])))
        uv = obj.data.uv_layers.new(name="UV").data
        for loop in obj.data.loops:
            p = obj.data.vertices[loop.vertex_index].co
            uv[loop.index].uv = p.x / (high[0] - low[0]) + 0.5, p.z / (high[2] - low[2])
        for mat, (_, width, height, turn) in zip(layers, LAYERS):
            copy(obj, mat, (spot, 0, 0), None, (width, width, height), turn)
        copy(obj, faded, (spot + 30, 0, 0))
        spot += 9.5
    for obj in parts.values():
        bpy.data.objects.remove(obj)
    shoot(out / "flame_compare.png", (-3.5, 0, 4.5), 82, (0, -1, 0.12))


def main():
    what, out = sys.argv[sys.argv.index("--") + 1:]
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene.cycles.samples = BAKE_SAMPLES
    {"bell": bell, "flame": flame}[what](out)


main()
