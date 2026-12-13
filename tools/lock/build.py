"""Blender 5.2 background build. Coordinates in studs, Z up, viewer on -Y."""
import bpy as b, bmesh, json, math, sys
from mathutils import Vector
from pathlib import Path
from math import sin,cos,pi
out=Path('assets/models/lock').resolve()
proof=Path('docs/benchmark/lock').resolve()
b.ops.wm.read_factory_settings(use_empty=True)
sc=b.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=6
sc.cycles.use_denoising=True
sc.render.resolution_x=960
sc.render.resolution_y=720
sc.render.resolution_percentage=100
sc.world=b.data.worlds.new('Studio fill')
sc.world.color=(.31,.34,.38)
sc.view_settings.view_transform='AgX'
sc.render.image_settings.file_format='PNG'
mat=b.data.materials.new('Marine trim')
mat.use_nodes=True
nodes=mat.node_tree.nodes
bs=nodes.get('Principled BSDF')
for name,key in [('Color','Base Color'),('Roughness','Roughness'),('Metalness','Metallic'),('Normal','Normal')]:
 tex=nodes.new('ShaderNodeTexImage')
 tex.image=b.data.images.load(str(out/(name+'.png')))
 if name!='Color':tex.image.colorspace_settings.name='Non-Color'
 sock=tex.outputs['Color']
 if name=='Normal':
  nm=nodes.new('ShaderNodeNormalMap')
  mat.node_tree.links.new(sock,nm.inputs['Color'])
  sock=nm.outputs['Normal']
 mat.node_tree.links.new(sock,bs.inputs[key])
fin=json.loads((out/'finishes.json').read_text())
objects=[]; data={}
def prism(poly,y,d,k,bevel=.045,axis=False):
 # Arbitrary section with chamfered or swept edges. Bake normals after bevel.
 mesh=b.data.meshes.new('Profile')
 n=len(poly)
 pts=[(x,z,t) if axis else (x,t,z) for t in (y-d/2,y+d/2) for x,z in poly]
 mesh.from_pydata(pts,[],[list(range(n)),list(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)])
 bm=bmesh.new();bm.from_mesh(mesh)
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
 if bevel:
  bmesh.ops.bevel(bm,geom=list(bm.edges),offset=min(bevel,d*.32),segments=1 if axis or d<.16 else 2,affect='EDGES',clamp_overlap=True)
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
 bm.to_mesh(mesh);bm.free()
 o=b.data.objects.new(fin[k][0],mesh);sc.collection.objects.link(o)
 mesh.materials.append(mat)
 uv=mesh.uv_layers.new(name='Trim')
 for p in mesh.polygons:
  a=max(range(3),key=lambda j:abs(p.normal[j]))
  for l in p.loop_indices:
   u,v=[c for j,c in enumerate(mesh.vertices[mesh.loops[l].vertex_index].co) if j!=a]
   uv.data[l].uv=((k%4+.5+u*.049)/4,1-(k//4+.5+(v-(0 if a==2 else 7))*.049)/4)
 objects.append(o)
def badge(k,x,z,w,h):
 mesh=objects[-1].data
 for p in mesh.polygons:
  if p.normal.y<-.999:
   for l in p.loop_indices:
    q=mesh.vertices[mesh.loops[l].vertex_index].co
    mesh.uv_layers.active.data[l].uv=((k%4+.5+.97*(q.x-x)/w)/4,1-(k//4+.5-.97*(q.z-z)/h)/4)
def plate(x,z,w,h,y,d,k,c=.08,bevel=.035,floor=False):
 a=x-w/2;u=x+w/2;v=z-h/2;t=z+h/2;c=min(c,w*.35,h*.35)
 prism([(a+c,v),(u-c,v),(u,v+c),(u,t-c),(u-c,t),(a+c,t),(a,t-c),(a,v+c)],y,d,k,bevel,floor)
def disc(x,z,r,y,d,k,n=24):
 prism([(x+r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)],y,d,k,.018)
def finish(name):
 b.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 b.context.view_layer.objects.active=objects[0]
 b.ops.object.join()
 o=b.context.object;o.name=name+'_Baked';mesh=o.data
 mesh.calc_loop_triangles()
 verts=[[round(t,4) for t in (v.co.x,v.co.z,-v.co.y)] for v in mesh.vertices]
 tris=[]
 for tri in mesh.loop_triangles:
  uv=mesh.uv_layers.active.data[tri.loops[0]].uv
  k=int(uv.x*4)+int((1-uv.y)*4)*4
  tris.extend([*tri.vertices,k])
 assert len(tris)//4<20000
 uvs=[[round(t,6) for t in (l.uv.x,1-l.uv.y)] for tri in mesh.loop_triangles for l in [mesh.uv_layers.active.data[i] for i in tri.loops]]
 assert all(0<u<1 and 0<v<1 for u,v in uvs)
 data[name]=[verts,tris,uvs]
 print(name,len(verts),len(tris)//4,flush=True)
 b.ops.export_scene.fbx(filepath=str(out/(name+'.fbx')),use_selection=True,apply_unit_scale=False,global_scale=.01,axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,bake_anim=False)
 objects.clear()
 return o
# Twin split shoulders carry the overhead interlock. Clear opening x ±4, height 10.
for s in [-1,1]:
 def span(poly,y,d,k,bv=.05):prism([(s*x,z) for x,z in poly],y,d,k,bv)
 span([(4,0),(8,0),(8,14),(4,14)],0,3.18,3)
 span([(4.24,.1),(7.94,.1),(7.94,11.4),(6.1,11.4),(4.24,9.54)],-1.6,.36,0)
 span([(4.06,.08),(4.56,.08),(4.56,9.34),(6.08,10.86),(8,10.86),(8,11.53),(5.85,11.53),(4.06,9.74)],-1.85,.29,1)
 span([(4.74,2),(5.47,2),(5.47,9.95),(4.74,9.2)],-1.86,.24,12)
 span([(5.71,2.1),(7.78,2.1),(7.78,10.48),(6.35,10.48),(5.71,9.84)],-1.8,.18,6)
 plate(s*6.75,6.52,1.76,4.76,-1.91,.16,0 if s==1 else 1,.23)
 plate(s*6.75,3.17,1.72,1.63,-1.91,.17,3,.18)
 for z in [2.78,3.14,3.5]:plate(s*6.75,z,1.32,.11,-2.015,.09,2,.03,.01)
 span([(4.21,.04),(7.93,.04),(7.93,1.83),(5.2,1.83),(4.21,1.1)],-1.8,.42,3)
 plate(s*6.07,.6,3.15,.22,-2.03,.085,2,.04)
 plate(s*5.96,12.76,3.88,2.25,-1.72,.35,1,.21)
 plate(s*4.25,5.3,.28,9.15,1.67,.24,12)
plate(0,12,8.06,4,0,2.72,3,.01)
plate(0,12.58,8,2.75,-1.46,.44,0,.35)
plate(0,10.61,8,1.12,-1.43,.25,6,.16)
plate(0,10.61,5.64,.27,-1.59,.08,11,.05)
for x in [-2.7,-2.35,-2]:
 prism([(x,11.97),(x+.19,11.97),(x+.67,13.13),(x+.48,13.13)],-1.71,.075,14,.01)
# Recessed manual station on right. Rotary wheel and witness mark.
disc(6.75,6.7,.73,-2.02,.16,3)
disc(6.75,6.7,.58,-2.12,.11,2)
disc(6.75,6.7,.46,-2.21,.14,13)
plate(6.75,6.7,.21,1.1,-2.32,.18,12)
for i in range(3):plate(6.34+.4*i,5.42,.25,.19,-2.04,.13,11 if i==0 else 6)
# Outline numerals cut as profiles, so signage remains sharp at grazing angles.
for x,z,w,h in [(-7.23,6.65,.15,1.55),(-6.64,6.65,.15,1.55),(-6.94,7.41,.63,.14),(-6.94,5.89,.63,.14),(-6.15,6.65,.16,1.64)]:plate(x,z,w,h,-2.014,.042,3,.03,.006)
door=finish('Lock01')
plate(0,7,8,14,.15,.38,3)
prism([(-3.9,1),(-3.9,13.94),(3.9,13.94),(3.9,11.7),(1.6,9.4),(1.6,1)],-.23,.54,1,.07)
plate(-1.12,6,5.14,9.2,-.55,.21,0,.36)
plate(-1.12,6,4.8,8.75,-.7,.17,6,.24)
plate(-1.12,5.1,4.52,6.61,-.77,.25,0,.14)
badge(7,-1.12,5.1,4.52,6.61)
plate(-1.12,3,4.49,.38,-.94,.09,12)
for i in range(5):plate(-1.12,8.62+i*.32,4.28,.14,-.88,.27,2,.04)
prism([(1.73,.1),(3.93,.1),(3.93,11.24),(1.73,9.12)],-.5,.91,3)
plate(2.81,5.84,1.74,6.29,-1,.29,12,.28)
plate(2.81,6.3,1.3,4.61,-1.17,.16,6,.19)
plate(2.81,6.28,.73,3.79,-1.24,.24,2,.12)
plate(0,.64,7.96,1.26,-.64,1.39,3)
plate(-1.2,11.66,4.83,.56,-.63,.32,3)
plate(-1.2,11.66,4.41,.22,-.82,.08,11)
wall=finish('ServiceWall')
plate(0,0,8,8,-.25,.25,6,.04,.01,True)
for x in [-2.54,.48]:
 plate(x,0,2.93,7.94,-.08,.16,9,.21,.03,True)
 for y in [-3.61,3.61]:plate(x,y,.76,.14,.006,.02,3,.05,.005,True)
plate(2.23,0,.36,7.99,-.08,.16,14,.02,.02,True)
plate(3.21,0,1.46,7.98,-.105,.18,15,.07,.02,True)
for j in range(16):plate(3.21,-3.75+j*.5,1.19,.13,-.014,.038,3,.04,.01,True)
floor=finish('DrainDeck')
(out/'geometry.json').write_text(json.dumps(data,separators=(',',':')))
# Recirculation unit. Swept impeller set behind a stepped alloy intake.
plate(0,6,12.4,11.9,.45,1.05,3,.64)
plate(0,6,11.9,11.45,-.17,.37,0,.68)
plate(0,6.45,10.6,9.94,-.42,.32,13,.85)
disc(0,6.45,4.76,-.61,.39,3,48)
disc(0,6.45,4.41,-.81,.24,2,48)
disc(0,6.45,4.12,-.97,.2,6,48)
for j in range(9):
 a=2*pi*j/9
 prism([(x*cos(a)-z*sin(a),6.45+x*sin(a)+z*cos(a)) for x,z in [(1,-.28),(2.6,-.21),(3.8,.31),(3.85,.94),(3.33,1.24),(2.71,.67),(1,.19)]],-1.11,.16,2,.028)
disc(0,6.45,1.42,-1.23,.33,3)
disc(0,6.45,1.16,-1.42,.15,12)
disc(0,6.45,.78,-1.49,.12,5)
for j in range(3):
 a=2*pi*j/3
 prism([(x*cos(a)-z*sin(a),6.45+x*sin(a)+z*cos(a)) for x,z in [(.65,-.13),(4.33,-.26),(4.25,.12),(.65,.13)]],-1.62,.12,3,.026)
plate(0,.66,11.55,.97,-.59,.48,6)
fan=finish('ReturnAir')
# Enclosed control pedestal follows the bay's existing console collision volume.
plate(0,1.84,4.38,3.68,0,3.12,3,.18)
plate(0,1.94,4.12,3.29,-1.57,.14,0,.14)
plate(-.78,1.98,2.14,2.63,-1.67,.12,0,.08)
badge(10,-.78,1.98,2.14,2.63)
for i in range(6):plate(1.1,1.25+i*.27,1.14,.11,-1.73,.11,6,.03,.01)
plate(0,3.5,4.32,.2,-1.65,.17,12)
console=finish('Desk')
plate(0,7,3.58,13.99,0,3.58,3,.14)
for s in (-1,1):
 plate(s*1.41,6,.52,11.8,-1.8,.26,2,.09)
plate(0,6.1,2.24,10.96,-1.88,.26,0,.34)
plate(0,6.5,1.97,4.43,-2.05,.14,0,.15)
badge(8,0,6.5,1.97,4.43)
plate(0,3.46,2.13,.53,-2.02,.16,12)
pier=finish('Pier')
# Recessed luminaire with paired baffles and central diffuser
plate(0,0,7.92,7.92,.22,.36,3,.12,.028,True)
plate(0,0,6.97,6.82,.02,.15,0,.44,.03,True)
plate(0,0,2.7,6.71,-.07,.23,6,.22,.018,True)
for x in [-.58,.58]:plate(x,0,.91,5.92,-.23,.13,11,.16,.025,True)
for x in [-3.61,3.61]:plate(x,0,.56,7.97,-.17,.47,2,.045,.02,True)
hood=finish('LightWell')
(out/'geometry.json').write_text(json.dumps(data,separators=(',',':')))
# Assemble a real scale review set.
fan.location=(0,19,0)
pier.location=(13,1,0)
console.location=(-5,16,0)
hood.location=(0,-6,12)
wall.location=(-12,3,0)
floor.location=(0,-6,0)
cam=b.data.cameras.new('Review')
eye=b.data.objects.new('Review',cam);sc.collection.objects.link(eye);sc.camera=eye
def point(o,p,t):
 o.location=p;o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((-8,-10,17),2600,9),((10,-8,6),1300,6),((0,5,11),1800,6)]:
 l=b.data.lights.new('Softbox','AREA');l.energy=power;l.shape='DISK';l.size=size
 ob=b.data.objects.new('Box',l);sc.collection.objects.link(ob);point(ob,pos,(0,0,6))
def render(name,p,t,lens):
 point(eye,p,t);cam.lens=lens;sc.render.filepath=str(proof/(name+'.png'));b.ops.render.render(write_still=True)
point(eye,(12,-31,10),(0,0,6.7));cam.lens=48
b.ops.file.pack_all()
b.ops.wm.save_as_mainfile(filepath=str(out/'Lock01.blend'))
render('entrance',(11,-31,11),(0,0,6.8),48)
render('station',(2,-9,7),(6.35,-2,6.5),50)
render('wall',(-17,-18,8),(-12,3,7),51)
render('drain',(4,-11,6),(1,-6,0),37)
render('intake',(7,3,8),(0,19,6),40)

