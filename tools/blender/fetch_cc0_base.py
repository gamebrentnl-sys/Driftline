"""
fetch_cc0_base.py - fetches the CC0 anatomical base (MakeHuman / MPFB2 data)
that tools/blender/human_base.py builds hands and bodies from.

    python -I tools/blender/fetch_cc0_base.py            # clone or verify
    python -I tools/blender/fetch_cc0_base.py --check    # verify only, exit 1 if missing

What it does
    1. Clones https://github.com/makehumancommunity/mpfb2 into
       tools/blender/.cache/mpfb2 (git-ignored) and checks out the pinned commit.
       makehumancommunity.org download hosts are blocked in the build container;
       GitHub works.
    2. Checks that LICENSE.ASSETS.md says "CC0" and that the files the pipeline
       reads exist. The assets (base mesh, rigs, weights, targets) are CC0 1.0:
       no attribution required. Driftline credits them anyway in
       docs/characters/ART_BIBLE.md and docs/characters/HUMAN_BASE.md.

Nothing from the clone is committed. Only derived meshes (FBX) are.
No bpy needed; standard library only.
"""

import argparse
import os
import subprocess
import sys

REPO_URL = "https://github.com/makehumancommunity/mpfb2"
PINNED_COMMIT = "0bf1118c5918b60c6f86c7ad7f05fa3cf1012613"
HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, ".cache", "mpfb2")
DATA_SUBDIR = os.path.join("src", "mpfb", "data")

REQUIRED = [
    "3dobjs/base.obj",
    "rigs/standard/rig.game_engine.json",
    "rigs/standard/weights.game_engine.json",
    "targets/macrodetails/macro.json",
    "targets/target.json",
]


def data_dir(root=CACHE):
    return os.path.join(root, DATA_SUBDIR)


def _git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def verify(root=CACHE):
    """Return a list of problems (empty when the clone is usable)."""
    problems = []
    licence = os.path.join(root, "LICENSE.ASSETS.md")
    if not os.path.isfile(licence):
        return [f"missing {licence}"]
    with open(licence, encoding="utf-8") as f:
        if "CC0" not in f.read():
            problems.append("LICENSE.ASSETS.md does not mention CC0: stop and review the licence")
    for rel in REQUIRED:
        if not os.path.isfile(os.path.join(data_dir(root), rel)):
            problems.append(f"missing data file {rel}")
    try:
        head = _git("rev-parse", "HEAD", cwd=root)
        if head != PINNED_COMMIT:
            problems.append(f"clone is at {head}, expected {PINNED_COMMIT}")
    except (subprocess.CalledProcessError, FileNotFoundError) as err:
        problems.append(f"cannot read git HEAD: {err}")
    return problems


def fetch(root=CACHE):
    if not os.path.isdir(os.path.join(root, ".git")):
        os.makedirs(os.path.dirname(root), exist_ok=True)
        print(f"Cloning {REPO_URL} into {root} ...")
        subprocess.run(["git", "clone", "--quiet", REPO_URL, root], check=True)
    head = _git("rev-parse", "HEAD", cwd=root)
    if head != PINNED_COMMIT:
        try:
            _git("checkout", "--quiet", PINNED_COMMIT, cwd=root)
        except subprocess.CalledProcessError:
            _git("fetch", "--quiet", "origin", PINNED_COMMIT, cwd=root)
            _git("checkout", "--quiet", PINNED_COMMIT, cwd=root)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--check", action="store_true", help="verify only, do not clone")
    parser.add_argument("--root", default=CACHE, help="clone location (default: tools/blender/.cache/mpfb2)")
    args = parser.parse_args(argv)
    if not args.check:
        fetch(args.root)
    problems = verify(args.root)
    if problems:
        for p in problems:
            print("ERROR:", p)
        return 1
    print(f"OK: MPFB2 CC0 assets at {data_dir(args.root)} (commit {PINNED_COMMIT[:8]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
