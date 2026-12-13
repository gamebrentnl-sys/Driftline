"""
Viewmodel framing check (spec 10, H3): emulates Viewmodel.luau's hip pose and FOV
compensation on the real FBX meshes and reports screen coverage.

  python tools/blender/viewmodel_framing.py [--dump tests/fixtures/KestrelFraming.json]
      [--hip 0.95 -0.31 -1.10] [--rot 1 3 -3]

Needs bpy (uv venv -p 3.11; uv pip install bpy numpy). Reads assets/models/Kestrel.fbx and
KestrelArmsV3.fbx, puts every vertex into the weapon design space with the Marker_Root/Front/Top
cubes (exactly as ImportedViewmodel/SkinnedArms do), then for FOV 70/80/90/100 applies

  scale s = tan(Fw/2)/tan(Fv/2) about Pivot, hip offset (x s + (s-1) px, y s + (s-1) py, z),
  camera projection with Fw (vertical, 16:9)

and rasterises the triangles on a 192x108 mask. Prints silhouette coverage (the "alpha"
number the spec's targets were written for), the box-hull coverage of ViewmodelDebug and
where the muzzle and the support hand land. --dump writes the box corners and bone
positions the Lune framing test uses (tests/specs/Framing.spec.luau).
"""

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np

try:
    import bpy
    from mathutils import Matrix, Vector
except ImportError:  # pragma: no cover
    sys.exit("needs bpy: uv venv -p 3.11 && uv pip install bpy numpy")

ROOT = Path(__file__).resolve().parents[2]
PIVOT = np.array([0.0, -0.25, -0.9])
ASPECT = 16 / 9
REFERENCE = 70.0


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(path))
    markers, meshes = {}, []
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        center = np.array(obj.matrix_world @ Vector(sum((Vector(c) for c in obj.bound_box), Vector()) / 8))
        if obj.name.startswith("Marker_"):
            markers[obj.name[7:]] = center
        else:
            meshes.append(obj)
    root, front, top = markers["Root"], markers["Front"], markers["Top"]
    unit = np.linalg.norm(front - root)
    back = (root - front) / unit
    up = (top - root) / np.linalg.norm(top - root)
    right = np.cross(up, back)
    right /= np.linalg.norm(right)
    up = np.cross(back, right)
    basis = np.stack([right, up, back])  # rows: design axes in file space

    def design(points):
        return ((np.asarray(points) - root) @ basis.T) / unit

    tris, boxes = [], []
    dg = bpy.context.evaluated_depsgraph_get()
    for obj in meshes:
        ev = obj.evaluated_get(dg)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        verts = np.array([tuple(obj.matrix_world @ v.co) for v in mesh.vertices])
        if len(verts) == 0:
            ev.to_mesh_clear()
            continue
        d = design(verts)
        for t in mesh.loop_triangles:
            tris.append(d[list(t.vertices)])
        lo, hi = d.min(axis=0), d.max(axis=0)
        boxes.append((obj.name, lo, hi))
        ev.to_mesh_clear()
    marks = {k: design([v])[0] for k, v in markers.items()}
    bones = {}
    for obj in bpy.data.objects:
        if obj.type == "ARMATURE":
            for b in obj.data.bones:
                bones[b.name] = design([np.array(obj.matrix_world @ b.head_local)])[0]
    return np.array(tris), boxes, marks, bones


def rot(pitch, yaw, roll):
    # CFrame.Angles(rx, ry, rz) = Rz * Ry * Rx applied as Roblox does (XYZ -> R = Rx*Ry*Rz).
    rx, ry, rz = map(math.radians, (pitch, yaw, roll))
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    RX = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    RY = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    RZ = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return RX @ RY @ RZ


def to_camera(points, fov, hip, hip_rot, compensate=True):
    s = math.tan(math.radians(fov) / 2) / math.tan(math.radians(REFERENCE) / 2) if compensate else 1.0
    mapped = PIVOT + (np.asarray(points) - PIVOT) * s
    off = np.array([hip[0] * s + (s - 1) * PIVOT[0], hip[1] * s + (s - 1) * PIVOT[1], hip[2]])
    return mapped @ rot(*hip_rot).T + off, s


def project(cam, fov):
    t = math.tan(math.radians(fov) / 2)
    z = -cam[..., 2]
    x = 0.5 + cam[..., 0] / (z * t * ASPECT) * 0.5
    y = 0.5 - cam[..., 1] / (z * t) * 0.5
    return np.stack([x, y], axis=-1), z


def clip_near(cam_tris, near=0.05):
    """Clip camera-space triangles (n,3,3) against the plane z = -near; returns triangles."""
    out = []
    for tri in cam_tris:
        depth = -tri[:, 2]
        keep = depth >= near
        if keep.all():
            out.append(tri)
            continue
        if not keep.any():
            continue
        poly = []
        for i in range(3):
            a, b = tri[i], tri[(i + 1) % 3]
            da, db = depth[i] - near, depth[(i + 1) % 3] - near
            if da >= 0:
                poly.append(a)
            if (da >= 0) != (db >= 0):
                t = da / (da - db)
                poly.append(a + (b - a) * t)
        for i in range(1, len(poly) - 1):
            out.append(np.array([poly[0], poly[i], poly[i + 1]]))
    return np.array(out)


def raster(tris2d, w=192, h=108):
    mask = np.zeros((h, w), bool)
    ys, xs = np.mgrid[0:h, 0:w]
    px = (xs + 0.5) / w
    py = (ys + 0.5) / h
    for tri in tris2d:
        mnx, mxx = tri[:, 0].min(), tri[:, 0].max()
        mny, mxy = tri[:, 1].min(), tri[:, 1].max()
        if mxx < 0 or mxy < 0 or mnx > 1 or mny > 1:
            continue
        x0, x1 = max(int(mnx * w) - 1, 0), min(int(mxx * w) + 2, w)
        y0, y1 = max(int(mny * h) - 1, 0), min(int(mxy * h) + 2, h)
        if x1 <= x0 or y1 <= y0:
            continue
        sx, sy = px[y0:y1, x0:x1], py[y0:y1, x0:x1]
        (ax, ay), (bx, by), (cx, cy) = tri
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12:
            continue
        l1 = ((by - cy) * (sx - cx) + (cx - bx) * (sy - cy)) / d
        l2 = ((cy - ay) * (sx - cx) + (ax - cx) * (sy - cy)) / d
        inside = (l1 >= 0) & (l2 >= 0) & (1 - l1 - l2 >= 0)
        mask[y0:y1, x0:x1] |= inside
    return mask


def hull_fraction(sets, cols=96, rows=54):
    def hull(pts):
        pts = sorted(map(tuple, pts))
        if len(pts) < 3:
            return pts

        def cross(o, a, b):
            return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

        lo, up = [], []
        for p in pts:
            while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
                lo.pop()
            lo.append(p)
        for p in reversed(pts):
            while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0:
                up.pop()
            up.append(p)
        return lo[:-1] + up[:-1]

    filled = np.zeros((rows, cols), bool)
    ys, xs = np.mgrid[0:rows, 0:cols]
    px, py = (xs + 0.5) / cols, (ys + 0.5) / rows
    for s in sets:
        h = hull(s)
        if len(h) < 3:
            continue
        ok = np.ones_like(filled)
        for i in range(len(h)):
            a, b = h[i], h[(i + 1) % len(h)]
            ok &= (b[0] - a[0]) * (py - a[1]) - (b[1] - a[1]) * (px - a[0]) >= 0
        filled |= ok
    return filled.mean()


def box_corners(lo, hi):
    return [np.array([x, y, z]) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--hip", nargs=3, type=float, default=[0.95, -0.31, -1.10])
    ap.add_argument("--rot", nargs=3, type=float, default=[1, 3, -3])
    ap.add_argument("--dump")
    args = ap.parse_args()

    gun_t, gun_boxes, gun_marks, _ = load(ROOT / "assets/models/Kestrel.fbx")
    arm_t, arm_boxes, arm_marks, arm_bones = load(ROOT / "assets/models/KestrelArmsV3.fbx")
    tris = np.concatenate([gun_t, arm_t])
    muzzle = gun_marks.get("Muzzle", np.array([0, 0.05, -2.15]))
    support = gun_marks.get("LeftHand", np.array([-0.02, -0.24, -1.34]))
    print(f"gun tris {len(gun_t)}, arm tris {len(arm_t)}, muzzle {muzzle.round(3)}, support {support.round(3)}")
    print(f"hip {args.hip} rot {args.rot}")
    for fov in (70, 80, 90, 100):
        cam, s = to_camera(tris.reshape(-1, 3), fov, args.hip, args.rot)
        clipped = clip_near(cam.reshape(-1, 3, 3))
        pts, _ = project(clipped, fov)
        sil = raster(pts).mean()
        sets = []
        for name, lo, hi in gun_boxes:
            c, _ = to_camera(np.array(box_corners(lo, hi)), fov, args.hip, args.rot)
            sets.append(project(c[c[:, 2] < -0.01], fov)[0])
        for name, p in arm_bones.items():
            c, _ = to_camera(np.array(box_corners(p - 0.08, p + 0.08)), fov, args.hip, args.rot)
            c = c[c[:, 2] < -0.01]
            if len(c):
                sets.append(project(c, fov)[0])
        hullcov = hull_fraction(sets)
        m, _ = project(to_camera(muzzle[None], fov, args.hip, args.rot)[0], fov)
        h, _ = project(to_camera(support[None], fov, args.hip, args.rot)[0], fov)
        print(
            f"FOV {fov:3d} s {s:.3f}: silhouette {sil * 100:5.1f} %  box-hull {hullcov * 100:5.1f} %  "
            f"muzzle x {m[0, 0] * 100:3.0f} y {m[0, 1] * 100:3.0f}  support x {h[0, 0] * 100:3.0f} y {h[0, 1] * 100:3.0f}"
        )
    if args.dump:
        data = {
            "gunBoxes": [[n, lo.tolist(), hi.tolist()] for n, lo, hi in gun_boxes],
            "armBones": {k: v.tolist() for k, v in arm_bones.items()},
            "muzzle": muzzle.tolist(),
            "support": support.tolist(),
        }
        Path(args.dump).write_text(json.dumps(data, separators=(",", ":")))
        print("wrote", args.dump)


main()
