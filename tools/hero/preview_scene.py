"""preview_scene.py - neutral review scene for hero assets on the art PC
(Blender MCP): preview materials by material slot name, grey floor, one
area key + one fill, three tiled copies for the repetition check, GPU
Cycles. Called after wall_hero.build()/finish()."""

import bpy
from mathutils import Vector


def pm(name, col, rough, metal=0.0, emit=None):
    m = bpy.data.materials.get("Prev_" + name) or bpy.data.materials.new("Prev_" + name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 4.0
    return m


PREVIEW = {
    "Paint_White": ("PW", (0.43, 0.435, 0.42), 0.5),
    "Paint_Dark": ("PD", (0.045, 0.05, 0.058), 0.45),
    "Paint_Accent": ("PA", (0.6, 0.16, 0.03), 0.5),
    "Metal": ("M", (0.5, 0.5, 0.52), 0.35, 1.0),
    "Rubber": ("R", (0.02, 0.02, 0.02), 0.9),
    "Glow": ("G", (0.8, 0.85, 0.9), 0.5, 0.0, (0.75, 0.85, 1.0)),
}


def setup(coll, joined, tiles=3, pitch=8.0):
    for k, o in joined.items():
        o.data.materials.clear()
        o.data.materials.append(pm(*PREVIEW[k]))
    c = bpy.data.collections[coll]
    for i in range(1, tiles):
        for k, o in joined.items():
            d = o.copy()
            d.name = f"{o.name}_tile{i}"
            d.location.x += pitch * i
            c.objects.link(d)
    if "Cube" in bpy.data.objects:
        bpy.data.objects["Cube"].hide_render = True
        bpy.data.objects["Cube"].hide_viewport = True
    bpy.ops.mesh.primitive_plane_add(size=80, location=(8, -10, 0))
    fl = bpy.context.object
    fl.name = "HeroFloor"
    fl.data.materials.append(pm("F", (0.12, 0.12, 0.12), 0.8))
    for cc in fl.users_collection:
        cc.objects.unlink(fl)
    c.objects.link(fl)

    def area(name, energy, size, loc, aim):
        light = bpy.data.lights.new(name, "AREA")
        light.energy = energy
        light.size = size
        ob = bpy.data.objects.new(name, light)
        ob.location = loc
        ob.rotation_euler = (Vector(aim) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        c.objects.link(ob)

    area("HeroKey", 2500, 3, (-2, -9, 12), (6, 0, 6))
    area("HeroFill", 500, 10, (18, -14, 4), (6, 0, 6))
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.02, 0.02, 0.022, 1)
    sc.view_settings.view_transform = "AgX"
    cam = bpy.data.cameras.new("HeroCam")
    cam.lens = 24
    co = bpy.data.objects.new("HeroCam", cam)
    co.location = (-3.0, -9.0, 5.6)  # corridor eye: 4 studs off the wall line, looking along it
    co.rotation_euler = (Vector((14, -1.0, 6.2)) - co.location).to_track_quat("-Z", "Y").to_euler()
    c.objects.link(co)
    sc.camera = co
