"""Fitted flight gear study. Blender background, open Fit.blend before running."""
import bpy,sys,math,bmesh
from mathutils import Vector
from pathlib import Path
from math import sin,cos,pi
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'tools/blender'))
import human_base as hb
out=Path(sys.argv[-1]).resolve()
bpy.context.preferences.filepaths.save_version=0
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
objects=bpy.data.objects
def material(name):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    nodes=m.node_tree.nodes
    link=m.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for j,(key,socket) in enumerate([('Color','Base Color'),('Roughness','Roughness'),('Metalness','Metallic'),('Normal','Normal')]):
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/'assets/models/review/maps'/(name+'_'+key+'.png')))
        if j:tex.image.colorspace_settings.name='Non-Color'
        tex.location=(-720,500-j*330)
        pin=tex.outputs['Color']
        if key=='Normal':
            bump=nodes.new('ShaderNodeNormalMap')
            bump.location=(-330,-450)
            link(pin,bump.inputs['Color'])
            pin=bump.outputs[0]
        link(pin,bs.inputs[socket])
    return m
mats={name:material(name) for name in ['Ripstop','Yoke','Shell','Titanium','Gasket','Webbing','Ceramic','Optic','Hide','Lining']}
suit=objects['Body_Flight']
def region(v):
    x,y,z=v.co
    return abs(x)>.46 and sum(g.weight for g in v.groups if 'Arm' in suit.vertex_groups[g.group].name or 'Hand' in suit.vertex_groups[g.group].name)>.38
# Distinguish the trouser shell from the outer layer by connected topology.
bm=bmesh.new()
bm.from_mesh(suit.data)
pants=set()
seen=set()
for v in bm.verts:
    if v.index in seen:continue
    q=[v];vs=[]
    while q:
        u=q.pop()
        if u.index in seen:continue
        vs.append(u);seen.add(u.index)
        q.extend(e.other_vert(u) for e in u.link_edges)
    if min(u.co.z for u in vs)<-1.0:pants.update(u.index for u in vs)
bm.free()
def clamp(x):return min(1,max(0,x))
def armshift(x,z):
    return math.copysign(.225*clamp((1.59-z)/1.6),x)
for v in suit.data.vertices:
    x,y,z=v.co
    if v.index in pants:
        cuff=clamp((-z-2.29)/.58)
        center=math.copysign(.37,x)
        v.co.x=center+(x-center)*(1-.43*cuff)
        v.co.y=y*(1-.38*cuff)
        v.co.z+=.26*cuff
    elif region(v):
        v.co.x+=armshift(x,z)
        v.co.z+=.107*clamp((.59-z)/.9)
    else:
        v.co.z+=.397*clamp((1.33-z)/1.83)
        v.co.x*=.93
        v.co.y*=.82
for v in objects['Body_Glove'].data.vertices:v.co.x+=armshift(v.co.x,v.co.z)
for v in objects['Body_Boot'].data.vertices:
    x,y,z=v.co
    v.co.x+=math.copysign(.015*clamp((-z-2.92)/.17),x) if abs(x)>.38 else -math.copysign(.015*clamp((-z-2.92)/.17),x)
for v in objects['Body_Hair'].data.vertices:
    if v.co.y<-.26:v.co.z+=.245*clamp((2.26-v.co.z)/.72)
suit.data.update()
suit.data.materials.clear()
for key in ['Ripstop','Yoke','Lining','Webbing']:suit.data.materials.append(mats[key])
for f in suit.data.polygons:
    x,y,z=f.center
    if f.vertices[0] in pants:f.material_index=2
    elif abs(x)<.058 and y>0:f.material_index=3
    elif (z>.65 and abs(x)>.24) or (abs(x)>.56 and -.5<z<1.55):f.material_index=1

    else:f.material_index=0
# Cut continuous color breaks across the fitted shell. Interpolate UVs and weights.
bm=bmesh.new()
bm.from_mesh(suit.data)
for height in (1.32,1.665,.435):
    bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),plane_co=(0,0,height),plane_no=(0,0,1),dist=.0001)
for cut in [-.226,.226]:
    bmesh.ops.bisect_plane(bm,geom=[e for e in list(bm.edges)+list(bm.faces) if any(v.co.z>1.3 for v in e.verts)],plane_co=(cut,0,0),plane_no=(1,0,0),dist=.0001)
for f in bm.faces:
    x,y,z=f.calc_center_median()
    if (1.32<z<1.665 and abs(x)>.226) or (x<-.691 and z<.435 and f.material_index!=2):f.material_index=1
# Subdivide the fitted garment before separation so folded seams share vertices.
bmesh.ops.subdivide_edges(bm,edges=list(bm.edges),cuts=1,use_grid_fill=True)
bm.normal_update()
for v in bm.verts:
    x,y,z=v.co
    fold=0
    for level,width,amount in [(-2.39,.29,.020),(-1.48,.29,.018),(-.74,.34,.017),(.24,.25,.016),(.69,.21,.013)]:
        factor=math.exp(-((z-level)/width)**2)
        if level>0 and abs(x)<.61:factor*=.18
        fold+=amount*factor*(sin(32*z+9*abs(x)+5*y)+.45*sin(54*z-12*x))
    v.co+=v.normal*fold
bm.to_mesh(suit.data)
bm.free()
# Keep the existing sculpted UV shell, with newly tiled fabric.
for l in suit.data.uv_layers.active.data:l.uv*=4
objects['Body_Glove'].data.materials[0]=mats['Hide']
objects['Body_Boot'].data.materials[0]=mats['Gasket']
def mesh(key,points,faces,joint,bevel=.009):
    m=bpy.data.meshes.new(key)
    m.from_pydata(points,[],faces)
    m.materials.append(mats[key])
    obj=bpy.data.objects.new('Panel',m)
    bpy.context.scene.collection.objects.link(obj)
    hb._activate(obj)
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    if bevel:
        b=obj.modifiers.new('Rolled rim','BEVEL')
        b.width=bevel;b.segments=3;b.harden_normals=True
        bpy.ops.object.modifier_apply(modifier=b.name)
    uv=m.uv_layers.new(name='UVMap')
    for f in m.polygons:
        axes=sorted(range(3),key=lambda j:abs(f.normal[j]))[:2]
        for l in f.loop_indices:uv.data[l].uv=tuple(m.vertices[m.loops[l].vertex_index].co[i]*2 for i in axes)
    obj.vertex_groups.new(name=joint).add(list(range(len(m.vertices))),1,'REPLACE')
    obj.parent=rig
    obj.modifiers.new('Body','ARMATURE').object=rig
    return obj
def panel(key,outline,y,depth,joint='UpperTorso',b=.008):
    n=len(outline)
    mesh(key,[(x,y+j,z) for j in (0,depth) for x,z in outline],[tuple(range(n)),tuple(range(n,n*2))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)],joint,b)
def band(key,path,w,thick,joint='UpperTorso'):
    pts=[]
    for i,p in enumerate(path):
        d=Vector(path[min(len(path)-1,i+1)])-Vector(path[max(0,i-1)])
        u=Vector((d.z,0,-d.x)).normalized()*w/2
        pts.extend([Vector(p)+a*u+Vector((0,b*thick,0)) for a,b in [(-1,0),(1,0),(1,1),(-1,1)]])
    faces=[(0,1,2,3),tuple(range(len(pts)-4,len(pts)))]
    for j in range(0,len(pts)-4,4):
        for i in range(4):faces.append((j+i,j+(i+1)%4,j+(i+1)%4+4,j+i+4))
    mesh(key,pts,faces,joint,.004)
def ring(key,center,radii,h,bone,slope=0):
    x,y,z=center
    a,b=radii
    n=24
    pts=[(x+a*cos(i*pi*2/n),y+b*sin(i*pi*2/n),z+k*h+slope*cos(i*pi*2/n)) for k in (0,1) for i in range(n)]
    mesh(key,pts,[tuple(range(n)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],bone,.008)
for s,side in [(1,'Right'),(-1,'Left')]:
    arm=side+'LowerArm'
    ring('Webbing',(.87*s,.048,-.265),(.142,.172),.194,arm)
    ring('Gasket',(.87*s,.048,-.27),(.153,.192),.028,arm)
    leg=side+'LowerLeg'
    ring('Hide',(s*.37,-.025,-2.91),(.174,.192),.261,leg)
    ring('Webbing',(s*.37,-.025,-2.71),(.184,.212),.061,leg)
    foot=side+'Foot'
    for k in range(5):
        h=-3.04+k*.069
        band('Webbing',[(s*.37-.094,.195-k*.011,h),(s*.37+.094,.195-k*.011,h+.035)],.021,.014,foot)
    panel('Shell',[(s*.34+dx,z) for dx,z in [(-.146,-1.47),(-.082,-1.405),(.107,-1.43),(.156,-1.51),(.104,-1.756),(-.078,-1.781),(-.143,-1.679)]],.211,.088,leg,.033)
    band('Webbing',[(s*.34-.092,.295,-1.555),(s*.34,.311,-1.58),(s*.34+.096,.297,-1.562)],.035,.014,leg)
    ring('Webbing',(s*.33,.064,-1.139),(.286,.345),.065,side+'UpperLeg',s*.052)
    # Reinforced edge of the gauntlet and a second ankle closure.
    ring('Hide',(.875*s,.043,-.195),(.15,.182),.032,arm)
    ring('Webbing',(s*.37,-.025,-2.865),(.18,.205),.04,leg)
    ring('Gasket',(s*.377,.255,-3.328),(.209,.49),.07,foot)
    for k in range(4):
        band('Hide',[(s*.37+.098,.195-k*.011,-3.04+k*.069),(s*.37-.094,.195-k*.011,-2.991+k*.069)],.021,.014,foot)
    # Folded vanes attach to the same dorsal frame as the shoulder harness.
    panel('Shell',[(s*x,z) for x,z in [(.012,.563),(.247,.515),(.339,.785),(.301,1.465),(.215,1.586),(.012,1.526)]],-.485,.239,b=.028)
    panel('Titanium',[(s*x,z) for x,z in [(.039,1.288),(.163,1.454),(.264,1.339),(.328,.547),(.187,.722)]],-.545,.064,b=.017)
    panel('Ceramic',[(s*x,z) for x,z in [(.064,1.27),(.134,1.39),(.272,.762),(.19,.807)]],-.568,.025)
    panel('Yoke',[(s*.068,1.414),(s*.236,1.468),(s*.23,1.527),(s*.067,1.48)],-.522,.045)
    band('Titanium',[(s*.127,.407,1.269),(s*.304,.393,1.31),(s*.482,.296,1.32)],.018,.012)
# Paired curved plates on the right deltoid.
for k in range(2):
    pts=[]
    for j in range(3):
        for i in range(13):
            t=-1.52+i*.25
            pts.append((.59+(.15+j*.061+k*.036)*cos(t),.015+(.251+j*.025)*sin(t),1.69-.124*j-.16*k-.082*abs(sin(t))))
    faces=[(i,i+1,i+14,i+13) for i in range(26) if i%13!=12]
    o=mesh('Shell' if k else 'Ceramic',pts,faces,'RightUpperArm',0)
    for typ,width in [('SOLIDIFY',.033),('BEVEL',.013)]:
        mod=o.modifiers.new('Edge',typ)
        if typ=='SOLIDIFY':mod.thickness=width
        else:mod.width=width;mod.segments=3
        bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)

for s in (-1,1):
    band('Webbing',[(s*.26,.342,1.445),(s*.35,.363,1.214),(s*.419,.357,.988)],.048,.019)
    band('Hide',[(s*.48,.296,-.437),(s*.497,.301,-.659),(s*.461,.337,-.95)],.027,.018,'RightUpperLeg' if s>0 else 'LeftUpperLeg')
strap=[(.444,.211,1.666),(.324,.351,1.418),(.195,.459,1.162),(.069,.548,.957),(-.054,.543,.772),(-.244,.446,.423),(-.379,.353,.203),(-.469,.217,.071)]
band('Webbing',strap,.125,.032)
for d in (-.046,.046):band('Hide',[(x+d,y+.035,z) for x,y,z in strap],.01,.008)
for k in range(2):band('Titanium',[(.052+k*.045,.581,.902+k*.074),(.179+k*.045,.575,.829+k*.074)],.026,.028)
ring('Webbing',(0,.017,.031),(.692,.497),.138,'LowerTorso',.027)
panel('Titanium',[(-.139,.049),(.113,.049),(.137,.079),(.137,.181),(-.139,.181)],.469,.036,'LowerTorso')
panel('Shell',[(-.105,.075),(.089,.075),(.089,.154),(-.105,.154)],.502,.014,'LowerTorso')
panel('Ceramic',[(-.974,-.205),(-.758,-.164),(-.728,.113),(-.759,.183),(-.927,.157)],.189,.068,'LeftLowerArm',.021)
panel('Optic',[(-.932,-.093),(-.892,-.094),(-.853,.107),(-.896,.107)],.255,.012,'LeftLowerArm')
# Batch by material and keep weighted surfaces separate.
for key,m in mats.items():
    parts=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.name.startswith('Panel') and o.data.materials[0]==m]
    if parts:
        hb._activate(parts[0])
        for obj in parts:obj.select_set(True)
        if len(parts)>1:bpy.ops.object.join()
        parts[0].name='Body_'+key
# Give the outer glove a fitted, separate knuckle reinforcement.
for s,side in [(1,'Right'),(-1,'Left')]:
    hand=objects['Body_Glove']
    bm=bmesh.new()
    bm.from_mesh(hand.data)
    keep=[v for v in bm.verts if -.548<v.co.z<-.344 and v.co.x*s>.778 and v.normal.x*s>.31]
    keep=set(keep)
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if v not in keep],context='VERTS')
    if bm.faces:
        bm.normal_update()
        for v in bm.verts:v.co.x+=s*.009
        m=bpy.data.meshes.new('Guard')
        if bm.verts.layers.deform.active:bm.verts.layers.deform.remove(bm.verts.layers.deform.active)
        bm.to_mesh(m)
        m.materials.append(mats['Shell'])
        obj=bpy.data.objects.new('Body_'+side+'Guard',m)
        bpy.context.scene.collection.objects.link(obj)
        hb._activate(obj)
        b=obj.modifiers.new('Thickness','SOLIDIFY')
        b.thickness=.012
        bpy.ops.object.modifier_apply(modifier=b.name)
        obj.vertex_groups.new(name=side+'Hand').add(list(range(len(m.vertices))),1,'REPLACE')
        obj.parent=rig
        obj.modifiers.new('Body','ARMATURE').object=rig
    bm.free()
hb._activate(suit,'EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.separate(type='MATERIAL')
bpy.ops.object.mode_set(mode='OBJECT')
for o in bpy.context.scene.objects:
    if o.type!='MESH':continue
    if o.name.startswith('Body_Flight'):
        for i in reversed(range(len(o.data.materials))):
            if not any(f.material_index==i for f in o.data.polygons):o.data.materials.pop(index=i)
        o.name='Body_Flight'+o.data.materials[0].name
    print(o.name,hb.triangle_count(o),flush=True)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Study.blend'),compress=True)
