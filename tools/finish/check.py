"""Cross-check shipped texture payloads and geometry against the offline scene inputs."""
from pathlib import Path
import base64, json, sys, zstandard
from PIL import Image
root=Path(__file__).resolve().parents[2]/'assets/models/finish'
streams=Path(sys.argv[1])
for name in ('Normal','Color','Roughness','Metalness','Kestrel','Wisp','Breaker'):
    data=zstandard.ZstdDecompressor().decompress(base64.b64decode((streams/(name+'.b64')).read_bytes(),validate=True))
    raw=root/(name+'.json')
    if raw.exists():
        assert raw.read_bytes()==data
        groups=json.loads(data)
        assert all(0<min(g['u'])<=max(g['u'])<32768 for g in groups)
        print(name,len(groups),'batches',sum(len(g['f'])//3 for g in groups),'triangles')
    else:
        with Image.open(root/(name+'.png')) as im:
            assert im.mode=='RGBA' and im.size==(1024,1024) and im.tobytes()==data
        print(name,len(data),'matching RGBA bytes')
