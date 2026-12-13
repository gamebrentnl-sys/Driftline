# 01 · Downed state, revives, banners and respawn beacons

Status: **Ready to build** · Depends on: nothing · Written 2026-12-13 from `main` `a5066f7` ·
Build threads: one thread, 4 PRs (section 12). Index and shared rules: [README.md](README.md).

## 1. Goal and feel

A trio is the unit of play. Losing all your health must not remove you from the match straight
away: you go **down**, crawl slowly, can be shot to death, finished by a timer, or **revived** by a
squadmate. A squadmate who dies for good leaves a **banner**. Another squadmate collects it within a
time window and carries it to a **respawn beacon**, which drops the dead player back into the
match. A squad is out only when nobody on it is standing.

How it should feel (genre-standard, same rhythm as Apex):

- Going down is a sharp event: the screen drains, the weapon lowers, the squad is told, the
  attacker gets a clear "knock" confirmation. The downed player still has agency (crawl, ping
  later, watch the fight) but cannot fight.
- Reviving is a 5 s commitment: the reviver is stuck in place, visible and vulnerable, so the
  decision "revive now or take the fight first" matters.
- A dead teammate is recoverable but costs time and risk: a 90 s banner window, a trip to a
  beacon, a 5 s use time, and a visible drop pod announcing your position.

## 2. Researched behaviour

Numbers marked ✔ come from a wiki page read on 2026-12-13 ([Health](https://apexlegends.wiki.gg/wiki/Health),
[Banner Card](https://apexlegends.wiki.gg/wiki/Banner_Card),
[Respawn Beacon](https://apexlegends.wiki.gg/wiki/Respawn_Beacon),
[Knockdown Shield](https://apexlegends.wiki.gg/wiki/Knockdown_Shield)). ≈ means a community figure we
could not confirm, and ✎ means our own design decision. The build thread must put every number in
`DownedConfig` so it can be tuned after the person plays.

| Topic | Reference behaviour | Driftline value |
|---|---|---|
| Downed health pool | 100 ✔ | 100 |
| Bleedout timer by knock count | 90 s first, 60 s second, 30 s third, 15 s after ✔ | same; the count is per player per match |
| Revive hold time | 5 s ✔ | 5 s |
| Health after revive | 20 + remaining shield ✔ | 20 health, shield kept (no shield change) |
| Banner retrieval window | 90 s from death ✔ | 90 s |
| Banner craft cost | 30 materials ✔ (crafting exists only with materials) | out of scope; no crafting, banner drops automatically |
| Beacon use time | 5 s (page also says 6) ✔ | 5 s |
| Respawn arrival | small ship, visible and audible to others ✔ | drop pod, see 6.6 |
| Respawn kit | 2 syringes, 2 shield cells, level-1 knockdown shield, 2 stacks of ammo per weapon; keeps helmet and evo shield; abilities reset ✔ | health full 100, shield = tier held at death (spec 02 later), tactical and ultimate cooldowns reset, kit items arrive with spec 02 |
| Revive limit | each squadmate can be respawned once per game ✔ | once per player per match (config) |
| Crawl speed | slow; knockdown shield raised slows it ~45% ✔ (shield only) | ≈ 30% of walk speed (✎ tune) |
| Finisher | executes a downed enemy, restores finisher's shield ✔ | out of scope v1, hook only (section 3) |
| Knockdown shield | level 1-3 HP 200/450/750 ✔; level 4 removed Nov 2024 | out of scope v1, task 12.5 stretch |
| Ring while downed | takes ring damage | same, bypasses the downed pool the same way (ring damage is applied normally) |
| Squad wipe | squad is out when every member is downed or dead | same: all downed members die at once |

Open questions we could not settle from public sources (build thread picks the ✎ default, the
person tunes after testing): beacon reuse (default: reusable, 20 s cooldown per beacon), whether
beacons close late in the match (default: disabled from ring round 6, `Beacon.DisableFromRound`),
drop pod height and fall time (default 6 s).

## 3. Scope and out of scope

In scope:

1. Downed state for players **and dummies** (so one person can test alone), with slow crawl,
   no weapons, no abilities, no jumping, bleedout timer, 100 health pool, per-player knock count.
2. Revive by a standing squadmate: hold 5 s, interruptible, server-validated.
3. Squad rules: wipe when nobody is standing, placements unchanged.
4. Death produces a **banner** (squad only, 90 s). Pickup by a standing squadmate.
5. **Respawn beacons** placed in the arena, used with a carried banner, spawning a pod.
6. Spectating: a dead player whose squad still lives spectates a squadmate and sees the banner
   countdown. Dead players no longer respawn into the lobby by themselves (see 4.3).
7. HUD for all of this, audio hook events, Studio test mode, Lune tests, docs.
8. Stats: add `StatKnocks` and `StatRevives` to `MatchStats` and the end screen only if the frontend
   thread agrees; otherwise just record them as player attributes.

Out of scope (leave a documented hook): finishers, knockdown shield, self-revive, ping integration,
loot dropping into the death box (spec 02 plugs in through `Downed.onDeathBox`), banner crafting,
Mobile Respawn Beacon, crawling animation art beyond a procedural pose, spectating enemies,
matchmaking or trios with real players (spec 04).

## 4. Roblox constraints and APIs

1. **ProximityPrompt** is the interaction primitive for revive, banner pickup and beacon use. It
   gives engine-side range validation, hold time, a gamepad and touch binding and works with the
   existing `Hud/Prompts.luau` styling, so there are **no new client-to-server remotes**. Server
   events used: `PromptButtonHoldBegan`, `PromptButtonHoldEnded`, `Triggered`. On `Triggered` always
   re-check distance (`≤ MaxActivationDistance + 3`), state and squad on the server before acting.
   Set `RequiresLineOfSight = false`, `Exclusivity = OnePerButton`, `ClickablePrompt = true`, and
   `Enabled` per player is **not** possible server-side: instead set the prompt's `Enabled` true
   only while some squadmate is eligible, and make the server handler reject non-squad triggers
   (the HUD hides the prompt for non-squad players through `Prompts.luau` by reading a prompt
   attribute `DriftlineSquadId`; if hiding is awkward, accept that enemies see "Revive" and are
   rejected, it is cosmetic only).
2. **Humanoid health at death.** `MatchService` already eliminates on `Humanoid.Died`. Down must
   intercept *before* health hits 0, which only `Combat.applyDamage` can do (it is the single place
   health changes, see ARCHITECTURE). Anything that sets `Humanoid.Health` directly (the
   `DamageInterface` fallback when `Combat` is missing) would bypass downing; leave it, `Combat`
   always exists in matches.
3. **Auto respawn.** `Players.CharacterAutoLoads` is true today, so a dead player respawns into the
   lobby after `RespawnTime` while the match still runs. During a match set
   `Players.CharacterAutoLoads = false` (in `_runMatch` start) and back to `true` after
   `_runEnding` has reloaded everyone. Players who join during a match get no character and see the
   spectator view of the lobby message; they are loaded at the next lobby.
4. **Server moves.** `MovementMonitor` treats a server `PivotTo`/`LoadCharacter` as legal through
   the root's CFrame-changed signal and skips characters with `DriftlineMovementSuspended`. The pod
   drop (6.6) uses `MovementHandoff.set(character, "Pod")` exactly like the ship.
5. **Client-owned movement.** The Humanoid is driven by the client (`MovementController`). The server
   cannot slow a player by changing `WalkSpeed`; the client must obey. See 5 for the minimal hook.
6. **Attributes replicate** to everyone, which is how all HUD/audio/VFX read state. Use `SetAttribute`
   from the server only.
7. **Luau limits.** No `task.wait` loops per entity: one `Heartbeat` (or 10 Hz `task.wait` loop)
   service iterates all downed characters and prompts.

## 5. Where it plugs in

Read these first: `src/server/Gunplay/Combat.luau`, `src/server/Match/Roster.luau`,
`src/server/Match/MatchService.luau`, `src/shared/Match/MatchShared.luau`,
`src/server/Match/MatchStats.luau`, `src/shared/MovementModifiers.luau`,
`src/client/Movement/MovementController.luau`, `src/server/Gunplay/GunplayServer.luau`
(`inNoFireState`), `src/server/Abilities/AbilityService.luau`, `src/client/Hud/Vitals.luau`,
`src/client/Hud/Prompts.luau`, `src/server/Security/RemoteGuard.luau`, `docs/NETWORK_SECURITY.md`.

New files:

```
src/shared/Downed/DownedConfig.luau      every number in section 7
src/shared/Downed/DownedMath.luau        pure: bleedout duration, revive progress, squad rules, banner expiry
src/shared/Downed/DownedShared.luau      attribute/prompt/event names
src/server/Downed/DownedService.luau     state machine per character, bleedout, revive, wipe
src/server/Downed/Banners.luau           banner parts, expiry, pickup, carried list
src/server/Downed/Beacons.luau           beacon models, use, cooldown, pod drop
src/server/Downed/TestMode.luau          Studio-only dummy squadmates and helper keys
src/server/DownedMain.server.luau        entry script, starts the above after MatchService exists
src/client/Downed/DownedClient.luau      downed camera/vignette, movement gate, holster weapon
src/client/Downed/DownedHud.luau         bleedout ring, revive bar, squadmate markers, banner markers
src/client/Downed/Spectate.luau          dead-player view of squadmates
src/client/DownedMain.client.luau        entry script
tests/specs/Downed.spec.luau
docs/DOWNED.md
```

Edits to existing files (keep them minimal and listed in the PR description):

| File | Edit |
|---|---|
| `Gunplay/Combat.luau` | Add `Combat.setLethalInterceptor(fn)` and `Combat.Downed` event. In `applyDamage`, when `newHealth <= 0` and the interceptor returns `true`, do not set `Humanoid.Health = 0`; set it to `DownedConfig.HealthPool`, set `Shield` to 0, fire `Combat.Downed(victim, attacker, weaponId)`, and return a result with `killed = false`, new field `downed = true`. Damage to an already downed character applies to the pool with `bypassShield` forced true; reaching 0 is a normal kill (interceptor returns `false` when `Downed` attribute is already set). Add `downed: boolean?` to `DamageResult`. Do not change the signature otherwise |
| `Match/Roster.luau` | Add `combatant.downed: boolean`, `combatant.knocks: number`, `Roster:setDowned(combatant, bool)`, `Roster:standingCount(squad)`, `Roster:revive(combatant)` (marks alive again, restores `squad.alive` only if the squad had not been scored out). `eliminate` keeps its placement rule: a squad's placement is set when its last **alive** (not downed) member goes. Add `Roster:wipeCheck(squad)` returning the downed members to execute when `standingCount == 0` |
| `Match/MatchService.luau` | `_watchCombatant`: on `Combat.Downed` for this model call `DownedService.onDowned`; on `Humanoid.Died` route to `DownedService.onDied` first, which decides between "banner + stay in squad" and "squad wiped". Add `MatchService:revive(combatant, spawnCFrame)`; keep `eliminate(player, cause)`. Set `CharacterAutoLoads` as in 4.3. Publish `DownedCount` per squad if useful for the HUD |
| `Match/MatchStats.luau` | `StatKnocks`, `StatRevives` attributes (optional UI) |
| `shared/Match/MatchShared.luau` | Add `PlayerAttributes.Downed`, `CharacterAttributes.Downed`, events `Feed` variants. Never rename existing names |
| `Gunplay/GunplayServer.luau` | `inNoFireState` also returns true when character attribute `DriftlineDowned` is set. Equip/Reload requests while downed are rejected with the existing `reject` helper |
| `Abilities/AbilityService.luau` | `onRequest` rejects every slot while downed or while `DriftlineReviving` is set |
| `client/Movement/MovementController.luau` and `shared/MovementModifiers.luau` | Add a `lockedMovement` modifier: `{ speedMultiplier, sprintBlocked, jumpBlocked, slideBlocked, crouchBlocked }`. `DownedClient` sets `speedMultiplier = DownedConfig.CrawlSpeedMultiplier`, others true while the character attribute is set; the reviver gets `speedMultiplier = 0`. The controller reads it where it reads the existing two fields. Public fields `state/sprinting/crouching` keep their names |
| `client/Gunplay/GunplayController.luau` | Holster and refuse input while the attribute is set (the file already reads `PresentationGate`; follow that pattern, one early return) |
| `server/Security/MovementMonitor.luau` | Skip speed checks while `DriftlineDowned` (slower than normal, harmless) so nothing triggers while the pod handoff runs |
| `docs/NETWORK_SECURITY.md`, `docs/tracking/*` | Remote and prompt inventory, backlog rows, architecture table, changelog |

Interface contract other threads rely on (keep stable): character attributes `DriftlineDowned`
(bool), `DriftlineDownEndsAt` (server time), `DriftlineDownStartedAt`, `DriftlineReviveProgress`
(0-1), `DriftlineReviving` (bool, on the reviver), player attribute `DownCount`, event
`Combat.Downed`, function `DownedService.isDowned(character)`.

## 6. Design

### 6.1 Per-character state machine

```
Standing --lethal damage, squad has a standing member--> Downed
Standing --lethal damage, nobody else standing--------> Dead (squad wiped, all downed die too)
Downed   --revive completes---------------------------> Standing (20 health)
Downed   --pool 0 or bleedout ends--------------------> Dead -> Banner (if squad alive) 
Dead     --banner collected + beacon used--------------> Respawning -> Standing
```

`DownedMath` (pure, tested): `bleedoutSeconds(knockCount)`, `canDown(squadStandingCount)`,
`reviveProgress(startedAt, now, duration)`, `bannerExpired(diedAt, now, window)`,
`wipeTargets(members)`.

### 6.2 Going down (`Combat` interceptor)

`DownedService` registers the interceptor. It returns true when: match state is Playing or Dropping,
the character is in the roster, not already downed, and at least one **other** squadmate is standing
(alive and not downed). Solo dummies in debug mode and a one-player squad die normally (a solo
player with no one to revive them dies, which is Apex's rule too).

On down: `DownCount += 1`; set attributes; bleedout end = now + `bleedoutSeconds(DownCount)`;
`Roster:setDowned`; `MovementHandoff` is **not** used (client keeps control, with the lock);
cancel active ability channels via `AbilityService` (if present: `AbilityService.cancelAll(player)`
is a small addition) and `Combat.setShield(character, 0)`; fire feed line "X knocked Y" and a
`Banner` to the downed player and a feed event to the squad "Y is down". `Combat.Downed` also
feeds `MatchStats` (knock credit to attacker).

### 6.3 Bleedout and ring

One service loop at 10 Hz: for each downed character, if `now >= DownEndsAt` call `kill(character,
"bleedout")`; a kill is `Humanoid.Health = 0` through `Combat.applyDamage(pool, source = "Bleedout")`
so stats and `Died` flow stay in one path. Ring damage hits the pool like normal damage (ring code
already goes through `DamageInterface`). The bleedout timer **pauses** while being revived and
resumes if the revive is interrupted (Apex-like).

### 6.4 Revive

Prompt `DownedRevivePrompt` parented to the downed character's `HumanoidRootPart`, created when the
character goes down, destroyed when it stands up or dies. `HoldDuration = Revive.HoldSeconds`,
`MaxActivationDistance = Revive.Range` (8 studs), `ActionText = "Revive"`, `ObjectText` = name,
prompt attribute `DriftlineSquadId`.

- `PromptButtonHoldBegan(player)`: server checks the player is a standing squadmate, not downed,
  not already reviving, within range, and the target is downed. If valid: set `DriftlineReviving`
  on the reviver, pause the target's bleedout, set `DriftlineReviveProgress` updates at 10 Hz, play
  hooks. If invalid: nothing (prompt keeps working for others).
- `PromptButtonHoldEnded` or reviver goes down/dies/leaves/moves out of range or takes damage that
  **downs** them: cancel, resume bleedout. Reviver taking normal damage does **not** cancel (Apex).
  Max one reviver per downed player at a time (second hold is ignored).
- `Triggered(player)`: re-check everything above plus `now - holdBeganAt >= HoldSeconds - 0.25`
  (server clock, so a modified client that fires `Triggered` early is rejected and logged with
  `RemoteGuard.reject(player, "DownedRevive", "completed too early")`). On success: stand up the
  target (`Humanoid.Health = Revive.HealthAfter`, clear attributes, `Roster:setDowned(false)`),
  `StatRevives += 1`, banner feed.

### 6.5 Death, banner, squad wipe

`DownedService.onDied(combatant, cause)` runs when a character's Humanoid dies (downed or killed
outright):

1. If any squadmate is standing: the player stays in the roster as **dead but recoverable**:
   `MatchAlive` is set false, `DeadRecoverable` true; no placement yet. Spawn a banner
   (`Banners.create(combatant, position)`). Drop hook `Downed.onDeathBox(combatant, position)`
   (spec 02 fills the box; v1 just no-ops).
2. If nobody is standing: everyone downed on that squad is killed now (bleedout skipped), banners
   are not created, and the existing `Roster:eliminate` path produces placements. Dead recoverable
   members become permanently eliminated, **all banners on that squad are destroyed**.

`MatchService._eliminateCombatant` today sets `MatchAlive = false`, calls `Roster:eliminate`, and
feeds. Change: `eliminate` stays the permanent path (used by `left`, wipe, ring-with-no-squad,
banner expiry). The new soft path is `DownedService.onDied` for "dead but recoverable".
Roster rule: a dead recoverable member does not count as standing; the squad is alive while at
least one member is standing **or downed** (a downed member can still be revived by the standing
one; if no one stands, wipe).

Banner part: small `Part` (visible 3D marker plus billboard for squadmates), tagged
`DriftlineBanner`, attributes `OwnerUserId`, `SquadId`, `ExpiresAt`, `Carried=false`. A
`ProximityPrompt` "Take banner" (HoldDuration 1, range 8) usable only by standing squadmates
(server check). On pickup the part is hidden and the id goes into the carrier's list
(`Banners.carried[player]`, mirrored as player attribute `BannersCarried`). Expiry: 90 s after death
for an uncollected banner; after expiry the player is eliminated permanently
(`MatchService:eliminate(player, "banner expired")`, and if that was the last member of the
squad the normal placement banner shows). Collected banners never expire. If the carrier goes
downed/dead, the carrier's banners are dropped on the ground next to them (new banner parts,
`ExpiresAt = math.huge`, still squad-only). A banner is only for **dead recoverable** players who
have not used up `MaxRespawnsPerPlayer`.

### 6.6 Beacons and the pod

`Beacons.luau` builds a beacon model at every marker `Part` tagged `DriftlineRespawnBeaconSite` (CFrame =
beacon base, look = front, attribute `Poi`; the map spec places about 12-14 of them). Until the map
spec lands, or when no marker exists, it falls back to fixed arena positions listed in `DownedConfig.Beacon.Spots`
(arena centre is (0,0,9000); put 6 spots at ± 400 to 1500 studs from centre as a placeholder and
document that the map spec (05) will replace them with POI-bound spots; the world kit helpers in
`World/WorldKit` can place a simple pylon: base, mast, emissive cap). Each beacon has
`ProximityPrompt` "Respawn squadmate" (HoldDuration 5, range 8). `Triggered` requires:
match Playing, user standing, carries ≥ 1 banner, beacon not on cooldown, ring round below
`DisableFromRound`, owner of the banner is still in the match and hasn't been respawned
`MaxRespawnsPerPlayer` times. It respawns the oldest banner first (`Banners.carried[player]` is
a list; a later UI choice is a follow-up).

Respawn: `player:LoadCharacter()` (CharacterAutoLoads is off, so this is the only spawn), then
on `CharacterAdded`: `PivotTo(beaconPos + Vector3.new(0, Pod.DropHeight, 0))`, `Combat.setupCharacter`
(done by `GunplayServer`'s CharacterAdded handler; wait for it), set `MovementHandoff.set(character,
"Pod")`, anchored pod model welded or a `LinearVelocity` descent for `Pod.FallSeconds`, damage
immunity attribute `DriftlineInvulnerable` honoured in `Combat.applyDamage` (add 3 lines) for
`Pod.FallSeconds + Pod.GraceSeconds`, ability cooldowns reset (`AbilityService.resetPlayer` small
addition, or just re-init their state), `Roster:revive` + `MatchAlive = true` + `MatchService`
re-watches the new character (`_watchCombatant` for the new model; the old connections hold the
old humanoid, so connect again and keep a table of connections per combatant so they can be
dropped on a second death). Everyone sees the pod: cosmetic `Part` trail and light, audio at
the landing point. The respawned player's movement lock lifts when the pod lands.

### 6.7 Spectate

`Spectate.luau` runs while `MatchAlive == false` and `DeadRecoverable == true` (or any squadmate
is alive): sets `Camera.CameraSubject` to a standing teammate's Humanoid (third person
default camera, simple and robust), `Q/E` or left/right arrows or gamepad bumpers cycle, shows
"Banner window 0:42" or "Banner collected" or "Eliminated" text through `DownedHud`. If all squad
members are out the match end flow continues unchanged (end screen from the frontend thread).

### 6.8 Studio test mode (`TestMode.luau`)

Enabled when `RunService:IsStudio()` and `Workspace` attribute `DriftlineDownedTest = true`
(honour `DriftlineDisableCheats`). It spawns two **dummy squadmates** next to the player in the
arena as members of the player's squad (dummy models from `Match/Dummies`, with `Humanoid`,
registered in the roster), plus a cheat remote-free helper through attributes only: setting
`Workspace.DriftlineDownTestAction` to `"down"`, `"kill"`, `"revive"`, `"spawnbeacon"` on the
server (the person edits attributes in the Studio Properties panel on the server view, or via
the command bar: `workspace:SetAttribute("DriftlineDownTestAction","down")`). Document the
exact commands in `docs/DOWNED.md`, PowerShell not required. The debug short match already runs
a single player with dummy squads; test mode adds the player's own dummy squadmates only for the
player's squad.

### 6.9 Contracts with other specs (agreed 2026-12-13)

- **Ping system:** character attribute `DriftlineDowned` (bool) is the single downed flag the ping wheel
  reads; keep that exact name. A dead player waiting for a respawn also gets player attribute
  `DriftlineAwaitingRespawn` (bool, true from death until respawn or banner expiry) so squads/spectate
  can tell "dead but recoverable" from "eliminated". Beacons are tagged `DriftlinePingable` with
  `PingKind = "Beacon"`, banners likewise with `PingKind = "Banner"` and `PingLabel`.
- **Squads spec:** spectating starts when `MatchAlive == false` and a squadmate is alive; `Spectate.luau`
  here is the shared implementation, and the squads spec reuses it.
- **Map spec:** beacon sites come from the `DriftlineRespawnBeaconSite` markers (see 6.6).

## 7. Tuning table (`DownedConfig`)

```lua
HealthPool = 100,
BleedoutSeconds = { 90, 60, 30, 15 },        -- 4th knock and after use the last entry
Revive = { HoldSeconds = 5, Range = 8, HealthAfter = 20, ResumeBleedoutOnCancel = true },
Crawl = { SpeedMultiplier = 0.3, CameraHeightOffset = -1.2, FovTightenDegrees = 6 },
Banner = { WindowSeconds = 90, PickupHoldSeconds = 1, Range = 8, DropOnCarrierDown = true },
Beacon = {
  UseHoldSeconds = 5, Range = 8, CooldownSeconds = 20, DisableFromRound = 6,
  Spots = { ... six Vector3 offsets from MatchConfig.Map.Center ... },
},
Pod = { DropHeight = 120, FallSeconds = 6, GraceSeconds = 3, ShowTrail = true },
MaxRespawnsPerPlayer = 1,
RespawnHealth = 100,
Debug = { TestAttribute = "DriftlineDownedTest", ActionAttribute = "DriftlineDownTestAction" },
```

## 8. Security and exploit cases

| Case | Rule |
|---|---|
| Client fires `Triggered` for revive/pickup/beacon from far away | Server re-checks distance, squad, states; log with `RemoteGuard.reject` |
| Client completes revive in < 5 s | Server timestamps `HoldBegan`; completion before `HoldSeconds - 0.25` rejected |
| Enemy revives or takes banner | Squad check on every handler; prompt may be visible to enemies, harmless |
| Two revivers on one target | Only the first hold counts |
| Reviver downed mid-revive | Cancelled; bleedout resumes |
| Duplicate banner pickup, duplicate respawn | Banner state machine on the server (`created -> carried -> used`), idempotent; one respawn per banner |
| Respawn spam to avoid elimination | `MaxRespawnsPerPlayer`, beacon cooldown, ring cut-off |
| Player resets character while downed to escape bleedout | `CharacterAdded` while downed = counts as death (existing `MatchService` rule on `CharacterAdded` stays; route through `onDied`) |
| Client changes its own crawl speed | Client-owned movement (known, MV1): `MovementMonitor` observes speed; add a `DriftlineDowned` ceiling check in `MovementCheck` (crawl speed × 1.5) so a downed player running is flagged in the self-test |
| Leaves while downed or while carrying banners | `PlayerRemoving` → eliminate; banners the leaver carried are dropped as ground banners |
| Damage after the pod lands | `DriftlineInvulnerable` cleared by server timer only |
| Remote count | Zero new remotes. Prompts only. Server→client uses attributes and the existing `MatchRemote` events |

Add all of the above to the "Remotes and prompts" table in `docs/NETWORK_SECURITY.md`.

## 9. UI, audio, VFX hooks

HUD (`DownedHud`, built with `HudStyle` and `HudConfig` colours, no new fonts):

- Self downed: the vitals area turns into a bleedout bar with seconds left; red vignette that
  pulses faster as time runs low; centre hint "Waiting for a squadmate". Weapon panel hides.
- Reviving someone: a 5 s ring under the crosshair and "Reviving Name"; being revived: a green ring.
- Squadmate markers (world space, `Minimap` blips follow existing pattern): downed teammate icon
  with timer, banner marker with remaining seconds, beacon markers visible to a squad that
  carries a banner (and a small icon for everyone else is optional).
- Feed lines: "A knocked B", "A revived B", "B respawned". Banners via the existing `Banner` event.
- Minimap blip colours: see `HudConfig`. No Apex icons: draw line-art with `Icons.luau`.

Audio events to emit (`AudioEvents.emit`): `Downed`, `BleedHeartbeat`, `ReviveStart`, `ReviveLoop`,
`ReviveComplete`, `BannerPickup`, `BeaconUse`, `PodFall`, `PodLand`, `SquadWiped`. Use existing
procedural sound pipeline names; missing assets fall back silently (see `docs/AUDIO.md`).

VFX: downed character desaturate and a blue-white rim light pulse on the body so squads see it;
revive: a thin ring of particles; pod: a thin vertical trail, light, ground ring on landing. All
cheap `ParticleEmitter`s, scaled down on Low graphics preset via `GraphicsQuality`.

Third-person pose: add a `Downed` pose code to the procedural pose set in
`src/client/Characters/CharacterPresentation.luau` (kneeling/crawling, torso low). If that is too
much for this PR, a simple lowering of the root with a hip height offset is acceptable and
tracked as a follow-up for the characters thread.

## 10. Acceptance criteria

1. With a squadmate standing, lethal damage downs a character instead of killing it; without one
   it kills. Dummies behave the same.
2. A downed character crawls at about 30% speed, cannot jump, slide, sprint, fire, reload, equip or
   use abilities; the server rejects those requests.
3. Bleedout lasts 90/60/30/15 s for the first four knocks, shown on the HUD, and kills at zero.
4. A standing squadmate holding the prompt for 5 s revives the downed player to 20 health; letting go
   early cancels it; enemies cannot do it; two revivers do not stack.
5. A dead player leaves a banner usable only by their squad for 90 s; expiry eliminates them.
6. A carried banner used at a beacon respawns the player in a pod over the beacon, with kit rules in
   section 2, once per player; others see/hear the pod.
7. When every squad member is downed or dead, the squad is eliminated at once and placements and the
   end screen are correct; a revive just before that moment wins the race deterministically on the
   server (state machine, one writer).
8. Dead players spectate a squadmate and no longer respawn into the lobby by themselves.
9. No new RemoteEvent exists; `docs/NETWORK_SECURITY.md` lists the prompts.
10. All Lune tests, security tests, static analysis and CI pass; the Studio checklist is delivered.

## 11. Tests

Lune (`tests/specs/Downed.spec.luau`, pure modules): `bleedoutSeconds` for knock counts 1-6;
`canDown` for squads (3 standing, 1 standing, 0); `wipeTargets`; `reviveProgress` clamps; banner
expiry boundary; roster rules (`standingCount`, wipe with mixed downed/dead, placement unchanged
for the old single-death case, `revive` restores alive count); `DownedConfig` sanity (all
positive, `BleedoutSeconds` descending). Combat interceptor test with a stubbed Humanoid per
`tests/lib/Env.lua` quirks. Add a security self-test: a `Triggered` call with a wrong player or too
early is rejected (`SelfTest.luau` pattern).

Studio checklist (the person; add to `docs/qa/STUDIO_TEST_CHECKLIST.md` as section D):

1. Set `Workspace.DriftlineDownedTest = true`, Play, finish the drop. Two friendly dummies stand next
   to you. Run the "down" action on a dummy; walk up, hold E 5 s; the dummy stands with 20 health.
2. Let a downed dummy bleed out (90 s; lower `BleedoutSeconds[1]` to 15 for the test); a banner
   appears with a countdown; pick it up; walk to the nearest beacon marker; hold 5 s; a pod drops
   the dummy... (dummies are respawned through `MatchService:revive` too).
3. In a real two-player server test: get shot to 0 → you crawl; your friend revives you; feel the
   crawl speed, camera and weapon holster; confirm you cannot shoot or use Q/Z.
4. Wipe: down both squadmates with `"down"` and finally yourself → match placement shows and the
   end screen appears with the right placement.
5. Report anything that feels wrong in numbers (crawl speed, revive range, pod time).

## 12. Task breakdown (PR-sized)

1. **PR A: core state.** `DownedConfig`, `DownedMath`, `DownedShared`, Lune tests; `Combat`
   interceptor and event; `Roster` additions; `DownedService` (down, bleedout, kill, wipe);
   `MatchService` routing and `CharacterAutoLoads`; gunplay/ability gates; movement lock;
   `DownedClient` minimal lock; Studio test actions "down"/"kill". Acceptance 1, 2, 3, 7, 9 partly.
2. **PR B: revive + HUD.** Revive prompt flow, progress attributes, `DownedHud` (bleed bar,
   revive ring, markers), audio events, feed lines, security self-test. Acceptance 4.
3. **PR C: banners, spectate, beacons, pod.** `Banners`, `Beacons`, pod, `MatchService:revive`,
   `Spectate`, `StatKnocks/Revives`, test mode dummies. Acceptance 5, 6, 8.
4. **PR D: polish and docs.** VFX presets per graphics tier, third-person pose, minimap blips,
   tracking docs, `docs/DOWNED.md`, Studio checklist section.
5. **Stretch PR E: knockdown shield and finisher hooks** (design in a follow-up spec before building).

## 13. Build prompt (paste into the build thread)

```
Je bouwt in repo gamebrentnl-sys/Driftline (Roblox, Rojo, Luau) de feature "downed, revive,
banners en respawn beacons". Lees eerst docs/specs/README.md en docs/specs/01-downed-revive-respawn.md
volledig; dat is de spec en de bron van waarheid. Lees daarna de bestanden uit sectie 5 van de spec
en docs/tracking/ARCHITECTURE.md. Bouw het in vier PR's (A: core, B: revive+HUD, C: banners/spectate/
beacons/pod, D: polish+docs), elk op zijn eigen branch, en merge elke PR in main zodra CI groen is
(rebase op main, los conflicten op).

Harde regels:
- Alles origineel; geen Apex-namen, -art of -geluiden.
- Server beslist. Geen nieuwe RemoteEvents: gebruik ProximityPrompts en attributes zoals in de spec.
  Elke prompt-handler controleert afstand, squad en state op de server.
- Alle getallen in src/shared/Downed/DownedConfig.luau. Pure logica in DownedMath met Lune-tests in
  tests/specs/Downed.spec.luau.
- Wijzig bestaande bestanden minimaal volgens de tabel in sectie 5; hernoem niets uit de lijst
  "Cross-system interfaces" in ARCHITECTURE.md. Combat.applyDamage houdt zijn signatuur.
- stylua src tests (2x op nieuwe bestanden), selene src, rojo build, lune run tests/run,
  tests/run_security_tests.luau en tests/static/analyze.sh moeten groen zijn voor je merget.
- Update docs/tracking/MASTER_BACKLOG.md (nieuwe rijen), ARCHITECTURE.md, CHANGELOG.md,
  docs/NETWORK_SECURITY.md en schrijf docs/DOWNED.md. Voeg de Studio-checklist (sectie 11) toe aan
  docs/qa/STUDIO_TEST_CHECKLIST.md. Markeer niets als "Tested" zonder Lune-run of bevestiging van
  de persoon; Studio kan jij niet draaien.
- De persoon is Nederlands, werkt op Windows en is nieuw met git/Rojo: geef na afloop een korte,
  stap-voor-stap testinstructie in het Nederlands (hoe de testmodus aan te zetten en te spelen).
Open vragen uit sectie 2 beslis je zelf met de ✎-standaard en je noteert ze in docs/DOWNED.md.
Meld per PR kort wat er klaar is en wat niet getest kon worden.
```
