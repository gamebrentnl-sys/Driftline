# Spec: trios with real players – squads, legend select, dropship, jumpmaster, squad HUD, spectating

Status: **ready to build** · Author: spec thread (Opus), 2026-12-13 · Builder model: Sonnet
Builds on: match loop (PR 3: `MatchService`, `Roster`, `DropShip`, `SkydiveClient`, `DropClient`, `MatchHud`),
legends/abilities (PR 6), HUD (PR 16, 20), frontend (PR 36), security (PR 19).
Related specs: `docs/specs/ping-system.md` (comms), knockdown/loot specs from the other spec thread
(downed state, banners, respawn beacons – **not** in this spec).

---

## 0. TL;DR for the builder

A lot of the trio flow already exists on `main`: 3-player squads, one jumpmaster per squad, linked
skydive in formation, hand-off (H), break-off (X), auto-eject at the end of the line, squadmates on the
minimap, friendly fire off. This spec closes the gaps so it plays like a real trios match with real
people:

1. **Squad formation** that respects Roblox parties, in-lobby invites and a "fill teammates" choice, with a
   tested pure `SquadBuilder`.
2. **Legend select** phase: per-squad pick order, unique legends within a squad, timers, last picker
   becomes jumpmaster.
3. **Dropship / jumpmaster polish**: ship-side unlinking, relinquish rules, server-side link sanity,
   squad dive trails, clear ship UI.
4. **Squad HUD**: teammate cards (name, legend, shield/health, state), world nameplates, distances.
5. **Spectating teammates** after elimination, with server `ReplicationFocus`, and a clean "leave match".

---

## 1. Goal and feel

The moment a match starts you should feel like part of a team before you've touched the ground: you see
who your two squadmates are, you pick legends in turn and can't double up, one of you is the jumpmaster
and everybody knows who, the ship flies a visible line, the jumpmaster's "go" takes all three out together,
you fly in a tight formation with a shared trail colour, and anyone can peel off. During the fight your
teammates' health is always in the corner, their names float over them through walls, and if you die you
watch them play on instead of staring at a lobby.

### Apex reference (public numbers)

| Aspect | Apex | Source | Driftline |
|---|---|---|---|
| Lobby size | 60 players, 20 trios (30 duos) | [Apex fandom: Battle Royale](https://apexlegends.fandom.com/wiki/Battle_Royale) | 45 players, 15 trios (`MatchConfig.MaxPlayers`, research doc: 30–45 on a 1.2–1.5 km map) |
| Legend select | One player at a time in turn order; one of each legend per squad; 30 s each at launch (2019) | [GameWatcher](https://gamewatcher.com/news/apex-legends-timer-how-long-do-you-have-to-pick-your-character) | Turn order, unique per squad, **8 s** per turn (Driftline choice; the 2019 number is long and later values aren't published) |
| Jumpmaster | Chosen automatically; by default the last player to pick; marked on the select screen; can relinquish | [GGRecon](https://www.ggrecon.com/guides/apex-legends-how-to-be-jumpmaster/), [PlayerAssist](https://playerassist.com/how-to-not-play-as-jumpmaster-in-apex-legends/) | Last picker = jumpmaster; relinquish with H / gamepad Y (exists) |
| Following | Squadmates automatically follow; can break off | [wiki.gg Skydive](https://apexlegends.wiki.gg/wiki/Skydive) | Exists; add ship-side unlink |
| Break-off key | Ctrl (PC), X (Xbox), Square (PS) | PlayerAssist | X / gamepad X (exists; Ctrl is crouch in Driftline) |
| Skydive | top speed 25.1 m/s; landing pose ~30 m above ground | wiki.gg Skydive | Already in `MatchConfig.Skydive` |
| Dropship | All players start in a dropship flying a straight line over the map | Apex fandom | Exists (random line, 420 m up, 75 s) |
| Respawn window | 90 s to collect a banner | Apex fandom | Knockdown/banner spec, not here |
| Match length | max ~21 min | Apex fandom | Ring config (PR 3) |

---

## 2. What already exists (read before building)

| Thing | Where | Behaviour |
|---|---|---|
| Squad attrs | `MatchShared.PlayerAttributes` | `SquadId` (number, 0 = none), `SquadSlot` 1..3, `MatchAlive`, `Jumpmaster`, `FollowLeader` (UserId), `Placement` |
| Squad forming | `Roster:addPlayers(players, size, rng)` | shuffles, sorts by numeric `PartyId` attribute, fills in order |
| Ship | `DropShip` | first squad member = jumpmaster; `requestJump`, `requestHandOff`, `requestBreakOff`, `removePlayer` hand-off on leave/death; end-of-line eject; MovementHandoff "Ship"/"Skydive" |
| Skydive follow | `SkydiveClient` | follower flies to `leader + side/back offset` with `FollowGain`; X breaks off |
| HUD | `MatchHud` | squadmates on minimap in `HudStyle.Colors.Squad[slot]`; banners; feed |
| Intro | `Frontend/MatchIntro` | squad title card over the ship view |
| Friendly fire | `Gunplay/Combat.sameSquad` | squadmates cannot damage each other |
| Requests | `MatchService:_onRequest` | `RemoteGuard.isOneOf`, 0.2 s cooldown |

Do not rewrite these; extend them.

---

## 3. Scope

### In scope
- S1 Squad formation: Roblox party (`Player.PartyId`), in-lobby squad invites, fill toggle, `SquadBuilder` (pure).
- S2 Legend select phase (new match state `LegendSelect`) with Stage lineup UI.
- S3 Jumpmaster & ship: last picker is jumpmaster, ship-side unlink, relinquish cooldown and target order,
  server link sanity, jumpmaster UI, squad dive trails.
- S4 Squad HUD: teammate cards, world nameplates, distance, states (ship, skydiving, alive, downed hook,
  eliminated, disconnected), per-mate ping mute (from ping spec).
- S5 Spectating squadmates after elimination, switching, `ReplicationFocus`, leave match.
- S6 Tests (Lune), security cases, Studio checklist, docs.

### Out of scope
- Knockdowns, revives, banners, respawn beacons (other spec). This spec exposes hooks (§10).
- Cross-server matchmaking/queues/TeleportService (one server = one lobby + match, as now).
- Duos/solos playlists (the code stays size-agnostic via `MatchConfig.SquadSize`).
- Squad voice chat (possible later with the modular audio API; needs its own spec and safety review).
- Spectating enemies/killer cam, champion-squad intro, squad cosmetics.
- Reconnecting into a running match.

---

## 4. S1 – Squad formation

### 4.1 Sources of "who plays together" (priority order)
1. **Lobby squad** (in-game invite, §4.3): server table `LobbySquads[leaderUserId] = { userIds }`, published as
   player attribute `LobbySquadId` (number, 0 = none) and `LobbySquadLeader` (bool).
2. **Roblox party**: `Player.PartyId` (string, `""` = no party). Players with the same `PartyId` in this server
   are one group. API: `SocialService:GetPlayersByPartyId(partyId)` (non-yielding, current server only) –
   [SocialService docs](https://create.roblox.com/docs/reference/engine/classes/SocialService). Listen to
   `player:GetPropertyChangedSignal("PartyId")`. Test in Studio with the **Party Simulator** (beta) or a
   published place ([devforum](https://devforum.roblox.com/t/beta-studio-party-simulator-play-test-your-party-based-logic/4037049)).
   Wrap reads in `pcall` (property may be unavailable in some contexts) and treat errors as "no party".
   A lobby squad overrides a Roblox party for its members.
3. The existing numeric `PartyId` attribute stays as a **test hook** (Studio command bar can set it); it is
   treated like a Roblox party id `"attr:<n>"`.
4. Everyone else is a solo.

### 4.2 Fill toggle
- Player attribute `DL_FillSquad` (bool, default true), set by the client through the match remote request
  `SetFill` (validated boolean). Shown in the lobby panel (§4.3) and main menu.
- A group is `noFill` only if **every** member has `DL_FillSquad = false` (so nobody gets stuck short-handed
  because one friend flipped the toggle). Driftline rule.

### 4.3 In-lobby squad invites (UI in lobby only, state `Waiting`)
- Lobby panel "SQUAD" (right side of the lobby HUD, `HudStyle` panel): your squad (up to 3 rows), a list of
  other lobby players not in a full squad with an **Invite** button, a **Leave squad** button, and the Fill toggle.
  Opens with **`J`** key / gamepad `DPadRight` while in the lobby (both unused today), and from the main menu.
- Requests (new values in `MatchShared.Requests`, all through the existing match remote):
  `Invite(userId)`, `AcceptInvite(userId)`, `DeclineInvite(userId)`, `LeaveSquad`, `Kick(userId)` (leader only),
  `SetFill(bool)`. Extend `_onRequest` to take **one** extra argument and validate it with `RemoteGuard`
  (`isInteger` for user ids, `typeof == "boolean"` for fill). Keep the 0.2 s cooldown; add a limiter
  `RemoteGuard.newLimiter(2, 5)` for invites.
- Server rules: only during `Waiting`; target is in the server and not you; invites expire after 30 s; max 5
  pending invites per inviter; joining a lobby squad leaves your previous one; full squads reject accepts;
  leader leaving promotes the next member; squads persist across matches until someone leaves.
- Invitee sees a toast "<Name> invites you to squad up · [Accept] [Decline]" (keys: `J` opens panel; Accept
  button clickable; gamepad via panel).
- Events to clients (new `MatchShared.Events.SquadInvite = "SquadInvite"` with `(fromUserId)`, and lobby squad
  membership via attributes so no extra event is needed).

### 4.4 `SquadBuilder` (pure, `src/shared/Match/SquadBuilder.luau`)
```lua
type Group = { members: { number }, noFill: boolean }   -- user ids, already ≤ squadSize after splitting
SquadBuilder.build(groups: { Group }, squadSize: number, rng: Random) -> { { number } }  -- list of squads (user ids)
```
Algorithm (deterministic for a given rng):
1. Split any group larger than `squadSize` into chunks of `squadSize` (keep order: lobby squads are ≤ 3
   already; big Roblox parties get split).
2. Full groups become squads.
3. `noFill` groups become squads as they are (short squads).
4. Remaining fillable groups sorted by size descending (ties shuffled with rng): for each group, put it in the
   first open squad where it fits (best fit: the squad with the fewest free slots that still fits); else open
   a new squad. (Pairs + solos fill before solos stack together.)
5. Shuffle squad order (so squad ids don't reveal who partied).
Properties to test: no squad exceeds size; every user appears exactly once; group members stay together;
number of squads is minimal for the fillable part (`ceil(fillablePlayers / size)` whenever sizes allow,
e.g. groups 2,2,2,1,1,1 → 3 squads); noFill groups never receive strangers.

`Roster:addPlayers` changes to accept the builder's output: new method `Roster:addSquads(squads: { { Player } })`.
Keep `addPlayers` working (tests use it) by making it build solo groups and call the builder.

### 4.5 Slot colours
`SquadSlot` 1..3 is the order in the squad after legend select (pick order). Colours stay
`HudStyle.Colors.Squad` (cyan, amber, green – Driftline palette). Your own HUD always shows you as your slot colour.

---

## 5. S2 – Legend select

### 5.1 Flow and states
Add `MatchShared.States.LegendSelect = "LegendSelect"` between `Waiting` and `Dropping`.

```
Waiting (countdown ends)
 → form squads (SquadBuilder), set SquadId/SquadSlot, MatchAlive = true
 → LegendSelect: every squad picks in parallel, turn by turn
 → SquadReveal: 3 s lineup (part of LegendSelect, flag `Reveal=true` on the folder)
 → Dropping (ship launches) …
```
Split `MatchService:_runMatch` into `_formSquads()`, `_runLegendSelect()`, `_launch()` (ship + ring) and the
existing main loop. The ring schedule and ship launch time start **after** legend select, as now relative to launch.

### 5.2 Rules
- Turn order per squad: random (`rng`), stored as player attribute `PickOrder` 1..3; `SquadSlot = PickOrder`.
- Each turn lasts `MatchConfig.LegendSelect.TurnTime` (8 s; debug 2 s). Folder attributes per squad are
  awkward, so use **player attributes**: `PickTurnEndsAt` (server time, 0 = not your turn), `PickLocked` (bool).
- During your turn you can hover (client-only preview) and lock with a click / Enter / gamepad A.
  Request `PickLegend(legendId)`: valid only if it is your turn, `Legends.get(id)` exists, and no squadmate has
  locked it. Server calls `AbilityService.setLegend(player, id)` and sets `PickLocked = true`, then the next
  turn starts immediately (no waiting out the timer).
- Timeout: auto-lock the player's current `Legend` attribute if free in the squad, else the first free legend in
  `Legends` order.
- Squads smaller than 3 just have fewer turns. Dummy squads skip select.
- **Jumpmaster = last picker** (Apex default). Store `Jumpmaster = true` on them now (the ship reads it).
- Players who leave during select are removed from the squad's order; if the jumpmaster leaves, the previous
  picker becomes jumpmaster.
- Lobby debug legend switching (`Debug.SelectLegend`, lobby-only) stays as is; it must be refused during
  `LegendSelect` and later (already lobby-only – verify the check uses the new state).
- Total time with 3 picks: 24 s + 3 s reveal. Config `MatchConfig.LegendSelect.Enabled = true` (false = skip
  straight to the ship, keeps the current behaviour for quick tests).

### 5.3 Legend select UI (frontend thread's area – builder implements using Stage API)
- On `LegendSelect`: `Stage.show("Legend", { legendId = hovered })` shows the hero; a bottom strip
  (`UiKit`/`HudStyle`) lists the three legends with class and the passive/tactical/ultimate names; taken
  legends are greyed with the taker's name and slot colour; a top bar shows the three squad slots in pick
  order, the current picker highlighted, a countdown ring, and the jumpmaster icon on the last slot.
- When it is not your turn you can still browse (hover preview) but not lock.
- Sounds: `UiSounds.play("LegendSelect")` on lock (exists), `Countdown` for the last 3 s of your turn.
- During reveal: `Stage.show("Lineup", { players = squadInSlotOrder, pose = "Idle" })` for 3 s
  (if "Idle" pose doesn't exist, use what `HeroPoses` offers; report in PR).
- `MatchIntro` keeps playing over the ship view after this (no change).
- Reduced cinematics (`DL_ReducedCinematics`): no camera moves, static cards.

### 5.4 Characters during select
Players stay in the lobby with movement suspended: server sets `MovementHandoff.set(character, "Select")`
and anchors the root (unanchor + clear at ship boarding, where `DropShip` anchors anyway).

---

## 6. S3 – Dropship and jumpmaster

### 6.1 Ship-side changes (`DropShip`, `DropClient`)
1. `launch()` takes the jumpmaster from the `Jumpmaster` attribute set during select (fallback: first member).
   Order squads' passengers so the jumpmaster is first (seats).
2. **Unlink in the ship**: X / gamepad X while aboard sends `BreakOff` (exists server-side; bind it in
   `DropClient`). An unlinked passenger stays aboard when the jumpmaster jumps and jumps alone with Space.
   No re-linking (Apex has none either).
3. **Relinquish** (H / Y, exists): add a 1 s per-squad cooldown; target order = next `SquadSlot` among linked
   passengers, wrapping. If no linked passenger is left the request does nothing and the client shows
   "Nobody to hand off to".
4. Jumpmaster leaves/dies in the ship: existing `removePlayer` already hands off; also send a banner
   "You are the jumpmaster" to the new one (currently only sent at launch) – do this inside `_setJumpmaster`
   via a callback `onJumpmasterChanged(squadId, player)` that `MatchService` sets.
5. Doors: keep `DoorOpenDelay = 4`. Add a ship-wide "Doors open in N" countdown in the ship UI.
6. **Auto-drop warning**: 10 s before end of line show "Auto-drop in N" to everyone still aboard.

### 6.2 Skydive changes
1. **Server link sanity** (`DropShip:_checkSkydivers`): if a follower's root is more than
   `MatchConfig.Skydive.MaxFollowGapMeters` (60 m) from the leader for more than 2 s, the server clears their
   `FollowLeader` (they fly solo) – protects against a stuck formation after lag. Banner to the follower:
   "Lost formation – flying solo".
2. **Break-off** (exists). Behaviour unchanged; the landing pose ends steering anyway.
3. When the leader finishes the skydive, followers' formation target freezes at the leader's landing spot;
   the follower lands on its own physics (existing). No change needed, verify in Studio.
4. **Dive trails** (client-only visuals, new `src/client/Match/DiveTrails.luau`): for every character with
   `DriftlineSkydiving == true`, attach a `Trail` between two `Attachment`s on the root (±1.2 studs on X):
   - own squad: squad slot colour, `Lifetime = 1.6`, `Transparency` 0.2 → 1, `WidthScale` 1 → 0;
   - other squads: warm white `#FFF1DC`, `Lifetime = 1.0`, more transparent (0.5 → 1) – everyone can see
     where enemies drop (Apex does too; it's fair information);
   - `LightEmission = 0.6`, `FaceCamera = true`; removed when skydiving ends.
   - Low graphics preset: own squad only, lifetime halved.
5. **Formation spacing**: keep `FollowSideSpacingMeters = 5`, `FollowBackSpacingMeters = 4` (feels tight like Apex).

### 6.3 Ship / skydive UI (`MatchHud` + `DropClient`)
Bottom-centre "drop panel" while aboard and skydiving:
- Title: "JUMPMASTER" (if you) or "FOLLOWING <name>" or "FLYING SOLO".
- Rows for each squadmate: slot colour bar, name, state icon (in ship / linked / solo / landed).
- Key hints from bindings: `[Space] Launch squad` / `[Space] Launch alone`, `[H] Hand off jumpmaster`,
  `[X] Break formation` (gamepad glyphs when the last input was a gamepad, as `MatchHud:_hintText` does).
- Doors / auto-drop countdowns (§6.1).
- On jump: a short whoosh (`AudioEvents` event `DropLaunch`), banner "Squad launched" for linked members.

---

## 7. S4 – Squad HUD

### 7.1 Teammate cards (`src/client/Hud/SquadCards.luau`, bottom-left, stacked above `Vitals`)
One card per squadmate (not you), in slot order. Size 240×44 px at 1080p (scaled by `HudStyle.scaleFor`).
Contents:
- Left: slot colour stripe; legend line-art icon (`Icons` – add `Legend<Id>` icons, original strokes).
- Name (`DisplayName`, 14 px bold, ellipsis at 16 chars).
- Shield cells + health bar (reuse the visual style of `Vitals`: slanted, tier colours from the character's
  `ShieldTier`), reading `Shield`/`MaxShield` character attributes and `Humanoid.Health/MaxHealth`
  (both replicate). If the character is not streamed in/absent, show the last known values dimmed.
- Right: distance in metres (`(mateRoot - myRoot).Magnitude * 0.28`), and an ultimate-ready pip when
  the shared `AbilityState` says the ult is full (read `UltBase`/`UltStamp`; if a helper doesn't exist in
  `AbilityState`, compute with the same formula and report).
- State overlays (priority): **Disconnected** (player left: card stays greyed with "LEFT" for the rest of the
  match), **Eliminated** (grey, X glyph), **Downed** (`DriftlineDowned` – red pulsing border, "DOWN"; hook for
  the knockdown build), **Skydiving/In ship** (small chevron glyph), **Jumpmaster** (small wing glyph during the drop).
- Per-mate options live in the in-game menu (`Menu` → new tab "SQUAD"): it lists mates with a **Mute pings**
  toggle each (writes `DL_PingMuted_<userId>`, ping spec §8.8).
- Hidden in the lobby and while the frontend presentation is active (`HudStyle.hideDuringPresentation`).

### 7.2 World nameplates (`src/client/Hud/Nameplates.luau`)
- For each living squadmate: a `BillboardGui` on their `Head` (fallback root) with `AlwaysOnTop = true`,
  `LightInfluence = 0`, `MaxDistance = 1500`, size `UDim2.fromOffset(160, 40)`, `StudsOffsetWorldSpace = (0, 2.6, 0)`.
  Shows a slot-colour chevron + name; the name hides beyond 80 m, chevron stays (so far mates stay findable).
  Distance text appears when > 25 m.
- While the mate is behind a wall it is still shown (squad info, Apex-like).
- Fade to 40 % when close to the crosshair (< 60 px) so it never blocks aim.
- Enemies get **no** nameplate (Roblox default name display must be off: set
  `Humanoid.DisplayDistanceType = None` on all characters server-side at spawn, or `NameDisplayDistance = 0`
  via `StarterPlayer`; check `CharacterPresentation` doesn't already do it).
- Not shown in the lobby, ship (they're inside you anyway) or while spectating that mate.

### 7.3 Minimap / compass
Minimap already draws mates. Add: mates that are eliminated vanish (already filtered by `MatchAlive`);
downed mates draw with a red ring (hook); jumpmaster draws a ring during the drop. Compass: small slot-colour
ticks for mates (reuse `Compass:setMarkers` from the ping spec – if ping isn't built yet, add the method here,
same signature).

---

## 8. S5 – Spectating squadmates

### 8.1 When
A player is spectating when: match state is `Dropping`/`Playing`, their `MatchAlive == false`, their squad
still has a living member (`SquadAlive` folder or computed from mates' `MatchAlive`), and they haven't left
the match. The knockdown spec can delay this (e.g. while a banner is collectible) – honour player attribute
`DriftlineAwaitingRespawn` (bool): spectate still happens, UI shows "Waiting for respawn" instead of
"Eliminated" (hook only).

### 8.2 Server (`src/server/Match/Spectate.luau`, used by `MatchService`)
- On elimination of a player whose squad is alive: set player attribute `Spectating = true` and
  `SpectateTarget = <userId of first living mate by slot>`.
- The eliminated player's character respawns in the lobby as today (CharacterAutoLoads); on that new character
  set `MovementHandoff.set(character, "Spectate")` and anchor the root at the lobby spawn (far from the arena,
  so it needs no hiding).
- **Streaming**: set `player.ReplicationFocus = targetRoot` so the spectated area streams in when
  `Workspace.StreamingEnabled` is on; clear it (`nil`) when spectating ends. Do this regardless of the current
  streaming setting.
- Request `SpectateNext(direction: 1 | -1)` (validated integer) → next living mate, update attribute + focus.
- When the target dies/leaves → auto-switch to the next living mate; if none → spectating ends (squad
  eliminated; existing banner + MatchEnd flow).
- Request `LeaveMatch` → `Spectating = false`, focus nil, unanchor and clear handoff, player becomes a normal lobby
  player (main menu opens via frontend). They are **not** in `Roster` any more for respawn purposes (knockdown spec
  can refuse this while `DriftlineAwaitingRespawn` with a confirm dialog – out of scope).
- On match end: clear all spectate state.

### 8.3 Client (`src/client/Match/SpectateClient.luau`)
- Camera: `Scriptable`, over-the-shoulder of the target: position = targetRoot.CFrame * (2, 2.5, 8) studs,
  looking along the target's facing, pitched by the replicated `DLAim` attribute (PoseNet; radians, + = up).
  Smooth with a critically damped spring (reuse `Shared.Gunplay.Spring` if it fits, else lerp 12/s).
  Collide-safe: raycast from target head to the desired camera position and pull in if blocked.
- Claim the camera through `OrbitCamera`-style claims? OrbitCamera is for ship/skydive; when the spectated mate
  is skydiving use `OrbitCamera` around them (same code path the skydive uses for yourself).
- UI (`HudStyle`): top-centre "SPECTATING · <name>" in slot colour, the mate's vitals card enlarged at bottom-left,
  your squad cards, minimap centred on the target, ping markers (the ping client already receives them).
  Bottom hint: `[A]/[D] or [LB]/[RB] Switch` · `[Hold Esc / B] Leave match` (hold 1.5 s with a fill ring to
  avoid accidents).
- Input while spectating: gunplay, abilities, ping placement disabled (they check `MatchAlive`/handoff; verify).
- Reduced motion: no spring overshoot, plain lerp.

---

## 9. Config (add to `MatchConfig.luau`)

```lua
MatchConfig.Squads = {
	FillDefault = true,
	InviteExpiry = 30,          -- s
	MaxPendingInvites = 5,
	LobbyPanelKey = Enum.KeyCode.J,
	LobbyPanelGamepad = Enum.KeyCode.DPadRight,
	UseRobloxParties = true,
}
MatchConfig.LegendSelect = {
	Enabled = true,
	TurnTime = 8,               -- s per pick (Driftline choice)
	RevealTime = 3,             -- s lineup after the last pick
	LastPickerIsJumpmaster = true,
}
MatchConfig.Ship.HandOffCooldown = 1
MatchConfig.Ship.AutoDropWarning = 10
MatchConfig.Skydive.MaxFollowGapMeters = 60
MatchConfig.Skydive.FollowGapGrace = 2
MatchConfig.Trails = { OwnLifetime = 1.6, EnemyLifetime = 1.0, EnemyColor = Color3.fromRGB(255, 241, 220), Width = 2.4 }
MatchConfig.Nameplates = { MaxDistanceStuds = 1500, NameHideMeters = 80, DistanceShowMeters = 25 }
MatchConfig.Spectate = { ShoulderOffset = Vector3.new(2, 2.5, 8), LeaveHoldTime = 1.5 }
MatchConfig.Debug.LegendTurnTime = 2
```
Debug resolution: `MatchConfig.resolve()` gains `legendTurnTime`.

---

## 10. Interfaces / hooks for other systems

| Hook | Producer | Consumer |
|---|---|---|
| `DriftlineDowned` (character attr, bool) | knockdown build | SquadCards, Nameplates (red), Minimap ring, ping downed wheel |
| `DriftlineAwaitingRespawn` (player attr, bool) | knockdown/beacon build | Spectate UI text; LeaveMatch confirm |
| `MatchService:eliminate(player, cause)` | knockdown build | existing; Spectate starts from here |
| `MatchService.onJumpmasterChanged` | DropShip | banner + HUD |
| `SquadBuilder.build` | MatchService | tests, future matchmaking |
| `Spectating`, `SpectateTarget` (player attrs) | Spectate server | SpectateClient, HUD, ping client |
| `PickOrder`, `PickTurnEndsAt`, `PickLocked` (player attrs) | MatchService | legend select UI |
| `LobbySquadId`, `LobbySquadLeader`, `DL_FillSquad` (player attrs) | lobby squads | lobby panel, main menu |
| `Compass:setMarkers` | this spec or ping spec (whichever lands first) | both |

---

## 11. Server authority and security
- All squad, pick, jumpmaster, link and spectate state lives on the server as attributes; clients only request.
- `_onRequest(player, request, arg)`: `request` via `RemoteGuard.isOneOf(Requests)`; `arg` validated per request:
  `Invite/Accept/Decline/Kick`: `RemoteGuard.isInteger(arg, 1, 2^53)` and the player is in this server;
  `SetFill`: boolean; `PickLegend`: `RemoteGuard.isShortString(arg, 32)` and `Legends.get(arg)`;
  `SpectateNext`: `arg == 1 or arg == -1`. Everything else: `arg == nil`.
- State gates: invites only in `Waiting`; picks only in `LegendSelect` on your turn; ship requests only while a
  passenger; spectate requests only while `Spectating`.
- Rate: existing 0.2 s cooldown + invite limiter (2/s, burst 5). Reject via `RemoteGuard.reject` (logged, no punishment).
- Display names in UI come from `Player.DisplayName` (Roblox-filtered); no free text anywhere in this spec.
- A client cannot make itself jumpmaster, re-link, pick a taken legend, spectate an enemy (server only ever sets
  `SpectateTarget` to a living squadmate), or keep `ReplicationFocus` on an enemy area.
- Add SelfTest/SecurityProbe cases: pick out of turn, pick taken legend, pick nonsense id, invite self/unknown id/
  NaN, spectate request when alive, 100 invites in 1 s.

---

## 12. Acceptance criteria

A1. Three solo players → one squad of 3; 2+1+1+1+1 (a party of two plus four solos) → 2 squads (2+1, 1+1+1) –
    verified by `SquadBuilder` tests and once in Studio with 6 clients if possible (Studio supports up to 8 test clients).
A2. A lobby squad of 2 with fill on gets a third player; with fill off (both off) they play as a duo.
A3. Roblox party members (Party Simulator or published test) land in the same squad.
A4. Legend select: picks happen in turn order, a taken legend cannot be locked (UI greys it, server rejects a
    forged request), timeouts auto-pick, the last picker is jumpmaster, and select takes ≤ 27 s for a full squad.
A5. `LegendSelect.Enabled = false` gives exactly today's flow.
A6. In the ship: the jumpmaster's launch takes linked mates; a mate who pressed X stays aboard and can launch alone;
    hand-off goes to the next linked slot with a banner; leave/death of the jumpmaster in the ship passes the role
    with a banner.
A7. Linked mates fly in formation and land near the jumpmaster; X breaks formation at any time before the landing pose;
    a follower more than 60 m away for 2 s is unlinked by the server.
A8. Dive trails: own squad in slot colours, others warm white, none after landing; Low preset own squad only.
A9. Squad cards show both mates' shields/health updating within 0.2 s of damage, distance, legend icon,
    eliminated/left states.
A10. Nameplates show only for squadmates, through walls, never for enemies; Roblox default names hidden for everyone.
A11. When eliminated while a mate lives, you spectate them within 1 s, can switch, see their HUD info and pings;
     when they die you switch automatically; when the squad is out the end flow runs; "Leave match" (hold) returns
     you to the lobby/menu.
A12. Forged/garbage requests are rejected without errors (security self-test passes).
A13. CI green (StyLua, Selene, Rojo, Lune tests, static analysis); existing Match tests still pass.

---

## 13. Test plan

### 13.1 Lune unit tests (`tests/specs/Squads.spec.luau`)
- `SquadBuilder`: sizes, uniqueness, groups together, minimal squads (table of cases incl. 1; 3; 2+1; 2+2+2;
  2+2+1+1; 3+3+1; 5 (split 3+2); noFill duo + solos; 45 solos → 15 squads), determinism with `FakeRandom`.
- Legend pick logic as a pure module `src/shared/Match/LegendPick.luau`:
  `LegendPick.new(order: {userId}, legends: {string}, turnTime) :pick(userId, legend, now) -> ok, reason`,
  `:tick(now) -> autoPicks`, `:jumpmaster() -> userId`, `:isDone()`; cases: out of turn, taken, timeout picks
  preferred, timeout falls back to first free, player removed mid-select, 2-player squad.
- Relinquish order helper (pure function `DropShip.nextJumpmaster(slots, linked, current)` extracted) cases.
- Follow-gap rule as pure function `shouldUnlink(gapMeters, overSince, now, config)`.
- `MatchConfig.resolve()` includes `legendTurnTime`; debug value used in debug mode.

### 13.2 Studio checklist (append "Squads" section to `docs/qa/STUDIO_TEST_CHECKLIST.md`)
1. Test > Clients and Servers with 3 clients, `DriftlineDebugMatch` unticked but `MinPlayersToStart` = 2: squad up
   via invites (J), fill on/off, start, legend select turns, jumpmaster = last picker.
2. Ship: X unlink, H hand-off, launch together, launch alone; auto-drop countdown.
3. Skydive: formation, break-off, trails, landing together.
4. HUD: cards, nameplates through a wall, distances.
5. Kill one client (reset character): spectate, switch, leave match. Kill all: end flow.
6. 6 clients (if the PC handles it): two squads, verify enemies have no nameplates and trails are white.
7. Party Simulator (if available in the person's Studio): a 2-person party ends up together.

---

## 14. Files to add / touch

Add:
- `src/shared/Match/SquadBuilder.luau`, `src/shared/Match/LegendPick.luau`
- `src/server/Match/LobbySquads.luau` (invites, parties, fill), `src/server/Match/Spectate.luau`
- `src/client/Match/LobbySquadPanel.luau`, `src/client/Match/LegendSelectClient.luau`,
  `src/client/Match/DiveTrails.luau`, `src/client/Match/SpectateClient.luau`
- `src/client/Hud/SquadCards.luau`, `src/client/Hud/Nameplates.luau`
- `tests/specs/Squads.spec.luau`
- `docs/SQUADS.md` (controls + how to test with several clients, Dutch/English as other docs)

Touch:
- `src/shared/Match/MatchShared.luau` – state `LegendSelect`; requests `Invite`, `AcceptInvite`, `DeclineInvite`,
  `LeaveSquad`, `Kick`, `SetFill`, `PickLegend`, `SpectateNext`, `LeaveMatch`; event `SquadInvite`; new attributes.
- `src/shared/Match/MatchConfig.luau` – §9.
- `src/server/Match/MatchService.luau` – split `_runMatch`, legend select, spectate wiring, request args.
- `src/server/Match/Roster.luau` – `addSquads`.
- `src/server/Match/DropShip.luau` – jumpmaster from attribute, cooldown/order, link sanity, callback.
- `src/client/Match/DropClient.luau` – X unlink in ship, drop panel hints.
- `src/client/Match/MatchHud.luau` – drop panel, countdowns, mates' downed/jumpmaster rings, hook SquadCards/Nameplates.
- `src/client/MatchMain.client.luau` – construct new client modules.
- `src/client/FrontendMain.client.luau` / `Frontend/*` – react to `LegendSelect` (Stage shots); MainMenu fill toggle.
- `src/client/Hud/Icons.luau` – legend + state glyphs; `Compass.luau` – `setMarkers` (if not there yet).
- `src/client/Menu/Menu.luau` – "SQUAD" tab with mute toggles.
- `src/server/Security/SelfTest.luau`, `src/client/SecurityProbe.client.luau` – cases from §11.
- `docs/match-loop.md` (controls table), `docs/qa/STUDIO_TEST_CHECKLIST.md`.

Don't touch: movement controller, gunplay, abilities internals (only call `AbilityService.setLegend`), knockdown/loot files.

---

## 15. Build order (suggested PR split – one builder can do them in sequence)
1. **PR A – Formation + legend select (server + tests)**: SquadBuilder, LegendPick, LobbySquads (without UI),
   MatchService split, MatchShared/Config, minimal legend select UI (strip + timer, no Stage polish).
2. **PR B – Ship/skydive + squad HUD**: DropShip/DropClient changes, DiveTrails, SquadCards, Nameplates, drop panel.
3. **PR C – Spectating + lobby panel UI + Stage polish**: Spectate server/client, LobbySquadPanel, Stage shots, menu SQUAD tab.
Each PR: CI green → merge to main (project rule).

---

## 16. Risks and open questions
- `Player.PartyId` / Party API availability in Studio: test with the Party Simulator beta or a published place; the
  in-game invite flow works without it.
- Spectate camera uses replicated pitch (`DLAim`) at ≤ 12 Hz: slightly smoothed but not first-person-exact.
  Acceptable; a true first-person spectate would need extra replication.
- Legend select adds ~27 s before the ship; with `Enabled=false` testing stays fast.
- Only 3 legends exist, so a full squad always ends with all three: fine, more legends come later.
- Open for the person (non-blocking defaults chosen): 8 s per pick; J for the squad panel.

---

## 17. Build prompt (paste into a new Sonnet builder thread)

```
You are the builder for Driftline's trios squads (repo gamebrentnl-sys/Driftline, Roblox, Rojo + Luau).
Read docs/specs/squads-dropship.md fully; it is the source of truth. Then read the existing match loop:
src/shared/Match/{MatchConfig,MatchShared,MovementHandoff}.luau, src/server/Match/{MatchService,Roster,DropShip}.luau,
src/client/Match/{DropClient,SkydiveClient,MatchHud,OrbitCamera}.luau, src/client/MatchMain.client.luau,
src/server/Security/RemoteGuard.luau, src/server/Abilities/AbilityService.luau (setLegend), src/shared/Abilities/Legends.luau,
src/client/Hud/{HudStyle,Vitals,Icons,Minimap,Compass}.luau, src/client/Frontend/{Stage,MatchIntro,MainMenu}.luau, tests/README.md,
and docs/specs/ping-system.md section 8.8 (ping mute settings) and section 9.

Build in the PR order of spec section 15 (A: formation + legend select, B: ship/skydive + squad HUD,
C: spectating + lobby panel + Stage polish). Start each PR with the pure modules and their Lune tests
(tests/specs/Squads.spec.luau), then server, then client.
Rules: extend existing code, don't rewrite it; keep LegendSelect.Enabled=false giving today's flow; every new request
argument validated with RemoteGuard; all state server-owned as attributes; original names and glyphs only (no Apex names);
HudStyle for UI; Selene roblox std (UDim2.fromOffset/fromScale); StyLua formatting; config values exactly as spec §9.
Do not touch movement, gunplay, ability internals, loot or knockdown files; use the hooks in spec §10.
If the spec conflicts with main or something is impossible, do NOT guess: list it under "Deviations from spec" in the PR
and tell the coordinator. Merge each PR into main once CI is green. Reply to the person in Dutch, short.
```
