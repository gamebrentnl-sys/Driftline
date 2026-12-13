#!/usr/bin/env python3
"""
selftest.py - runs the weapon pipeline v2 unit tests without pytest or bpy
(only numpy + Pillow). Used by CI and by builders before a PR:

    python -m pip install numpy pillow
    python tools/blender/selftest.py
"""

import os
import sys
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
TESTS = os.path.join(HERE, "..", "..", "tests", "blender")
sys.path.insert(0, HERE)
sys.path.insert(0, TESTS)


def main():
    import test_texture_composer as suite

    names = [n for n in dir(suite) if n.startswith("test_")]
    failed = 0
    for name in names:
        t0 = time.time()
        try:
            getattr(suite, name)()
            print(f"PASS  {name}  ({time.time() - t0:.2f}s)")
        except Exception:  # noqa: BLE001 - report every failure
            failed += 1
            print(f"FAIL  {name}")
            traceback.print_exc()
    print(f"{len(names) - failed}/{len(names)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
