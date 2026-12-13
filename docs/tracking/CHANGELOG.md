# Changelog (main)

## Proving Yard tuning round 4
- Infinite ammo was still flagged shared, so the console clicks never reached the action: now personal (`shared = false`). Yard exposure -0.4 (highlights), bright painted road dashes and edge lines, overview cam above the tower railing, range loot items are plastic instead of neon (harsh white blocks on the racks).

## Proving Yard tuning round 3
- Retest after PR 131: outdoors was still flat and bright (the sky preset dominates, surface colours barely matter), the shed swung to dark walls and glaring lamps. New lighting zone profile `Yard` (exposure -0.55, contrast 0.32, saturation -0.16) in four non-overlapping zones around the shed; shed ambient back up, contrast 0.06, bloom threshold 2.2, dimmer lamp tubes and lamps, lighter floor. Heavy, Energy and Long racks are no longer built (flag `stocked` in `RangeLayout`). Rack and sign text is mostly self-lit and the rack label is warm white. The graphics status label never shows in photo mode.

## Proving Yard: keep your kit
- Walking out of the range and back in no longer wipes the kit: it is saved on leaving and restored on entering. Death, leaving the game or the new RESET KIT button in the K console (`RangeAction ResetKit`) clear it.

## Visual art pass: finishing touches after the PR 110 re-measure
- Corridor gain 0.8 -> 0.7 and a grey (not white) ceiling light channel (`corridor` option `channelColor`); reactor core 2.4 -> 2.1, H1/H2 slightly lower (reactor dark share); control room work light 1.4 -> 1.7 (p95) and a smaller, calmer status screen (loud share). Unmeasured.

## Proving Yard tuning round 2
- After the retest (shed p50 54.8 / 45 % bright, outdoors flat and bright): Shed exposure +0.25, ambient 95, contrast 0.22, lamps about 30 % lower, shed floor and lane slab/wear/apron darker, hazard and amber less saturated, yard_shed cam closer to the racks.

## Proving Yard fixes after the first Studio test
- F6/F7 now ignore `gameProcessed` (legend select and the ship swallowed F7). The "server refused" note can no longer stick (it hid only while a weapon was held). The range stats strip hides during presentation, menus and photo mode. The K console holds the mouse free every frame. Shed much brighter (profile and lamps), range palette slightly less saturated and a darker lane slab, to meet the photo-cam metrics; needs a new screenshot round to confirm.

## Hands and characters H2: Kestrel first-person arms v3 + hand poses
- New `tools/blender/build_kestrel_arms_v3.py` (on `human_base.py`): both forearms and hands of the CC0 base fitted onto the Kestrel AR (right hand on the shared pistol grip, left under the handguard at `Marker_LeftHand`), pruned to the 39-bone rig of spec 6.1, gloves/sleeves/armour/energy layers, one baked 1024 PBR set, markers, report and review renders (`assets/renders/hands/kestrel_v3_*`).
- `assets/models/KestrelArmsV3.fbx` + `KestrelArmsV3_report.txt` (15.9k tris, 4 influences, colour checks per panel and on the hip view, framing proposal for H3).
- Generated `src/shared/Characters/HandPoses.luau` (GripPistol, GripTrigger, Handguard, Narrow, Vertical, Pump, MagGrab, Open, Fist as Bone.Transform quaternions relative to the bind pose) + Lune `HandPoses.spec`.
- `HeroVisuals.Kestrel` Glove/Sleeve fallback tints set to the spec 5.3 values. Studio import (step J in `docs/ASSET_IMPORT.md`) waits for H3. No gameplay change.

## HUD U7: settings and accessibility (spec 12)
- Menu rows for HUD opacity, button hints, vitals numbers, kill feed, damage numbers, prompt style and colour-blind mode (HUD size range 80-125 %). `UiTheme.Colorblind` sets and `applyColorblind`, live `DL_HudOpacity` on plates, numeral size caps at 1.15x, Lune test for complete colour-blind tables.

## Hands and characters C1: Kestrel body v3
- New `tools/blender/build_kestrel_body.py`: Kestrel as one skinned body on the CC0 human base (suit with baked seams and piping, gloves, panels; armour shells cut from the body surface; helmet, Tailwind pack, Slipstream core, left gate emitter rebuilt at human scale), 5 `Body_*` meshes on 16 R15-named joints at the standard-body positions, baked PBR maps.
- Output `assets/models/KestrelBody.fbx` (+ report, textures), renders in `assets/renders/characters/`. Studio step I in `docs/ASSET_IMPORT.md` (rig type Custom). No game code changed; the runtime is C2.
- H0 results filled in (spec 10 section 14): import skinned bodies with rig type Custom, keep the Bones.

## Kill feed events from the server
- `MatchShared.Events.Kill`: structured kill line with killer, weapon id, kind (kill/knock/finish/ring) and headshot,
  built server-side from `Combat.creditFor` (`Shared/Match/KillEvent`, headless tested). Replaces the text lines for
  knockdowns and deaths; `MatchMain` feeds it to `MatchHud:addKill`.

## HUD U6: prompts, use bar, world markers (spec 12)
- Kill feed: killer, weapon icon via `Icon.weapon` (fixes Kestrel/Wisp/Breaker ids) and a Danger diamond for headshots.
- New `Ui/Prompt` used by `Hud/Prompts` and `Loot/LootScanner` (item icon, rarity edge, hold bar, Compact style); `Ui/ProgressBar` now drives the heal bar in `InventoryHud` and the revive bar in `DownedHud`; `Nameplates`, `PingMarkers` and downed markers restyled to tokens and atlas icons.

## Main lobby LB-A..LB-E (spec 11)
- Queue: only players who press PLAY go into the match (`LobbyConfig.RequireQueue`); pure `LobbyQueue`, `LobbyService`, requests `SetReady` / `Queue` / `SetMode` / `Requeue`.
- Scene: squad lineup in the hangar (`LobbyLineup`, `Stage.show("Lobby")`, lobby lights, idle layer, ready gesture). UI: tab bar, play panel, mode select, name plates, squad side panel, chat line, last match card. Flow: deploy fade, QUEUE AGAIN / LOBBY on the end screen, Proving Yard hand-off. Details and deviations: docs/LOBBY.md.

## Visual art pass: bake live-tuned values, fix zone-to-zone blend
- Fix: moving directly from one interior zone to another (corridor -> hall) kept the previous zone's lighting because the blend stopped at alpha == target; the new profile is now applied immediately.
- Baked from the Studio live tuning (shots measured on target): room gains corridor 0.8, hall 0.9, control room 0.7, energy 1.0; Corridor zone exposure -2.0, contrast 1.0, saturation -0.3, ambient (28,28,30); ReactorHall exposure 0.8, env diffuse 0.6, saturation -0.4, ambient (62,62,66); ControlRoom exposure 0.6. The Corridor zone values are extreme, a cleaner follow-up is weaker corridor lights with a near-neutral zone.

## Firing range FR-F: photo cams, sky metric, Studio checklist
- PhotoCams set `ProvingYard` (yard_firing_line, yard_shed, yard_gate, yard_overview); `screenshot_metrics.py --sky`; Studio checklist section 12 (R1-R20), combat matrix S15-S20, Dutch short checklist in `docs/RANGE.md`.

## Firing range FR-D: armory loot, range inventory mode, infinite ammo, consoles
- New pure `ArmoryPlan`, server `Armory` (17 slots as `LootRegistry` floor items, restock, drop despawn, cap, cleared when the range empties or a match starts). `RangeService` activates an empty loot inventory for players in the range and ends it on leaving, death or match start; legend and bench console prompts; infinite ammo through `RangeAction` plus the additive `Inventory.setInfiniteAmmo`.

## Visual art pass: undo the overshoot, add live tuning
- PR 95 overshot (hall p50 50, bright 30 %). Hall spots set about 45 % of the way between PR 86 and PR 95, two soft fills instead of four, H6 shortened so it doesn't light the control room through the glass, catwalk lamps back to range 14, reactor zone +0.5, corridor stronger (zone +1.1, spots 4.4-4.8, fills 2.2). Control room values unchanged.
- Studio-only live tuning: Workspace attributes `DL_Gain_<Room>` (server, `Interior/Tuning.luau`) and `DL_Zone_<Profile>_<Field>` (client, `ZoneLighting.luau`). See docs/GRAPHICS.md.

## Visual art pass: fills for corridor, hall and catwalk
- After PR 86: corridor p50 9, catwalk 3, hall/reactor just under target, reactor chroma 18.5. Corridor spots stronger and wider (range 24, angle 120) plus three mid-height point fills; hall spots wider/stronger (angle 85-90, range 32-38) plus four unshadowed fills; catwalk lamps range 18; energy lights pale cyan (170,215,255) at 1.0x. Corridor zone exposure +0.9, hall +0.6. Smoke light budget 44 (shadowed still 7).

## Firing range FR-E: steel plates, carriages, long-field silhouettes
- New pure `TargetMath` (deterministic carriage motion from server time, plate damage) and client `RangeTargets` (carriage motion near the player, hit flash, floating number, ping). `Projectiles` fires the additive event `RangeTargetHit` for own bullets hitting parts tagged `DriftlineRangeTarget`. Targets model now holds 138 parts.

## Hands and characters H1: CC0 human base pipeline
- New `tools/blender/fetch_cc0_base.py` (pinned MPFB2 clone, CC0 check), `human_base_math.py` (pure Python: targets, macro weights, joints, R15 mapping, weight limits; `--selftest`) and `human_base.py` (bpy: skinned base, finger curl calibration, `fit_joints`/`repose`, cut, twist bone, `rebind_to_r15`, skinned FBX export + round-trip check, review renders).
- Review renders and joint report in `docs/renders/hands/h1_*`; guide in `docs/characters/HUMAN_BASE.md`. No game code changed, no Studio step.

## Firing range FR-C: range console, leader, dynamic stats, debug overlay
- New pure `RangeSettings`, `RangeLeader`, `RangeStats`; server `RangeService` (shared settings as attributes, `RangeSet` / `RangeAction` through RemoteGuard, console prompt) started by `RangeMain.server`; client `RangeClient` (started from `Main.client`), `RangeConsole` (K), `RangeStatsStrip`, `RangeDebug`.
- The N bench lost its accuracy block (moved to the strip). Range sets `DriftlineRangeReady` and exports `RangeSpawn.sendToRange` for the lobby's ProvingYard mode.

## Visual art pass: neutral hall, lit control room
- Reactor/coil energy lights back to ~1.2x (range 28/18) so the hall stops reading blue; WorkCool light and zone ambient/tint/haze made neutral. Control room had fixtures with range 14/18 under a 13-stud ceiling (nothing reached the floor): now four fixtures range 26-30, exposure +0.8. Corridor spots brighter (range 20, 2.5-2.8 x GAIN).

## Firing range FR-B: training frames and dummy behaviour
- New `Shared/Characters/TrainingFrame`, `Shared/Range/DummyBrain` + `RangeNet`, `Server/Range/RangeDummies`, `Client/Range/DummyBars` + `RangeMain.client`. The dummy code moved out of `FiringRange`, which now just builds the yard and spawns dummies (lane, tower, pit, yard, Coil Station).
- No more server-made bars, time-to-kill labels or range labels; bars show for 4 s on the shooter's screen after a hit. TTK goes to the shooter through `RangeEvent`.
- The old flat range and the `UseProvingYard` flag are removed (it had been on since FR-A). `TestRange` and the debug-match dummies are dressed with `TrainingFrame` (T4 of the visual art pass is done here).

## Firing range FR-A: Proving Yard environment
- New `Shared/Range/RangeLayout` (all coordinates, zones, forbidden areas) and `RangeConfig`; `Server/Range/RangeKit` (gantry, mantlet, sandbags, racks, scaffold towers, fences...), `RangeBuilder` (approach road + gate, armory shed, firing line + lanes, yard pens, height towers + pit, long field, perimeter berms) and `RangeSpawn` ("PROVING YARD" pad behind the spawn, Studio attribute `DriftlineRangeSpawn`).
- `GunplayConfig.Range.UseProvingYard = true`: `FiringRange.build` builds the Proving Yard; the old floor, distance lines, labels and backstops are gone from that path (kept only when the flag is false). Dummies stand on the lane pads and in the yard pens until FR-B.
- New lighting profile `Shed`. Lobby runway labels now hide beyond 120 studs. CI runs a Proving Yard smoke test.

## Visual art pass: brighten interiors, move photo key
- First Studio measurement: median L* 0-5 (target 24-38). Interior zone profiles raised (exposure offset +0.4..+0.6, ambient ~(40-54), env diffuse 0.3) and every Coil Station light x2.2 (`GAIN` in CoilStation.luau). Palette unchanged. Needs a re-measure in Studio.
- Photo mode key is now `=` (Roblox takes backslash for UI navigation).

## Full map P0-D: minimap terrain picture

- New `Shared/Map/MapShading` renders the whole arena (height shading, water, roads, rail, location pads; row 0 = north) into an RGBA buffer in small time slices, and `Client/Hud/MapImage` shows it as the minimap base layer (EditableImage 512 px, or a 64 x 64 Frame grid fallback when the image API is off or `HudConfig.Minimap.ForceFrameFallback` is true). Max 4 ms per frame; only for the terrain arena.
- Needs Game Settings > Security > "Enable Mesh / Image APIs" for the sharp version; without it the coarse grid is used.

## Full map P0-C: end zones, backward ring, out of bounds
- `MapLayout.EndZones` (36) and `OutOfBounds`, `MapHeight.isPlayable` / `playableShare`, `RingMath.buildScheduleBackward`,
  server `Match/EndZones` (zone pick, roof-free final point, `DriftlineForceEndZone` debug attribute) and `Match/OutOfBounds`
  (15 s countdown, attribute `DriftlineOOBUntil`), client `Hud/OutOfBoundsWarning`. Forward schedule stays as the fallback.

## Full map P0-E: greybox, camps, rail, markers
- `Map/Greybox` (deterministic block-outs for the 12 unbuilt locations and 12 camps), `Map/Rail` + shared `RailPath`
  (freight line with piers, parapets, stairs, wagons), `Map/Markers` + shared `MarkerPlan` (loot spots, beacon / console /
  survey sites, care packages, `DriftlineShowMarkers` debug view), `World/Markers/<Built>` for Tidewall, Glasshouse, Old Observatory.

## Full map P0-A: terrain and layout (spec docs/specs/map/p0a-foundation.md)
- Shared `Map/MapConfig`, `MapLayout` (15 locations, 12 camps, river, canal, inlet, roads, rail, crossings, landforms) and
  `MapHeight` (deterministic terrain function). Server `Map/MapTerrain` (chunked WriteVoxels) and `Map/Network` (canal walls,
  bridges B2/B3/B5/B6, X1 cut walls). `Arena` builds terrain first (`MatchConfig.Map.UseTerrain`), sets `DriftlineMapReady`;
  the lobby countdown waits for it. North fix: compass and minimap now use +Z = north. StreamingEnabled on.
  `Map.server` renamed `MapSliceMain.server` (a folder `Map/` now exists next to it).

## Visual art pass T3: palette pass
- `SciFiKit.Colors` moved to the spec palette (near-neutral painted steel, near-identical floor tones, muted
  accents) with new keys Concrete, OffWhite, DuctAccent, Rust, Grime. Kick-plate band is `Steel` unless a room's
  door wall passes `bandColor`. `floor` option `tone = "plain"`, `duct` takes a colour. Coil Station: keep-clear box
  only around the reactor, walk lane OffWhite at 60 % width, middle pipe Rust, apron Concrete, one DuctAccent duct.
  Other locations inherit the new colours.

## Loot and inventory, part E: death box and balance (spec 02)
- `DeathBox` + `LootRegistry.spawnBox` + `LootBox` (pure): a player out of the match (or leaving) leaves a lootable box with
  everything they carried; `BoxTake` remote (entry 0 = take all), box list in the Tab screen, `F` opens it. Studio action `box`.
- LootSim numbers recorded in `docs/LOOT.md`. Spec 01's `onDeathBox` hook is not needed (the `MatchAlive` attribute covers it).

## Loot and inventory, part D: UI, loot ON in matches (spec 02)
- Client `Loot/`: `LootClient` (server mirror), `LootScanner` (F pickup prompt, hold to swap, beam fade),
  `InventoryHud` (consumable bar keys 4-7, use progress, pickup feed, toasts), `InventoryScreen` (Tab).
- `GunplayController`: weapons from the inventory, fists on key 3, reserve ammo, use slow-down; weapon panel shows
  `ammo / reserve`. `WeaponStateMachine:unequip()`.
- **Matches now start empty-handed with loot on the ground** (`LootConfig.EnabledInMatches = true`).

## Visual art pass T2: Coil Station light rig
- Lamp grid replaced by motivated light pools: 3 corridor spots, 6 hall ceiling spot fixtures, reactor/coil energy
  light, warm practicals (doors, under catwalk), desk + work light in the control room. Lights 62 -> 32, shadowed
  32 -> 7. New `SciFiKit.LightColors`, `SciFiKit.lamp`, spot fixtures, `ceiling` option `fixtures`, wall options
  `stripLights/stripEvery/stripHeight`. Other locations unchanged.

## Loot and inventory, part C: world loot (spec 02)
- `LootSpawner`: floor loot at match start (tiered areas, hot zone, hand-placed `DriftlineLootSpot` support,
  budget-scaled counts via `LootTables.planSpots`), cleared at match end. Rarity beams on Epic+, `LootNear` stream
  (2 Hz, 30 nearest within 40 studs). Studio test actions `worldloot` / `clearloot`. Still off in live matches.

## Loot and inventory, part B: server inventory (spec 02)
- Server `Loot/`: `Inventory` (per-player table, replication, ledger and armor sync), `LootRegistry` (floor items,
  spatial hash), `UseItems` (timed heals/shields), `LootService` (remotes through `RemoteGuard`), `TestRoom`
  (Studio loot room), `LootMain.server`. Shared `LedgerSync` keeps inventory and AmmoLedger in step.
- `Combat.heal`, `Combat.addShield`, `Combat.getArmorTier`; `GunplayServer.getLedger`/`sendAmmo`;
  `AmmoLedger:settle`. Rate limits in `SecurityConfig`.
- Loot is OFF in live matches (`LootConfig.EnabledInMatches = false`) until the UI lands in part D; only the
  Studio loot room uses it. Matches behave exactly as before.

## Visual art pass T0+T1: photo mode and dark interior lighting foundation
- Studio-only photo mode (`\`): 5 fixed Coil Station cameras in `Shared/Graphics/PhotoCams.luau`, HUD and viewmodel
  hidden via PresentationGate, `DL_PhotoMode` player attribute. Baseline and how-to in `docs/art/BASELINE.md`.
- Interior zone profiles (Interior, Corridor, ReactorHall, ControlRoom) retuned dark: negative exposure offset,
  near-black ambient, bloom threshold 1.55-1.7, negative saturation; new `PrioritizeLightingQuality` and optional
  `Atmosphere` (ReactorHall haze) blended by `ZoneLighting`. Frontier: saturation -0.05, OutdoorAmbient less blue.
- `ShadowLights` caps now 12/12/10/5/0 (Cinematic/Ultra/High/Medium/Low). Studio readout shows active zone and shadows.

## Loot and inventory, part A: data and rules (spec 02)
- New `src/shared/Loot/`: `ItemCatalog` (weapons, 5 ammo types, Patch/Field kit/Cell/Battery, armor tiers 1-5,
  backpacks 1-3), `LootConfig` (every number), `InventoryMath` (stacks, slots, two weapon slots, armor and
  backpack swaps, drops, conservation), `LootTables` (seeded spawn rolls per zone tier, hot zone, `simulate`),
  `LootNet` (remote names, snapshot/diff).
- `AmmoLedger` and `WeaponStateMachine` got reserve ammo (`setReserve`, `grantAmmo`, `setLoadout`, refusal on an
  empty reserve, partial reloads). Default stays infinite, so training, lobby and Studio are unchanged.
  Weapons in `GunplayConfig` now carry an `AmmoType`. Nothing is wired into a match yet (parts B-E).
- 41 new Lune tests (`tests/specs/Loot.spec.luau`).

## Downed, revive, banners, respawn beacons (spec 01)
- Lethal damage downs a character when a squadmate stands (crawl at 30%, bleedout 90/60/30/15 s,
  no gun or abilities), a squadmate revives with a 5 s hold, a dead member leaves a 90 s banner,
  a carried banner at a beacon drops its owner back in a pod, a squad with nobody standing is
  wiped. `CharacterAutoLoads` is off during a match; dead players spectate. No new remotes.
- New: `shared/Downed/*`, `server/Downed/*`, `client/Downed/*`, `docs/DOWNED.md`, Lune spec
  `Downed.spec`. Small hooks in `Combat`, `Roster`, `MatchService`, `GunplayServer`,
  `AbilityService`, `GunplayController`, `MovementController` / `MovementModifiers`, `Dummies`.
- Untested in Studio. Studio test mode: `docs/DOWNED.md` and checklist section 9.

## Tidewall machinery meshes
- Sluice gate leaf (21 and 11 wide), gantry hoist drum (pedestals, gear, motor, brake), handwheel
  valve and 45-degree flanged pipe elbow as baked-PBR props, via new WorldKit builders
  (`radialGate`, `hoistDrum`, `valveWheel`, `pipeElbow`) that Tidewall now calls. The Part
  versions are unchanged until the FBX files are imported (step F). Untested in Studio.
- Baked-PBR pump housing (28 x 8, flanges, saddles, foundation, hatch) for the Tidewall pump hall.
  `WorldKit.pumpHousing` swaps it in after import (step F) only at 28 x 8; body, saddles and
  foundation stay as invisible colliders and the pulsing status light stays a Part. Untested in Studio.
- Fix: Reactor.fbx (and the pump) carried an empty first UV channel from a source mesh, so the
  baked textures would map wrong in Roblox (first channel). The baker now keeps only the Atlas UV;
  Reactor.fbx rebuilt. If Reactor was already imported, re-import it.

## Weapons and viewmodel pass (branch claude/project-thread-vgq3ns)
- Kestrel AR v2: layered receiver, two-tier side plates, recessed hex screws, engraved markings,
  vents, flared magwell, fluted barrel, aperture + hooded post sights, moving bolt, trigger and
  charging handle; baked PBR (paint wear, grime, grain, knurling). Blue/yellow/cyan identity.
- Wisp SMG (hex reflex sight with glass lens) and Breaker SG (pump with riding hand, side-saddle)
  built to the same standard. 24-weapon concept sheet: docs/weapons/ARSENAL.md.
- Viewmodel rewritten as animation layers on exact (closed-form) springs: camera-turn and body
  inertia, landing, strafe tilt, step bob synced to distance, breathing, slide/crouch/air poses,
  equip overshoot, reload with mag drop and seat knock, empty charge, inspect track, ability
  gesture, damage flinch, bolt/trigger mechanics, coil heat, mag window, live ammo screen.
- Gloves/sleeves/armor take the hero's colors (HeroVisuals). Smoke test: tools/luau-smoke/smoke_viewmodel.luau.

## PR 43 — More mesh props, per-area bloom
- Door frame (10 x 11 openings), ceiling light fixture and wall vent as baked-PBR Blender props,
  swapped in by PropLibrary after import (step F). Light fixtures are now their own SciFiKit
  builder (`SciFiKit.lightFixture`), so World areas using the kit get them too.
- Coil Station lighting zones split into Corridor / ReactorHall / ControlRoom profiles with
  their own bloom, exposure and grade.

## PR 39 — Blender props with baked PBR
- Reactor, crate and console as Blender meshes (tools/blender/build_props.py) with one baked
  texture set each (color with ambient occlusion, roughness, metalness, normal) made from the
  material library (tools/blender/prop_baker.py). FBX files in assets/models/props/.
- PropLibrary swaps the Part version for the mesh once imported (Studio step F); collision and
  lights stay from the Part version. Smoke test with a fake import (tools/luau-smoke/smoke_props.luau).
- Ability deployables get a finished look (KitModels): library materials, legend-colored emitters,
  fins, collars, hazard marks and small shadowless lights. Details never collide or take
  queries and stay inside the bounding box the server's hit check uses (smoke_kitmodels.luau).
- Shadow budget per preset (Low 0 … Cinematic 40 nearest shadow-casting lights), casings capped
  per preset, PERFORMANCE_REPORT rewritten with budgets and counts (still no in-engine numbers).

## PR 29 — Gunplay security follow-up
- G4: muzzle check uses the server-observed speed. G6: tracers are unreliable and only sent within 600 m.
- No weapon input while the in-game menu or the training bench is open.

## PR 21 — Combat systems
- Weapon state machine (draw, fire, reload markers, inspect on T, disabled on death), shared and unit-tested;
  WeaponEvents bus for viewmodel, HUD and audio.
- Server AmmoLedger and HitValidation (pure, tested): fixes B5, G1, G2, G3, G5, G7.
- Data-driven attachments (optics, barrels, mags, stocks, modules), server-checked, outside live matches only.
- Training: moving dummies at 15/30/60 m, TTK readout, bench on N (attachments, accuracy, debug),
  shielded dummies inside the Coil Station. Test matrix: docs/COMBAT_TEST_MATRIX.md.

## Frontend and presentation (thread "Build Driftline main menu and presentation")
- Loading screen with real steps and an escape hatch; main menu in a 3D operations hangar; legend staging with procedural poses and intros; weapon inspect on a plinth using the in-game models; match intro band; end-of-match lineup with real stats (new server MatchStats); brand system. See docs/FRONTEND.md.
## PR 24 — Kestrel hero character, third-person animation layers, roster
- Kestrel third-person body + hard-surface armor on the R15 rig (Blender FBX, 65 meshes), welded at runtime by HeroArmor; R15 parts only made transparent, hitboxes unchanged.
- Kestrel first-person hands/forearms FBX for the per-hero arms convention.
- CharacterPresentation: aim pitch, lean, landing dip, air tuck, mantle reach (springs, no accumulation); PoseNet/PoseRelay cosmetic replication.
- docs/characters: art bible, roster (9 heroes), Kestrel sheet, portraits/icons spec.

## PR 14 — Hero palette data
- HeroVisuals.luau and first-person glove/sleeve specs.

## PR 26 — Shield hit and break effects
- Shooter sees the target glow in its shield tier's color with colored sparks on every shield
  hit, and a flash, expanding ring, shards and a light pulse when the shield breaks.
  Tuning in GunplayConfig.Effects (ShieldFlashTime, ShieldFlashFill, ShieldHitSparks,
  ShieldBreakShards, ShieldBreakTime).
- Ability tells: sonar ping, Tideline wave and Tailwind streak get spark bursts, light pulses
  and a glowing ground edge ring. Timing and radius unchanged.

## PR 25 — Benchmark interior, smoke tests, review renders, preset picker
- Coil Station: entry corridor (low ceiling, recessed light channel, guide strips, pipe runs,
  cable tray), animated sliding doors on every opening (leaves never collide), hero reactor
  replacing the front coil, observation windows from the control room, dark skirting strips.
- Shadow-casting lights cut from 60 to 32 (fills no longer cast shadows).
- Two layout bugs fixed (negative part sizes over the control room door and corridor end).
- Luau smoke test on a Roblox API mock (tools/luau-smoke) and Blender review renders of the
  interior (tools/blender/render_interior.py, docs/renders/coil_station/).
- Graphics preset picker in the settings menu: GraphicsQuality.SupportsPlayerChoice.

## PR 15 — PBR material library
- 12 procedural tileable PBR sets, swatch FBX, Studio command-bar script for MaterialVariants, MaterialLibrary module (falls back to built-in materials until imported), SciFiKit uses it, asset registry.

## PR 12 — Tracking documents

## PR 11 — Rendering foundation
- Frontier default lighting preset, clouds, interior lighting zones, Low/Medium/High/Ultra/Cinematic presets.

## PR 10 — Sci-fi interior kit and Coil Station
- SciFiKit modules, Coil Station POI, teleport pad behind the spawn.

## PR 9 — Weapon VFX
- Muzzle flash, tracers in flash color, impacts with sparks/dust/scorch marks, ejected casings.

## PR 8 — Kestrel viewmodel
- Blender-script model + arms, ImportedViewmodel loader, reload hand motion, docs/ASSET_IMPORT.md.

## Ping system
- Contextual ping (tap/double-tap/hold wheel), server validated and squad-only, markers with edge arrows, comms feed, minimap/compass marks, settings. docs/PING.md.

## HUD U0 quick wins (spec 12)
- HUD scale floor 0.80 with min(x, y) scaling; Roblox core UI off; top-left column below the top bar; lobby counters hidden; hint line removed; world debug labels moved to client (F4).

## HUD U1 foundation (spec 12)
- UiTheme, HudLayout, UiScale, SafeArea, Plate, HudVisibility, Motion, Toast, ProgressBar; HudStyle/Brand read UiTheme; DisplayOrder uses UiTheme.Layer; Lune tests for contrast, layout, scale.

## HUD U2 icons (spec 12)
- 66 original icon SVGs, atlas builder, contact sheet, IconAtlas.luau, Ui/Icon with fallback, Open Cloud upload script, Lune test.

## HUD U3 bottom left and centre (spec 12)
- Vitals, portrait, name row, tactical, ultimate ring, squad cards, comms feed restyled on the design system; HudRects added.

## HUD U4 bottom right and crosshair (spec 12)
- WeaponCard/WeaponTabs, consumables and ordnance plates, pickup feed, toast reuse, crosshair/hitmarker/damage-number restyle with DL_DamageNumbers.

## HUD U5 top (spec 12)
- RingPanel, LobbyStatus, counters with punch, structured kill feed, banner queue, skydive chips, restyled compass with ring marker, minimap frame tokens.
