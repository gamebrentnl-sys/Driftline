# Project state

Snapshot of what actually exists on `main`. Updated by the integration thread on each re-scan.
**Last re-scan: 2026-12-13 08:41 (Amsterdam), `main` at `3b5b3b6` (PR 51 merged).** CI green:
format, lint, build, Lune unit tests, security tests, static analysis, interior and viewmodel smoke
tests. About 42,700 lines of Luau in 184 files.

## One-line summary

A prototype of every system, plus a first AAA art pass. Apex-style movement. Projectile gunplay
with a weapon state machine and attachments. Three legends. The battle royale loop on an arena
that now holds the authored Tidewall, Old Observatory and Glasshouse. The Coil Station benchmark
interior. Blender-built weapons, hero and props with baked PBR. A new HUD and menus, a 3D hangar
main menu, original synthesized audio and hardened networking. **None of the overnight work has
been played in Roblox Studio.** Most new art only shows up after the person's Studio import (see
[ASSET_IMPORT.md](../ASSET_IMPORT.md), steps B–H). Until then the game falls back to placeholders
and silence. The [vertical slice](VERTICAL_SLICE.md) is nearly complete on the code side: walls
and floors are still part-built and sight alignment is unverified. Every Studio check is still open.

## Per system

| System | On `main` | Played in Studio? | Notes |
|---|---|---|---|
| Movement (sprint, slide, slopes, mantle, wall bounce, lurch, superglide, …) | PR 1 | Yes, before the night (two rounds of fixes) | Unchanged overnight apart from ignoring input while the menu is open (PR 35) |
| Gunplay core (recoil, ADS, shields, lag compensation, range) | PR 4, 5, 7 | Played before the night | |
| Weapon state machine, ammo ledger, attachments, training bench (N), Coil Station dummies, security fixes | PR 21, 29 | No | Unit-tested |
| Weapons: Kestrel AR v2, Wisp SMG, Breaker SG (Blender, baked PBR), layered viewmodel animation, hero arms | PR 8, 37, 41 | Old Kestrel imported once; v2 not | Import steps E, G, H. Smoke test checks every state at 30/60/144 FPS |
| Legends and abilities (Kestrel, Lumen, Halden) | PR 6, 7, 19 | Not confirmed | |
| Ability and shield VFX, deployable looks | PR 26, 39 | No | |
| Kestrel third-person character + procedural animation | PR 24 | No | Import step C; without it, players keep their own avatar |
| Match loop (lobby, drop ship, skydive, ring, champion) + match stats | PR 3, 36 | Not confirmed | |
| World: Tidewall, Old Observatory, Glasshouse in the match arena; distant scenery; Tidewall machinery meshes | PR 33, 38, 42, 45, 46 | No | Route validator probes run in Studio |
| Coil Station benchmark interior + mesh props (reactor, crate, console, door frame, light fixture, vent) | PR 10, 25, 39, 43 | No | Renders in `docs/renders/coil_station/`. Props need import step F |
| Lighting presets, interior zones, 5 graphics presets, shadow budget, per-area bloom | PR 2, 11, 39, 43 | PR 2 look approved; the rest not | |
| PBR material library (12 sets) | PR 15 | No | Import step B |
| HUD (minimap, compass, vitals, weapon panel, abilities, prompts), F3 developer overlay | PR 16, 20, 22, 31 | No | |
| In-game menu (P): Legends, Arsenal, Settings | PR 20, 25, 28, 35 | No | |
| Frontend: loading screen, 3D hangar main menu, legend/weapon staging, match intro, results, branding | PR 36 | No | Hangar at (-6000, 400, -6000) |
| Audio: engine, buses, 109 original sounds in 25 files, ambience zones, music | PR 34 | No | Silent until import step D |
| Networking: RemoteGuard, movement monitor, remote checks | PR 19, 27, 29 | No | Movement monitor runs in observe mode |
| Automated tests + CI | PR 17, 23, 30, 32, 44 | — | CI installs tools via the GitHub API since PR 44 (fixes the 403 flake) |

## Open pull requests at last scan

None.

## Where the documents are

The person's integration directive asks for twelve documents. Each one has exactly one home:

| Asked for | Lives in | Owner |
|---|---|---|
| MASTER_BACKLOG.md | [MASTER_BACKLOG.md](MASTER_BACKLOG.md) | integration |
| PROJECT_STATE.md | this file | integration |
| ARCHITECTURE.md | [ARCHITECTURE.md](ARCHITECTURE.md) | integration |
| ART_BIBLE.md | [ART_DIRECTION.md](ART_DIRECTION.md) (visual rules), [docs/WORLD.md](../WORLD.md) (world bible), [docs/characters/ART_BIBLE.md](../characters/ART_BIBLE.md) (characters) | graphics, world, characters |
| ASSET_REGISTRY.md | [`assets/registry.json`](../../assets/registry.json) + [ASSET_REQUIREMENTS.md](ASSET_REQUIREMENTS.md) | graphics |
| IMPLEMENTATION_LOG.md | [IMPLEMENTATION_LOG.md](IMPLEMENTATION_LOG.md) (every PR); [PROGRESS.md](PROGRESS.md) is the graphics thread's own log | integration |
| BUG_TRACKER.md | [BUG_TRACKER.md](BUG_TRACKER.md) | QA |
| TEST_RESULTS.md | [docs/qa/QA_REPORT.md](../qa/QA_REPORT.md) (overnight summary); CI runs (GitHub Actions); [docs/qa/BASELINE.md](../qa/BASELINE.md), [docs/qa/STUDIO_TEST_CHECKLIST.md](../qa/STUDIO_TEST_CHECKLIST.md), [docs/COMBAT_TEST_MATRIX.md](../COMBAT_TEST_MATRIX.md) | QA, gunplay |
| PERFORMANCE_REPORT.md | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) (budgets only; no in-engine numbers) | graphics |
| CHANGELOG.md | [CHANGELOG.md](CHANGELOG.md) | graphics |
| BLOCKERS.md | [BLOCKERS.md](BLOCKERS.md) | integration |
| HANDOFF.md | [HANDOFF.md](HANDOFF.md) (Dutch morning report) | integration |
