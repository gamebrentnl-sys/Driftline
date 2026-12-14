"""Verify the R15 exchange file before handing it to the Studio importer."""
from pathlib import Path
import bpy,sys
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'tools/blender'))
import human_base as hb
out=root/'assets/models/review'
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
pieces=[o for o in bpy.context.scene.objects if o.type=='MESH']
path=str(out/'KestrelStudy.fbx')
print(hb.export_skinned_fbx(path,pieces,rig,report_path=str(out/'weights.txt')))
for o in pieces:
    report=hb.weight_report(o)
    assert hb.triangle_count(o)<20000 and report['unweighted']==0 and report['max_influences']<=4 and report['worst_sum_error']<.002,o.name
    assert o.data.uv_layers.active,o.name
problems=hb.check_fbx_roundtrip(path,rig.data.bones.keys())
assert not problems,problems
print('R15 roundtrip OK')
