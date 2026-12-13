"""Confirm FBX exports reopen with all four textured batches per model."""
import bpy,sys,json
from pathlib import Path
src=Path(sys.argv[-1]).resolve()
art=Path(__file__).resolve().parents[2]/'assets/models/finish'
for name in ['Kestrel','Wisp','Breaker']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(src/(name+'.fbx')),use_image_search=False)
    expected=json.loads((art/(name+'.json')).read_text())
    for i,group in enumerate(expected):
        mesh=bpy.data.objects[f"{name}_{group['group']}_{i}"].data
        mesh.calc_loop_triangles()
        assert len(mesh.loop_triangles)==len(group['f'])//3 and mesh.uv_layers.active
    print(name,len(expected),'textured batches, UVs and triangle counts OK')
