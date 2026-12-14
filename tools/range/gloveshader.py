"""Reconstruct the in-game per-corner UVs and packed glove material in Blender."""
from pathlib import Path
import bpy


def material(folder):
    mat = bpy.data.materials.new("Kestrel | pilot gloves")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    shader = nodes.get("Principled BSDF")
    for i, (name, socket) in enumerate([("Color", "Base Color"), ("Metalness", "Metallic"),
                                        ("Roughness", "Roughness"), ("Normal", "Normal")]):
        tex = nodes.new("ShaderNodeTexImage")
        tex.location = (-780, 300 - i * 320)
        tex.image = bpy.data.images.load(str(Path(folder).resolve() / (name + ".png")))
        if name != "Color":
            tex.image.colorspace_settings.name = "Non-Color"
        tex.image.pack()
        output = tex.outputs["Color"]
        if name == "Normal":
            normal = nodes.new("ShaderNodeNormalMap")
            normal.location = (-430, -600)
            link(output, normal.inputs["Color"])
            output = normal.outputs["Normal"]
        link(output, shader.inputs[socket])
    return mat


def bind(mesh, data, mat):
    mesh.materials.append(mat)
    layer = mesh.uv_layers.new()
    assert len(mesh.loops) == len(data["uv"])
    layer.data.foreach_set("uv", [x for k in data["uv"] for x in (k // 4096 / 4095, 1 - k % 4096 / 4095)])
    for face in mesh.polygons:
        face.use_smooth = True
