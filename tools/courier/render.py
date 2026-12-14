"""Neutral studio study of the exact five decoded lobby surfaces."""
import bpy,sys,json
from mathutils import Vector,Matrix
from pathlib import Path
src,out=sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.render.engine='CYCLES'
s.cycles.samples=6
s.cycles.use_denoising=True
s.world=bpy.data.worlds.new('Dusk')
s.world.color=(.115,.15,.23)
s.view_settings.view_transform='AgX'
s.view_settings.look='AgX - Medium High Contrast'
mat=bpy.data.materials.new('Courier')
mat.use_nodes=True
nodes=mat.node_tree.nodes
t=nodes.new('ShaderNodeVertexColor')
t.layer_name='Pigment'
bs=nodes.get('Principled BSDF')
mat.node_tree.links.new(t.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=.57
frames=json.loads(Path(src+'.pose').read_text())
for name,g in json.loads(Path(src).read_text()).items():
    m=bpy.data.meshes.new(name)
    f=g['f']
    x,y,z,*r=frames[name]
    rot=Matrix((r[:3],r[3:6],r[6:]))
    points=[rot@Vector(p)+Vector((x,y,z)) for p in g['v']]
    m.from_pydata([(x,-z,y) for x,y,z in points],[],[(a-1,b-1,c-1) for a,b,c in zip(f[::3],f[1::3],f[2::3])])
    for p in m.polygons:p.use_smooth=True
    attr=m.color_attributes.new(name='Pigment',type='FLOAT_COLOR',domain='POINT')
    for p,c in zip(attr.data,g['c']):p.color_srgb=tuple(x/255 for x in bytes.fromhex(c))+(1,)
    m.materials.append(mat)
    o=bpy.data.objects.new(name,m)
    s.collection.objects.link(o)
def aim(o,h):
    o.rotation_euler=(Vector((0,0,h))-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,tint,size in [((-3,-4,7),460,(1,.82,.67),4),((3,-3,4),235,(.59,.78,1),3),((2,2,6),645,(.49,.94,1),2)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    o=bpy.context.object
    aim(o,3.8)
    o.data.energy=power
    o.data.color=tint
    o.data.size=size
bpy.ops.object.camera_add()
cam=bpy.context.object
cam.data.type='ORTHO'
s.camera=cam
s.render.resolution_percentage=100
for name,x,h,scale,w,height in [('Kestrel',1,2.93,6.32,720,1080),('Portrait',-3,4.84,2.3,800,800)]:
    cam.location=(x,-12,h+.44)
    aim(cam,h)
    cam.data.ortho_scale=scale
    s.render.resolution_x=w
    s.render.resolution_y=height
    s.render.filepath=str(Path(out).resolve()/(name+'.png'))
    bpy.ops.render.render(write_still=True)
