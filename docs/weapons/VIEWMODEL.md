# First-person viewmodel

Arms convention: [../VIEWMODEL_ARMS.md](../VIEWMODEL_ARMS.md).

Code: `src/client/Gunplay/Viewmodel.luau` (motion), `ViewmodelLooks.luau` (hero colors, energy
indicators, ammo screen), `HeroArms.luau` (rigid hero arm meshes), `SkinnedArms.luau` (skinned v3 arms with IK and finger poses), `ViewmodelDebug.luau` (framing numbers), `ImportedViewmodel.luau` (reads the
imported FBX), `WeaponModels.luau` (block placeholders when nothing is imported).
Tuning: `GunplayConfig.Viewmodel` (hip pose, looks) and `GunplayConfig.Viewmodel.Animation`.
The whole viewmodel is scaled to emulate a 70 degree viewmodel FOV (`GunplayConfig.Viewmodel.Fov`,
`src/shared/Gunplay/ViewmodelFov.luau`), see [../VIEWMODEL_ARMS.md](../VIEWMODEL_ARMS.md).
Everything here is visual only; gameplay recoil, spread and timings live in the gunplay code and
are not read back from the viewmodel.

## Animation layers

The gun's pose each frame is `camera * base * stance * lower * procedural * action * kick`:

| Layer | What | Notes |
|---|---|---|
| base | hip ↔ ADS blend; ADS puts `Marker_Aim` on the screen center at `AdsDistance` | per-weapon hip tweaks in `Viewmodel.PerWeapon` |
| stance | sprint, slide, crouch, airborne, mantle (lowered), strafe roll | weights ease with `exp(-rate·dt)`, identical at any FPS |
| procedural | camera-turn sway, body inertia (start/stop/strafe/jump/landing), step bob synced to distance walked, idle breathing | inertia and sway are exact damped springs driven by impulses proportional to the change, so the total push doesn't depend on frame rate |
| action | equip (rise with overshoot + settle), reload (tilt, mag drop with rotation, seat knock, empty charge with the hand on the handle), inspect (keyframed track), pump, ability gesture (on TacUses/UltUses), damage flinch | reload phases follow `reloadProgress` and `ReloadAmmoAt` |
| kick | visual kick springs per shot | real recoil moves the camera (gunplay) |
| mechanisms | bolt cycles per shot and locks back on empty, trigger pull, charging handle, coil heat color, mag window (dims, amber when low), live ammo screen | groups `Bolt`, `Trigger`, `Charge`, `Mag`; Glow parts |

All motion is scaled down to `AdsMotionScale` (15%) while aiming and by the attachment
`swayScale`. `Spring.luau` uses the closed-form solution of the damped oscillator, so a 30 FPS
and a 144 FPS player see the same motion. `tools/luau-smoke/smoke_viewmodel.luau` checks this
(mid-landing pose identical at 30/60/144 FPS) and runs every state without errors.

## Clips (Kestrel AR: equip, reload, empty reload, inspect)

Spec 10 H4. The Kestrel AR plays authored clips instead of the procedural reload/inspect/equip:
`src/shared/Gunplay/Clips/KestrelAR.luau` (generated, do not edit) through `ClipPlayer.luau`
(pure sampler) and the clip layer in `Viewmodel.luau`.

- A clip holds tracks: `Root` (gun offset, replaces the layer-4 reload/inspect/equip motion),
  `Mag`, `Charge` (group offsets), `LeftHand` (support palm, used by rigid arms) and bone tracks for
  the support arm (`upperarm_l`, `lowerarm_l`, `lowerarm_twist_l`, `hand_l`) and all 30 finger bones.
  Bone tracks override the IK/finger pose of `SkinnedArms` with a 0.08 s fade in and out
  (`Viewmodel.Ik.ClipBlend`). The right arm stays on the grip; only its fingers re-grip.
- **Clips never own time**: the playhead is the weapon state machine's progress times the clip
  length (reload/inspect/draw progress), so gameplay timings, attachments that speed up reloads and
  cancels work unchanged. `MagSeat` sits at 0.72 of both reload clips (= `ReloadAmmoAt`) and replaces
  the procedural seat knock.
- Events (`MagRelease`, `MagSeat`, `MagSlap`, `ChargeGrab`, `ChargePull`, `ChargeRelease`,
  `EquipReady`, `InspectTurn`, `InspectFlip`, `InspectMagTap`) go to `Viewmodel.onClipEvent(name, weaponId)`
  (nil by default; the audio thread can hook it). Weapons without clip data keep the procedural
  animation; `GunplayConfig.Viewmodel.Ik.ClipsEnabled = false` turns clips off.
- Authoring: `tools/blender/clips_kestrel_ar.py` (scripted keys, same IK maths as `ArmIK.luau`,
  keys Blender actions `<Clip>|rig/Root/Mag/Charge/LeftHand`) then `tools/blender/export_clips.py`
  (actions -> Luau, thinned with 0.0004 tolerance). Contact sheets: `assets/renders/hands/clips/`
  (bare skin arms, the glove meshes are not part of the clip tool). A hand-animated clip made in
  Studio's Animation Editor converts with `tools/studio/keyframes_to_luau.lua` (untested).
- Regenerate: `python -I tools/blender/clips_kestrel_ar.py` (about 1 minute with renders).

## Arms

1. **Weapon-built arms** (always available): each weapon FBX contains gloved arms posed for that
   gun (`tools/blender/viewmodel_arms.py`), baked neutral grey and tinted with the hero's
   Glove/Sleeve/Armor colors from `Shared.Characters.HeroVisuals` (player attribute `Legend`).
2. **Hero arm meshes** (when imported to `ReplicatedStorage.DriftlineAssets.Arms.<LegendId>`):
   replace the weapon's arms. Convention agreed with the characters thread:
   - authored in weapon design space (studs, -Z forward, Y up) with `Marker_Root/Front/Top`;
   - right hand around the shared pistol grip (`weapon_kit.pistol_grip`, grip top at the
     origin, palm about (0, -0.25, 0.11), index on the trigger, wrist near (0.05, -0.28, 0.24));
   - left hand cupping a 0.35-wide handguard with its palm at `Marker_LeftPalm`
     (default (-0.02, -0.24, 0)); the game moves it to each weapon's `Marker_LeftHand`, and on
     pump guns it rides the pump;
   - mesh names `RightHand_*`, `RightForearm_*`, `LeftHand_*`, `LeftForearm_*` + look name.
   Parts without their own SurfaceAppearance get the HeroVisuals color for their look.

Changing hero rebuilds the viewmodel, so the right arms appear at once.

## Tuning tips

- Gun too big/small or too central: `Viewmodel.HipOffset` / `HipRotation` (or per weapon in
  `PerWeapon`). The preview renders in `tools/blender/weapon_preview.py` use the same values.
- Too much movement: lower `Animation.Sway.Gain`, `Animation.Inertia.Gain`, `Animation.Bob.Amount`.
- Landing too soft/hard: `Animation.Inertia.LandGain` and `PitchFromVertical`.
