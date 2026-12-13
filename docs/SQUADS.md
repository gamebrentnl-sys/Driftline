# Squads, legend select, dropship (spec: docs/specs/squads-dropship.md)

Status: **PR A (formation + legend select)** is built. PR B (ship/skydive polish, squad HUD)
and PR C (spectating, lobby panel UI, Stage polish) follow.

## What exists after PR A
- **Squad forming** at match start (`MatchService:_runMatch`): lobby squad > Roblox party
  (`Player.PartyId`) > numeric `PartyId` attribute (Studio test hook) > solo, then
  `SquadBuilder.build` fills squads (pairs and solos first, noFill groups stay short).
- **Fill**: player attribute `DL_FillSquad` (default true), request `SetFill(bool)`. A group is
  noFill only when every member turned fill off.
- **Lobby squads** (server only, no UI yet): requests `Invite(userId)`, `AcceptInvite(userId)`,
  `DeclineInvite(userId)`, `LeaveSquad`, `Kick(userId)`, only in `Waiting`. Invites expire after
  30 s, at most 5 open per inviter. State is on player attributes `LobbySquadId`,
  `LobbySquadLeader`. The panel UI (key J) comes in PR C.
- **Legend select** (new state `LegendSelect`, between lobby countdown and the ship): every squad
  picks in a random turn order, 8 s per turn (2 s in debug), one of each legend per squad, then a
  3 s reveal. The last picker becomes jumpmaster. Timeout locks your current legend if free, else
  the first free one. `MatchConfig.LegendSelect.Enabled = false` skips all of it.
- Player attributes: `PickOrder` (= `SquadSlot`), `PickTurnEndsAt` (server time, 0 = not your
  turn), `PickLocked`. Folder attribute `LegendReveal` during the reveal.
- Minimal overlay `src/client/Match/LegendSelectClient.luau` (top bar + legend cards; click or
  Enter / gamepad A on the hovered card).

## Pure modules (Lune tests in `tests/specs/Squads.spec.luau`)
`SquadBuilder`, `LegendPick`, `LobbyRoster` in `src/shared/Match/`.

## How to test in Studio
Test tab > Clients and Servers > 3 players. Debug match starts with 1 player; to see squads of
real players set `Workspace` attribute `DriftlineDebugMatch` = false and
`MatchConfig.MinPlayersToStart` = 2 (or keep debug and use the numeric `PartyId` attribute: set
the same number on two players in the command bar to put them in one squad).
Invites without UI, in the server command bar:
`game.ReplicatedStorage.DriftlineMatch.MatchRemote` is client-to-server only; from a client's
command bar: `game.ReplicatedStorage.DriftlineMatch.MatchRemote:FireServer("Invite", <userId>)`
and `...:FireServer("AcceptInvite", <inviterUserId>)` on the other client.

## Deviations from the spec
- Extra pure file `src/shared/Match/LobbyRoster.luau` (the invite rules), so they are testable.
  `src/server/Match/LobbySquads.luau` is the thin server wrapper.
- `Roster:addPlayers` is kept (tests) but now goes through `SquadBuilder`; the match uses `addSquads`.

## PR B (ship, skydive, squad HUD)
- **Ship**: jumpmaster comes from the `Jumpmaster` attribute (last picker), seated first. `X` / gamepad X
  while aboard breaks formation (you stay when the jumpmaster jumps, `Space` launches you alone).
  Hand-off (`H`) has a 1 s squad cooldown and goes to the next linked slot (`ShipRules.nextJumpmaster`).
  The new jumpmaster gets the "You are the jumpmaster" banner (`DropShip.onJumpmasterChanged`).
- **Link sanity**: a follower more than 60 m from its leader for 2 s is unlinked by the server
  (`ShipRules.shouldUnlink`, banner "Lost formation - flying solo").
- **Drop panel** (`Match/DropPanel`): role, squadmate states, "Doors open in N" and "Auto-drop in N" (last 10 s).
- **Dive trails** (`Match/DiveTrails`): own squad in slot colours, others warm white; Low tier or reduced
  effects: own squad only, half lifetime.
- **Squad cards** (`Hud/SquadCards`) bottom-left above the vitals: name, legend, shield + health, distance,
  ult-ready pip, state (jumpmaster / in ship / skydiving / down / eliminated / left).
- **Nameplates** (`Hud/Nameplates`): chevron + name over living squadmates through walls; Roblox's own overhead
  names are switched off for every character (client side).

Deviations in PR B: legend icons on the cards are replaced by the legend name (no Legend icons exist yet);
default names are hidden on the client instead of the server; no "Nobody to hand off to" message yet; the
per-mate ping mute lives in PR C with the Menu tab. Config `Trails`/`Nameplates` added to `MatchConfig`.

## PR C (spectating, lobby panel, Stage)
- **Spectating** (`server/Match/Spectate`, client `client/Downed/Spectate`, reusing the downed build's module):
  when you are out and a squadmate is still in the fight (or you await a respawn) the server sets player attributes
  `Spectating` / `SpectateTarget` (always a living squadmate), points `Player.ReplicationFocus` at their root so the
  area streams in, and clears both when it ends. Requests: `SpectateNext(1 | -1)` (arrow keys / bumpers),
  `LeaveMatch` (hold Backspace / gamepad B for 1.5 s): back to the lobby; if a banner could still bring you
  back, leaving gives that up. Top bar "SPECTATING · name" in the mate's slot colour.
- **Lobby panel** (`Match/LobbySquadPanel`): key `J` / D-pad right in the lobby. Squad rows (leader star, Kick),
  Leave squad, Fill on/off, Invite buttons for other players, invite toast with Accept / Decline.
- **Legend select Stage**: hovered legend on the 3D stage, squad lineup (pose "Braced") during the 3 s reveal.

Deviations in PR C: the leave key is Backspace / B because Esc belongs to the Roblox menu; the spectate camera is
Roblox's default follow camera on the mate (not the spec's custom over-shoulder camera with replicated aim); the
per-mate ping mute tab is not built because the ping system is not on main yet; the dead player stays without a
character (the downed build keeps CharacterAutoLoads off), so no lobby anchoring is needed while spectating.

## Lobby queue note (LB-A)

Since the lobby queue (docs/LOBBY.md) only queued players go into a match, and lobby squad requests
also work while a match runs between players who are both outside it. A lobby squad keeps its
members after a match so QUEUE AGAIN can requeue the group.
