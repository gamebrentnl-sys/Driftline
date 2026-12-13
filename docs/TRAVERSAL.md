# Traversal: ziplines and storm-watch balloons

Spec: `docs/specs/map/p0b-traversal.md` (package P0-B of `docs/specs/full-map.md`).

## Files

| File | What it does |
|---|---|
| `src/shared/Traversal/TraversalConfig.luau` | Every number (Apex values converted at 1 hu/s = 0.077 studs/s), names, requests, audio cues |
| `src/shared/Traversal/Cable.luau` | Pure cable geometry: point, tangent, closest point, sag parabola, Beam curve, build checks |
| `src/shared/Traversal/Cue` | BindableEvent for audio: `Cue:Fire(name, position)` and attribute `DriftlineAudioCue` |
| `src/server/Traversal/Ziplines.luau` | Registry (`ReplicatedStorage.DriftlineCables`), long lines, towers, anchor pairs, visuals |
| `src/server/Traversal/Balloons.luau` | The six MHA storm-watch balloons |
| `src/server/Traversal/Redeploy.luau` | Balloon skydive (same hand-off as the drop ship, without a ship) |
| `src/server/Traversal/TraversalService.luau` | Remote `TraversalRequest`, attach/balloon checks, riding checks, launch |
| `src/server/Traversal/TestRig.luau` | Studio test tower + line in the map slice (`DriftlineTestOnly`) |
| `src/client/Traversal/ZiplineRider.luau` | Grab prompt, riding (LinearVelocity + AlignOrientation), exits |
| `src/client/Traversal/TraversalMain.client.luau` | Starts the rider, bobs the balloon envelopes |

Hooks into other systems:
- `MovementController` stands aside while `ZiplineRider.isRiding()` (state `"Zipline"`), then takes the exit velocity through `ZiplineRider.consumeExit()` into its air state (same pending-velocity path as launches and mantle exits). Landing and mantling call `ZiplineRider.onGroundedOrMantle()` (attach counter).
- `Arena.build` calls `TraversalService.buildAll()` last (terrain map only).
- `MatchService` routes the skydive `Landed` request to `Redeploy.finish` for balloon skydives.

## Controls

| Key | Action |
|---|---|
| E (gamepad X) | Grab a cable in reach (prompt "Zipline" / "Storm balloon"); while riding: let go |
| Space (A) | Jump off: 31 studs/s along the cable + a normal jump (opens the lurch window) |
| C / Ctrl (B) | Drop off: keep forward speed (max 34), no jump |
| end of cable | Pop off at full speed; at the top of a vertical cable a short climb-over (0.35 s, 3.5 up, 5.5 toward the roof) puts you on the roof |

Grabbing is by proximity (6 studs from head height); aiming along a cable only breaks ties
between nearby cables. Holding crouch through a ride (or crouching off with toggle crouch)
slides when you land. You can shoot and aim while riding. Three grabs per airtime; landing, a mantle or 3 s off a line resets it.

## For location builders: adding a zipline

Put two `Attachment`s named `ZiplineAnchor` in your structure with the same string attribute
`ZiplinePair = "<Location>.<Name>"` (unique). Optional number attribute `ZiplineSag` (studs, at
most 3% of the length). A cable steeper than 45° is vertical: you always ride it up, and the
upper anchor's LookVector is the direction you are pushed onto the roof. Put the cable end
3-4 studs in front of any pole, so riders hanging 3.2 studs under the cable don't hit it.
Anchors are found after the arena is built; a pair missing one anchor logs a warning.

## Server rules

- Range is measured from the reach point, root + 2.5 studs (head height), on client (6) and server (8).
- Attach: reach point within 8 studs of the cable point at the client's `t` (+0.15 s of the server-measured
  speed for lag), not downed / skydiving / in a pod / suspended, at most 3 grabs per airtime.
- Riding: checked every 0.25 s; two checks in a row more than 10 studs from the cable detach you
  and log `zipline off cable` (movement monitor reason, Observe mode).
- Balloon: within 8 studs of the ring, 2 s cooldown; while rising the server expects ≥ 30 studs/s on
  average and ≤ 10 studs drift; at the top (or after 9.5 s) the server starts the skydive.
  Squadmates (match squad or lobby squad) who grab the same balloon within 3 s follow the first.
- Speeds (46 / 37 / 46 up) stay under the movement monitor caps (80 / 60); a test checks it.

## Landing after a ride

Landing after a zipline or balloon exit keeps momentum: for `MovementConfig.RideLandingCarryTime`
(1 s) letting go of the keys brakes at `RideLandingDeceleration` (28 studs/s²) instead of the
hard stop (130), unless you steer against it. A fall stun after a ride keeps at least
`RideLandingStunSpeedKeep` (50 %) of the speed. Holding crouch still lands in a slide.

The balloon skydive is the match `SkydiveClient`: `Redeploy` gives the client network ownership,
stamps `DriftlineSkydiveStartedAt` (a new skydive even if the client never saw the last one end)
and sets `DriftlineSkydiving` + the movement hand-off. In Studio the Output shows `[Skydive] ...`
lines, and the rider warns when the skydive did not take over 0.4 s after the launch.

Skydive steering falls back to WASD / left stick when the PlayerModule controls are missing.

Test teleports call `MovementMonitor.grace(player, 3)` so the monitor does not flag them.

## Studio test

1. Play. Step on the teal **TO MAP SLICE** pad behind the spawn. West of Relay Post stands a
   steel test tower: press E at the pole on its east side and ride up; you are pushed onto the roof.
2. On the roof, E at the west pole: ride the 160-stud line down. Try Space, C and E on the way.
3. Long lines: command bar `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1040, 140, 7740))`
   (Relay Ridge, Z1 start). Z1 takes about 18 s.
4. Balloon U6 (near Glasshouse): `...:PivotTo(CFrame.new(250, 20, 9300))`, E at the yellow ring.
5. Without a keyboard (Studio MCP or command bar). The command bar has its own module cache,
   so use the Workspace attribute (add `#2`, `#3`... to repeat a command):
   ```lua
   workspace:SetAttribute("DriftlineTraversalTest", "list")        -- every cable id
   workspace:SetAttribute("DriftlineTraversalTest", "tower")       -- test tower foot: ride up, onto the roof
   workspace:SetAttribute("DriftlineTraversalTest", "line")        -- roof line start
   workspace:SetAttribute("DriftlineTraversalTest", "Z1")          -- any cable id: its high end
   workspace:SetAttribute("DriftlineTraversalTest", "balloon U6")  -- balloon ring: rise, then skydive
   workspace:SetAttribute("DriftlineTraversalTest", "grab")        -- nearest cable where you stand
   workspace:SetAttribute("DriftlineTraversalTest", "jump")        -- or crouch / detach while riding
   ```
   The client prints `[Traversal] ...` lines (grab refused and why, server refusals, E with nothing in reach and the nearest cable's distance).
6. Output should list `[Traversal] N ziplines, 6 balloons (...)`; warnings are explained in the PR.
