"""
publish_renders.py - copy a weapon's review renders (PNG, next to the FBX) into
assets/renders/weapons/ as compact JPGs for the repo and the docs.

    python tools/blender/publish_renders.py Kestrel Wisp Breaker
"""

import glob
import os
import sys

from PIL import Image

SRC = "assets/models"
DST = "assets/renders/weapons"


def main(names):
    os.makedirs(DST, exist_ok=True)
    for name in names:
        for path in sorted(glob.glob(os.path.join(SRC, name + "_*.png"))):
            out = os.path.join(DST, os.path.splitext(os.path.basename(path))[0] + ".jpg")
            Image.open(path).convert("RGB").save(out, quality=88)
            print(out)


if __name__ == "__main__":
    main(sys.argv[1:])
