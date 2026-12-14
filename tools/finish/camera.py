"""Camera crop study from Lune client snapshots and the packaged Blender scene."""
from mathutils import Vector,Matrix
from pathlib import Path
import bpy,sys,json,math
root=Path(__file__).resolve().parents[2]
src,out,name,frame=sys.argv[-4:]
sample=json.loads((Path(src)/(name+frame+'.json')).read_text())
scene=bpy.context.scene
scale=sample['scale']
def matrix(vals):
    x,y,z,*r=vals
    return Matrix(((*r[:3],x),(*r[3:6],y),(*r[6:],z),(0,0,0,1)))
to_bl=Matrix.Rotation(math.pi/2,4,'X')
to_game=to_bl.inverted()
offset={'Kestrel':1.45,'Breaker':-1.45,'Wisp':0}[name]
def paint(hexcode):
    m=bpy.data.materials.new(hexcode)
    m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=tuple((c/255)**2.2 for c in bytes.fromhex(hexcode))+(1,)
    shader.inputs['Roughness'].default_value=.58
    return m
for o in list(scene.objects):
    if o.type=='MESH':
        if abs(o.location.z-offset)>.65:
            o.hide_render=True
        else:
            original=o.matrix_world.copy()
            original.translation.z-=offset
            o.matrix_world=to_bl@matrix(sample['root'])@Matrix.Scale(scale,4)@to_game@original
sys.path.insert(0,str(root/'tools/range'))
import gloveshader
textured='Yard_SleeveLeft' in sample
if textured:
    material=gloveshader.material(out)
else:
    palette=[paint(c) for c in ('6e6a62','423f3c','928b7b','353a42','434a51','9d927e')]
for side in (('Left','Right','SleeveLeft','SleeveRight') if textured else ('Left','Right')):
    chunks=sorted((root/'src/client/Gunplay/YardArt').glob(side+'*.luau'))
    data=json.loads(''.join(f.read_text().split('[=[')[1].split(']=]')[0] for f in chunks))
    faces=data['f']
    mesh=bpy.data.meshes.new(side)
    mesh.from_pydata([(x,-z,y) for x,y,z in sample['Yard_'+side]],[],[tuple(k-1 for k in faces[i:i+3]) for i in range(0,len(faces),3)])
    mesh.update()
    o=bpy.data.objects.new(side,mesh)
    scene.collection.objects.link(o)
    if textured:
        gloveshader.bind(mesh,data,material)
        continue
    for m in palette:mesh.materials.append(m)
    for face in mesh.polygons:
        face.use_smooth=True
        face.material_index=data['v'][face.vertices[0]][3]-1
if not textured:
    bpy.ops.import_scene.fbx(filepath=str(root/'assets/models/KestrelArms.fbx'))
    for o in bpy.context.selected_objects:
        key=o.name.split('.')[0]
        if key not in sample['parts'] or key.endswith(('Hand_Armor','Hand_Glove')):
            o.hide_render=True
            continue
        posed=matrix(sample['parts'][key])
        rest=matrix(sample['parts'][key+'_bind'])
        center=sum((Vector(p) for p in o.bound_box),Vector())/8
        transform=to_bl@posed@rest.to_3x3().inverted().to_4x4()@Matrix.Scale(scale,4)@to_game
        o.matrix_world=transform@Matrix.Translation(-(o.matrix_world@center))@o.matrix_world
        o.data.materials.clear()
        o.data.materials.append(paint({'Armor':'939998','Energy':'68cfdc','Accent':'e98934','Sleeve':'475769'}.get(key.split('_')[-1],'343737')))
cam=scene.camera
cam.location=(0,0,0)
cam.rotation_euler=(math.pi/2,0,0)
cam.data.type='PERSP'
cam.data.sensor_fit='VERTICAL'
cam.data.lens=cam.data.sensor_height/(2*math.tan(math.radians(40)))
cam.data.clip_start=.03
scene.world.color=(.095,.13,.16)
scene.render.resolution_x=2560
scene.render.resolution_y=1440
scene.render.use_border=True
scene.render.use_crop_to_border=True
scene.render.border_min_x=.44
scene.render.border_max_x=1
scene.render.border_min_y=0
scene.render.border_max_y=.60
scene.render.filepath=str(Path(out).resolve()/(name+frame+'.png'))
bpy.ops.render.render(write_still=True)
