from pathlib import Path
import bpy,sys,math
from mathutils import Vector
out=Path(sys.argv[-1]).resolve()
s=bpy.context.scene
s.render.engine='CYCLES'
s.cycles.samples=6
s.cycles.use_denoising=True
s.cycles.transparent_max_bounces=24
s.world=bpy.data.worlds.new("Neutral")
s.world.color=(.28,.28,.28)
s.view_settings.view_transform='AgX'
s.view_settings.look='None'
def aim(o,t):
    o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((3,4,4),440,5),((-4,-1,3),360,5),((2,-4,1),310,5)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    o=bpy.context.object
    aim(o,(0,0,0))
    o.data.energy=power
    o.data.size=size
bpy.ops.object.camera_add()
cam=bpy.context.object
cam.data.type='ORTHO'
s.camera=cam
s.render.resolution_percentage=100
def shot(name,x,y,t,scale,w=512,h=832):
    cam.location=Vector(t)+Vector((x,y,0))
    aim(cam,t)
    cam.data.ortho_scale=scale
    s.render.resolution_x=w
    s.render.resolution_y=h
    s.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)
shot('Front',0,12,(0,0,-.3),6.45)
shot('Face',-3,12,(0,.11,2.25),1.12,672,672)
for name,x,y in [('Side',-12,0),('Rear',0,-12),('Quarter',-8,9)]:
    shot(name,x,y,(0,0,-.3),6.45)
shot('Jacket',-2,12,(0,.2,.961),2.18,720,720)
shot('Plate',8,8,(.56,0,1.46),1.06,640,640)
shot('Glove',-11,4,(-.84,.06,-.372),1.16,640,640)
shot('Boot',-9,8,(-.358,.179,-2.922),1.29,640,640)
rig=next(o for o in s.objects if o.type=='ARMATURE')
for name,angles in [('Walk',(22,-24,24,-18,31,9)),('Sprint',(52,-38,57,-31,68,31)),('Slide',(61,42,20,7,85,32)),('Jump',(39,11,45,32,63,38)),('Land',(35,26,48,31,22,18)),('Ready',(8,-7,7,3,44,54)),('Signal',(4,-4,4,4,109,14))]:
    a,b,c,d,e,f=angles
    for key,deg in dict(RightUpperLeg=a,LeftUpperLeg=b,RightLowerLeg=-c,LeftLowerLeg=-d,RightUpperArm=-e*.52,LeftUpperArm=e,RightLowerArm=f,LeftLowerArm=f*.72).items():
        pb=rig.pose.bones[key]
        pb.rotation_mode='XYZ'
        pb.rotation_euler.x=math.radians(deg)
    shot(name,-8,9,(0,0,-.3),6.6,448,680)
