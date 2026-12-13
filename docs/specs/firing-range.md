# 08 · Firing range ("Proving Yard")

Status: ready for builders · Author: spec thread (Opus) · Written 2026-12-13 from `main` at `f0017a9`
Depends on: nothing new (uses gunplay PR 4/5/7/21, loot PRs 55-63, downed PR 59, debug match PR 76)
Builders: Sonnet, one PR per task in section 12. **Report deviations back instead of guessing.**

---

## 0. TL;DR for builders

The person's screenshot of today's range (2026-12-13, section 2) shows a flat grey plane under a
blue sky, a few untextured boxes, default Roblox dummies and debug labels floating everywhere
("25 m · White 50", "TTK 0.55 s", "30 m · moving (sprint)", "200 studs (56 m)"). It reads as a
test level, not a place. The reference game's practice range is a real location you train in: a
weapons-and-loot area you can scan in seconds, distance lanes, dummies you configure from a
settings menu, targets that light up where you hit them, a stats readout, and side areas for
movement, close quarters and duels (section 3).

We build an original equivalent, the **Proving Yard**: a Coast Guard Directorate weapons-proving
ground behind the lobby spawn, on the Sallow Coast. Six small PRs:

| # | Task | Type | Depends on | Studio step for the person |
|---|---|---|---|---|
| FR-A | Layout module + environment (shed, lanes, gantries, berms, lights), old range removed | code | – | none |
| FR-B | Training frames (real armored dummies) + dummy behaviour engine + clean bars, no debug labels | code | FR-A | none (looks better once step C, Kestrel import, is done) |
| FR-C | Range console (settings panel), range leader, dynamic stats, TTK, debug overlay toggle | code | FR-B | none |
| FR-D | Armory: weapon racks, loot shelves, armor stands as real loot that restocks; range inventory mode; infinite ammo; legend + bench consoles | code | FR-C | none |
| FR-E | Steel plate targets, moving carriage targets, long-range field, elevated targets | code | FR-A (FR-C for the speed setting; can stub) | none |
| FR-F | Photo cams + screenshot targets + docs, Studio checklist | code/docs | FR-A..E | take 4 screenshots |

Order: **FR-A → FR-B → (FR-C ∥ FR-E) → FR-D → FR-F.** FR-C and FR-E touch different files and can
run in parallel. Everything stays code-only: no uploads, no purchases, no new imports.

FR-B **replaces visual-art-pass task T4** (training dummies): same goal, same helper name, done
here so it is built once. Mark T4 as "done in firing-range FR-B" when FR-B merges.

---

## 1. Goal and feel

**Goal.** Walking out of the lobby into the range should feel like entering a real facility you
would see in a modern hero shooter: you pass a checkpoint gate, step into a big open shed with
weapons racked by ammo type, armor and heals on shelves, a lit console on the wall, and in front
of you a long concrete range with painted distance gantries, sandbagged dummies in grey
Directorate training frames, steel plates that ring and flash when hit, and moving targets
sliding across the lanes. Nothing floats in the air. Numbers appear only when you shoot.

**Feel words:** purposeful, military-civil, worn concrete and galvanised steel, clean feedback,
zero clutter. "You could practise here for an hour."

**What must match the reference game (mechanics, numbers, flow):**

1. Spawn-to-shooting in under 10 seconds; every weapon and every piece of gear within 15 studs of
   each other in one area, grouped by ammo type ("flow": find what you want fast).
2. Dummies with selectable shield tier, movement (still, strafe, random), strafe speed (walk,
   run, random), random intervals, and quick respawn.
3. Shootable targets that show where you hit (head/body/miss colours) and how much damage.
4. Dynamic stats you can reset (shots, hits, accuracy, headshots, damage, last time to kill).
5. Infinite reloads toggle; legend swap without leaving; attachment changes on the spot.
6. Targets at real distances (10 m to 300 m), moving targets, and targets above and below you.

**What must not match:** names, characters, art, logos, sounds, layout of the reference map,
dummy look, announcer. Ours is a Directorate proving ground on our own coast with our own
"training frame" dummies. Rule 3 of the project instructions.

---

## 2. Diagnosis of today's range (with code references)

Screenshot from the person, 1485×787, measured with `tools/art/screenshot_metrics.py`:

| Region | L_p50 | dark_share | bright_share | mid_flat_share | chroma_mean | loud_share |
|---|---|---|---|---|---|---|
| full | 58.9 | 9.8 % | 1.8 % | **80.1 %** | 19.7 | 3.5 % |
| world | 69.2 | 9.2 % | 0.9 % | **81.4 %** | **23.7** | 0.3 % |

80 % of the frame sits in the "evenly lit" mid band (flat grey floor + cyan sky); the world's
mean chroma is high because of the saturated blue sky over most of the frame.

| # | Symptom | Root cause |
|---|---|---|
| R1 | Flat grey plane, no place | `FiringRange.build` makes one `SmoothPlastic` part `RangeFloor` 120×2×L in `(105,108,114)` plus thin `DistanceLine` stripes. No walls, no props, no horizon. |
| R2 | Floating debug labels everywhere | `makeLabel` creates a `BillboardGui` per dummy ("%d m · %s %d", "moving (sprint)"), a "FIRING RANGE" label, and a `TimeToKill` billboard per dummy; Greybox adds "200 studs (56 m)" runway labels that are visible from the range. `MaxDistance = 600`, `AlwaysOnTop = false`, `TextScaled`. |
| R3 | Default Roblox dummies | `makeDummy` → `Players:CreateHumanoidModelFromDescription` with grey body colours and the default face (art-pass diagnosis D7). |
| R4 | Untextured boxes | `Backstop` parts 8×10×1 in `(70,74,82)` SmoothPlastic; dark/brown boxes behind them are lookdev/greybox blocks in view. |
| R5 | Bars always on | `attachBars` builds a server-side shield/health billboard on every dummy head, always visible to everyone up to 600 studs. |
| R6 | No settings, no stats in the world | Only the N bench (attachments + accuracy) exists; dummy tiers/speeds are hard-coded in `GunplayConfig.Range`. |
| R7 | Weapons only via loadout | Outside matches the player holds `GunplayConfig.Loadout` (all three guns); no racks, no armor/heal practice, no feel of "gearing up". |
| R8 | Lobby HUD clutter | "SQUADS LEFT / ALIVE" chips show outside a match (HUD thread; logged in section 13, not fixed here). |

---

## 3. Research: how the reference range works (sources, confidence)

### 3.1 History and features (high confidence, official/wiki)

- Introduced 5 Nov 2019 as a separate training map. Since then: friendly fire toggle (Dec 2019),
  improved dummy AI (Jan 2020), charge tower for ultimates (Jun 2020), dummies wear evolving
  shields whose **colour reflects armor tier** (Sep 2022), dying no longer clears inventory
  (Sep 2022), complete overhaul in Season 17 (May 2023), more long-range targets and a zipline to
  a high area in Season 18 (Aug 2023). [wiki.gg Firing Range][wiki]
- **Every weapon available, grouped by ammo type, with unlimited attachments, grenades, regen
  items and gear of every rarity beside them.** [wiki]
- **Targets display damage dealt.** Default dummies: three, quick respawn; shield level set from
  the settings menu. [wiki]
- **All legends playable; legend swap is instant** (since Season 16 no respawn needed); armor and
  loot persist after death. [gamerjournalist S16][gj]
- Season 16 (Revelry): strafing dummies; control of dummy **speed, stance and shield level**;
  **dynamic stats with hit indicators**; **unlimited ammo**. [Charlie Intel S16][ci]
- Season 16 detail: dummy movement = **stand still, strafe left/right, or random movement**
  (random speed changes at random intervals); optional random crouching; background moving
  targets got faster; **hit markers: grey = miss, red = body, gold = head**; dynamic stats show
  headshots, damage, kills and bullets used. [gamerjournalist][gj]
- Season 17 (Arsenal), official: the range was "re-designed from the ground up" around one idea,
  **flow**: "a reorganized Weapons & Loot layout allows players to find what they're looking for
  quickly"; **simulated death boxes** to grab loot anywhere; an **Agility Course** ("slide, zip,
  jump, climb, and balance"); a **Duel Pit** for 1v1; **Training Grounds**, a rear town with
  buildings for simulated combat; **dummies configurable to spawn, move and shoot**, with a
  **Full Combat** mode; "**infinitely shootable targets will light up different colors** to give
  you feedback for where you hit them"; **dynamic stats can be reset manually.**
  [EA Arsenal game updates][ea17]
- Season 17 coverage: bigger map with room to practise every weapon at different ranges; a town
  with doors and windows; multiplayer join-in-progress. [Dexerto S17][dx17], [SI][si],
  [esports.gg walkthrough][egg] (training ground at the back, dueling pit with concrete blocks,
  agility course to the right with ziplines and high places).

### 3.2 Settings menu (medium confidence: third-party guide, matches the S16 articles)

Opened from the inventory/map screen. Personal options (only your screen): Dynamic Stats, Hit
Markers. Shared dummy options (only the **range leader**, the host of the squad, may change
them): Infinite Weapon Reloads, Friendly Fire, Target Speed (the moving blue targets), Stay Still
**or** Strafe (mutually exclusive), Strafe Speed (incl. Random and Run), Shield Level (up to the
top tier), Can Stand / Can Crouch, Random Intervals. [apexherozone 2026 guide][ahz]

### 3.3 What we take, what we change

| Reference feature | Driftline v1 | Why |
|---|---|---|
| Weapons + gear grouped by ammo type in one area | Armory shed with racks by ammo type, real loot items that restock | "Flow" is the core idea of the S17 redesign |
| Dummy settings: still / strafe / random, speed walk/run/random, random intervals, shield level | Same options, two dummy groups (lane, yard) | Same training value |
| Crouching dummies | **Not in v1** | Our player hitboxes stay standing when crouching (was `PresentationConfig.FullBodyStances = false`; player hitboxes now follow crouch and slide, dummies still do not crouch). A crouching dummy would teach a hitbox players don't have. Add with stance-matched hitboxes later. |
| Helmets (head damage reduction) | Not in v1 | Driftline has no helmets (ShieldTiers only) |
| Targets light up head/body/miss, show damage | Steel plates + carriage targets, client feedback | Same feedback |
| Dynamic stats, manual reset | Stats strip + reset | Already half built in the N bench |
| Infinite reloads toggle | Yes | `ledger.infiniteReserve` exists |
| Instant legend swap | Legend console → existing Menu legends tab | `AbilityService.setLegend` exists |
| Range leader controls shared settings | Yes | Needed on a shared Roblox server |
| Friendly fire, Full Combat dummies, duel pit, town, agility course, ziplines, ultimate charge tower | **Out of scope v1** (section 4) | Each is its own feature; the movement course already exists in the greybox lobby |
| Announcer voice | No | Original audio only; later via audio thread |

### 3.4 Real numbers we design against

- Units: `GunplayConfig.Units.Meter` = 39.37 × 20/260 = **3.028 studs per metre** (the gunplay
  scale; the match loop uses 0.28 m/stud for ring maths, a different scale on purpose). All
  range distances below use the gunplay metre so they match bullet drop and damage falloff.
- Player speeds (gunplay memory): walk ≈ 12 studs/s, sprint ≈ 20 studs/s.
- Reference practice distances in guides: warm-up close, recoil at 20-50 m, long range at 100 m+
  ([ahz]); S18 added "more long-range targets". We place targets from 10 m to 300 m.

Distances used (metres → studs from the firing line):

| m | 10 | 15 | 20 | 25 | 30 | 40 | 50 | 60 | 75 | 100 | 150 | 200 | 250 | 300 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| studs | 30.3 | 45.4 | 60.6 | 75.7 | 90.8 | 121.1 | 151.4 | 181.7 | 227.1 | 302.8 | 454.2 | 605.6 | 757.0 | 908.4 |

---

## 4. Scope / out of scope

**In scope (v1):** the location (layout, environment, lighting, props), training-frame dummies,
dummy behaviour and settings, range console UI, range leader, dynamic stats + last TTK, clean
bars and damage numbers, debug overlay off by default, armory (weapon racks, gear shelves, armor
stands, backpacks) as restocking loot, range inventory mode with infinite reloads, legend swap
console, attachment bench console, steel plates, moving carriage targets, long-range field,
elevated and low targets, spawn pad, Studio test path, photo cams and metrics, docs.

**Out of scope (later specs, logged in section 13):** Full Combat (dummies that shoot), friendly
fire/duel pit, close-quarters town with doors, agility course and ziplines (wait for map P0-B,
which touches movement), crouching dummies (needs stance hitboxes), helmets, ultimate charge
tower (no ult-charge item yet), announcer, new weapons (spec 06), weapon/arms/character art
(separate threads; the person flagged hand models and characters as their own topic),
grenades on racks (Frag has no gameplay yet).

---

## 5. Roblox constraints and APIs (checked Dec 2026)

| Fact | Consequence | Source |
|---|---|---|
| `ModelStreamingMode`: Default streams by part; **Atomic** streams a model in/out as a unit; **Persistent** is sent before `PersistentLoaded` and never streamed out, "for very rare cases", adds join cost | Dummies = Atomic models. Small target set (plates, carriages, long targets; ≤ 200 parts) = one Persistent model so far targets always exist for local hit tests. Everything else Default. | [Roblox streaming docs][rbx-stream] |
| `StreamingMinRadius` 64, `StreamingTargetRadius` 1024 (our `default.project.json`), `StreamingIntegrityMode = PauseOutsideLoadedArea` | Firing line to 300 m target = 908 studs < 1024: OK. Spawn (0,0,0) to far berm ≈ 1200: far end may not be loaded at spawn, which is fine. Teleports must call `Player:RequestStreamAroundAsync(position, timeOut)` first or the client pauses. | [streaming docs][rbx-stream], [RequestStreamAroundAsync][rbx-rsa] |
| Client scripts must tolerate parts streaming in/out (instance parented to nil) | Client range code finds dummies/targets by `CollectionService` tags with `GetInstanceAddedSignal`/`RemovedSignal`, never by path waits. | [streaming docs][rbx-stream] |
| `Terrain:FillBlock/FillWedge` are cheap; `MapTerrain` never calls `Terrain:Clear()` (comment in `src/server/Map/MapTerrain.luau` l.12) | Range berms and cliffs may use Terrain at z < 0 without fighting the arena terrain (z ≈ 6850+). | repo |
| `ProximityPrompt` replicates and works for keyboard/gamepad/touch | Consoles use prompts (hold 0 s), like loot pickups. | Roblox docs |
| Server `Humanoid:Move` + `SetNetworkOwner(nil)` | Dummies stay server-simulated (current code already does this). | repo |

---

## 6. Where it plugs in (files and interfaces)

Read these before building. **Add, never rename** anything listed in
`docs/tracking/ARCHITECTURE.md` "Interfaces to keep stable".

| File | What it is today | Change |
|---|---|---|
| `src/server/Gunplay/FiringRange.luau` | Builds the range + dummies + Coil Station dummies, all in one | FR-A: `build` delegates to `Server/Range/RangeBuilder`; old floor, lines, labels, backstops deleted. FR-B: dummy code moves to `Server/Range/RangeDummies` (Coil Station dummies keep working through it). Keep `FiringRange.build(registerCharacter)` and `FiringRange.buildCoilStation(registerCharacter)` as the public entry points (Main.server calls them). |
| `src/shared/Gunplay/GunplayConfig.luau` (`Range`) | Origin, distances, tiers, movers, Coil Station dummy positions | Keep the table; add `Range.UseProvingYard = true` (false = old range for one release, then delete). New tuning goes in new `Shared/Range/RangeConfig`. `CoilStationDummies`/`CoilStationStrafer` stay here. |
| `src/server/Gunplay/GunplayServer.luau` | `registerCharacter`, HitConfirmed, ledgers | none, except FR-C reads per-dummy damage via Combat (see FR-C) |
| `src/server/Gunplay/Combat.luau` | `applyDamage`, shields, `Downed` signal, `LastDamaged` attr | none. Dummies keep `Combat.setupCharacter(model, tier)`. FR-C needs the attacker of the knocking hit: listen to `Combat.Downed` if it fires for dummies; otherwise read the `info.attacker` that GunplayServer passes, via a new tiny additive `Combat.Damaged` signal (report if you need it). |
| `src/server/Downed/DownedService.luau` | Lethal interceptor decides who goes down | Verify dummies are not roster members, so the interceptor returns "not downed" and Health reaches 0 as today. Do not change DownedService. |
| `src/server/Loot/*` (`LootRegistry.spawn`, `Inventory.activate/deactivate/give`, `LootService` pickup) | Floor loot, inventory, pickups | FR-D uses them as-is. Range racks are floor items registered with `LootRegistry.spawn` and restocked. |
| `src/server/Loot/TestRoom.luau` | Studio loot room at (-3200, 5, -400) | Unchanged. The armory is the player-facing version; the test room stays for loot QA. |
| `src/server/Abilities/AbilityService.luau` | `setLegend`, remote action `SelectLegend` | none. Legend console opens the Menu on its Legends tab, which already sends `SelectLegend`. |
| `src/client/Menu/Menu.luau` | `Menu:open(tab)` (l.771), tabs Legends/Arsenal/Settings | FR-D: the legend console calls `open("Legends")` through a tiny client hook (see FR-D). |
| `src/client/Gunplay/TrainingPanel.luau` | N bench: attachments, accuracy, Studio debug | FR-C moves the accuracy block into the new stats strip (bench keeps attachments + Studio debug). FR-D adds an in-world bench console that opens it. |
| `src/client/Gunplay/GunplayHud.luau` | Hitmarkers, stacking damage numbers (tier colours) | none in v1 (it is already the clean Apex-style readout). FR-C adds the personal setting `DL_DamageNumbers` only if missing (see 9.2). |
| `src/client/Gunplay/Projectiles.luau` | Client bullets, `onHit` for hitboxes/deployables, `_effects:impact` | FR-E: one additive callback for impacts on parts tagged `DriftlineRangeTarget` (section 6.6). |
| `src/client/Gunplay/WeaponEvents.luau` | Client event bus | FR-E adds event `RangeTargetHit` (additive). |
| `src/shared/Graphics/LightingZones.luau`, `PhotoCams.luau` | Zone profiles, photo cameras | FR-A adds profile `Shed`; FR-F adds PhotoCams set `ProvingYard`. |
| `src/server/World/WorldKit.luau`, `src/server/Interior/SciFiKit.luau`, `PropLibrary`, `Shared/Graphics/MaterialLibrary` | Kits and materials | Use only; do not change kit signatures. New Directorate-specific pieces go in `Server/Range/RangeKit.luau`. |
| `src/server/Greybox.luau` | Lobby course and runway labels | FR-A: the "200 studs (56 m)" style runway labels get `MaxDistance = 120` so they stop showing from the range (one-line change). |
| `src/shared/Characters/HeroArmor.luau` | `HeroArmor.apply(character, heroId)` | Use only (FR-B). If it needs player-specific data, report. |
| `src/server/Match/Dummies.luau`, `src/server/Abilities/TestRange.luau` | Other dummies | FR-B dresses them with `TrainingFrame.dress` too (one call each), as T4 asked. |

New files (all FR-* PRs):

```
src/shared/Range/RangeConfig.luau      tuning (section 7)
src/shared/Range/RangeLayout.luau      pure: every coordinate, zones, bounds, forbidden areas
src/shared/Range/DummyBrain.luau       pure: dummy movement state machine
src/shared/Range/RangeSettings.luau    pure: setting schema, defaults, validation, leader rules
src/shared/Range/RangeStats.luau       pure: stats accumulator (shots/hits/acc/hs/dmg/ttk)
src/shared/Range/TargetMath.luau       pure: carriage position from server time, plate damage
src/shared/Range/RangeNet.luau         remote names + attribute names
src/shared/Characters/TrainingFrame.luau   dress(model, tier) (FR-B, ex-T4)
src/server/Range/RangeBuilder.luau     builds the place from RangeLayout
src/server/Range/RangeKit.luau         Directorate pieces: gantry, sandbag wall, mantlet, rack, console, plate stand, rail
src/server/Range/RangeDummies.luau     spawns/steps dummies with DummyBrain, respawn, TTK
src/server/Range/RangeService.luau     settings state, leader, remotes, range inventory mode, infinite ammo, armory restock
src/server/Range/Armory.luau           racks/shelves as LootRegistry items + restock
src/client/Range/RangeClient.luau      entry: wires the modules below
src/client/Range/RangeConsole.luau     settings panel UI (K / console prompt)
src/client/Range/RangeStatsStrip.luau  dynamic stats HUD strip
src/client/Range/DummyBars.luau        client-side shield/health bars over dummies
src/client/Range/RangeTargets.luau     plate/carriage motion + hit flashes + damage readouts
src/client/Range/RangeDebug.luau       legacy labels, only when the debug overlay is on
src/client/RangeMain.client.luau       starts RangeClient
src/server/RangeMain.server.luau       starts RangeService (FiringRange stays started by Main.server)
tests/specs/Range.spec.luau            Lune tests (section 11)
docs/RANGE.md                          what was built, keys, Studio test steps
```

---

## 6.1 Layout (world coordinates, studs)

Spawn is at (0, 0, 0) facing +Z; the range is **behind** the spawn, downrange is **-Z**. Firing
line **F at z = -240**. Every distance in this spec is measured from F along -Z.
`RangeLayout` holds all numbers below; builders read them from there, never retype them.

```
             x = -170   -126   -66   -60          0          60   66    126   170
 z = -30  ...................................[spawn pads at z=-24]......................
          |                              | Approach road x -14..14 |                     |
 z = -196 |                            [ Gate arch "PROVING YARD" ]                      |
 z = -200 +--------- berm ----------+ ARMORY SHED  x -56..56, z -200..-240 +---- berm ---+
          |                         | racks | consoles | shelves | armor   |             |
 z = -240 |  HEIGHT TOWERS          |======= FIRING LINE F (bays 1-6) =====|  TRACKING   |
          |  x -126..-66            |                                     |  YARD       |
          |  dummies on towers      |  MAIN LANES  x -60..60              |  x 66..126  |
          |  25/50/100 m, y 12/24/36|  dummies 10/25/50/75/100 m          |  pens 15/30/60 m
          |  low pit 30 m (y -8)    |  carriage rails 20/40/80 m          |             |
          |                         |  plates bays 1+6: 25/50/100/150/200 m              |
          |                         |  gantries 25/50/100/150/200 m       |             |
 z = -846 |.........................|.....................................|.............|
          |            LONG FIELD  x -90..90, z -846..-1160: berm platforms 250 m (y 10), 300 m (y 20)
 z = -1200 +===================== backstop cliff (terrain, 60 high) ====================+
```

| Zone | Bounds (x, z) | Contents |
|---|---|---|
| Z0 Approach | x -14..14, z -30..-200 | concrete road slab (top at y 0.05, the old range floor trick), kerbs, 2 floodmasts, checkpoint booth at x 18, z -188; gate arch at z -196 (two concrete columns + truss + `WorldKit.letters` "PROVING YARD", Directorate olive/black stencil) |
| Z1 Armory shed | x -56..56, z -200..-240, roof underside y 16 | open front (downrange) and an 18-wide entrance at the back centre; steel portal frames every 16 studs; corrugated roof; see 6.2 |
| F Firing line | z -240, x -60..60 | 6 bays, each 20 wide, centres x = -50, -30, -10, 10, 30, 50; painted bay numbers on the floor; low divider posts (no counters: they would block slides) |
| Z2 Main lanes | x -60..60, z -240..-846 | concrete slab, 10 m wear lines, distance gantries, lane dummies, plates, carriage rails |
| Z3 Long field | x -90..90, z -846..-1160 | terrain (ground + rock), two berm platforms, long silhouettes |
| Z4 Tracking yard | x 66..126, z -244..-440 | three pens with yard dummies, low fences |
| Z5 Height towers | x -126..-66, z -244..-560 | three scaffold towers with dummies on top, one player tower at the line, a low pit |
| Z6 Perimeter | x ±130..±170, z -200..-1200; backstop z -1160..-1200 | terrain berms (rock/ground), floodmasts, containers, sandbag walls, signage |

**Overlap check (must pass in a Lune test, section 11):** `RangeLayout.ForbiddenAreas` lists the
ARCHITECTURE table areas as axis-aligned XZ boxes: greybox course (-350..350, -200..500) but only
its **built lanes** matter: the range may overlap the empty greybox ground south of z = -30 as the
old range did; lookdev (135..245, -140..-80); ability test range (-330..-70, -200..0); pads
(±18 ± 6, -24 ± 6); Coil Station, hangar, map slice, loot room, arena (far away, listed anyway).
Every range zone box must miss every forbidden box. Current numbers pass: the shed starts at
z = -200, the ability range ends at z = -200 and x -70 (we use x ≥ -56 there).

**Spawn pad:** a third pad "PROVING YARD" at (0, 0.2, -24) between the two existing pads, same
style. Touch (server, 1 s debounce per player) → `RequestStreamAroundAsync(entry, 3)` then pivot
to **entry = (0, 3, -206) facing -Z**. Walking also works (≈ 9 s sprint along the road).

**Studio shortcut:** Workspace attribute `DriftlineRangeSpawn = true` (Studio only, honours
`DriftlineDisableCheats`) spawns players at the entry instead of the lobby spawn.

### 6.2 Armory shed interior (Z1)

Local frame: origin (0, 0, -220), -Z downrange. All positions in `RangeLayout.Armory`.

| Item | Where (world) | Notes |
|---|---|---|
| Back wall | z -200, x -56..-9 and 9..56, height 16 | board-marked concrete lower 4 studs, steel panels above; entrance gap x -9..9 |
| Weapon racks (LIGHT) | x -50..-36, z -202, facing -Z | 2 gun slots (Kestrel, Wisp) on a pegboard rack; amber stencil "LIGHT" above |
| Weapon rack (SHELL) | x -34..-26, z -202 | Breaker |
| Empty bays HEAVY / ENERGY / LONG | x -24..-12, z -202 | racks with stencil + "—" (future weapons, spec 06); no items |
| Ammo crates | in front of each rack, z -205 | one floor item per ammo type that has a weapon (Light, Shell) |
| Gear shelves | x 12..30, z -202 | Patch, Field kit, Shield cell, Shield battery, two shelves |
| Armor stands | x 32..52, z -203 | five stands, Armor1..Armor5 (white/blue/purple/gold/red) |
| Backpack hooks | x 32..52, z -201, y 6 | Backpack1..3 |
| Range console | left side wall x -55, z -214, facing +X | physical console (`SciFiKit.console`) + screen (`WorldKit.screen`) titled "RANGE CONTROL"; prompt "Range settings" |
| Legend console | left side wall x -55, z -228 | prompt "Change legend" |
| Armory bench | right side wall x 55, z -214, facing -X | workbench with vise and parts trays; prompt "Attachments" |
| Stats board | right side wall x 55, z -228 | large physical screen showing **your** stats (client-only SurfaceGui text) |
| Lights | 4 sodium-warm hanging lamps over the racks/shelves (2900 K), 2 cool floods over the firing line (5600 K); max 4 shadowed lights in the shed | follow visual-art-pass rules: pools and gaps |
| Lighting zone | box x -56..56, y 0..16, z -200..-236, profile `Shed` | see 6.5 |

All rack/shelf items sit at **y 3.5-4.5** (chest height) so the pickup prompt is in reach while
standing; items face the walkway; walkway z -206..-238 stays clear (a 30-stud wide open floor).

### 6.3 Main lanes (Z2)

| Element | Position | Notes |
|---|---|---|
| Floor | slab x -60..60, z -240..-846, top y 0 | Concrete material, colour (96,96,94); every 10 m a worn line (0.4 wide, colour (120,120,116), 60 % transparency decal-like part, not bright); every 25 m a stencilled number at both lane edges (`WorldKit.letters`, 3 studs high, flat on floor, colour (150,146,138)) |
| Gantries | at 25, 50, 100, 150, 200 m | `RangeKit.gantry`: two lattice columns at x ±62, truss at y 18, a sign plate 10×4 both faces "25 m" etc. (Directorate black on concrete-grey, an orange tick bar). Signs are physical parts with SurfaceGui text, `LightInfluence = 1` so they sit in the lighting. |
| Lane dummies (group "Lane") | 10 m x -30; 25 m x -10; 50 m x 10; 75 m x 30; 100 m x 0 | each on a 6×6 concrete pad with a **steel mantlet** behind it (`RangeKit.mantlet`: 10 wide, 9 high, angled 15°, rust-streaked RawSteel) and a sandbag row in front at knee height **only for 75 m and 100 m** (lower legs covered: realistic peek practice; leave 10/25/50 fully visible). Default tiers = `GunplayConfig.Range.DummyShieldTiers` {0,1,2,3,5}. |
| Steel plates | bays 1 (x -50) and 6 (x 50) at 25, 50, 100, 150, 200 m | `RangeKit.plateStand`: torso plate 2.2×3.2 + head disc Ø1.2 above it on a stand; tagged `DriftlineRangeTarget` with attributes `TargetZone` = "Body"/"Head", `TargetDistance` (m) |
| Carriage rails | at 20 m, 40 m, 80 m, rail x -58..58, y 0.3 | `RangeKit.rail` (two steel rails + sleepers); carriage = a silhouette board 2×5.5 on a sled; tagged `DriftlineRangeTarget`; motion is client-side (6.6) |
| Lane lights | floodmasts at x ±64 every 120 studs from z -260 | 1 SpotLight each, no shadows beyond the first two (shadow budget) |

### 6.4 Side areas

**Tracking yard (Z4)**, group "Yard": three pens centred x 96 at 15 m (z -285.4, width 18),
30 m (z -330.8, width 30), 60 m (z -421.7, width 36); pen = low galvanised fence on three sides
(1.4 high, `CanQuery=false`, cosmetic), gravel floor. Each pen holds one yard dummy that strafes
along X inside its width. Defaults: tiers 1, 3, 2; speeds walk, sprint, sprint (from
`GunplayConfig.Range.MovingDummies` + the strafe dummy). Shoot from the firing line bay 6 or the
yard's own short line at z -244 (painted).

**Height towers (Z5)**, group "Lane" (they follow the lane settings): scaffold towers at x -96:
25 m (z -315.7, top y 12), 50 m (z -391.4, y 24), 100 m (z -542.8, y 36). Each top is a 6×6
grated deck with railing; the dummy stands on it; a mantlet behind. **Player tower** at x -96,
z -246: 24-high deck reached by stairs (`WorldKit.ramp` ≤ 35°) to practise shooting **down**;
**low pit** at x -96, z -330.8 (30 m): an 8-deep concrete pit 14×14 with one lane dummy inside,
visible from the tower and the line (practise shooting into low ground).

**Long field (Z3)**: Terrain ground (`Ground`, `Rock`, slight rolling, max ±3 studs), two berm
platforms of concrete + sandbags: 250 m (z -997, x -40..40, top y 10) and 300 m (z -1148,
x -50..50, top y 20); each carries 3 large silhouettes (3×8, tagged targets, zones Head/Body);
backstop cliff z -1160..-1200 Terrain Rock 60 high, full width x -170..170.

**Perimeter (Z6)**: Terrain berms x ±130..±170 rising 18-30 studs (Rock on top, Ground on the
slope), so the horizon is landform, not sky. Dress the inner foot of the berms every ~80 studs
with one of: `WorldKit.container`, sandbag wall, `WorldKit.barrier`, `WorldKit.floodMast`,
cable drums. Directorate signage (olive panel, black stencil) at the gate, shed and yard:
"DIRECTORATE PROVING YARD 4", "LIVE FIRE — LANES 1-6", "EYES AND EARS". Original text only.

### 6.5 Look (art rules, follow visual-art-pass section 3.2)

- Palette: concrete greys (L\* 35-55), galvanised steel, sandbag khaki (C\* ≤ 15), Directorate
  olive (85, 92, 70) on signage only. Accents ≤ 5 % of the frame: hazard orange on mantlet tops,
  rail ends and dummy target marks; tier colours on dummies only.
- No neon on surfaces. Only lamp tubes and console screens emit.
- Outdoors uses the `Frontier` preset as is. Add a `Shed` lighting profile
  (`LightingZones.Profiles.Shed`): ExposureOffset 0.15, Ambient (70,72,76),
  EnvironmentDiffuseScale 0.55, EnvironmentSpecularScale 0.7, Bloom {0.35, 20, 1.6},
  Contrast 0.12, Saturation -0.05, TintColor (252,250,246), PrioritizeLightingQuality false.
  It only softens the open shed; the outdoors stays outdoor.
- Wear: dark contact strips (0.4 high, colour (40,40,40), 50 % transparent) where walls meet
  floor; rust streak decal-parts under mantlets; scuff band along the firing line.
- `WorldKit.limitShadows(rangeModel, 48)` after building.
- Part budget: ≤ 2,500 parts total (structure ≤ 1,600, detail ≤ 700, targets ≤ 200). The
  builder reports the real count in docs/RANGE.md.

### 6.6 Streaming and models

```
Workspace
  DriftlineProvingYard        (Model, Default streaming)   structure + detail
  DriftlineRangeTargets       (Model, Persistent)          plates, carriages, long silhouettes, rails (≤ 200 parts)
  DriftlineRangeDummies       (Folder)                     each dummy = Model, ModelStreamingMode Atomic
  DriftlineFiringRange        (Folder, legacy)             only when Range.UseProvingYard = false
```

`DriftlineProvingYard` gets attribute `RangeOrigin` (CFrame at F centre) for PhotoCams.

---

## 7. Design: data, state machine, server/client split

### 7.1 Dummies (FR-B)

Each dummy: R15 rig built as today (`CreateHumanoidModelFromDescription`), then
`TrainingFrame.dress(model, tier)`, `GunplayServer.registerCharacter(model, tier)`,
`SetNetworkOwner(nil)`, tags `DriftlineRangeDummy` + `DriftlineTarget` (abilities treat it as an
enemy, as TestRange dummies), attributes:

| Attribute | Type | Meaning |
|---|---|---|
| `DriftlineDummy` | bool | existing |
| `RangeGroup` | string | "Lane", "Yard" or "Coil" |
| `RangeDistance` | number | metres from F (debug overlay only) |
| `ShieldTier` / `Shield` / `MaxShield` | number | existing Combat attributes |
| `RangeDown` | bool | true while knocked (client fades it, bars hide) |

**DummyBrain** (pure, testable) holds per-dummy movement state and returns a move direction:

```
modes:   Still | Strafe | Random
speed:   Walk (12) | Run (20) | Random (each segment picks 12 or 20)
intervals: Fixed (segment = width / speed) | Random (0.45-1.3 s, today's ADAD feel)
state: { offset, dir, speed, segmentEndsAt, rngState }
step(state, settings, width, t, dt, rng) -> (dir: -1|0|1, speed)
```

- `Still`: dir 0. `Strafe`: alternates dir at segment end or at the edge of its width.
  `Random`: like Strafe, but each segment may also be a pause (30 % chance, 0.3-0.8 s) and
  speed re-rolls per segment (that is the reference "random movement": speed changes at random
  intervals).
- Edges: if `|offset| > width/2`, dir points back to centre (today's rule).
- Seeded `Random` per dummy (seed = dummy index) so tests are deterministic.

**Groups:** Lane dummies (main lanes, towers, pit) default `Still`; Yard dummies default `Strafe`
with their own widths/speeds. Lane dummies strafe across 10 studs when the Lane mode is not Still
(they stand on pads; width from `RangeConfig.LaneStrafeWidth`).

**Down and respawn:** keep today's rules (Health 0 → `RangeDown = true`, transparent 0.75,
respawn after `RangeConfig.Dummies.RespawnTime` = 2 s; refill after `RegenDelay` 3 s of no
damage). Setting `Respawn = Off` keeps knocked dummies down until "Reset dummies" is pressed.

**TTK** (time to kill): per dummy, `firstHitAt` and `firstHitBy` when it takes damage at full
shield+health; on knock, if the knocking attacker equals `firstHitBy`, the server fires
`RangeNet.Remotes.RangeEvent` to that player: `{ kind = "Knock", ttk = s, tier = n,
distance = m, damage = total }`. No billboard on the dummy any more.

**Bars:** server creates none. `DummyBars` (client) shows a slim bar over a dummy's head only
when (a) the local player damaged it in the last `BarsShowSeconds` = 4 s, or (b) the debug
overlay is on. Style: HudStyle shield cells (25 points per cell, tier colour) above a white
health bar, 60×8 px at 25 m, `MaxDistance` 300, `AlwaysOnTop = false`. This matches the
reference's enemy bars appearing on hit and removes the "everything floats" look.

### 7.2 TrainingFrame (FR-B, ex art-pass T4)

`TrainingFrame.dress(model: Model, tier: number)`:

1. If `ReplicatedStorage.DriftlineAssets.Characters.Kestrel` exists: `HeroArmor.apply(model,
   "Kestrel")`, then recolour armor parts: Armor (0.35,0.36,0.38) frame grey; Sleeve/suit
   (0.10,0.10,0.11); Head visor and chest plate **tier colour** (from `GunplayConfig.ShieldTiers`,
   desaturated 20 %; tier 0 = hazard orange (0.80,0.35,0.08)). If `HeroArmor.apply` needs a
   player or attribute it doesn't have, report instead of patching it.
2. Fallback (no import): body colours matte grey (92,94,98), limbs dark (44,46,50), material via
   `MaterialLibrary.apply(part, "PaintedPanel")`, **remove the face decal and any accessories**,
   add welded non-colliding massless parts: chest plate 1.6×1.2×0.15 in tier colour, a visor bar
   0.9×0.25×0.1 on the head front in tier colour, orange target ring decal-part on the chest
   (Ø0.6, 0.05 thick). All added parts: `CanCollide/CanQuery/CanTouch = false`, `Massless`.
3. Never change body part sizes, CFrames, CanCollide or CanQuery; never touch the `Hitboxes`
   folder. Re-dressing on tier change only recolours (`TrainingFrame.setTier(model, tier)`).
4. Used by `RangeDummies`, `TestRange`, `Match/Dummies`.

### 7.3 Settings, range leader, remotes (FR-C)

`RangeSettings` schema (pure):

| Key | Values | Default | Scope |
|---|---|---|---|
| `LaneMode` | Still, Strafe, Random | Still | shared (leader) |
| `YardMode` | Still, Strafe, Random | Strafe | shared |
| `StrafeSpeed` | Walk, Run, Random | Run | shared |
| `Intervals` | Fixed, Random | Random | shared |
| `LaneTier` | Preset, 0..5 | Preset (= per-dummy defaults) | shared |
| `YardTier` | Preset, 0..5 | Preset | shared |
| `Respawn` | On, Off | On | shared |
| `TargetSpeed` | Off, Slow, Fast, Random | Slow | shared |
| `InfiniteAmmo` | On, Off | On | shared |
| `HitMarkers` | On, Off | On | personal (target flashes + plate numbers) |
| `DynamicStats` | On, Off | On | personal |
| `DebugOverlay` | On, Off | Off | personal, **Studio or DriftlineDeveloper only** |

Shared state lives as attributes on `ReplicatedStorage.DriftlineRange` (Folder, created by the
server), one attribute per key (`Range_LaneMode` ...), plus `Range_Leader` (UserId, 0 = none).
Personal settings are `DL_Range*` attributes on the LocalPlayer (like other DL_* settings).

**Range leader:** the first player whose character enters the range bounds
(`RangeLayout.Bounds`); when they leave the range bounds for more than 20 s or leave the game,
the next player in the range (earliest entry) becomes leader. In Studio solo that is you. A
"Take lead" button appears for others only when the leader has been outside the range for 20 s
(automatic, no vote). Non-leaders see shared settings read-only with "Set by <DisplayName>".

**Remotes** (`ReplicatedStorage.DriftlineRange.Remotes`, through `Security/RemoteGuard`, added
to the table in `docs/NETWORK_SECURITY.md`):

| Remote | Dir | Args | Server checks |
|---|---|---|---|
| `RangeSet` | C→S | key: string, value: string | key in schema and shared; value in that key's set (`isOneOf`); sender is leader; sender's character inside `RangeLayout.Bounds`; player attr `MatchAlive` ~= true; limiter 8 / s, burst 12 |
| `RangeAction` | C→S | action: "ResetDummies" \| "TakeLead" | same checks; ResetDummies leader only, limiter 1 / s |
| `RangeEvent` | S→C | table (Knock / LeaderChanged / Notice) | – |

All values are strings (enum names) so validation is a table lookup; no numbers from the client.

### 7.4 Console UI (FR-C)

- Opens with **K** (gamepad **DPadLeft**) while inside the range bounds, or the "Range settings"
  prompt on the range console. Closes with K/Esc/B. Frees the mouse (Modal button, like the N
  bench).
- Layout: HudStyle panel 420×520 px at screen centre-left; header "RANGE CONTROL" + leader line;
  three sections with segmented buttons (one row per key):
  **DUMMIES** (Lane movement, Yard movement, Strafe speed, Intervals, Lane shield, Yard shield,
  Respawn, [Reset dummies]), **TARGETS** (Target speed, Hit markers), **YOU** (Infinite ammo,
  Dynamic stats, [Reset stats], Debug overlay (only shown when allowed)).
- Shield buttons show the tier colour swatch and capacity ("Purple 100"). No tooltips needed.
- Changes apply instantly (server echo through attributes); a small toast in the feed:
  "Dummies: Strafe · Run" for everyone in the range.

### 7.5 Dynamic stats (FR-C)

`RangeStats` (pure) accumulates from client events: shots (WeaponEvents `Fire`, pellets count),
hits and headshots and damage from `HitConfirmed` (server-confirmed only, as the bench does
today), last TTK from `RangeEvent Knock`. Accuracy = hits / shots. The stats **strip**
(`RangeStatsStrip`) is a compact HudStyle row under the minimap area, top right:
`SHOTS 120 · HITS 84 · ACC 70% · HS 12% · DMG 1,260 · TTK 1.12 s`. Visible only inside range
bounds and only with `DL_RangeDynamicStats` on; fades to 40 % opacity 3 s after the last shot
(the reference "hides when you stop"). Reset: console button, and stats auto-reset when you
equip a different weapon (the reference resets after weapon changes). The N bench keeps
attachments and Studio debug; its accuracy block is removed (moved here).

### 7.6 Armory and range inventory mode (FR-D)

- **Range inventory mode:** when a player's character enters `RangeLayout.Bounds` and
  `MatchAlive ~= true`, the server calls `Inventory.activate(player, RangeConfig.Armory.StartKit)`
  (start kit = empty, like the reference you walk in empty-handed; configurable). Leaving the
  bounds for 3 s or dying (respawn in lobby) → `Inventory.deactivate(player)` → back to the
  plain loadout. The F6 debug match start deactivates everyone first (the match then activates
  match inventories as it does today). Never activate while `MatchAlive`.
- **Infinite ammo:** when `Range_InfiniteAmmo = On`, set `ledger.infiniteReserve = true` for
  every player in range mode (`GunplayServer.getLedger(player)`); Off → false (then ammo comes
  from ammo items, refilled by the crates). Re-apply after `Inventory.activate` (it rebuilds the
  ledger state) and on respawn. Verify in Studio that reserve shows ∞ in the weapon panel.
- **Racks/shelves:** each slot is a `LootRegistry.spawn(item, position)` floor item (real loot:
  same prompt, same pickup validation, pingable). `Armory` remembers slot → floor id; every
  `RangeConfig.Armory.RestockCheck` = 1 s, a slot whose item is gone (picked up) respawns after
  `RestockDelay` = 1.5 s. Items: Kestrel, Wisp, Breaker; AmmoLight ×(stack), AmmoShell
  ×(stack); Patch, FieldKit, Cell, Battery (full stacks); Armor1..5; Backpack1..3. Weapons and
  armor that a player drops in the shed despawn after 30 s (keeps the floor clean): mark them
  with attribute `RangeDrop` and clear with `LootRegistry.remove`. Cap floor items in the range at
  60.
- Floor items must not fall: positions are on the rack shelves (anchored shelf parts); if
  `LootRegistry.spawn` drops to ground via `groundBelow`, pass the exact shelf top position and
  report if the API snaps it anyway.
- **Legend console:** prompt "Change legend" → client fires a BindableEvent
  `ReplicatedStorage.DriftlineRange.OpenMenu` with "Legends" → `Menu:open("Legends")`. (Add a tiny
  listener in `MenuMain.client` or wherever the Menu instance lives; report if the Menu instance
  is not reachable.) Swapping legend in range keeps inventory (reference behaviour since S16):
  verify `setLegend` does not reset the character; if it does, re-apply the range kit.
- **Armory bench console:** prompt "Attachments" → opens the N bench (`TrainingPanel`), same path
  as pressing N.

### 7.7 Targets (FR-E)

- **Plates and silhouettes** (static) and **carriages** (moving) are parts tagged
  `DriftlineRangeTarget` in the Persistent `DriftlineRangeTargets` model, **anchored, CanQuery
  true, in the world collision group**, so the client bullet raycast hits them like a wall.
- Hook: in `Projectiles`, where a bullet result is not a hitbox and `_effects:impact` runs, also
  check `result.Instance:HasTag("DriftlineRangeTarget")` (or its parent) and fire
  `WeaponEvents.fire("RangeTargetHit", { part, position, weaponId, distance, zone })`.
  One additive `if`, no behaviour change for anything else.
- `RangeTargets` (client) listens: flashes the hit part (head = gold (255,200,60), body = red
  (230,70,60), 0.25 s Highlight or colour lerp on a child "Face" part), plays a short steel ping
  (existing SoundLibrary impact metal cue if present; report if not), and shows a **floating
  damage number** using the same style as `GunplayHud` (call its existing function if it can be
  reached; otherwise draw a TextLabel in a BillboardGui with the same font/size). Damage =
  `Ballistics.damageFor(weapon, zone, distance)` (pure; head multiplier included; pass distance in the same unit GunplayServer passes at its call site, l.~498, not metres). Miss feedback
  = the normal impact effect on the mantlet/ground (grey dust), matching "grey = miss".
- **Purely cosmetic and client-side:** the server never hears about plate hits. Stats count plate
  shots as shots, not hits (only server-confirmed dummy hits count as hits; the reference's
  stats track hits on targets too, but we keep hits trustworthy; note in docs).
- **Carriage motion** (`TargetMath.carriageX(seed, t, speed, width)`): deterministic from
  `Workspace:GetServerTimeNow()`, so all clients see the same position without replication.
  Server never moves them. Client moves the anchored carriage parts with `PivotTo` each
  RenderStepped **only while within 400 studs**. Speeds: Slow 12 studs/s, Fast 20, Random
  (segment speed 12 or 20). Reversal at random intervals 0.45-1.3 s from a seeded hash of the
  segment index (deterministic, test it). `TargetSpeed = Off` parks them at x = 0.

### 7.8 Debug overlay (FR-C)

`RangeDebug` (client) builds, only when `DL_RangeDebugOverlay` is on: the old distance/tier
labels per dummy ("25 m · White 50"), group/mode label, and the server TTK per dummy, plus
range bounds outline. All BillboardGuis made **client-side** and destroyed when off. Default
off. Allowed for Studio, the place owner and `DriftlineDeveloper` players (same rule as the F3
overlay in `HudConfig.Debug`).

---

## 8. Tuning (`src/shared/Range/RangeConfig.luau`)

```lua
RangeConfig.Enabled = true
RangeConfig.Keys = { Console = Enum.KeyCode.K, ConsolePad = Enum.KeyCode.DPadLeft }
RangeConfig.Leader = { AwaySeconds = 20 }
RangeConfig.Dummies = {
	RespawnTime = 2, RegenDelay = 3,          -- from GunplayConfig.Range today
	WalkSpeed = 12, RunSpeed = 20,
	LaneStrafeWidth = 10,
	RandomSegment = { Min = 0.45, Max = 1.3 },
	RandomPauseChance = 0.3, RandomPause = { Min = 0.3, Max = 0.8 },
	BarsShowSeconds = 4, BarsMaxDistance = 300,
}
RangeConfig.Targets = {
	SlowSpeed = 12, FastSpeed = 20, RailHalfWidth = 56,
	FlashSeconds = 0.25, ActiveDistance = 400,
	HeadColor = Color3.fromRGB(255, 200, 60), BodyColor = Color3.fromRGB(230, 70, 60),
}
RangeConfig.Armory = {
	StartKit = {}, RestockCheck = 1, RestockDelay = 1.5,
	DropDespawn = 30, MaxFloorItems = 60, LeaveGrace = 3,
}
RangeConfig.Stats = { FadeAfter = 3, FadeTo = 0.4, ResetOnWeaponChange = true }
RangeConfig.SpawnPad = { Position = Vector3.new(0, 0.2, -24), Entry = CFrame.lookAt(Vector3.new(0, 3, -206), Vector3.new(0, 3, -300)), Debounce = 1 }
```

Distances/positions live in `RangeLayout` (section 6), not here.

---

## 9. Security, UI, audio, VFX hooks

### 9.1 Security and exploit cases

| Case | Defence |
|---|---|
| Client spams settings | RemoteGuard limiter; enum-only values; leader-only |
| Non-leader changes shared settings | server checks `Range_Leader == player.UserId` |
| Changing settings from outside the range or during a match | bounds check + `MatchAlive` check |
| Using range inventory/infinite ammo in a match | range mode only when `MatchAlive ~= true`; match start deactivates; `InfiniteAmmo` only touches ledgers of players in range mode |
| Taking range loot into a match | match start (`MatchService` already rebuilds inventories with `EnabledInMatches`) — verify `Inventory.activate(player, {})` at match start clears range items; add a test |
| Fake plate hits | plates are cosmetic, never reach the server |
| Fake dummy hits | dummies use the normal GunplayServer hit validation |
| Teleport pad abuse | server-side touch, debounce, fixed destination |
| Live servers | range is a normal lobby feature (not Studio-only); only DebugOverlay and `DriftlineRangeSpawn` are Studio/developer-gated |

### 9.2 UI

- Console, stats strip, bars in HudStyle (same fonts, colours, panel style as the HUD).
- Personal setting `DL_DamageNumbers` ("Stacked" / "Per hit" / "Off") in the Settings menu
  **only if** GunplayHud does not already have an equivalent switch (it has
  `GunplayConfig.Feedback.StackDamageNumbers`; wire the setting to it). The reference game offers
  stacked vs floating damage numbers as a user setting (medium confidence, from memory of its
  settings menu; treat as a nice-to-have, skip if it grows the PR).
- Prompts use the existing `Hud/Prompts` style.

### 9.3 Audio and VFX

- Plate hit: metal ping (`SoundLibrary` impact-metal cue; report if missing, audio thread adds
  it). Carriage: low rail rumble loop near it (`DriftlineAudioSource` attribute with Cue
  "RailRumble" if the audio system supports it; otherwise skip).
- Dummy knock: existing hitmarker/elimination feedback (GunplayHud) is enough; add a short grey
  "power-down" flicker on the frame's tier parts (client, 0.3 s).
- Ambient: tag the yard for the "Exterior wind" ambience zone if the audio system has one.

---

## 10. Acceptance criteria

Judged by the person's Studio screenshots (photo mode `=` cams, section 11.3) and metrics.

**Function**
1. Spawn → turn around → walk the road → shed: under 10 s sprinting; pad teleports to the entry
   with no streaming pause longer than 1 s.
2. No BillboardGui or floating text in the range by default. `#DriftlineProvingYard:GetDescendants()
   of BillboardGui == 0`; dummy bars appear only after you hit a dummy and vanish 4 s later.
3. Every weapon, ammo type with a weapon, heal, shield item, armor tier 1-5, backpack 1-3 is
   pickable in the shed and restocks within 3 s.
4. Range console changes dummy movement/speed/shield/respawn for everyone in the range, live,
   only for the leader; non-leaders see read-only state.
5. Lane dummies at 10/25/50/75/100 m and on towers/pit; yard dummies strafe at walk/run with
   random direction changes; Random mode visibly changes speed and pauses.
6. Plates and carriages flash gold on head, red on body, and show a damage number; carriages
   move identically on two clients (check with Studio "2 players" test).
7. Stats strip counts shots/hits/accuracy/headshots/damage, shows TTK after a knock, resets.
8. Infinite ammo On: reserve ∞; Off: ammo from crates.
9. F6 debug match from the range works: inventory is a fresh match inventory, no range items.
   F7 returns to lobby; walking into the range again re-enters range mode.
10. Coil Station dummies still spawn (S13 in COMBAT_TEST_MATRIX) and look like training frames.

**Look (metrics, `tools/art/screenshot_metrics.py`, photo-mode cams, HUD hidden, region `full`)**

| Cam | Today (equiv.) | Target |
|---|---|---|
| `yard_firing_line` (from bay 3, eye height, looking downrange) | mid_flat 80 %, chroma 19.7 | mid_flat_share ≤ 60 %, chroma_mean ≤ 14, dark_share 8-25 %, loud_share ≤ 6 %, sky ≤ 35 % of the frame |
| `yard_shed` (inside the shed, looking at the racks) | n/a | L_p50 30-50, dark_share 15-40 %, bright_share ≤ 12 %, chroma_mean ≤ 14 |
| `yard_gate` (approach road, gate + shed) | n/a | chroma_mean ≤ 14, loud_share ≤ 5 % |
| `yard_overview` (high, from the player tower) | n/a | no floating text; landform horizon on both sides |

"Sky ≤ 35 %": count pixels in the top half with L\* > 60 and hue 180-260 (builder adds an optional
`--sky` flag to the metrics script in FR-F).

**Performance:** in the shed and on the firing line, the person's PC on High: ≥ 60 FPS
(Studio Play, F3 overlay); part count ≤ 2,500; ≤ 8 shadowed lights in view.

---

## 11. Tests

### 11.1 Lune (`tests/specs/Range.spec.luau`)

- RangeLayout: every zone box misses every forbidden area; distances match `Meter`; firing line
  z; all dummy and target positions inside their zones; shed walkway free of items.
- DummyBrain: Still never moves; Strafe reverses at edges and never leaves width/2 + 0.5;
  Random pauses and changes speed; same seed → same sequence; speeds only 12/20.
- RangeSettings: defaults valid; every non-enum value refused; personal keys refused by the
  shared setter; leader rules (first in, hand-over after 20 s away, leave game).
- RangeStats: accuracy maths, reset, weapon-change reset, pellets count as shots.
- TargetMath: carriage x within ±RailHalfWidth for 10,000 samples; deterministic for a given t;
  Off parks at 0; damage for head/body at 25/100 m equals `Ballistics.damageFor`.
- TrainingFrame: dressing (fallback path) keeps body part sizes, CFrames, CanCollide, CanQuery;
  adds only non-colliding massless parts; no face decal left.
- Armory: restock schedule (pure part): picked slot returns after RestockDelay; cap respected.

### 11.2 Static/CI

StyLua (run twice on new files), Selene (warnings fail; use `UDim2.fromOffset/fromScale`),
Rojo build, Lune, luau-lsp static check. All green before merge.

### 11.3 Studio checklist for the person (Dutch in the docs/RANGE.md copy)

1. Play. Turn around, walk to the gate. Screenshot `=` cams `yard_gate`, `yard_shed`,
   `yard_firing_line`, `yard_overview` (photo mode hides the HUD).
2. In the shed, pick up a gun from a rack (F), armor, a battery. Use the battery.
3. Press K. Set Lane movement = Strafe, speed = Run, Lane shield = Red. Watch the lanes.
4. Shoot a plate at 50 m: gold on the head disc, red on the body, a number appears.
5. Knock a lane dummy: TTK appears in the strip. Reset stats.
6. Turn Infinite ammo off; reload until reserve runs out; take ammo from the crate.
7. Legend console → swap legend; inventory stays.
8. F6: match starts; check that the range kit is gone. F7 back.
9. Coil Station pad: dummies there are grey training frames.
10. Send the 4 screenshots in the project; we run the metrics.

---

## 12. Task breakdown and build prompts (paste into Sonnet builder threads)

Every prompt assumes: repo `gamebrentnl-sys/Driftline`, read this spec fully first, follow
`docs/specs/README.md` shared rules, original content only, CI green, merge into `main` when green,
report deviations instead of guessing, update `docs/tracking/ARCHITECTURE.md` (layout table and
subsystems), `CHANGELOG.md`, `MASTER_BACKLOG.md` rows, and add or extend `docs/RANGE.md`.
Reply to the person in Dutch.

**FR-A · Layout + environment**

> Build task FR-A of `docs/specs/firing-range.md` (sections 5, 6, 6.1-6.6). Create
> `src/shared/Range/RangeLayout.luau` (pure, all coordinates, zones, Bounds, ForbiddenAreas),
> `src/shared/Range/RangeConfig.luau` (section 8 values you need now), `src/server/Range/RangeKit.luau`
> (gantry, mantlet, sandbag wall, rack, shelf, armor stand, console shell, plate stand, rail,
> scaffold tower, fence) on top of WorldKit/SciFiKit/MaterialLibrary without changing their
> signatures, and `src/server/Range/RangeBuilder.luau` that builds Z0-Z6 into
> `Workspace.DriftlineProvingYard` (Default streaming, attribute RangeOrigin) and the empty target
> stands/rails into Persistent `DriftlineRangeTargets` (no client logic yet). Terrain berms,
> long-field ground and backstop cliff with FillBlock/FillWedge (never Terrain:Clear). Add the
> `Shed` lighting profile and zone. Add `GunplayConfig.Range.UseProvingYard = true`; make
> `FiringRange.build` call RangeBuilder when true and delete the old floor, distance lines,
> labels and backstops from that path (dummies stay where FiringRange puts them until FR-B; move
> their positions to RangeLayout lane positions now). Add the "PROVING YARD" pad at (0,0.2,-24)
> with RequestStreamAroundAsync teleport, and the Studio attribute DriftlineRangeSpawn. Set
> Greybox runway label MaxDistance to 120. Lune: layout overlap and distance tests. Report the
> part count. Do not touch dummies' look, loot, UI or Projectiles.

**FR-B · Training frames + dummy behaviour**

> Build task FR-B of `docs/specs/firing-range.md` (sections 7.1, 7.2). Create
> `src/shared/Characters/TrainingFrame.luau` (dress, setTier; this is visual-art-pass T4, mark T4
> done in that spec's table), `src/shared/Range/DummyBrain.luau` (pure), and
> `src/server/Range/RangeDummies.luau` that spawns lane/yard/tower/pit dummies from RangeLayout
> as Atomic models in `Workspace.DriftlineRangeDummies`, steps them with DummyBrain, keeps
> respawn/regen rules, computes TTK per attacker and sends `RangeEvent Knock` to the shooter
> (create `src/shared/Range/RangeNet.luau` and the remote folder). Move Coil Station dummies to
> RangeDummies (group "Coil", same positions from GunplayConfig.Range) keeping
> `FiringRange.buildCoilStation` as the entry. Remove all server-made BillboardGuis (bars, TTK,
> labels). Add `src/client/Range/DummyBars.luau` (bars on recent local damage only) and a
> minimal `src/client/RangeMain.client.luau`. Dress `Abilities/TestRange` and `Match/Dummies`
> with TrainingFrame (one call each). Until FR-C exists, read settings from RangeSettings
> defaults. Lune: DummyBrain and TrainingFrame tests. Do not change Combat, Hitboxes,
> DownedService or HeroArmor; report if you need to.

**FR-C · Range console, leader, stats, debug overlay**

> Build task FR-C of `docs/specs/firing-range.md` (sections 7.3-7.5, 7.8, 9.1-9.2). Create
> `src/shared/Range/RangeSettings.luau` and `RangeStats.luau` (pure),
> `src/server/Range/RangeService.luau` (+ `src/server/RangeMain.server.luau`): state attributes
> on `ReplicatedStorage.DriftlineRange`, leader election, `RangeSet`/`RangeAction` remotes
> through Security/RemoteGuard (add them to docs/NETWORK_SECURITY.md), applying settings to
> RangeDummies. Client: `RangeConsole.luau` (K / DPadLeft / console prompt, HudStyle, section
> 7.4 layout), `RangeStatsStrip.luau`, `RangeDebug.luau` (legacy labels client-side, default
> off, Studio/owner/DriftlineDeveloper only). Move the accuracy block out of
> `Gunplay/TrainingPanel` into the strip (bench keeps attachments and Studio debug). Wire
> `DL_DamageNumbers` only if it's small. Lune: settings validation, leader rules, stats maths.
> Do not touch Projectiles or loot.

**FR-D · Armory and range inventory mode**

> Build task FR-D of `docs/specs/firing-range.md` (section 7.6, 9.1). Create
> `src/server/Range/Armory.luau`: racks/shelves/stands/hooks as `LootRegistry.spawn` floor items
> at RangeLayout.Armory positions, restock, drop despawn, cap. In RangeService add range
> inventory mode (activate on entering bounds when MatchAlive ~= true, deactivate after leaving
> 3 s, on death, and before the F6 debug match starts) and the InfiniteAmmo setting via
> `ledger.infiniteReserve`. Legend console prompt → BindableEvent → `Menu:open("Legends")`;
> bench console prompt → open the N bench. Verify legend swap keeps the inventory. Add a test
> that a match start leaves no range items. Use Loot/Inventory/GunplayServer APIs as they are;
> report anything they can't do instead of rewriting them.

**FR-E · Targets**

> Build task FR-E of `docs/specs/firing-range.md` (sections 6.3, 6.4, 7.7). Create
> `src/shared/Range/TargetMath.luau` (pure: deterministic carriage position from server time,
> plate damage via Ballistics.damageFor) and `src/client/Range/RangeTargets.luau` (carriage
> motion within 400 studs, hit flashes gold/red, damage numbers in GunplayHud style, metal ping).
> Add the one additive hook in `Gunplay/Projectiles.luau` that fires
> `WeaponEvents "RangeTargetHit"` for parts tagged DriftlineRangeTarget (document the event in
> WeaponEvents' header). Fill the plate stands, carriages and long-field silhouettes in
> `DriftlineRangeTargets` with tags/attributes. Read TargetSpeed / HitMarkers from the
> DriftlineRange attributes if FR-C is merged, else use defaults. Lune: TargetMath tests. Plates
> stay client-only cosmetic; the server must not learn about them.

**FR-F · Photo cams, metrics, docs**

> Build task FR-F of `docs/specs/firing-range.md` (sections 10, 11.3). Add PhotoCams set
> `ProvingYard` (origin `DriftlineProvingYard.RangeOrigin`) with cams yard_firing_line, yard_shed,
> yard_gate, yard_overview; add an optional `--sky` share to `tools/art/screenshot_metrics.py`;
> finish `docs/RANGE.md` (what exists, keys, settings, Studio checklist in Dutch), add the
> checklist to `docs/qa/STUDIO_TEST_CHECKLIST.md` and S15-S20 rows to
> `docs/COMBAT_TEST_MATRIX.md`; update ARCHITECTURE layout table (Proving Yard bounds) and
> MASTER_BACKLOG. Then delete the legacy range path if `UseProvingYard` has been true since FR-A
> and nothing references the old functions.

---

## 13. Findings and follow-ups (not in this spec's PRs)

| # | Finding | Owner |
|---|---|---|
| F1 | "SQUADS LEFT / ALIVE" chips show in the lobby (screenshot) | HUD |
| F2 | Kestrel AR is still saturated blue/yellow in the screenshot (art-pass T7 not built yet) | weapons |
| F3 | Hand models and characters need their own Apex-quality pass (person's message 2026-12-13) | characters/weapons threads, new spec |
| F4 | Full Combat dummies (shoot back, difficulty) | later range spec v2 |
| F5 | Close-quarters house with doors/windows, duel pit, friendly fire | range v2 |
| F6 | Agility course with ziplines | after map P0-B (movement) |
| F7 | Crouching dummies | after stance-matched hitboxes |
| F8 | Ultimate charge station in the shed | when ult-charge items exist |

---

## Sources

[wiki]: https://apexlegends.wiki.gg/wiki/Firing_Range
[ea17]: https://www.ea.com/technology/news/arsenal-season-game-updates
[ci]: https://charlieintel.com/all-major-apex-legends-firing-range-changes-in-season-16/226654
[gj]: https://gamerjournalist.com/all-firing-range-changes-in-apex-legends-season-16-revelry/
[dx17]: https://dexerto.com/apex-legends/apex-legends-firing-range-gets-massive-overhaul-in-season-17-with-new-map-1v1-pit-movement-practice-2128703
[si]: https://www.si.com/esports/apex-legends/new-and-improved-firing-range-in-apex-legends
[egg]: https://esports.gg/news/apex-legends/apex-legends-releases-new-firing-range-walkthrough-with-raynday-gaming/
[ahz]: https://apexherozone.com/posts/master-your-aim-the-ultimate-2026-apex-legends-firing-range-guide/
[rbx-stream]: https://create.roblox.com/docs/workspace/streaming
[rbx-rsa]: https://create.roblox.com/docs/reference/engine/classes/Player#RequestStreamAroundAsync

- Apex Legends Wiki (wiki.gg), Firing Range: history, features, S17 layout, challenges. [wiki]
- EA, Arsenal season game updates (official S17 range text). [ea17]
- Charlie Intel, Season 16 range changes. [ci]
- Gamer Journalist, Season 16 range changes (movement modes, hit marker colours, stats). [gj]
- Dexerto, Season 17 overhaul. [dx17] · Sports Illustrated, new range. [si] · esports.gg walkthrough. [egg]
- ApexHeroZone 2026 range guide (settings names, range leader; third-party, medium confidence). [ahz]
- Roblox Creator Docs: instance streaming; Player.RequestStreamAroundAsync. [rbx-stream] [rbx-rsa]
