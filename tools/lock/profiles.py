texel=.049
center=7
import bpy as b, bmesh, json, math, sys
from mathutils import Vector
from pathlib import Path
from math import sin,cos,pi
atlas=Path('assets/models/lock').resolve()
out=atlas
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
 tex.image=b.data.images.load(str(atlas/(name+'.png')))
 if name!='Color':tex.image.colorspace_settings.name='Non-Color'
 sock=tex.outputs['Color']
 if name=='Normal':
  nm=nodes.new('ShaderNodeNormalMap')
  mat.node_tree.links.new(sock,nm.inputs['Color'])
  sock=nm.outputs['Normal']
 mat.node_tree.links.new(sock,bs.inputs[key])
fin=json.loads((atlas/'finishes.json').read_text())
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
   uv.data[l].uv=((k%4+.5+u*texel)/4,1-(k//4+.5+(v-(0 if a==2 else center))*texel)/4)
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
