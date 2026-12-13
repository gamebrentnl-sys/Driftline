# First-person arms: attachment and grip convention

Shared between the characters thread (makes each hero's gloves and sleeves) and the weapons
thread (viewmodel code). Code: `src/client/Gunplay/HeroArms.luau` (hero meshes) and
`src/client/Gunplay/ViewmodelLooks.luau` (colors). More on the viewmodel in
[weapons/VIEWMODEL.md](weapons/VIEWMODEL.md).

## Two levels

1. **Weapon-built arms (always there).** Every weapon FBX contains gloved arms posed for that gun
   (`tools/blender/viewmodel_arms.py`). They are baked neutral grey and tinted at runtime with the
   hero's `Glove`, `Sleeve` and `Armor` looks from `Shared.Characters.HeroVisuals` (player
   attribute `Legend`). This is the fallback.
2. **Hero arm meshes (when imported).** A model at
   `ReplicatedStorage.DriftlineAssets.Arms.<LegendId>` (for example `KestrelArms.fbx` renamed to
   `Kestrel`) replaces the weapon-built arms on every gun. Remove the model to go back to level 1.
   Changing hero rebuilds the viewmodel immediately.

## Authoring rules for hero arm meshes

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

## Weapon side (for new guns)

- Use `weapon_kit.pistol_grip()` and `viewmodel_arms.arms(LEFT_HAND, wrap)` in the build script.
- Put `Marker_LeftHand` where the support palm should be. For a narrow guard or pump use `wrap`
  below 1 for the weapon-built hand; hero hands are not resized.
- Name a pump-action support hand `Pump_<Look>` (`left_group="Pump"`).

## Known limits

- Hero hands are authored for a 0.35-wide handguard; on the Wisp's narrow shroud the fingers sit a
  little wide. A per-weapon left-hand pose would fix it (not built).
- Forearms are rigid; there is no IK. The fixed elbow points keep the forearms out of the camera.
