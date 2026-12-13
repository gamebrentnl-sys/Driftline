# Bug tracker

Owned by the QA thread. Other threads: add a row when you find something, and
tell the QA thread; QA keeps IDs, severities and statuses consistent.

**Severity** (from the QA brief)
- **P0 critical**: game cannot start, players cannot spawn, data corruption, major security hole, combat fully broken, unrecoverable match state.
- **P1 high**: broken movement / weapons / abilities, major replication errors, persistent camera failure, severe performance regression.
- **P2 medium**: animation defects, HUD inconsistencies, wrong VFX, minor collision, wrong materials, wrong audio.
- **P3 low**: minor clipping, small layout issues, cosmetic, polish.

**Status**: pending · in progress · implemented (untested) · tested · blocked · completed · won't fix.
**Origin**: *pre-existing* = present at the QA baseline (main `6374411`, 2026-12-13 04:02 UTC); *regression* = introduced after it.

## Open

| ID | Sev | Bug | Origin | Found by | Status | Owner / route |
|---|---|---|---|---|---|---|
| B1 | P2 | Kestrel body reads light steel-blue and gloves noisy white in Studio | pre-existing | person, screenshot 2026-12-13 | pending | weapons thread |
| B5 | P2 | Lag-comp rewind cap can be exceeded: `onFire` accepts a client `fireTime` up to ~1 s + ping in the past, and hit validation rewinds from `fireTime + flightTime`, so a shooter can claim hits against where a target was up to ~1 s ago (the whole hitbox history) instead of the 0.45 s `MaxRewind`. Not covered by G2 (that is NaN only). | pre-existing | QA code review | implemented in PR 21, unit-tested (GunplayCore.spec B5); Studio untested | gunplay thread |
| G1 | P1 | `flightTime = NaN` passes the range check and makes the path check and wall re-trace pass. Deployable hits have no rewind step, so a real shot can damage an enemy deployable anywhere, through walls. | pre-existing | networking audit (PR 19, NETWORK_SECURITY.md §4) | implemented in PR 21, unit-tested (GunplayCore.spec G1); Studio untested | gunplay thread |
| G2 | P3 | `fireTime = NaN` passes the fire-time window (hits then fail the rewind, so no damage). | pre-existing | networking audit | implemented in PR 21, unit-tested; Studio untested | gunplay thread |
| G3 | P3 | `shotId = NaN` throws `table index is NaN` after a round of ammo is spent (only hurts the sender; server error spam). Also found by QA review (was B6). | pre-existing | networking audit + QA review | implemented in PR 21, unit-tested; Studio untested | gunplay thread |
| G4 | P1 | Muzzle tolerance grows with client-reported `AssemblyLinearVelocity`; faking a huge velocity lets bullets start far from the player (around corners). | pre-existing | networking audit | fixed in PR 29 (server-observed speed); Studio untested | gunplay + networking threads |
| G5 | P3 | Firing is accepted while in the drop ship or skydiving. | pre-existing | networking audit | implemented in PR 21 (`inNoFireState`); not unit-testable headlessly; Studio untested | gunplay thread |
| G6 | P2 | `ShotFired` goes reliably to every player with all pellet directions (network cost with 45 players). | pre-existing | networking audit | fixed in PR 29 (unreliable, 600 m filter); Studio untested | gunplay thread |
| G7 | P3 | A non-Instance `hitPart` makes `Deployables.fromPart` throw and drops the rest of that hit batch (self-only). | pre-existing | networking audit | implemented in PR 21 (`typeof(hitPart)` check); Studio untested | gunplay thread |
| MV1 | P1 | No server check of movement: speed, teleport and fly hacks are invisible to the server. | pre-existing | networking audit | mitigated in PR 19 (MovementMonitor logs, Observe mode); real fix is the Server Authority port | movement + networking threads |
| B8 | P3 | Viewmodel never gets movement state: `GunplayController` calls `Viewmodel.new(movement)` ("the viewmodel may read movement state itself (slide/air poses)"), but `Viewmodel.new()` takes no arguments, so the argument is dropped and no slide/air pose exists. Integration gap between gunplay (PR 21) and the viewmodel. Found by luau-lsp (`GunplayController.luau(85,34)`). | regression (after baseline) | QA re-run 04:50 UTC | pending (routed) | weapons thread (viewmodel) |
| B9 | P2 | CI "Unit tests" job failed on main `a703777` at "Install Rokit": raw.githubusercontent.com returned 403 to the runner, even with curl retries. Not a code failure; later merges were green. | regression (CI) | QA re-run | implemented: Rokit now comes from the GitHub release via `gh release download` with the workflow token, and the luau-lsp definitions via the GitHub API | QA thread |
| B7 | P3 | luau-lsp reports type diagnostics (15 at baseline, 21 on main `070b691`) (nil-able values, `unknown` from `GetAttribute`, one implicit return in `GunplayServer.onFire`). Reviewed: none is a runtime bug today, but they hide real ones. | pre-existing | luau-lsp 1.62.0 | pending | owners of each file, low priority |

## Closed

| ID | Sev | Bug | Origin | Status | Fix |
|---|---|---|---|---|---|
| B2 | P2 | Outdoor scene washed out and pastel | pre-existing | implemented, untested in Studio | Frontier preset (PR 11) |
| B4 / A1 | P1 | Tactical cooldown bypass: `Debug.SelectLegend` worked on live servers at any time and refilled charges (found independently by QA review and the networking audit). | pre-existing | implemented in PR 19 (merged), untested in Studio | Lobby-only, same-legend no-op, rate limit |
| A2 | P3 | Slipstream passive trusted client-reported speed | pre-existing | implemented in PR 19 (merged), untested | Server-measured speed |
| A3 | P3 | Ability `requestId`/`slot` not range-checked | pre-existing | implemented in PR 19 (merged), untested | Range checks |
| M1 | P3 | Skydive `Landed` accepted at any height | pre-existing | implemented in PR 19 (merged), untested | Ground within 30 studs |
| B3 | P3 | StyLua sometimes needs two passes on new files (CI fails on the first) | tooling | completed | Run `stylua src` twice before committing |

## Repro steps

**B5**
1. Shooter sends `Fire` with `fireTime = serverNow - 0.9` (inside the accepted window).
2. Sends `Hit` with `flightTime ≈ 0.05` at the position the target occupied ~0.9-1.3 s ago.
3. Expected: rejected (rewind > 0.45 s). Actual: `wasInside` checks `[fireTime + flight − window, fireTime + flight + 0.05]`, which reaches ~0.8-1.0 s back (limited only by the 1 s history), so it is accepted.
Suggested fix: clamp the accepted `fireTime` to `now − ping − MaxRewind − FireTimeTolerance`, or measure the rewind from server receive time.

G1-G7, MV1 and A1-A3 repro steps: `docs/NETWORK_SECURITY.md` section 4 (PR 19).
