"""Pack the Blender glove export. Pass a second directory to verify place streams."""
import base64
from pathlib import Path
import sys
import zstandard
from PIL import Image

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "tools/finish"))
from atlas import pack

dest = root / "src/client/Gunplay/GloveMaps"
dest.mkdir(exist_ok=True)
manifest = {}
for key in ("Color", "Normal", "Metalness", "Roughness"):
    image = Image.open(Path(sys.argv[1]) / (key + ".png"))
    assert image.size == (1024, 1024)
    pixels = image.convert("RGBA").tobytes()
    if len(sys.argv) > 2:
        stream = (Path(sys.argv[2]) / (key + ".b64")).read_bytes()
        assert zstandard.ZstdDecompressor().decompress(base64.b64decode(stream)) == pixels
        print(key, "verified")
    else:
        manifest[key] = pack(key, pixels, dest)
if manifest:
    lines = [f"    {k} = {n}," for k, n in manifest.items()]
    (dest / "Index.luau").write_text(chr(10).join(["return {", *lines, "}", ""]))
