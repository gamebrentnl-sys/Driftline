from pathlib import Path
import zstandard,base64,json
for name,mesh in json.loads(Path('assets/models/range/geometry.json').read_text()).items():
 data=json.dumps(mesh,separators=(',',':')).encode()
 s=base64.b64encode(zstandard.ZstdCompressor(level=7).compress(data)).decode()
 assert len(s)<180000
 Path('src/server/Range/Art/'+name+'.luau').write_text('-- Generated with tools/range/pack.py\nreturn "'+s+'"\n')
