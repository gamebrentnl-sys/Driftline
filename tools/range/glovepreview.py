"""Blender background preview of vertex positions sampled by gloveframes.luau."""
import bpy, json, sys
from mathutils import Vector
from pathlib import Path
src, target = sys.argv[sys.argv.index('--')+1:]
out = Path(target).resolve()
data = json.loads(Path(src).read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=4
scene.cycles.use_denoising=True
scene.render.resolution_x=960
scene.render.resolution_y=720
scene.render.resolution_percentage=100
scene.render.fps=20
scene.frame_start=1
scene.frame_end=len(data['frames'])
scene.world=bpy.data.worlds.new('Ink')
scene.world.color=(.019,.028,.046)
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
def convert(p):
    return (p[0],-p[2]-1.34,p[1]+.235)
mesh=bpy.data.meshes.new('Yard glove')
faces=data['faces']
mesh.from_pydata([convert(v) for v in data['frames'][0]],[],[tuple(k-1 for k in faces[i:i+3]) for i in range(0,len(faces),3)])
mesh.update()
obj=bpy.data.objects.new('Practice glove | sampled motion',mesh)
scene.collection.objects.link(obj)
palette = ['6e6a62','423f3c','928b7b','353a42','434a51','9d927e']
colors=mesh.color_attributes.new(name='GlovePanels',type='FLOAT_COLOR',domain='POINT')
for v,row in zip(colors.data,data['vertices']):
    v.color=tuple((c/255)**2.2 for c in bytes.fromhex(palette[row[3]-1]))+(1,)
m=bpy.data.materials.new('Panel fabric')
m.use_nodes=True
bs=m.node_tree.nodes.get('Principled BSDF')
attribute=m.node_tree.nodes.new('ShaderNodeVertexColor')
attribute.layer_name='GlovePanels'
m.node_tree.links.new(attribute.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=.64
mesh.materials.append(m)
for poly in mesh.polygons:
    poly.use_smooth=True
obj.shape_key_add(name='Rest')
for i,frame in enumerate(data['frames'][1:],2):
    key=obj.shape_key_add(name=f'Frame {i:02}')
    for p,v in zip(key.data,frame): p.co=convert(v)
    for k,value in [(i-1,0),(i,1),(i+1,0)]:
        key.value=value
        key.keyframe_insert(data_path='value',frame=k)
def point(o,xyz):
    o.location=xyz
    o.rotation_euler=(Vector((0,0,0))-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
point(cam,(1.2,-.68,.74))
cam.data.type='ORTHO'
cam.data.ortho_scale=.88
scene.camera=cam
for pos,power,tint,radius in [((.6,.4,1.1),24,(1,.89,.76),.8),((-.85,.3,.2),22,(.45,.75,1),.6),((.3,-1,.1),12,(.77,.86,1),.75)]:
    bpy.ops.object.light_add(type='AREA')
    o=bpy.context.object
    point(o,pos)
    o.data.energy=power
    o.data.color=tint
    o.data.shape='DISK'
    o.data.size=radius
scene.render.filepath='//glove-'
scene.frame_set(9)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'GloveMotion.blend'))
for f in [1,9]:
    scene.frame_set(f)
    scene.render.filepath=str(out/f'glove-{f}.png')
    bpy.ops.render.render(write_still=True)

scene.render.image_settings.media_type="VIDEO"
scene.render.image_settings.file_format="FFMPEG"
scene.render.ffmpeg.format="MPEG4"
scene.render.ffmpeg.codec="H264"
scene.render.ffmpeg.constant_rate_factor="HIGH"
scene.render.filepath=str(out/'GloveMotion.mp4')
bpy.ops.render.render(animation=True)
