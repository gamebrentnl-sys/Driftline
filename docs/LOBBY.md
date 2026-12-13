# Main lobby (spec: docs/specs/main-lobby.md)

Status per task: **LB-A server queue: built. LB-B lobby scene and squad lineup: built. LB-C UI shell: built. LB-D squad panel, chat, last match: built. LB-E flow, transitions, sound: built.**

## LB-A: queue and ready (server)

Only players who press PLAY go into the next match (`LobbyConfig.RequireQueue = true`; set it to
`false` to get the old "everyone goes" behaviour back).

| File | What it does |
|---|---|
| `src/shared/Lobby/LobbyConfig.luau` | every lobby number (countdown 20 s, lock 5 s, toggle limit, modes, UI and key tables for later tasks) |
| `src/shared/Lobby/LobbyQueue.luau` | pure queue/ready rules (Lune-tested): groups, ready, queue/cancel, mode, requeue, tick |
| `src/server/Lobby/LobbyService.luau` | applies the rules: requests, player + folder attributes, notices, lobby respawns, start list |
| `src/server/Match/MatchService.luau` | `_runQueueLobby` waits for the queue countdown, `_runMatch` takes only the queued players |
| `src/shared/Match/MatchShared.luau` | new attributes (`LobbyReady`, `Queued`, `QueueSince`, `LobbyMode`, `Requeue`), `QueueAttributes`, requests `SetReady`, `Queue`, `SetMode`, `Requeue` |

Clients read `ReplicatedStorage.DriftlineMatch` attributes `QueueState` (Idle, Searching, Starting,
InProgress), `QueueCount`, `QueueNeeded`, `QueueStartsAt`, `QueueLockAt`, and send the four requests
only. Squad invites/accept/leave/kick also work while a match runs, between players who are both
outside it. After a match only the players who were in it respawn; players who stayed in the lobby
keep their character, and when they die during a match they respawn by hand after
`Players.RespawnTime` (`CharacterAutoLoads` is off while a match runs).

Temporary UI (until LB-C): the PLAY button of the old main menu sends `Queue(true)` (again = cancel)
and the status line shows the queue (MATCHMAKING m:ss, MATCH STARTING, QUEUED FOR NEXT MATCH). The menu stays
open; press **M** to walk around the lobby course.

### Studio test (A12 to A14, for someone new to Studio)

**A12, solo, debug (the default in Studio):** press Play (F5). Wait for the menu. Click **PLAY**.
The status line shows MATCH STARTING 0:02 and the match starts about 2 seconds later (you are in
the ship). F6 and F7 still work: F6 (without pressing PLAY) queues you and starts the short match;
F7 aborts and brings you back to the lobby.

**A13, three clients, debug off:** in Studio, Test > Clients and Servers, 3 players. Set Workspace
attribute `DriftlineDebugMatch = false` first, and in `MatchConfig.MinPlayersToStart` a value of 2
is the default. Client 1 clicks PLAY: "MATCHMAKING" with 1 in queue, need 2. Client 2 clicks PLAY:
both show MATCH STARTING 0:20. Client 3 never presses PLAY: it stays in the lobby during the
match, and when it dies in the lobby course it respawns by itself.

**A14, party:** in the squad panel (J) invite client 2 to client 1's squad. Client 1 sends PLAY: no
queue ("Squad not ready" message). Client 2 sends READY (needs the lobby UI of LB-C; until then use
the command bar on the server: `game.ReplicatedStorage.DriftlineMatch.MatchRemote` can't be fired
by the server, so test party ready with the Lune tests, which cover it fully).

Lune tests: `tests/specs/Lobby.spec.luau` (`lune run tests/run Driftline.rbxl Lobby`).

## LB-B: lobby scene and squad lineup

| File | What it does |
|---|---|
| `src/shared/Frontend/HangarLayout.luau` | `Points.LobbySlots` (Centre/Left/Right), `LobbyFocus`, `LobbyYaw`, `LobbyRigName` |
| `src/server/Frontend/Hangar.luau` | `LobbyRig` model inside the Persistent hangar: LobbyKey (the only shadowed light), LobbyFill, LobbyRim_C/L/R (all disabled until the client turns them on) and two empty-slot pedestals |
| `src/shared/Lobby/LineupMath.luau` | pure: who stands where (you centre, leader left), framing numbers (rig 72-76 % of the screen) |
| `src/shared/Lobby/LobbyIdle.luau` | pure: breathing, weight shift, look-around every 6-10 s, fidget every 12-20 s, per-rig seed |
| `src/client/Frontend/LobbyLineup.luau` | the three rigs (HeroPreview + HeroArmor), rebuilt only when member, legend or character changes; grey silhouette after 3 s without a character; ready gesture and lock-in |
| `src/client/Frontend/Stage.luau` | new shot `Stage.show("Lobby", { panelOpen })`; `Stage.heroPreview()` returns your lineup rig |
| `src/client/Frontend/HeroPreview.luau`, `HeroPoses.luau` | source model, `setLobbyIdle`, `playGesture("ReadyOn"/"ReadyOff")`, `setLock`, fidgets per legend |
| `src/client/Frontend/MenuScene.luau` | `setLobbyLook`: lobby lights on, the old single-hero lights off, pedestals shown |
| `src/server/Lobby/LobbyService.luau` | squadmates' characters are `PersistentPerPlayer` and `AddPersistentPlayer`'d for each other (removed when the squad changes) |
| `src/client/Frontend/MainMenu.luau` | the Home page now shows the Lobby shot (until LB-C replaces the page) |

### Studio checklist (A1 to A5)

Use a 1920x1080 window and High graphics. Press Play (F5), wait for the menu.

- **A1 solo:** your character stands in the middle, head top about a fifth from the top of the screen, feet near the bottom. Two empty pedestals with a cyan edge left and right. (The "+ INVITE" plates arrive with LB-C.)
- **A2 three players:** Test > Clients and Servers, 3 players. In two clients open the squad panel (J) and invite/accept so all three are in one squad. Every client shows itself in the middle and the two mates left and right, a bit smaller and further back, in their legend's armour (or the plain avatar if the hero model is not imported).
- **A3 brightness:** the characters are clearly lighter than the background, with a bright edge on the shoulders from the back lights.
- **A4 motion:** watch 20 seconds. Breathing is visible, the three are never in sync, and every few seconds someone looks around. With Settings > Reduced motion nothing moves.
- **A5 ready gesture:** the ready button arrives in LB-C. Until then you can test it from the Studio command bar on a client: `game.Players.LocalPlayer:SetAttribute("LobbyReady", true)` only affects your own copy, so the real test is LB-C.

Lune tests: `LineupMath`, `LobbyIdle`, `HangarLayout.LobbySlots` in `tests/specs/Lobby.spec.luau`.

## LB-C: UI shell (tab bar, play panel, mode select, name plates)

| File | What it does |
|---|---|
| `src/shared/Lobby/LobbyLayout.luau` | pure: every rect (tab bar, tabs, SQUAD/SETTINGS, play stack, side panel, chat) for a viewport; breakpoints full/narrow/compact; tab bar always below the Roblox top bar |
| `src/shared/Lobby/LobbyView.luau` | pure: what the big button and mode card show for each queue state (spec table 6.1) |
| `src/client/Lobby/LobbyStyle.luau` | design tokens with UiTheme's names, mapped on Brand (swap for UiTheme when it lands) |
| `src/client/Lobby/TabBar.luau`, `PlayPanel.luau`, `ModeSelect.luau`, `NamePlates.luau` | the components, each with one constructor and `set`/`layout` |
| `src/client/Lobby/Lobby.luau` | the shell: layout, state polling, requests, keys (Q/E, 1/2/3, V, Space/Enter), Back |
| `src/client/Frontend/MainMenu.luau` | the old Home nav, status line, nameplate and Back button are gone; LEGENDS and ARSENAL are the tabs; `Menu:open("Settings")` from the gear |

Keys: Q/E or LB/RB switch tabs, 1/2/3 jump, V or Y opens the mode select (not G: ping owns G) (only when there is more than
one usable mode), Space/Enter or A presses the big button, Backspace or B cancels a queue / closes the
mode select / leaves a tab.

### Studio checklist (A6 to A8, A11)

- **A6:** the tab bar (logo, PLAY LEGENDS ARSENAL, SQUAD, gear) sits fully below Roblox's top buttons. Resize the Studio window (or use the device emulator) to 1280x720, 1024x768 and a phone in landscape: nothing may overlap.
- **A7:** bottom left: mode card (TRIOS), the big PLAY button and the "Fill teammates" chip. Click PLAY: the button turns to CANCEL, the card shows MATCHMAKING 0:xx (debug: MATCH STARTING 0:02 and the match starts). With a squad: the leader's PLAY shows "Waiting for squad 0/2 ready" until the members press READY.
- **A8:** a name plate hangs over each head: ready badge (hollow, green with a tick when ready, cyan when queued), the name, the lead marks for the squad leader, the legend under it, and "Change legend" (you) or "View profile" (others). Empty slots show "+ INVITE".
- **A11:** everything works with the mouse, with a gamepad (Studio's emulation) and by touch (device emulator). The mode select appears when more than one mode exists (Proving Yard only appears once the range sets `DriftlineRangeReady`).

## LB-D: squad panel, invites, chat, last match

| File | What it does |
|---|---|
| `src/client/Lobby/SquadPanel.luau` | right panel (400 px, collapses to an arrow tab; J or D-pad right toggles): status line, YOUR SQUAD rows (headshot, name, legend, ready badge, leader star, Kick), Leave squad, INVITE FRIENDS (`SocialService:CanSendGameInviteAsync` / `PromptGameInvite`), PLAYERS HERE with Invite buttons, LAST MATCH card |
| `src/client/Lobby/ChatLine.luau` | "Say something..." line plus a feed of the last 5 messages that fade after 12 s, via `TextChatService`; Roblox's chat window and input bar are switched off while the lobby is open and restored on close |
| `src/client/Lobby/Lobby.luau` | panel state, chat key, remembers the last match result (placement, kills, damage, survived) |
| `src/client/Match/LobbySquadPanel.luau` | old panel UI retired; it only keeps the invite toast (Accept / Decline) |

Opening or collapsing the panel slides the lineup (`Stage.setLobbyPanelOpen`, screen position 0.47 / 0.5).

### Studio checklist (A9, A10)

- **A9:** press J (or click the arrow tab): the panel collapses to a small arrow and the squad moves to the middle of the screen; again to open.
- **A10:** press Enter (or /), type a line, press Enter: it shows in the feed for you and the other clients. Roblox's own chat window is gone while the lobby is up and back after you close the menu (M).
- Invites: with 2 clients, press INVITE next to the other player; the other client gets the toast with Accept / Decline; after accepting both show up in YOUR SQUAD.

## LB-E: flow, transitions, sound

- **Entry:** after loading the flythrough ends in the lobby (`FrontendMain` opens the menu, whose PLAY page is the lobby). Music `MainMenu` plays for the first flythrough, `Lobby` after that.
- **Starting:** the squad squares up (lock-in pose); a MatchStart cue when the countdown begins and a Countdown tick for each of the last five seconds.
- **Deploying:** when the legend select starts, `DeployFade` covers the screen ("DEPLOYING · SALLOW COAST", 0.35 s in, 1.4 s hold, 0.5 s out).
- **End screen:** `MatchEnd` has QUEUE AGAIN (Space / A: sends `Requeue`, you are queued for the next match as soon as the lobby opens) and LOBBY (Backspace / B); Continue is gone.
- **Proving Yard:** the mode appears in the mode select once the range is built (`DriftlineRangeReady`); ENTER fades, the server moves you with `RangeSpawn.sendToRange`, the menu closes. M brings the lobby back.
- **Sounds:** only existing UiSounds names are used (Hover, Select, Tab, Confirm, Back, Notify, MatchStart, Countdown). The new names wanted from the audio thread (`QueueStart`, `QueueCancel`, `ReadyOn`, `ReadyOff`, `Deploy`) are mapped onto Confirm, Back and MatchStart.
- **PhotoCams:** set "Lobby" (`lineup`, `wide`) from the hangar's `LobbyOrigin` attribute.

### Full Studio checklist (A1 to A16)

Window 1920x1080, High graphics, Test > Clients and Servers for the multi-player steps.

1. **A1-A5 scene:** see the LB-B list above (solo: you in the middle; with 3 players each client shows itself in the middle and the others left/right; characters brighter than the background; slow idle motion that is never in sync; ready gesture when a member presses READY).
2. **A6-A8, A11 UI:** see the LB-C list above.
3. **A9, A10 panel and chat:** see the LB-D list above.
4. **A12 solo:** F5, click PLAY. MATCH STARTING 0:02, the screen fades to "DEPLOYING", you are in the ship. F6 and F7 still work.
5. **A13 three clients, debug off:** set Workspace attribute `DriftlineDebugMatch` to false. Clients 1 and 2 press PLAY (1 alone shows MATCHMAKING, 1 in queue, need 2). Client 3 never presses PLAY: it stays in the lobby, can walk around and respawns after dying.
6. **A14 party:** client 1 invites client 2 and they join one squad. Client 1's PLAY shows "Waiting for squad 0/1 ready" and the server answers "Squad not ready". Client 2 presses READY (badge turns green, gesture plays on every client); now PLAY queues both. Client 2 pressing CANCEL dequeues both.
7. **A15 after a match:** the end screen shows QUEUE AGAIN and LOBBY. QUEUE AGAIN: the lobby opens and the button already says CANCEL with MATCHMAKING.
8. **A16 Proving Yard:** V (or click the mode card): pick PROVING YARD; the big button says ENTER; pressing it fades and puts you at the range entry. M returns to the lobby.

## Deviations

- Squad requests (Invite, Accept, Decline, Kick, LeaveSquad) are allowed while a match runs when both
  players are outside the match (spec 6.5: the lobby stays usable).
- A member's `SetReady(true)` while the group is queued is a no-op; `SetReady(false)` while queued
  cancels the group (rule 3).
- Proving Yard (LB-A): `ProvingYard` stays unusable until Workspace attribute `DriftlineRangeReady`
  is true (the range build sets it). LB-E moves players with `RangeSpawn.sendToRange`.
- Party "ready" for Roblox parties (`Player.PartyId`) is not used: only in-game lobby squads form a
  queue group; party members queue as solo players and are joined by `SquadBuilder` at match start.
- LB-B: the spec says the lower `SquadSlot`/join order decides left and right. Lobby squads have no
  slot yet, so the squad leader stands left, then lower user id (same on every client).
- LB-B: empty-slot pedestals are round discs (no hex), no volumetric beam yet, and the "+ INVITE"
  plate is part of LB-C's name plates.
- LB-B: the window wall / background dim (`lobby` look, exposure -0.4) is not done: the lighting
  zones own exposure. Instead the single-hero lights are switched off and the lobby rig is used, which
  keeps the characters brighter than the hall. Revisit with the screenshot metric if A3 fails.
- LB-B: the camera pitch of 3 degrees looks slightly down from the focus (the shot solver measures
  pitch above the focus); the focus is lifted so the feet land at 93 % of the screen height.
- LB-C: the tab slant is only a slanted separator line (no clipped slanted plate edge); the ScreenGui
  already starts below Roblox's top bar (`CoreUISafeInsets`), the layout still accepts a top-bar inset.
- LB-C: the SQUAD button and "+ INVITE" toggle the existing J squad panel until LB-D replaces it.
- LB-C: the mode select only opens when more than one mode is usable, so with the range missing the
  mode card has no click action.
- LB-C: the hero bio plate of the old Home page was dropped (LEGENDS has the bio).
- LB-C: new UI sounds (`Tab`, `Select`, `Confirm`, `Back`, `Hover`) go through `UiKit.sound`, which is
  silent for names the audio thread does not have.
- LB-D: Enter focuses the chat (and `/`), so the big button's keyboard shortcut is Space only (the
  spec listed Space and Enter for both).
- LB-D: the invite toast is still the old one (`LobbySquadPanel`), not repositioned above the play panel.
- LB-D: the LAST MATCH card is remembered on the client (this session only).
- LB-E: the music duck (-6 dB) while the countdown runs is not done (the music API has no duck call yet).
- LB-E: the end screen shows QUEUE AGAIN only for players who were in the match; others only get LOBBY.

## Fixes after the first Studio test

- Mode select key is V (G belongs to ping). "/" is also read straight from UserInputService.
- Chat shows the Roblox name colour (RichText on, message body escaped).
- The lighting/graphics status label only shows with F3 debug labels, photo mode or the [ ] test keys.
- Name plates never rise above the tab bar; the lineup frames the centre rig at 66-70 % of the height with the feet at 88 %, so the feet stay in view at 1485x781 with the panel open.
- Arsenal: detail panel is as tall as the screen allows, the close-up buttons sit between the list and the panel, the weapon is framed at 47 % of the width. The cyan arc at the bottom is not found yet.
- Ship: the Jumpmaster panel sits at the bottom edge, below the DROP ZONE band.
- A queued player the match did not take (no character in time) is dequeued, so no second match starts by itself after LOBBY.

## Second polish pass

- V closes the mode select again. Arsenal: weapon framed smaller (left of the stats card), close-up buttons lower, heading uppercased in code (the display font drew a lowercase t), and the weapon preview has its own key, rim and fill lights (`WeaponPreview:_buildLights`).
- Cyan arcs on the Arsenal screen are hangar scenery (neon rings in the inspection room), not UI; left as is.
- Chat name colour is Roblox's own PrefixText colour; not changed.
