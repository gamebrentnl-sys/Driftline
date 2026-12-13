"""Generate a tileable 4 x 3 trim atlas with authored material response."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import json
out=Path('assets/models/lock')
# Color, perceptual roughness, metallic, relief
finishes=[
('Harbour enamel','38535b',.48,0,0),('Porcelain coating','c4b998',.44,0,0),
('Brushed alloy','9c9b90',.34,1,1),('Anodized','39414b',.42,1,1),
('Oxide steel','765c45',.68,.74,2),('Polymer','33383d',.62,0,0),
('Seal','171c20',.88,0,0),('Canvas','2e4054',.85,0,3),
('Concrete','837f73',.84,0,2),('Tread','545e61',.57,.48,4),
('Smoked insert','213844',.19,0,0),('Ceramic indicator','f6d79d',.32,0,0),
('Safety lacquer','cd5127',.47,0,0),('Primer','873629',.65,0,0),
('Marine yellow','e3a73b',.5,0,0),('Drain','252e35',.74,.35,4)]
n=256
maps={k:Image.new(mode,(n*4,n*4)) for k,mode in zip(['Color','Normal','Roughness','Metalness','Emission'],['RGB','RGB','L','L','L'])}
y,x=np.mgrid[:n,:n]
scan=np.array(Image.open(out/'blue_metal_plate_diff_1k.jpg').convert('L').resize((256,256)),dtype=float)
scan=np.clip((scan-scan.mean())/max(scan.std(),1),-2,2)
for i,(name,col,r,m,kind) in enumerate(finishes):
 h=np.zeros_like(x,dtype=float)
 if kind==1: h=.009*np.sin(y*np.pi/2)+.004*np.sin(y*np.pi/4)
 if kind==2: h=.11*np.cos(x*np.pi/8)*np.cos(y*np.pi/4)
 if kind==3: h=.25*np.sin((x+y)*np.pi/4)*np.cos((y-x)*np.pi/8)
 if kind==4:
  dx=x%16-8;dy=y%16-8
  dy=np.where((x//16+y//16)%2,dy,-dy)
  h=np.clip((5.5-np.maximum(abs(dx+dy)*.64,abs(dx-dy)*2.1))/2,0,1)*.39
 ny,nx=np.gradient(h)
 normal=np.stack([-nx,ny,np.ones_like(h)],2)
 normal/=np.linalg.norm(normal,axis=2,keepdims=True)
 color=np.array(list(bytes.fromhex(col)))*(1+.09*h[:,:,None])
 if i in (0,1,2,3,5,9,12,13,14):
  color*=1+.105*scan[:,:,None]
  r=r+.045*scan
 for key,data in zip(maps,[color,(normal+1)*127.5,(r-h*.06)*255,h*0+m*255,h*0+255*(i==11)]):
  maps[key].paste(Image.fromarray(np.uint8(np.clip(data+.5,0,255))),(i%4*n,i//4*n))
# Local panel UV blocks, with directional weathering at the bottom seam.
for i,caption in [(7,'K9'),(8,'01'),(10,'AIR')]:
 ox=i%4*n;oy=i//4*n
 chip=Image.new('RGB',(n,n),'#37464a')
 d=ImageDraw.Draw(chip)
 def lettering(x,y,value,size,c):
  d.text((x,y),value,font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',size),fill=c)
 d.rectangle((15,18,241,21),fill='#b5aa8b')
 d.rectangle((16,30,89,48),fill='#d79933')
 lettering(19,31,'KELVIN',13,'#17222a')
 if i==7:
  lettering(11,54,'K9',83,'#d7cdb5')
  lettering(18,146,'SERVICE',18,'#c7c3ab')
  for j in range(5): d.line((166+13*j,151,174+13*j,132),fill='#b39957',width=6)
 elif i==8:
  lettering(18,74,'A1',69,'#d6ccac')
  lettering(14,167,'LIFT',32,'#d1a353')
 else:
  lettering(17,63,'AIR',79,'#cdc7b6')
  lettering(20,159,'RETURN',22,'#daa957')
 d.rectangle((15,218,241,223),fill='#171d21')
 arr=np.array(chip,dtype=float)*np.clip(1+.10*scan-.25*(y/255)**6,0,1.3)[:,:,None]
 maps['Color'].paste(Image.fromarray(arr.astype('uint8')),(ox,oy))
 maps['Roughness'].paste(134,(ox,oy,ox+n,oy+n))
 maps['Metalness'].paste(0,(ox,oy,ox+n,oy+n))
 maps['Normal'].paste((128,128,255),(ox,oy,ox+n,oy+n))
for k,img in maps.items():img.save(out/(k+'.png'))
(out/'finishes.json').write_text(json.dumps(finishes,indent=2))

