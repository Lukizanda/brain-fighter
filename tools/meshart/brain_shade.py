"""Blender side of brain_looks.py: bakes the lobes' shading and renders looks.

The bake is grey and holds only light and dark: bright crests, dark creases.
Roblox multiplies it by a colour (SpecialMesh.VertexColor), so one upload
serves every phase, status and colour variation.

    brain_shade.py bake <png>
    brain_shade.py render <png> <raw dir> <view> <name=flat|shaded:r,g,b> ...
"""
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "props")]

import brain_lobes  # noqa: E402
import brain_scene as studio  # noqa: E402

TEXTURE_SIZE = 1024
BAKE_SAMPLES = 16
MARGIN_PX = 6
UNUSED_GREY = 0.2  # not black, which would creep in when the texture is seen small
# Two reaches of ambient occlusion: the tight crease, and the valley round it.
CREASE_REACH, VALLEY_REACH = 0.5, 2.6
CREASE_SHARE = 0.45
DARKEST = 0.1        # of the colour, at the bottom of a crease
CONTRAST = 2.2       # above 1 keeps the dark nearer the crease


def link(nodes, *pairs):
    for a, b in pairs:
        nodes.id_data.links.new(a, b)


def bake_material(image):
    mat = bpy.data.materials.new("Bake")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()

    def occlusion(reach):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.inputs["Distance"].default_value, node.samples = reach, 16
        return node.outputs["AO"]

    def math_node(kind, *values):
        node = nodes.new("ShaderNodeMath")
        node.operation = kind
        for socket, value in zip(node.inputs, values):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                link(nodes, (value, socket))
        return node.outputs[0]

    crease = math_node("MULTIPLY", occlusion(CREASE_REACH), CREASE_SHARE)
    light = math_node("ADD", crease, math_node("MULTIPLY", occlusion(VALLEY_REACH), 1 - CREASE_SHARE))
    light = math_node("POWER", light, CONTRAST)
    light = math_node("ADD", math_node("MULTIPLY", light, 1 - DARKEST), DARKEST)
    glow, out, target = (nodes.new(k) for k in ("ShaderNodeEmission", "ShaderNodeOutputMaterial", "ShaderNodeTexImage"))
    link(nodes, (light, glow.inputs["Color"]), (glow.outputs[0], out.inputs[0]))
    target.image = image
    nodes.active = target
    return mat


def bake(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = BAKE_SAMPLES
    image = bpy.data.images.new("Shade", TEXTURE_SIZE, TEXTURE_SIZE)
    image.generated_color = (UNUSED_GREY, UNUSED_GREY, UNUSED_GREY, 1)
    mat = bake_material(image)
    for name, obj in brain_lobes.build().items():
        if name.startswith("Left"):  # alone, or the gap between the lobes bakes dark
            bpy.data.objects.remove(obj)
            continue
        obj.data.materials.append(mat)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="EMIT", margin=MARGIN_PX, use_clear=False)
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()


def shaded(name, rgb, image):
    mat = studio.plastic(name, rgb)
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    texture, tint = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeVectorMath")
    texture.image, tint.operation = image, "MULTIPLY"
    tint.inputs[1].default_value = studio.linear(rgb)[:3]
    link(nodes, (texture.outputs["Color"], tint.inputs[0]),
         (tint.outputs[0], bsdf.inputs["Base Color"]), (tint.outputs[0], bsdf.inputs["Emission Color"]))
    return mat


def render(texture, raw, view, looks):
    studio.set_up()
    image = bpy.data.images.load(str(texture))
    for look in looks:
        name, recipe = look.split("=")
        kind, rgb = recipe.split(":")
        brain_lobes.GROUP_RGB.update(brain_lobes.group_rgb(tuple(map(int, rgb.split(",")))))
        scene = studio.Scene()
        _, opened, scale, cap = studio.SHOTS[view]
        studio.aim(studio.SHOTS[view][0])
        studio.add_new_lobes(scene, opened, scale)
        lobes = len(scene.objects)
        studio.add_stand_ins(scene, opened, scale, cap)
        if kind == "shaded":
            painted = {r: shaded(r + "Shaded", brain_lobes.GROUP_RGB[r], image) for r in brain_lobes.GROUPS}
            for i, (obj, role) in enumerate(scene.objects[:lobes]):
                scene.materials[role + "Shaded"], scene.masks[role + "Shaded"] = painted[role], scene.masks[role]
                scene.objects[i] = obj, role + "Shaded"
        studio.shoot(scene, raw, f"{view}.{name}")
        scene.clear()


def main():
    mode, texture, *rest = sys.argv[sys.argv.index("--") + 1:]
    if mode == "bake":
        bake(Path(texture))
    else:
        render(Path(texture), Path(rest[0]), rest[1], rest[2:])


main()
