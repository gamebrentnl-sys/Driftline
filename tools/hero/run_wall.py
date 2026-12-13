"""run_wall.py - full WallHero pass on the art PC through Blender MCP.
Each MCP call runs in a fresh namespace, so tools/hero/send.py prepends
wall_hero + preview_scene + bake_hero + export_hero and the driver picks a
stage: STAGE = "bake" (model, preview scene, GPU bakes, export materials)
or STAGE = "export" (FBX + quality-gate renders and UV layouts)."""

OUT_DIR = r"C:\Users\Zeldr\Driftline\art_source\hero"
SHOTS = {
    "01_corridor": ((-3.0, -9.0, 5.6), (14, -1.0, 6.2), 24),
    "02_front": ((0.5, -24, 7.0), (0.5, 0, 7.0), 50),
    "03_closeup_vent_pipes": ((4.6, -4.2, 8.6), (1.6, -0.5, 8.4), 35),
    "04_closeup_base": ((-1.0, -4.5, 1.6), (-2.5, -0.6, 1.2), 30),
}
MATS = ("Paint_White", "Paint_Dark", "Paint_Accent", "Metal", "Rubber", "Glow")


def _purge_previous():
    """Drop images/materials of an earlier pass so new ones keep clean names."""
    for img in list(bpy.data.images):
        if "_Hero_" in img.name:
            bpy.data.images.remove(img)
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)


def run(stage):
    if stage == "bake":
        _purge_previous()
        build()
        joined = finish()
        setup(COLL, joined)
        for mat, res in bake(joined, samples=64).items():
            export_material(*res)
        print({k: sum(len(p.vertices) - 2 for p in o.data.polygons) for k, o in joined.items()})
    else:
        joined = {k: bpy.data.objects[f"{k}_Hero"] for k in MATS if f"{k}_Hero" in bpy.data.objects}
        path, tris = export_fbx("WallHero", joined, OUT_DIR)
        print(path, tris, sum(tris.values()))
        print(gate(joined, OUT_DIR, SHOTS))
