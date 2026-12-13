# Project state

Snapshot of what actually exists on `main`. Updated by the integration thread on each re-scan.
**Last re-scan: 2026-12-13 05:45 (Amsterdam), `main` at `1098482` (PR 34 merged). CI green: 126 unit tests, 16 security tests, interior smoke test.**

## One-line summary

A playable prototype: Apex-style movement, projectile gunplay with shields, three legends with
abilities, a battle royale loop on a greybox arena, a map slice, lighting presets, one Blender-built
weapon (Kestrel AR) with arms, weapon VFX and one sci-fi interior. Visually it is still mostly
part-built geometry with Roblox's built-in materials; the AAA overhaul is in progress overnight
and the [vertical slice](VERTICAL_SLICE.md) has not passed yet.

## Per system

| System | On `main` | Tested in Studio by the person? | Notes |
|---|---|---|---|
| Movement (sprint, slide, slopes, mantle, wall bounce, lurch, superglide, …) | Yes (PR 1) | Yes, twice; two rounds of fixes after feedback. Latest techniques not yet confirmed | Debug readout now behind F3 |
| Gunplay (Kestrel AR, Wisp SMG, Breaker SG; recoil, ADS, shields, lag compensation, range) | Yes (PR 4, 5, 7) | Played; no formal sign-off | |
| Weapon state machine, attachments, training bench (N), hit-validation security fixes | Yes (PR 21) | No | Unit tests cover the state machine and ammo ledger |
| Legends and abilities (Kestrel, Lumen, Halden) | Yes (PR 6, 7) | Not confirmed | Legend picker is a debug menu (L) |
| Match loop (lobby, drop ship, skydive, ring, champion) | Yes (PR 3) | Not confirmed | Debug short match starts 8 s after Play in Studio |
| Lighting presets + quality tiers | Yes (PR 2, 11) | PR 2 look approved; PR 11 (Frontier preset, zones, 5 presets) untested | |
| Map slice (Saltworks, Hollow Rest, Relay Post) | Yes (PR 2) | Not confirmed | Separate from the match arena |
| Kestrel AR viewmodel + arms (Blender) | Yes (PR 8) | Imported and seen in game; colours too light/blue, gloves too white (bug B1) | Needs a Studio import |
| Weapon VFX | Yes (PR 9) | Not confirmed | |
| Sci-fi kit + Coil Station interior | Yes (PR 10) | Not confirmed | Basis of the vertical-slice environment |
| Benchmark interior (corridor, sliding doors, reactor, observation windows) + review renders | Yes (PR 25) | No; headless smoke test builds it | Renders in `docs/renders/coil_station/` |
| PBR material library (12 sets), swatch FBX, asset registry | Yes (PR 15) | No; needs the Studio import | Falls back to built-in materials until imported |
| Shield hit/break VFX, ability tell VFX | Yes (PR 26) | No | |
| HUD redesign: minimap, compass, vitals, weapon panel, abilities, F3 developer overlay | Yes (PR 16, 22) | No | |
| In-game menu (P): Legends, Arsenal, Settings incl. graphics preset; minimap zones for Coil Station and map slice | Yes (PR 20, 25, 28) | No | |
| Wayfinding signs and POI tags | Yes (PR 13) | No | |
| Tracking docs (`docs/tracking/`) | Yes (PR 12 + this PR) | — | |
| Audio: engine, buses, weapon/footstep/combat/ability/UI sounds, ambience zones, music director | Yes (PR 34) | No | 109 original synthesized sounds in 25 files; silent until imported (step D) |
| Hero palettes + glove/sleeve specs | Yes (PR 14) | — | |
| Kestrel third-person model + procedural third-person animation | Yes (PR 24) | No | Needs import step C; without it players keep their own avatar |
| Kestrel first-person arms (hero gloves/sleeves) | FBX only (PR 37) | No | Viewmodel code doesn't load it yet |
| Tidewall location (WorldKit, art bible) in the match arena | Yes (PR 33) | No; route validator runs in Studio | Old Observatory planned; Glasshouse in PR 38 |
| Main menu, loading, branding | No (PR 36 open) | — | HUD hides itself while a frontend stage owns the camera (PR 31) |
| Networking hardening: RemoteGuard (validation + rate limits), movement monitor, ability/match remote checks | Yes (PR 19, 27) | Security tests in CI; not played | Fixed a P1 cooldown-reset exploit. Movement monitor needs a Studio check for false corrections |
| Automated tests (Lune, headless) + static analysis | Yes (PR 17, 23, 30) | Run in CI on every PR | 119 unit + 16 security tests |

## Open pull requests at last scan

| PR | Thread | What |
|---|---|---|
| [#36](https://github.com/gamebrentnl-sys/Driftline/pull/36) | frontend | Loading screen, 3D hangar main menu, legend/weapon staging, match intro and results |
| [#38](https://github.com/gamebrentnl-sys/Driftline/pull/38) | world | Glasshouse location |

## Where the documents are

The person's integration directive asks for twelve documents. Each one has exactly one home:

| Asked for | Lives in | Owner |
|---|---|---|
| MASTER_BACKLOG.md | [MASTER_BACKLOG.md](MASTER_BACKLOG.md) | integration |
| PROJECT_STATE.md | this file | integration |
| ARCHITECTURE.md | [ARCHITECTURE.md](ARCHITECTURE.md) | integration |
| ART_BIBLE.md | [ART_DIRECTION.md](ART_DIRECTION.md) (visual rules) + the world bible and character art bible from the world and characters threads | graphics, world, characters |
| ASSET_REGISTRY.md | [`assets/registry.json`](../../assets/registry.json) (machine-readable, written by `tools/blender/asset_registry.py`) + [ASSET_REQUIREMENTS.md](ASSET_REQUIREMENTS.md) | graphics |
| IMPLEMENTATION_LOG.md | [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md) (per-PR log, all threads); [PROGRESS.md](PROGRESS.md) is the graphics thread's own log | integration |
| BUG_TRACKER.md | [BUG_TRACKER.md](BUG_TRACKER.md) | QA |
| TEST_RESULTS.md | CI runs (GitHub Actions) for automated results; [docs/qa/BASELINE.md](../qa/BASELINE.md) and [docs/qa/STUDIO_TEST_CHECKLIST.md](../qa/STUDIO_TEST_CHECKLIST.md) for Studio results; [docs/COMBAT_TEST_MATRIX.md](../COMBAT_TEST_MATRIX.md) | QA, gunplay |
| PERFORMANCE_REPORT.md | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) | graphics |
| CHANGELOG.md | [CHANGELOG.md](CHANGELOG.md) | graphics |
| BLOCKERS.md | [BLOCKERS.md](BLOCKERS.md) | integration |
| HANDOFF.md | [HANDOFF.md](HANDOFF.md) (Dutch morning report) | integration |

Links to files owned by other threads work once their PRs are merged.
