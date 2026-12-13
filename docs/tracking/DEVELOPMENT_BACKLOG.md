# Development backlog

Priorities follow the overnight directive (2026-12-13). Status: pending / in progress /
implemented (on main, untested in Studio) / tested / blocked / completed.

| # | Task | Owner | Status | Notes |
|---|---|---|---|---|
| 1 | Project audit and recoverable baseline | graphics | completed | Baseline = `main` at merge of PR 10 (commit 817143b). Rollback steps in NEXT_STEPS.md |
| 2 | Critical bug fixes | graphics | pending | None known that block graphics work; see BUG_TRACKER.md |
| 3 | Rendering foundation: Frontier preset, interior lighting zones, 5 graphics presets | graphics | implemented | PR 11 (merged) |
| 4 | Benchmark interior (corridor, reactor, observation windows, mechanical doors) | graphics | implemented | PR 25. Smoke-tested on a mock and rendered in Blender; untested in Studio |
| 5 | PBR material library (12 tileable sets + MaterialVariants), asset registry | graphics | implemented | PR 15. Needs Studio step B (import + paste). Coil Station kit uses it automatically |
| 6 | First-person weapon presentation (models, viewmodel, FP animation) | weapons thread | — | Handed off 2026-12-13. Notes: Kestrel reads too light/blue and gloves too white in Studio (B1); the material library's TacticalPolymer/Rubber/TechFabric/BrushedAluminum sets fit guns and gloves; ImportedViewmodel keeps SurfaceAppearance if present |
| 7 | Character visual design | characters thread | implemented | Art bible, 9-hero roster (3 playable, 6 concepts not activated), Kestrel sheet, glove/sleeve and portrait/icon specs in docs/characters/. HeroVisuals.luau palette data (PR 14, PR 24) |
| 8 | Character models and third-person animations | characters thread | implemented | Kestrel body + armor FBX (65 meshes, 18.3k tris) and FP arms FBX, HeroArmor runtime, procedural 3rd-person layers (PR 24). Untested in Studio; needs imports in ASSET_IMPORT.md. Authored animations, textures: need artist |
| 9 | Environment: Tidewall, Old Observatory, Glasshouse + new location concepts | graphics | pending | Benchmark interior first. Coordinate Arena.luau with HUD thread |
| 10 | Combat VFX (muzzle, tracers, impacts, casings) | graphics | implemented | PR 9 |
| 10b | Shield hit / break effects | graphics | implemented | PR 26: tier-colored glow + sparks per hit, ring/flash/shards on break. Untested in Studio |
| 11 | Ability VFX | graphics | implemented | PR 26: tells (sonar, wave, streak). PR 39: finished look for gate, Breakwall, Sonar Dart, Anchor Post (materials, emitters, fins, hazard marks, small lights); hit boxes unchanged (smoke-tested). Untested in Studio |
| 12 | HUD and menus | HUD thread | — | |
| 13 | Audio integration | HUD thread | — | |
| 14 | Optimization | graphics | in progress | Decor tag, presets, shadowed lights 60 → 32 (PR 25), client shadow budget per preset + casing caps (PR 39). Needs Studio measurements (PERFORMANCE_REPORT) |
| 15 | Regression testing | HUD thread | — | |
| 16 | Final visual refinement | graphics | pending | |
| 17 | Blender mesh props with baked PBR | graphics | implemented | Reactor, crate, console (PR 39); door frame, light fixture, vent (PR 43); Tidewall pump housing, sluice gates, hoist drums, valves, elbows. Needs Studio step F. Walls/floors stay Part-built (variable sizes) |
