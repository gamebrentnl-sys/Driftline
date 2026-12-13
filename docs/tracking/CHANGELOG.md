# Changelog (main)

## Weapons and viewmodel pass (branch claude/project-thread-vgq3ns)
- Kestrel AR v2: layered receiver, two-tier side plates, recessed hex screws, engraved markings,
  vents, flared magwell, fluted barrel, aperture + hooded post sights, moving bolt, trigger and
  charging handle; baked PBR (paint wear, grime, grain, knurling). Blue/yellow/cyan identity.
- Wisp SMG (hex reflex sight with glass lens) and Breaker SG (pump with riding hand, side-saddle)
  built to the same standard. 24-weapon concept sheet: docs/weapons/ARSENAL.md.
- Viewmodel rewritten as animation layers on exact (closed-form) springs: camera-turn and body
  inertia, landing, strafe tilt, step bob synced to distance, breathing, slide/crouch/air poses,
  equip overshoot, reload with mag drop and seat knock, empty charge, inspect track, ability
  gesture, damage flinch, bolt/trigger mechanics, coil heat, mag window, live ammo screen.
- Gloves/sleeves/armor take the hero's colors (HeroVisuals). Smoke test: tools/luau-smoke/smoke_viewmodel.luau.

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
