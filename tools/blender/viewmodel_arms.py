"""
viewmodel_arms.py - procedural gloved first-person arms shared by every weapon
build script (design coordinates, studs, gun points -Z, grip top at origin).

Mesh groups: RightArm_*, LeftArm_* (or Pump_* for a pump-action support hand),
looks Glove / Sleeve / Armor. Baked as one neutral grey texture set; the game
tints them per hero (src/client/Gunplay/ViewmodelLooks.luau).
"""

import math

from mathutils import Matrix, Vector

import driftline_kit as kit

def _hand_frame(position, rx=0.0, ry=0.0, rz=0.0):
    return (
        Matrix.Translation(Vector(position))
        @ Matrix.Rotation(math.radians(ry), 4, "Y")
        @ Matrix.Rotation(math.radians(rx), 4, "X")
        @ Matrix.Rotation(math.radians(rz), 4, "Z")
    )


def _transform(frame, points):
    return [tuple(frame @ Vector(p)) for p in points]


def _place(obj, frame):
    obj.data.transform(frame)
    return obj


def _finger(frame, height, start_deg, end_deg, ax, az, radius, steps=7, center=(0, 0)):
    pts = []
    for i in range(steps):
        a = math.radians(start_deg + (end_deg - start_deg) * i / (steps - 1))
        pts.append((center[0] + (ax + radius) * math.cos(a), height, center[1] - (az + radius) * math.sin(a)))
    return _transform(frame, pts)


def arm(points, radii, group):
    """Forearm + upper arm: sleeve segments, an elbow pad and a vambrace."""
    wrist, elbow, shoulder = (Vector(p) for p in points)
    kit.add(group + "_Sleeve", kit.smooth(kit.cylinder("forearm", wrist, elbow, radii[0], radii[1], segments=14)))
    kit.add(group + "_Sleeve", kit.smooth(kit.cylinder("upperarm", elbow, shoulder, radii[1] * 1.05, radii[1] * 1.25, segments=14)))
    pad = kit.cylinder("elbowpad", elbow - (elbow - wrist).normalized() * 0.06, elbow + (shoulder - elbow).normalized() * 0.12, radii[1] * 1.22, radii[1] * 1.22, segments=10)
    kit.bevel(pad, 0.02)
    kit.add(group + "_Armor", pad)
    # Vambrace: a chamfered plate on top of the forearm.
    direction = (elbow - wrist).normalized()
    start = wrist + direction * 0.18
    end = wrist + direction * 0.7
    brace = kit.cylinder("brace", start, end, radii[0] * 1.18, radii[1] * 1.12, segments=6)
    kit.bevel(brace, 0.015)
    kit.add(group + "_Armor", brace)
    # Glove cuff.
    kit.add(group + "_Glove", kit.smooth(kit.cylinder("cuff", wrist - direction * 0.02, wrist + direction * 0.14, radii[0] * 1.12, radii[0] * 1.1, segments=14)))
    # Straps across the sleeve.
    for t in (0.82, 0.92):
        p = wrist + (elbow - wrist) * t
        strap = kit.ring("strap", p, elbow - wrist, radii[0] + (radii[1] - radii[0]) * t + 0.004, 0.012, 16, 4)
        kit.add(group + "_Armor", strap)


def right_hand():
    # Grip-local frame: origin at the top of the grip, axis down the grip.
    frame = _hand_frame((0, -0.25, 0.11), rx=-19)
    ax, az = 0.085, 0.1  # grip half-thickness (x) and half-depth (z)
    # Fingers wrap around the front from the right side to the left side.
    for i, h in enumerate((-0.1, -0.17, -0.24, -0.3)):
        r = 0.043 - i * 0.003
        pts = _finger(frame, h, -25, 165 - i * 5, ax, az, r)
        kit.add("RightArm_Glove", kit.tube("finger", pts, r, 8))
    # Index finger rests on the trigger.
    trig = _transform(frame, [(0.1, 0.0, 0.0), (0.095, 0.01, -0.12), (0.06, -0.02, -0.21), (0.0, -0.06, -0.24)])
    kit.add("RightArm_Glove", kit.tube("index", trig, 0.04, 8))
    # Palm wraps the back of the grip.
    palm = kit.prism(
        "palm",
        [(0.13, 0.04), (0.16, -0.36), (0.08, -0.38), (-0.02, -0.36), (-0.04, 0.02)],
        "x",
        -0.02,
        0.14,
    )
    _place(palm, _hand_frame((0, -0.25, 0.11), rx=-19))
    kit.bevel(palm, 0.03, 2, 30)
    kit.add("RightArm_Glove", palm)
    # Knuckle armour plate.
    plate = kit.box("knuckle", Vector((0.125, -0.2, -0.04)), (0.04, 0.26, 0.13))
    _place(plate, frame)
    kit.bevel(plate, 0.012)
    kit.add("RightArm_Armor", plate)
    # Thumb up the left side toward the receiver.
    thumb = _transform(frame, [(-0.02, -0.18, 0.13), (-0.1, -0.08, 0.08), (-0.13, 0.03, 0.0), (-0.13, 0.08, -0.08)])
    kit.add("RightArm_Glove", kit.tube("thumb", thumb, 0.045, 8, taper=0.85))
    wrist = frame @ Vector((0.05, -0.28, 0.22))
    return wrist


def left_hand(left_hand_point, wrap=1.0, group="LeftArm"):
    """Support hand under a handguard/pump. wrap scales how wide the fingers
    reach around (1.0 = Kestrel's 0.35 stud wide handguard)."""
    center = Vector(left_hand_point)
    frame = _hand_frame(center, rz=0)
    palm = kit.box("lpalm", Vector((-0.04, -0.03, 0.0)), (0.2, 0.09, 0.24), (0, 0, 12))
    _place(palm, frame)
    kit.bevel(palm, 0.03, 2, 30)
    kit.add(group + "_Glove", palm)
    for i, dz in enumerate((-0.09, -0.03, 0.03, 0.09)):
        pts = []
        for k in range(7):
            a = math.radians(-100 + 110 * k / 6)
            pts.append((0.02 + 0.19 * wrap * math.cos(a), 0.22 * wrap + 0.21 * wrap * math.sin(a), dz - i * 0.005))
        r = 0.042 - abs(i - 1.5) * 0.003
        kit.add(group + "_Glove", kit.tube("lfinger", _transform(frame, pts), r, 8))
    thumb = _transform(frame, [(-0.1, -0.02, 0.08), (-0.17 * wrap, 0.06, 0.0), (-0.19 * wrap, 0.12 * wrap, -0.12)])
    kit.add(group + "_Glove", kit.tube("lthumb", thumb, 0.045, 8, taper=0.85))
    plate = kit.box("lknuckle", Vector((-0.02, -0.085, -0.02)), (0.16, 0.03, 0.2), (0, 0, 12))
    _place(plate, frame)
    kit.bevel(plate, 0.01)
    kit.add(group + "_Armor", plate)
    return frame @ Vector((-0.14, -0.06, 0.14))


def arms(left_hand_point, wrap=1.0, left_group="LeftArm"):
    """Both arms. The right hand always holds a pistol grip whose top is at the
    root (0, 0, 0), tilted about 19 degrees. The left elbow follows the hand."""
    rw = right_hand()
    arm([rw, (0.5, -0.95, 1.25), (0.85, -1.7, 2.3)], (0.095, 0.125), "RightArm")
    lw = left_hand(left_hand_point, wrap, left_group)
    lz = left_hand_point[2]
    elbow = (-0.55, -0.95, lz + 0.94)
    shoulder = (-1.0, -1.7, lz + 2.04)
    arm([lw, elbow, shoulder], (0.09, 0.12), left_group)
