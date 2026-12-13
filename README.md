# Driftline

An original hero battle royale for Roblox: fast, momentum-based movement, squads and
legends with abilities. All names, characters, maps and art are our own.

This repository holds all of the game's code. You edit code here (or Claude does in
pull requests), and **Rojo** syncs it live into Roblox Studio, where you play-test.

## What's in it right now

A first-person **movement prototype** and a **greybox test course**:

| Mechanic | How to do it |
| --- | --- |
| Sprint | Hold **Left Shift** (gamepad: click left stick) while moving forward |
| Slide | Press **Left Ctrl** or **C** (gamepad: **B**) while sprinting. Hold it to keep sliding |
| Downhill slide | Slide down a slope: you speed up instead of slowing down |
| Slide-jump | Jump during a slide: you keep the slide's speed in the air |
| Air strafing | Hold A or D in the air to bend your path a little |
| Mantle / wall climb | Jump at a wall and hold **W**: you climb (up to ~21 studs) and vault onto the ledge |
| Coyote jump | You can still jump for 0.2 s after running off an edge |
| Jump fatigue | Chaining jumps quickly makes each one a bit lower; touching a wall resets it |
| Wall bounce | In the air, press jump right as you touch a wall (don't hold W into it) |
| Lurch | Change direction (e.g. tap A or D) right after jumping for one sharp turn |
| Mantle jump | Press jump at the end of a mantle to hop up and over |
| Superglide | At the end of a mantle press jump, then crouch almost immediately: you launch forward |
| Slide cancel / slide-hop | Release crouch or jump out of a slide to keep its speed; land holding crouch to slide again |
| Fall stun | Drops over ~27 studs slow you briefly; slide onto a downhill slope to avoid it |
| Camera feel | FOV widens with speed, camera tilts during slides, head bob, landing dip |

A small readout in the top-left shows your state and speed (studs/s and m/s).

The course is built by code when you press Play, so you don't need to save anything in
Studio. You spawn facing five lanes:

- **Runway** (straight ahead): 10-stud stripes for sprint and slide distance.
- **Hills** (right): 10° to 40° slopes for downhill slides, plus a 50° hill that is too steep
  to walk up (like Apex, anything steeper than about 45° can't be stood on).
- **Walls** (left): 3 to 24 studs high. The 24 stud wall is over the climb cap on purpose.
- **Gaps** (far left): 10 to 35 stud gaps for slide-jumps.
- **Tower** (far right): climb the steps, then slide down a long 15° slope.
- **Bounce alley** (furthest left): two tall walls 12 studs apart for wall bounces.

## Tuning the feel

Every number lives in [`src/shared/MovementConfig.luau`](src/shared/MovementConfig.luau):
speeds, slide friction, slope strength, air control, climb height, FOV, tilt, head bob.
Change a value, save, stop and press Play again. The comments explain each one.

Units: 1 stud ≈ 0.28 m. Sprint is 20 studs/s ≈ 5.7 m/s, matching the reference speeds
in the research doc.

## Gunplay

Turn around after spawning: behind you is a **firing range** with dummies at 10, 25, 50,
75 and 100 m, each wearing a different shield (none, white, blue, purple, red), and one
dummy at 30 m that strafes left and right at sprint speed. Dummies refill 3 s after the
last hit and stand back up 2 s after being eliminated.

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Fire (hold for automatic) | Left mouse | R2 |
| Aim down sights (hold) | Right mouse | L2 |
| Reload | R | X |
| Switch weapon | 1, 2, 3 or mouse wheel | Y |
| Fire mode (auto / single) | B | |

Three original placeholder weapons:

| Weapon | Role | Feel |
| --- | --- | --- |
| **Kestrel AR** (1) | Assault rifle, 780 RPM, 25 rounds | Kicks up and right, drifts left, then a slow weave |
| **Wisp SMG** (2) | SMG, 1000 RPM, 22 rounds | Hard pull up-left, then a tight zig-zag; headshot bonus fades past ~38 m |
| **Breaker SG** (3) | Pump shotgun, 8 pellets | Fixed pellet pattern that tightens while you aim |

What makes it play like Apex:

- **Real bullets.** Every shot is a projectile with travel time and drop, fired from the
  screen center. Lead moving targets at range.
- **Learnable recoil.** Each gun follows a fixed pattern that moves your aim. The view does
  not snap back, so you pull down against it (the shotgun's pump kick settles by itself).
- **Spread.** Hipfire spread depends on standing, walking, crouching/sliding or being in
  the air, and blooms a little per shot. Aiming down sights is almost perfectly accurate.
  The crosshair ticks show your real spread.
- **Aiming.** ADS zooms the view (1.15x to 1.25x), slows you (rifle 50%, SMG 82.5%,
  shotgun 90%) and scales mouse sensitivity by the zoom so aim feels the same.
- **Sprint rules.** Firing or aiming stops sprinting; firing out of a sprint has a short
  raise delay.
- **Reloads.** Reloading with rounds left (tactical) is faster than an empty reload.
  Switching weapons cancels a reload. Pulling the trigger on an empty mag reloads.
- **Shields and health.** 100 health plus a shield (50 / 75 / 100 / 125). Damage hits the
  shield first; the hit that breaks it carries over into health. Heads deal more, legs less.
- **Hit feedback.** Hitmarkers (yellow for heads, shield-colored on a shield break, red on
  an elimination) and Apex-style damage numbers colored by the shield you hit, stacking per
  target. Your own shield (in 25-point cells) and health sit bottom-left, ammo bottom-right,
  and a red marker points to whoever shoots you.

Every gunplay number lives in [`src/shared/Gunplay/GunplayConfig.luau`](src/shared/Gunplay/GunplayConfig.luau):
damage, fire rate, recoil patterns, spread, ADS zoom and speed, reload times, bullet speed and
drop, shields, hit feedback, lag compensation and the range layout.

**How hits are checked.** Your own client decides what your bullets hit, so what you see is
what you hit. The server then checks every hit: the shot was really fired (ammo, fire rate,
weapon), the bullet's path really passes the hit point, no wall is in the way, and the target
was really there at the moment you saw it (lag compensation: the server keeps one second of
position history and rewinds it by your ping, half the target's ping and Roblox's
interpolation delay, at most 0.45 s). Refused hits are printed in Studio's Output window.

## One-time setup

You need four things: Roblox Studio, VS Code, Rokit (installs our command-line tools) and
the Rojo plugin for Studio.

1. **Install Roblox Studio** from <https://create.roblox.com>.
2. **Install VS Code** from <https://code.visualstudio.com>.
3. **Install Git** (<https://git-scm.com>) and clone this repo:
   ```sh
   git clone https://github.com/gamebrentnl-sys/Driftline.git
   cd Driftline
   ```
   GitHub Desktop works too, if you prefer buttons over a terminal.
4. **Install Rokit**, the tool manager:
   - **Windows:** download the latest `rokit-...-windows-x86_64.zip` from
     <https://github.com/rojo-rbx/rokit/releases>, unzip it, run `rokit.exe self-install`
     in a terminal, then open a new terminal.
   - **macOS / Linux:**
     ```sh
     curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
     ```
5. **Install the project's tools** (Rojo, Wally, Selene, StyLua at the versions pinned in
   `rokit.toml`). Run this inside the `Driftline` folder and answer "yes" to trust them:
   ```sh
   rokit install
   ```
6. **Install the Rojo plugin into Studio:**
   ```sh
   rojo plugin install
   ```
   (Or search "Rojo" by `Rojo` in the Studio Toolbox / Creator Store.) Restart Studio.
7. **Open the folder in VS Code.** It will suggest the recommended extensions
   (Luau LSP, Rojo, Selene, StyLua). Click **Install all**. They give you autocomplete,
   error highlighting and format-on-save.

## Every time you test

1. In a terminal inside the `Driftline` folder, start Rojo:
   ```sh
   rojo serve
   ```
   (In VS Code you can also use the Rojo extension's "Start server" button.)
2. In Studio, open a new **Baseplate** place (or your saved Driftline place).
3. Open the **Rojo** plugin tab and click **Connect**. The code appears in
   `ReplicatedStorage`, `ServerScriptService` and `StarterPlayerScripts`.
4. Press **Play** (F5). Rojo keeps syncing while connected, so saving a file in VS Code
   updates Studio immediately; stop and press Play again to feel the change.

If you save the place in Studio, save it as a local `.rbxl` file outside this repo, or
let it live in the cloud. The code in this repo is the source of truth.

> **Server Authority must be off for now.** In Studio, select **Workspace** and make sure
> `AuthorityMode` is not set to `Server`. The prototype uses the default
> client-owned character physics (see "Networking plan" below).

## Getting new changes from Claude

Claude works on a branch and opens a pull request (PR) on GitHub. To try it before
merging:

```sh
git fetch
git checkout <branch-name-from-the-PR>
```

Rojo picks up the switch automatically. When you're happy, merge the PR on GitHub, then
`git checkout main` and `git pull`.

## Project layout

```
default.project.json   Rojo: maps folders below into the Studio game tree
rokit.toml             Tool versions (Rojo, Wally, Selene, StyLua)
wally.toml             Community packages (none yet), installed into Packages/
selene.toml            Linter settings
stylua.toml            Formatter settings
src/
  shared/   → ReplicatedStorage.Shared       code both sides use
    MovementConfig.luau     all movement tuning numbers
    MovementMath.luau       pure math: air strafing, slope gravity, acceleration
    MovementModifiers.luau  gunplay -> movement hooks (ADS speed, sprint block)
    Gunplay/
      GunplayConfig.luau    all gunplay tuning numbers and the three weapons
      Ballistics.luau       pure math: bullet paths, spread, recoil, damage, shields
      GunplayNet.luau       remote events and collision groups
      Spring.luau           spring used for gun kick
  server/   → ServerScriptService.Server
    Main.server.luau        sets gravity, builds the course and range, starts gunplay
    Greybox.luau            the test course
    Gunplay/
      GunplayServer.luau    ammo, fire rate, hit validation, damage
      LagCompensation.luau  position history and rewind
      Hitboxes.luau         head / body / leg hitboxes, collision groups
      Combat.luau           health and shields (use this for all damage)
      FiringRange.luau      the range and dummies
  client/   → StarterPlayerScripts.Client
    Main.client.luau        starts movement and gunplay
    Movement/
      MovementController.luau   states: Ground, Slide, Air, Mantle
      MovementInput.luau        keys and gamepad buttons
      Mantle.luau               wall climb + ledge vault raycasts
      CameraEffects.luau        FOV, tilt, head bob, landing dip
      DebugHud.luau             speed/state readout
    Gunplay/
      GunplayController.luau    input, fire, ADS, recoil, spread, reload
      Viewmodel.luau            first-person gun: ADS, sway, bob, kick, reload motion
      WeaponModels.luau         placeholder guns and arms built from blocks
      Projectiles.luau          bullet simulation, tracers, impacts
      GunplayHud.luau           crosshair, hitmarkers, damage numbers, ammo, shields
```

File names map to Roblox script types: `*.server.luau` is a Script, `*.client.luau` is a
LocalScript, and plain `*.luau` is a ModuleScript.

## Code checks

Every pull request runs [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

- **StyLua** checks formatting. Fix locally with `stylua src`.
- **Selene** lints for mistakes. Run locally with `selene src`.
- **Rojo build** makes sure the project builds into a place file.

## How the controller works

The default Roblox Humanoid stays in charge of collisions, stairs, slopes and
animations. Every frame the controller works out the horizontal velocity it wants
(acceleration, slide friction, slope gravity, air strafing) and hands it to the Humanoid
as a direction and a speed. Jumping keeps whatever horizontal velocity you had, which is
what makes slide-jumps carry momentum. Mantling takes over the root velocity directly
while it climbs and vaults.

## Networking plan

Roblox's Server Authority (server is the source of truth, with client prediction and
rollback) is now fully released. It's the right base for a competitive shooter, but it
changes how movement code must be written: logic runs in `RunService:BindToSimulation`,
input comes from `InputAction`s, and synced state lives in Attributes. This prototype
runs on the client first so the feel can be tuned quickly. The math in
`MovementMath.luau` is already free of side effects, so the next step is porting the
controller's state machine into a simulation step once the feel is right.

## Not built yet

Crouch hitbox (only the camera lowers for now), custom animations, ziplines and
skydiving. These come with the map and character work.

Gunplay still needs: real gun models, hand-animated reloads and gun sounds (the
placeholders are blocks and a stock ping), attachments and optics, ammo pickups,
knockdowns, and more weapons.

Left out on purpose: tap-strafing (Respawn has tried to remove or weaken it for being
unfair to controller players; the lurch covers what is left of it), Apex's
frame-rate bugs (FPS-dependent slide-hops), and the exact 350 hu/s /
0.24 s "dead slide" rule, which mostly punishes players for timing.
