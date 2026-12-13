# Downed, revive, banners and respawn beacons

Built from `docs/specs/01-downed-revive-respawn.md`. Server decides everything; the client only
shows state and obeys the movement lock. **There are no new remotes**: prompts and attributes only.
Not tested in Studio yet: see "Studio test" below. All numbers live in
`src/shared/Downed/DownedConfig.luau`.

## What happens

1. **Down.** Lethal damage (any source that goes through `Combat.applyDamage`, ring included) does not
   kill a character while another squadmate is **standing**. Health becomes the downed pool (100),
   the shield is cleared, attribute `DriftlineDowned` is set. Alone on the squad, or with the rest
   downed, you die.
2. **Crawl.** The downed client crawls at 30% speed, cannot jump, slide, crouch or sprint, the gun is
   holstered (server also refuses fire/equip/reload and abilities). Bleedout is 90 / 60 / 30 / 15 s
   for your 1st/2nd/3rd/4th+ knock. Shots hit the pool and ignore shields; pool 0 is a normal death.
3. **Revive.** A standing squadmate holds `E` on you for 5 s (ProximityPrompt `DownedRevivePrompt`).
   Letting go cancels; bleedout is paused while someone revives; only one reviver counts. Result:
   20 health, no shield. The server times the hold itself, so a faked `Triggered` is refused.
4. **Death and banner.** If you die (bleedout, pool 0, character reset) while a squadmate stands,
   you are *dead but recoverable*: a banner appears where you died. Squadmates take it (hold `E`,
   1 s) and carry it. Uncollected banners expire after 90 s (you are then out for good). A carrier
   who goes down or leaves puts the banners back on the ground (no expiry).
5. **Beacon + pod.** At a respawn beacon the carrier holds `E` for 5 s; the oldest banner is spent
   and its owner drops in a pod from 120 studs, invulnerable for the fall (6 s) plus 3 s, with
   100 health. Once per player per match, beacon cooldown 20 s, beacons stop working from ring
   round 6.
6. **Squad wipe.** When nobody on a squad is standing, every downed member dies at once, banners are
   destroyed, recoverable members are out for good and the squad's placement is set (same rule as
   before: placement = squads still alive). A revive and a wipe in the same instant resolve in the
   order the server handles them (single thread, one writer).
7. **Spectate.** `CharacterAutoLoads` is off during a match. A dead player whose squad still has a
   standing member watches a squadmate (Left/Right arrows or gamepad bumpers switch) and sees the
   banner timer. Everyone is loaded back into the lobby when the match ends.

## Files

| File | Role |
|---|---|
| `shared/Downed/DownedConfig`, `DownedMath`, `DownedShared` | numbers, pure rules (Lune tested), attribute/tag names |
| `server/Downed/DownedService` | state machine, bleedout loop, revive, wipe, respawn |
| `server/Downed/Banners`, `Beacons`, `Pod`, `Holds` | banner records, beacon models, drop pod, server-timed prompt holds |
| `server/Downed/TestMode` | Studio-only dummy squadmates and test actions |
| `server/Match/MatchService`, `Roster` | routes `Humanoid.Died`, squad rules (`standingCount`, `wipeCheck`, `markRecoverable`, `revive`) |
| `server/Gunplay/Combat` | `setLethalInterceptor`, `Combat.Downed`, `DriftlineInvulnerable`, downed pool |
| `client/Downed/DownedClient`, `DownedHud`, `Spectate` | movement lock + camera + audio events, HUD, dead-player view |

## Interfaces other systems can use

- Character attributes: `DriftlineDowned`, `DriftlineDownEndsAt`, `DriftlineDownStartedAt`,
  `DriftlineDownDuration`, `DriftlineReviveProgress` (0-1), `DriftlineReviving` (bool, also set
  while holding a banner/beacon prompt), `DriftlineInvulnerable`, `DriftlineInPod`.
- Player attributes: `DownCount`, `DeadRecoverable`, `DriftlineAwaitingRespawn`, `BannerEndsAt`,
  `BannersCarried`, `Respawns`, `StatKnocks`, `StatRevives`.
- Tags: `DriftlineBanner`, `DriftlineBeacon`, `DriftlinePingable` (`PingKind` = `"Banner"` or
  `"Beacon"`, `PingLabel`). Beacon sites from the map: parts tagged `DriftlineRespawnBeaconSite`.
- `DownedService.isDowned(character)`, `Combat.Downed` event, `Combat.setLethalInterceptor`,
  `downedService.onDeathBox(combatant, position)` (loot spec 02 replaces the no-op).
- `MovementModifiers.lock` (client): `{ speedMultiplier, jumpBlocked, slideBlocked, crouchBlocked, sprintBlocked }`.
- Kill feed: knockdowns and deaths send one structured `Kill` event on the existing match remote
  (`MatchShared.Events.Kill`, payload built by `Shared/Match/KillEvent`): `victim`, `victimUserId`,
  `killer`, `killerUserId`, `weaponId`, `kind` (`kill` / `knock` / `finish` / `ring`), `headshot`, `knock`.
  The server builds it from `Combat.creditFor(character)` (last damage: attacker, weapon, headshot,
  source, whether the victim was already downed; ignored after 10 s). The ring, bleedout and resets
  name no killer. A death announced this way is not repeated as a text line.
- Audio events emitted by `DownedClient`: `Downed`, `BleedHeartbeat`, `ReviveStart`, `ReviveComplete`,
  `PodFall`, `PodLand`. Sound files are not mapped yet; missing sounds are silent.

## Decisions on the spec's open questions

| Question | Decision |
|---|---|
| Beacon reuse | Reusable, 20 s cooldown per beacon (`Beacon.CooldownSeconds`) |
| Late-game beacons | Disabled from ring round 6 (`Beacon.DisableFromRound`) |
| Pod height / time | 120 studs, 6 s fall (`Pod.*`) |
| Crawl speed | 30% of walk speed, to be tuned after playing |
| Beacon sites | Placeholder spots around the map centre until the map spec places `DriftlineRespawnBeaconSite` parts |

## Deviations from the spec (so the next thread knows)

- No `DownedMain.server.luau`: `MatchService` creates and starts `DownedService`, which keeps the
  interceptor, match hooks and the service in one place.
- Delivered as two PRs instead of four (core + revive + banners + beacons + pod + HUD, then polish
  and docs), because the pieces share one state machine.
- Not built (spec 9 "polish"): third-person crawl pose, blue rim-light and particle VFX, minimap
  blips, `StatKnocks/Revives` on the end screen (they exist as player attributes). The downed
  character is not yet visibly different to enemies.
- `MovementMonitor`/`MovementCheck` were not given a crawl-speed ceiling: crawling is slower than
  walking so it cannot trigger a false correction, but a hacker who runs while downed is not flagged
  yet. The pod and beacon teleports use `MovementHandoff` ("Pod"), which the monitor already skips.
- The security self-test does not cover the prompt checks (they need real prompts). The hold-timing
  rule itself is unit tested in `DownedMath.holdComplete`.
- Dummies (test squadmates) respawn instantly in place at the beacon, no pod, with a fresh Humanoid.

## Studio test (you, on Windows)

1. Open the project in Studio. Select **Workspace** in the Explorer, and in Properties add the
   attribute (Attributes section, "+") `DriftlineDownedTest` of type boolean, value true. Optionally also
   `DriftlineDownedBleedout`, number, `15` (shortens every bleedout to 15 s).
2. Press Play (one player). Join the debug match and finish the drop. Two blue dummy squadmates stand
   next to you.
3. In the Command bar (View > Command Bar) switch to the server (the **Client/Server** toggle in the
   Test tab, "Current: Server") and run, one at a time:
   `workspace:SetAttribute("DriftlineDownTestAction", "down")` knocks one dummy.
   Walk up to it, hold **E** for 5 s: it stands with 20 health.
   `...Action", "kill")` kills a dummy: a banner appears; hold **E** 1 s to take it; run to a beacon
   (`...Action", "spawnbeacon")` builds one in front of you) and hold **E** 5 s: the dummy is back.
4. To test yourself: `workspace:SetAttribute("DriftlineDownTestTarget", "self")` then action `down`:
   you crawl; use `...Target", "dummy")` and action `revive` to get up.
5. Real 2-player test (Test tab > Clients and Servers, 2 players): shoot your friend until they
   crawl, then revive them. See `docs/qa/STUDIO_TEST_CHECKLIST.md` section 9.
