"""Build the fully dressed neutral review model from the CC0 input packs.
Run in Blender with -- <input directory> <output directory>.
"""
from pathlib import Path
import bpy,bmesh,sys,math,zipfile,shutil
from mathutils import Vector
from mathutils.kdtree import KDTree
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'tools/blender'))
import human_base as hb
import human_base_math as hm
src,out=map(lambda s:Path(s).resolve(),sys.argv[-2:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
for name in ['3dobjs/base.obj','targets/macrodetails/macro.json','rigs/standard/rig.game_engine.json','rigs/standard/weights.game_engine.json']+['targets/macrodetails/'+p.name for p in src.glob('*.target.gz')]:
    target=src/name
    target.parent.mkdir(exist_ok=True,parents=True)
    shutil.copyfile(src/target.name,target)
packs=[zipfile.ZipFile(src/(name+'.zip')) for name in ['system','gloves01','shoes01']]
def unpack(key):
    for pack in packs:
        if key in pack.namelist():
            dest=src/'used'/key
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(pack.read(key))
            return dest
    raise KeyError(key)
def paint(name,path=None,rough=.6,normal=None,tint=None,alpha=False,metal=0):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    nodes=m.node_tree.nodes
    link=m.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value=rough
    bs.inputs['Metallic'].default_value=metal
    if path:
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(unpack(path)),check_existing=True)
        tex.location=(-650,240)
        color=tex.outputs['Color']
        if tint:
            mix=nodes.new('ShaderNodeMixRGB')
            mix.location=(-340,240)
            mix.blend_type='MULTIPLY'
            mix.inputs[0].default_value=1
            mix.inputs[2].default_value=(*tint,1)
            link(color,mix.inputs[1])
            color=mix.outputs[0]
        link(color,bs.inputs['Base Color'])
        if alpha:link(tex.outputs['Alpha'],bs.inputs['Alpha'])
    elif tint:bs.inputs['Base Color'].default_value=(*tint,1)
    if normal:
        n=nodes.new('ShaderNodeTexImage')
        n.location=(-650,-280)
        n.image=bpy.data.images.load(str(unpack(normal)),check_existing=True)
        n.image.colorspace_settings.name='Non-Color'
        bump=nodes.new('ShaderNodeNormalMap')
        bump.location=(-330,-260)
        bump.inputs['Strength'].default_value=.55
        link(n.outputs[0],bump.inputs['Color'])
        link(bump.outputs[0],bs.inputs['Normal'])
    return m
h=hb.load_base(dict(gender=0,age=.5,weight=.5,muscle=.62,race=dict(african=.15,caucasian=.85,asian=0)),data_dir=str(src))
print('Shape',h.data['stack'],h.data['missing_targets'],flush=True)
assert not h.data['missing_targets']
body=h.mesh
body.data.materials.append(paint('Skin','skins/young_caucasian_female/young_lightskinned_female_diffuse.png',.52))
verts=list(map(Vector,h.data['verts_obj']))
tree=KDTree(len(body.data.vertices))
for v in body.data.vertices:tree.insert(verts[v.index],v.index)
tree.balance()
pieces=[]
remove=set()
def garment(folder,mat,head=False):
    files=[f for p in packs for f in p.namelist() if f.startswith(folder+'/')]
    path=unpack(next(f for f in files if f.endswith('.obj')))
    lines=unpack(next(f for f in files if f.endswith('.mhclo'))).read_text(encoding='utf8',errors='ignore').splitlines()
    scale=Vector((1,1,1))
    refs=[]
    mode=''
    for line in lines:
        t=line.split()
        if not t or t[0].startswith('#'):continue
        if t[0] in ('x_scale','y_scale','z_scale'):
            i='xyz'.index(t[0][0])
            scale[i]=abs(verts[int(t[1])][i]-verts[int(t[2])][i])/float(t[3])
        if not t[0].isdigit():
            if t[0] in ('verts','delete_verts','weights'):mode=t[0]
            continue
        if mode=='verts':
            if len(t)==1:refs.append(([(int(t[0]),1)],Vector()))
            else:refs.append(([(int(t[j]),float(t[j+3])) for j in range(3)],Vector([float(a) for a in t[6:9]])*scale))
        if mode=='delete_verts' and not head:
            remove.update(int(tk) for tk in t if tk.isdigit())
            import re
            for a,b in re.findall(r'(\d+)\s*-\s*(\d+)',line):remove.update(range(int(a),int(b)+1))
    vs=[];weights=[]
    for links,offset in refs:
        p=sum((verts[i]*w for i,w in links),offset)
        vs.append(hm.design_to_blender(hm.obj_to_design(p,h.studs_per_metre)))
        blend={}
        for i,k in links:
            if k<=0:continue
            if i>=13380:i=tree.find(verts[i])[1]
            for bone,w in h.data['weights'][i].items():blend[bone]=blend.get(bone,0)+w*k
        weights.append({'head':1} if head else {b:w/sum(blend.values()) for b,w in blend.items()})
    uv=[];faces=[];loops=[]
    for line in path.read_text(errors='ignore').splitlines():
        t=line.split()
        if not t:continue
        if t[0]=='vt':uv.append(tuple(map(float,t[1:3])))
        if t[0]=='f':
            inds=[e.split('/') for e in t[1:]]
            faces.append([int(e[0])-1 for e in inds])
            loops.extend([uv[int(e[1])-1] for e in inds])
    print(folder,len(vs),len(faces),max(max(f) for f in faces),flush=True)
    assert faces and max(max(f) for f in faces)<len(vs) and min(min(f) for f in faces)>=0
    m=bpy.data.meshes.new(mat.name)
    m.from_pydata(vs,[],faces)
    layer=m.uv_layers.new(name='UVMap')
    for l,coord in zip(layer.data,loops):l.uv=coord
    for p in m.polygons:p.use_smooth=True
    m.materials.append(mat)
    obj=bpy.data.objects.new(mat.name,m)
    bpy.context.scene.collection.objects.link(obj)
    for i,ws in enumerate(weights):
        for bone,w in ws.items():
            (obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)).add([i],w,'REPLACE')
    pieces.append(obj)
suit='clothes/male_casualsuit05/male_casualsuit05'
garment('clothes/male_casualsuit05',paint('Flight',suit+'_diffuse.png',.74,suit+'_normal.png',(.47,.69,.97)))
garment('clothes/toigo_gloves_short',paint('Glove','clothes/toigo_gloves_short/Gloves03UV.png',.64))
garment('clothes/toigo_ankle_boots_male',paint('Boot','clothes/toigo_ankle_boots_male/BootsAnkleM.png',.62,'clothes/toigo_ankle_boots_male/BootsAnkle-norm.png',(.35,.47,.55)))
garment('eyes/low-poly',paint('Eyes','eyes/materials/brown_eye.png',.23),True)
garment('eyebrows/eyebrow005',paint('Brows','eyebrows/eyebrow005/eyebrow005.png',.73,alpha=True),True)
garment('eyelashes/eyelashes01',paint('Lashes','eyelashes/eyelashes01/eyelashes01.png',.75,alpha=True),True)
garment('hair/ponytail01',paint('Hair','hair/ponytail01/ponytail01_diffuse.png',.52,tint=(.72,.31,.16),alpha=True),True)
bm=bmesh.new()
bm.from_mesh(body.data)
kill=[v for v in bm.verts if v.index in remove or v.co.z<1.38]
bmesh.ops.delete(bm,geom=kill,context='VERTS')
bm.to_mesh(body.data)
bm.free()
hb._activate(body)
for o in pieces:o.select_set(True)
bpy.ops.object.join()
hb.repose(h,'r15_rest')
hb.rebind_to_r15(h)
print('fitted',hb.triangle_count(body),body.dimensions[:],flush=True)
hb._activate(body,'EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.separate(type='MATERIAL')
bpy.ops.object.mode_set(mode='OBJECT')
for o in list(bpy.context.scene.objects):
    if o.type!='MESH':continue
    for i in reversed(range(len(o.data.materials))):
        if not any(f.material_index==i for f in o.data.polygons):o.data.materials.pop(index=i)
    o.name='Body_'+o.data.materials[0].name
    print(o.name,hb.triangle_count(o),[round(min(v.co[i] for v in o.data.vertices),3) for i in range(3)],[round(max(v.co[i] for v in o.data.vertices),3) for i in range(3)],flush=True)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Fit.blend'),compress=True)
