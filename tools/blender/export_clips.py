"""
export_clips.py - Blender actions -> Luau clip data (spec 10, task H4, section 6.5).

Actions are named "<Clip>|<Track object>" (for example "Reload|rig", "Reload|Root"):

  rig            the arms armature: bone-local rotation_quaternion, relative to the bind pose
                 (this is Bone.Transform in Roblox; same convention as HandPoses.luau)
  Root           empty: the gun root offset in weapon design space (location + rotation)
  Mag, Charge    empties: group offsets (same space)
  LeftHand       empty: support palm target relative to the rest palm + hand rotation (for rigid arms)

Blender axes are converted back to the weapon design space (X right, Y up, -Z forward) for
Root/Mag/Charge. Bone tracks that never move are left out. The output is a Luau module
(see src/shared/Gunplay/ClipPlayer.luau for the format) sampled at --fps (default 30).

Standalone (an animator's .blend with such actions):
    python tools/blender/export_clips.py file.blend src/shared/Gunplay/Clips/Kestrel.luau
Called by clips_kestrel_ar.py for the scripted Kestrel AR clips.
"""

import os
import sys

import bpy
from mathutils import Matrix, Quaternion

FPS = 30
EMPTY_TRACKS = ("Root", "Mag", "Charge", "LeftHand")
# design -> Blender basis change (x, y, z) -> (x, -z, y), as a 3x3
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def _fcurves(action):
    """F-curves of an action (Blender 5 keeps them in layers/strips/channelbags)."""
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    curves = []
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                curves.extend(bag.fcurves)
    return curves


def _eval(action, data_path, index, frame):
    for fc in _fcurves(action):
        if fc.data_path == data_path and fc.array_index == index:
            return fc.evaluate(frame)
    return None


def _quat(action, path, frame):
    vals = [_eval(action, path, i, frame) for i in range(4)]
    if any(v is None for v in vals):
        return None
    q = Quaternion(vals)
    q.normalize()
    return q


def _vec(action, path, frame):
    vals = [_eval(action, path, i, frame) for i in range(3)]
    if any(v is None for v in vals):
        return None
    return tuple(vals)


def _num(v):
    text = f"{v:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def _design_rotation(q):
    """Blender-axes rotation quaternion -> design-axes quaternion (x, y, z, w)."""
    m = C.inverted() @ q.to_matrix() @ C
    d = m.to_quaternion()
    if d.w < 0:
        d.negate()
    return (d.x, d.y, d.z, d.w)


def _design_position(v):
    return (v[0], v[2], -v[1])


POS_TOL = 0.0004  # studs
ROT_TOL = 0.0004  # quaternion component error (about 0.05 degrees)


def _lerp(a, b, f, quat):
    if quat and sum(x * y for x, y in zip(a, b)) < 0:
        b = tuple(-x for x in b)
    v = [x + (y - x) * f for x, y in zip(a, b)]
    if quat:
        n = sum(x * x for x in v) ** 0.5 or 1.0
        v = [x / n for x in v]
    return v


def _reduce(times, values, tol, quat):
    """Indices of the keys to keep: Ramer-Douglas-Peucker on the sampled curve (linear/nlerp)."""
    keep = {0, len(times) - 1}

    def recurse(i, j):
        worst, at = 0.0, None
        for k in range(i + 1, j):
            f = (times[k] - times[i]) / (times[j] - times[i])
            approx = _lerp(values[i], values[j], f, quat)
            ref = values[k]
            if quat and sum(x * y for x, y in zip(approx, ref)) < 0:
                approx = [-x for x in approx]
            err = max(abs(x - y) for x, y in zip(approx, ref))
            if err > worst:
                worst, at = err, k
        if at is not None and worst > tol:
            keep.add(at)
            recurse(i, at)
            recurse(at, j)

    recurse(0, len(times) - 1)
    return sorted(keep)


def _static(values, tol):
    return all(max(abs(a - b) for a, b in zip(v, values[0])) <= tol for v in values)


def collect(fps=FPS):
    """Returns { clip: { 'length': s, 'tracks': {name: {...}}, 'events': [...] } }."""
    clips = {}
    for action in bpy.data.actions:
        if "|" not in action.name:
            continue
        clip_name, target = action.name.split("|", 1)
        clip = clips.setdefault(clip_name, {"length": 0.0, "tracks": {}, "events": []})
        start, end = action.frame_range
        length = (end - start) / fps
        clip["length"] = max(clip["length"], length)
        for marker in action.pose_markers:
            clip["events"].append((marker.frame / fps, marker.name))
        frames = list(range(int(round(start)), int(round(end)) + 1))
        times = [round((f - start) / fps, 4) for f in frames]
        if target == "rig":
            bones = sorted({fc.data_path.split('"')[1] for fc in _fcurves(action) if fc.data_path.startswith("pose.bones[")})
            for bone in bones:
                path = f'pose.bones["{bone}"].rotation_quaternion'
                rots = []
                for f in frames:
                    q = _quat(action, path, f)
                    if q is None:
                        break
                    rots.append((q.x, q.y, q.z, q.w) if q.w >= 0 else (-q.x, -q.y, -q.z, -q.w))
                else:
                    if any(abs(r[0]) + abs(r[1]) + abs(r[2]) > 1e-4 for r in rots):
                        keep = _reduce(times, rots, ROT_TOL, True)
                        clip["tracks"][bone] = {"times": [times[i] for i in keep], "rotations": [rots[i] for i in keep]}
        elif target in EMPTY_TRACKS:
            track = {"times": times}
            positions, rotations = [], []
            for f in frames:
                p = _vec(action, "location", f)
                q = _quat(action, "rotation_quaternion", f)
                if p is not None:
                    positions.append(_design_position(p))
                if q is not None:
                    rotations.append(_design_rotation(q))
            has_p = positions and not _static(positions, POS_TOL)
            has_r = rotations and not _static(rotations, ROT_TOL)
            if has_p or has_r:
                keep = set()
                if has_p:
                    keep |= set(_reduce(times, positions, POS_TOL, False))
                if has_r:
                    keep |= set(_reduce(times, rotations, ROT_TOL, True))
                keep = sorted(keep)
                track["times"] = [times[i] for i in keep]
                if has_p:
                    track["positions"] = [positions[i] for i in keep]
                if has_r:
                    track["rotations"] = [rotations[i] for i in keep]
                clip["tracks"][target] = track
    for clip in clips.values():
        clip["events"].sort()
    return clips


def write_luau(clips, path, header, fps=FPS):
    lines = [
        "--[[",
        f"	{header}",
        "",
        "	GENERATED by tools/blender/export_clips.py, do not edit by hand. Format: see ClipPlayer.luau",
        "	(times in seconds, positions in weapon design studs, rotations x y z w; bone rotations",
        "	are relative to the bind pose = Bone.Transform).",
        "]]",
        "",
        "return {",
    ]
    for name in sorted(clips):
        clip = clips[name]
        lines.append(f"\t{name} = {{")
        lines.append(f"\t\tfps = {fps},")
        lines.append(f"\t\tlength = {_num(clip['length'])},")
        lines.append("\t\ttracks = {")
        for track_name in sorted(clip["tracks"]):
            track = clip["tracks"][track_name]
            lines.append(f"\t\t\t{track_name} = {{")
            lines.append("\t\t\t\ttimes = { " + ", ".join(_num(t) for t in track["times"]) + " },")
            if "positions" in track:
                flat = [c for p in track["positions"] for c in p]
                lines.append("\t\t\t\tpositions = { " + ", ".join(_num(c) for c in flat) + " },")
            if "rotations" in track:
                flat = [c for q in track["rotations"] for c in q]
                lines.append("\t\t\t\trotations = { " + ", ".join(_num(c) for c in flat) + " },")
            lines.append("\t\t\t},")
        lines.append("\t\t},")
        lines.append("\t\tevents = {")
        for t, event in clip["events"]:
            lines.append(f'\t\t\t{{ t = {_num(t)}, name = "{event}" }},')
        lines.append("\t\t},")
        lines.append("\t},")
    lines.append("}")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    return path


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if len(args) != 2:
        sys.exit(__doc__)
    bpy.ops.wm.open_mainfile(filepath=args[0])
    out = write_luau(collect(), args[1], f"Clips exported from {os.path.basename(args[0])}.")
    print("wrote", out)
