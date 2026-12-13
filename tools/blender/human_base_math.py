"""
human_base_math.py - the pure-Python half of the CC0 human base pipeline
(docs/specs/hands-and-characters.md, task H1). No bpy, no numpy: standard
library only, so it runs and self-tests with a plain interpreter:

    python -I tools/blender/human_base_math.py --selftest

tools/blender/human_base.py (bpy) builds on these functions.

Coordinate spaces
    obj     MakeHuman base.obj and .target files: decimetres, Y up, the figure
            faces +Z, its left hand is at +X.
    mpfb    MPFB rig JSON default positions: metres, Z up, figure faces -Y
            (obj (x, y, z) * 0.1 -> (x, -z, y)).
    design  Driftline design space (the same as ReferenceRig.luau and every
            Blender build script): studs, X right, Y up, the figure faces -Z,
            origin at the HumanoidRootPart centre for bodies.
    The Blender scene uses design space rotated by driftline_kit.DESIGN_TO_BLENDER
    (design (x, y, z) -> Blender (x, -z, y)) so the FBX exporter's Y-up
    conversion hands Roblox design coordinates again.

Everything here works on plain tuples and dicts.
"""

import gzip
import json
import math
import os
import re
import sys

# --------------------------------------------------------------------------
# Constants
# --------------------------------------------------------------------------

# Roblox avatar guidance: 1 stud = 0.28 m. Only the starting scale; bodies are
# fitted to the reference rig and arms to the viewmodel, which picks the real one.
METRES_PER_STUD = 0.28

# Spec 10 section 7.1 / H1 prompt: macro targets for Driftline heroes.
DEFAULT_MACROS = {
    "gender": 0.5,
    "age": 0.5,
    "muscle": 0.65,
    "weight": 0.45,
    "proportions": 0.5,
    "height": 0.5,
    "cupsize": 0.5,
    "firmness": 0.5,
    "race": {"asian": 1 / 3, "caucasian": 1 / 3, "african": 1 / 3},
}

FINGERS = ("thumb", "index", "middle", "ring", "pinky")
SIDES = ("l", "r")

# CC0 game-engine bone -> R15 joint weights (spec 10 section 7.1). Joint names
# are the R15 part names so Roblox can skin the mesh to the character's parts.
_R15_SIDE = {"l": "Left", "r": "Right"}


def _r15_map():
    m = {
        "Root": [],
        "pelvis": [("LowerTorso", 1.0)],
        "spine_01": [("LowerTorso", 0.5), ("UpperTorso", 0.5)],
        "spine_02": [("UpperTorso", 1.0)],
        "spine_03": [("UpperTorso", 1.0)],
        "neck_01": [("Head", 1.0)],
        "head": [("Head", 1.0)],
    }
    for s, side in _R15_SIDE.items():
        m[f"clavicle_{s}"] = [("UpperTorso", 1.0)]
        m[f"upperarm_{s}"] = [(f"{side}UpperArm", 1.0)]
        m[f"lowerarm_{s}"] = [(f"{side}LowerArm", 1.0)]
        m[f"lowerarm_twist_{s}"] = [(f"{side}LowerArm", 1.0)]
        m[f"hand_{s}"] = [(f"{side}Hand", 1.0)]
        for f in FINGERS:
            for i in (1, 2, 3):
                m[f"{f}_0{i}_{s}"] = [(f"{side}Hand", 1.0)]
        m[f"thigh_{s}"] = [(f"{side}UpperLeg", 1.0)]
        m[f"calf_{s}"] = [(f"{side}LowerLeg", 1.0)]
        m[f"foot_{s}"] = [(f"{side}Foot", 1.0)]
        m[f"ball_{s}"] = [(f"{side}Foot", 1.0)]
    return m


CC0_TO_R15 = _r15_map()

# R15 joint hierarchy (child -> parent). The root joint carries no weights.
R15_PARENT = {
    "HumanoidRootPart": None,
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
}

# Which CC0 bone head sits on which R15 joint when a body is fitted to the
# reference rig (fit_joints in human_base.py moves these heads exactly there).
R15_JOINT_OF_BONE = {
    "pelvis": "LowerTorso",
    "spine_02": "UpperTorso",
    "neck_01": "Head",
}
for _s, _side in _R15_SIDE.items():
    R15_JOINT_OF_BONE[f"upperarm_{_s}"] = f"{_side}UpperArm"
    R15_JOINT_OF_BONE[f"lowerarm_{_s}"] = f"{_side}LowerArm"
    R15_JOINT_OF_BONE[f"hand_{_s}"] = f"{_side}Hand"
    R15_JOINT_OF_BONE[f"thigh_{_s}"] = f"{_side}UpperLeg"
    R15_JOINT_OF_BONE[f"calf_{_s}"] = f"{_side}LowerLeg"
    R15_JOINT_OF_BONE[f"foot_{_s}"] = f"{_side}Foot"


# --------------------------------------------------------------------------
# Small vector helpers (tuples)
# --------------------------------------------------------------------------


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def length(a):
    return math.sqrt(dot(a, a))


def mean(points):
    n = len(points)
    return (sum(p[0] for p in points) / n, sum(p[1] for p in points) / n, sum(p[2] for p in points) / n)


# --------------------------------------------------------------------------
# Coordinate conversion
# --------------------------------------------------------------------------


def obj_to_design(v, studs_per_metre):
    """base.obj / target space (dm, Y up, faces +Z) -> design studs (faces -Z)."""
    k = 0.1 * studs_per_metre
    return (-v[0] * k, v[1] * k, -v[2] * k)


def mpfb_to_design(v, studs_per_metre):
    """MPFB rig JSON default_position (m, Z up, faces -Y) -> design studs."""
    k = studs_per_metre
    return (-v[0] * k, v[2] * k, v[1] * k)


def design_to_blender(v):
    """Design (Y up) -> Blender scene (Z up); same as driftline_kit.DESIGN_TO_BLENDER."""
    return (v[0], -v[2], v[1])


def blender_to_design(v):
    return (v[0], v[2], -v[1])


# --------------------------------------------------------------------------
# MakeHuman data
# --------------------------------------------------------------------------


def read_base_obj(path, uvs=None):
    """Read base.obj. Returns (verts, faces_by_group): verts in obj space, faces
    as vertex index lists per group name (body, helper-*, joint-*). Pass a dict
    as `uvs` to also get {"coords": [(u, v)], "faces": {group: [[uv index]]}}."""
    verts, groups, current = [], {}, None
    coords, uv_faces = [], {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("v "):
                p = line.split()
                verts.append((float(p[1]), float(p[2]), float(p[3])))
            elif line.startswith("vt "):
                p = line.split()
                coords.append((float(p[1]), float(p[2])))
            elif line.startswith("g "):
                current = line.split()[1]
                groups.setdefault(current, [])
                uv_faces.setdefault(current, [])
            elif line.startswith("f ") and current is not None:
                tokens = [t.split("/") for t in line.split()[1:]]
                groups[current].append([int(t[0]) - 1 for t in tokens])
                uv_faces[current].append([int(t[1]) - 1 if len(t) > 1 and t[1] else -1 for t in tokens])
    if uvs is not None:
        uvs["coords"] = coords
        uvs["faces"] = uv_faces
    return verts, groups


def group_vertices(faces):
    out = set()
    for face in faces:
        out.update(face)
    return sorted(out)


def parse_target(path):
    """Parse a MakeHuman .target(.gz): lines 'index dx dy dz' in obj space.
    Matches MPFB targetservice._target_string_to_shape_key_info (which then
    swaps to its own Z-up space; we stay in obj space)."""
    opener = gzip.open if path.endswith(".gz") else open
    out = []
    with opener(path, "rt", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith(("#", '"')):
                continue
            p = line.split()
            out.append((int(p[0]), float(p[1]), float(p[2]), float(p[3])))
    return out


def _interpolate(parts, value):
    """MPFB TargetService._interpolate_macro_components."""
    comps = []
    for part in parts:
        lo, hi = part["lowest"], part["highest"]
        if lo < value < hi:
            pos = (value - lo) / (hi - lo)
            if part["low"]:
                comps.append((part["low"], round(1 - pos, 4)))
            if part["high"]:
                comps.append((part["high"], round(pos, 4)))
    return comps


def macro_target_stack(macro_config, values, cutoff=0.01):
    """Port of MPFB TargetService.calculate_target_stack_from_macro_info_dict.
    Returns [(path relative to data/targets without .target.gz, weight)]."""
    mt = macro_config["macrotargets"]
    c = {k: _interpolate(mt[k]["parts"], values[k]) for k in ("gender", "age", "muscle", "weight", "proportions", "height", "cupsize", "firmness")}
    out = []
    for race, rw in values["race"].items():
        if rw > 0.0001:
            for age, aw in c["age"]:
                for gender, gw in c["gender"]:
                    w = rw * gw * aw
                    if w > cutoff:
                        out.append((f"macrodetails/{race}-{gender}-{age}", w))
    for gender, gw in c["gender"]:
        for age, aw in c["age"]:
            for mus, mw in c["muscle"]:
                for wt, ww in c["weight"]:
                    w = gw * aw * mw * ww
                    if w > cutoff:
                        out.append((f"macrodetails/universal-{gender}-{age}-{mus}-{wt}", w))
                    for hgt, hw in c["height"]:
                        w2 = w * hw
                        if w2 > cutoff:
                            out.append((f"macrodetails/height/{gender}-{age}-{mus}-{wt}-{hgt}", w2))
                    for prop, pw in c["proportions"]:
                        w2 = w * pw
                        if w2 > cutoff and "-baby-" not in f"-{age}-":
                            out.append((f"macrodetails/proportions/{gender}-{age}-{mus}-{wt}-{prop}", w2))
    for gender, _gw in c["gender"]:
        if gender != "female":
            continue
        for age, aw in c["age"]:
            for mus, mw in c["muscle"]:
                for wt, ww in c["weight"]:
                    for cup, cw in c["cupsize"]:
                        for firm, fw in c["firmness"]:
                            w = aw * mw * ww * cw * fw
                            name = f"breast/{gender}-{age}-{mus}-{wt}-{cup}-{firm}"
                            if w > cutoff and "averagecup-averagefirmness" not in name and "-baby-" not in name:
                                out.append((name, w))
    return out


def apply_targets(verts, targets_dir, stack):
    """Return verts with every (target, weight) in stack added. Missing files
    (MPFB has empty 'average' targets and a few gaps) are skipped and listed."""
    out = [list(v) for v in verts]
    missing = []
    for name, weight in stack:
        path = os.path.join(targets_dir, name + ".target.gz")
        if not os.path.isfile(path):
            missing.append(name)
            continue
        for i, dx, dy, dz in parse_target(path):
            o = out[i]
            o[0] += dx * weight
            o[1] += dy * weight
            o[2] += dz * weight
    return [tuple(v) for v in out], missing


def joint_positions(rig, verts, groups, studs_per_metre):
    """Head/tail of every rig bone in design studs, computed like MPFB's CUBE
    strategy (centroid of the joint-* helper cube, so targets move joints with
    the body) and MEAN strategy (mean of listed vertices). Falls back to the
    rig's default_position."""
    cubes = {}

    def locate(spec):
        strategy = spec.get("strategy")
        if strategy == "CUBE" and spec.get("cube_name") in groups:
            name = spec["cube_name"]
            if name not in cubes:
                cubes[name] = mean([verts[i] for i in group_vertices(groups[name])])
            return obj_to_design(cubes[name], studs_per_metre)
        if strategy == "MEAN" and spec.get("vertex_indices"):
            return obj_to_design(mean([verts[i] for i in spec["vertex_indices"]]), studs_per_metre)
        return mpfb_to_design(spec["default_position"], studs_per_metre)

    return {name: (locate(b["head"]), locate(b["tail"])) for name, b in rig.items()}


# --------------------------------------------------------------------------
# Reference rig (src/shared/Characters/ReferenceRig.luau) and R15 joints
# --------------------------------------------------------------------------

_PART_RE = re.compile(
    r"(\w+)\s*=\s*\{\s*center\s*=\s*Vector3\.new\(([^)]*)\)\s*,\s*size\s*=\s*Vector3\.new\(([^)]*)\)\s*\}"
)


def read_reference_rig(path):
    """Parse ReferenceRig.luau -> {part: (centre, size)} in design studs."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    parts = {}
    for name, c, s in _PART_RE.findall(text):
        parts[name] = (tuple(float(x) for x in c.split(",")), tuple(float(x) for x in s.split(",")))
    return parts


def r15_joints(parts):
    """R15 joint positions (design studs, HumanoidRootPart-relative) derived from
    the reference block rig. Convention (documented in docs/characters/HUMAN_BASE.md):
    a limb joint sits on the child part's top face centre (shoulder = top of the
    upper arm, elbow = top of the lower arm, ...), the waist on the shared face of
    the two torso parts, the neck on top of the upper torso, the LowerTorso joint
    at its centre and the root at the origin.

    These are NOT measured Roblox Motor6D positions. When the H0 spike measures
    the real joints in Studio, pass them to fit_joints instead (see the doc)."""

    def top(name):
        c, s = parts[name]
        return (c[0], c[1] + s[1] / 2, c[2])

    def bottom(name):
        c, s = parts[name]
        return (c[0], c[1] - s[1] / 2, c[2])

    j = {
        "HumanoidRootPart": (0.0, 0.0, 0.0),
        "LowerTorso": parts["LowerTorso"][0],
        "UpperTorso": bottom("UpperTorso"),
        "Head": top("UpperTorso"),
    }
    for side in ("Left", "Right"):
        for part in ("UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot"):
            j[side + part] = top(side + part)
    return j


def r15_end_points(parts):
    """Where each R15 bone ends (for bone tails): bottom of limbs, top of head."""
    out = {}
    for name, (c, s) in parts.items():
        if name == "Head":
            out[name] = (c[0], c[1] + s[1] / 2, c[2])
        elif name.endswith("Foot"):
            out[name] = (c[0], c[1] - s[1] / 2, c[2] - s[2] / 2)
        else:
            out[name] = (c[0], c[1] - s[1] / 2, c[2]) if name != "UpperTorso" else (c[0], c[1] + s[1] / 2, c[2])
    out["LowerTorso"] = (0.0, parts["UpperTorso"][0][1] - parts["UpperTorso"][1][1] / 2, 0.0)
    out["HumanoidRootPart"] = (0.0, 0.25, 0.0)
    return out


def block_fit_targets(parts):
    """Fit targets (CC0 bone -> design point) that put the R15-mapped bone heads
    exactly on the reference block rig's joints (spec 10 section 7.1 as written)."""
    joints = r15_joints(parts)
    return {bone: joints[j] for bone, j in R15_JOINT_OF_BONE.items()}


def natural_fit_targets(joints, sole_y, floor_y, abduction_deg=4.0):
    """Fit targets for the R15 rest pose with the base's own proportions: arms
    and legs straight down (arms abducted a few degrees so they clear the
    torso), bone lengths, shoulder and hip widths kept, origin at the hip centre
    in X/Z, the sole on `floor_y`. `joints`: design-space joints from load_data;
    `sole_y`: lowest body vertex Y in the same space."""
    t = {}

    def head(b):
        return joints[b][0]

    def dist(a, b):
        return length(sub(head(b), head(a)))

    hip_centre = mul(add(head("thigh_l"), head("thigh_r")), 0.5)
    shift = (-hip_centre[0], 0.0, -hip_centre[2])
    for b in ("pelvis", "spine_02", "neck_01"):
        t[b] = add(head(b), shift)
    a = math.radians(abduction_deg)
    lowest = 0.0
    for s in SIDES:
        sign = 1 if head(f"hand_{s}")[0] > 0 else -1
        sh = add(head(f"upperarm_{s}"), shift)
        el = add(sh, (sign * math.sin(a) * dist(f"upperarm_{s}", f"lowerarm_{s}"), -math.cos(a) * dist(f"upperarm_{s}", f"lowerarm_{s}"), 0.0))
        wr = add(el, (sign * math.sin(a) * dist(f"lowerarm_{s}", f"hand_{s}"), -math.cos(a) * dist(f"lowerarm_{s}", f"hand_{s}"), 0.0))
        t[f"upperarm_{s}"], t[f"lowerarm_{s}"], t[f"hand_{s}"] = sh, el, wr
        hp = add(head(f"thigh_{s}"), shift)
        kn = add(hp, (0.0, -dist(f"thigh_{s}", f"calf_{s}"), 0.0))
        an = add(kn, (0.0, -dist(f"calf_{s}", f"foot_{s}"), 0.0))
        t[f"thigh_{s}"], t[f"calf_{s}"], t[f"foot_{s}"] = hp, kn, an
        # The ankle keeps its height above the sole; straightening the legs
        # lowers it by the difference, so track the new lowest point.
        lowest = min(lowest, an[1] - (head(f"foot_{s}")[1] - sole_y))
    dy = floor_y - lowest
    return {b: add(p, (0.0, dy, 0.0)) for b, p in t.items()}


def r15_joints_from_fit(targets):
    """R15 joint positions implied by fit targets (bone heads) plus the root."""
    out = {"HumanoidRootPart": (0.0, 0.0, 0.0)}
    for bone, joint in R15_JOINT_OF_BONE.items():
        out[joint] = targets[bone]
    return out


def fit_scale_translation(src, dst):
    """Least-squares s, t with s * src + t ~ dst (no rotation). src, dst: equal
    lists of points. Returns (s, t, rms, max_error)."""
    cs, cd = mean(src), mean(dst)
    num = sum(dot(sub(a, cs), sub(b, cd)) for a, b in zip(src, dst))
    den = sum(dot(sub(a, cs), sub(a, cs)) for a in src)
    s = num / den if den > 0 else 1.0
    t = sub(cd, mul(cs, s))
    errs = [length(sub(add(mul(a, s), t), b)) for a, b in zip(src, dst)]
    return s, t, math.sqrt(sum(e * e for e in errs) / len(errs)), max(errs)


# --------------------------------------------------------------------------
# Weights
# --------------------------------------------------------------------------


def invert_weights(weights_by_bone):
    """MPFB weights JSON {'bone': [[vertex, w], ...]} -> {vertex: {bone: w}}."""
    out = {}
    for bone, pairs in weights_by_bone.items():
        for index, w in pairs:
            if w > 0:
                out.setdefault(index, {})[bone] = out.get(index, {}).get(bone, 0.0) + w
    return out


def map_weights(per_vertex, mapping):
    """Sum per-vertex weights into new groups: mapping {old: [(new, share)]}.
    Bones missing from the mapping keep their own name."""
    out = {}
    for v, groups in per_vertex.items():
        acc = {}
        for bone, w in groups.items():
            for new, share in mapping.get(bone, [(bone, 1.0)]):
                acc[new] = acc.get(new, 0.0) + w * share
        out[v] = {k: w for k, w in acc.items() if w > 0}
    return out


def limit_weights(per_vertex, max_influences=4, min_weight=1e-4):
    """Keep the strongest max_influences per vertex (ties: name order), drop
    tiny ones and renormalise to sum 1. Vertices with no weight stay empty."""
    out = {}
    for v, groups in per_vertex.items():
        items = sorted(((w, k) for k, w in groups.items() if w >= min_weight), key=lambda t: (-t[0], t[1]))
        items = items[:max_influences]
        total = sum(w for w, _ in items)
        out[v] = {k: w / total for w, k in items} if total > 0 else {}
    return out


def weight_stats(per_vertex, vertex_count=None):
    """(max influences, worst |sum - 1|, unweighted vertex count)."""
    most, worst, empty = 0, 0.0, 0
    for groups in per_vertex.values():
        if not groups:
            empty += 1
            continue
        most = max(most, len(groups))
        worst = max(worst, abs(sum(groups.values()) - 1.0))
    if vertex_count is not None:
        empty += vertex_count - len(per_vertex)
    return most, worst, empty


def twist_split(per_vertex, along, bone, twist_bone, share=0.5, start=0.35, end=0.85):
    """Move part of `bone`'s weight to `twist_bone`, ramping with the vertex's
    normalised position `along[v]` (0 = elbow, 1 = wrist) from 0 at `start` to
    `share` at `end` (smoothstep). Returns a new dict; sums are unchanged."""
    out = {}
    for v, groups in per_vertex.items():
        g = dict(groups)
        w = g.get(bone, 0.0)
        if w > 0 and v in along:
            t = min(max((along[v] - start) / (end - start), 0.0), 1.0)
            moved = w * share * t * t * (3 - 2 * t)
            if moved > 0:
                g[bone] = w - moved
                g[twist_bone] = g.get(twist_bone, 0.0) + moved
        out[v] = g
    return out


# --------------------------------------------------------------------------
# Loading everything (pure part)
# --------------------------------------------------------------------------


def load_data(data_dir, macros=None, studs_per_metre=1 / METRES_PER_STUD, rig_name="game_engine"):
    """Read base mesh, rig and weights, apply macro targets, compute joints.
    Returns a dict the bpy side consumes."""
    macros = dict(DEFAULT_MACROS, **(macros or {}))
    uvs = {}
    verts, groups = read_base_obj(os.path.join(data_dir, "3dobjs", "base.obj"), uvs)
    with open(os.path.join(data_dir, "targets", "macrodetails", "macro.json"), encoding="utf-8") as f:
        macro_config = json.load(f)
    stack = macro_target_stack(macro_config, macros)
    verts, missing = apply_targets(verts, os.path.join(data_dir, "targets"), stack)
    with open(os.path.join(data_dir, "rigs", "standard", f"rig.{rig_name}.json"), encoding="utf-8") as f:
        rig = json.load(f)
    with open(os.path.join(data_dir, "rigs", "standard", f"weights.{rig_name}.json"), encoding="utf-8") as f:
        weights = invert_weights(json.load(f)["weights"])
    return {
        "verts_obj": verts,
        "groups": groups,
        "body_faces": groups["body"],
        "body_uv_faces": uvs["faces"]["body"],
        "uv_coords": uvs["coords"],
        "rig": rig,
        "weights": weights,
        "joints": joint_positions(rig, verts, groups, studs_per_metre),
        "studs_per_metre": studs_per_metre,
        "stack": stack,
        "missing_targets": missing,
        "macros": macros,
    }


# --------------------------------------------------------------------------
# Self-test (python -I human_base_math.py --selftest [data_dir])
# --------------------------------------------------------------------------


def _close(a, b, eps=1e-6):
    return all(abs(x - y) <= eps for x, y in zip(a, b))


def selftest(data_dir=None, reference_rig=None):
    checks = 0

    def ok(cond, msg):
        nonlocal checks
        if not cond:
            raise AssertionError(msg)
        checks += 1

    # Coordinates: figure faces -Z in design, right hand at +X.
    ok(_close(obj_to_design((1, 2, 3), 10), (-1, 2, -3)), "obj_to_design")
    ok(_close(mpfb_to_design((0.1, -0.2, 0.3), 10), (-1, 3, -2)), "mpfb_to_design")
    ok(_close(blender_to_design(design_to_blender((1, 2, 3))), (1, 2, 3)), "design<->blender")
    # obj -> mpfb (spike: (x, -z, y) * 0.1) -> design must equal obj -> design.
    p = (0.4, 1.2, -0.7)
    ok(_close(mpfb_to_design((p[0] * 0.1, -p[2] * 0.1, p[1] * 0.1), 3.5), obj_to_design(p, 3.5)), "spaces agree")

    # Macro interpolation like MPFB.
    parts = [{"lowest": -0.01, "highest": 1.01, "low": "female", "high": "male"}]
    ok(_interpolate(parts, 0.5) == [("female", 0.5), ("male", 0.5)], "interpolate")
    hparts = [{"lowest": -0.01, "highest": 0.49, "low": "minheight", "high": ""}, {"lowest": 0.51, "highest": 1.01, "low": "", "high": "maxheight"}]
    ok(_interpolate(hparts, 0.5) == [], "height 0.5 adds nothing")

    # Weights.
    pv = {0: {"a": 0.5, "b": 0.3, "c": 0.1, "d": 0.06, "e": 0.04}, 1: {}, 2: {"a": 2.0}}
    lim = limit_weights(pv, 4)
    ok(len(lim[0]) == 4 and abs(sum(lim[0].values()) - 1) < 1e-9 and "e" not in lim[0], "limit 4")
    ok(lim[1] == {} and _close((lim[2]["a"],), (1.0,)), "limit edge cases")
    most, worst, empty = weight_stats(lim, vertex_count=4)
    ok(most == 4 and worst < 1e-9 and empty == 2, "weight_stats")
    mapped = map_weights({0: {"spine_01": 1.0, "hand_r": 0.5, "index_01_r": 0.5}}, CC0_TO_R15)
    ok(_close((mapped[0]["LowerTorso"], mapped[0]["UpperTorso"], mapped[0]["RightHand"]), (0.5, 0.5, 1.0)), "map R15")
    tw = twist_split({0: {"lowerarm_r": 1.0}, 1: {"lowerarm_r": 1.0}}, {0: 0.0, 1: 1.0}, "lowerarm_r", "lowerarm_twist_r")
    ok(tw[0] == {"lowerarm_r": 1.0} and _close((tw[1]["lowerarm_twist_r"],), (0.5,)), "twist split")
    ok(all(bone in CC0_TO_R15 for bone in R15_JOINT_OF_BONE), "joint bones mapped")
    ok({j for js in CC0_TO_R15.values() for j, _ in js} <= set(R15_PARENT), "R15 names valid")

    # Similarity fit recovers a known transform.
    src = [(0, 0, 0), (1, 0, 0), (0, 2, 0), (0, 0, 3)]
    dst = [add(mul(q, 2.5), (1, -2, 0.5)) for q in src]
    s, t, _rms, worst_err = fit_scale_translation(src, dst)
    ok(abs(s - 2.5) < 1e-9 and _close(t, (1, -2, 0.5)) and worst_err < 1e-9, "fit_scale_translation")

    if reference_rig and os.path.isfile(reference_rig):
        parts = read_reference_rig(reference_rig)
        ok(len(parts) == 15, f"ReferenceRig parsed 15 parts (got {len(parts)})")
        j = r15_joints(parts)
        ok(_close(j["RightUpperArm"], (1.5, 1.4, 0), 1e-9) and _close(j["RightHand"], (1.5, -0.82, 0), 1e-9), "R15 joints")
        ok(set(j) == set(R15_PARENT), "every R15 joint present")

    if data_dir and os.path.isdir(data_dir):
        verts, groups = read_base_obj(os.path.join(data_dir, "3dobjs", "base.obj"))
        ok(len(verts) == 19158 and "body" in groups, "base.obj")
        with open(os.path.join(data_dir, "targets", "macrodetails", "macro.json"), encoding="utf-8") as f:
            stack = macro_target_stack(json.load(f), DEFAULT_MACROS)
        ok(abs(sum(w for n, w in stack if n.startswith("macrodetails/universal")) - 1.0) < 0.02, "macro weights sum ~1")
        with open(os.path.join(data_dir, "rigs", "standard", "rig.game_engine.json"), encoding="utf-8") as f:
            rig = json.load(f)
        ok(len(rig) == 53 and all(f"{f}_0{i}_r" in rig for f in FINGERS for i in (1, 2, 3)), "53 bones, 3 per finger")
        # The rig's default_position values are MPFB's default human (all macros
        # 0.5, races 1/3). Rebuilding that human here must land every joint on
        # them: proves target parsing, macro weights and the CUBE strategy.
        data = load_data(data_dir, {"muscle": 0.5, "weight": 0.5}, studs_per_metre=1.0)
        ok(not data["missing_targets"], f"missing targets {data['missing_targets']}")
        joints = data["joints"]
        worst = max(
            length(sub(joints[n][0], mpfb_to_design(b["head"]["default_position"], 1.0)))
            for n, b in rig.items()
            if n != "Root"  # MPFB keeps the root at the origin, not on the ground cube
        )
        ok(worst < 1e-5, f"joints match MPFB default human (worst {worst:.2e} m)")
        ok(joints["hand_r"][0][0] > 0 > joints["hand_l"][0][0], "right hand at +X in design space")
    print(f"human_base_math selftest: {checks} checks passed")
    return checks


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        rest = [a for a in sys.argv[1:] if a != "--selftest"]
        here = os.path.dirname(os.path.abspath(__file__))
        default_data = os.path.join(here, ".cache", "mpfb2", "src", "mpfb", "data")
        default_ref = os.path.join(here, "..", "..", "src", "shared", "Characters", "ReferenceRig.luau")
        selftest(rest[0] if rest else default_data, default_ref)
    else:
        print(__doc__)
