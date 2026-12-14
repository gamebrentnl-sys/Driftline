"""Generate textured Blender scene and client mesh streams without touching Studio."""
from pathlib import Path
import bpy, sys, json, math
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).parent))
from shade import shade
from surfaces import decorations, ART, ROOT
out=Path(sys.argv[-1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1800
scene.render.resolution_y=1500
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Midnight')
scene.world.color=(.015,.022,.035)
scene.view_settings.look='AgX - Medium High Contrast'
mat=bpy.data.materials.new('Driftline | Yard enamels')
mat.use_nodes=True
nodes=mat.node_tree.nodes
links=mat.node_tree.links
bs=nodes.get('Principled BSDF')
for i,(key,socket) in enumerate([('Color','Base Color'),('Roughness','Roughness'),('Metalness','Metallic'),('Normal','Normal')]):
    tex=nodes.new('ShaderNodeTexImage')
    tex.image=bpy.data.images.load(str(ART/(key+'.png')))
    if key!='Color':tex.image.colorspace_settings.name='Non-Color'
    tex.image.pack()
    tex.location=(-720,400-i*300)
    pin=tex.outputs['Color']
    if key=='Normal':
        normal=nodes.new('ShaderNodeNormalMap')
        normal.location=(-390,-460)
        links.new(pin,normal.inputs['Color'])
        pin=normal.outputs['Normal']
    if key=="Color":
        albedo=pin
        contact=nodes.new("ShaderNodeVertexColor")
        contact.layer_name="Contact"
        contact.location=(-690,680)
        mix=nodes.new("ShaderNodeMixRGB")
        mix.blend_type="MULTIPLY"
        mix.inputs[0].default_value=1
        mix.location=(-340,410)
        links.new(pin,mix.inputs[1])
        links.new(contact.outputs["Color"],mix.inputs[2])
        pin=mix.outputs["Color"]
    links.new(pin,bs.inputs[socket])
def solid(hexcode):
    m=bpy.data.materials.new(hexcode)
    m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=tuple((c/255)**2.2 for c in bytes.fromhex(hexcode))+(1,)
    shader.inputs['Metallic'].default_value=.4
    shader.inputs['Roughness'].default_value=.36
    return m
dark=solid('252935')
def export(name,z,base,accent):
    parts=[]
    def add(mesh,fn,c,group,side=0):
        mesh.calc_loop_triangles()
        if not parts or parts[-1]['group']!=group or len(parts[-1]['f'])//3+len(mesh.loop_triangles)>15900:
            parts.append(dict(group=group,v=[],f=[],u=[],n=[]))
        chunk=parts[-1]
        v=[fn(p.co) for p in mesh.vertices]
        start=len(chunk['v'])+1
        chunk['v'].extend([[round(p.x,6),round(p.z,6),round(-p.y,6)] for p in v])
        limits=[(min(p[j] for p in v),max(p[j] for p in v)) for j in range(3)]
        for t in mesh.loop_triangles:
            a,b,d=[v[k] for k in t.vertices]
            n=(b-a).cross(d-a)
            if n.length<1e-10:continue
            n.normalize()
            axis=max(range(3),key=lambda j:abs(n[j]))
            # Catch light on the rolled enamel lips. Printed panels get a dedicated island.
            channel=c
            if side and c in [4,5,6,7,8,9,10] and .1<abs(n.x)<.97:
                channel=3 if c in (5,9) else 2
            if c>=12 and n.x*side<.99:channel=0
            if side and n.x*side>.99 and limits[1][1]-limits[1][0]>.22:
                channel={5:16,8:17,9:18,4:19}.get(c,channel)
            for k,loop in zip(t.vertices,t.loops):
                p=v[k]
                if channel>=16:
                    u=(p.y-limits[1][0])/(limits[1][1]-limits[1][0])
                    if side<0:u=1-u
                    w=.405+.584*(1-(p.z-limits[2][0])/(limits[2][1]-limits[2][0]))
                elif channel>=12:
                    u=(p.y-limits[1][0])/(limits[1][1]-limits[1][0])
                    if side<0:u=1-u
                    w=.37*(1-(p.z-limits[2][0])/(limits[2][1]-limits[2][0]))
                else:
                    h,j=[(1,2),(0,2),(1,0)][axis]
                    def coord(l):
                        low,high=limits[l]
                        mid=(low+high)*.5
                        # Keep a continuous coordinate across adjacent triangles. Never
                        # collapse a large triangle onto the boundary of the swatch.
                        extent=high-low
                        return .5+(p[l]-mid)*.98/max(extent,.635)
                    u,w=coord(h),1-coord(j)
                chunk['u'].extend([round((channel%4*256+6+244*u)*32),round((min(3,channel//4)*256+6+244*w)*32)])
                norm=n
                if not side and mesh.polygons[t.polygon_index].use_smooth:
                    source=mesh.corner_normals[loop].vector
                    norm=(fn(source)-fn(Vector())).normalized()
                    if norm.dot(n)<.3:norm=n
                chunk['n'].extend(round(q*1000) for q in (norm.x,norm.z,-norm.y))
                chunk['f'].append(start+k)
    bpy.ops.import_scene.fbx(filepath=str(ROOT/'assets/models'/f'{name}.fbx'))
    objs=list(bpy.context.selected_objects)
    palette=[solid(x) for x in ('262a31','666e73','aeac9c',accent,'c1bfb4')]
    extras=[]
    for o in sorted(objs,key=lambda o:o.name):
        if o.type!='MESH':continue
        category=o.name.split('.')[0]
        if category=='Marker_Counter':
            center=sum((o.matrix_world@v.co for v in o.data.vertices),Vector())/len(o.data.vertices)
        group,look=category.split('_',1)
        if group in ('Gun','Mag','Pump','Guard') and look not in ('Glow','Glass','Glove','Sleeve','Armor'):
            c={'Body':base,'Accent':{'Kestrel':5,'Wisp':8,'Breaker':9}[name],'Rubber':11,'Metal':2,'Brass':3,'Dark':0,'Polymer':1,'Shell':9}.get(look,1)
            if group=='Guard' and look=='Body':c=1
            if group=='Mag' and look=='Polymer':c={'Kestrel':1,'Wisp':7}[name]
            add(o.data,lambda p:o.matrix_world@p,c,'Gun' if group=='Guard' else group)
        elif group not in ('Marker','LeftArm','RightArm') and look not in ('Glove','Sleeve','Armor'):
            o.location.z+=z
            o.data.materials.clear()
            o.data.materials.append(palette[3] if look in ('Glow','Accent') else dark)
            extras.append(o)
            continue
        bpy.data.objects.remove(o,do_unlink=True)
    decorations(name,add)
    parts=[p for p in parts if p['f']]
    for p in parts:
        assert len(p['f'])%3==0 and len(p['f'])//3<20000 and len(p['v'])<60000
        assert len(p['n'])==3*len(p['f']) and len(p['u'])==2*len(p['f'])
    shade(parts)
    (ART/(name+'.json')).write_text(json.dumps(parts,separators=(',',':')))
    print(name,[(p['group'],len(p['v']),len(p['f'])//3) for p in parts])
    def create(title,verts,faces):
        m=bpy.data.meshes.new(title)
        m.from_pydata(verts,[],[tuple(v-1 for v in faces[i:i+3]) for i in range(0,len(faces),3)])
        m.update()
        obj=bpy.data.objects.new(title,m)
        scene.collection.objects.link(obj)
        obj.location.z=z
        extras.append(obj)
        return m
    for i,p in enumerate(parts):
        m=create(name+'_'+p['group']+'_'+str(i),[(x,-w,y) for x,y,w in p['v']],p['f'])
        uv=m.uv_layers.new(name='Enamel')
        uv.data.foreach_set('uv',[x/32768 if j%2==0 else 1-x/32768 for j,x in enumerate(p['u'])])
        normals=p['n']
        for face in m.polygons:face.use_smooth=True
        m.normals_split_custom_set([(x/1000,-w/1000,y/1000) for x,y,w in zip(normals[::3],normals[1::3],normals[2::3])])
        ao=m.color_attributes.new(name="Contact",type="FLOAT_COLOR",domain="CORNER")
        for sample,value in zip(ao.data,p['ao']):
            sample.color=(value/31,value/31,value/31,1)
        m.materials.append(mat)
    source=(ROOT/'src/client/Gunplay/YardArt'/f'{name}1.luau').read_text()
    d=json.loads(source.split('[=[')[1].split(']=]')[0])
    mesh=create(name+'_Display', [center+Vector((x,-w,y)) for x,y,w,c in d['v']],d['f'])
    for m in palette:mesh.materials.append(m)
    for f in mesh.polygons:f.material_index=d['v'][f.vertices[0]][3]-1
    bpy.ops.mesh.primitive_cube_add(size=1,location=center+Vector((0,0,z)))
    screen=bpy.context.object
    screen.dimensions=(.01,.16,.07)
    screen.data.materials.append(dark)
    extras.append(screen)
    bpy.ops.object.select_all(action='DESELECT')
    for o in extras:
        o.select_set(True)
        o.location.z-=z
    # FBX supports a direct albedo link and stores Contact separately.
    links.new(albedo,bs.inputs["Base Color"])
    bpy.ops.export_scene.fbx(filepath=str(out/(name+'.fbx')),use_selection=True,object_types={'MESH'},bake_anim=False,path_mode='COPY',embed_textures=True)
    links.new(mix.outputs["Color"],bs.inputs["Base Color"])
    for o in extras:o.location.z+=z
for spec in [('Kestrel',1.45,0,'f39735'),('Wisp',0,7,'65d4be'),('Breaker',-1.45,10,'e35f3c')]:
    export(*spec)
def point(o,xyz):
    o.location=xyz
    o.rotation_euler=(Vector((0,.48,-.17))-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
point(cam,(-9,-2.05,1.45))
cam.data.type='ORTHO'
cam.data.ortho_scale=5.9
scene.camera=cam
for pos,power,tint,radius in [((-3,2,4),490,(1,.89,.76),3),((2,.3,2),640,(.45,.75,1),2),((-2,-3,.1),215,(.77,.86,1),2),((-1,-.5,-4),125,(1,.68,.5),2)]:
    bpy.ops.object.light_add(type='AREA')
    o=bpy.context.object
    point(o,pos)
    o.data.energy=power
    o.data.shape='DISK'
    o.data.color=tint
    o.data.size=radius
scene.render.filepath=str(out/'Collection.png')
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Driftline-Finishes.blend'))
bpy.ops.render.render(write_still=True)
