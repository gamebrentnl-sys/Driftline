"""Original repeatable 512 px PBR material studies. No source images."""
from pathlib import Path
import numpy as np
from PIL import Image
import sys
dest=Path(sys.argv[1])
dest.mkdir(exist_ok=True,parents=True)
y,x=np.mgrid[:512,:512]*np.pi/256
rng=np.random.default_rng(411)
for name,rgb,r,m in [('Ripstop','18273b',.77,0),('Yoke','b17a2b',.71,0),('Shell','39424b',.44,0),('Titanium','9a9fa3',.31,.96),('Gasket','202328',.84,0),('Webbing','292e36',.74,0),('Ceramic','57616b',.39,0),('Optic','3996a6',.22,.14),('Hide','373337',.54,0),('Lining','273854',.81,0)]:
    grain=rng.normal(size=x.shape)
    twill=np.sin((x+y)*118)*np.cos((y-x)*28)
    rib=np.cos(x*112)*np.sin(y*106)
    grid=np.maximum(np.cos(14*x),np.cos(14*y))**32
    if name in ('Ripstop','Yoke','Lining'):h=.19*twill+.12*rib+.14*grid+.028*grain
    elif name=='Webbing':h=.23*np.sin(95*y)+.18*rib
    elif name=='Titanium':h=.047*rng.normal(size=(512,1))+.014*grain
    elif name=='Hide':h=.064*grain+.053*np.sin(24*x+np.sin(17*y))*np.cos(31*y)
    else:h=.028*grain
    ny,nx=np.gradient(h)
    normal=np.stack([-nx,ny,np.ones_like(h)],axis=-1)
    normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    for channel,a in [('Color',np.array(list(bytes.fromhex(rgb)))*(1+h[:,:,None]*.37)),('Normal',(normal+1)*127.5),('Metalness',np.full_like(x,255*m)),('Roughness',255*(r+h*.19))]:
        Image.fromarray(np.uint8(a.clip(0,255))).save(dest/(name+'_'+channel+'.png'))
