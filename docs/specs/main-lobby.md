# 11 · Main lobby (squad lineup, play/matchmaking, tab bar)

Status: Ready to build (LB-A and LB-B first, in parallel) · Owner: frontend builders (Sonnet) ·
Depends on: nothing to start; uses the HUD/interface design system (`docs/specs/hud-interface.md`,
`UiTheme`) when it lands, Brand/HudStyle until then · Written 2026-12-13 from `main` at `dd3bc37`.

This spec changes no code. It turns the person's request ("the main lobby must look like this",
with a reference screenshot of the reference game's lobby) into PR-sized build tasks. The
reference was used only for **information design** (where things are, what states exist, how big
they are). Every name, logo, icon, character, colour and sound in Driftline stays original. Do not
commit reference screenshots.

---

## 0. TL;DR for the coordinator and builders

The lobby becomes the screen you live in between matches: your squad of three stands in the lit
hangar (you in the middle, party members left and right, dressed as their legends, with name
plates, ready badges and mic icons above them), a tab bar runs across the top (PLAY · LEGENDS ·
ARSENAL), the big PLAY button with a mode card sits bottom-left, a squad panel sits on the right,
and a chat line runs along the bottom. Pressing PLAY now really **queues** you: only queued players
go into the next match (today everyone in the server is pulled in).

| Task | What | Model | Depends on | Studio import |
|---|---|---|---|---|
| **LB-A** | Server queue + ready + modes (`LobbyQueue` pure module, MatchService uses queued players only, lobby respawn fix, requests, attributes, Studio debug path) | Sonnet | none | no |
| **LB-B** | Lobby scene: lineup stage shot, three slots, squadmate rigs (PersistentPerPlayer streaming + HeroArmor), idle/ready/lock-in poses, lineup light rig, empty-slot pedestals | Sonnet | none (reads attributes from LB-A, works solo before it) | no |
| **LB-C** | Lobby UI shell: tab bar with Roblox top-bar safe area, play panel state machine + mode selector, 3D-anchored name plates, responsive layout, input/gamepad | Sonnet | LB-A (attributes), LB-B (rig head points); uses UiTheme if merged | no |
| **LB-D** | Squad side panel (your squad, invite friends, players here, fill, invite toasts), last-match card, chat line | Sonnet | LB-C | no |
| **LB-E** | Flow integration: join → lobby, lobby → deploy → legend select, end screen → lobby/requeue, Proving Yard hand-off, music/SFX, PhotoCams "Lobby", docs + Studio checklist | Sonnet | LB-C (LB-D may land in parallel) | no |

Build order: **LB-A ∥ LB-B → LB-C → LB-D ∥ LB-E.** No uploads, no purchases, no publishing.
Cross-server matchmaking (separate lobby and match places with reserved servers) is designed for
in section 6.8 but is **out of scope** here: it cannot be tested in Studio and needs publishing.

---

## 1. Goal and feel

When you join (after the loading screen) or come back from a match, you should feel like you're
standing with your squad in a staging bay, about to deploy:

- **The squad is the hero of the screen.** Three full-body characters fill about three quarters of
  the screen height, lit like a photo shoot (warm key, cool rims, darker background), breathing and
  shifting weight, never frozen T-poses.
- **You know your state at a glance.** Ready badges above each head, one big button that always
  says what will happen when you press it (PLAY, READY, CANCEL, a running matchmaking timer), and a
  mode card that says what you're queueing for.
- **Everything is one click away and nothing is fake.** Only tabs and buttons that work are shown.
  No currencies, stores, battle passes or challenges that don't exist (honesty rule from the
  frontend thread: "every button does something real").
- **Fast in and fast out.** PLAY to matchmaking in one press. After a match, one press to queue
  again or to return to the lobby (players of the reference game complain about many clicks after a
  match, see 2.5).

## 2. Researched behaviour (reference game, with sources and confidence)

Facts we follow. "Observed" means read from the person's reference screenshot (1920×1080) or
general knowledge of the genre; "sourced" has a link.

### 2.1 Screen layout (observed, high confidence)

Measured on the reference screenshot, as fractions of a 1920×1080 frame:

| Element | Position / size | Notes |
|---|---|---|
| Logo block | top-left corner, ~120×130 px | **We can't use this corner**: Roblox's menu and chat buttons live there (2.6). Our mark moves into the tab bar. |
| Tab bar | y 0-84 px, x 380-1410 px, 5 tabs ~205 px each | Uppercase condensed type ~30 px cap height, active tab on a coloured slanted plate with a 6 px underline; inactive tabs light grey on dark slanted plates separated by diagonal cuts. |
| Squad lineup | centre player x ≈ 0.49, head top y ≈ 0.20, feet y ≈ 0.93 (≈ 73 % of height); side players x ≈ 0.29 and 0.72, head y ≈ 0.28-0.30, feet y ≈ 0.82-0.85 (≈ 55 %) | Sides stand **behind** the centre (smaller), turned slightly inward. Space between them is open, background visible. |
| Name plates | above each head: centre plate y ≈ 0.10-0.17, sides y ≈ 0.15-0.21 | Ready badge (diamond with a tick, ~80 px) at the plate's left end, then a slanted name bar with a party-leader mark and a speaker/mic icon; "View Stats" link under the centre plate. |
| Play panel | bottom-left: mode card x 48-412, y 735-900 (≈ 365×165 px); button y 915-1025 (≈ 365×110 px) | Card: mode name ("PLAY …" big), sub line ("MATCHMAKING…"), spinner; button turns into CANCEL while searching, with an accent bar along its bottom edge. |
| Chat line | y ≈ 1000-1025, x 450-1480 | "Say:" prompt on a translucent bar. |
| Side panel | right 23 % (x 1480-1920), full height | Status header ("WAITING FOR A MATCH", roster shortcut), YOUR TEAM portraits, a collapsible challenges list, then other content. Collapsible. |

### 2.2 Party and ready flow (sourced, medium-high confidence)

- In a party every member readies up; a tick replaces the player's level next to their name when
  they're ready. Matchmaking starts when the party is ready; a solo player just starts
  matchmaking directly. "Party not ready" means a member's ready state didn't register.
  ([Twinfinite guide][twin], 2019, flagged by the site as possibly outdated; consistent with the
  screenshot, where all three have ticks while matchmaking).
- **Fill** (default on) lets the matchmaker add strangers to an incomplete party; turning it off
  ("No Fill") sends you in short-handed. It is a checkbox before the match, limited to a few players
  per match and not allowed in ranked. ([SVG: no-fill explained][svg])
- Lobby legends mostly "stood around"; a few got lobby idle animations later (Season 13 added a
  paired animation). So **subtle idle motion** is the genre baseline, character-specific idles are
  a bonus. ([Gamepur][gamepur])

### 2.3 Matchmaking timing (sourced)

- Average ranked queue times were shown as ~25-35 s across skill brackets in 2023; the developer
  said queues at the top end were *too short* because it favoured speed over fairness.
  ([PC Gamer, 20 Jul 2023][pcg])
- In 2026 the developer raised the search window from 30 to 60 s before skill criteria widen.
  ([EA matchmaking update][ea-mm])

For Driftline this means: show an **elapsed** timer (not a fake estimate), and the honest queue
count, because our servers are small (section 6.2).

### 2.4 Legend choice (observed, high confidence)

The lobby shows each player's **chosen** legend; the real pick with pick order happens in the match
(character select), where duplicates in a squad are not allowed. Driftline already has that: the
in-match legend select (spec squads-dropship, PR 65/68/69). The lobby LEGENDS tab sets your
preferred legend (today `AbilityService.setLegend` via `SelectLegend`), which legend select already
uses as your default lock on timeout.

### 2.5 After the match (sourced, medium confidence)

- Players get **requeue** or **return to lobby** after a match; requeue starts at once and can still
  be undone by holding a key until the next match connects. Players complained about an extra
  confirmation screen. ([EA forums, requeue/return UI][ea-requeue])
- Older complaint: too many presses (Space, OK, …) before reaching the lobby, unskippable stat
  screens. ([EA forums, UI flow][ea-flow])

So: the end screen gets **two** buttons (QUEUE AGAIN, LOBBY), no confirmation step, stats on one
screen, skippable.

### 2.6 Roblox constraints (sourced)

| Fact | Consequence | Source |
|---|---|---|
| `ScreenGui.ScreenInsets = CoreUISafeInsets` keeps UI clear of device cutouts **and** Roblox core UI (top bar buttons); `TopbarSafeInsets` limits content to the free space inside the top bar; `GuiService.TopbarInset` (Rect) is that free area; `GuiService:GetInsetArea(insets)` returns a Rect per inset type (docs example: top bar 58 px tall) | Tab bar sits in its own row **below** the Roblox top bar, positioned from `TopbarInset` at runtime (never hard-coded). The left top corner stays free for Roblox buttons. | [ScreenInsets][rbx-insets], [GuiService][rbx-gui] |
| `Model.ModelStreamingMode = PersistentPerPlayer` + `Model:AddPersistentPlayer(player)` keeps a model present for chosen players "regardless of streaming settings" | Squadmates' characters are made persistent for each other, so every client can clone them for the lineup even though StreamingEnabled is on (the map PR turned it on, see frontend PR 74). | [Model][rbx-model] |
| `Players:GetHumanoidDescriptionFromUserIdAsync` / `CreateHumanoidModelFromDescriptionAsync` (the old names are deprecated) list no server-only restriction | Fallback when a squadmate's character is missing: server builds a rig; the client never builds avatars from user IDs itself (fewer web calls, same look for all). | [Players][rbx-players] |
| `Player.PartyId` (empty string = no party), `SocialService:GetPlayersByPartyId`, `PromptGameInvite` after `CanSendGameInviteAsync` | Roblox parties already seed lobby squads (squads PR A). The panel's "Invite friends" opens Roblox's own invite prompt. | [Player][rbx-player], [SocialService][rbx-social] |
| `AudioDeviceInput` (under the Player for voice users) has `Muted` (scriptable) and `Active` (read-only); no documented speaking-level API; community reports `AudioAnalyzer` on a device input reads 0 | The mic icon shows **voice on / muted** only, not live speaking. A "speaking" pulse is optional and must be behind a feature flag (off by default). | [AudioDeviceInput][rbx-adi], [DevForum report][df-rms] |
| TextChatService: custom UI can show a channel via `TextChannelWindow`; `TextChannel:SendAsync`, `MessageReceived`; private channels by `Instance.new("TextChannel")` + `AddUserAsync`, after `CanUsersDirectChatAsync` | The chat line sends to `RBXGeneral` with Roblox filtering intact. A squad channel is optional (LB-D stretch). | [TextChatService][rbx-tcs] |
| Matchmaking across servers = lobby servers put tickets in a `MemoryStoreQueue`, a coordinator reserves a server (`ReserveServerAsync`), assignments in MemoryStore, lobbies teleport their own players with `TeleportAsync` + `TeleportOptions.ReservedServerAccessCode`; budget 1000 + 120 × CCU requests/min; reserved-server teleports **cannot be tested in Studio** | Out of scope now; our queue API is shaped so a later `CrossServerQueue` can replace the in-server queue without UI changes (6.8). | [Supercraft guide][sc-mm], [DevForum MemoryStoreQueue][df-mq] |

## 3. What exists today (read before building)

| Area | File | What it does now | Change in this spec |
|---|---|---|---|
| Entry flow | `src/client/FrontendMain.client.luau` | Loading → `MainMenu` with flythrough; PLAY closes the menu; match state closes it; end screen → menu again | LB-E: opens the **Lobby** instead of MainMenu home |
| Home menu | `src/client/Frontend/MainMenu.luau` | Left nav (Play / Legends / Arsenal), nameplate, status line | LB-C: becomes the lobby shell's LEGENDS and ARSENAL pages; the home nav is removed |
| Camera + 3D | `src/client/Frontend/Stage.luau` | `show("Hangar"\|"Legend"\|"Weapon"\|"Lineup"{players,pose})`, framing solver, DOF, anchoring, PresentationGate | LB-B: new shot **"Lobby"** `{ members, readyByUserId }`; keep the rest |
| Rigs | `HeroPreview.luau`, `HeroPoses.luau` | Avatar clone + `HeroArmor.apply`; procedural poses (Poised, Listening, Braced, Victory, Defeat, intros) | LB-B: idle layer, ready gesture, lock-in pose; source can be any character model |
| Hangar | `src/server/Frontend/Hangar.luau`, `src/shared/Frontend/HangarLayout.luau` | Persistent model at (-6000, 400, -6000); `Points.Lineup` | LB-B: new `Points.LobbySlots`, lineup light rig, slot pedestals (inside the Persistent model) |
| Squads | `src/server/Match/LobbySquads.luau`, `src/shared/Match/LobbyRoster.luau`, `client/Match/LobbySquadPanel.luau` (J) | Invites, accept, kick, leave, fill; attributes `LobbySquadId`, `LobbySquadLeader`, `DL_FillSquad` | LB-A reads them; LB-D replaces the J panel UI (server unchanged) |
| Match loop | `src/server/Match/MatchService.luau` | `_runLobby` counts **all** players; `_runMatch` takes **all** players; `CharacterAutoLoads=false` for the whole match | LB-A: queued players only; lobby players respawn by hand |
| Legend select | `client/Match/LegendSelectClient.luau` | In-match picks | unchanged |
| End screen | `src/client/Frontend/MatchEnd.luau` | Lineup + stats + countdown + Continue | LB-E: QUEUE AGAIN + LOBBY buttons |
| Studio flow | `MatchConfig.DebugControls` (F6 start / F7 abort, PR 76) | Manual start in debug | LB-A: PLAY in Studio debug acts like F6 |
| In-game menu | `src/client/Menu/Menu.luau` (L / P) | Legends/Arsenal/Settings overlay | Settings stays here; lobby's gear button opens `Menu:open("Settings")` |
| Styles | `Shared.Brand.Brand`, `Hud/HudStyle`, `Frontend/UiKit` | Two style sets | Use **UiTheme** (below) when merged |

### 3.1 Shared UI design system (agreed with the HUD/interface spec thread)

From `docs/specs/hud-interface.md` (branch `claude/project-thread-8sdx10`, landing soon):

- Modules: `src/shared/Ui/UiTheme.luau` (pure tokens), `src/client/Ui/SafeArea.luau`
  (`SafeArea.get() -> {top,left,right,bottom}` in design px, `SafeArea.Changed`; built from
  `GuiService.TopbarInset` + ScreenInsets), `src/client/Ui/UiScale.luau` (one scale for every
  ScreenGui), `src/client/Ui/Plate.luau` (panel/chip/bar builders). `Brand` and `HudStyle` become
  thin wrappers.
- Type (design px at 1080p, nothing readable under 15): `UiTheme.Type.Display 64, NumeralXL 56,
  NumeralL 34, NumeralM 26, NumeralS 20, Title 28, Heading 22, Label 18, Body 18, BodySmall 16,
  Caption 15, KeyCap 15`. Fonts: `UiTheme.Font.Numeral` (Teko), `.Label` (Rajdhani), `.Body`
  (Barlow), Titillium Web fallback.
- Colour: `UiTheme.Color.Ink, Plate, PlateRaised, Stroke, TextPrimary, TextSecondary, TextDisabled,
  Accent (cyan), Warn (amber), Danger, Success, Squad[1..3]`.
- Space: `UiTheme.Space.S1 4, S2 8, S3 12, S4 16, S6 24, S8 32, Edge 32`. Plates: `UiTheme.Plate.Hud,
  Solid, Chip, Glass`. Motion: `UiTheme.Motion.Fast 0.12, Normal 0.22, Slow 0.45` (snap with reduced
  motion).

**Rule for builders:** if `ReplicatedStorage.Shared.Ui.UiTheme` exists on `main` when you start,
use it and nothing else for type/colour/space. If not, add `src/client/Lobby/LobbyStyle.luau`
that maps the **same token names** onto `Brand` values (one file), so switching later is a
one-file change. Lobby-only components are proposed to the design system as extension points:
`TabBar`, `ReadyBadge`, `NamePlate`, `ModeCard`, `BigButton` (section 9).

## 4. Scope

**In scope**
1. In-server queue: PLAY / READY / CANCEL, party ready rule, fill, matchmaking states with real
   timer and counts, requeue after a match, modes (Trios; Proving Yard when the range exists).
2. Lobby scene: squad lineup in the hangar, squadmates' real avatars in their legends' armour,
   idle motion, ready gesture, lock-in pose, lineup lighting, empty slots with invite.
3. Lobby UI: tab bar (PLAY, LEGENDS, ARSENAL + squad and settings icon buttons), play panel with
   mode card and mode selector, name plates with ready badge / leader mark / mic state, squad side
   panel (collapsible), chat line, last-match card.
4. Transitions: join → lobby, lobby → deploy → legend select, match end → lobby or requeue,
   lobby ↔ Proving Yard / lobby course (M to come back).
5. Responsive layout: 16:9, 16:10, 21:9, 4:3, phone landscape, console (10-foot), Roblox top bar.
6. Keyboard/mouse, gamepad, touch.

**Out of scope** (later specs)
- Cross-server matchmaking and separate lobby/match places (designed for in 6.8).
- Progression, XP, levels, currencies, store, battle pass, challenges, cosmetics/skins, banners
  (frames/poses/trackers), friends list beyond Roblox's invite prompt, ranked.
- Per-legend authored lobby animations (needs uploaded animations; procedural only here).
- Live "speaking" detection on the mic icon (flagged, off by default).
- Bots that fill the queue.

## 5. Where it plugs in (new and changed files)

```
src/shared/Lobby/LobbyConfig.luau        all tuning (section 7)
src/shared/Lobby/LobbyQueue.luau         pure queue + ready rules (Lune-tested)          LB-A
src/shared/Lobby/LobbyLayout.luau        pure layout solver (safe area, breakpoints)     LB-C
src/shared/Lobby/LineupMath.luau         pure slot order + framing numbers               LB-B
src/server/Lobby/LobbyService.luau       thin server wrapper: requests, attributes,
                                         persistence of squadmate characters, respawns   LB-A (+LB-B persistence)
src/client/Lobby/Lobby.luau              shell: open/close, tabs, pages, input           LB-C
src/client/Lobby/TabBar.luau             top tab bar                                     LB-C
src/client/Lobby/PlayPanel.luau          mode card + big button state machine            LB-C
src/client/Lobby/ModeSelect.luau         mode selector overlay                           LB-C
src/client/Lobby/NamePlates.luau         3D-anchored plates over the lineup              LB-C
src/client/Lobby/SquadPanel.luau         right panel (replaces LobbySquadPanel UI)       LB-D
src/client/Lobby/ChatLine.luau           "Say:" line + 5-message feed                    LB-D
src/client/Lobby/LastMatchCard.luau      last match result                               LB-D
src/client/Lobby/LobbyStyle.luau         only if UiTheme isn't on main yet               LB-C
src/client/Frontend/LobbyLineup.luau     rigs for the "Lobby" shot (uses HeroPreview)    LB-B

changed:
src/server/Match/MatchService.luau       queued players only; Requeue; lobby respawn     LB-A
src/shared/Match/MatchShared.luau        new attributes and requests (add, never rename) LB-A
src/shared/Match/MatchConfig.luau        DebugControls.PlayStartsMatch                   LB-A
src/client/Frontend/Stage.luau           show("Lobby", …) shot                           LB-B
src/client/Frontend/HeroPreview.luau     source = any character Model; setIdle/gesture   LB-B
src/client/Frontend/HeroPoses.luau       idle layer, ReadyGesture, LockIn                LB-B
src/shared/Frontend/HangarLayout.luau    Points.LobbySlots, LobbyFocus                   LB-B
src/server/Frontend/Hangar.luau          lineup light rig + slot pedestals               LB-B
src/client/Frontend/MainMenu.luau        pages reused inside Lobby; home nav removed     LB-C
src/client/FrontendMain.client.luau      opens Lobby                                     LB-E
src/client/Frontend/MatchEnd.luau        QUEUE AGAIN / LOBBY                             LB-E
src/client/Match/LobbySquadPanel.luau    J opens the lobby's squad panel instead         LB-D
src/shared/Graphics/PhotoCams.luau       set "Lobby"                                     LB-E
docs/LOBBY.md (new), docs/FRONTEND.md, docs/SQUADS.md, docs/NETWORK_SECURITY.md,
docs/tracking/MASTER_BACKLOG.md, ARCHITECTURE.md, CHANGELOG.md, docs/specs/README.md
```

Ownership: the HUD/interface thread owns `src/*/Ui/*` and `Hud/*`; this spec only **reads** them.
The characters thread owns `HeroArmor`/`HeroBody`; this spec only calls `apply`. If a builder needs
a change there, report it instead of editing.

## 6. Design

### 6.1 States (per player, shown on the big button)

```
                 ┌──────────── Cancel / member unready / squad change ─────────────┐
                 ▼                                                                  │
 Idle ──PLAY(leader/solo, all ready)──► Searching ──enough players──► Starting ──► Deploying
  │  ▲                                    (timer)        (countdown, lock last 5 s)   (LegendSelect)
  │  └─READY toggle (member)                                                          │
  │                                                                                   ▼
  └── match running without you: "InProgress" (PLAY = queue for next) ◄── Ending ◄─ InMatch
                                                         │
                                            QUEUE AGAIN ─┘ (Searching for next)
```

| Server state | Folder `QueueState` | Big button (leader/solo) | Big button (member) | Mode card sub line |
|---|---|---|---|---|
| Waiting, not queued | `Idle` | **PLAY** | **READY** / **UNREADY** (toggle) | "Fill teammates: On" or "No fill" |
| Waiting, squad not all ready | `Idle` | PLAY (dimmed text "Waiting for squad 1/3 ready") | READY | same |
| Waiting, queued, below min players | `Searching` | **CANCEL** | **CANCEL** | "MATCHMAKING… 0:14" + spinner, small: "3 in queue · need 6" |
| Waiting, countdown running | `Starting` | CANCEL (until `LockSeconds` left), then disabled "DEPLOYING" | same | "MATCH STARTING 0:08" |
| Match running, you're not in it | `InProgress` | **PLAY** (→ queued for next: "QUEUED FOR NEXT MATCH", CANCEL) | READY | "Match in progress · 7 squads left" |
| You're in the match | (lobby closed) | — | — | — |
| Proving Yard mode selected | any lobby state | **ENTER** | READY | "Firing range · practice" |

Matchmaking timer = `server now − QueueSince` (elapsed, mm:ss). Never an estimate.

### 6.2 Queue rules (server, `LobbyQueue` pure module)

A **group** is a lobby squad (`LobbySquadId`) or a solo player. Rules:

1. A member's `SetReady(true/false)` is accepted only while `QueueState ∈ {Idle, InProgress}` and
   the member isn't the leader (solo players and leaders don't need ready; their PLAY is the ready).
2. `Queue(true)` from a leader or solo is accepted when every other member is ready; the whole
   group becomes queued (`Queued=true`, same `QueueSince` for all). Otherwise the server answers with
   a notice "Squad not ready" (existing `_banner(player, text, "info")`), nothing changes.
3. `Queue(false)` from **any** member, a member's `SetReady(false)`, a member leaving / being kicked /
   joining, or a member leaving the game **dequeues the whole group** and clears members' ready
   flags (leader is never "ready"). Notice to the group: "<name> cancelled".
4. While `Starting` and fewer than `LockSeconds` remain, cancels are refused (button disabled).
5. Count = queued players. When count ≥ `minPlayersToStart` and the map is ready → `Starting` with
   `QueueStartsAt = now + StartCountdown`. If count drops below min → back to `Searching`.
   Groups that queue during `Starting` go in this match.
6. When the countdown ends, `_runMatch` receives **only queued players** (with characters). All
   other players stay in the lobby. After the match, everybody's `Queued` and `LobbyReady` are false
   except players who pressed **QUEUE AGAIN** (`Requeue`) during `Ending`: they are `Queued` again
   with a fresh `QueueSince`. For a party, the leader's requeue requeues the group only if every
   member also pressed QUEUE AGAIN (a member's press sets them ready); until then the group waits
   in the lobby, unqueued, keeping the ready flags of those who pressed it.
7. `minPlayersToStart` keeps its meaning (live 2, debug 1). Debug + manual start (Studio, PR 76):
   if `DebugControls.PlayStartsMatch` (default true), a queued group sets `_debugStart` exactly like
   F6, so pressing PLAY in Studio starts the short match after `StartDelay`. F6 keeps working and
   queues the presser's group first (so F6 alone still starts a match with you in it).
8. Mode: `SetMode(modeId)` from leader/solo only, only modes with `Enabled` and (for
   `ProvingYard`) only if the range exists (`Workspace:GetAttribute("DriftlineRangeReady") == true`,
   set by FR-A; if FR-A changed the name, use theirs and note the deviation). Members see the mode.
   Changing mode dequeues the group. Queue in `ProvingYard` = `EnterRange`: the server moves every
   ready member's character to the range entry (FR-A's spawn CFrame; `RequestStreamAroundAsync`
   first) and clears queue flags. No match is involved.

`LobbyQueue` is pure (no engine calls): it takes events (`setReady`, `queue`, `cancel`,
`groupChanged`, `playerLeft`, `tick(now, mapReady, settings)`) and returns the new per-player
flags and the folder state; `LobbyService` applies them to attributes. This makes every rule above
a Lune test.

### 6.3 Lobby respawns (bug fix needed by the queue)

Today `_runMatch` sets `Players.CharacterAutoLoads = false` for **everyone** until the match ends.
With a queue, players who aren't in the match stay in the lobby course / range, so:
- `LobbyService` connects `Humanoid.Died` for every player whose `SquadId` is 0 and calls
  `player:LoadCharacter()` after `Players.RespawnTime` (pcall).
- `PlayerAdded` while a match runs: `LoadCharacter()` once (they join the lobby).
- `_runMatch`'s `ensureCharacters` takes only queued players.

### 6.4 Lobby scene (LB-B)

**Slots** (hangar local space, platform top = y 0, camera side +Z), in `HangarLayout.Points`:

| Slot | Position | Yaw (toward camera) | Who |
|---|---|---|---|
| Centre | (0, 0, 1.2) | 0° | you, always |
| Left | (-4.6, 0, -1.4) | +14° | squadmate with the lower `SquadSlot`/join order |
| Right | (4.6, 0, -1.4) | −14° | the other squadmate |

`LobbyFocus = (0, 2.7, 0)`. Sides are 2.6 studs behind the centre so they read smaller, as in the
reference (2.1). `LineupMath.order(myUserId, members)` returns `{centre, left, right}`; with two
players the mate goes **left**; solo: only centre (side slots show empty pedestals).

**Shot "Lobby"** (new in `Stage`, using the same solver): `fov 34`, `pitch +3°` (camera slightly
below chest, looking up a touch), `height` solved so the centre rig's bounding box fills 72-76 % of
the viewport height, `screenX = 0.47` when the side panel is open (it takes the right ~21 %), 0.5
when collapsed (tween `Motion.Slow`). Drift 0.35 (off with reduced motion). DOF: focus on the
centre rig, far intensity 0.15 so the window wall softens; off on Low and with reduced cinematics
(existing rule).

**Rigs** (`LobbyLineup.luau`, wraps `HeroPreview`):
- Source model per member: your own character (as today), squadmates' **live characters**. The
  server (`LobbyService`, LB-B part) sets each player's character `ModelStreamingMode =
  PersistentPerPlayer` on `CharacterAdded` and calls `character:AddPersistentPlayer(mate)` for every
  current lobby squadmate (and `RemovePersistentPlayer` when the squad changes). Client clones the
  character when it exists; if it isn't there after 3 s, it shows a neutral silhouette rig (grey,
  standard R15 from `HeroPreview`'s stand-in path) with the name plate, and retries every 2 s.
- Legend look: `HeroArmor.apply(rig, legendId)` with the member's current legend (the attribute
  `Stage.legendOf` already reads). If the hero isn't imported, keep the plain avatar (no label in the
  lobby; the LEGENDS page keeps its "stand-in" note).
- Rebuild a slot only when its member or legend changes (signature check), never every frame.
- Max 3 rigs; destroy on hide (Stage rule).

**Motion** (procedural, `HeroPoses`): base pose per legend (Poised / Listening / Braced) plus an
**idle layer** on Motor6D.Transform:
- breathing: UpperTorso pitch ±1.2° at 0.25 Hz; shoulders ±0.8°;
- weight shift: LowerTorso roll ±2° at 0.08 Hz with knees counter-bending;
- head look-around: every 6-10 s (random) turn the neck to yaw ±12°/pitch ±5° over 0.8 s, hold
  1-2 s, return;
- per-slot random phase so the three never move in sync;
- **fidget** every 12-20 s, one per legend, 1.6 s: Kestrel checks the left wrist emitter, Lumen taps
  the wrist display, Halden rolls the right shoulder (original moves).
- **ReadyGesture** (0.8 s) when that member's ready flag turns on: short fist-to-chest + chin up;
  on turning off: drop the hand, small shrug.
- **LockIn** (0.6 s) when `QueueState` becomes `Starting`: all three square up to camera, weight
  centred, breathing continues.
- Reduced motion: base pose only, no idle layer, no gestures (state still shows on plates).

**Lighting rig** (server, inside the Persistent hangar model, names `LobbyKey`, `LobbyRim_L`,
`LobbyRim_C`, `LobbyRim_R`, `LobbyFill`; enabled by the client only while the "Lobby" shot is shown,
the way the hangar machinery only moves while the menu is open):

| Light | Type | Where (local) | Colour | Brightness / range | Shadows |
|---|---|---|---|---|---|
| Key | SpotLight, angle 70° | (−6, 9, 9) aimed at LobbyFocus | (255, 222, 190) warm | 3.5 / 26 | yes |
| Fill | SpotLight, angle 90° | (7, 4, 10) | (170, 200, 235) cool | 0.8 / 22 | no |
| Rim C | SpotLight, angle 45° | (0, 7, −5) aimed at centre's back | (120, 210, 255) cyan-white | 4 / 16 | no |
| Rim L / R | SpotLight, angle 45° | (∓7, 6, −6) aimed at side slot backs | (255, 170, 110) / (120, 210, 255) | 3 / 16 | no |

Plus: the window wall and background props dim while the Lobby shot is up (existing
`MenuScene.setLegendLook` path: add a `lobby` look with exposure −0.4 and background screens at 50 %).
**Shadowed lights total in the hangar must stay ≤ 12** (art-pass engine note: ~16 shadowed lights
before flicker).

**Empty slots**: a low hex pedestal (0.2 studs, `Plate` colour, emissive edge in `Accent` at 40 %)
with a faint volumetric beam (Beam, transparency 0.85, off on Low) and a floating
**"+ INVITE"** plate (name plate component in empty mode). Clicking it opens the squad panel's
invite list (LB-D) or Roblox's invite prompt if nobody else is in the server.

### 6.5 Lobby UI (LB-C, LB-D)

All sizes in design px at 1920×1080 through `UiScale`; positions come from `LobbyLayout.solve(
viewport, safeArea, topbarInset, panelOpen)`, a pure function returning rects (Lune-tested).

**Tab bar** (one row below the Roblox top bar):
- `y = topbarInset.Max.Y + S2` (fallback 58 + 8 if `TopbarInset` reads 0, i.e. top bar hidden),
  height 64. `x` from `safe.left + Edge` to `screen − safe.right − Edge − (panel width if open)`.
- Left: Driftline mark (from `Brand.logo`, 40 px tall). Then tabs **PLAY · LEGENDS · ARSENAL**,
  each min 180 px wide, `Type.Title` 28, `Font.Label` bold, uppercase, letter spacing via
  `TextScaled=false` and fixed size. Inactive: `TextSecondary` on `Plate` at 35 % transparency;
  hover: `TextPrimary`; active: `TextPrimary` on `PlateRaised`, 4 px `Accent` underline, the
  plate's right edge cut at a 20° slant (a rotated `Ink` frame masks the corner, clipped by the
  plate's `ClipsDescendants`). Tabs separated by 2 px slanted `Stroke` lines.
- Right end: icon buttons **SQUAD** (people icon + member count "2/3") and **SETTINGS** (gear;
  calls `Menu.get():open("Settings")` and hides the lobby until it closes).
- Keys: `Q` / `E` and gamepad `LB` / `RB` cycle tabs (gameplay keys are sunk while the lobby is up,
  existing PresentationGate rule). `1`/`2`/`3` jump to tabs.
- Narrow screens (< 1100 design px wide after scale): tabs shrink to text-only 140 px; < 760: icons
  only for SQUAD/SETTINGS and tabs in a horizontal `ScrollingFrame`.

**PLAY page** = the lineup + play panel + side panel + chat line (no extra panel over the squad).

**Play panel** (bottom-left, `x = safe.left + Edge`, bottom `= safe.bottom + Edge`, width 380):
- **Mode card** 380×150, `Plate.Solid` with a mode-specific backdrop (a `ViewportFrame` is NOT
  needed; use a generated gradient + the Driftline mark + a large faint map silhouette built from
  frames, no uploads). Lines: mode name `Type.Title` ("TRIOS", "PROVING YARD"), sub line
  `Type.Label` (map name "Sallow Coast" from `MatchConfig.Map.DisplayName`, or state text from
  6.1), small line `Type.Caption` (queue count / fill). Spinner: 3 arc segments rotating
  (0.9 s/turn; reduced motion: static with "…" text). Clicking the card, key **`G`** or gamepad
  **Y** opens **Mode select** (leader/solo only; members see a lock icon "Leader picks").
- **Big button** 380×104 under the card (gap `S3`): text `Type.Display` 64 → use 52 for
  "MATCHMAKING" lengths (auto-fit between 40 and 64, never `TextScaled`). Colours: PLAY = `Warn`
  (amber) plate with `Ink` text; READY = `Accent` outline + text; UNREADY/CANCEL = `PlateRaised` with
  `TextPrimary` and a 6 px `Danger` bottom bar; disabled = 50 % alpha. Pressed: scale 0.97 for
  `Motion.Fast`. Key **Space / Enter** or gamepad **A** (when no text box is focused) presses it;
  `Backspace` / gamepad **B** = cancel when searching.
- Fill toggle under the button (only Trios): checkbox chip "Fill teammates" (sends existing
  `SetFill`).

**Mode select** (overlay, LB-C): dims the scene (`Ink` 55 %), 2-4 large cards in a row (each
380×220): **TRIOS** (live), **PROVING YARD** (if range ready; otherwise hidden), future modes hidden
(not shown as "coming soon"). Select = `SetMode`, closes; Back closes.

**Name plates** (LB-C, `NamePlates.luau`, one ScreenGui, positions from
`camera:WorldToViewportPoint(head.Position + Vector3.new(0, 1.9, 0))` each `RenderStepped`, rounded
to whole pixels, hidden if behind camera):
- Layout per plate: **ReadyBadge** (64 px rotated-square badge; states: hollow `Stroke` outline =
  not ready, filled `Success` with tick = ready, filled `Accent` with pulsing ring = queued/searching,
  `Warn` = leader not needing ready shows a small chevron-crown "lead" mark instead), then a slanted
  **name bar** 300×44 (centre 330×48): display name `Type.Heading` (truncate with "…" at 18 chars),
  lead mark (two stacked chevrons, original) for the squad leader, **mic icon** at the right end
  (state: none = voice not enabled for that user, speaker = voice on, slashed = muted), and a 3 px
  underline in `Squad[slot]` colour. Under the bar: legend name + class mark chip
  (`Type.Caption`, `TextSecondary`).
- Centre plate (you) shows **"Change legend"** link (→ LEGENDS tab). Others show **"View profile"**
  (`GuiService:InspectPlayerFromUserId`). Leader sees **Kick** on hover of others (existing request).
- Empty slot plate: "+ INVITE" (6.4).
- Voice state: client checks `VoiceChatService:IsVoiceEnabledForUserIdAsync(userId)` once per
  member (pcall, cache) and, for players with an `AudioDeviceInput` child, reads `Muted`. Speaking
  pulse only if `LobbyConfig.Voice.SpeakingPulse` (default false).

**Side panel** (LB-D, right, width 400, top = tab bar top, bottom = `safe.bottom + Edge`,
`Plate.Glass`, collapsible to a 48 px tab with an arrow; key **`J`** / D-pad right toggles it, which
keeps the existing J habit):
1. Header: status line (same text as the mode card sub line) in `Type.Heading`.
2. **YOUR SQUAD**: up to 3 rows (64 px): Roblox headshot (`Players:GetUserThumbnailAsync(userId,
   HeadShot, Size100x100)`, cached), name, legend, ready badge (small), leader mark; leader gets Kick;
   you get **Leave squad** (when in a squad). Empty rows: "+ Invite".
3. **INVITE**: "Invite friends" button (`SocialService:CanSendGameInviteAsync` then
   `PromptGameInvite`; hidden if false), then **PLAYERS HERE** list of players in this server not in
   your squad and not in a match, each with an **Invite** button (existing `Invite` request);
   scrolling list, 12 rows visible.
4. Incoming invites: a toast above the play panel (not in the panel) with **Accept** (key `Y`,
   gamepad X) / **Decline** (key `N`, gamepad B while the toast has focus) and a 30 s bar (existing
   expiry).
5. **LAST MATCH** card (only after a match this session): placement "#3 of 15" or "CHAMPIONS",
   kills, damage, time survived (from `StatKills/StatDamage/StatSurvived`, already kept by
   `MatchStats`). Nothing else is invented.

**Chat line** (LB-D, bottom, between play panel and side panel, height 40, `Plate.Glass` 60 %):
placeholder "Say something…" `Type.Body`; **Enter** or `/` focuses it; Enter sends via
`TextChatService.TextChannels.RBXGeneral:SendAsync(text)`; Escape unfocuses. Above it, a feed of the
last 5 messages (from `TextChatService.MessageReceived`; `PrefixText` + `Text`, fade after 12 s).
While the lobby is open set `ChatWindowConfiguration.Enabled = false` and
`ChatInputBarConfiguration.Enabled = false`; restore both on close. If the player can't chat
(`TextChatService:CanUserChatAsync` false), hide the line. Optional stretch: a squad channel.

**LEGENDS tab**: the existing `MainMenu` legends page (list + detail + Select legend), restyled to
the tokens and moved under the tab bar; camera = existing `Stage.show("Legend", …)`. Selecting a
legend updates your centre rig when you return to PLAY.

**ARSENAL tab**: the existing arsenal page, camera `Stage.show("Weapon", …)`.

### 6.6 Transitions (LB-E)

| From → to | What the player sees | Timing |
|---|---|---|
| Join → lobby | Loading screen as today → camera flythrough ends on the Lobby shot (skip with reduced cinematics) → UI slides in: tab bar from top, play panel from left, side panel from right | flythrough as today; UI `Motion.Slow` staggered 0.06 s |
| Lobby → Starting | LockIn pose; button turns "DEPLOYING" when locked; music ducks −6 dB; `UiSounds.play("Countdown")` each of the last 5 s | countdown from config |
| Starting → LegendSelect | Full-screen `Ink` fade (0.35 s) with "DEPLOYING · SALLOW COAST" in `Type.Title`, then lobby closes and the existing legend select shows | fade 0.35 s in, out when select overlay is up |
| End screen → lobby | `MatchEnd` shows **QUEUE AGAIN** (requeue, key Space/A) and **LOBBY** (key Backspace/B), plus the real countdown; Continue is removed. Either goes to the lobby; QUEUE AGAIN shows the lobby already in Searching | as today |
| Lobby → Proving Yard | ENTER: fade, server moves the squad to the range entry, lobby closes, camera back to the character | fade 0.35 s |
| Lobby course / range → lobby | **M** (as today) reopens the lobby on PLAY | — |
| Match running, not in it | Lobby stays usable; mode card "Match in progress · N squads left" | — |

Audio: `Music.play("Lobby")` loop while the lobby is open (`MainMenu` loop stays for the first
flythrough only); `UiSounds`: Hover, Select, Tab (tab switch), Confirm (PLAY/READY), Back (cancel),
Notify (invite, squad change), MatchStart (Starting), Countdown, Error (refused). New names wanted
from the audio thread (fallback to the closest existing): `QueueStart`, `QueueCancel`, `ReadyOn`,
`ReadyOff`, `Deploy`. Use `UiSounds.play` only (pcall-free API already).

### 6.7 Server / client split and data

New **Player attributes** (added to `MatchShared.PlayerAttributes`):

| Attribute | Type | Written by | Meaning |
|---|---|---|---|
| `LobbyReady` | boolean | server | member ready (leaders/solo: always false) |
| `Queued` | boolean | server | in queue for the next match |
| `QueueSince` | number | server | server time the group queued (0 = not) |
| `LobbyMode` | string | server | mode id of the group (`Trios` default) |
| `Requeue` | boolean | server | pressed QUEUE AGAIN during Ending |

New **folder attributes** on `ReplicatedStorage.DriftlineMatch`: `QueueState`
(`Idle|Searching|Starting|InProgress`; `Idle` also when nobody is queued), `QueueCount`,
`QueueNeeded` (`minPlayersToStart`), `QueueStartsAt` (server time, 0 = none), `QueueLockAt`
(server time after which cancel is refused), `SquadsLeft` (existing count reused if present).

New **requests** on the existing `MatchRemote` (`MatchShared.Requests`): `SetReady(boolean)`,
`Queue(boolean)`, `SetMode(string)`, `Requeue()`. All go through `MatchService:_onRequest` →
`LobbyService`.

### 6.8 Ready for cross-server later (not built now)

Keep the client talking only to attributes and the four requests above. A later `CrossServerQueue`
(lobby place) can implement the same requests with MemoryStoreQueue tickets (group = one ticket,
idempotent id = leader userId + `QueueSince`), a coordinator that reserves a match server and writes
the assignment, and `TeleportAsync` with `ReservedServerAccessCode` (section 2.6). The UI then needs
no change except a "MATCH FOUND" step between Searching and Deploying.

## 7. Tuning (`src/shared/Lobby/LobbyConfig.luau`)

```lua
LobbyConfig.RequireQueue = true          -- false = old behaviour (everyone is pulled into the match)
LobbyConfig.StartCountdown = 20          -- s from enough players to legend select (debug: MatchConfig.Debug.LobbyCountdown)
LobbyConfig.LockSeconds = 5              -- cancel refused in the last N s of the countdown
LobbyConfig.ToggleLimit = { count = 10, window = 30 } -- Queue/SetReady per player
LobbyConfig.Modes = {
  { id = "Trios", title = "TRIOS", sub = "Sallow Coast · squads of 3", enabled = true, kind = "Match" },
  { id = "ProvingYard", title = "PROVING YARD", sub = "Firing range · practice", enabled = true, kind = "Range",
    requiresWorkspaceAttribute = "DriftlineRangeReady" },
}
LobbyConfig.Lineup = { CentreHeightShare = { 0.72, 0.76 }, ScreenXPanelOpen = 0.47, Fov = 34, Pitch = 3,
  SideBack = 2.6, SideOut = 4.6, SideYaw = 14, MissingRigRetry = 2, MissingRigTimeout = 3 }
LobbyConfig.Idle = { BreathHz = 0.25, BreathDeg = 1.2, ShiftHz = 0.08, ShiftDeg = 2,
  LookEvery = { 6, 10 }, LookYaw = 12, LookPitch = 5, FidgetEvery = { 12, 20 } }
LobbyConfig.Ui = { PanelWidth = 400, PlayWidth = 380, CardHeight = 150, ButtonHeight = 104,
  TabHeight = 64, TabMinWidth = 180, NarrowWidth = 1100, CompactWidth = 760, ChatFeed = 5, ChatFadeSeconds = 12 }
LobbyConfig.Voice = { ShowMic = true, SpeakingPulse = false }
LobbyConfig.Keys = { TabPrev = Q, TabNext = E, Mode = G, Panel = J, Play = {Space, Return}, Cancel = Backspace,
  Gamepad = { TabPrev = ButtonL1, TabNext = ButtonR1, Mode = ButtonY, Panel = DPadRight, Play = ButtonA, Cancel = ButtonB } }
```

`MatchConfig.DebugControls.PlayStartsMatch = true` (new key). `MatchConfig.LobbyCountdown`
stays for `RequireQueue = false`.

## 8. Security and exploit cases

| Case | Rule |
|---|---|
| Spamming Queue/Ready to flicker everyone's UI | `RemoteGuard` limiter `ToggleLimit` per player; existing `REQUEST_COOLDOWN` |
| Member queues the whole squad | Only leader/solo `Queue(true)`; members only `SetReady` |
| Queue during a match you're in | Refused while `SquadId ~= 0` and `MatchAlive` or downed/spectating (they use `LeaveMatch`) |
| Cancel at the last second to dodge | `QueueLockAt` refusal |
| Bad types | `Queue`/`SetReady`: boolean only; `SetMode`: short string, must be in `LobbyConfig.Modes` and enabled; `Requeue`: no argument, only in `Ending` and only for players who were in the match |
| Teleport abuse via ProvingYard | Server picks the destination (FR-A spawn); only from lobby state; refused with no range |
| Fake ready from client attributes | Attributes are server-written only; client never sets `LobbyReady`/`Queued` |
| Persistent characters leaking to strangers | `AddPersistentPlayer` only for current lobby squadmates; removed on squad change |

Add every request to the remotes table in `docs/NETWORK_SECURITY.md`, and Lune security tests in
`tests/specs/Security.spec.luau` for type rejection.

## 9. Components proposed to the design system

| Component | Built here as | Hand to UI system |
|---|---|---|
| `TabBar` | `client/Lobby/TabBar.luau` | yes, the in-game menu can use it later |
| `ReadyBadge` | inside `NamePlates` | yes (squad cards may reuse) |
| `NamePlate` | `NamePlates` | lobby-only for now |
| `ModeCard`, `BigButton` | `PlayPanel` | yes |

Builders keep these self-contained (one constructor, one `set(state)` method), so the HUD thread can
lift them into `Ui/` without rewriting.

## 10. Acceptance criteria (judged on Studio screenshots)

Capture with the window at 1920×1080 (or Studio's device emulator), High graphics tier, using the
PhotoCams "Lobby" set (LB-E) or simply after the flythrough.

**Scene (LB-B)**
- A1. Solo: your character stands centre, head top at 17-24 % of the screen height, feet at
  90-96 %; two empty pedestals with "+ INVITE" plates left and right.
- A2. 3-player test (Studio Test > Clients and Servers, 3 players, two invited into a squad): each
  client shows itself centre and the two mates left/right, smaller (side heads at 25-33 %), each in
  their own avatar + chosen legend's armour (or plain avatar if the hero isn't imported).
- A3. Characters are clearly brighter than the background: in `tools/art/screenshot_metrics.py`
  terms, a crop of the centre character's torso has L* p50 at least 15 higher than a crop of the
  upper-left background; rim light visible as a bright edge on shoulders.
- A4. Over 20 s of video/screens, the three are never in sync, breathing visible, at least one
  look-around; reduced motion: no motion at all.
- A5. Pressing READY on a member's client plays the ready gesture on every client within 0.5 s.

**UI (LB-C, LB-D)**
- A6. Tab bar sits fully below Roblox's top bar buttons on desktop; nothing overlaps Roblox's
  buttons at 1920×1080, 1280×720, 2560×1080, 1024×768 and the phone-landscape emulator.
- A7. Play panel bottom-left, mode card + big button + fill chip readable; big button label always
  fits (no clipping) in every state of 6.1.
- A8. Name plates sit over the right heads at all five resolutions, never cover a face, and update
  when a mate readies (badge tick within 0.5 s).
- A9. Side panel opens/closes with J and the arrow tab; when closed the lineup recentres smoothly.
- A10. Chat line sends a message that appears for other clients in the feed; Roblox's own chat
  window is hidden in the lobby and back afterwards.
- A11. Every button works with mouse, gamepad (Studio's gamepad emulation or a real pad) and touch
  (emulator). Nothing requires an animation to finish to be clickable.

**Flow (LB-A, LB-E)**
- A12. Studio solo, debug: PLAY → "MATCHMAKING 0:0x" → short match starts within `StartDelay` +
  2 s; you're in the ship; F6/F7 still work.
- A13. 3 clients, debug off, `MinPlayersToStart = 2`: client 1 queues alone (Searching, "1 in
  queue · need 2"), client 2 queues → Starting countdown on both; client 3 never pressed PLAY and
  stays in the lobby during the match, can walk the lobby course, dies → respawns.
- A14. Party: member not ready → leader's PLAY refused with "Squad not ready"; member READY →
  leader's PLAY queues all; member CANCEL dequeues all.
- A15. End screen shows QUEUE AGAIN and LOBBY; QUEUE AGAIN lands in the lobby already Searching.
- A16. Proving Yard (only if FR-A merged): mode select shows it; ENTER puts you at the range entry.

## 11. Tests

**Lune (CI)** in `tests/specs/Lobby.spec.luau`:
- `LobbyQueue`: solo queue/cancel; party ready rule (refuse, accept); member unready dequeues group;
  member leaving game dequeues; squad change dequeues; count ≥ min → Starting; drop below min →
  Searching; cancel refused after lock; requeue rules (solo, party all/partial); mode change
  dequeues; ProvingYard queue returns an "enterRange" action, never a match; debug PlayStartsMatch
  sets debugStart; `RequireQueue=false` puts every player in the match list.
- `LobbyLayout.solve`: for 1920×1080, 1280×720, 2560×1080, 1024×768, 844×390 (phone landscape) with
  a top bar inset of 58: tab bar `y ≥ inset bottom`, no rect overlaps another, nothing outside the
  safe area, panel collapse changes the lineup screenX, compact/narrow breakpoints switch.
- `LineupMath.order`: 1, 2, 3 members, you always centre, stable left/right by slot.
- Security: new requests reject wrong types.
- `ModuleLoad` spec picks up the new modules automatically (check).

**Studio checklist** (goes into `docs/LOBBY.md`, Dutch summary in the PR): the steps of A1-A16,
written for someone new to Studio (where to click, which attribute to set).

## 12. Tasks (PR-sized)

1. **LB-A** server queue (6.1-6.3, 6.7, 7, 8). Pure `LobbyQueue` + `LobbyService` + MatchService
   changes + MatchShared additions + debug path + respawn fix + tests + docs/NETWORK_SECURITY.md.
   No UI except: until LB-C lands, make the **existing** MainMenu PLAY button send `Queue(true)` so
   main stays playable (one-line hook, remove in LB-C).
2. **LB-B** scene (6.4). HangarLayout points, light rig + pedestals in `Hangar.luau`, persistence
   of squadmate characters in `LobbyService` (create the file if LB-A hasn't merged; merge carefully),
   `LobbyLineup`, `Stage.show("Lobby")`, HeroPreview/HeroPoses idle/gesture/lock-in, `LineupMath` +
   tests. Testable alone: show the shot from the existing MainMenu home (replace its hero shot with
   "Lobby" when the menu is on Home).
3. **LB-C** UI shell (6.5 tab bar, play panel, mode select, name plates; LEGENDS/ARSENAL pages
   moved under tabs), `LobbyLayout` + tests, `LobbyStyle` if needed.
4. **LB-D** side panel, invite toasts, last-match card, chat line; J opens the panel (old
   `LobbySquadPanel` UI retired, its server side unchanged).
5. **LB-E** flow (6.6): FrontendMain, MatchEnd buttons, deploy fade, Proving Yard hand-off, music
   and sounds, PhotoCams "Lobby" set (cams: `lineup` = the Lobby shot, `wide` = from (0, 6, 24)
   to LobbyFocus), docs (LOBBY.md, FRONTEND.md, SQUADS.md, specs README row 10, backlog,
   architecture, changelog).

Each PR: CI green (stylua twice on new files, selene, rojo build, lune tests, luau-lsp), then merge
into main (standing wish). Report deviations in the PR and in `docs/LOBBY.md` → "Deviations".

## 13. Build prompts (paste one per builder thread, Sonnet)

> **Shared preamble for every LB task.** You are building part of Driftline's main lobby in
> `gamebrentnl-sys/Driftline` (Roblox, Rojo, Luau). Read `docs/specs/main-lobby.md` fully, then
> `docs/specs/README.md` (shared rules), `docs/FRONTEND.md`, `docs/SQUADS.md`, and the files your
> task lists in section 5. Follow the spec; when reality differs (a name, an API), choose the
> smallest change that keeps the spec's behaviour and write it under "Deviations" in
> `docs/LOBBY.md` and the PR. Original content only (no reference-game names, art or sounds). Use
> `UiTheme` tokens if `src/shared/Ui/UiTheme.luau` exists on main, otherwise `LobbyStyle` with the
> same token names. Pure logic in `src/shared/Lobby/*` with Lune tests. CI must be green
> (`stylua src tests` twice on new files, `selene src`, `rojo build`, `lune run tests/run`,
> luau-lsp). Open a PR, then merge it into main once green (the person's standing wish). Reply to
> the person in Dutch with what to test in Studio (step by step, Windows, new to git).

**LB-A · Lobby queue and ready (server)**
> Preamble, then: build spec 11 task LB-A (sections 6.1, 6.2, 6.3, 6.7, 7, 8, 11). Create
> `src/shared/Lobby/LobbyConfig.luau`, pure `src/shared/Lobby/LobbyQueue.luau`, and
> `src/server/Lobby/LobbyService.luau`. Change `MatchService` so `_runLobby` counts queued players
> and `_runMatch` takes only queued players (keep `LobbyConfig.RequireQueue = false` as the old
> path); add requests `SetReady`, `Queue`, `SetMode`, `Requeue` to `MatchShared.Requests` and route
> them through `_onRequest` with RemoteGuard checks and the toggle limiter; add the player/folder
> attributes of 6.7; add `MatchConfig.DebugControls.PlayStartsMatch` so PLAY in Studio debug starts
> the short match like F6 (F6 queues the presser's group first). Fix lobby respawns while a match
> runs (6.3). Temporary hook: the existing MainMenu PLAY button sends `Queue(true)` and shows the
> queue state in its status line. Tests: `tests/specs/Lobby.spec.luau` (queue rules) and security
> type rejection. Docs: new `docs/LOBBY.md` (server part + Studio steps A12-A14), NETWORK_SECURITY
> remotes table, SQUADS.md note.

**LB-B · Lobby scene and squad lineup**
> Preamble, then: build spec 11 task LB-B (section 6.4, acceptance A1-A5). Add
> `HangarLayout.Points.LobbySlots` and `LobbyFocus`, the lineup light rig and empty-slot pedestals
> inside the Persistent hangar model (`Hangar.luau`; keep shadowed lights in the hangar ≤ 12), the
> server part that makes squadmates' characters `PersistentPerPlayer` for each other (in
> `src/server/Lobby/LobbyService.luau`; if LB-A already created it, add a section; if not, create it
> with just this part), `src/shared/Lobby/LineupMath.luau` (+ tests), `src/client/Frontend/
> LobbyLineup.luau`, `Stage.show("Lobby", { members, readyByUserId })` with the framing in 6.4, and
> the idle layer / ReadyGesture / LockIn in `HeroPoses` + `HeroPreview` (respect reduced motion).
> Do not edit `HeroArmor`; call `apply`. Until LB-C exists, make MainMenu's Home page use the Lobby
> shot so it can be seen in Studio. Include a Studio screenshot checklist (A1-A5) in docs/LOBBY.md.

**LB-C · Lobby UI shell (tab bar, play panel, name plates)**
> Preamble, then: build spec 11 task LB-C (sections 6.1, 6.5 tab bar / play panel / mode select /
> name plates, 9, acceptance A6-A8, A11). Create `src/client/Lobby/{Lobby,TabBar,PlayPanel,
> ModeSelect,NamePlates}.luau` and pure `src/shared/Lobby/LobbyLayout.luau` (+ tests for the five
> resolutions). The tab bar sits below Roblox's top bar using `SafeArea`/`GuiService.TopbarInset`.
> Move MainMenu's Legends and Arsenal pages under the LEGENDS and ARSENAL tabs (restyle, don't
> rewrite their logic) and remove the old Home nav and the LB-A temporary hook. The big button's
> states come only from the attributes in 6.7. SETTINGS opens `Menu.get():open("Settings")`.

**LB-D · Squad panel, invites, chat, last match**
> Preamble, then: build spec 11 task LB-D (section 6.5 side panel / chat line, acceptance A9-A10).
> Create `src/client/Lobby/{SquadPanel,ChatLine,LastMatchCard}.luau`. Reuse the server requests of
> the squads build (Invite, AcceptInvite, DeclineInvite, Kick, LeaveSquad, SetFill); retire the UI
> of `client/Match/LobbySquadPanel.luau` (J now toggles the lobby side panel; keep the file only if
> something else uses it). Invite friends via `SocialService:CanSendGameInviteAsync` +
> `PromptGameInvite`. Chat via TextChatService `RBXGeneral:SendAsync`, hide/restore Roblox's chat
> window and input bar while the lobby is open.

**LB-E · Flow, transitions, sound, docs**
> Preamble, then: build spec 11 task LB-E (section 6.6, acceptance A12-A16). Make
> `FrontendMain.client.luau` open the Lobby after loading and after the end screen; add the deploy
> fade; give `MatchEnd` QUEUE AGAIN (`Requeue`) and LOBBY buttons (remove Continue); hand off to the
> Proving Yard when that mode is chosen (only if FR-A is on main; otherwise keep the mode hidden and
> note it); music `Lobby` and the UI sounds in 6.6; PhotoCams set "Lobby"; update docs/FRONTEND.md,
> docs/LOBBY.md (full Studio checklist A1-A16), docs/specs/README.md (row 11 status), MASTER_BACKLOG,
> ARCHITECTURE, CHANGELOG.

## 14. Open decisions (defaults chosen; the person can override)

- **Queue opt-in** (`RequireQueue = true`): only players who press PLAY go into the match. This is
  how the reference game works and the person asked for that lobby; set false to get today's
  everyone-goes behaviour back.
- **Cross-server matchmaking** later, after the game is published (needs a lobby place, reserved
  servers, MemoryStore; can't be tested in Studio).
- **D1 standard body** (characters spec): if accepted, lineup rigs all share proportions and hero
  armour fits; the lobby works either way.

## Sources

[twin]: https://twinfinite.net/guides/apex-legends-party-not-ready-how-fix/
[svg]: https://www.svg.com/351454/apex-legends-no-fill-matchmaking-explained/
[gamepur]: https://gamepur.com/news/apex-legends-season-13-saviors-adds-a-unique-lobby-animation-for-bangalore-and-newcastle
[pcg]: https://www.pcgamer.com/apex-legends-dev-boldly-declares-that-queue-times-are-too-short-but-lets-hear-them-out
[ea-mm]: https://www.ea.com/games/apex-legends/news/overclocked-matchmaking-update
[ea-requeue]: https://forums.ea.com/discussions/apex-legends-feedback-en/the-new-requeuereturn-to-lobby-ui-is-annoyinghas-useless-confirmation-screen/8776534
[ea-flow]: https://forums.ea.com/discussions/apex-legends-feedback-en/user-interface-ui-needs-better-flow-also-more-clarity/8502700
[rbx-insets]: https://create.roblox.com/docs/reference/engine/enums/ScreenInsets
[rbx-gui]: https://create.roblox.com/docs/reference/engine/classes/GuiService
[rbx-model]: https://create.roblox.com/docs/reference/engine/classes/Model
[rbx-players]: https://create.roblox.com/docs/reference/engine/classes/Players
[rbx-player]: https://create.roblox.com/docs/reference/engine/classes/Player
[rbx-social]: https://create.roblox.com/docs/reference/engine/classes/SocialService
[rbx-adi]: https://create.roblox.com/docs/reference/engine/classes/AudioDeviceInput
[df-rms]: https://devforum.roblox.com/t/audioanalyzerrmslevelpeaklevel-is-always-0-when-listening-to-audiodeviceinput/3024582
[rbx-tcs]: https://create.roblox.com/docs/reference/engine/classes/TextChatService
[sc-mm]: https://crux.supercraft.host/blog/roblox-matchmaking-with-memorystore-and-reserved-servers/
[df-mq]: https://devforum.roblox.com/t/matchmaking-how-to-use-memorystorequeue/1515961

- Party ready flow: [Twinfinite][twin] · Fill / no fill: [SVG][svg] · Lobby animations:
  [Gamepur][gamepur] · Queue times: [PC Gamer][pcg], [EA matchmaking update][ea-mm] · After-match
  flow: [EA forums requeue][ea-requeue], [EA forums UI flow][ea-flow]
- Roblox: [ScreenInsets][rbx-insets], [GuiService][rbx-gui], [Model persistence][rbx-model],
  [Players][rbx-players], [Player.PartyId][rbx-player], [SocialService][rbx-social],
  [AudioDeviceInput][rbx-adi], [AudioAnalyzer report][df-rms], [TextChatService][rbx-tcs],
  [cross-server matchmaking][sc-mm], [MemoryStoreQueue][df-mq]
- Layout measurements (2.1): taken from the person's reference screenshot (not committed).
