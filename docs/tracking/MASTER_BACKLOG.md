# Master backlog

One deduplicated backlog built from every brief the person sent on 2026-12-13 (graphics overhaul,
overnight directive, hero roster, weapon arsenal, world design ×2, movement presentation, interface,
asset pipeline, character production, gunplay engineering, audio, networking/security, frontend and
cinematics, and the final integration directive). Where two briefs asked for the same thing, the item
below keeps the strictest acceptance criteria of both.

The vertical slice is the gate for everything else: see [VERTICAL_SLICE.md](VERTICAL_SLICE.md).
Nothing in P2/P3 should take time away from a P0/P1 item that is not done.

Owned by the integration thread. Each owner thread updates its own rows; the integration thread
re-checks them against `main`. Last full re-scan: **2026-12-13 07:10 (Amsterdam)**, `main` at `446df39` (PR 49). CI on `main`: green (unit, security, static analysis, interior smoke test).

## Status labels

| Label | Means |
|---|---|
| Planned | Not started |
| In progress | A thread is working on it (branch or open PR) |
| Implemented | Code/assets exist on a branch or open PR, not on `main` yet |
| Integrated | Merged into `main`; CI (StyLua, Selene, Rojo build) passed |
| Tested | Ran in Roblox Studio and behaved as described (person) **or** covered by an automated test that ran |
| Accepted | The person looked at it in Studio and approved it |
| Blocked | Can't continue; reason in [BLOCKERS.md](BLOCKERS.md) |

"Test" column: `none` · `CI` (format/lint/build only, says nothing about behaviour) · `unit` (automated
test ran) · `Studio` (person ran it) · `Studio ✓` (person approved).

Priority: **P0** = vertical slice blocker · **P1** = vertical slice quality · **P2** = expand after the
slice · **P3** = long-term backlog. Complexity S/M/L/XL. Risk L/M/H.

Owner threads: `integ` integration · `gfx` graphics overhaul · `world` world & locations · `weap`
weapons & viewmodels · `gun` gunplay · `char` heroes & characters · `hud` HUD/menu UI/settings ·
`front` main menu/cinematics/loading/branding · `audio` sound · `net` networking/security · `qa` QA &
regression · `person` needs the person (Studio import, approval, account action).

## Tool reality (checked 2026-12-13)

| Tool | Available to Claude? | Consequence |
|---|---|---|
| Git/GitHub, CI | Yes | All work lands as PRs; CI runs StyLua, Selene, Rojo build |
| Roblox Studio | **No** (cloud container) | Nothing can be play-tested by Claude. Every runtime claim is untested until the person plays it |
| Blender (bpy 5.0.1, Python) | Yes, headless; Cycles CPU renders work, Eevee/Workbench don't | Meshes + review renders can be generated; FBX exported to `assets/` |
| Texture generation | Python (procedural) only; no AI image service | Procedural PBR maps; no painted textures or concept paintings |
| Roblox asset upload / Open Cloud | **No** (needs the person's account and an API key; not authorized) | Every mesh/texture/sound needs a manual Studio import by the person |
| Audio generation | Python synthesis only; no licensed library | Synth/procedural sounds possible; recorded-quality audio is not |
| Unit tests for Luau | Not set up yet (QA thread owns this) | Only pure modules can be tested outside Studio |
| Person's PC (linked device) | Linked, but the person is asleep | Not used overnight |

---

## E0 · Foundation, baseline, integration

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| F-01 | Rojo + Rokit toolchain, CI (StyLua, Selene, Rojo build) | done (PR 1) | P0 | — | S/L | Integrated | CI | CI green on every PR |
| F-02 | Recoverable baseline before the overnight overhaul | gfx | P0 | — | S/L | Integrated | — | Baseline commit `817143b`; rollback steps in [HANDOFF.md](HANDOFF.md) |
| F-03 | Master backlog, project state, architecture, implementation log, blockers, handoff | integ | P0 | — | M/L | Integrated (kept updated) | — | Docs match `main`; nothing marked done that isn't |
| F-04 | Vertical slice gate defined and tracked | integ | P0 | F-03 | S/L | In progress | — | [VERTICAL_SLICE.md](VERTICAL_SLICE.md) has a checklist the person can tick in Studio |
| F-05 | Integration checks after each merge: overlapping world positions, shared services (Lighting, Camera, GUI), remote names | integ | P0 | — | M/M | In progress (re-scan 3 found no new overlaps or input conflicts) | — | No two systems build in the same space or fight over the same property |
| F-06 | Lookdev area overlapped the firing range lane (spheres, container, shelter stood between player and dummies) | integ | P0 | — | S/L | Integrated (PR 18) | CI | Lookdev moved to (190,0,-110), clear of the range |
| F-07 | Automated Luau tests for pure modules (MovementMath, RingMath, AbilityState, Ballistics, Spring) + CI job | qa | P1 | F-01 | M/M | Tested | unit (119 + 16 security, Lune in CI; PRs 17, 23, 30) | Tests run in CI and fail on a broken module |
| F-09 | In-game menu input leaked into gameplay: gamepad B closed the menu **and** crouched; clicks beside the menu window could fire | integ (movement), gun (firing) | P1 | H-04 | S/L | Integrated (movement PR 35, gunplay PR 29) | CI | With the menu open nothing moves, crouches or fires |
| F-08 | Single Studio import checklist (every manual step in one place) | gfx | P0 | — | S/L | Integrated | — | `docs/ASSET_IMPORT.md` lists every import in order |

## E1 · Rendering foundation (gfx)

Tools: Luau only. Assets: none. Sources: graphics brief §6–12, §40, §48.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| R-01 | Lighting presets as data + applier (Canyon, Glacier, Coast) | gfx | P0 | — | M/L | Accepted | Studio ✓ | Person approved the look (2026-12-13) |
| R-02 | "Frontier" outdoor preset: stronger contrast, less pastel (bug B2) | gfx | P0 | R-01 | S/M | Integrated | CI | Lit vs shadow clearly separated; no washed-out pastel |
| R-03 | Interior lighting zones (blend Lighting when entering interiors) | gfx | P0 | R-01 | M/M | Integrated | CI | No pop when walking through a door; interiors darker with motivated light |
| R-04 | Five graphics presets Low/Medium/High/Ultra/Cinematic, controlling only game-owned extras; FPS watchdog | gfx | P0 | R-01 | M/M | Integrated | CI | Same competitive info on every preset; respects the engine's own quality slider |
| R-05 | Shadow/contact darkening standards (geometry-based AO tricks, no fake APIs) | gfx | P1 | R-03 | M/M | Integrated partly (PR 39: ShadowBudget per preset, Low 0 → Cinematic 40 shadowed lights; PR 43: per-area bloom) | CI | Corners and intersections read darker in the benchmark interior |
| R-06 | Atmospheric effects (dust motes, light shafts, haze) scaled by preset | gfx | P1 | R-04 | M/L | Planned | none | Visible on High+, absent on Low, no readability loss |
| R-07 | Sky/outdoor: custom sky needs uploaded images | person | P2 | — | S/L | Blocked | — | See BLOCKERS X-01 |

## E2 · Materials and asset pipeline (gfx)

Tools: Blender bpy, Python. Assets: procedural textures, FBX. Sources: graphics brief §14–18, asset pipeline brief §1–10.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| M-01 | Shared Blender helper library (bevels, panels, pipes, fasteners, weighted normals, markers) | gfx | P0 | — | M/M | Integrated | — | `tools/blender/driftline_kit.py`; used by Kestrel build |
| M-02 | Asset registry: ID, version, category, source, export, import status, dependencies for every asset | gfx | P0 | M-01 | S/L | Integrated (`assets/registry.json`, PR 15) | — | One table covers every file in `assets/` |
| M-03 | PBR material library: 12 tileable sets (painted steel, brushed aluminium, tactical polymer, raw steel, concrete, rubber, tech fabric, carbon, glass, emissive, weathered metal, floor) | gfx | P0 | M-01 | L/M | Integrated (PR 15; `MaterialLibrary` falls back to built-in materials until imported) | unit | Base color without baked light; normal/roughness/metal maps; MaterialVariants named consistently |
| M-04 | Trim sheet (panel borders, seams, fasteners, vents, stripes, grooves) | gfx | P1 | M-03 | M/M | Planned | none | Kit meshes UV'd to the trim; seams visible in game |
| M-05 | Export validation script (scale, orientation, tri counts per mesh ≤ 20k, normals, materials) | gfx | P1 | M-01 | M/L | Planned | — | Script fails on a bad export; report saved per asset |
| M-06 | Review renders per asset (front/side/rear/¾, neutral + cool light, close-up) | gfx/weap/char | P1 | M-01 | S/L | Integrated (renders in `docs/renders/`, `assets/renders/weapons/`) | — | Renders committed next to each asset |
| M-07 | Collision separation: visual meshes CanCollide/CanQuery off, simple collision proxies | gfx/world | P0 | — | M/M | Planned | none | Decor never blocks slide, mantle, bullets, abilities |
| M-08 | Studio import of material library (FBX swatch + command-bar script) | person | P0 | M-03 | S/L | Blocked | — | Needs the person in Studio (X-02) |

## E3 · Benchmark environment and world (gfx → world)

Tools: Luau, Blender. Sources: graphics brief §13–22, world briefs ×2, asset queue #1–8.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| W-01 | Modular sci-fi interior kit (walls, floors, ceilings, doors, rails, pipes, lights) | gfx | P0 | — | L/M | Integrated | CI | Pieces snap on one grid; decor tagged for presets |
| W-02 | Coil Station interior POI (energy coils, catwalk, blue/orange light) | gfx | P0 | W-01 | L/M | Integrated | CI | Reachable from the blue pad behind spawn |
| W-03 | **Benchmark interior** (corridor, reactor chamber, observation windows, mechanical doors, detailed floor/ceiling) built from W-01 + M-03 meshes | gfx | P0 | W-01, M-03 | XL/H | Integrated (PR 25; shadowed lights cut 60 → 32; renders in `docs/renders/coil_station/`) | unit (Luau smoke test builds it headless) | Side-by-side with the reference: layered geometry, panel seams, contact darkening, motivated light, no flat empty walls. Slide/mantle/shoot work everywhere |
| W-04 | Kit as real Blender meshes (beveled, trim-sheet UVs) replacing part-built pieces | gfx | P1 | M-01, M-04 | XL/M | In progress (PR 39, 43, 46: Reactor, Crate, Console, DoorFrame, LightFixture, Vent, Tidewall machinery as Blender meshes with baked PBR; swapped in by `PropLibrary` once imported) | smoke test | Kit meshes ≤ budgets; same snap grid |
| W-05 | Hero energy reactor, mechanical doors, ventilation, machinery props | gfx | P1 | M-01 | L/M | Integrated (PR 39, 43, 46; import step F) | smoke test | Each passes the asset review (M-06) |
| W-06 | World bible (setting, climate, factions, corporations, architecture history) | world | P1 | — | M/L | Integrated (`docs/WORLD.md`, PR 33) | — | One doc; every location's purpose follows from it |
| W-07 | Tidewall: coastal flood-control facility, turbine landmark | world | P2 | W-03, W-06 | XL/H | Integrated (PR 33: built in the match arena with `WorldKit`; route validator probes in Studio) | unit (validator), not played | Keeps routes, cover and collisions; landmark readable from distance |
| W-08 | Old Observatory: dome, telescope, labs, mixed construction eras | world | P2 | W-03, W-06 | XL/H | Integrated (PR 42) | unit (validator), not played | As W-07 |
| W-09 | Glasshouse: glass research complex, restrained cyan/green | world | P2 | W-03, W-06 | XL/H | Integrated (PR 38) | unit (validator), not played | As W-07; limited transparent layers |
| W-10 | Distant scenery (mountains, towers, energy installations) with simplified geometry | world | P2 | — | M/M | Integrated (PR 45: distant scenery, Tidewall exterior polish, zone profiles) | CI | Adds depth; negligible cost on Low |
| W-11 | Signs instead of floating labels; POI tags | world | P2 | — | S/L | Integrated | CI | PR 13 |
| W-12 | Ten further location concepts (energy plant, ops centre, underground station, …) | world | P3 | W-06 | M/L | Planned | — | Concepts only; marked as not built |
| W-13 | Interactive cosmetics: automatic doors, fans, warning lights, elevators, terminals | world/gfx | P2 | W-03 | L/M | Planned | none | Purely cosmetic; no gameplay hazards |
| W-14 | **Map consolidation**: three separate test spaces exist (map slice at (2600,0,300), match arena at (0,0,9000) with Tidewall/Observatory/Glasshouse as block placeholders, Coil Station at (-1500,40,200)). Decide where real locations live | world + integ | P1 | — | M/M | Accepted (decision) | — | Decided 2026-12-13: real locations are built in the match arena at (0,0,9000); the map slice stays a test area |
| W-15 | Level-design validation per modified location (routes, slide/jump clearance, sightlines, cover, spawns, streaming, perf) | world/qa | P1 | W-07..09 | M/M | Planned | none | Checklist filled per location |

## E4 · Kestrel AR and first-person presentation (weap)

Tools: Blender, Luau. Sources: graphics brief §23–30, weapons brief, asset queue #9–10, movement presentation brief, gunplay brief §4–7.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| A-01 | Kestrel AR viewmodel + gloved arms (Blender, FBX, importer with placeholder fallback) | weap | P0 | M-01 | L/M | Tested | Studio | Imported by the person; shows in game |
| A-02 | Fix Kestrel look: body reads light steel-blue, gloves noisy white (bug B1) | weap | P0 | A-01 | M/M | Integrated (PR 41: Kestrel v2, deep blue / signal yellow / cyan, baked PBR; import step G) | smoke test | Dark polymer/graphite body, blue-yellow-cyan identity kept, gloves dark fabric |
| A-03 | Kestrel AR premium pass: receiver detail, bevels, iron sights, magazine, vents, grips, fasteners, markings, wear, moving parts, controlled energy indicators, PBR | weap | P0 | A-02, M-03 | XL/H | Integrated (PR 41; import step G) | smoke test; renders in `assets/renders/weapons/` | 8–20k tris over ≤20k per mesh; review renders; reads as a standalone sci-fi FPS asset |
| A-04 | Viewmodel camera composition and FOV; sight alignment with real aim point | weap | P0 | A-01 | M/M | Implemented (hip pose retuned from renders; ADS uses Marker_Aim) | renders | Iron sight centre = bullet origin direction within 0.1° |
| A-05 | Layered procedural animation: springs (frame-rate independent), sway, inertia, breathing, sprint/slide/land/crouch poses, equip, inspect, reload phases | weap | P0 | A-01 | L/M | Integrated (PR 41: layered viewmodel, closed-form spring, same pose at 30/60/144 FPS) | smoke test | No jitter, snap or leak; nothing that disturbs aiming |
| A-06 | Recoil presentation separated into gameplay / camera / viewmodel / mechanical layers | weap + gun | P1 | A-05 | M/M | Integrated partly (PR 41: viewmodel kick and mechanics layers; gameplay recoil unchanged) | smoke test | Gameplay recoil values unchanged; visuals consistent at 30/60/144 FPS |
| A-07 | Wisp SMG and Breaker SG models to the A-03 standard | weap | P2 | A-03 | L/M | Integrated (PR 41: Wisp SMG, Breaker SG; import step H) | smoke test | As A-03 |
| A-08 | 20–30 weapon concepts (spec sheets only) | weap | P3 | — | M/L | Integrated (`docs/weapons/ARSENAL.md`, 24 concepts, marked as concepts) | — | Marked as concepts; no fake imports |
| A-09 | Authored animation clips (reload, inspect) — needs animation upload | person | P2 | A-05 | L/H | Blocked | — | X-03 |

## E5 · Gunplay engineering (gun)

Sources: gunplay brief §1–11, networking brief §4, §6.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| G-01 | Projectile guns, recoil, ADS, spread, shields, lag-compensated hits, firing range | gun | P0 | — | XL/M | Integrated | CI | (Person has played on main; no formal sign-off) |
| G-02 | Explicit weapon state machine (equip, idle, fire, ADS, reload, sprint, inspect, disabled, interrupted) with valid transitions | gun | P1 | G-01 | M/M | Integrated (PR 21) | unit | No duplicate reloads, no firing after death, swap cancels reload cleanly |
| G-03 | Attachment framework (data-driven slots and compatibility; no balance change in matches) | gun | P2 | G-02 | L/M | Integrated (PR 21) | unit | Attachments only active in training range until approved |
| G-04 | Training range upgrade: weapon/attachment select, accuracy report, movement course, debug only in test context | gun | P1 | G-01 | M/L | Integrated (PR 21: training bench, N key) | CI | Range works without a match running |
| G-05 | Hit feedback set: world impact, shield impact, shield break, damage, elimination, rejected shot | gun + gfx + audio | P0 | G-01 | M/M | In progress | none | Confirmed damage only after server confirmation |
| G-07 | Dummies with shield tiers inside the Coil Station interior (vertical slice targets) | gun | P0 | W-02 | S/L | Integrated (`FiringRange` builds dummies inside Coil Station, `GunplayConfig.Range.CoilStationDummies`) | CI | Dummies refill and respawn like the firing range ones; don't block routes |
| G-06 | Combat test matrix (rapid fire, reload during move, swap during reload/sprint, death during reload, latency, low FPS) | gun + qa | P1 | G-02 | M/M | In progress (`docs/COMBAT_TEST_MATRIX.md`; Studio rows need the person) | partly unit | Results recorded, not invented |

## E6 · Kestrel hero and characters (char)

Sources: hero roster brief, character production brief, graphics brief §31–32.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| C-01 | Character art bible (tech level, armor standards, proportions, materials, emissive rules, factions) | char | P1 | W-06 | M/L | Integrated (`docs/characters/ART_BIBLE.md`) | — | One doc; every hero follows it |
| C-02 | Kestrel hero spec: navy/graphite, gold accents, cyan tech, aerodynamic armor, propulsion pack, helmet; ties to Slipstream/Tailwind/Crosswind Gate | char | P0 | C-01 | M/L | Integrated (`docs/characters/KESTREL.md`) | — | Hex palette + material breakdown + turnaround spec |
| C-03 | Hero palettes in code + first-person glove/sleeve specs | char | P0 | C-02 | S/L | Integrated | CI | PR 14 |
| C-04 | Kestrel third-person model (Blender, R15-compatible, hitboxes unchanged) | char | P0 | C-02, M-01 | XL/H | Integrated (PR 24; needs import step C) | CI | Original, layered armor, no intersections in common poses; ≤20k tris per mesh |
| C-05 | Kestrel first-person gloves/sleeves matching the hero (replace generic gloves) | char + weap | P0 | C-02, A-01 | M/M | Integrated (PR 37 mesh, PR 41 `HeroArms` loads `DriftlineAssets.Arms.<Legend>`; import step E) | smoke test | Same materials and colours as the third-person model |
| C-06 | Third-person animation set (idle, walk, run, sprint, slide, jump, land, crouch, aim, reload, ability) | char | P1 | C-04 | XL/H | Integrated as procedural stand-in (PR 24, `CharacterPresentation` + `PoseRelay`); authored clips still blocked (X-03) | CI | Needs animation upload (X-03); procedural stand-in allowed |
| C-07 | Roster of 8–12 concepts (Lumen, Halden and new roles) | char | P2 | C-01 | M/L | Integrated (concepts in `docs/characters/ROSTER.md`; none playable) | — | Concepts only; none activated in matches |
| C-08 | Spec 10 H1: CC0 human base pipeline (`fetch_cc0_base.py`, `human_base.py`, `human_base_math.py`): MakeHuman/MPFB2 mesh + macro targets, 53-bone rig (3 per finger), R15 rest fit (natural / block), first-person grip repose, cut, twist bone, R15 re-bind, 4-influence skinned FBX | char | P0 | — | L/M | Integrated (selftest + review renders, `docs/characters/HUMAN_BASE.md`) | selftest, FBX round trip | Joints match MPFB to 1e-7 m; block fit 0.000 stud error; feeds H2 and C1 |
| C-09 | Spec 10 C1: Kestrel third-person body v3 (`build_kestrel_body.py`): skinned suit on the CC0 base, conformal armour shells, v2 kit at human scale, 5 `Body_*` meshes on R15-named joints (standard body table), baked PBR, renders + 64 px silhouette | char | P0 | C-08 | L/H | Built (FBX + renders; Studio import step I; visible after C2) | FBX round trip, report | Each mesh < 20k tris, max 4 influences, weights sum to 1, 0 unweighted |
| C-10 | Spec 10 H2: Kestrel first-person arms v3 (`build_kestrel_arms_v3.py`): 39-bone skinned rig on the CC0 base, glove (fabric back, perforated suede palm, touch tips, cuff), sleeve (ribbed panel, piping, hem), knuckle guards, gate-emitter bracer + fin + cyan slot, right splint, one 1024 PBR set; 9 hand poses in generated `HandPoses.luau` | char | P0 | C-08 | L/H | Integrated (FBX + renders; Studio import with H3, step I) | Lune `HandPoses.spec`, FBX round trip, colour report | 15.9k tris, panel colours within spec 5.3; framing proposal for H3 in `docs/VIEWMODEL_ARMS.md` |

## E7 · Combat and ability VFX (gfx)

Sources: graphics brief §33–39, gunplay brief §8.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| V-01 | Muzzle flash, impacts (sparks/dust), scorch marks, casings, per-weapon flash colour | gfx | P0 | — | M/L | Integrated | CI | Particle counts scale with preset |
| V-02 | Tracers per weapon class | gfx | P1 | V-01 | S/L | Integrated (PR 29: tracers now on an unreliable remote, 600 m relevance) | CI | Readable, not blinding |
| V-03 | Shield hit / shield break / damage effects | gfx | P0 | V-01 | M/M | Integrated (PR 26) | CI | Tier colour readable; break is unmistakable |
| V-04 | Ability VFX: Tailwind, Crosswind Gate, Sonar Dart, Tideline, Anchor Post, Breakwall | gfx | P1 | — | L/M | Integrated partly (PR 26: ability tells); deployable visuals in progress | CI | Each ability readable to enemies; restrained glow |
| V-05 | Screen feedback (damage direction, low health, flashes) with reduced-flash option | gfx + hud | P1 | — | M/M | Planned | none | Accessible; no aim disruption |

## E8 · HUD, menus, settings (hud)

Sources: graphics brief §41–46, interface brief.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| H-01 | HUD redesign: health/shield, ammo, abilities, damage feedback, kill feed (one design system) | hud | P0 | — | L/M | Integrated | CI | Angular dark panels, cyan/yellow accents, responsive, safe areas |
| H-02 | Minimap + compass + world labels | hud | P0 | W-14 | L/M | Integrated | CI | Shows real map data, not an empty frame. PR 16 draws only `Workspace.DriftlineArena`; in the map slice and Coil Station (the vertical slice) it shows the wrong place (see H-07) |
| H-03 | Debug overlay off by default; developer toggle (movement, FPS, ping, preset, particles) | hud | P0 | — | S/L | Integrated | CI | Hidden until F3 (PR 16) |
| H-04 | Settings: graphics preset, audio buses, sensitivity, accessibility (reduced motion/flash) | hud | P1 | R-04 | M/M | Integrated (PR 20, 25: P menu; audio buses wait for S-01) | unit (HudConfig) | Every setting actually changes the game |
| H-05 | Character select + loadout UI (replaces debug legend picker on L) | hud + front | P1 | C-02 | L/M | Integrated (PR 20, 28: Legends and Arsenal tabs) | CI | No fake buttons |
| H-06 | Spectator, match results, inventory, training UI | hud | P2 | — | L/M | Planned | none | — |
| H-07 | Minimap/compass for spaces outside the match arena (map slice, Coil Station interior) | hud | P1 | H-02 | M/L | Integrated (PR 20: `Hud/MapZones`) | CI | Vertical slice shows a sensible minimap (or hides it) inside Coil Station |

## E9 · Frontend and cinematics (front)

Sources: frontend brief, interface brief (loading/menu).

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| P-01 | Branding: logo, type, colours, role/faction symbols | front | P1 | — | M/L | Integrated (PR 36: Driftline mark, palette, type, role/manufacturer/faction marks) | — | Original; nothing resembling Apex branding |
| P-02 | Loading screen with real load state, tips, timeout escape | front | P1 | — | M/L | Integrated (PR 36: real step checklist, Continue/Rejoin after 25 s, auto-continue at 60 s) | unit | Never traps the player; no fake percentages |
| P-03 | 3D main menu (hangar scene from kit assets), menu camera that restores gameplay camera | front | P2 | W-01, C-04 | XL/M | Integrated (PR 36: hangar at (-6000, 400, -6000), Stage camera director restores the gameplay camera) | unit | Camera fully restored on Play |
| P-04 | Character select cinematics, weapon inspect, match intro, victory/defeat | front | P2 | C-04, A-03 | XL/M | Integrated (PR 36: legend intros, arsenal inspect, match intro, end-of-match with real MatchStats) | unit | Skippable; uses real in-game models |

## E10 · Audio (audio)

Sources: audio brief, graphics brief §47.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| S-01 | Audio architecture: buses (master, weapons, footsteps, feedback, abilities, env, UI, music), volume settings, voice limits | audio | P0 | — | M/M | Integrated (PR 34: AudioEngine, buses, voice policy) | CI | No unlimited simultaneous sounds; settings work |
| S-02 | Kestrel AR sound set (transient, body, mech, tail, reload, equip, empty), 1P vs 3P vs distant | audio | P0 | S-01 | L/H | Integrated (PR 34: synthesized original sounds; needs import step D) | CI | Needs original audio files + import (X-04) |
| S-03 | Surface footsteps, slide, land | audio | P1 | S-01 | M/M | Integrated (PR 34: surface footsteps) | CI | Directional; none when standing still |
| S-04 | Combat feedback sounds (hit, shield hit/break, elimination, low health) | audio | P0 | S-01 | M/M | Integrated (PR 34) | CI | Short, distinct, not stacked |
| S-05 | Ambience zones (benchmark interior first; Tidewall/Observatory/Glasshouse later) | audio | P1 | W-03 | M/M | Integrated (PR 34: interior, Tidewall, Observatory, Glasshouse beds) | CI | Never masks footsteps |
| S-06 | Ability sounds, UI sounds, music | audio | P2 | S-01 | L/M | Integrated (PR 34: ability, UI, music director) | CI | Original or licensed only |

## E11 · Networking and security (net)

Sources: networking brief, gunplay brief §3, overnight rules.

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| N-01 | Remote inventory: every remote with args, types, ranges, rate limits, authority | net | P0 | — | M/L | Integrated (`docs/NETWORK_SECURITY.md`, PR 19) | — | Table covers `GunplayRemotes`, ability remotes, `MatchRemote` |
| N-02 | Validation + rate limits on all client→server remotes | net | P0 | N-01 | M/M | Tested | unit (16 security tests); fixed a P1 cooldown-reset exploit | Malformed or spammed requests rejected safely, logged |
| N-03 | Movement validation tolerant of legit high speed (slides, Tailwind) | net | P1 | — | L/H | Integrated (PR 19: `MovementMonitor` corrects to last good position) | unit; **needs a Studio check for false corrections** | No false corrections in normal play |
| N-04 | Match lifecycle robustness (disconnects, late joins, repeated matches) | net | P1 | — | M/M | Planned | none | Stale state never leaks between rounds |
| N-05 | Server Authority port of movement | net + movement | P3 | — | XL/H | Planned | — | Only after movement feel is final (`Workspace.AuthorityMode` stays off for now) |

## E12 · Optimization, QA, review (qa/gfx/integ)

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| Q-01 | Performance measurement in Studio (FPS, frame ms, memory, draw calls) for the slice on Low and High | person + gfx | P0 | VS | S/L | Blocked | — | Numbers recorded in PERFORMANCE_REPORT.md (X-05) |
| Q-02 | Regression checklist for movement, gunplay, abilities, match loop | qa | P0 | — | M/L | Integrated (`docs/qa/STUDIO_TEST_CHECKLIST.md`) | — | Person can run it in 10 minutes |
| Q-03 | Bug tracker | qa | P0 | — | S/L | Integrated | — | Every known bug listed with status |
| Q-04 | Visual quality rubric score vs reference (graphics brief §56) per milestone | integ + gfx | P1 | VS | S/L | Planned | — | Honest 0–10 scores, weaknesses listed |
| Q-05 | Multiplayer test (Studio "2 players" local server) | person + qa | P1 | — | S/M | Blocked | — | Needs Studio (X-05) |

## E13 · Loot and inventory (loot, spec 02)

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| L-01 | Item catalog, `LootConfig`, `InventoryMath`, `LootTables`, `LootNet`, reserve ammo in `AmmoLedger` / `WeaponStateMachine` (PR A) | loot | P0 | — | M/L | Integrated | unit (`Loot.spec`) | Pure rules tested; training/lobby keep infinite ammo |
| L-02 | Server inventory, pickup/drop/use/equip remotes, armor, match start state, test room (PR B) | loot | P0 | L-01 | L/M | Integrated (match use gated off until D); needs Studio | unit (`LedgerSync`) + Studio loot room | Spec 02 section 10 criteria 1, 3-7 |
| L-03 | World loot: spawner, zones, hot zone, bins, `LootNear` stream (PR C) | loot | P0 | L-02 | L/M | Integrated (off in matches; bins deferred to the map spec); needs Studio | unit (`planSpots`) + Studio | Arena loot under the part budget |
| L-04 | Loot UI: scanner prompt, inventory screen, HUD, audio events (PR D) | loot | P0 | L-02 | L/M | Integrated (loot ON in matches; loot sounds reuse menu sounds); needs Studio | unit + Studio | Spec 02 section 9 |
| L-05 | Death box and balance pass (PR E) | loot | P1 | L-03 | M/M | Integrated; needs Studio | unit (`LootBox`) + Studio | Spec 02 criterion 8 |

## E13 · Downed, revive, banners, respawn (spec 01, `docs/DOWNED.md`)

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| D-01 | Downed state: lethal-damage interceptor, crawl lock, bleedout 90/60/30/15, gun/ability lock | downed | P0 | — | L/M | Integrated (unit tested; **needs Studio**) | unit (Downed.spec) | Spec 01 acceptance 1, 2, 3 |
| D-02 | Revive by ProximityPrompt (5 s, server-timed), bleedout pause, one reviver | downed | P0 | D-01 | M/M | Integrated (**needs Studio**) | unit (hold timing) | Acceptance 4 |
| D-03 | Squad wipe and placements with downed/dead members | downed | P0 | D-01 | M/M | Integrated (unit tested) | unit (Roster) | Acceptance 7 |
| D-04 | Banners (90 s window, pickup, carry, drop) | downed | P0 | D-01 | M/M | Integrated (**needs Studio**) | unit (expiry) | Acceptance 5 |
| D-05 | Respawn beacons + drop pod + `MatchService` re-watch | downed | P0 | D-04 | L/M | Integrated (**needs Studio**) | — | Acceptance 6 |
| D-06 | Spectate squadmate while dead, `CharacterAutoLoads` off during a match | downed | P0 | D-04 | M/M | Integrated (**needs Studio**) | — | Acceptance 8 |
| D-07 | Downed HUD (bleed bar, revive bar, world markers), audio events | downed | P1 | D-01 | M/L | Integrated (**needs Studio**) | — | HUD matches spec 9 |
| D-08 | Studio test mode (dummy squadmates, attribute actions) | downed | P1 | D-01 | S/L | Integrated (**needs Studio**) | — | Person can test alone |
| D-09 | Polish: crawl pose, rim light + VFX, minimap blips, end-screen knocks/revives | downed | P2 | D-01 | M/L | Planned | — | Spec 01 section 9 |
| D-10 | Knockdown shield, finisher (stretch) | downed | P3 | D-01 | M/M | Planned | — | Needs its own spec |

## E14 · Ping system (spec `docs/specs/ping-system.md`, `docs/PING.md`)

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| PG-01 | Contextual ping: tap/double-tap/hold, wheel, replies, squad-only server delivery, markers, feed, minimap and compass | ping | P0 | — | L/M | Integrated (unit tested; **needs Studio**) | unit (Ping.spec) | Spec A1-A17 |
| PG-02 | Dedicated ping sounds and recorded voice lines | audio | P2 | PG-01 | M/L | Planned | — | `PingConfig.Sounds` cues exist; VO assets for `VO_<Legend>_<Key>_<n>` |
| PG-03 | Mute-a-squadmate toggle in the squad panel | squads | P2 | squads spec | S/L | Planned | — | Sets `DL_PingMuted_<userId>` |
| PG-04 | Big-map pings and inventory requests (`PingClient.requestAt`) | ping | P3 | map, loot | M/L | Planned | — | Spec 3, 9.2 |

## E15 · Firing range "Proving Yard" (spec `docs/specs/firing-range.md`, `docs/RANGE.md`)

| ID | Task | Owner | Pri | Deps | Cx/Risk | Status | Test | Acceptance |
|---|---|---|---|---|---|---|---|---|
| FR-A | Layout module + environment: road and gate, armory shed, lanes, gantries, mantlets, yard pens, towers and pit, long field, berms, spawn pad | range | P0 | — | L/M | Integrated (**needs Studio**) | unit (Range.spec) + smoke | Spec 10 look and function 1-2 |
| FR-B | Training frames + dummy behaviour (replaces art-pass T4) | range | P0 | FR-A | M/M | Integrated (**needs Studio**) | unit (Range.spec) | Spec 7.1, 7.2 |
| FR-C | Range console, leader, dynamic stats, debug overlay | range | P0 | FR-B | L/M | Integrated (**needs Studio**) | unit (Range.spec) | Spec 7.3-7.5 |
| FR-D | Armory loot, range inventory mode, infinite ammo | range | P1 | FR-C | L/M | Integrated (**needs Studio**) | unit (Range.spec) | Spec 7.6 |
| FR-E | Steel plates, carriages, long-range targets | range | P1 | FR-A | M/M | Integrated (**needs Studio**) | unit (Range.spec) | Spec 7.7 |
| FR-F | Photo cams, metrics, docs, legacy range removal | range | P2 | FR-A..E | S/L | Integrated (**needs Studio**) | — | Spec 10, 11.3; legacy range already removed in FR-B |
