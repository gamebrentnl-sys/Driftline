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
| B4 | P1 | Tactical cooldown bypass: any client can fire the `SelectLegend` debug request at any time, also on live servers. `AbilityService.setLegend` refills tactical charges, so switching legend away and back refills Q instantly, unlimited. | pre-existing | QA code review | pending (routed) | abilities / networking-security thread |
| B5 | P2 | Lag-comp rewind cap can be exceeded: `onFire` accepts a client `fireTime` up to ~1 s + ping in the past, and hit validation rewinds from `fireTime + flightTime`, so a shooter can claim hits against where a target was up to ~1 s ago (the whole hitbox history) instead of the 0.45 s `MaxRewind`. | pre-existing | QA code review | pending (routed) | gunplay / networking-security thread |
| B6 | P3 | A NaN `shotId` sent to the Fire remote throws a server error (`table index is NaN`) after one round of ammo is already deducted. Only a modified client can do this; effect is error spam in server logs. | pre-existing | QA code review | pending (routed) | gunplay thread |
| B7 | P3 | luau-lsp reports 15 type diagnostics (nil-able values, `unknown` from `GetAttribute`, one implicit return in `GunplayServer.onFire`). Reviewed: none is a runtime bug today, but they hide real ones. | pre-existing | luau-lsp 1.62.0 | pending | owners of each file, low priority |

## Closed

| ID | Sev | Bug | Origin | Status | Fix |
|---|---|---|---|---|---|
| B2 | P2 | Outdoor scene washed out and pastel | pre-existing | implemented, untested in Studio | Frontier preset (PR 11) |
| B3 | P3 | StyLua sometimes needs two passes on new files (CI fails on the first) | tooling | completed | Run `stylua src` twice before committing |

## Repro steps

**B4** (needs a modified client or the L debug menu on a non-Studio server)
1. Join a live server (not Studio). Legend Kestrel.
2. Press Q twice: Tailwind charges 0, cooldown running.
3. Fire `AbilityRemotes.Debug:FireServer("SelectLegend", "Lumen")`, then `("SelectLegend", "Kestrel")`.
4. Expected: charges stay at 0 (or switching is refused mid-match). Actual: 2 charges, ready to use.
Suggested fix: allow `SelectLegend` only while the match is in the lobby state (or only when `cheatsAllowed()`), and/or carry tactical state across a switch.

**B5**
1. Shooter sends `Fire` with `fireTime = serverNow - 0.9` (inside the accepted window).
2. Sends `Hit` with `flightTime ≈ 0.05` at the position the target occupied ~0.9-1.3 s ago.
3. Expected: rejected (rewind > 0.45 s). Actual: `wasInside` checks `[fireTime + flight − window, fireTime + flight + 0.05]`, which reaches ~0.8-1.0 s back (limited only by the 1 s history), so it is accepted.
Suggested fix: clamp the accepted `fireTime` to `now − ping − MaxRewind − FireTimeTolerance`, or measure the rewind from server receive time.

**B6**
1. `GunplayNet` Fire remote: `FireServer("Kestrel", 0/0, serverNow, headPosition, {lookVector})`.
2. Server output shows `table index is NaN`; that client's ammo count drops by 1.
Suggested fix: reject `shotId ~= shotId` together with the other type checks.
