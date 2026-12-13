# First-person arms: attachment and grip convention

Shared between the characters thread (makes each hero's gloves and sleeves) and the weapons
thread (viewmodel code). Code: `src/client/Gunplay/HeroArms.luau` (hero meshes) and
`src/client/Gunplay/ViewmodelLooks.luau` (colors). More on the viewmodel in
[weapons/VIEWMODEL.md](weapons/VIEWMODEL.md).

## v3: skinned arms with finger bones (spec 10, H2; runtime in H3)

Kestrel's arms v3 are one skinned rig instead of rigid hand/forearm meshes. Built by
`tools/blender/build_kestrel_arms_v3.py` on the CC0 human base (`docs/characters/HUMAN_BASE.md`)
into `assets/models/KestrelArmsV3.fbx` (report next to it, renders in `assets/renders/hands/`).

- **Space:** unchanged weapon design space (studs, X right, Y up, the gun points -Z, root = top of
  the shared pistol grip). `Marker_Root` (0,0,0), `Marker_Front` (0,0,-1), `Marker_Top` (0,1,0).
- **Rig (39 bones):** `Root` at the weapon root, then per side `upperarm_X` > `lowerarm_X` >
  `lowerarm_twist_X` (60 % down the forearm, takes up to half the forearm weight toward the wrist)
  and `hand_X` > `thumb|index|middle|ring|pinky_01..03_X` (X = `l`/`r`, CC0 game-engine names).
  Every bone has identity rotation and scale in the bind pose. Max 4 influences per vertex.
- **Meshes (one skinned MeshPart per look, all bound to that rig):** `Arms_Glove`, `Arms_Sleeve`,
  `Arms_Armor` (knuckle guards, cuff pull tabs, left gate-emitter bracer and fin, right splint),
  `Arms_Energy` (the emitter's cyan slot; plain, drive it as Neon). Glove, sleeve and armour share
  one baked 1024 PBR set (`KestrelArmsV3_Color/Normal/Roughness/Metalness`, embedded in the FBX).
  Baked colours are final: leave `SurfaceAppearance.Color` white (no hero tint on v3).
- **Bind pose = the Kestrel AR hold.** Right hand `GripPistol` on the shared pistol grip (index
  straight along the frame). Left hand `Handguard` under the 0.35-wide guard with its palm at
  Kestrel's `Marker_LeftHand` (-0.02, -0.24, -1.34): palm up, fingers up the right side, thumb
  along the left side. Forearm and upper-arm lengths are anatomical (0.85 / 0.86 studs); only
  directions were authored.
- **Markers (bind pose, for H3's IK set-up):** `Marker_RightPalm`, `Marker_LeftPalm` (palm centre on
  the skin), `Marker_<Side>Wrist`, `Marker_<Side>Elbow`, `Marker_<Side>Shoulder` (= the bone heads).
- **Hand poses:** `src/shared/Characters/HandPoses.luau` (generated, do not edit). Per pose and
  finger bone a quaternion `{x, y, z, w}` relative to the bind pose in the bone's local frame:
  write it as `Bone.Transform = CFrame.new(0, 0, 0, x, y, z, w)` (blend with slerp). Poses:
  `GripPistol`, `GripTrigger` (right), `Handguard`, `Narrow`, `Vertical`, `Pump`, `MagGrab` (left),
  `Open`, `Fist` (both). `HandPoses.Rest` names the pose baked into the bind pose per side.
- **Support hand on other guns:** the IK target is the weapon's `Marker_LeftHand`, oriented by
  `Marker_LeftHandFwd` (support fingers' direction) and `Marker_LeftHandUp` (back of the hand)
  from the weapon-models spec; on weapons without those markers use the gun axes. The finger pose
  comes from `GunplayConfig.Viewmodel.PerWeapon[<id>].LeftHandPose` (Kestrel `Handguard`,
  Wisp `Narrow` or `Handguard`, Breaker `Pump`; config added by H3).
- **Fallbacks stay:** without the v3 model (or until H3 lands) the v2 rigid arms below and the
  weapon-built arms keep working.

Measured facts the H3 runtime should know (from `KestrelArmsV3_report.txt`):

- The spec's IK shoulder points (`ShoulderLeft = (-0.45, -0.95, 0.25)` in camera space) are out of
  reach of anatomical arms: with today's `HipOffset` the left hand sits about 3.3 studs from that
  point and the arm (upper + forearm) is 1.71 studs long. In the bind pose the left shoulder lands
  in front of the camera, low (camera space about (0.09, -1.61, -1.20)), below the frame at 70°.
  H3 should take the shoulder points from `Marker_<Side>Shoulder` transformed by the hip pose
  (or move them forward), not stretch the arms.
- Framing proposal at the 70° reference FOV (coverage measured on a mask render, HipRotation
  unchanged): `HipOffset ≈ (0.95, -0.31, -1.10)` puts the muzzle at 60 % x / 55 % y with gun + arms
  covering about 19 %. With the current `(0.68, -0.66, -1.5)` they cover about 9 %. H3 owns the
  final values.

## v2: rigid hero arm meshes (fallback)

### Two levels

1. **Weapon-built arms (always there).** Every weapon FBX contains gloved arms posed for that gun
   (`tools/blender/viewmodel_arms.py`). They are baked neutral grey and tinted at runtime with the
   hero's `Glove`, `Sleeve` and `Armor` looks from `Shared.Characters.HeroVisuals` (player
   attribute `Legend`). This is the fallback.
2. **Hero arm meshes (when imported).** A model at
   `ReplicatedStorage.DriftlineAssets.Arms.<LegendId>` (for example `KestrelArms.fbx` renamed to
   `Kestrel`) replaces the weapon-built arms on every gun. Remove the model to go back to level 1.
   Changing hero rebuilds the viewmodel immediately.

### Authoring rules for hero arm meshes

- **Space:** weapon design space. Studs, X right, Y up, the gun points -Z. Include
  `Marker_Root` (0,0,0), `Marker_Front` (0,0,-1) and `Marker_Top` (0,1,0) so the importer's scale
  and axes don't matter (same as the weapon FBX files).
- **Right hand** around the shared pistol grip (`weapon_kit.pistol_grip()`): grip top at the
  origin, grip 0.17 wide, leaning back about 19°. Palm centre about (0, -0.25, 0.11), index finger
  along the trigger (about (0, -0.3, -0.1)), thumb over the left side, wrist behind the grip near
  (0.05, -0.28, 0.24), forearm back and down toward the elbow (0.5, -0.95, 1.25). Every Driftline
  gun uses this grip, so the right hand is used exactly as authored.
- **Left hand** cupping a 0.35-wide handguard from below, palm centre at `Marker_LeftPalm`
  (default (-0.02, -0.24, 0)), fingers wrapping up the right side, thumb up the left side,
  forearm toward the elbow at (-0.55, -0.95, 0.94). The game moves the whole left set so the palm
  sits on each weapon's `Marker_LeftHand`. On pump guns (Breaker) it joins the `Pump` group and
  rides the pump; otherwise it is the `LeftArm` group that reaches for the mag in reloads.
- **Mesh names:** `RightHand_<Look>`, `RightForearm_<Look>`, `LeftHand_<Look>`,
  `LeftForearm_<Look>`. Looks are HeroVisuals look names (`Glove`, `Sleeve`, `Armor`, `Trim`,
  `Accent`, `Rubber`, `Energy`).
- **Colors:** a part with its own SurfaceAppearance (baked textures) keeps it. A part without one
  gets `HeroVisuals.look(legend, look)`; `Energy` falls back to Neon in the default glow color.
- **Optional markers:** `Marker_RightPalm`, `Marker_RightWrist`, `Marker_RightElbow` and the Left
  ones are kept for reference; only `Marker_LeftPalm` is used today.
- **Budget:** about 6k triangles for both arms, no mesh over 20k.

### Weapon side (for new guns)

- Use `weapon_kit.pistol_grip()` and `viewmodel_arms.arms(LEFT_HAND, wrap)` in the build script.
- Put `Marker_LeftHand` where the support palm should be. For a narrow guard or pump use `wrap`
  below 1 for the weapon-built hand; hero hands are not resized.
- Name a pump-action support hand `Pump_<Look>` (`left_group="Pump"`).

### Known limits

- Hero hands are authored for a 0.35-wide handguard; on the Wisp's narrow shroud the fingers sit a
  little wide. A per-weapon left-hand pose would fix it (not built).
- Forearms are rigid; there is no IK. The fixed elbow points keep the forearms out of the camera.
