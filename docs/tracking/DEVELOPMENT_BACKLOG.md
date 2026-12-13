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
| 7 | Character visual design | characters thread | — | Handed off 2026-12-13 |
| 8 | Character models and third-person animations | characters thread | — | Handed off 2026-12-13 |
| 9 | Environment: Tidewall, Old Observatory, Glasshouse + new location concepts | graphics | pending | Benchmark interior first. Coordinate Arena.luau with HUD thread |
| 10 | Combat VFX (muzzle, tracers, impacts, casings) | graphics | implemented | PR 9 |
| 10b | Shield hit / break effects | graphics | implemented | PR 26: tier-colored glow + sparks per hit, ring/flash/shards on break. Untested in Studio |
| 11 | Ability VFX | graphics | in progress | PR 26: sonar ping, Tideline wave and Tailwind streak get spark bursts, light pulses and a glowing ground edge. Deployables still greybox |
| 12 | HUD and menus | HUD thread | — | |
| 13 | Audio integration | HUD thread | — | |
| 14 | Optimization | graphics | in progress | Decor tag + presets; shadowed lights 60 → 32 in Coil Station (PR 25) |
| 15 | Regression testing | HUD thread | — | |
| 16 | Final visual refinement | graphics | pending | |
| 17 | Blender mesh props with baked PBR (reactor, crate, console) | graphics | implemented | PR 36. Needs Studio step C. Walls/floors/doors stay Part-built (variable sizes); next candidates: door frame, light fixture, vent |
