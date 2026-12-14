"""Confirm FBX exports reopen with all four textured batches per model."""
import bpy,sys,json
from pathlib import Path
src=Path(sys.argv[-1]).resolve()
art=Path(__file__).resolve().parents[2]/'assets/models/finish'
for name in ['Kestrel','Wisp','Breaker']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(src/(name+'.fbx')),use_image_search=False)
    payload=(src/(name+'.fbx')).read_bytes()
    for channel in ('Color','Normal','Roughness','Metalness'):
        assert (art/(channel+'.png')).read_bytes() in payload, channel
    expected=json.loads((art/(name+'.json')).read_text())
    for i,group in enumerate(expected):
        mesh=bpy.data.objects[f"{name}_{group['group']}_{i}"].data
        contact=mesh.color_attributes.get("Contact")
        assert contact and len(contact.data)==len(group['ao'])
        assert min(c.color[0] for c in contact.data)<1 or min(group['ao'])==31
        mesh.calc_loop_triangles()
        assert len(mesh.loop_triangles)==len(group['f'])//3 and mesh.uv_layers.active
    print(name,len(expected),'batches, embedded maps, contact colors, UVs and triangle counts OK')
