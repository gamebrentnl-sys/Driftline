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
