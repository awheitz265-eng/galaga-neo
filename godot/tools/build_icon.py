"""Rendert das App-Icon mit Blender (Cycles): das Spielerschiff aus models/player.glb.

Aufruf: python3 tools/build_icon.py   (nach build_models.py)
Ausgabe: icon.png (512), icons/icon_192.png, icons/adaptive_fg_432.png, icons/adaptive_bg_432.png
"""
import math
import os

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


def lin(hexs):
    n = int(hexs, 16)
    f = lambda v: (v / 255 / 12.92) if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4
    return (f(n >> 16 & 255), f(n >> 8 & 255), f(n & 255), 1.0)


def render(path, size, transparent, ship_scale):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "player.glb"))
    ship = [o for o in scene.objects if o.type == "MESH"][0]
    ship.rotation_mode = "XYZ"
    ship.rotation_euler = (math.radians(18), math.radians(-24), math.radians(32))
    ship.scale = (ship_scale,) * 3
    for m in ship.data.materials:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf and m.name.startswith("glow"):
            bsdf.inputs["Emission Strength"].default_value = 9.0

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 96
    scene.cycles.use_denoising = False
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = transparent
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = path

    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes["Background"]
    # Kamerastrahlen sehen den dunkelblauen Verlauf, Spiegelungen einen helleren Himmel
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Window"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = lin("0d0730")
    ramp.color_ramp.elements[1].color = lin("3a1d8c")
    nt.links.new(sep.outputs[1], ramp.inputs[0])
    lp = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    sky = nt.nodes.new("ShaderNodeBackground")
    sky.inputs[0].default_value = lin("9db4ff")
    sky.inputs[1].default_value = 0.9
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(sky.outputs[0], mix.inputs[1])
    nt.links.new(bg.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes["World Output"].inputs[0])
    scene.world = world

    for name, rot, col, energy in (("key", (50, 0, 35), (1.0, 0.95, 0.88), 4.0), ("rim", (-60, 0, 200), lin("ff4fd8")[:3], 3.0)):
        light = bpy.data.lights.new(name, "SUN")
        light.energy = energy
        light.color = col
        ob = bpy.data.objects.new(name, light)
        ob.rotation_euler = tuple(math.radians(a) for a in rot)
        scene.collection.objects.link(ob)

    cam = bpy.data.cameras.new("cam")
    cam.lens = 85
    ob = bpy.data.objects.new("cam", cam)
    ob.location = (0.0, -0.9, 9.0)
    scene.collection.objects.link(ob)
    scene.camera = ob
    direction = Vector((0, 0, 0)) - ob.location
    ob.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.ops.render.render(write_still=True)
    print("Icon:", os.path.basename(path))


def main():
    from PIL import Image  # nur zum Verkleinern und für die einfarbige Ebene
    os.makedirs(os.path.join(ROOT, "icons"), exist_ok=True)
    big = os.path.join(ROOT, "icon.png")
    render(big, 512, False, 1.5)
    Image.open(big).resize((192, 192), Image.LANCZOS).save(os.path.join(ROOT, "icons", "icon_192.png"))
    # Adaptive Icons: Motiv muss in den mittleren zwei Dritteln liegen
    render(os.path.join(ROOT, "icons", "adaptive_fg_432.png"), 432, True, 1.05)
    Image.new("RGB", (432, 432), (0x24, 0x12, 0x66)).save(os.path.join(ROOT, "icons", "adaptive_bg_432.png"))


main()
