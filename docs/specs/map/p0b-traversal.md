# P0-B Traversal: ziplines and updraft balloons

Parent spec: `docs/specs/full-map.md` (§5.4, §5.5, §12, §13). Package size: L.
Builder: Sonnet by default. This package changes the movement controller, which the person
cares about most; the coordinator should **ask the person whether to run it on Opus**.
Depends on: P0-A (MapLayout holds the zipline and balloon lists).

## 1. Goal and feel

Ziplines and balloons are the map's fast lanes. They must feel like the Apex versions:
- You look at a cable within reach, press **E** (interact) and you snap on in half a second,
  then slide along fast and steady; momentum along the cable is kept.
- You can **jump off** any time (small forward-up hop), **crouch off** (drop straight down
  with forward speed), or ride to the end and pop off with full speed.
- Vertical cables carry you up a building; at the top you are pushed onto the roof.
- You can aim and shoot while riding (hip-fire and ADS). Abilities: allowed unless an
  ability says otherwise.
- Balloons: grab the hanging cable at the bottom, get pulled up ~110 m in ~8.5 s, and at
  the top you are launched into a skydive (the same skydive as the drop ship), so you can
  glide ~330 m to a new spot. Your squad can follow your skydive like a jumpmaster.

## 2. Numbers (Apex reference, converted with 1 hu/s = 0.077 studs/s)

| Value | Apex | Driftline | Source |
|---|---|---|---|
| Regular zipline speed | 600 hu/s | **46 studs/s** | apexmovement.tech (zipline basics, velocities) |
| Vertical zipline speed (steeper than 45°) | 480 hu/s | **37 studs/s** | same |
| Redeploy balloon rise | 600 hu/s | **46 studs/s** | same |
| Mount time | 0.5 s | 0.5 s (snap to cable eased over this time) | same (`mountZiplineTime`) |
| Acceleration toward max | 400 hu/s² | 31 studs/s² | same (`ziplineAcceleration`) |
| Faster than the cable on attach | drop to cable max instantly | same | same |
| Jump-off speed | 400 hu/s | 31 studs/s (forward along cable) + jump impulse 4.6-stud jump | same |
| Manual detach exit speed | ≤ 445 hu/s | ≤ 34 studs/s | same |
| Ride-to-end exit speed | ≤ 600 hu/s | ≤ 46 studs/s, then normal air friction | same |
| Attaches per airtime | 3; reset on landing, mantle, or 3 s off a line | same | same |
| Exit direction | cables < 45°: you leave along the cable; ≥ 45°: any direction | same | same |
| Attach range | must look at the cable | **6 studs** from the cable, aim within 35° of it (mid-air: within 90° horizontally) | adapted |

The server's movement monitor allows 80 studs/s horizontal and 60 up
(`SecurityConfig.Movement`), so 46 fits without changes. Verify `SelfTest` still passes.

## 3. Scope

In scope:
1. `src/shared/Traversal/TraversalConfig.luau` (the table above + balloon values).
2. `src/shared/Traversal/Cable.luau`: pure geometry (closest point on a segment or a sagged
   cable, param t, tangent, length). Cables are straight segments with optional sag: model
   sag as a parabola in Y only (sag ≤ 3% of length).
3. `src/server/Traversal/Ziplines.luau`: builds every zipline from `MapLayout.Ziplines` plus
   any `ZiplineAnchor` pairs placed by location builders (§5); builds the visuals and
   registers cables in `ReplicatedStorage.DriftlineCables` (folder of `Configuration`
   objects with attributes `A`, `B` (Vector3), `Sag`, `Vertical` (bool), `Id`).
4. `src/server/Traversal/Balloons.luau`: builds the six balloons from `MapLayout.Balloons`.
5. `src/server/Traversal/TraversalService.luau`: the remote, validation, balloon launch.
6. `src/client/Traversal/ZiplineRider.luau`: attach detection, riding, exits, prompt.
7. `src/client/Traversal/TraversalMain.client.luau`: wiring.
8. Movement controller hook: `MovementController` checks a client flag (see §6) and
   skips its own step while riding, like `MovementHandoff.isSuspended`. The attach counter
   reset (landing/mantle) lives in the controller.
9. Redeploy skydive: a server API that starts a skydive for one player at a position
   (`MatchService:startRedeploy(player, cframe)` or in `DropShip`, builder decides after
   reading the code), reusing `SkydiveClient` on the client.
10. Tests in `tests/specs/Traversal.spec.luau`.

Out of scope: Apex-style "zip tech" tricks beyond the exits above, ability-made ziplines,
gondolas, gravity cannons, moving trains.

## 4. Visuals, audio and VFX hooks

- **Cable:** a `Beam` between two Attachments (width 0.25, dark steel, CurveSize for sag)
  plus, every 120 studs, nothing else. Cable ends: a pylon/arm part from the location kit
  or a simple steel pole (2 × 2, colliding) with a yellow-black collar at grab height.
  A small teal light (PointLight, no shadow, range 8) at each end.
- **Grab cue:** when a cable is within reach and in view, show the existing HUD prompt
  style ("E  Zipline") via `src/client/Hud/Prompts.luau` (HUD owner: add a `showPrompt(id,
  text)` call if needed; keep it to one line).
- **Riding:** first-person: a hand-on-handle pose is out of scope; use the existing
  viewmodel with weapons allowed. Third-person: play an idle-hang pose if the characters
  thread has one (`CharacterPresentation` hook name `Zipline`), else nothing.
- **Audio hooks:** set attributes for the audio system: `DriftlineAudioCue` = "ZipAttach",
  "ZipLoop", "ZipDetach", "BalloonGrab", "BalloonLaunch" on a client event
  `Traversal.Cue` (BindableEvent in `ReplicatedStorage.Shared.Traversal`), which the audio
  thread can listen to. Do not add sounds yourself.
- **Balloon:** orange envelope (Ball part, 28 studs, SmoothPlastic, colour 232/92/40,
  `MHA STORM WATCH` lettering on a teal band), teal gondola box under it, a hanging cable
  (Beam) to a ground ring (6-stud ring of steel with yellow paint). Envelope bobs slowly
  (client tween, ±2 studs, 6 s). Envelope top at base + 400; the rider's launch point is
  base + 390. Persistent silhouette (envelope + gondola only).

## 5. Data and location hooks

`MapLayout.Ziplines` (long lines, full-map §5.4) and `MapLayout.Balloons` (§5.5).
Location builders place short ziplines with **anchor pairs**: two Attachments named
`ZiplineAnchor` inside their structure model with the same attribute `ZiplinePair = "<id>"`
(unique per location, e.g. `CinderYard.Chimney`). `Ziplines.luau` finds pairs after the
locations are built (Arena calls `Traversal.buildAll()` after locations). A pair with one
anchor missing logs a warning and is skipped.

Rules checked when building (warn, don't error): length 10-1,000 studs; sag ≤ 3%;
clearance ≥ 10 studs above terrain (`MapHeight`) along long lines (sample every 10 studs);
a cable steeper than 45° counts as vertical.

## 6. Client riding (how it works)

- Each frame (only while not suspended, not downed, not skydiving): find the nearest cable
  within 6 studs of the character's root (spatial grid of cable segments, 64-stud cells,
  built once). Show the prompt if aim is within 35° of the cable direction (either way) or
  you are mid-air.
- On **E**: send `TraversalRequest:FireServer("Attach", cableId, t)`; start riding at once
  (client prediction); if the server rejects, detach at the current position.
- Riding: the controller is told to stand aside (`ZiplineRider.isRiding()` checked at the
  start of `MovementController:_step`, like the suspension check). The rider drives the root
  with a `LinearVelocity` (as `SkydiveClient` does) plus an `AlignOrientation` keeping the
  character upright facing along the cable. Position: snap from attach point to the cable
  over 0.5 s (ease out). Speed: start at your velocity projected on the cable direction
  (capped at cable max), accelerate at 31 studs/s² to max. Direction: the way you were
  facing (along the cable), or up for vertical cables.
- Hang offset: root 3.2 studs below the cable.
- Exits: **Space** = jump off (31 studs/s along the cable + normal jump); **C/Ctrl** =
  crouch off (keep cable-direction speed ≤ 34, no jump); **E** again = detach with ≤ 34;
  end of cable = exit with current speed, and for vertical cables a push of 8 studs/s
  forward onto the roof (the anchor's LookVector). After any exit the controller gets its
  velocity via the existing pending-velocity path (`_applyPending`) so air control and
  slide carry over.
- Attach limit: 3 per airtime; reset on landing, mantle, or 3 s off a line.
- Damage while riding is normal. Being downed (character attribute `DriftlineDowned`)
  detaches immediately.

## 7. Server (TraversalService)

- One remote `TraversalRequest` (RemoteEvent) registered through `RemoteGuard` (rate limit
  10/s, types checked).
- **Attach:** valid if the cable exists, the player's root is within 8 studs of the cable
  point at `t` (server's view), the player is not downed/skydiving/suspended, and the
  attach counter allows it. On success: character attributes `DriftlineTraversal =
  "Zipline"` and `DriftlineCable = id` (other systems can read them). On reject: fire back
  "Detach".
- **While riding:** every 0.25 s check the root is within 10 studs of the cable; otherwise
  clear the attributes and tell the client to detach (log via the movement monitor as
  "zipline off cable", weight 1, Observe mode unchanged).
- **Detach:** clear the attributes.
- **Balloon:** "Balloon" request with the balloon id: valid within 8 studs of the ground
  ring. Server sets `DriftlineTraversal = "Balloon"`; the client rides the cable up at 46
  studs/s (vertical); the server checks progress each 0.25 s (height increases ≥ 30
  studs/s on average, within 10 studs horizontally of the cable). At the top (or after
  9.5 s) the **server** starts the redeploy skydive at the launch point (MovementHandoff
  "Skydive", existing skydive flow; squadmates who grabbed the same balloon within the
  last 3 s follow the first as jumpmaster). Cooldown 2 s per player.
- `MovementMonitor`: treat `DriftlineTraversal ~= nil` like normal movement (the speeds fit);
  if a false positive appears in Studio, add a documented exemption, not a higher global cap.

## 8. Config (`TraversalConfig`)

`Zipline = { Speed = 46, VerticalSpeed = 37, Accel = 31, MountTime = 0.5, JumpOffSpeed = 31,
ExitSpeedManual = 34, AttachRange = 6, ServerAttachRange = 8, ServerOffCableRange = 10,
AimCone = 35, AttachesPerAirtime = 3, AirtimeReset = 3, HangOffset = 3.2, VerticalAngle = 45,
RoofPush = 8 }`, `Balloon = { RiseSpeed = 46, TopHeight = 390, Cooldown = 2,
FollowWindow = 3, Timeout = 9.5 }`.

## 9. Acceptance criteria

1. CI green; `Traversal.spec.luau` covers `Cable` geometry (closest point, t clamping,
   sag ≤ 3%, vertical detection) and config sanity (speeds under the monitor caps).
2. Studio: all six long ziplines and six balloons exist; Output lists `[Traversal] N
   ziplines, 6 balloons` with no warnings (or each warning explained in the PR).
3. Riding Z1 (Relay Ridge → Gale Row) takes 830/46 ≈ 18 s ± 2 s; you can shoot while
   riding; Space, C and E exits behave as §6.
4. A vertical anchor pair placed in the Coil Station or the map slice test area (add one
   test pair there, tagged `DriftlineTestOnly`) carries you to a roof and pushes you on.
5. Balloon: grab → top in ~8.5 s → skydive starts → you can glide to a neighbouring
   location; squadmate within 3 s follows.
6. Movement monitor in Observe mode logs nothing while riding normally.
7. Exploits checked: attaching from 20 studs away is rejected; firing the remote for a
   balloon on the other side of the map is rejected.

## 10. Studio test plan

1. Play (debug match off: set Workspace attribute `DriftlineDebugMatch` false), walk to the
   test pair, ride it up. 2. Teleport to Relay Ridge summit (command bar
   `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1040, 130, 7740))`), ride Z1, try
   each exit. 3. Ride balloon U6 (near Glasshouse), glide to Pumpline. 4. With two Studio
   test players (Test → Clients and Servers → 2 players), both grab U6 within 3 s.
   5. F3 overlay: check movement state after each exit.

## 11. Build prompt (paste into a builder thread)

> You are building package **P0-B Traversal (ziplines and updraft balloons)** for Driftline
> (repo gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read `docs/specs/full-map.md`
> §5, §12, §13 and your spec `docs/specs/map/p0b-traversal.md`. Then read
> `src/client/Movement/MovementController.luau`, `src/shared/MovementConfig.luau`,
> `src/shared/Match/MovementHandoff.luau`, `src/client/Match/SkydiveClient.luau`,
> `src/server/Match/DropShip.luau`, `src/server/Match/MatchService.luau`,
> `src/server/Security/*` (RemoteGuard, MovementMonitor, SecurityConfig, SelfTest),
> `src/client/Hud/Prompts.luau`, and `src/shared/Map/MapLayout.luau` (from P0-A).
> Build exactly §3 "In scope". The numbers in §2 and §8 come from Apex measurements; do
> not change them without saying why. Movement feel is the top priority: riding must be
> smooth (no jitter at 60 fps), exits must hand momentum back to the movement controller
> through its existing pending-velocity path, and nothing in normal walking/sliding/
> mantling may change. All server checks in §7 are required. Keep everything original
> (MHA storm-watch balloons, no Apex names or art). Add the Lune tests. If something in
> the spec conflicts with how the controller or skydive actually work, choose the smallest
> change that meets the acceptance criteria and list it under "Deviations from spec" in the
> PR. Open a PR to main with the Studio test plan from §10, then report the PR link and
> deviations.
