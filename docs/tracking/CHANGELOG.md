# Changelog (main)

## PR 21 — Combat systems
- Weapon state machine (draw, fire, reload markers, inspect on T, disabled on death) shared and unit-tested;
  WeaponEvents bus for viewmodel, HUD and audio.
- Server AmmoLedger and HitValidation (pure, tested): fixes B5, G1, G2, G3, G5, G7.
- Data-driven attachments (optics, barrels, mags, stocks, modules), server-checked, outside live matches only.
- Hit feedback: tier-tinted shield hitmarker, refused shots shown in Studio only.
- Training: moving dummies at 15/30/60 m, TTK readout, bench on N (attachments, accuracy, debug),
  shielded dummies inside the Coil Station. Test matrix: docs/COMBAT_TEST_MATRIX.md.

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
