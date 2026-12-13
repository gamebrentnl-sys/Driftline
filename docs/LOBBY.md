# Main lobby (spec: docs/specs/main-lobby.md)

Status per task: **LB-A server queue: built (this file, server part)**. LB-B scene, LB-C UI shell,
LB-D side panel/chat, LB-E flow/sound: not built yet (see the spec).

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

## Deviations

- Squad requests (Invite, Accept, Decline, Kick, LeaveSquad) are allowed while a match runs when both
  players are outside the match (spec 6.5: the lobby stays usable).
- A member's `SetReady(true)` while the group is queued is a no-op; `SetReady(false)` while queued
  cancels the group (rule 3).
- Proving Yard: the range build (FR-A) is not on main. `ProvingYard` stays unusable until Workspace
  attribute `DriftlineRangeReady` is true. Moving the squad uses a Workspace CFrame attribute
  `DriftlineRangeSpawn` (assumed name, FR-A should set it or change `RANGE_SPAWN_ATTRIBUTE` in
  `LobbyService.luau`).
- Party "ready" for Roblox parties (`Player.PartyId`) is not used: only in-game lobby squads form a
  queue group; party members queue as solo players and are joined by `SquadBuilder` at match start.
