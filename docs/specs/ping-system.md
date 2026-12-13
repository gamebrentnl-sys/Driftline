# Spec: contextual ping system

Status: **ready to build** · Author: spec thread (Opus), 2026-12-13 · Builder model: Sonnet
Depends on: match loop (PR 3), HUD (PR 16), audio (PR 34), Security/RemoteGuard (PR 19).
Soft dependencies (interfaces defined here, built elsewhere): loot (`docs/specs/loot-*.md`, other spec thread), knockdowns (`docs/specs/knockdown-*.md`), squads/dropship (`docs/specs/squads-dropship.md`).

---

## 0. TL;DR for the builder

One button tells your squad everything. Tap middle mouse (gamepad RB, touch ping button) to drop a
contextual marker where you aim: ground means "going here", an enemy means "enemy", an item means "item
here" with its name. Double-tap is always "enemy". Hold opens an 8-way wheel. Pinging a squadmate's
marker answers it ("on it" / "dibs"); pinging your own marker removes it. The server validates every
ping, gives it an id and an expiry, and sends it **only to your squad**. Clients draw a screen-space
marker clamped to the screen edge, a dot on the minimap and compass, a line in a small squad comms
feed, a sound, and a short line spoken (as subtitle text + optional audio) by the pinger's legend.

Build it as three layers: pure shared maths (`Shared/Ping/*`, unit-tested), a server service
(`Server/Ping/*`), and client modules (`Client/Ping/*`). No edits to Apex-named anything; all names,
lines, icons and sounds are Driftline originals.

---

## 1. Goal and feel

### 1.1 Why this matters
The ping system is the single biggest reason Apex is playable with strangers and without voice chat.
Press reviews at launch called it a "tiny miracle for FPS teamwork" ([PC Gamer](https://www.pcgamer.com/apex-legends-ping-system-is-a-tiny-miracle-for-fps-teamwork-and-communication)) and
"a brilliant solution to the horror of playing with strangers online" ([GamesRadar](https://gamesradar.com/the-apex-legends-ping-system-is-a-brilliant-solution-to-the-horror-of-playing-with-strangers-online)).
Roblox players very rarely use voice chat with strangers, so for Driftline this is not a nice-to-have:
it is how trios work at all.

### 1.2 What it must feel like
- **Zero thinking.** One input, the game picks the meaning from what is under the crosshair.
- **Instant.** The pinger sees their own marker and hears the click the same frame (client prediction);
  the server's confirmed version replaces it silently. Squadmates see it within one round trip.
- **Readable at a glance.** Colour **and** shape encode meaning (enemy = red diamond, location = squad
  colour pin, item = rarity-coloured tag). Distance in metres. Off-screen markers stick to the screen edge
  with an arrow.
- **Never annoying.** One active location marker per player, short lifetimes, server rate limit, a
  per-squadmate mute, and voice lines that do not stack.
- **Spoken.** Every ping has a short line from the pinger's legend (Kestrel, Lumen, Halden), shown as a
  subtitle in the comms feed and played as audio when a VO asset exists.

### 1.3 Legal / originality
- The **mechanic** is free to copy: EA put "Contextually Aware Communications System in Video Games"
  (US 11,097,189; US 11,673,048; US 12,090,402; KR 102413266) into its royalty-free, irrevocable
  Accessibility Patent Pledge (Aug 2021). Only condition: defensive termination if *we* sue EA.
  Source: [EA Accessibility Patent Pledge](https://ea.com/commitments/positive-play/accessibility-patent-pledge),
  [GamesRadar, 24 Aug 2021](https://www.gamesradar.com/ea-secures-a-patent-for-the-apex-legends-ping-system-and-its-giving-it-away-for-free).
- The **expression** is not free: do not copy Apex icon shapes, marker art, sounds, voice lines, colour
  hex values or wheel labels word for word. Everything below is original wording.

---

## 2. Apex reference (what we measured against)

| Aspect | Apex behaviour | Source | Driftline decision |
|---|---|---|---|
| Binding | Middle mouse / RB / R1 by default; hold opens wheel | [wiki.gg Ping](https://apexlegends.wiki.gg/wiki/Ping), [ProGameGuides](https://progameguides.com/apex-legends/apex-legends-ping-system-guide/) | Same bindings, plus optional `G` for laptops (§5.1) |
| Basic ping | Yellow marker at crosshair, one at a time, ~15 s, ping it again to cancel | ProGameGuides (2019 guide) | One location ping per player, 15 s, re-ping to cancel |
| Enemy ping | Double-press, red marker, one at a time | ProGameGuides | Double-tap within 0.30 s, red diamond, 6 s, max 1 per player |
| Contextual | Unique lines for items, doors, bins, map objects | wiki.gg | Contextual on enemy / pingable item / door / ground |
| Wheel (ground) | Since S17: Avoid, Enemy Audio, Regroup, Looting, Attack, Defend, Watching, Enemy Activity | [SI, S17 ping update](https://www.si.com/esports/apex-legends/apex-legends-updates-ping-system-for-season-17-arsenal) | 8 sectors with original labels (§4.2) |
| Wheel (skydive) | Go, Enemy, Looting, Avoid | SI S17 | 4 sectors |
| Wheel (downed) | Help, Enemy, Healing/being revived, Do Not Revive | SI S17 | 4 sectors, active only with knockdowns |
| Replies | Ok / No / I can't / I'll join; "Dibs" on item pings; pinging a teammate says yes | wiki.gg, ProGameGuides | Reply = "On it" (location) / "Dibs" (item) / "Seen" (enemy); cancel own |
| Requests | Ping inventory slot / ammo / ult icon | wiki.gg | Interface only (§9.2), active when loot/inventory exists |
| Map ping | Pinging the big map; since S17 pings the object on the map | SI S17 | API hook only; no full map exists yet |
| Who hears | Vocal pings: you and squadmates only | wiki.gg | Squad only, never enemies |
| Spam limits | None published; EA says recent changes "weren't aimed at" spam | [EA forum](https://forums.ea.com/discussions/apex-legends-feedback-en/spam-ping-issue-and-solution/8690055) | Our own rate limit + per-mate mute (§7.3) |

Numbers marked as Apex in this spec are from the sources above. Everything else is a **Driftline
choice**, tuned to Roblox scale, and lives in `PingConfig` so it can be changed after Studio play-tests.

---

## 3. Scope

### In scope (this build)
1. Input: tap / double-tap / hold on mouse middle, `G`, gamepad RB, touch button. Gamepad LB+RB stays the ultimate.
2. Contextual ping resolution: enemy character, squadmate (→ nothing / "with you"), pingable object
   (`DriftlinePingable` tag), existing ping marker (reply / cancel), ground/geometry, sky (no hit).
3. Ping wheel: ground (8), skydive (4), downed (4, gated on `DriftlineDowned`).
4. Server service: validation, id, expiry, squad-only delivery, rate limit, replies, cancel,
   item-gone cleanup, squad change cleanup, match reset cleanup.
5. Client presentation: screen markers with edge clamping, minimap dots, compass ticks, comms feed (3–4
   lines), optional location beam, sounds, legend voice line text + audio hook.
6. Settings: ping marker scale, voice lines on/off, comms feed on/off, location beam on/off, mute a squadmate's pings.
7. Lobby / Studio test mode: solo pings visible to yourself (SquadId 0) so one person can test.
8. Unit tests for all pure logic; Studio checklist.

### Out of scope (later specs / other threads)
- Full-screen map pinging (no big map yet) – API `PingClient.requestAt()` is provided for it.
- Inventory requests UI (needs loot/inventory) – interface in §9.2.
- Legend-specific pings (e.g. "my scan is ready") – hook: ability modules may call `PingClient.requestSystem()`.
- Recorded voice acting: we ship text lines and an audio key per line; the audio thread may synthesise
  or the person may record later.
- Text chat / voice chat, enemy-visible pings, ping "tracking" of moving enemies (enemy pings are static
  positions by design, see §7.2).

---

## 4. Ping catalogue

### 4.1 Kinds (data, `Shared/Ping/PingKinds.luau`)

| Kind id | Trigger | Shape / colour | Lifetime (s) | Max active per player | Wheel? |
|---|---|---|---|---|---|
| `Going` | tap on ground/geometry | pin, squad slot colour | 15 | 1 (location slot) | ground, skydive |
| `Enemy` | double-tap anywhere, tap on an enemy, wheel | diamond, red `#FF4B4B` | 6 | 1 (enemy slot) | ground, skydive, downed |
| `Item` | tap on a `DriftlinePingable` with `PingKind=Item` | tag, rarity colour | 25 (or until the item is gone) | 3 (item slot) | – |
| `DeathBox` | tap on `PingKind=DeathBox` | tag, grey + name | 25 | 3 (item slot) | – |
| `Door` | tap on `PingKind=Door` | pin + door glyph | 10 | 1 (location slot) | – |
| `Looting` | wheel | bag glyph, squad colour | 20 | 1 (location slot) | ground, skydive |
| `Attacking` | wheel | crossed chevrons, orange `#FF9A3C` | 12 | 1 (location slot) | ground |
| `Defending` | wheel | shield glyph, squad colour | 20 | 1 (location slot) | ground |
| `Watching` | wheel | eye glyph, squad colour | 15 | 1 (location slot) | ground |
| `Heard` | wheel ("heard enemies") | wave glyph, red-orange `#FF6E46` | 10 | 1 (enemy slot) | ground |
| `EnemyWasHere` | wheel | footprint glyph, dim red | 15 | 1 (location slot) | ground |
| `Avoid` | wheel | crossed circle, amber `#FFC23C` | 12 | 1 (location slot) | ground, skydive |
| `Regroup` | wheel | three-dot glyph, squad colour; placed **on the pinger**, not the crosshair | 12 | 1 (location slot) | ground |
| `Help` | downed wheel / downed tap | cross glyph, white | 10 | 1 (location slot) | downed |
| `Healing` | downed wheel | plus glyph, green `#78E678` | 8 | 1 (location slot) | downed |
| `NoRevive` | downed wheel | crossed cross, grey | 8 | 1 (location slot) | downed |

Notes:
- Colours are Driftline values; squad slot colours come from `HudStyle.Colors.Squad` (already defined).
- Icons are new line-art definitions added to `Client/Hud/Icons.luau` with ids `Ping<Kind>` (original
  strokes, no Apex shapes).
- "Slot" means a per-player bucket: placing a new ping in a full bucket removes that player's oldest ping
  in the same bucket (Apex: "only one at a time").

### 4.2 Wheels (sector order clockwise from top)

Ground wheel (8). Like Apex since Season 17, "going here" is not on the ground wheel (a plain tap already
does it); the wheel holds the eight calls a tap cannot express:

| Sector | 0 (top) | 1 | 2 (right) | 3 | 4 (bottom) | 5 | 6 (left) | 7 |
|---|---|---|---|---|---|---|---|---|
| Kind | `Enemy` | `Attacking` | `Defending` | `Watching` | `Looting` | `Regroup` | `Avoid` | `Heard` |
| Label | ENEMY | PUSHING | HOLDING | EYES HERE | LOOTING | REGROUP | STAY CLEAR | HEARD THEM |

`EnemyWasHere` ("THEY WERE HERE") replaces `Heard` when `PingConfig.Wheel.UseEnemyWasHere = true` (default
false; Studio play-test decides).

Skydive wheel (4, top/right/bottom/left): `Going` (HEADING HERE), `Enemy`, `Looting`, `Avoid`.
Downed wheel (4): `Help` (NEED HELP), `Enemy`, `Healing` (PATCHING UP), `NoRevive` (LEAVE ME).

Which wheel: downed if character attribute `DriftlineDowned == true`; skydive if `DriftlineSkydiving == true`
or `DriftlineInShip == true`; otherwise ground.

### 4.3 Replies

| You aim at… | Tap does | Server result | Line (example, Kestrel) |
|---|---|---|---|
| Your own marker | cancel it | `Cancel` | (no line, soft click) |
| Squadmate's location-type marker | acknowledge | `Reply{kind="OnIt"}` | "On my way." |
| Squadmate's `Item` marker | claim | `Reply{kind="Dibs"}`; marker shows your colour pip and "DIBS · Name" | "Calling that one." |
| Squadmate's `Enemy`/`Heard` marker | confirm | `Reply{kind="Seen"}` | "Got eyes." |
| Squadmate's `Help` marker | "coming" | `Reply{kind="Coming"}` | "Hang on, coming to you." |

Each ping keeps at most one reply per squadmate (a second reply replaces the first). Replies extend the
ping's lifetime by `PingConfig.ReplyExtend` (5 s) once.

Aiming at a marker = the marker's screen position is within `PingConfig.MarkerHitRadiusPx` (36 px at
1080p, scaled with `HudStyle.scaleFor`) of the crosshair **and** it is the closest such marker. This is
resolved on the client (it is UI), then validated on the server (the ping id exists, is in your squad,
and is not expired).

---

## 5. Input

### 5.1 Bindings (all in `PingConfig.Keys`)

| Device | Tap | Double-tap | Hold | Notes |
|---|---|---|---|---|
| Mouse | `MouseButton3` | `MouseButton3` ×2 | hold `MouseButton3`, move mouse, release | Apex default |
| Keyboard | `G` | `G` ×2 | hold `G` | `G` is unused in gameplay (only the frontend Stage uses it, and Stage sinks input while open) |
| Gamepad | `ButtonR1` | `ButtonR1` ×2 | hold `ButtonR1`, right stick selects, release | **Conflict rule below** |
| Touch | on-screen ping button (ContextActionService touch button, right side above jump) | double-tap | press and drag | wheel follows the finger |

Gamepad conflict: `AbilityConfig.Keys.GamepadUltimateCombo = ButtonR1` "pressed together with LB" within
`AbilityConfig.GamepadComboWindow = 0.12 s`. Rule: on `ButtonR1` down, if `ButtonL1` is currently held,
**do nothing** (it is the ultimate). Read LB state with `UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL1)`.
Do not touch `AbilityInput.luau`.

Input must be ignored (no ping) when: the in-game menu is open (`Menu` sinks input; also check the player
attribute the menu sets, if any), the frontend Stage/main menu is open, a TextBox is focused
(`UserInputService:GetFocusedTextBox()`), or the match state is `Ending`.

Use `ContextActionService:BindActionAtPriority("DriftlinePing", handler, true /*touch button*/, PingConfig.InputPriority, ...)`
with priority **2000** (below MainMenu's 3100 so menus still win, above default 1000). Return
`Enum.ContextActionResult.Pass` for anything you do not consume.

### 5.2 Tap / double-tap / hold classifier (pure, `Shared/Ping/PingGesture.luau`)

States: `Idle → Down → (HoldOpen | WaitSecond) → …`. Times from `PingConfig.Gesture`:

| Value | Default | Meaning |
|---|---|---|
| `HoldTime` | 0.22 s | held this long → open wheel (Driftline choice; feels instant but avoids accidental wheels) |
| `DoubleTapWindow` | 0.30 s | second press must start within this after the first release |

Latency rule (important for feel): a single tap must **not** wait for the double-tap window. Fire the
contextual ping immediately on release of the first tap. If a second press arrives within
`DoubleTapWindow`, send an `Enemy` ping at the same aim point **and** cancel the first ping (request
`Cancel` for the predicted id). On the screen this reads as "pin, then it turns red", which is what players
expect. Exception: if the first tap was itself an enemy contextual ping, the second tap does nothing.

API:
```lua
local g = PingGesture.new(config)            -- config = PingConfig.Gesture
g:press(t)  -> ()                            -- button down at time t
g:release(t) -> "Tap" | "WheelSelect" | nil  -- nil while it is a double-tap second press that already fired
g:update(t) -> "OpenWheel" | nil             -- call every frame; returns OpenWheel once when HoldTime passes
g:isSecondTap(t) -> boolean                  -- true if this press is within DoubleTapWindow of the last Tap
g:reset()
```
All times are passed in, so Lune tests can drive it without a clock.

### 5.3 Wheel selection (pure, `Shared/Ping/PingMath.luau`)
- `PingMath.wheelSector(offset: Vector2, sectors: number, deadzone: number) -> number?` – offset in pixels
  from wheel centre (mouse) or stick vector ×100 (gamepad). Sector 0 is straight up, increasing clockwise.
  Returns nil inside the deadzone (`PingConfig.Wheel.DeadzonePx = 28`, stick deadzone 0.35).
- Releasing inside the deadzone cancels the wheel (no ping). Wheel sizes: radius 150 px at 1080p.
- While the wheel is open: mouse delta moves a virtual cursor (do not move the camera: set
  `UserInputService.MouseBehavior = LockCenter` stays, and sink `MouseMovement` with a high-priority
  action so camera look is frozen; restore on close). The ping target is the **aim point captured when the
  hold started**, not where the camera ends up.

---

## 6. Context resolution (client, `Client/Ping/PingTarget.luau`)

1. Ray from `Camera.CFrame.Position` along `Camera.CFrame.LookVector`, length `PingConfig.MaxDistance`
   (**2,000 studs ≈ 560 m**; map is 4,286 studs wide). `RaycastParams` exclude: own character,
   viewmodel/arms folder, ring visuals, ping visuals, `DriftlineDecor` tagged parts. Use a collision group
   or `CanQuery=false` parts as they already are.
2. If no hit: **sky ping** – place a `Going` ping at `origin + dir * PingConfig.SkyDistance` (400 studs)
   projected down to the ground with a second ray; if still nothing, do nothing and play the `Error` sound.
3. If hit, walk up from `hit.Instance` to find, in order:
   a. A `Model` with a `Humanoid` whose `Player` is an **enemy** (different non-zero `SquadId`, or a dummy
      with a different `SquadId` attribute) → `Enemy` at `hit.Position`.
   b. A squadmate's character → no ping and no sound (Apex treats this as a "yes" reply; we skip it in v1).
      Config `PingConfig.PingSquadmates = false` reserves the option.
   c. The nearest ancestor (max 6 levels) with tag `DriftlinePingable` → kind from its `PingKind` attribute.
4. Otherwise `Going` at `hit.Position + hit.Normal * 0.5`.
5. Aim assist for small items: if the ray misses a pingable but one lies within `PingConfig.ItemSnapRadius`
   (4 studs) of the hit point and within 60 studs of the camera, use it (spatial query
   `Workspace:GetPartBoundsInRadius` with an `OverlapParams` whitelist of tagged parts' descendants is
   too costly; instead keep a client cache of tagged instances via `CollectionService:GetInstanceAddedSignal`
   and test distances, max 256 entries checked per ping).
6. Before any of the above: if a marker is under the crosshair (§4.3), it is a reply/cancel.

---

## 7. Server authority and security

### 7.1 Remotes (create in `Server/Ping/PingService.luau` under `ReplicatedStorage.DriftlinePing`)
- `PingRequest` – **RemoteEvent** (reliable, client → server).
- `PingEvent` – **RemoteEvent** (reliable, server → client). Pings are few and important; do not use
  `UnreliableRemoteEvent` (it may drop and reorder; 1,000-byte cap –
  [docs](https://create.roblox.com/docs/reference/engine/classes/UnreliableRemoteEvent)).

Client → server payloads (one table, validated field by field):
```lua
{ op = "Place", kind = "Going", pos = Vector3, normal = Vector3?, target = Instance?, wheel = boolean, clientId = number }
{ op = "Reply", id = number }
{ op = "Cancel", id = number }        -- own ping, or own predicted ping by clientId (id = -clientId)
```
Server → client:
```lua
{ op = "Add", ping = PingRecord }     -- PingRecord below
{ op = "Update", id = number, replies = { [userId]: replyKind }, expiresAt = number }
{ op = "Remove", id = number, reason = "Expired" | "Cancelled" | "Replaced" | "ItemGone" | "Reset" }
{ op = "Ack", clientId = number, id = number? }   -- to the pinger only: confirms or (id=nil) rejects a prediction
```
`PingRecord = { id, kind, pos, ownerUserId, squadId, createdAt, expiresAt, label?, itemId?, rarity?, targetPath? , replies = {} }`
(`targetPath` is not sent; the server keeps the Instance reference and sends `targetId`, a server-assigned
number written as attribute `DriftlinePingTargetId` on the target so clients can find it.)

### 7.2 Validation (pure checks in `Server/Ping/PingValidation.luau`, unit-tested)
For `Place`:
1. Payload is a table; `op` is one of the three; `kind` ∈ `PingKinds` (use `RemoteGuard.isOneOf`); `clientId`
   integer 1..2^31.
2. Player state: has a character with a living Humanoid **or** is downed; match state ≠ `Ending`;
   `SquadId ~= 0` **or** `PingConfig.AllowSoloPings` (on in Studio / debug match, off on live servers by
   `MatchConfig.isDebug()`), in which case the ping goes to the player only.
3. Kind allowed in the player's current wheel context (e.g. `Help` only when `DriftlineDowned`, `Item` only
   with a valid target, `Regroup` position is replaced by the server with the pinger's root position).
4. `pos` passes `RemoteGuard.isFiniteVector`; distance from the server's head position (root + 1.5 Y) ≤
   `MaxDistance + PositionSlack` (2,000 + 60 studs). During skydive/ship use `MaxDistanceSkydive` (3,500).
5. Enemy pings are **static positions**. We never attach a marker to an enemy character, so a cheater
   cannot use pings to give the squad a live tracker. (A wall-hacker can still drop a static red marker on
   a hidden enemy; that is the same information they could say in voice chat, acceptable.)
6. `target` (Instance) must be a descendant of Workspace, carry tag `DriftlinePingable` (or be within 6
   levels below one), and its pivot must be within `PingConfig.TargetSlack` (12 studs) of `pos`. Label,
   item id, rarity are read **from the server's instance**, never from the client.
7. Rate limit: `RemoteGuard.newLimiter(PingConfig.Rate.PerSecond = 2.5, PingConfig.Rate.Burst = 6)` keyed by
   player for `Place`; a separate limiter (5/s, burst 10) for `Reply`/`Cancel`. Over the limit →
   `RemoteGuard.reject(player, "PingRequest", "rate")` and `Ack{clientId, id=nil}`.
8. Spam damping (Driftline, not Apex): if a player places more than `PingConfig.Spam.Count` (8) pings in
   `PingConfig.Spam.Window` (5 s), the server still places them but flags `quiet=true` on the record for
   `PingConfig.Spam.QuietFor` (6 s): clients show the marker but play no voice line and only the soft click.
For `Reply`/`Cancel`: ping id exists, not expired, same squad; cancel only by owner.

Rejected requests are logged through `RemoteGuard.reject` (throttled) and never punish.

### 7.3 Server state and lifecycle
- `PingService` keeps `pings: { [id]: Record }`, `byOwner[userId][slot] = { ids... }`, id counter.
- One `Heartbeat`-independent loop: `task.wait(0.25)` sweep removes expired pings (send `Remove Expired`).
  Clients also hide markers at `expiresAt` using `Workspace:GetServerTimeNow()` so a lost packet never
  leaves a marker forever.
- Item pings: connect `target.AncestryChanged` / `Destroying`; when the target leaves Workspace → remove
  with `ItemGone`. Also remove when the target's attribute `PingHidden` becomes true (loot picked into a
  death box, etc.).
- A player who is eliminated keeps their existing pings until they expire (a dead player's last call is
  still useful). The server stops accepting new `Place` requests from them (MatchAlive false and not downed).
  If a player's `SquadId` changes (lobby only), remove all their pings.
- Match reset (state → `Waiting`): clear everything (`Remove Reset` to all).
- `PlayerRemoving`: remove that player's pings, forget limiter keys.
- Recipients: every `Player` whose `SquadId` equals the pinger's (alive, downed or spectating) — use
  `Players:GetPlayers()` filtered; max 3 `FireClient` per ping.

### 7.4 Server API for other systems
```lua
PingService.placeSystemPing(squadId: number, kind: string, pos: Vector3, opts: { label: string?, lifetime: number?, ownerUserId: number? }) -> number
PingService.removePing(id: number, reason: string)
PingService.pingsForSquad(squadId: number) -> { Record }   -- for a spectator joining late
```
Example later use: a recon ability marks scanned enemies as `Enemy` system pings.

---

## 8. Client presentation

### 8.1 Modules
| File | Job |
|---|---|
| `src/client/PingMain.client.luau` | entry point: waits for `ReplicatedStorage.DriftlinePing`, constructs the modules below |
| `src/client/Ping/PingClient.luau` | owns the local ping table, prediction, remote handling, public API |
| `src/client/Ping/PingInput.luau` | bindings + `PingGesture` + wheel open/close; calls `PingClient` |
| `src/client/Ping/PingTarget.luau` | context resolution (§6) |
| `src/client/Ping/PingWheel.luau` | wheel UI (HudStyle look) |
| `src/client/Ping/PingMarkers.luau` | screen-space markers + optional world beam |
| `src/client/Ping/PingFeed.luau` | squad comms lines |
| `src/client/Ping/PingVoice.luau` | picks and plays the legend line (text + audio key) |
| `src/shared/Ping/PingConfig.luau`, `PingKinds.luau`, `PingMath.luau`, `PingGesture.luau`, `PingLines.luau` | shared data and pure logic |

Client public API (`PingClient`):
```lua
PingClient.request(kind: string, pos: Vector3, target: Instance?)  -- used by input, map, abilities
PingClient.requestAt(worldPos: Vector3)                            -- future big-map: resolves Going/Item at that spot
PingClient.requestSystemLocal(kind, pos, label)                    -- local-only marker (tutorials, firing range)
PingClient.active() -> { PingRecord }                              -- for minimap/compass
PingClient.changed: signal                                         -- fires on add/remove/update
```

### 8.2 Markers (`PingMarkers`)
- One `ScreenGui` "DriftlinePings", `DisplayOrder = 6` (above GunplayHud 5, below the menu 20),
  `IgnoreGuiInset = true`, made with `HudStyle.screenGui(player, "DriftlinePings", 6, false)`.
- Pool of `PingConfig.Markers.Pool` (16) marker frames; per frame `RenderStepped` (bind with
  `RunService:BindToRenderStep("DriftlinePings", Enum.RenderPriority.Camera.Value + 1, ...)`) project with
  `Camera:WorldToViewportPoint(pos)`.
- On-screen: icon (Icons.draw, 26 px), label under it (`HudStyle.font(Bold)`, 13 px, caps), distance
  `"%d m"` using `studs * 0.28` rounded to 1 m under 100 m, 5 m above. Owner colour pip on the left;
  replies as small pips on the right (one per squadmate, in their colour).
- Off-screen or behind the camera: clamp to an ellipse inset 6 % from the screen edge with
  `PingMath.clampToEdge(viewportPoint, viewportSize, inset)` and rotate a small arrow toward the target.
  Behind-camera points (Z < 0) are mirrored before clamping (standard trick, unit-test it).
- Lifetime fade: last 1.5 s fades to 30 % alpha then hides. New ping pops: scale 1.25 → 1 over 0.15 s
  (no pop with `DL_ReducedMotion`).
- Near the crosshair (< 80 px) the label stays; far from it (> 35 % of screen height) only icon + distance
  show, to keep the screen clean.
- Occlusion: markers are always on top (they are the information). Enemy markers older than 3 s shrink 15 %.
- Max visible: 12; beyond that the oldest non-enemy markers hide.
- Item markers: label = server `label` (e.g. item display name), colour = rarity colour from the loot
  system's palette if it exposes one (`Shared.Loot.Rarity.color(rarity)`), else a fallback 5-step palette in
  `PingConfig.RarityColors` (white, blue, purple, gold, red-orange). These are generic genre colours,
  not Apex hex values.
- Location beam (optional, `DL_PingBeam`, default on, off on Low graphics preset): a client-only
  `Part` (Neon, 0.25×40×0.25 studs, CanCollide/CanQuery/CanTouch false, `CastShadow=false`) at the ping
  position for `Going`/`Looting`/`Attacking`/`Defending`/`Watching`/`Regroup`, fading out over the first 4 s.
  Parent it to a `Folder` `Workspace.DriftlineClientFx` (create if missing) and tag `DriftlineDecor` so the
  minimap ignores it.

### 8.3 Minimap and compass
- Extend `Minimap.Data` with `pings: { { position: Vector3, color: Color3, icon: string } }?` and draw small
  icons (12 px) above mates. **HUD thread owns `Minimap.luau`**: the builder makes this additive change and
  mentions it in the PR (no rename, no behaviour change when `pings` is nil). `MatchHud:_updateMap` passes
  `PingClient.active()`.
- Compass: add `Compass:setMarkers({ { heading: number, color: Color3 } })` drawing a small triangle on the
  strip for each ping within ±(DegreesVisible/2). Heading via `Compass.headingOf(pos - camPos)`.

### 8.4 Comms feed (`PingFeed`)
- Bottom-left, above the squad cards (squads spec §8) and above Vitals: up to 4 lines, newest at the bottom,
  each `"<Name>: <line text>"` with the name in the owner's squad colour, fading after 6 s.
- Can be turned off (`DL_PingFeed`). Lines from a muted squadmate are hidden.
- Not mirrored to TextChatService (config `PingConfig.MirrorToChat = false`; if turned on later, use
  `TextChannel:DisplaySystemMessage` on the client only).

### 8.5 Wheel (`PingWheel`)
- Centre of the screen, radius 150 px (scaled), sectors as slanted panels from `HudStyle` (PanelLight at
  0.25 transparency, Accent outline on the selected sector), icon + label per sector, centre shows the
  selected label in large text. Opening dims the screen 10 % (none with `DL_ReducedFlashes`).
- Open sound `PingWheelOpen`, sector change `PingWheelTick` (max 1 per 50 ms).
- Opening the wheel does not stop movement (WASD keeps working), only camera look.

### 8.6 Audio
New UI sound names (audio thread synthesises them; until then `PingClient` falls back as listed):

| Name | When | Fallback |
|---|---|---|
| `PingLocation` | any location-type ping arrives | `Notify` |
| `PingEnemy` | `Enemy`/`Heard` arrives (sharper, two-tone) | `Notify` |
| `PingItem` | item/death box ping | `Select` |
| `PingReply` | reply arrives | `Confirm` |
| `PingCancel` | own cancel | `Back` |
| `PingWheelOpen` / `PingWheelTick` | wheel | `Tab` / `Hover` |
| `PingDenied` | rejected or sky miss | `Error` |

Play through `UiSounds.play(name)`. Ping sounds are 2D and only on squad clients (they are never in the
world, enemies cannot hear them). Category: SFX (respects `DL_SfxVolume`). Add an `AudioEvents` event
`Ping { kind, ownerUserId, isLocal }` so the audio thread can do something smarter later.

### 8.7 Voice lines (`PingVoice` + `Shared/Ping/PingLines.luau`)
- Lines are keyed `PingLines[legendId][lineKey] = { { text = "...", audio = "VO_Kestrel_Going_1" }, ... }`.
  `lineKey` = ping kind, reply kind (`OnIt`, `Dibs`, `Seen`, `Coming`), plus item variants
  `Item_Weapon`, `Item_Ammo`, `Item_Armor`, `Item_Heal` chosen by the item's `PingCategory` attribute.
- Choose a random line, but not the same one twice in a row per legend+key.
- Play: text in the comms feed always; audio only if `AudioAssets` resolves the key (it will be missing
  until VO exists – that is fine, no warning spam: warn once per key in Studio only).
- Voice is on the pinger's legend (player attribute `Legend`). Unknown legend → `Default` table.
- Never overlap: one VO at a time per client, queue length 1, newer enemy lines replace older location lines.
- `DL_PingVoice = false` keeps the feed text but plays no VO.

Original lines (starter set, builder may add more in the same voice; **no Apex lines**):

| Key | Kestrel (Skirmisher, quick, dry) | Lumen (Recon, calm, precise) | Halden (Controller, steady, gruff) |
|---|---|---|---|
| Going | "Heading here." / "Moving to this spot." | "Proceeding to marked point." / "Going there next." | "We push here." / "This way." |
| Enemy | "Hostile, there!" / "Contact, marked." | "Enemy contact, marking it." / "Hostiles at my mark." | "Enemy. Right there." / "Got hostiles." |
| Heard | "I hear them close." / "Footsteps, somewhere there." | "Audio contact in that direction." | "Someone's moving out there." |
| Looting | "Checking this spot for gear." | "Searching this area." | "Gearing up here." |
| Attacking | "Pushing this one!" | "Engaging at the mark." | "Hitting them here." |
| Defending | "Holding this spot." | "I'll hold this position." | "Digging in here." |
| Watching | "Eyes on this." | "Watching this angle." | "I've got this side." |
| Avoid | "Stay clear of there." | "Avoid that area." | "Don't go that way." |
| Regroup | "On me, regroup." | "Regrouping on my position." | "Form up on me." |
| EnemyWasHere | "They were here." | "Signs of hostiles here." | "Someone came through." |
| Item_Weapon | "Weapon over here: {item}." | "{item}, marked." | "{item} here." |
| Item_Ammo | "{item} here." | "Ammunition: {item}." | "Ammo here." |
| Item_Armor | "Armor here." | "Protective gear located." | "Plating, right here." |
| Item_Heal | "Patch-up kit here." | "Medical supplies here." | "Heals here." |
| Door | "Door, here." | "Entry point." | "Door." |
| DeathBox | "Their box is here." | "Supply cache from the fallen." | "Box here, pick it clean." |
| OnIt | "On my way." | "Acknowledged." | "Right behind you." |
| Dibs | "Calling that one." | "I'll take that." | "That one's mine." |
| Seen | "Got eyes." | "Confirmed, I see them." | "Seen." |
| Coming | "Hang on, coming to you." | "En route to you." | "Hold on, I'm coming." |
| Help | "Need a hand here!" | "Requesting assistance." | "I'm down, get to me." |
| Healing | "Patching up." | "Recovering." | "Patching myself." |
| NoRevive | "Leave me, keep fighting." | "Don't risk it for me." | "Leave me. Fight." |

`{item}` is replaced with the server label (sanitised: max 32 chars, strip `<`/`>` since the feed uses RichText).

### 8.8 Settings (add to `Client/Menu/Settings.luau`, section "Gameplay" or a new "Communication")
| Id (player attribute) | Type | Default | Effect |
|---|---|---|---|
| `DL_PingScale` | slider 0.75–1.5 | 1 | marker size |
| `DL_PingVoice` | toggle | on | VO audio |
| `DL_PingFeed` | toggle | on | comms feed |
| `DL_PingBeam` | toggle | on | world beam |
| `DL_PingMuted_<userId>` | per-mate toggle (in the squad panel, squads spec §8) | off | hide that player's markers, lines and sounds locally |

Settings are session-only (no DataStore yet), consistent with the existing menu.

---

## 9. Interfaces with other systems

### 9.1 Loot / world objects → ping (contract sent to the loot spec thread)
Any pingable world object (or its model ancestor) has:
- CollectionService tag `DriftlinePingable`
- `PingKind`: `"Item" | "DeathBox" | "Door" | "Bin" | "Beacon"` (string)
- `PingItemId`: string (loot item id, optional)
- `PingLabel`: string shown to players (server-read, max 32 chars)
- `PingRarity`: integer 0–4 (optional)
- `PingCategory`: `"Weapon" | "Ammo" | "Armor" | "Heal" | "Attachment" | "Other"` (optional, picks the voice line)
- `PingOwnerUserId`: number (death boxes)
- `PingHidden`: boolean (true = not pingable right now, removes existing item pings)
Until loot exists, the builder tags the existing Coil Station doors and firing-range weapon racks (if any)
as test objects in **Studio test mode only** (`MatchConfig.isDebug()`), via a tiny `Server/Ping/PingTestObjects.luau`.

### 9.2 Inventory requests (future)
If `ReplicatedStorage.Shared.Loot.LootQuery` exists, `PingClient.requestItemNeed(itemId)` places a
`Request` system line "I need {item}" in the feed via `op = "Request"`. Not built now; the op name is
reserved and the server rejects it until `PingConfig.EnableRequests = true`.

### 9.3 Knockdowns
`DriftlineDowned` (character attribute, boolean) switches to the downed wheel; a plain tap while downed
sends `Help` at the downed player's position. If the knockdown spec chooses a different attribute name,
change only `PingConfig.Attributes.Downed`.

### 9.4 Squads / spectating
Spectating players (eliminated but squad alive) still **receive** pings (and see them from the spectated
teammate's camera) but cannot place them (`MatchAlive == false` and not downed → reject `Place`). When a
spectator starts, the client asks nothing: the server sends `PingService.pingsForSquad` as `Add` events
when `MatchAlive` turns false (so the marker list is fresh).

### 9.5 Abilities
Ability modules may call `PingService.placeSystemPing` (server) for scans. No ability changes in this build.

---

## 10. Config (`src/shared/Ping/PingConfig.luau`) – exact starting values

```lua
PingConfig.MaxDistance = 2000          -- studs (~560 m)
PingConfig.MaxDistanceSkydive = 3500
PingConfig.PositionSlack = 60
PingConfig.TargetSlack = 12
PingConfig.SkyDistance = 400
PingConfig.ItemSnapRadius = 4
PingConfig.MarkerHitRadiusPx = 36
PingConfig.ReplyExtend = 5
PingConfig.PingSquadmates = false
PingConfig.AllowSoloPings = nil        -- nil = MatchConfig.isDebug(); true/false forces
PingConfig.EnableRequests = false
PingConfig.MirrorToChat = false
PingConfig.InputPriority = 2000
PingConfig.Keys = { Mouse = Enum.UserInputType.MouseButton3, Keyboard = { Enum.KeyCode.G }, Gamepad = Enum.KeyCode.ButtonR1, GamepadComboBlocker = Enum.KeyCode.ButtonL1 }
PingConfig.Gesture = { HoldTime = 0.22, DoubleTapWindow = 0.30 }
PingConfig.Wheel = { RadiusPx = 150, DeadzonePx = 28, StickDeadzone = 0.35, UseEnemyWasHere = false }
PingConfig.Rate = { PerSecond = 2.5, Burst = 6, ReplyPerSecond = 5, ReplyBurst = 10 }
PingConfig.Spam = { Count = 8, Window = 5, QuietFor = 6 }
PingConfig.Slots = { Location = 1, Enemy = 1, Item = 3 }
PingConfig.Markers = { Pool = 16, MaxVisible = 12, EdgeInset = 0.06, FadeTime = 1.5, IconPx = 26 }
PingConfig.Feed = { Lines = 4, LineTime = 6 }
PingConfig.Attributes = { Downed = "DriftlineDowned", Skydiving = "DriftlineSkydiving", InShip = "DriftlineInShip", Tag = "DriftlinePingable" }
PingConfig.RarityColors = { [0] = Color3.fromRGB(220,224,230), Color3.fromRGB(80,160,255), Color3.fromRGB(175,95,255), Color3.fromRGB(255,200,60), Color3.fromRGB(255,95,70) }
```
Lifetimes and colours per kind live in `PingKinds` (table in §4.1).

---

## 11. Acceptance criteria

A1. Tap on the ground places a squad-coloured `Going` marker for the pinger in the same frame and for both
    squadmates within one round trip; it disappears after 15 s on every client.
A2. A second `Going` from the same player removes their first one on every client.
A3. Double-tap within 0.30 s turns the just-placed marker into a red `Enemy` marker; a slow second tap
    (0.4 s) just places another `Going` (replacing the first).
A4. Holding ≥ 0.22 s opens the wheel; releasing in a sector places that kind at the point aimed at when the
    hold began; releasing in the centre places nothing.
A5. Aiming at an enemy dummy and tapping places `Enemy`; aiming at a tagged pingable places `Item` with the
    server's label (a client that sends a fake label/target sees the server's label or a rejection).
A6. Pinging a squadmate's marker shows your reply pip on it for everyone in the squad and plays the reply line;
    pinging your own marker removes it.
A7. Enemies (other squads) never receive any ping event (verify with 2 squads in Studio "Clients and Servers"
    and the security probe pattern: an enemy client's `PingEvent` handler count stays 0).
A8. Gamepad LB held + RB press casts the ultimate and does **not** ping.
A9. Ping input does nothing while the in-game menu, main menu or a TextBox has focus.
A10. Off-screen markers sit on the screen edge with an arrow pointing the right way, including targets
     behind the camera.
A11. Markers show on the minimap and compass.
A12. Flooding the remote (100 requests in 1 s from a test client) results in at most `Burst + rate` placed
     pings, a throttled reject log, no errors, and the server frame time is unaffected.
A13. Malformed payloads (NaN, huge vectors, wrong types, 5 KB strings, someone else's ping id) are rejected
     without errors (extend `SelfTest`/`SecurityProbe`).
A14. Picking up / destroying a pinged item removes its marker for the squad within 0.5 s.
A15. Settings: scale, voice, feed, beam, mute-a-mate all work and take effect immediately.
A16. Works solo in Studio (debug mode) with the pinger as only recipient; off on live servers when squadless.
A17. CI green: StyLua, Selene, Rojo build, Lune unit tests, static analysis.

---

## 12. Test plan

### 12.1 Lune unit tests – `tests/specs/Ping.spec.luau`
- `PingGesture`: tap; hold → OpenWheel exactly once; double-tap inside window flags second tap; outside
  window does not; release after wheel open returns `WheelSelect`; reset clears.
- `PingMath.wheelSector`: 8 sectors at angles 0/45/…/315 ± 20°; deadzone returns nil; 4-sector wheel; stick
  input scaled.
- `PingMath.clampToEdge`: on-screen point unchanged; off-right clamps to right edge; behind camera mirrored;
  arrow angle correct for the four directions.
- `PingMath.formatDistance`: 0.28 m/stud; 1 m steps < 100 m, 5 m steps above.
- `PingValidation`: accepts a clean Going; rejects NaN pos, too far, unknown kind, Help when not downed,
  Item without tag, target far from pos, reply to other squad's id, cancel of someone else's ping.
- Slot logic (pure part of the service extracted as `PingSlots`): Location slot 1 replaces; Item slot 3 drops
  the oldest; Enemy slot independent of Location.
- `PingKinds`/`PingLines` data: every kind has lifetime > 0, colour or "squad", icon id; every legend in
  `Shared.Abilities.Legends` has a line for every key or falls back to Default; no line contains "Apex".
- Rate limiter integration via `RemoteGuard.newLimiter` with a fake clock.

### 12.2 Security self-test
Add cases to `src/server/Security/SelfTest.luau` and `src/client/SecurityProbe.client.luau` (behind the
existing `DriftlineSecurityTests` flag): flood, NaN, oversize table (`RemoteGuard.isArray` / table with 1,000
keys), foreign ping id, fake label.

### 12.3 Studio checklist (append to `docs/qa/STUDIO_TEST_CHECKLIST.md` as section "Ping")
1. Solo Play (debug): tap ground, double-tap, hold wheel each sector, cancel own ping, ping a dummy (Enemy),
   ping a tagged test object (Item), turn around: marker on edge with arrow.
2. Test > Clients and Servers, 3 players, `DriftlineDebugMatch` off, MinPlayers 2: two in a squad, one in
   another (force with lobby party or temporarily `SquadSize=2`). Squad sees pings; enemy sees nothing.
3. Gamepad: RB tap/double/hold; LB+RB ult does not ping.
4. Skydive wheel during the drop; downed wheel once knockdowns exist.
5. Settings toggles; mute a mate.
6. Performance: 12 markers on screen, MicroProfiler `DriftlinePings` render step < 0.3 ms.

---

## 13. Files to add / touch

Add:
- `src/shared/Ping/PingConfig.luau`, `PingKinds.luau`, `PingMath.luau`, `PingGesture.luau`, `PingLines.luau`
- `src/server/Ping/PingService.luau`, `PingValidation.luau`, `PingSlots.luau`, `PingTestObjects.luau`
- `src/server/PingMain.server.luau`
- `src/client/PingMain.client.luau`, `src/client/Ping/PingClient.luau`, `PingInput.luau`, `PingTarget.luau`,
  `PingWheel.luau`, `PingMarkers.luau`, `PingFeed.luau`, `PingVoice.luau`
- `tests/specs/Ping.spec.luau`
- `docs/PING.md` (player-facing controls + developer notes, short)

Touch (additive only, mention each in the PR):
- `src/client/Hud/Icons.luau` – new `Ping*` icon definitions.
- `src/client/Hud/Minimap.luau` – optional `pings` in `Data`.
- `src/client/Hud/Compass.luau` – `setMarkers`.
- `src/client/Match/MatchHud.luau` – pass pings to minimap/compass.
- `src/client/Menu/Settings.luau` – new settings rows.
- `src/shared/Audio/UiSounds.luau` – document new names (the audio thread adds the sounds).
- `src/server/Security/SelfTest.luau`, `src/client/SecurityProbe.client.luau` – ping cases.
- `docs/qa/STUDIO_TEST_CHECKLIST.md` – Ping section.
- `docs/tracking/MASTER_BACKLOG.md` – add/advance a ping row (integration thread re-checks).

Do **not** touch: `AbilityInput.luau`, `GunplayController.luau`, movement files, loot/knockdown files.

---

## 14. Risks and open questions
- **StreamingEnabled**: if streaming is on, far items may not exist on the client; they simply cannot be
  item-pinged from far away (location ping still works). Acceptable.
- **MouseButton3 on laptops / Mac trackpads**: covered by `G`.
- **Wheel on touch**: first pass may feel rough; acceptable for "PC first".
- **Voice audio**: none exists yet. Text lines carry the feature; record or synthesise later.
- Open for the person (not blocking): keep "THEY WERE HERE" or "HEARD THEM" in the 8th sector.

---

## 15. Build prompt (paste into a new Sonnet builder thread)

```
You are the builder for Driftline's contextual ping system (repo gamebrentnl-sys/Driftline, Roblox, Rojo + Luau).
Read docs/specs/ping-system.md fully before writing code; it is the source of truth. Also read
src/shared/Match/MatchShared.luau, src/server/Security/RemoteGuard.luau, src/client/Hud/HudStyle.luau,
src/client/Hud/Icons.luau, src/client/Hud/Minimap.luau, src/client/Hud/Compass.luau, src/client/Match/MatchHud.luau,
src/shared/Abilities/AbilityConfig.luau (gamepad LB+RB rule), src/shared/Audio/UiSounds.luau, tests/README.md.

Build exactly the files listed in spec section 13, in this order:
1. Shared pure modules (PingConfig, PingKinds, PingMath, PingGesture, PingLines) + tests/specs/Ping.spec.luau. Run the Lune tests.
2. Server: PingValidation, PingSlots, PingService, PingTestObjects, PingMain.server.luau. Squad-only delivery.
3. Client: PingClient (with prediction + Ack), PingTarget, PingInput, PingWheel, PingMarkers, PingFeed, PingVoice, PingMain.client.luau.
4. Additive hooks in Icons, Minimap, Compass, MatchHud, Settings, SelfTest/SecurityProbe; docs/PING.md; Studio checklist section.
Rules: all names, text and icons original (no Apex names or lines); every client payload validated with RemoteGuard;
enemy pings are static positions; never send ping events to other squads; config values exactly as in spec §10;
use HudStyle for every UI element; Selene roblox std (use UDim2.fromOffset/fromScale); StyLua formatting.
Do not touch AbilityInput, GunplayController, movement, loot or knockdown files.
If something in the spec is impossible or conflicts with the code on main, do NOT guess: write the deviation in the
PR description under "Deviations from spec" and tell the coordinator.
Open a PR on a claude/ branch; merge into main once CI is green (project rule). Reply to the person in Dutch, short.
```
