# Driftline networking, authority and security

Audit of main at commit 226eced (13 Dec 2026), plus what this change adds.
Status words: **implemented** (code merged), **tested (Lune)** (pure logic run
outside Roblox), **untested in Studio** (needs the Studio procedure below; no
multiplayer run has been done from the build environment).

## 1. Network architecture map

```
                          ┌──────────────────────── SERVER (authoritative) ─────────────────────────┐
 Client                   │                                                                         │
 ──────                   │  GunplayServer ── Combat.applyDamage ── Humanoid.Health / Shield attrs  │
 GunplayController ─Fire──►  ammo, reload, draw, fire rate, muzzle check, shot records             │
                   ─Hit───►  path check, wall re-trace, LagCompensation (≤ 0.45 s rewind)         │
                   ─Equip/Reload─►                                                               │
        ◄─ShotFired (others' tracers) ─ HitConfirmed (shooter) ─ DamageTaken (victim) ─ AmmoCorrected
                          │                                                                         │
 AbilityController ─Request─► AbilityService: token bucket, alive, legend, charge/ult, aim, kit.validate
        ◄─Result ─────────│      charges/ult as Player attributes (replicate to everyone)           │
        ◄─Reveal (squad only) ─ Effect (all) ─ Deployables (server parts)                          │
 LegendSelect ─────Debug──► SelectLegend (lobby only outside Studio) / cheats (Studio only)       │
                          │                                                                         │
 Drop/SkydiveClient ─MatchRemote─► MatchService/DropShip: Jump, HandOff, BreakOff, Landed           │
        ◄─Banner/Feed ────│   match state as attributes on ReplicatedStorage.DriftlineMatch        │
                          │   Ring damage → Combat.applyDamage(bypassShield)                       │
                          │                                                                         │
 MovementController       │  MovementMonitor (new): position samples, speed/teleport scoring       │
  (client-owned physics) ─┼─ character root replicates by network ownership ─────────────────────► │
                          └─────────────────────────────────────────────────────────────────────────┘
```

Replicated state that the server alone writes (client writes to attributes do
not replicate):

| Where | What | Readers |
|---|---|---|
| `Player` attributes | `SquadId`, `SquadSlot`, `MatchAlive`, `Jumpmaster`, `FollowLeader`, `Placement`, `Legend`, `TacCharges`, `TacNextAt`, `UltBase`, `UltStamp`, `CastUntil`, `TacUses`, `UltUses` | HUD, ability prediction |
| Character attributes | `Shield`, `MaxShield`, `ShieldTier`, `LastDamaged`, `DamageTakenMultiplier`, `Fortified`, `DriftlineInShip`, `DriftlineSkydiving`, `DriftlineMovementSuspended` | HUD, movement handoff |
| `ReplicatedStorage.DriftlineMatch` attributes | `State`, `StateEndsAt`, ring data, counts, champion | Match HUD, ring client |
| `Humanoid.Health` | health | everyone |

Persistent data: **none**. There is no DataStore, MemoryStore, MessagingService,
MarketplaceService or TeleportService use in `src/` (checked with grep). No
inventory, unlocks or rewards exist yet; the loadout is fixed in
`GunplayConfig.Loadout`. Section 7 has the plan for when they arrive.

## 2. Authority: what is authoritative and what is cosmetic

| Outcome | Owner | Notes |
|---|---|---|
| Damage, health, shields, kills | Server | `Combat.applyDamage` is the only writer. Damage comes from server config, never from the client. |
| Ammo, reload, draw time, fire rate | Server | Client predicts; `AmmoCorrected` fixes drift. |
| Hit acceptance | Server | Client reports hits; server checks path, walls and rewound target position. |
| Ability charges, ultimate, cooldowns | Server | Client predicts and rolls back on `Result(false)`. |
| Ability effects (walls, gates, darts, reveals) | Server | Server raycasts placement itself from the character's feet. |
| Squad, match state, ring, placement | Server | |
| Drop ship, jump, jumpmaster | Server | Client only asks. |
| Character movement | **Client** | Custom controller, client network ownership. Server only monitors (section 5). `Workspace.AuthorityMode` stays off until the Server Authority port. |
| Skydive landing | Server (now) | Client report accepted only near the ground; server also ends skydives itself. |
| Muzzle flash, recoil, viewmodel, tracers, hitmarker sound, camera | Client (cosmetic) | Hitmarkers and damage numbers wait for `HitConfirmed`. |

## 3. Remote validation inventory

Every client → server remote, what the server checks, and the limit.

### GunplayRemotes.Equip(weaponId)
- Types: `weaponId` string, must be in the player's loadout (`state.ammo[weaponId]`).
- State: none needed. Effect: cancels reload, sets draw timer.
- Rate limit: none (cheap, no outcome).
- Errors: silently ignored.

### GunplayRemotes.Reload(weaponId)
- `weaponId` must equal the equipped weapon; no reload while one runs or mag full.
- Rate limit: none (idempotent).

### GunplayRemotes.Fire(weaponId, shotId, fireTime, origin, directions, fireMode)
- Types: string, number, number, Vector3 (NaN-checked), table of unit Vector3s; pellet count must match the weapon.
- State: equipped weapon, drawn, not reloading, ammo > 0, alive, `fireTime` within [now − ping − 1 s, now + tolerance].
- Origin: within `MuzzleTolerance (7) + speed × (ping + 0.1)` studs of the head.
- Rate: shots in the last second ≤ RPM/60 × tolerance + 2. Duplicate `shotId` refused.
- Outcome: ammo − 1, shot record kept 3 s, tracers relayed to other players.
- Findings: G2, G3, G4, G5, G6 below.

### GunplayRemotes.Hit({ {shotId, pellet, hitPart, hitPosition, flightTime}, ... })
- At most 48 entries per batch are read.
- Per entry: known shot, valid unused pellet, flight time in [0, 1.6] s, part is a hitbox (or a deployable), target alive and not self, hit within 4 studs of the simulated bullet path, no wall in between, target inside the zone during a rewind window capped at 0.45 s.
- Duplicate damage: each pellet of each shot can deal damage once (`usedPellets`).
- Friendly fire: `Combat.applyDamage` refuses same-squad damage.
- Findings: G1, G7.

### AbilityRemotes.Request(slot, requestId, { origin, direction, move })
- **New:** `requestId` must be a finite number, `slot` one of Tactical / Ultimate / Pickup, payload a table; refusals are logged.
- Existing: token bucket 8/s, alive, has a legend, not mid-cast, charge or ult ready (0.15 s tolerance), aim origin finite and within 12 studs of the root, direction finite, kit `validate()` (server-side placement raycasts).
- Outcome: charge spent, `Result(true)`, kit `cast()` after its cast time; cancelled and refunded if you die or switch legend in the wind-up.

### AbilityRemotes.Debug(action, value)
- **New:** token bucket (burst 4, 2/s). `value` must be a string of ≤ 32 characters.
- **New:** `SelectLegend` outside Studio is refused while `MatchAlive` is true, and re-selecting your current legend does nothing. Before this, any client in a live server could fire `SelectLegend` at any time, and because picking a legend refills charges and resets the ultimate, that was an unlimited tactical cooldown reset (finding A1, fixed).
- Cheats (`UltAccelerant`, `ResetCooldowns`) only in Studio. Set the Workspace attribute `DriftlineDisableCheats = true` to make Studio behave like a live server for testing.

### DriftlineMatch.MatchRemote(request)
- **New:** must be one of `Jump`, `HandOff`, `BreakOff`, `Landed`; unknown values are logged.
- One request per 0.2 s per player (existing; refusals now logged).
- Jump: must be a passenger, doors open. HandOff: must be jumpmaster. BreakOff: not jumpmaster.
- **New:** `Landed` only counts when there is ground within 30 studs below the root (finding M1, fixed). The server still ends skydives by itself once the diver settles.

### DriftlineMatch.MatchRemote lobby queue requests (LB-A, spec 11)
- `SetReady(boolean)`, `Queue(boolean)`: type must be boolean, else refused and logged. Token bucket `LobbyConfig.ToggleLimit` (10 presses per 30 s per player) on top of the 0.2 s request cooldown. Ignored while you are in the running match (`SquadId ~= 0`).
- `Queue(true)`: only the squad leader or a solo player; every other member must be ready, else the server answers "Squad not ready" and changes nothing. `Queue(false)` from any member dequeues the whole group, refused in the last `LockSeconds` (5 s) of the countdown. A member's `SetReady(false)` while queued is the same as a cancel.
- `SetMode(modeId)`: short string (<= 24), must be an enabled mode in `LobbyConfig.Modes`; `ProvingYard` also needs Workspace attribute `DriftlineRangeReady = true`. Only the leader/solo can change it; changing it dequeues the group.
- `Requeue()`: no argument; only during the Ending state and only for players who were in the match.
- Attributes `LobbyReady`, `Queued`, `QueueSince`, `LobbyMode`, `Requeue` and the `Queue*` folder attributes are written by the server only; a client writing its own copy changes nothing.
- A squad leaving, joining, kicking or a player leaving the game dequeues the affected groups (server side, `LobbyQueue.setGroups` / `playerLeft`).

### DriftlineLoot.Pickup(itemId, force?)
- Types: `itemId` integer 1 to 2^31 (server counter), `force` optional boolean (hold-to-swap armor and backpack).
- State: inventory active (match or Studio loot room), character alive, not in the ship or skydiving, not using an item.
- The floor item must still exist and be within 10 studs of the player's root (`LootConfig.Pickup.MaxDistance`). The server takes it with no yield between check and removal, so a second request for the same id finds nothing.
- Rate limit: token bucket 8/s, burst 12 (`SecurityConfig.RateLimits.LootPickup`).

### DriftlineLoot.Drop(slot, count)
- Types: `slot` integer 1 to 201 (1-16 stack slots, 101-102 weapon slots, 201 armor), `count` integer 1 to 999. The server clamps `count` to what the stack holds and derives everything else from its own table.
- Rate limit: 6/s, burst 8.

### DriftlineLoot.Use(itemId | nil)
- `itemId` must be a consumable id from the catalog (`Patch`, `FieldKit`, `Cell`, `Battery`) or nil to cancel. Server checks the count at start and again when the effect applies, one use at a time, and cancels on weapon switch, firing, death, ship or skydive. Nothing is spent when health or shield is already full.
- Rate limit: 4/s, burst 6.

### DriftlineLoot.EquipSlot(slot)
- `slot` must be 0, 1 or 2. 1 and 2 only work when that weapon slot holds a weapon. Rate limit 6/s, burst 8.

### DriftlineLoot.BoxTake(boxId, entry, force?)
- Types: `boxId` integer 1 to 2^31, `entry` integer 0 to 32 (0 = take everything that fits, a small extension of the spec's 1-32), `force` optional boolean.
- State as for Pickup (active inventory, alive, not in the ship, not using an item). The box must exist, and the player's root must be within 10 studs of it. The entry leaves the box before the taker's inventory changes, with no yield in between, so two players cannot both get it. A full inventory keeps the entry in the box.
- Rate limit 8/s, burst 10. `Pickup` refuses box ids (boxes only open with `BoxTake`).
- Dropping: the box is created by the server from its own inventory table once per life (`Inventory.takeAll` flag), when the player is out of the match or leaves it; clients never send box contents.

Ammo is not a remote: the AmmoLedger on the server is the only source of magazine and reserve numbers, and the client only displays what `AmmoCorrected` and the inventory snapshot tell it. Reloads take rounds from the inventory's reserve, so a client cannot invent ammo.

### Downed prompts (no remotes; ProximityPrompts, spec 01)
Knockdowns, banners and beacons add **zero** RemoteEvents. The only client input is the engine's
ProximityPrompt (hold + trigger). `server/Downed/Holds` times each hold on the server clock and passes
the real hold time to the handler; every handler re-checks match state, squad, standing/downed state,
distance (prompt range + 3 studs) and refuses with `RemoteGuard.reject` (logged, never punished).
| Prompt | Checks |
|---|---|
| `DownedRevivePrompt` (on the downed character) | reviver standing, same squad, not suspended (ship/skydive/pod), within 8 (+3) studs, target downed; one reviver at a time; complete only after hold ≥ 5 s − 0.25 s; progress cancelled when the reviver moves out of range, goes down or leaves |
| Banner prompt | taker standing, same squad as the banner, banner state `created`, in range, hold ≥ 1 s − 0.25 s |
| Beacon prompt | user standing, carries a banner whose owner is recoverable and under the respawn limit, beacon off cooldown, ring round below 6, in range, hold ≥ 5 s − 0.25 s |
Other rules: banner state machine (`created → carried → used/expired`) makes pickup and respawn idempotent;
`DriftlineInvulnerable` is set and cleared by the server only; a character reset while downed counts as death.
Not covered yet: a movement-speed ceiling for crawling players (client-owned movement).

### Ping remote (`ReplicatedStorage.DriftlinePing.PingRequest`)

Payloads `Place` / `Reply` / `Cancel` (docs/PING.md). Checked in `Server/Ping/PingValidation`: table shape (max 10 string keys),
`op`, kind whitelist and the player's context (downed / skydiving / ground), finite `pos` within 2000 studs (3500 skydiving) of the
server's head position, integer `clientId`, target tagged `DriftlinePingable` with matching `PingKind` within 12 studs; label, item
and rarity are read server-side. Limits: 2.5/s burst 6 (place), 5/s burst 10 (reply, cancel). Replies only for same-squad, unexpired,
not-own pings; cancels only by the owner. `PingEvent` goes to the pinger's squad only. Self-test case "ping validation refuses hostile payloads"
and a ping section in `SecurityProbe`.

### Range remotes (`ReplicatedStorage.DriftlineRange.Remotes`, spec firing-range 7.3)

- `RangeSet(key, value)`: both short strings (key <= 24, value <= 16). `key` must be a shared setting (`RangeSettings.isShared`; personal keys such as hit markers, dynamic stats and the debug overlay are refused) and `value` one of that key's enum names (`RangeSettings.isValid`), so no number ever comes from the client. The sender must be the range leader, stand inside `RangeLayout.Bounds` and not be in a running match (`MatchAlive`). Token bucket 8/s, burst 12.
- `RangeAction(action)`: `ResetDummies` (leader only, same location checks), `TakeLead` (only while the leader has been outside the range for 20 s, or there is none), or `ResetKit` (empties your own range inventory, same location checks), `InfiniteOn` / `InfiniteOff` (your own ammo setting: any player inside the range and outside a match; the server flips only that player's ledger). Token bucket 1/s, burst 2.
- `RangeEvent` is server -> client only (knock time-to-kill to the shooter, notices and leader changes to players in the range).
- Plate and carriage hits stay client-side cosmetic (FR-E) and never reach the server.

### Server → client remotes (no client input forwarded)
| Remote | To | Payload origin |
|---|---|---|
| ShotFired | everyone but the shooter | validated `origin`/`directions` from Fire |
| HitConfirmed | shooter | server results |
| DamageTaken | victim | server results |
| AmmoCorrected | shooter | server state |
| Ability Result | requester | server |
| Ability Reveal | revealing squad only | server |
| Ability Effect | everyone | server-chosen kind and data |
| Match Banner / Feed | one player / everyone | server strings |

## 4. Findings

Severity is for a live public server. "Owner" says which part of the code it lives in.

| ID | Severity | Owner | Finding | Status |
|---|---|---|---|---|
| A1 | High | Abilities | `Debug.SelectLegend` worked in live servers at any time and reset charges and ult: unlimited ability spam. | **Fixed** (lobby-only, same-legend no-op, rate limit) |
| A2 | Low | Abilities | Slipstream passive read `AssemblyLinearVelocity`, which the owning client reports; a client could fake speed for faster recharge. | **Fixed** (uses server-measured speed, falls back while unmeasured) |
| A3 | Low | Abilities | `requestId`/`slot` not range-checked; `Result` echoed whatever was sent. | **Fixed** |
| M1 | Low | Match | `Landed` accepted at any height: ends the skydive handoff early. | **Fixed** (ground within 30 studs) |
| M2 | Info | Match | Unknown match requests silently ignored, no visibility. | **Fixed** (logged) |
| MV1 | High | Movement | No server check of movement at all: speed hacks, teleports and fly hacks are invisible to the server. | **Mitigated**: MovementMonitor logs them (Observe mode); correction is available but off. Real fix is the Server Authority port. |
| G1 | Medium | Gunplay | `flightTime = NaN` passes the range check and makes the path check and wall re-trace pass (NaN comparisons are false). Deployable hits have no rewind step, so one real shot per pellet can damage an enemy deployable anywhere, through walls. | **Fixed** in PR 21 (`Gunplay/HitValidation`) |
| G2 | Low | Gunplay | `fireTime = NaN` passes the fire-time window. Player hits for that shot then fail the rewind check, so no damage, but it should be refused up front. | **Fixed** in PR 21 (`Gunplay/HitValidation`) |
| G3 | Low | Gunplay | `shotId = NaN` errors (`table index is NaN`) after ammo is spent: only hurts the sender, but throws server errors on demand. | **Fixed** in PR 21 (`Gunplay/HitValidation`) |
| G4 | Medium | Gunplay | Muzzle tolerance grows with `root.AssemblyLinearVelocity`, which the client reports. Faking a huge velocity lets bullets start far from the player (around corners). | **Fixed** in PR 29 (`MovementMonitor.observedSpeed`, fallback clamped to 100) |
| G5 | Low | Gunplay | Firing is accepted while in the drop ship or skydiving. | **Fixed** in PR 21 (`Gunplay/HitValidation`) |
| G6 | Efficiency | Gunplay | `ShotFired` goes to every player with all pellet directions, reliable. | **Fixed** in PR 29 (`UnreliableRemoteEvent`, 600 m filter) |
| G7 | Low | Gunplay | A non-Instance `hitPart` makes `Deployables.fromPart` throw, dropping the rest of that batch (self-only). | **Fixed** in PR 21 (`Gunplay/HitValidation`) |
| I1 | Info | Shared | Enemy `Shield`/`ShieldTier` attributes replicate to every client. Apex shows shield colour on hit anyway; acceptable for now. | Accepted |
| D1 | Info | Data | No persistent data exists. | n/a |

Nothing is punished automatically. Every refusal goes through
`RemoteGuard.reject`, which counts by player and reason and prints at most one
line per 10 s per (player, reason), without server internals.

## 5. Movement validation

The movement controller is client-owned. The server can't re-simulate slides,
wall climbs or launches, and sees positions late and in bursts. So
`Server/Security/MovementMonitor` only checks distance over time, every 0.1 s,
over a 1 s window:

| Check | Limit | Why that number |
|---|---|---|
| Horizontal | 80 × 1.25 × t + 12 studs | 80 = `MovementConfig.MaxHorizontalSpeed`, the controller's hard cap. Legal sources: sprint 20, slide 42, superglide 37, Tailwind dash 46, Crosswind Gate 50. |
| Upward | 60 × t + 10 studs | Jump, wall climb (19/s), Tailwind lift 18, gate lift 14. |
| Downward | none | Falling is gravity; it can be fast. |
| Teleport | 120 studs between two samples (0.1 s) | 1200 studs/s is far above any legal speed. |

Tolerances that keep legal movement safe:
- Skipped while dead, anchored, in the ship, skydiving, or `DriftlineMovementSuspended`.
- Any server-side move of the root (spawn, teleport pads, `PivotTo`, drop ship eject, a correction) fires the root's `CFrame` changed signal, which resets the samples and gives 1.5 s grace. Physics replication from the client doesn't fire that signal. Spawns get 3 s.
- Violations add to a score (teleport 3, speed 1) that decays at 0.5/s. Logging starts at 3. One hitch never logs.
- Mode `Observe` (default) never touches the player. Mode `Correct` puts the player back at the last good position at score 6. Only turn it on after the Studio movement tests pass with zero log lines.

`MovementMonitor.observedSpeed(player)` gives the server-measured horizontal speed for any check that would otherwise trust `AssemblyLinearVelocity`.

## 6. Match lifecycle (current behaviour, from code reading)

Waiting (lobby + countdown) → Dropping (ship) → Playing → Ending (results) → cleanup → Waiting.
- Disconnect: `PlayerRemoving` eliminates the combatant and passes jumpmaster on.
- Late join: not in the roster, stays in the lobby, sees the match via attributes.
- Reset or respawn during a match: `CharacterAdded` with a new model eliminates you.
- Empty server: lobby loop just waits; match ends when no humans are alive.
- Repeated matches: `_runEnding` disconnects all match connections, clears roster, ring, ship and dummies, resets player attributes and reloads characters.
- Gap found: legend changes during a match were possible (A1, fixed).

Spectating and a team HUD don't exist yet; the HUD thread owns them. When
spectating is added, spectators must get no `Reveal` events and their remotes
must be refused by `MatchAlive` checks.

## 7. Persistent data plan (for later, nothing built)

When progression arrives: one DataStore key per user, `{ schema = n, ... }`,
`UpdateAsync` only, session lock with a timestamp, load retries with backoff
and kick-free fallback to a read-only session, autosave every 60 s plus
`BindToClose`, rewards granted through an idempotent server-side ledger
(match id + reward id), schema migrations as pure functions tested in Lune.
Use a separate DataStore name for Studio (`Driftline_Dev`) so tests never touch
live data. No production migration without explicit sign-off.

## 8. Tests

### Automated (Lune) — tested
`lune run tests/run_security_tests.luau` runs `Server/Security/SelfTest`:
16 cases for the validators, the rate limiter and the movement check (legal
sprint/slide/dash/gate speeds, falling, climbing, hitch tolerance pass; speed
hack, fly-up and teleport are flagged). CI runs it on every PR.

### Studio test procedure — untested in Studio
1. In Studio, select Workspace, add a boolean attribute `DriftlineSecurityTests` = true.
2. Optional: add `DriftlineDisableCheats` = true to test live-server rules.
3. Test tab → Clients and Servers → 2 players → Start.
4. Server Output should show `[SecurityTest] 16 passed, 0 failed`.
5. Each client Output shows `[SecurityProbe]` lines. Expected:
   - `malformed requests answered: 0`
   - `NaN aim -> Bad aim`, `far aim -> Bad aim`
   - `flood of 30: about 22 Too fast, 8 handled`
6. Server Output shows `[Security] refused ...` lines for Ability.Request, Ability.Debug and MatchRemote, and `[Gunplay] rejected ...` lines for the bad shots. No errors (red lines) should appear, (G3/G7 used to throw here; fixed in PR 21).
7. Remove the attribute(s) afterwards.

### Movement tolerance test — untested in Studio
With 2 clients and `DriftlineSecurityTests` on, do each for 30 s and check the
server Output has **no** `[Security] refused ... Movement` lines: sprint
circles, chained slides down the hill, superglides, wall climbs and mantles,
Tailwind dashes, Crosswind Gate boosts, jumping off the highest ledge,
respawning, teleport pads, a full match drop. Then, under Studio's network
simulation (File → Studio Settings → Network → Incoming Replication Lag 0.2 and
0.5 s), repeat sprint + slide + dash. Any log line here means a tolerance is
too tight: note the reason and the move, and raise the matching value in
`SecurityConfig.Movement`.

### Multiplayer matrix — untested in Studio
| Scenario | How | Expect |
|---|---|---|
| Simultaneous combat | 2–4 clients shoot each other and dummies | damage once per pellet, no friendly fire in squads |
| Latency 200/500 ms | Incoming Replication Lag | hits still register within 0.45 s rewind |
| Simultaneous abilities | everyone casts Q/Z together | each gets its own Result; no double charges |
| Rapid respawn | reset 5× quickly | no stale shields/ammo, monitor grace prevents logs |
| Legend switch | L menu in lobby, then during match with cheats off | lobby works, match refused |
| Disconnect | close one client mid-drop and mid-fight | jumpmaster passes on, squad placement right |
| Repeated matches | let 3 debug matches run | clean lobby each time, no leftover attributes |

## 9. Remaining risks
- Movement is client-authoritative until the Server Authority port; the monitor only observes.
- Gunplay findings G4 (server-measured speed for the muzzle check) and G6 (tracer filtering) are being wired in by the gunplay owner; G1, G2, G3, G5 and G7 were fixed in PR 21.
- Hitbox zones use the current limb pose relative to the rewound root; fine for now, revisit with crouch/slide hitboxes.
- `Effect` and `ShotFired` go to everyone; bandwidth grows with player count (G6).
