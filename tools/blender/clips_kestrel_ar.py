"""
clips_kestrel_ar.py - first clip set for the Kestrel AR first-person arms (spec 10, task H4).

Scripted keys, no hand animation: each clip is a list of keys (Equip, Reload, ReloadEmpty,
Inspect) giving the gun root offset, the magazine/charging handle offsets, where the support
palm should be (weapon design space), a hand rotation and finger pose weights. The script

  1. builds the 39-bone rig exactly like build_kestrel_arms_v3.py (same bind pose, same bone frames),
  2. interpolates the keys (cubic Hermite through the keys, so there is no stop-and-go),
  3. solves the left arm with the same two-bone IK maths as src/shared/Gunplay/ArmIK.luau at
     30 fps and converts the result to bone-local quaternions (Bone.Transform convention),
  4. keys everything into Blender actions "<Clip>|rig", "<Clip>|Root", "|Mag", "|Charge"
     (the empties hold the gun root and group offsets), with the events as pose markers,
  5. exports src/shared/Gunplay/Clips/KestrelAR.luau through export_clips.py,
  6. renders a 6-frame contact sheet per clip (assets/renders/hands/clips/<Clip>.png).

Run (bpy 5, container: uv venv -p 3.11 && uv pip install bpy numpy pillow; once: python -I
tools/blender/fetch_cc0_base.py):

    python -I tools/blender/clips_kestrel_ar.py              # export + contact sheets (~5 min)
    python -I tools/blender/clips_kestrel_ar.py --no-render  # export only (~20 s)
    python -I tools/blender/clips_kestrel_ar.py --save-blend /tmp/kestrel_clips.blend

Timing: clips are authored at their natural length and the game plays them against the weapon
state machine's progress (t = progress * length), so gameplay timings never change. Reload
seats the magazine at ReloadAmmoAt (0.72) of the clip, like the procedural animation.
"""

import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402, I001
from mathutils import Matrix, Quaternion, Vector  # noqa: E402

import build_kestrel_arms_v3 as arms  # noqa: E402
import export_clips  # noqa: E402
import human_base as hb  # noqa: E402
import human_base_math as hm  # noqa: E402

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT_LUAU = os.path.join(REPO, "src", "shared", "Gunplay", "Clips", "KestrelAR.luau")
OUT_RENDERS = os.path.join(REPO, "assets", "renders", "hands", "clips")
FPS = 30
HIP_OFFSET = (0.95, -0.40, -1.10)  # GunplayConfig.Viewmodel.HipOffset (H3)

C3 = export_clips.C
C4 = C3.to_4x4()

# Kestrel markers (design space, from assets/models/Kestrel.fbx / build_kestrel.py)
LEFT_HAND = (-0.02, -0.24, -1.34)
MAG_GRAB = (-0.02, -0.62, -0.62)
CHARGE = (-0.18, 0.15, -0.64)

V0 = (0.0, 0.0, 0.0)

# ---------------------------------------------------------------------------
# Keys. Unspecified channels carry over from the previous key.
#   root/mag: (position studs, euler degrees) in weapon space   charge: studs along Z
#   palm: support-palm target (design space)   hand: euler degrees about the wrist
#   l / r: finger pose weights (HandPoses names)   hold: zero velocity at this key
# ---------------------------------------------------------------------------


def K(t, root=None, mag=None, charge=None, palm=None, hand=None, l=None, r=None, hold=False):
    return {"t": t, "root": root, "mag": mag, "charge": charge, "palm": palm, "hand": hand, "l": l, "r": r, "hold": hold}


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


GUARD = {"Handguard": 1.0}
GRIP = {"GripPistol": 1.0}
OPEN = {"Open": 1.0}


def reload_keys(empty):
    """Tactical reload (2.3 s) or empty reload (3.0 s): same mag work, empty adds the charging handle.
    The magazine seats at 0.72 of the clip in both."""
    length = 3.0 if empty else 2.3
    seat = 0.72 * length
    s = length / 2.3 if not empty else 1.0
    # Mag work happens in the first 0.72 of the clip; times below are in seconds of the tactical
    # clip, scaled so the seat lands at 0.72 of either length.
    scale = seat / 1.656

    def T(sec):
        return round(sec * scale, 3)

    tilt_root = ((0.10, -0.22, 0.08), (12, -12, -26 if not empty else -32))
    keys = [
        K(0.0, root=(V0, V0), mag=(V0, V0), charge=0.0, palm=LEFT_HAND, hand=V0, l=GUARD, r=GRIP, hold=True),
        # anticipation: the gun dips the other way, the hand lets go of the guard
        K(T(0.10), root=((0.0, 0.02, 0.04), (-3, 0, 3)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), l={"Handguard": 0.5, "Open": 0.5}),
        K(T(0.30), root=tilt_root, palm=add(MAG_GRAB, (0.0, 0.16, -0.08)), hand=(0, 0, -10), l=OPEN),
        K(T(0.50), root=tilt_root, palm=add(MAG_GRAB, (0.0, 0.02, 0.0)), hand=(0, 0, -14), l={"Open": 0.5, "MagGrab": 0.5}),
        K(T(0.62), root=tilt_root, mag=((0.0, 0.03, 0.0), V0), palm=add(MAG_GRAB, (0.0, 0.03, 0.0)), l={"MagGrab": 1.0}),
        # release and pull the magazine down and back
        K(T(0.85), root=tilt_root, mag=((0.0, -0.42, 0.10), (-14, 0, 6)), palm=add(MAG_GRAB, (0.0, -0.42, 0.10)), hand=(-8, 0, -14)),
        K(T(1.05), root=((0.10, -0.24, 0.08), (13, -12, -28 if not empty else -34)), mag=((0.0, -0.80, 0.18), (-25, 0, 12)),
          palm=add(MAG_GRAB, (0.0, -0.80, 0.18)), hand=(-12, 0, -16)),
        K(T(1.22), mag=((0.0, -0.82, 0.18), (-26, 0, 13)), palm=add(MAG_GRAB, (0.0, -0.82, 0.18)), hold=True),
        # the new magazine comes up under the well
        K(T(1.40), mag=((0.0, -0.46, 0.10), (-13, 0, 6)), palm=add(MAG_GRAB, (0.0, -0.46, 0.10)), hand=(-6, 0, -14)),
        K(T(1.57), root=tilt_root, mag=((0.0, -0.10, 0.02), (-2, 0, 1)), palm=add(MAG_GRAB, (0.0, -0.10, 0.02)), hand=(0, 0, -14)),
        # seat with a knock
        K(T(1.656), mag=((0.0, 0.025, 0.0), V0), palm=add(MAG_GRAB, (0.0, 0.025, 0.0)), l={"MagGrab": 1.0}, hold=True),
        K(T(1.74), mag=(V0, V0), palm=add(MAG_GRAB, (0.0, 0.0, 0.0)), l={"MagGrab": 0.4, "Open": 0.6}),
    ]
    if not empty:
        keys += [
            # slap the magazine home and go back to the guard
            K(T(1.80), palm=add(MAG_GRAB, (0.0, 0.07, 0.03)), l=OPEN),
            K(T(2.00), root=((0.04, -0.08, 0.03), (5, -5, -10)), palm=add(LEFT_HAND, (0.0, -0.10, 0.28)), hand=(0, 0, -4), l={"Open": 0.5, "Handguard": 0.5}),
            K(T(2.16), root=((0.0, 0.012, -0.02), (-1.5, 0.8, 1.5)), palm=add(LEFT_HAND, (0.0, 0.01, -0.02)), hand=V0, l=GUARD),
            K(2.3, root=(V0, V0), palm=LEFT_HAND, l=GUARD, hold=True),
        ]
    else:
        pull = 0.12
        keys += [
            K(2.30, palm=add(MAG_GRAB, (0.0, 0.08, 0.03)), l=OPEN),
            # up to the charging handle, grab, pull back, let it snap forward
            K(2.46, root=((0.04, -0.06, 0.04), (4, -6, -12)), palm=add(CHARGE, (0.0, 0.05, 0.08)), hand=(-10, 0, -6), l=OPEN),
            K(2.56, root=((0.04, -0.06, 0.04), (4, -6, -12)), palm=add(CHARGE, (0.0, 0.0, 0.0)), l={"MagGrab": 0.8, "Open": 0.2}),
            K(2.68, root=((0.04, -0.06, 0.06), (-5, 6, -8)), charge=pull, palm=add(CHARGE, (0.0, 0.0, pull)), l={"MagGrab": 1.0}),
            K(2.74, charge=0.0, palm=add(CHARGE, (0.0, 0.03, 0.0)), l=OPEN),
            K(2.88, root=((0.0, 0.01, -0.015), (-1.5, 0.8, 1.2)), palm=add(LEFT_HAND, (0.0, 0.01, -0.02)), hand=V0, l={"Open": 0.4, "Handguard": 0.6}),
            K(3.0, root=(V0, V0), charge=0.0, palm=LEFT_HAND, l=GUARD, hold=True),
        ]
    events = [(T(0.62), "MagRelease"), (T(1.656), "MagSeat")]
    if empty:
        events += [(2.56, "ChargeGrab"), (2.68, "ChargePull"), (2.74, "ChargeRelease")]
    else:
        events += [(T(1.80), "MagSlap")]
    return {"length": length, "keys": keys, "events": events}


def equip_keys():
    return {
        "length": 0.5,
        "keys": [
            K(0.0, root=((0.0, -1.2, 0.35), (-32, 10, 20)), mag=(V0, V0), charge=0.0, palm=LEFT_HAND, hand=V0, l=OPEN, r=OPEN),
            K(0.10, root=((0.0, -0.78, 0.24), (-20, 7, 13)), l=OPEN, r=OPEN),
            K(0.24, root=((0.0, -0.22, 0.07), (-8, 3, 5)), l={"Open": 0.6, "Handguard": 0.4}, r={"Open": 0.6, "GripPistol": 0.4}),
            K(0.34, root=((0.0, 0.05, -0.03), (3, -1, -2)), l={"Handguard": 0.85, "Open": 0.15}, r={"GripPistol": 0.85, "Open": 0.15}),
            K(0.42, root=((0.0, -0.012, 0.012), (-0.8, 0.3, 0.6)), l=GUARD, r=GRIP),
            K(0.5, root=(V0, V0), l=GUARD, r=GRIP, hold=True),
        ],
        "events": [(0.34, "EquipReady")],
    }


def inspect_keys():
    # The support hand stays on the handguard while the gun turns (releases only for the mag tap).
    # Gun path = the procedural InspectTrack (GunplayConfig.Viewmodel.Animation.InspectTrack) at 3.5 s.
    return {
        "length": 3.5,
        "keys": [
            K(0.0, root=(V0, V0), mag=(V0, V0), charge=0.0, palm=LEFT_HAND, hand=V0, l=GUARD, r=GRIP, hold=True),
            K(0.25, root=((-0.14, 0.05, 0.06), (3, -18, 12)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), l=GUARD),
            K(0.56, root=((-0.35, 0.12, 0.15), (8, -48, 32)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), hand=V0, l=GUARD),
            K(1.00, root=((-0.37, 0.13, 0.13), (9, -51, 35)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), hand=V0, l=GUARD),
            K(1.40, root=((-0.38, 0.14, 0.12), (10, -52, 36)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), hand=V0, l=GUARD, r={"GripPistol": 0.75, "Open": 0.25}),
            K(1.93, root=((-0.20, 0.10, 0.05), (6, 30, -28)), palm=add(LEFT_HAND, (0.0, 0.0, 0.06)), hand=V0, l=GUARD, r=GRIP),
            K(2.38, root=((-0.20, 0.08, 0.05), (4, 34, -30)), palm=add(MAG_GRAB, (0.0, 0.04, 0.0)), hand=(0, 0, -14), l={"Open": 0.4, "MagGrab": 0.6}),
            K(2.55, mag=((0.0, -0.18, 0.0), V0), palm=add(MAG_GRAB, (0.0, -0.14, 0.0)), l={"MagGrab": 1.0}),
            K(2.80, root=((-0.10, 0.0, 0.0), (-14, 8, -8)), mag=(V0, V0), palm=add(MAG_GRAB, (0.0, 0.02, 0.0)), l={"MagGrab": 0.6, "Open": 0.4}),
            K(3.15, root=((-0.03, 0.01, 0.0), (-4, 2, -2)), palm=add(LEFT_HAND, (0.0, -0.06, 0.20)), hand=V0, l={"Open": 0.4, "Handguard": 0.6}),
            K(3.5, root=(V0, V0), palm=LEFT_HAND, l=GUARD, r=GRIP, hold=True),
        ],
        "events": [(0.56, "InspectTurn"), (1.93, "InspectFlip"), (2.55, "InspectMagTap")],
    }


CLIPS = {
    "Equip": equip_keys,
    "Reload": lambda: reload_keys(False),
    "ReloadEmpty": lambda: reload_keys(True),
    "Inspect": inspect_keys,
}

# ---------------------------------------------------------------------------
# Interpolation
# ---------------------------------------------------------------------------


def carry(keys):
    """Fill unspecified channels from the previous key."""
    state = {"root": (V0, V0), "mag": (V0, V0), "charge": 0.0, "palm": LEFT_HAND, "hand": V0, "l": GUARD, "r": GRIP}
    out = []
    for key in keys:
        full = {"t": key["t"], "hold": key["hold"]}
        for name in state:
            if key[name] is not None:
                state[name] = key[name]
            full[name] = state[name]
        out.append(full)
    return out


def flatten(key):
    """Numeric vector of every channel: root(6) mag(6) charge(1) palm(3) hand(3) + pose weights."""
    v = list(key["root"][0]) + list(key["root"][1]) + list(key["mag"][0]) + list(key["mag"][1])
    v += [key["charge"]] + list(key["palm"]) + list(key["hand"])
    return v


def hermite(keys, t):
    """Cubic Hermite through the keys (finite-difference tangents, zero at hold keys)."""
    times = [k["t"] for k in keys]
    if t <= times[0]:
        return keys[0]
    if t >= times[-1]:
        return keys[-1]
    i = max(j for j in range(len(times) - 1) if times[j] <= t)
    a, b = keys[i], keys[i + 1]
    h = times[i + 1] - times[i]
    u = (t - times[i]) / h

    def tangent(j):
        k = keys[j]
        if k["hold"] or j == 0 or j == len(keys) - 1:
            return [0.0] * len(k["_v"])
        prev, nxt = keys[j - 1], keys[j + 1]
        span = nxt["t"] - prev["t"]
        return [(n - p) / span for n, p in zip(nxt["_v"], prev["_v"])]

    ma, mb = tangent(i), tangent(i + 1)
    h00, h10 = 2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u
    h01, h11 = -2 * u**3 + 3 * u**2, u**3 - u**2
    vec = [h00 * pa + h10 * h * ta + h01 * pb + h11 * h * tb for pa, pb, ta, tb in zip(a["_v"], b["_v"], ma, mb)]
    weights = {}
    s = u * u * (3 - 2 * u)
    for side in ("l", "r"):
        names = set(a[side]) | set(b[side])
        weights[side] = {n: a[side].get(n, 0.0) * (1 - s) + b[side].get(n, 0.0) * s for n in names}
    return {"_v": vec, "l": weights["l"], "r": weights["r"]}


# ---------------------------------------------------------------------------
# Rig, IK, poses
# ---------------------------------------------------------------------------


class Rig:
    def __init__(self):
        self.h, self.deltas = arms.build_rig()
        self.rig = self.h.rig
        hb.clear_pose(self.h)
        bones = self.rig.data.bones
        self.rest = {b.name: b.matrix_local.to_3x3() for b in bones}
        self.heads = {b.name: Vector(b.head_local) for b in bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        self.palm_bind = {s: Vector(hb._v(arms.palm_centre(self.h, s))) for s in hm.SIDES}
        side = "l"
        self.shoulder = self.heads[f"upperarm_{side}"]
        self.elbow = self.heads[f"lowerarm_{side}"]
        self.wrist = self.heads[f"hand_{side}"]
        self.clamped = 0

    def design_rot(self, euler):
        """Roblox CFrame.Angles(rx, ry, rz) in degrees -> 3x3 in Blender axes."""
        rd = arms._roblox_angles(*euler).to_3x3()
        return C3 @ rd @ C3.inverted()

    def solve_left(self, palm_design, hand_euler):
        rb = self.design_rot(hand_euler)
        palm = Vector(hb._v(palm_design))
        target = palm - rb @ (self.palm_bind["l"] - self.wrist)
        s, e, w = self.shoulder, self.elbow, self.wrist
        upper_vec, lower_vec = e - s, w - e
        ulen, llen = upper_vec.length, lower_vec.length
        line = w - s
        bend = Vector((-0.6, 0.2, -1.0))  # fallback pole (Blender axes)
        if line.length > 1e-6:
            ld = line.normalized()
            own = upper_vec - ld * upper_vec.dot(ld)
            if own.length > 0.04:
                bend = own
        to_t = target - s
        dist = to_t.length
        max_reach, min_reach = ulen + llen - 1e-4, abs(ulen - llen) + 1e-4
        if dist > max_reach:
            dist, self.clamped = max_reach, self.clamped + 1
        elif dist < min_reach:
            dist = min_reach
        fwd = to_t.normalized() if to_t.length > 1e-6 else Vector((0, 1, 0))
        wrist_new = s + fwd * dist
        along = (ulen * ulen - llen * llen + dist * dist) / (2 * dist)
        height = math.sqrt(max(ulen * ulen - along * along, 0.0))
        side_v = bend - fwd * bend.dot(fwd)
        elbow_new = s + fwd * along + side_v.normalized() * height
        upper = upper_vec.rotation_difference(elbow_new - s).to_matrix()
        lower = (upper @ lower_vec).rotation_difference(wrist_new - elbow_new).to_matrix() @ upper
        forearm_axis = lower_vec.normalized()
        rel = lower.inverted() @ rb
        q = rel.to_quaternion()
        angle = 2 * math.atan2(Vector(q.axis * math.sin(q.angle / 2)).dot(forearm_axis), math.cos(q.angle / 2)) if q.angle > 1e-9 else 0.0
        twist = lower @ Matrix.Rotation(angle * 0.5, 3, forearm_axis)
        return {"upperarm_l": (None, upper), "lowerarm_l": ("upperarm_l", lower), "lowerarm_twist_l": ("lowerarm_l", twist), "hand_l": ("lowerarm_l", rb)}, wrist_new

    def bone_quats(self, solved):
        deltas = {name: rot for name, (_, rot) in solved.items()}
        out = {}
        for name, (parent, rot) in solved.items():
            parent_rot = deltas[parent] if parent else Matrix.Identity(3)
            w = self.rest[name]
            local = w.inverted() @ parent_rot.inverted() @ rot @ w
            q = local.to_quaternion()
            if q.w < 0:
                q.negate()
            out[name] = q
        return out

    def finger_quats(self, side, weights):
        total = sum(w for w in weights.values() if w > 1e-5) or 1.0
        out = {}
        for bone in hm_finger_bones(side):
            acc = Quaternion((0, 0, 0, 0))
            for pose, w in weights.items():
                if w <= 1e-5 or pose not in self.deltas or bone not in self.deltas[pose]:
                    if w > 1e-5:
                        acc = Quaternion((acc.w + w / total, acc.x, acc.y, acc.z))
                    continue
                q = self.deltas[pose][bone].copy()
                if q.w < 0:
                    q.negate()
                f = w / total
                acc = Quaternion((acc.w + q.w * f, acc.x + q.x * f, acc.y + q.y * f, acc.z + q.z * f))
            acc.normalize()
            out[bone] = acc
        return out


def hm_finger_bones(side):
    return [f"{finger}_0{i}_{side}" for finger in hm.FINGERS for i in (1, 2, 3)]


def empties():
    objs = {}
    for name in export_clips.EMPTY_TRACKS:
        o = bpy.data.objects.new(name, None)
        o.rotation_mode = "QUATERNION"
        bpy.context.scene.collection.objects.link(o)
        objs[name] = o
    return objs


def design_matrix(pos, euler):
    return Matrix.Translation(Vector(pos)) @ arms._roblox_angles(*euler)


def blender_quat(euler):
    rb = Rig.design_rot(None, euler)
    return rb.to_quaternion()


def key_clip(rig, name, spec, objs):
    keys = carry(spec["keys"])
    for k in keys:
        k["_v"] = flatten(k)
    length = spec["length"]
    frames = int(round(length * FPS))
    # actions
    pb = rig.rig.pose.bones
    for b in pb:
        b.rotation_mode = "QUATERNION"
    rig.rig.animation_data_create()
    rig_action = bpy.data.actions.new(f"{name}|rig")
    rig.rig.animation_data.action = rig_action
    actions = {}
    for ename, obj in objs.items():
        obj.animation_data_create()
        actions[ename] = bpy.data.actions.new(f"{name}|{ename}")
        obj.animation_data.action = actions[ename]
    for ev_t, ev in spec["events"]:
        rig_action.pose_markers.new(ev).frame = int(round(ev_t * FPS))
    rig.clamped = 0
    max_err = 0.0
    for f in range(frames + 1):
        t = min(f / FPS, length)
        s = hermite(keys, t)
        v = s["_v"]
        root_pos, root_euler = v[0:3], v[3:6]
        mag_pos, mag_euler = v[6:9], v[9:12]
        charge = v[12]
        palm, hand = v[13:16], v[16:19]
        # bones
        solved, wrist_new = rig.solve_left(palm, hand)
        quats = rig.bone_quats(solved)
        quats.update(rig.finger_quats("l", s["l"]))
        quats.update(rig.finger_quats("r", s["r"]))
        for bone, q in quats.items():
            pb[bone].rotation_quaternion = q
            pb[bone].keyframe_insert("rotation_quaternion", frame=f)
        # self check: the posed wrist lands where the solver said
        bpy.context.view_layer.update()
        err = (pb["hand_l"].head - wrist_new).length
        max_err = max(max_err, err)
        # empties
        for ename, (pos, euler) in {
            "Root": (root_pos, root_euler),
            "Mag": (mag_pos, mag_euler),
            "Charge": ((0.0, 0.0, charge), V0),
            "LeftHand": (tuple(p - r for p, r in zip(palm, LEFT_HAND)), hand),
        }.items():
            obj = objs[ename]
            obj.location = Vector(hb._v(pos))
            obj.rotation_quaternion = blender_quat(euler)
            obj.keyframe_insert("location", frame=f)
            obj.keyframe_insert("rotation_quaternion", frame=f)
    rig_action.use_fake_user = True
    for a in actions.values():
        a.use_fake_user = True
    print(f"  {name}: {frames + 1} frames, wrist error max {max_err:.5f} studs, unreachable frames {rig.clamped}")
    return keys


# ---------------------------------------------------------------------------
# Review renders
# ---------------------------------------------------------------------------


def contact_sheets(rig, clips, objs, out_dir, samples=14):
    from PIL import Image, ImageDraw

    os.makedirs(out_dir, exist_ok=True)
    scene = arms._render_setup(640, 360, samples)
    arms._daylight_rig(hb._v((0, -0.3, -0.6)))
    hb._light("CamFill", hb._v((0.7, 0.2, 0.4)), hb._v((0.0, -0.3, -0.6)), 60, 2.5)
    gun = arms.import_weapon()
    rig.h.mesh.hide_render = False
    rig.h.mesh.hide_viewport = False
    mat = bpy.data.materials.new("ClipSkin")
    mat.diffuse_color = (0.09, 0.1, 0.12, 1.0)
    rig.h.mesh.data.materials.clear()
    rig.h.mesh.data.materials.append(mat)
    base = {o: o.matrix_world.copy() for o in gun}
    hip = (Matrix.Translation(Vector(HIP_OFFSET)) @ arms._roblox_angles(*arms.HIP_ROTATION))
    paths = []
    for name, spec in clips.items():
        rig.rig.animation_data.action = bpy.data.actions[f"{name}|rig"]
        for ename, obj in objs.items():
            obj.animation_data.action = bpy.data.actions[f"{name}|{ename}"]
        frames = []
        n = 6
        for i in range(n):
            f = int(round((0.08 + 0.86 * i / (n - 1)) * spec["length"] * FPS))
            scene.frame_set(f)
            root = design_matrix(*root_of(objs["Root"]))
            mag = design_matrix(*root_of(objs["Mag"]))
            charge = objs["Charge"].location
            for o, m in base.items():
                if o.name.startswith("Mag"):
                    o.matrix_world = C4 @ mag @ C4.inverted() @ m
                elif o.name.startswith("Charge"):
                    o.matrix_world = Matrix.Translation(Vector(charge)) @ m
                else:
                    o.matrix_world = m
            arms._camera_from_matrix((hip @ root).inverted(), arms.VIEWMODEL_FOV)
            path = os.path.join(out_dir, f"_{name}_{i}.png")
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            frames.append((path, f / FPS))
        sheet = Image.new("RGB", (640 * 3, 360 * 2))
        draw_ok = True
        for i, (p, t) in enumerate(frames):
            im = Image.open(p).convert("RGB")
            sheet.paste(im, ((i % 3) * 640, (i // 3) * 360))
            if draw_ok:
                ImageDraw.Draw(sheet).text(((i % 3) * 640 + 8, (i // 3) * 360 + 6), f"{name} {t:.2f}s", fill=(255, 255, 255))
            os.remove(p)
        out = os.path.join(out_dir, f"{name}.png")
        sheet.save(out)
        paths.append(out)
        print("  sheet", out)
    return paths


def root_of(obj):
    """(design position, euler degrees) of an empty at the current frame, for building a matrix."""
    pos = hm.blender_to_design(tuple(obj.location))
    m = C3.inverted() @ obj.rotation_quaternion.to_matrix() @ C3
    e = m.to_euler("XYZ")
    return pos, tuple(math.degrees(a) for a in e)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-render", action="store_true")
    ap.add_argument("--save-blend")
    ap.add_argument("--out", default=OUT_LUAU)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:])
    arms.HIP_OFFSET = HIP_OFFSET
    rig = Rig()
    objs = empties()
    specs = {}
    print("keying clips")
    for name, make in CLIPS.items():
        spec = make()
        specs[name] = spec
        key_clip(rig, name, spec, objs)
    clips = export_clips.collect(FPS)
    out = export_clips.write_luau(clips, args.out, "Kestrel AR first-person clips (tools/blender/clips_kestrel_ar.py, spec 10 H4).")
    print("wrote", out)
    if args.save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=args.save_blend)
    if not args.no_render:
        contact_sheets(rig, specs, objs, OUT_RENDERS)


main()
