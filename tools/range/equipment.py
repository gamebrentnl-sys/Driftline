"""Blender 5.2. Shared Driftline trim atlas. Face normal towards -Y."""
import sys
sys.path.insert(0,'tools/lock')
import profiles as p
from profiles import plate,prism,disc,finish,b,Path,json,cos,sin,pi
p.out=Path('assets/models/range').resolve()
p.texel=.27
p.center=0
# Trauma case. Split perimeter seal, corner shoes, recessed clasp and open handle.
plate(0,-.06,2.1,1.34,0,.92,6,.22,.07)
for side in [-1,1]:
 plate(0,-.06,2.13,1.38,side*.26,.44,1,.20,.06)
 for x in [-.81,.81]:
  plate(x,-.06,.22,1.34,side*.47,.11,13,.08,.025)
  for z in [-.55,.43]:disc(x,z,.044,side*.53,.018,2,10)
 plate(0,.625,.18,.38,side*.4,.12,3,.04,.018)
plate(0,-.06,1.2,.86,-.5,.05,13,.14,.012)
for w,h in [(.15,.55),(.55,.15)]:plate(0,-.06,w,h,-.535,.023,1,.016,.005)
for x in [-.43,.43]:plate(x,.71,.14,.32,0,.23,3,.03)
plate(0,.89,.98,.14,0,.22,5,.06)
case=finish('Medic')
# Ceramic capacitor with exposed gauge, compression bands and recessed terminal.
def ring(z,r,h,k,n=24):
 prism([(r*cos(i*2*pi/n),r*sin(i*2*pi/n)) for i in range(n)],z,h,k,.013,True)
ring(0,.51,1.52,0)
for side in [-1,1]:
 ring(side*.59,.54,.11,2)
 ring(side*.74,.56,.18,5,12)
 ring(side*.845,.45,.05,6)
 ring(side*.883,.27,.04,3,12)
for side in [-1,1]:
 plate(.36*side,0,.09,1.06,-.37,.11,1,.03,.01)
plate(0,0,.38,.94,-.5,.08,6,.09,.015)
for j in range(4):plate(0,.29-j*.186,.20,.105,-.545,.025,11 if j<3 else 14,.018,.006)
cell=finish('Flux')
# Soft pack, folded lid, side pockets and adjustable webbing.
plate(0,0,1.68,2.04,0,.8,0,.35,.13)
plate(0,-.38,1.36,.98,-.49,.39,5,.19,.09)
plate(0,.56,1.61,.71,-.43,.31,0,.21,.08)
for s in [-1,1]:
 plate(.87*s,-.22,.33,1.22,0,.68,5,.14,.09)
 plate(.43*s,.27,.13,1.27,-.67,.075,6,.03,.014)
 plate(.43*s,.1,.23,.27,-.74,.095,3,.04,.018)
 plate(.43*s,.09,.14,.05,-.8,.03,2,.01,.004)
for z in [-.64,-.42,-.2]:plate(0,z,.62,.086,-.71,.05,0,.015,.01)
pack=finish('Porter')
# Segmented training vest with shaped shoulders and overlapping bib.
outline=[(-.88,-1),(.88,-1),(1,.32),(.68,.56),(.67,1.05),(.34,1.09),(.22,.74),(-.22,.74),(-.34,1.09),(-.67,1.05),(-.68,.56),(-1,.32)]
prism(outline,0,.62,5,.06)
for s in [-1,1]:
 plate(.54*s,.85,.23,.48,-.34,.14,0,.05,.024)
 plate(.54*s,.88,.25,.115,-.42,.05,2,.01,.01)
 for i in range(3):plate(.78*s,-.82+i*.26,.39,.2,-.34,.15,6,.035,.02)
prism([(-.61,.45),(.61,.45),(.77,.15),(.53,-.42),(0,-.55),(-.53,-.42),(-.77,.15)],-.39,.18,3,.034)
for i in range(2):plate(0,-.6-i*.22,1.09,.195,-.39,.19,0,.05,.016)
plate(0,.18,.51,.106,-.51,.045,14,.01,.008)
vest=finish('ShellVest')
for o,x in zip([case,cell,pack,vest],[-3.6,-1.2,1.2,3.6]):o.location.x=x
b.ops.file.pack_all()
b.ops.wm.save_as_mainfile(filepath=str(p.out/'FieldStore.blend'))
(p.out/'geometry.json').write_text(json.dumps(p.data,separators=(',',':')))
