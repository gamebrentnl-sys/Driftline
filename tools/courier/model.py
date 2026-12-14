"""Original Kestrel storm courier. Coordinates in studs, Y up, facing +Z."""
import json, math, random, base64, zstandard
from pathlib import Path
import numpy as np
from math import sin, cos, pi
root=Path(__file__).resolve().parents[2]
rng=random.Random(41)
groups={}
def group(name):
    global v,f,c
    v,f,c=[],[],[]
    groups[name]=dict(v=v,f=f,c=c)
def unit(d):
    return d/np.linalg.norm(d)
def sweep(color,rows,n=12,axis=(0,1,0)):
    # Elliptical sections with independent radius and depth.
    up=unit(np.array(axis,dtype=float))
    right=unit(np.cross(up,[0,0,1] if abs(up[2])<.95 else [0,-1,0]))
    front=np.cross(right,up)
    start=len(v)+1
    for j,(x,y,z,w,h) in enumerate(rows):
        for k in range(n):
            t=2*pi*k/n
            p=[x,y,z]+right*(w*cos(t))+front*(h*sin(t))
            v.append([round(float(a),4) for a in p])
            c.append(color)
            if j:
                a=start+(j-1)*n+k
                b=start+(j-1)*n+(k+1)%n
                f.extend([a,a+n,b,b,a+n,b+n])
    last=start+n*(len(rows)-1)
    for k in range(1,n-1):
        f.extend([start,start+k,start+k+1,last,last+k+1,last+k])
def orb(color,x,y,z,w,h,d,n=12,m=7):
    rows=[]
    for i in range(m+1):
        a=(i/m-.5)*3.11
        rows.append((x,y+h*sin(a),z,w*cos(a),d*cos(a)))
    sweep(color,rows,n)
def pipe(color,a,b,w,h=None,n=10):
    sweep(color,[(*a,w,h or w),(*b,w,h or w)],n,np.subtract(b,a))
def cord(color,points,r,n=7):
    for a,b in zip(points,points[1:]):
        pipe(color,a,b,r,n=n)
    for p in points[1:-1]:
        orb(color,*p,r,r,r,n,4)
def loft(color,rows,n=18):
    sweep(color,[(x,y,z,w,h) for y,w,h,x,z in rows],n)
ink='1b1929'; hair='35212b'; curl='562f32'; copper='97452c'
skin='bb6445'; blush='aa4e3b'; light='df8960'; lip='812e39'
gold='ffb535'; ivory='fff0ca'; mint='49e7c6'; aqua='078888'; deep='135462'
coat='ef5721'; orange='ff802e'; rust='ad3621'; black='172133'; blue='2b4054'; slate='43586b'
group('Head')
loft(skin,[(4.66,.08,.102,0,.135),(4.70,.147,.175,0,.072),(4.8,.221,.218,0,.036),
 (4.92,.269,.253,0,.01),(5.01,.279,.256,0,0),(5.10,.28,.266,0,0),
 (5.22,.263,.25,0,-.015),(5.32,.214,.21,0,-.02),(5.39,.09,.1,0,-.04)],28)
for s in (-1,1):
    orb(skin,s*.266,4.92,-.008,.056,.09,.044)
    orb(blush,s*.285,4.926,.025,.025,.049,.012)
    orb(gold,s*.296,4.841,.025,.021,.022,.023)
    for i in range(14):
        a=i*pi/7
        pipe(gold,(s*.293+.05*cos(a),4.77+.07*sin(a),.018),(s*.293+.05*cos(a+.45),4.77+.07*sin(a+.45),.018),.008,n=5)
    # Almond eyes with raised outer corners, dark lash line and warm irises.
    def eye(x,y,z):
        return (s*x,4.975+y,z-.43*(x-.113))
    for col,w,h,z in [(ink,.081,.043,.237),('ffedd7',.073,.033,.242)]:
        pts=[]
        for i in range(11):
            a=i/5-1
            pts.append((*eye(.116+w*a,.012*a+(.005 if col==ink else 0),z-.01*a*a),h*(1.015-a*a)**.72,.012))
        sweep(col,pts,10,(s,0,0))
    for col,w,z in [('49211c',.033,.257),('bb6424',.025,.262),(ink,.018,.267)]:
        orb(col,*eye(.116,0,z+.003),w,w*1.08,.009)
    orb(ivory,*eye(.116+s*.009,.012,.282),.008,.008,.006,8,4)
    cord(ink,[eye(.048,.014,.247),eye(.10,.044,.248),eye(.16,.042,.244),eye(.21,.045,.217)],.007)
    sweep(hair,[(*eye(x,y+(s+1)*.006,z),h,.01) for x,y,z,h in [
        (.043,.087,.24,.011),(.086,.098,.253,.023),(.154,.12,.246,.018),(.208,.091,.215,.004)]],8,(s,0,0))
    for i in range(6):
        x=.078+i*.021
        orb('8e4333',s*x,4.907+rng.uniform(-.02,.01),.01+.254*math.sqrt(1-(x/.267)**2),.005,.005,.005,6,3)
loft(skin,[(4.838,.035,.021,0,.252),(4.863,.054,.041,0,.261),(4.89,.038,.044,0,.267),(4.99,.022,.019,0,.252)],12)
for s in [-1,1]:orb('803729',.032*s,4.852,.288,.012,.005,.005,8,4)
orb('cc5f54',.003,4.777,.259,.07,.024,.016)
sweep(lip,[(x,4.795+y,.263-.015*(x/.102)**2,h,.009) for x,y,h in [
    (-.095,.01,.003),(-.036,.006,.015),(0,.003,.011),(.032,.009,.015),(.101,.022,.002)]],8,(1,0,0))
cord('50212b',[(-.084,4.8,.256),(-.012,4.785,.274),(.056,4.794,.268),(.101,4.816,.247)],.004)
# High side puff with copper streaks, shaved temples and two loose locks.
orb(hair,0,5.174,-.094,.324,.307,.297,20,11)
for i in range(18):
    a=2*pi*i/18
    orb(curl if i%4==0 else hair,.255*cos(a),5.24+.092*sin(a),-.065+.242*sin(a),.091,.131,.091,10,6)
orb(aqua,-.114,5.421,-.155,.24,.097,.225)
for i in range(38):
    a=2.4*i
    r=.265*math.sqrt(i/38)
    orb(rng.choice([hair,hair,curl,curl,'693632']),-.152+r*cos(a),5.54+.15*(1-r/.265)+rng.uniform(-.05,.05),-.153+r*sin(a),.12,.117,.123,10,6)
for s in [-1,1]:
    cord(curl,[(s*.17,5.29,.194),(s*.251,5.15,.161),(s*.249,5.006,.132),(s*.232,4.926,.148)],.03)
    cord(copper,[(s*.18,5.30,.22),(s*.247,5.15,.196),(s*.243,5.01,.158)],.009)
    for col,w,h,d,z in [(ink,.162,.109,.052,.203),(gold,.148,.096,.043,.229),(deep,.133,.079,.04,.244)]:
        orb(col,s*.139,5.232,z,w,h,d,16,8)
    cord(mint,[(s*.228,5.253,.274),(s*.186,5.278,.277),(s*.13,5.282,.276)],.009)
pipe(gold,(-.03,5.226,.267),(.03,5.226,.267),.021)
group('Waist')
orb(skin,0,4.52,0,.172,.31,.17)
loft(black,[(2.91,.411,.283,0,0),(3.22,.342,.237,0,0),(3.49,.37,.247,0,0),(3.9,.47,.304,0,.045),(4.22,.527,.245,0,0),(4.34,.31,.19,0,0)])
loft(coat,[(3.39,.398,.281,0,0),(3.45,.49,.32,0,-.013),(3.58,.46,.32,0,0),(3.92,.563,.37,0,.023),(4.17,.617,.319,0,0),(4.31,.514,.294,0,0),(4.39,.29,.232,0,0)])
for y,w,d,col in [(3.38,.42,.3,rust),(3.408,.426,.31,black),(3.466,.45,.32,black),(3.442,.449,.324,ivory)]:
    pipe(col,(0,y,0),(0,y+.024,0),w,d,24)
for s in (-1,1):
    cord(ivory,[(s*.49,4.21,.198),(s*.356,4.145,.284),(s*.142,4.022,.388)],.044)
    cord(rust,[(s*.48,4.11,.225),(s*.36,4.056,.304),(s*.197,3.966,.375)],.015)
    cord(orange,[(s*.426,3.62,.145),(s*.35,3.57,.211),(s*.256,3.537,.259)],.021)
cord(black,[(0,3.465,.313),(0,3.92,.394),(0,4.256,.309)],.021)
cord(gold,[(0,3.465,.335),(0,3.92,.418),(0,4.256,.335)],.006)
# Diagonal woven dispatch sling, brass slider and route tabs.
strap=[(-.51,3.18,.103),(-.384,3.382,.201),(-.226,3.619,.323),(.061,3.906,.429),(.35,4.19,.315),(.428,4.329,.104)]
cord(black,strap,.068,10)
cord(slate,[(x,y,z+.064) for x,y,z in strap],.018)
for i in range(3):pipe(gold,(-.19+i*.034,3.748+i*.034,.428),(-.103+i*.034,3.662+i*.034,.428),.015)
orb(black,-.491,3.07,.154,.253,.241,.124)
orb(deep,-.491,3.07,.193,.231,.216,.121)
orb(aqua,-.491,3.142,.232,.226,.122,.098)
pipe(gold,(-.492,3.003,.32),(-.492,3.129,.32),.036,.016)
# High folding scarf and streaming tails.
for y,w,h,d,x,z,col in [(4.31,.442,.165,.357,0,0,deep),(4.395,.398,.146,.342,-.037,.044,aqua),(4.486,.367,.111,.287,.012,0,'10a59a')]:
    orb(col,x,y,z,w,h,d,22,9)
cord(mint,[(-.33,4.444,.195),(-.211,4.405,.331),(.056,4.355,.377),(.238,4.387,.292)],.013)
for j in range(2):
    sweep([deep,aqua][j],[(x,y-j*.1,z,.122,.046) for x,y,z in [(-.221,4.429,-.188),(-.655,4.324,-.324),(-.94,4.141,-.377),(-1.22+j*.21,4.19-j*.18,-.422),(-1.37+j*.28,4.082-j*.3,-.513)]],9,(-1,-.28,0))
for s,name in [(-1,'RightShoulder'),(1,'LeftShoulder')]:
    group(name)
    elbow=(s*(.746 if s<0 else .914),3.49,-.01 if s<0 else -.082)
    wrist=(-.776,2.882,.19) if s<0 else (.607,3.014,.134)
    shoulder=(s*.577,4.099,0)
    def seg(a,b,profile):
        a,b=np.array(a),np.array(b)
        for col,rows in profile:
            sweep(col,[(*(a+(b-a)*t),w,w*.966) for t,w in rows],14,b-a)
    seg(shoulder,elbow,[(coat,[(-.329,.036),(-.24,.167),(-.06,.228),(.24,.244),(.65,.2),(.85,.214),(1,.177)]),
        (ivory,[(.24,.248),(.4,.237)]),(rust,[(.42,.235),(.457,.23)]),(orange,[(.71,.211),(.8,.218),(.89,.207)])])
    orb(rust,*elbow,.187,.178,.182)
    group(name.replace("Shoulder","Elbow"))
    seg(elbow,wrist,[(skin,[(0,.149),(.39,.141),(.99,.096)]),(coat,[(-.04,.178),(.08,.205),(.209,.182),(.26,.168)]),
        (ivory,[(.217,.184),(.328,.174)]),(black,[(.687,.134),(.974,.119)]),(aqua,[(.747,.139),(.825,.134)]),(gold,[(.894,.127),(.935,.125)])])
    if s<0:
        forearm=name.replace("Shoulder","Elbow")
        v,f,c=groups[name].values()
        orb(black,-.637,3.97,.228,.125,.133,.035)
        for j in range(3):pipe(gold,(-.72+j*.017,3.925+j*.042,.264),(-.596+j*.015,3.948+j*.042,.264),.012)
        v,f,c=groups[forearm].values()
    x,y,z=wrist
    orb(black,x-.05,y-.092,z+.038,.096,.156,.121)
    for i in range(4):
        a=z-.038+.048*i
        dx=.035 if s<0 else -.055
        cord(black,[(x-.056,y-.137,a),(x-.056+dx,y-.227+.01*i,a+.008),(x-.056+dx*2,y-.243+.01*i,a+.017)],.031)
        orb(black,x-.056+dx*2,y-.243+.01*i,a+.017,.032,.031,.031,7,4)
    pipe(black,(x-.026,y-.033,z+.119),(x-.106,y-.137,z+.157),.039)
group('Root')
orb(blue,0,2.873,0,.495,.332,.309,20,9)
pipe(black,(0,2.971,0),(0,3.105,0),.476,.327,24)
pipe(gold,(-.104,3.035,.328),(.097,3.035,.328),.059,.024)
for s in [-1,1]:
    def leg(y):
        return (s*.261+(2.86-y)*(.054 if s<0 else .13),y,(2.86-y)*(.051 if s<0 else -.054))
    def pants(col,rows):
        sweep(col,[(*leg(y),r,r*d) for y,r,d in rows],16)
    pants(blue,[(.48,.142,1),(.67,.182,1.04),(.8,.21,1.09),(1.2,.191,1.14),(1.42,.22,1.08),(1.49,.211,1.14),(1.59,.236,1.087),(1.748,.223,1.06),(2.09,.255,1.11),(2.47,.279,1.09),(2.755,.262,1.08),(2.902,.212,1.12)])
    for y,r in [(1.48,.213),(1.61,.232),(.76,.205),(.87,.211)]:
        pants(slate,[(y-.033,r,1.06),(y,r+.008,1.09),(y+.035,r-.002,1.07)])
    # Outer seam and stitched route markers.
    seam=[]
    for y,r in [(.9,.192),(1.2,.19),(1.59,.231),(1.75,.22),(1.95,.244)]:
        x,_,z=leg(y)
        seam.append((x+s*r*.82,y,z+r*.64))
    cord(ink,seam,.018)
    for j in range(3):
        x,y,z=leg(1.11+j*.055)
        pipe(aqua if s<0 else orange,(x+s*.083,y,z+.204),(x+s*.154,y+.026,z+.144),.013)
    pants(black,[(1.94,.253,1.13),(2.038,.262,1.124)])
    x,y,z=leg(2.257)
    orb(slate,x+s*.19,y,z+.087,.14,.258,.174)
    orb(blue,x+s*.195,y+.124,z+.116,.147,.122,.174)
    pipe(orange if s>0 else aqua,(x+s*.2,y-.016,z+.291),(x+s*.2,y+.151,z+.291),.031,.016)
    pants(black,[(.205,.204,1.14),(.48,.205,1.125),(.61,.172,1)])
    pants(coat,[(.52,.203,1.14),(.599,.194,1.114)])
    x,y,z=leg(.2)
    for col,rows in [(black,[(.015,.204,.374),(.068,.224,.395)]),(ivory,[(.06,.223,.397),(.139,.225,.392)]),(ink,[(.139,.224,.391),(.25,.213,.367),(.36,.194,.232)])]:
        sweep(col,[(x+s*.032,h,z+.152 if h<.3 else z+.063,w,d) for h,w,d in rows],18)
    for j in range(3):
        pipe(orange,(x-.087,.371+j*.053,z+.275-j*.04),(x+.117,.371+j*.053,z+.275-j*.04),.019)
raw=json.dumps(groups,separators=(',',':')).encode()
for key,g in groups.items():
    print(key,len(g['v']),len(g['f'])//3)
    assert len(g['f'])<60000
encoded=base64.b64encode(zstandard.ZstdCompressor(level=15).compress(raw)).decode()
print(len(encoded))
assert len(encoded)<200000,len(encoded)
(root/'src/client/Frontend/CourierData.luau').write_text('-- Generated by tools/courier/model.py\nreturn "'+encoded+'"\n')
Path(__import__('sys').argv[1]).write_bytes(raw)
