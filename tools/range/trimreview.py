"""Neutral geometry review of the project FBXs with YardArt overlays. No Studio UI."""
import bpy, json, sys
from pathlib import Path
from mathutils import Vector
base=Path(__file__).resolve().parents[2]
out=Path(sys.argv[-1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1440
scene.render.resolution_y=1080
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Slate')
scene.world.color=(.021,.031,.047)
scene.view_settings.look='AgX - Medium High Contrast'
def paint(hexcode,metal=.35):
    m=bpy.data.materials.new(hexcode)
    m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=tuple((c/255)**2.2 for c in bytes.fromhex(hexcode))+(1,)
    shader.inputs['Metallic'].default_value=metal
    shader.inputs['Roughness'].default_value=.39
    return m
dark=paint('363e47')
edge=paint('838486')
glass=paint('101924',.1)
for name,z,color,accent in [('Kestrel',1.33,'344458','f39735'),('Wisp',0,'35575e','65d4be'),('Breaker',-1.33,'684c40','e35f3c')]:
    bpy.ops.import_scene.fbx(filepath=str(base/'assets/models'/f'{name}.fbx'))
    objs=list(bpy.context.selected_objects)
    palette=[paint(c) for c in ('262a31','666e73','aeac9c',accent,'c1bfb4')]
    body=paint(color)
    for o in objs:
        if o.type!='MESH': continue
        category=o.name.split('.')[0]
        if category=='Marker_Counter':
            center=sum((o.matrix_world@v.co for v in o.data.vertices),Vector())/len(o.data.vertices)
        if category.startswith(('Marker','LeftArm','RightArm')) or category in ['Pump_Glove','Pump_Armor','Pump_Sleeve']:
            o.hide_render=True
            o.hide_viewport=True
            continue
        o.location.z+=z
        o.data.materials.clear()
        look=category.split('_')[-1]
        o.data.materials.append({'Body':body,'Accent':palette[3],'Metal':edge,'Glow':palette[3],'Shell':palette[3]}.get(look,dark))
    center.z+=z
    source=(base/'src/client/Gunplay/YardArt'/f'{name}1.luau').read_text()
    d=json.loads(source.split('[=[')[1].split(']=]')[0])
    mesh=bpy.data.meshes.new(name+' • relief')
    mesh.from_pydata([center+Vector((x,-w,y)) for x,y,w,c in d['v']],[],[tuple(v-1 for v in d['f'][i:i+3]) for i in range(0,len(d['f']),3)])
    mesh.update()
    relief=bpy.data.objects.new(mesh.name,mesh)
    scene.collection.objects.link(relief)
    for m in palette:mesh.materials.append(m)
    for f in mesh.polygons:f.material_index=d['v'][f.vertices[0]][3]-1
    bpy.ops.mesh.primitive_cube_add(size=1,location=center)
    bpy.context.object.dimensions=(.01,.16,.07)
    bpy.context.object.data.materials.append(glass)
def point(o,xyz):
    o.location=xyz
    o.rotation_euler=(Vector((0,.48,-.10))-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
point(cam,(-9,-2.5,1.3))
cam.data.type='ORTHO'
cam.data.ortho_scale=5.75
scene.camera=cam
for pos,power,tint,radius in [((-3,2,4),460,(1,.89,.76),3),((2,.3,2),480,(.45,.75,1),2),((-2,-3,.1),180,(.77,.86,1),2)]:
    bpy.ops.object.light_add(type='AREA')
    o=bpy.context.object
    point(o,pos)
    o.data.energy=power
    o.data.color=tint
    o.data.shape='DISK'
    o.data.size=radius
scene.render.filepath=str(out/'YardModels.png')
bpy.ops.wm.save_as_mainfile(filepath=str(out/'YardModels.blend'))
bpy.ops.render.render(write_still=True)
