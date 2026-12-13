# First-person arms: attachment and grip convention

Shared between the characters thread (makes each hero's gloves and sleeves) and the weapons
thread (viewmodel code). Code: `src/client/Gunplay/HeroArms.luau` (hero meshes) and
`src/client/Gunplay/ViewmodelLooks.luau` (colors). More on the viewmodel in
[weapons/VIEWMODEL.md](weapons/VIEWMODEL.md).

## v3: skinned arms with finger bones (spec 10, H2; runtime `SkinnedArms.luau`, H3)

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

### How the H3 runtime drives them (`src/client/Gunplay/SkinnedArms.luau`)

- `ViewmodelLooks.prepare` tries `SkinnedArms.apply` first (needs `DriftlineAssets.Arms.<Legend>` with
  Bones, `Marker_Root/Front/Top` and `Marker_<Side>Shoulder/Elbow/Wrist`), then the rigid `HeroArms`,
  then the weapon's own arms. The four MeshParts are cloned into a `SkinnedArms` model inside the
  viewmodel and placed rigidly at the gun root (group `Skinned`), like every other part.
- **Only rotations are written** (`Bone.Transform` without translation), so unit/scale questions about
  bone offsets never matter. Per bone: `W^-1 * parentDelta^-1 * delta * W` with `W` the bind rotation
  taken from the imported `Bone.CFrame` chain (`ArmIK.boneTransform`).
- **Right arm** stays in the bind pose (right hand on the shared pistol grip). **Left arm:** two-bone IK
  in design space (`src/shared/Gunplay/ArmIK.luau`). Shoulder, elbow and wrist come from the
  `Marker_<Side>Shoulder/Elbow/Wrist` cubes (the spec's fixed shoulder points were unreachable);
  the wrist target is the weapon's `Marker_LeftHand` (+ the arms' palm offset) moved by the viewmodel's
  reload/pump/inspect offsets, the hand rotates with them, half of the hand roll goes to
  `lowerarm_twist`. The bend side is the bind pose's own bend; out of reach the hand stops short on the
  line to the target (no popping, no stretching).
- `Marker_LeftHandFwd/Up` (weapon-models spec) are read by `ImportedViewmodel` (`built.leftHandFwd/Up`)
  and rotate the hand from the gun axes to the weapon's frame; absent (Kestrel today) = identity.
- **Fingers:** `PoseBlend` of `HandPoses`: right `GripPistol -> GripTrigger` by the trigger pull,
  left `PerWeapon[id].LeftHandPose -> MagGrab` while the hand reaches for the magazine (reload,
  inspect tap). Recomputed only when the quantised inputs change.
- **FOV:** `ViewmodelFov` scales the whole viewmodel (part sizes, offsets, `SkinnedArms` model via
  `ScaleTo`) by `tan(world/2)/tan(70/2)` about `GunplayConfig.Viewmodel.Fov.Pivot` and moves the hip
  anchor so the pivot keeps its screen position. Sprint/slide FOV kicks are not followed
  (`Fov.TrackKick = false`, spec fallback); ADS zoom is never compensated.
- **Final framing** (Kestrel, FOV 70 reference, `tools/blender/viewmodel_framing.py` on the real FBX
  meshes): `HipOffset (0.95, -0.40, -1.10)`, `HipRotation` unchanged (1, 3, -3):

  | World FOV | scale | silhouette coverage | muzzle x/y | support hand x/y |
  |---|---|---|---|---|
  | 70 | 1.000 | 17.5 % | 60 / 57 | 64 / 68 |
  | 80 (default) | 1.198 | 18.6 % | 59 / 56 | 64 / 67 |
  | 90 | 1.428 | 17.6 % | 59 / 56 | 63 / 67 |
  | 100 | 1.702 | 17.1 % | 58 / 55 | 63 / 66 |

  The spec asks muzzle y 52-58 % *and* support hand y 70-85 %; on this gun the two points are only
  about 11 points apart, so the support hand sits 2-3 points under its window. Wisp and Breaker use the
  same hip values until their own FBX/arms are retuned.
- Clips (reload, inspect, equip) override the left arm bones through `SkinnedArms:update(.., clipBones, weight)`, see
  [weapons/VIEWMODEL.md](weapons/VIEWMODEL.md#clips-kestrel-ar-equip-reload-empty-reload-inspect).
- Debug: Workspace attribute `DL_ViewmodelDebug = true` prints coverage, muzzle and support-hand screen
  positions, the FOV scale and whether the IK clamped every 2 s (Studio only).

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
- Forearms are rigid; there is no IK (v2 only; v3 has it).
