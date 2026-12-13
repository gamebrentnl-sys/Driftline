# Changelog (main)

## PR 36 — Blender props with baked PBR
- Reactor, crate and console as Blender meshes (tools/blender/build_props.py) with one baked
  texture set each (color with ambient occlusion, roughness, metalness, normal) made from the
  material library (tools/blender/prop_baker.py). FBX files in assets/models/props/.
- PropLibrary swaps the Part version for the mesh once imported (Studio step C); collision and
  lights stay from the Part version. Smoke test with a fake import (tools/luau-smoke/smoke_props.luau).

## PR 26 — Shield hit and break effects
- Shooter sees the target glow in its shield tier's color with colored sparks on every shield
  hit, and a flash, expanding ring, shards and a light pulse when the shield breaks.
  Tuning in GunplayConfig.Effects (ShieldFlashTime, ShieldFlashFill, ShieldHitSparks,
  ShieldBreakShards, ShieldBreakTime).
- Ability tells: sonar ping, Tideline wave and Tailwind streak get spark bursts, light pulses
  and a glowing ground edge ring. Timing and radius unchanged.

## PR 25 — Benchmark interior, smoke tests, review renders, preset picker
- Coil Station: entry corridor (low ceiling, recessed light channel, guide strips, pipe runs,
  cable tray), animated sliding doors on every opening (leaves never collide), hero reactor
  replacing the front coil, observation windows from the control room, dark skirting strips.
- Shadow-casting lights cut from 60 to 32 (fills no longer cast shadows).
- Two layout bugs fixed (negative part sizes over the control room door and corridor end).
- Luau smoke test on a Roblox API mock (tools/luau-smoke) and Blender review renders of the
  interior (tools/blender/render_interior.py, docs/renders/coil_station/).
- Graphics preset picker in the settings menu: GraphicsQuality.SupportsPlayerChoice.

## PR 15 — PBR material library
- 12 procedural tileable PBR sets, swatch FBX, Studio command-bar script for MaterialVariants, MaterialLibrary module (falls back to built-in materials until imported), SciFiKit uses it, asset registry.

## PR 12 — Tracking documents

## PR 11 — Rendering foundation
- Frontier default lighting preset, clouds, interior lighting zones, Low/Medium/High/Ultra/Cinematic presets.

## PR 10 — Sci-fi interior kit and Coil Station
- SciFiKit modules, Coil Station POI, teleport pad behind the spawn.

## PR 9 — Weapon VFX
- Muzzle flash, tracers in flash color, impacts with sparks/dust/scorch marks, ejected casings.

## PR 8 — Kestrel viewmodel
- Blender-script model + arms, ImportedViewmodel loader, reload hand motion, docs/ASSET_IMPORT.md.
