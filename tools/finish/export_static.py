"""Export the finished Kestrel surface as Studio-importable, animated mesh groups.

Run with Blender on the scene produced by tools/finish/build.py:
    blender -b Driftline-Finishes.blend --python tools/finish/export_static.py -- KestrelSolar.fbx
The marker-bearing Hero Kestrel model stays in Studio; add these four meshes to it.
"""

from pathlib import Path
import bpy
import sys

output = Path(sys.argv[-1]).resolve()
groups = []
for obj in bpy.data.objects:
    if obj.type != "MESH" or not obj.name.startswith("Kestrel_"):
        continue
    name = obj.name.split("_")
    if len(name) != 3 or name[1] not in {"Gun", "Mag"} or not name[2].isdigit():
        continue
    obj.name = f"{name[1]}_Finish_{name[2]}"
    obj.location.z = 0
    groups.append(obj)

assert len(groups) == 4, f"Expected four Kestrel finish meshes, found {len(groups)}"

material = groups[0].data.materials[0]
nodes = material.node_tree.nodes
links = material.node_tree.links
albedo = next(node for node in nodes if node.type == "TEX_IMAGE" and node.image.name == "Color.png")
links.new(albedo.outputs["Color"], nodes.get("Principled BSDF").inputs["Base Color"])

bpy.ops.object.select_all(action="DESELECT")
for obj in groups:
    obj.select_set(True)
bpy.context.view_layer.objects.active = groups[0]
output.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.fbx(
    filepath=str(output),
    use_selection=True,
    object_types={"MESH"},
    axis_forward="-Z",
    axis_up="Y",
    path_mode="COPY",
    embed_textures=True,
    mesh_smooth_type="OFF",
    use_tspace=True,
    apply_unit_scale=True,
    apply_scale_options="FBX_SCALE_ALL",
    add_leaf_bones=False,
    bake_anim=False,
    use_triangles=True,
)
print(f"Exported {len(groups)} Kestrel Solar meshes to {output}")
