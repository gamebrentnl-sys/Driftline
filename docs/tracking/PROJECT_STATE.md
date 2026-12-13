# Project state

Snapshot of what actually exists on `main`. Updated by the integration thread on each re-scan.
**Last re-scan: 2026-12-13 05:15 (Amsterdam), `main` at `6374411` (PR 11 merged).**

## One-line summary

A playable prototype: Apex-style movement, projectile gunplay with shields, three legends with
abilities, a battle royale loop on a greybox arena, a map slice, lighting presets, one Blender-built
weapon (Kestrel AR) with arms, weapon VFX and one sci-fi interior. Visually it is still mostly
part-built geometry with Roblox's built-in materials; the AAA overhaul is in progress overnight
and the [vertical slice](VERTICAL_SLICE.md) has not passed yet.

## Per system

| System | On `main` | Tested in Studio by the person? | Notes |
|---|---|---|---|
| Movement (sprint, slide, slopes, mantle, wall bounce, lurch, superglide, …) | Yes (PR 1) | Yes, twice; two rounds of fixes after feedback. Latest techniques not yet confirmed | Debug readout still on by default |
| Gunplay (Kestrel AR, Wisp SMG, Breaker SG; recoil, ADS, shields, lag compensation, range) | Yes (PR 4, 5, 7) | Played; no formal sign-off | |
| Legends and abilities (Kestrel, Lumen, Halden) | Yes (PR 6, 7) | Not confirmed | Legend picker is a debug menu (L) |
| Match loop (lobby, drop ship, skydive, ring, champion) | Yes (PR 3) | Not confirmed | Debug short match starts 8 s after Play in Studio |
| Lighting presets + quality tiers | Yes (PR 2, 11) | PR 2 look approved; PR 11 (Frontier preset, zones, 5 presets) untested | |
| Map slice (Saltworks, Hollow Rest, Relay Post) | Yes (PR 2) | Not confirmed | Separate from the match arena |
| Kestrel AR viewmodel + arms (Blender) | Yes (PR 8) | Imported and seen in game; colours too light/blue, gloves too white (bug B1) | Needs a Studio import |
| Weapon VFX | Yes (PR 9) | Not confirmed | |
| Sci-fi kit + Coil Station interior | Yes (PR 10) | Not confirmed | Basis of the vertical-slice environment |
| HUD redesign, minimap, settings | No | — | HUD thread working |
| Audio | No (no sounds at all yet) | — | Audio thread working |
| Hero 3D models | No | — | Characters thread working (palettes/specs in PR 14) |
| Main menu, loading, branding | No | — | Frontend thread working |
| Networking hardening | No | — | Networking thread working |
| Automated tests | No | — | QA thread working |

## Open pull requests at last scan

| PR | Thread | What |
|---|---|---|
| [#12](https://github.com/gamebrentnl-sys/Driftline/pull/12) | graphics | Shared tracking docs (`docs/tracking/`) |
| [#13](https://github.com/gamebrentnl-sys/Driftline/pull/13) | world | Signs instead of floating area labels, POI tags |
| [#14](https://github.com/gamebrentnl-sys/Driftline/pull/14) | characters | Hero palette data and first-person glove specs |

## Where the documents are

The person's integration directive asks for twelve documents. Each one has exactly one home:

| Asked for | Lives in | Owner |
|---|---|---|
| MASTER_BACKLOG.md | [MASTER_BACKLOG.md](MASTER_BACKLOG.md) | integration |
| PROJECT_STATE.md | this file | integration |
| ARCHITECTURE.md | [ARCHITECTURE.md](ARCHITECTURE.md) | integration |
| ART_BIBLE.md | [ART_DIRECTION.md](ART_DIRECTION.md) (visual rules) + the world bible and character art bible from the world and characters threads | graphics, world, characters |
| ASSET_REGISTRY.md | [ASSET_REQUIREMENTS.md](ASSET_REQUIREMENTS.md) until the graphics thread's registry lands | graphics |
| IMPLEMENTATION_LOG.md | [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md) (per-PR log, all threads); [PROGRESS.md](PROGRESS.md) is the graphics thread's own log | integration |
| BUG_TRACKER.md | [BUG_TRACKER.md](BUG_TRACKER.md) | QA |
| TEST_RESULTS.md | written by the QA thread (`docs/tracking/TEST_RESULTS.md`) | QA |
| PERFORMANCE_REPORT.md | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) | graphics |
| CHANGELOG.md | [CHANGELOG.md](CHANGELOG.md) | graphics |
| BLOCKERS.md | [BLOCKERS.md](BLOCKERS.md) | integration |
| HANDOFF.md | [HANDOFF.md](HANDOFF.md) (Dutch morning report) | integration |

Links to files owned by other threads work once their PRs are merged.
