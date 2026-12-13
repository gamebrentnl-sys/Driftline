# Match loop: lobby, drop, ring, champion

This is the server-side battle royale loop. One match runs like this:

1. **Lobby.** Everyone waits on the movement course. Once enough players are in, a
   countdown starts (it resets if people leave).
2. **Squads.** Players are put into trios at random. Players who share a `PartyId`
   attribute are kept together (a hook for parties and matchmaking later).
3. **Drop ship.** A ship flies a random straight line across the map. One player per
   squad is the **jumpmaster**. When the jumpmaster launches, linked squadmates go with
   them and fly in formation. A squadmate can launch alone or break off later.
   Anyone still aboard at the end of the line is thrown out.
4. **Skydive.** Look down and hold W to dive (top speed 25 m/s), look level to glide
   far. Speed from a dive carries over when you pull up, so "dip and glide" is
   fastest. Within ~30 m of the ground you take a landing pose and slow down. On
   touch-down the movement controller takes over again.
5. **Ring.** Six rounds. Each round first shows the next circle (preview), then the
   ring moves and shrinks to it. Outside the ring you take damage every 1.5 s, more
   each round.
6. **Placement.** When a squad's last player is out, the squad gets its placement
   (first squad out of 15 places 15th). The last squad standing is **champion**.
7. **End screen**, then everyone goes back to the lobby and the next match can start.

Not built yet: loot, knockdowns and revives, banners and respawn beacons, spectating,
hero select, and real matchmaking across servers (see "Next steps").

## Test a full match alone in Studio

Short-match debug mode is **on automatically in Studio**. It needs only one player,
runs the ring about 7 times faster (a whole match takes about 4 minutes) and adds 5
dummy squads that stand on the map, so you can see placements and win.

1. Open a terminal (PowerShell) in your `Driftline` folder and get this branch:
   ```powershell
   git fetch
   git checkout claude/project-thread-e6yejb
   ```
2. Start Rojo, if it isn't running yet:
   ```powershell
   rojo serve
   ```
3. In Studio, open your Driftline place, click **Connect** in the Rojo plugin tab.
4. Press **Play** (F5). You spawn on the movement course. The top of the screen says
   *Match starts in 0:08*.
5. You get put in the ship. Move the mouse to look around it. After 4 seconds the doors
   open: press **Space** to launch (you are the jumpmaster of your one-person squad).
6. Skydive: look down and hold **W** to dive, look level to glide. The readout at the
   bottom shows your altitude and speed. You land automatically.
7. Watch the minimap (top right): the purple circle is the ring, the white circle is
   the next one. The top of the screen counts down each round.
8. Stay inside the ring. The dummies outside it get eliminated one squad at a time (see
   the feed under the minimap). When the last dummy squad is out, you are the
   **champion**. Or stand outside the ring to see your own placement.
9. After the end screen you are back in the lobby and the next match counts down.

Test with friends: publish the place and play it together, or in Studio use
**Test > Clients and Servers** with 2-3 players to try jumpmaster linking, hand-off
(**H**) and break-off (**X**).

To turn debug mode off in Studio (full-length Apex timings): select **Workspace** in
the Explorer, click **+** next to Attributes, add a **boolean** called
`DriftlineDebugMatch` and leave it unticked. Ticked forces debug mode on.

## Controls

| When | Key | Gamepad | What |
| --- | --- | --- | --- |
| In the ship | Space | A | Launch (jumpmaster takes linked squadmates along; others go alone) |
| In the ship | H | Y | Jumpmaster: hand the role to a squadmate |
| Skydiving | Mouse | Right stick | Look around / aim the dive |
| Skydiving | W | Left stick up | Dive (look down) or glide (look level) |
| Skydiving | S | Left stick down | Brake |
| Skydiving | A / D | Left stick | Strafe |
| Skydiving | X | X | Break off from the jumpmaster |

## Tuning

All numbers are in [`src/shared/Match/MatchConfig.luau`](../src/shared/Match/MatchConfig.luau):
squad size, lobby countdown, map size, ship height and flight time, every skydive speed,
the ring rounds and the debug overrides.

### Ring rounds (Apex reference)

| Round | Preview | Close | Damage per tick | Size after closing (Apex, ~2 km map) |
| --- | --- | --- | --- | --- |
| Hidden | 1:30 | – | – | whole map |
| 1 | 1:15 | 4:20 | 3 | ~1,200 m |
| 2 | 2:00 | 1:05 | 4 | 650 m |
| 3 | 1:30 | 0:45 | 10 | 400 m |
| 4 | 1:30 | 0:50 | 15 | 200 m |
| 5 | 1:15 | 0:50 | 20 | 100 m |
| 6 | 1:00 | 2:00 | 25 | closes to a point |

Damage ticks every 1.5 s and ignores shields. A full ring runs about 20 minutes, which
matches the ~19-20 minute maximum match length Respawn gave after its Season 18 ring
update. Sizes are stored as a share of the map width, so they scale to our 1.2 km map.
Each new circle lies fully inside the previous one and its centre keeps away from the
map edge.

Sources: [Season 18 ring changes](https://esports.gg/guides/apex-legends/apex-ring-changes-explained-more-damage-faster-games),
[The Ring (community wiki)](https://apexlegends.fandom.com/wiki/The_Ring),
[Skydive (community wiki)](https://apexlegends.wiki.gg/wiki/Skydive). Apex doesn't
publish drop ship numbers, so the ship height (420 m) and flight time (75 s) are
estimates to tune by feel.

## How it fits with the other systems

- **Movement.** While you ride the ship or skydive, the character carries the
  attribute `DriftlineMovementSuspended` (see
  [`MovementHandoff.luau`](../src/shared/Match/MovementHandoff.luau)). The movement
  controller should skip its frame while that is true. Until it does, the skydive still
  wins because it drives the character with a `LinearVelocity` constraint.
- **Damage.** Ring damage goes through
  [`DamageInterface.luau`](../src/server/Match/DamageInterface.luau). When the gunplay
  code's `Gunplay.Combat` module exists, it calls
  `Combat.applyDamage(character, amount, { source = "Ring", bypassShield = true })`;
  until then it lowers `Humanoid.Health`.
- **Eliminations.** A player is out when their Humanoid dies or they leave. Knockdowns
  and respawn beacons can later call `MatchService:eliminate(player, cause)` instead.
- **State for any UI.** Everything is in attributes on
  `ReplicatedStorage.DriftlineMatch` (state, timers, ring circles, ship path, squads
  left) and on each Player (`SquadId`, `MatchAlive`, `Jumpmaster`, `Placement`).

## Next steps

- Loot spawning at match start, death boxes, knockdowns, revives, banners and respawn
  beacons (the comeback mechanic).
- Spectate your squad after you are eliminated.
- Hero select before the drop.
- Real matchmaking: a lobby place that queues parties with `MemoryStoreService` and
  sends full squads to a match server with `TeleportService:ReserveServer`.
- A full-screen map with a ping to mark where you want to land.
- Skydive trails so you can see where other squads land.

## Debug keys (Studio only)

In Studio debug mode the match no longer starts by itself. You walk around the lobby, the
training areas and Coil Station, then:

- **F6** starts the short debug match (2 s delay, then legend select).
- **F7** aborts a running match and returns to the lobby (skips the champion screen).

A small amber hint in the bottom-left shows the key that works right now. The server refuses both
requests unless it runs in Studio with debug mode on, so live servers ignore them. Keys and delay:
`MatchConfig.DebugControls`. To get the old automatic start back, set Workspace boolean attribute
`DriftlineDebugAutoStart` = true (or `DebugControls.ManualStart = false`).
