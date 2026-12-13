# CC0 human base pipeline (spec 10, task H1)

The shared base for first-person arms (H2) and third-person hero bodies (C1): a real human mesh
with a game rig (3 bones per finger), shaped, re-posed, cut and exported as skinned FBX for
Roblox, all with plain `bpy` in the container. Spec: [hands-and-characters.md](../specs/hands-and-characters.md).

## Source and licence

- MakeHuman / MPFB2 data, **CC0 1.0** (`LICENSE.ASSETS.md` in
  [makehumancommunity/mpfb2](https://github.com/makehumancommunity/mpfb2)), pinned at commit
  `0bf1118c5918b60c6f86c7ad7f05fa3cf1012613`.
- `python -I tools/blender/fetch_cc0_base.py` clones it to `tools/blender/.cache/mpfb2`
  (git-ignored) and checks the licence and files. Never commit the clone; only derived FBX files.
- Used: `3dobjs/base.obj` (body group + joint cubes), `rigs/standard/rig.game_engine.json` (53
  bones), `weights.game_engine.json`, `targets/macrodetails/*`.

## Files

| File | Needs bpy | What |
|---|---|---|
| `tools/blender/fetch_cc0_base.py` | no | Clone/verify the pinned CC0 data |
| `tools/blender/human_base_math.py` | no | Targets, MPFB macro weights, joint centroids, ReferenceRig parser, R15 joints, weight mapping/limits, twist split. `python -I tools/blender/human_base_math.py --selftest` |
| `tools/blender/human_base.py` | yes | The library below, plus `--review DIR [--only body\|hands]` (renders + `h1_report.txt`) |

Run (container): `uv venv -p 3.11 && uv pip install bpy`, then
`python tools/blender/human_base.py --review docs/renders/hands` (about 2.5 min on 4 CPUs).

## Library (`import human_base as hb`)

| Call | Does |
|---|---|
| `hb.load_base(targets)` | Mesh (26,756 tris, UVs kept) + 53-bone rig + weights. Macro defaults: gender 0.5, age 0.5, muscle 0.65, weight 0.45 (spec); override any. Calibrates finger curl axes |
| `hb.repose(h, "r15_rest", mode)` | R15 rest pose: arms and legs straight down. `mode="natural"` (default) keeps human proportions at R15 height; `mode="block"` puts the joints exactly on ReferenceRig's block joints (see deviation below) |
| `hb.repose(h, "fp_grip")` | Right forearm + hand into weapon design space around the pistol grip |
| `hb.fit_joints(h, targets, frames)` | General tool behind both: moves bone heads to design points and makes that the rest pose; bones aimed at a targeted child stretch, others follow rigidly; `frames` sets a bone's orientation (e.g. the palm direction) |
| `hb.curl_fingers(h, side, curls)` | Finger pose, clamped to the spec limits 75/90/60°. Presets `FIST`, `GRIP`, `OPEN`. `hb.bake_pose(h)` keeps it as rest |
| `hb.add_twist_bone(h, side)` | `lowerarm_twist_<side>` at 60 % of the forearm, up to 50 % of the forearm weight ramped toward the wrist |
| `hb.cut_region(h, bones, 0.02)` | Keep only vertices weighted to `bones` (e.g. `hb.arm_bones("r")`) |
| `hb.rebind_to_r15(h)` | New armature with joints named exactly like the R15 parts (`HumanoidRootPart` root without weights), weights summed per spec 7.1, top 4, normalised, every joint's rest rotation identity |
| `hb.export_skinned_fbx(path, meshes, rig)` | Spec 6.2 settings (4 influences, no leaf bones, Y primary bone axis, NULL armature node, embedded textures, -Z forward / Y up). Returns a report (tris, max influences, weight sums, unweighted vertices) |
| `hb.check_fbx_roundtrip(path, bones)` | Re-imports the FBX and checks bones and vertex groups survived |

## Verified (review run, `docs/renders/hands/h1_report.txt`)

- Shape targets: rebuilding MPFB's default human lands every joint on the rig's own default positions
  within 1e-7 m (selftest). This proves target parsing, macro weights and the joint-cube centroids.
- R15 re-bind: 16 joints, max 4 influences, weight sums exact, 0 unweighted vertices; FBX round trip OK.
- First-person grip: anatomical lengths kept, 3,842 tris for forearm + hand before subdivision.
- Renders: `h1_body_natural_front/side.png`, `h1_body_block_front.png`, `h1_hand_grip_3q/left/fpv70.png`,
  `h1_hand_fist_3q.png`, `h1_hand_open_3q.png`.

## Deviations from the spec (reported, not guessed)

1. **Finger curl axis is local +X here, not -X.** The spike built the rig in MPFB space; this pipeline
   transforms it into design space. Instead of hard-coding either, `calibrate_curls` measures per
   finger which axis and sign closes the finger toward the palm (result: +X for all ten). H2/H3 must
   use `h.curl_axes` (or the sign written into `HandPoses.luau`), not a fixed -X.
2. **Exact fit to ReferenceRig distorts the body.** Spec 7.1 asks for joints within 0.02 stud of the
   reference block rig. The block rig's shoulders sit at x = ±1.5 (human: ±0.61), its arms are 35 %
   longer and its legs 13-18 % shorter than a human of the same height, so `mode="block"` reaches
   0.000 stud error only by stretching the clavicles ×5 and collapsing the torso
   (`h1_body_block_front.png`, 3.4 studs wide; spec 5.4 wants ≤ 1.9). **Decision (coordinator,
   2026-12-13): `natural` is the default**, and the standard body for every player (D1, task C3) uses
   the natural joint table below as its R15 joint / attachment positions. `block` stays available.
3. **The 26,756-tri full body is over Roblox's 20k per-mesh limit.** Fine for a hidden skin used for
   shrinkwrap and baking; C1's visible `Body_*` meshes must each stay under 20k (split or decimate).
4. **First-person wrist moved.** `docs/VIEWMODEL_ARMS.md` puts the wrist at (0.05, -0.28, 0.24),
   authored for the primitive hands; with an anatomical hand that puts the bone axis inside the
   grip. `FP_RIGHT` uses wrist (0.14, -0.27, 0.27) so the palm meets the grip's right side. The grip
   and root contract with the weapon spec are unchanged; H2 retunes against the real Kestrel grip.
5. R15 rest palms face slightly forward (A-pose hand roll kept). C1 can add a hand roll in `frames`
   if the binding needs palms on the thighs.

## Natural R15 joints (design studs, HumanoidRootPart origin, sole at y = -3.31)

| Joint | Position | Joint | Position |
|---|---|---|---|
| LowerTorso | (0, -0.169, -0.030) | UpperTorso | (0, 0.351, 0.054) |
| Head | (0, 1.759, 0) | Left/RightUpperArm | (∓0.607, 1.424, -0.051) |
| Left/RightLowerArm | (∓0.668, 0.561, -0.051) | Left/RightHand | (∓0.727, -0.289, -0.051) |
| Left/RightUpperLeg | (∓0.362, -0.199, 0) | Left/RightLowerLeg | (∓0.362, -1.608, 0) |
| Left/RightFoot | (∓0.362, -3.063, 0) | | |

Height 5.95 studs at 0.28 m per stud. Regenerate with the review command after any macro change.

## Importing skinned bodies into Studio (H0 result, 2026-12-13)

- Rig type **Custom** works: the importer puts the 16 Bones inside the MeshPart (plus
  `InitialPoses` and an `AnimationController`); a leg bone follows the hip Motor6D exactly during
  walk and jump, also inside a ViewportFrame WorldModel. Deleting the Bones was **not** needed.
- Rig type **R15** fails: the bones end up under `HumanoidRootPart`, no bone reaches the mesh and
  the body stays rigid.
- First-person arms keep their Bones too (driven from Luau, H3); import with rig type Custom.
- Untested so far: an FBX with **several** skinned meshes on one armature (C1's `KestrelBody.fbx`
  has five). C2 checks where the importer puts the Bones then (see `KESTREL.md`).
