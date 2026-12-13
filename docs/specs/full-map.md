# Spec: the full battle royale map ("Sallow Coast")

Status: **spec, not built**. Written 2026-12-13 by the spec thread (Opus). Builders (Sonnet)
work from this file plus one file under `docs/specs/map/` per work package. Builders follow
the spec and **report deviations** in their PR description instead of guessing.

Everything here is original: names, places, organisations and art come from the Driftline
art bible (`docs/WORLD.md`). Apex Legends is only used as a reference for *structure and
numbers* (spacing, loot tiers, traversal speeds, ring behaviour). No Apex names, layouts,
characters, art or sounds.

---

## 0. TL;DR for builders

- The match arena stays where it is: centre **(0, 0, 9000)**, a **4,286-stud (1,200 m)
  square** (`MatchConfig.Map`). All coordinates in this spec are **local studs relative to
  that centre**: `x` east, `z` north (**+Z = north**, see §11.1, the HUD must be fixed to match).
- Ground moves from flat greybox Parts to **smooth Terrain** generated from one shared,
  deterministic height function (`src/shared/Map/MapLayout.luau` + `MapHeight.luau`).
- **15 named locations** (3 built, 12 new) + **12 unnamed spill-off camps**, a river that
  becomes a flood canal, an elevated freight rail line, a road network, **ziplines** and
  **6 updraft balloons** (redeploy).
- Work is split in **5 foundation packages** (P0-A..E) and **13 location packages**
  (P1..P13). Each has its own file with acceptance criteria, test plan and a ready-to-paste
  build prompt. Order and dependencies: §14.
- Hard rules every builder obeys: §9 (gameplay rules), §10 (performance budgets), §12
  (security), and the kit measurements in `docs/WORLD.md` ("Manufacturing standards").

---

## 1. Goal and feel

The map must feel like an Apex-style battle royale map, at Roblox scale:

1. **Readable from the drop ship.** Every named location has one silhouette you can name
   from 400 m up (a tower, dome, crane, chimney, mast). Players pick a drop in the ~75 s
   flight and can glide to it.
2. **Hot drops and quiet drops.** A few high-tier locations pull many squads; spill-off
   camps next to them let a squad land "near but not in" the fight; low-tier corners let
   careful squads gear up slowly.
3. **Rotations are decisions.** Between any two neighbouring locations there are at least
   two routes: a fast exposed one (road, rail deck, zipline) and a slow covered one (river
   bed, cutting, tunnel, tree line). Choke points (bridges, the rail tunnel, the ridge road
   cut) create the third-party moments battle royales live on.
4. **Height matters, but is never free.** Each location has a dominant high point that can
   be reached by at least two routes and does not see everything.
5. **Every fight range exists.** Close (interiors, 0-15 m), mid (yards, streets, 15-60 m),
   long (ridges, rail deck, 60-200 m). No sightline across open ground longer than ~250 m
   without a break.
6. **The ring can end anywhere playable**, and end games differ: ridge tops, compounds,
   open fields with rocks, canal banks.

---

## 2. Research: how Apex maps are structured

Numbers from public sources (checked 2026-12-13). Where Respawn publishes nothing, this is
said, and Driftline picks its own value.

| Topic | What Apex does | Source |
| --- | --- | --- |
| Map size | Kings Canyon ≈ 1.71 × 1.88 km; World's Edge ≈ 2.08 × 1.77 km; Storm Point "about 15% bigger than World's Edge" | [theglobalgaming](https://theglobalgaming.com/apex-legends/biggest-map), [EA Storm Point blog](https://www.ea.com/news/stormpoint-map-blog) |
| Named locations | Storm Point has 17 named locations; Kings Canyon lists 13 high-tier zones alone | [EA blog](https://www.ea.com/news/stormpoint-map-blog), [PC Gamer](https://pcgamer.com/apex-legends-map) |
| Loot tiers | Zones are labelled high / mid / low tier on the map; high tier zones are the most popular drops (Bunker, Supply Ship, Swamps, Repulsor...) | [PC Gamer](https://pcgamer.com/apex-legends-map) |
| Spill-off camps | Unmarked spots next to named locations, "viable drops for players avoiding hot drops" (World's Edge idea, expanded on Storm Point) | [The Loadout](https://www.theloadout.com/apex-legends/storm-point-biggest-map), [EA blog](https://www.ea.com/news/stormpoint-map-blog) |
| Central location traffic | The most central location is "the most traveled point of interest" | [EA blog](https://www.ea.com/news/stormpoint-map-blog) |
| Choke points | Named walls and passes act as chokepoints "between two significant sections of the map"; some locations are "a critical path" | [EA blog](https://www.ea.com/news/stormpoint-map-blog) |
| High ground | The highest position is "a crucial stronghold if the ring ends there"; a tower "gives a height advantage, but is challenging to defend" | [EA blog](https://www.ea.com/news/stormpoint-map-blog) |
| Verticality vs fairness | Storm Point's central mountain was "slightly scaled back to make the map fair" | [The Loadout](https://www.theloadout.com/apex-legends/storm-point-biggest-map) |
| Urban maps | E-District: rooftop-to-rooftop fights above, street fights below; "Gameplay comes first", traversal for legends without movement abilities trumps realism | [EA E-District deep dive](https://ea.com/news/apex-edistrict-deep-dive) |
| Map features | Ziplines on every map; jump towers (redeploy balloons) on most; gravity cannons; respawn beacons, survey beacons, ring consoles, supply bins, care packages, weapon racks, vaults | [Apex wiki: Map Features](https://apexlegends.wiki.gg/wiki/Map_Features) |
| Jump tower density | World's Edge had 15 jump towers + 3 geysers | [Dexerto](https://dexerto.com/apex-legends/all-apex-legends-jump-tower-locations-flight-ranges-in-season-6-1418873) |
| Zipline speeds | Regular zipline and redeploy balloon 600 hu/s, vertical zips 480 hu/s, manual exit up to 445 hu/s, ride-to-end exit 600 hu/s, jump-off 400 hu/s, mount time 0.5 s, 3 attaches per airtime | [Apex Movement wiki: zipline basics](https://apexmovement.tech/wiki/tech/General_Tech%3EZip_Tech%3EZipline_Basics%3EZipline_basics_article), [velocities](https://apexmovement.tech/wiki/articles/Wiki%20help%3EVelocities%20collected%20in%20one%20place) |
| Water | Shallow pools slow you 4.7%; out-of-bounds on high ground kills after 15 s | [Apex wiki: Map Features](https://apexlegends.wiki.gg/wiki/Map_Features) |
| End zones | A finite set of end zones, clustered, not evenly spread; the end zone is picked at match start and rings are built backwards from ring 6 to ring 1; rings pull away from mountains, out-of-bounds and PvE areas and keep >50% of each ring playable; zones "typically don't end in buildings" | [community end-zone guide](https://github-wiki-see.page/m/ccamfpsApex/ApexLegendsGuide/wiki/Endzone-&-Ring-Prediction) |
| Map evolution | Built "in a way where it can naturally grow" rather than destructive reworks | [The Loadout](https://www.theloadout.com/apex-legends/storm-point-biggest-map) |

### 2.1 What this means for a 1.2 km map

Apex maps hold 20 trios on ~3.2-4 km². Driftline holds 15 trios on 1.44 km², so space per
squad is ~0.1 km² instead of ~0.16-0.2 km²: slightly denser, which suits shorter Roblox
sessions. Scaling Apex's ~17 named locations by area gives ~7; we use **15 named
locations of three size classes** (4 major, 7 medium, 4 minor) so there are more
landing choices than squads, as on Apex. Neighbouring locations are **200-310 m apart**
(Apex: roughly 300-500 m on a 2 km map, scaled by 0.6).

Unit conversion used everywhere: **1 stud = 0.28 m** (`MatchConfig.MetersPerStud`), and
for Apex speeds **1 hu/s = 0.077 studs/s** (`MovementConfig`: sprint 260 hu/s = 20 studs/s).

---

## 3. The map at a glance

### 3.1 Geography

The arena is a square cut from the Sallow Coast (art bible): **sea to the east**, uplands
to the **west and north**, low green hills to the **south**. The Corvane hydro dam sits
outside the map to the north (`Backdrop.luau`); its river enters the map at the north edge,
runs south-east through the middle, becomes the concrete **Pumpline flood canal** and ends
at Tidewall. A tidal **inlet** cuts into the east coast behind Tidewall's seawall.
An elevated **freight rail line** crosses the map from the west edge to the harbour at
Ferrous Quay, going underground through the **Shelf** ridge at Low Line Station.

```
     W            (each char ≈ 100 studs wide, 200 deep)           E
     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^...   N  (z +2143)
     ^         ~                          GP     ...
     ^         HW                                ...
     ^          ~~       OB                      ...
     ^           ~~              CL      ~~~~~~~~~~
     ^            ~~~                ~~  ~~~~~~~~~~   ~ = river, canal, inlet
     ^              ~~~~           ~~~  TW~~~~~~~~~   = = freight rail line
     ^       CY        ~~~~~~    ~~~     ~~~~~~~~~~   ^ = boundary ridges
     ^                       ~~PL~               ...  . = beach / dunes
     ^===              ===========               ...
     ^  ============LL==         ===             ...
     ^                             ==            ...
     ^    HS                GH      =GR=         ...
     ^                                 =====     ...
     ^                                     =FQ   ...
     ^                                           ...
     ^        SW                                 ...
     ^                               RR          ...
     ^                 BC                        ...
     ^                                           ...
     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^...   S  (z -2143)
```

### 3.2 Named locations

Coordinates are local studs (world = local + (0, 0, 9000)). "Ground" is the flat pad height
the location is built on. Radius is the clear radius (no random rocks, terrain flattened
inside 0.8 × radius, blended out to 1.3 × radius). Tier is the loot tier (§7).

| # | Name | Theme (organisation) | Centre x, z | Ground y | Radius | Class | Tier | Landmark | Status |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **Tidewall** | Flood barrier and pump station (MHA) | 1285.7, 964.3 | 0 | 200 | Major | High | Sluice 2 gate towers | Built (PR 33) |
| 2 | **Glasshouse** | Climate-crop station (Verdance) | 107.1, -214.3 | 0 | 190 | Medium | Mid | Glass barrel vault | Built (PR 38) |
| 3 | **Old Observatory** | Survey station on a plateau (Halden Trust + later owners) | -107.1, 1392.9 | 0 | 200 | Medium | Mid | Copper dome, lattice mast | Built (PR 42) |
| 4 | **Cinder Yard** | Corvane generating station: turbine hall, boiler house, cooling towers, coal-ash yard | -1290, 750 | 8 | 220 | Major | High | Two cooling towers + 110-stud chimney | New (P1) |
| 5 | **Pumpline** | Canal lock and pumping complex where the river becomes the flood canal (MHA) | 430, 430 | 0 | 170 | Medium | Mid | Lock gantry with twin winch houses | New (P2) |
| 6 | **Ferrous Quay** | Rail-served container terminal on a harbour basin | 1750, -650 | 2 | 220 | Major | High | Two portal container cranes (90 studs) | New (P3) |
| 7 | **Low Line Station** | Underground freight/passenger station under the Shelf ridge | -650, 150 | 44 (ridge saddle); station hall at 4 | 180 | Medium | Mid | Ventilation tower + station canopy on the ridge | New (P4) |
| 8 | **Saltworks** | Salt plant on a flat basin: evaporation pools, processing hall, silos | -1180, -1070 | 4 | 200 | Medium | Mid | 140-stud smokestack + 3 silos | New (P5; reuses map-slice design) |
| 9 | **Basalt Cut** | Terraced basalt quarry with crusher house and conveyors | -300, -1450 | rim 30, pit floor -30 | 220 | Major | High | Crusher tower on stilts + conveyor bridge | New (P6) |
| 10 | **Relay Ridge** | Hilltop relay and radar station (Coast Guard) | 1070, -1290 | base 20, summit 110 | 160 | Minor | Low | 160-stud relay mast with red beacons | New (P7) |
| 11 | **Highstep** | Terraced residential district climbing a hillside | -1650, -250 | terraces 20 → 92 | 200 | Medium | Mid | Water tower on the top terrace | New (P8) |
| 12 | **Gannet Point** | Coast Guard forward operations post on a headland | 1500, 1850 | 30 | 170 | Medium | Mid | Lighthouse-style signal tower (70 studs) | New (P9) |
| 13 | **Headwater** | River intake works in a gorge below the dam | -1150, 1750 | gorge floor 6, gate house deck 30 | 160 | Minor | Low | Intake gate house straddling the river | New (P10) |
| 14 | **Copperline** | Corvane 11 kV substation and pylon yard | 600, 1350 | 12 | 140 | Minor | Low | Three 70-stud lattice pylons | New (P11) |
| 15 | **Gale Row** | Wind-farm service yard on a rolling plateau | 1000, -250 | 24 | 150 | Minor | Low | Four 120-stud wind turbines (turning) | New (P12) |

The three built locations keep their exact current positions (from the old `AREAS` table:
fractions of the half size 2142.857).

Nearest neighbours (studs / metres): Tidewall–Copperline 787/220, Glasshouse–Pumpline
721/202, Observatory–Copperline 708/198, Saltworks–Highstep 945/265, Relay Ridge–Ferrous
Quay 934/261, Cinder Yard–Low Line 877/246, Ferrous Quay–Gale Row 850/238, Gannet
Point–Tidewall 911/255, Headwater–Cinder Yard 1010/283, Basalt Cut–Saltworks 959/268.
All locations are ≥ 700 studs apart and ≥ 280 studs from the map edge.

Per-location details (zones, landmark, routes, loot spots, build prompt): one file each in
`docs/specs/map/` (index in §15).

### 3.3 Spill-off camps (unnamed)

Small sites of 2-4 buildings, containers or ruins, Low tier, 5-8 floor loot spots + 1 bin
each. They sit 300-450 studs from a major/medium location so a squad can land beside a
hot drop. They have no minimap label and no `DriftlinePoi` banner; they do get a folder
attribute `DriftlineCamp = <id>` for debugging.

| Id | Near | Centre x, z | Ground y | What it is |
|---|---|---|---|---|
| C1 | Cinder Yard | -1550, 1150 | 30 | Ash-conveyor head house + two sheds |
| C2 | Cinder Yard / Low Line | -1000, 220 | 20 | Rail signal box + platform ruin beside the line |
| C3 | Tidewall | 1600, 1300 | 6 | Sandbag checkpoint + 3 relief containers |
| C4 | Tidewall / Ferrous Quay | 1700, 300 | 4 | Beach huts + lifeguard tower on the dunes |
| C5 | Ferrous Quay | 1450, -1000 | 10 | Container stack overflow yard (2-high stacks) |
| C6 | Relay Ridge / Basalt Cut | 450, -1650 | 18 | Farmstead: barn, house, silo |
| C7 | Saltworks | -1650, -1500 | 6 | Brine pump house + 2 tanks |
| C8 | Glasshouse | -250, -650 | 14 | Verdance test plots: 2 small poly-tunnels + tool shed |
| C9 | Pumpline / Copperline | 200, 700 | 6 | River-side lock keeper's cottage + small jetty |
| C10 | Observatory / Headwater | -650, 1650 | 34 | Ruined survey cairn + hut on a knoll |
| C11 | Gale Row / Glasshouse | 600, -700 | 16 | Road maintenance depot: salt dome + garage |
| C12 | Highstep / Saltworks | -1900, -800 | 40 | Hillside chapel ruin |

---

## 4. Terrain and landforms

All terrain comes from one height function `MapHeight.at(x, z) -> (height, material,
flags)` built from readable features (the same approach as the map slice's
`TerrainGen.luau`), not raw noise. Details and numbers: `map/p0a-foundation.md`.

| Feature | Where | Shape | Gameplay purpose |
|---|---|---|---|
| **Base ground** | Everywhere | Gentle rolls, ±6 studs, `math.noise` 2 octaves | Small undulations for cover when crouching |
| **West uplands** | x < -1850 | Rises to 220+ with cliff faces > 50° above y 120 | Hard boundary; reads as mountains in front of the backdrop |
| **North ridge** | z > 1950, except the river gorge at x ≈ -1050 | Rises to 200+ | Boundary; gorge is the river's way in (Headwater) |
| **South hills** | z < -1900 | Rises to 120 with walkable 25-35° slopes, cliffs only beyond the square | Boundary with a few walkable hill tops (end-zone variety) |
| **East coast** | x > 1850 | Dunes 4-10 high, beach down to y -2 at the edge | Open, exposed flank; long sightlines along the beach |
| **Tidal inlet** | x 1470 → 2143, z 760 → 1170 | Water surface y -3, bed y -5.5 (2.5 deep) | Frames Tidewall; crossable by wading (slow, exposed) |
| **River** | (-1050, 2143) → (-1100, 1750) → (-850, 1150) → (-450, 800) → (100, 650) → Pumpline (430, 430) | 40-60 studs wide, water y -4, bed y -6.5 (2.5 deep), banks 8-14 high at 30-40° | Natural divider; crossings = choke points |
| **Flood canal** | Pumpline (430, 430) → (800, 700) → culvert portal at (1080, 1180) (canal ends there; Tidewall's pumps take it underground) | 36 wide, concrete walls 10 high, water y -6, bed y -8.5 (2.5 deep), two access ramps | Fast covered route (walk the bed), exposed from the walls |
| **The Shelf** | Ridge from (-400, -560) to (-950, 700), crest y 60 (dips to a saddle at y 44 within 150 of Low Line), crest 120 wide, 30-38° flanks, ends taper over 200 studs | Central high ground | Splits west from centre; crossings: rail tunnel at Low Line, road cut X1, saddle path X2 |
| **Relay Ridge hill** | Centre (1070, -1290), r 320 | Summit plateau y 110 (r 70), slopes 25-35° with two cliff bands | High ground in the SE |
| **Highstep hillside** | Centre (-1650, -250) | Stepped: 5 terraces 20 → 92 | Vertical residential fights |
| **Basalt Cut** | Centre (-300, -1450) | Pit floor -30 inside a rim at +30; 4 benches of 15 studs | Vertical arena; quarry floor is a deadly end zone |
| **Gale Row plateau** | Centre (1000, -250), r 400 | Rolling top at 24-34 | Mid-map high ground between Glasshouse and the coast |
| **Gannet headland** | Centre (1500, 1850) | Plateau at 30, sea-side cliff 30 down to the beach | NE corner stronghold |

Hard limits (match `MovementConfig`): walkable slope ≤ 45.6°; anything meant as a wall is
> 50°; climbable faces ≤ 21 studs (wall-climb cap); water depth in the playable area
**≤ 2.5 studs** everywhere (no swimming, §10.6).

---

## 5. Rotation network

### 5.1 Roads (terrain material `Asphalt`, 20 studs wide; lanes painted later)

| Road | Route (via) | Notes |
|---|---|---|
| R1 Coast road | Gannet Point → west of Tidewall (bridge B6) → C4 → Ferrous Quay → Relay Ridge foot | Long, flat, exposed to the dunes and Gale Row |
| R2 Cross road | Highstep → Low Line (over the ridge saddle) → Glasshouse → Gale Row → Ferrous Quay | The main east-west artery; crosses the Shelf at the saddle |
| R3 North road | Cinder Yard → bridge B2 → Old Observatory (south ramp) → Copperline → Tidewall | Bridge B2 is a choke point |
| R4 South road | Saltworks → Basalt Cut rim → C6 → Relay Ridge (spiral up) | Passes the road cut through the Shelf's south end |
| R5 Canal road | Glasshouse → Pumpline (bridge B4) → C9 → Copperline | Runs along the canal wall |
| R6 Gorge road | Headwater → C10 → Old Observatory (west ramp) | Climbs out of the gorge |

### 5.2 Crossings (choke points)

| Id | Where (x, z) | Crosses | Type | Width | Notes |
|---|---|---|---|---|---|
| B1 | -1100, 1760 | River | Intake gate house deck (Headwater) | 16 | Covered by the gate house |
| B2 | -760, 1071 | River | Concrete road bridge, 3 piers | 24 | Classic choke; low river bank cover underneath |
| B3 | -320, 765 | River | Old steel trestle footbridge, deck y 14 | 10 | Exposed span; the river bed under it is the covered alternative |
| B4 | 430, 430 | River → canal | Lock gates walkway + road bridge (Pumpline) | 10 + 24 | Inside a location |
| B5 | 640, 583 | Canal | Footbridge | 8 | Exposed span |
| B6 | 1000, 1043 | Canal | Road bridge on R1 | 24 | West of Tidewall |
| T1 | -650, 150 | The Shelf | Rail tunnel (Low Line Station), 40 wide, 30 high | 40 | Covered, dark, 2 exits plus the station stairs |
| X1 | -490, -354 | The Shelf | Road cut, 24 wide, walls 25-40 high | 24 | Overlooked from the ridge both sides |
| X2 | -860, 500 | The Shelf | Stepped footpath over the crest (y 60) | 12 | Exposed but short |

Rivers are wadeable anywhere (≤ 2.5 deep), so crossings are *preferred*, not forced: the
river bed is slow (wading penalty §10.6) and the banks give the high side an advantage.

### 5.3 Freight rail line

Elevated line on concrete piers (art bible "Authority era"). Route (polyline, x, z):
west edge (-2143, 300) → Highstep foot (-1500, 100) → C2 signal box (-1000, 160) → Low Line
Station tunnel (-650, 150) → north of Glasshouse (100, 250) → Pumpline (430, 430, crosses
the river/canal head on a bridge) → Gale Row (1000, -250) → Ferrous Quay (1750, -650, ends
at buffer stops on the quay).

- Deck height 22 studs above ground on open stretches (just above the 21-stud climb cap,
  so you can't climb the piers: you board at ramps/stairs). **Access stairs or ramps every
  250-350 studs** and at every location. In cuttings the line is at grade.
- Deck 14 wide, 3-high parapets with gaps every 40 studs (drop-off points).
- Under the deck: pier rows every 30 studs = a covered lane.
- 6-10 parked freight wagons along the line (12 × 8.6 × 9 studs) as cover on the deck.
- Optional later (out of scope now): a moving train.

### 5.4 Ziplines

Mechanics, numbers and code: `map/p0b-traversal.md`. Placement rules:

- **Inside locations:** every building or structure taller than 24 studs that players
  should reach quickly gets at least one vertical zipline (roof access). Each location
  file lists its ziplines.
- **Between locations** (long ziplines, 150-450 studs): from high points down to lower
  neighbours, so high ground gives a fast exit, never a fast entry. Initial list:

| Id | From (x, y, z) | To | Length (studs) | Why |
|---|---|---|---|---|
| Z1 | Relay Ridge summit mast platform (1040, 122, -1260) | Gale Row south yard (980, 30, -430) | ~830 | Fast exit north off the ridge |
| Z2 | Observatory lattice mast platform (-90, 50, 1420) | Copperline pylon 1 (560, 82, 1330) | ~660 | Pylon chain to the east |
| Z3 | Copperline pylon 3 (650, 82, 1380) | Tidewall north yard (1180, 20, 1110) | ~600 | Rides along the 11 kV line |
| Z4 | Highstep water tower gallery (-1760, 120, -200) | Cinder Yard south gate (-1290, 16, 560) | ~895 | Height-to-height rotation north |
| Z5 | Basalt Cut crusher tower (-280, 70, -1400) | C8 test plots (-250, 22, -650) | ~750 | Out of the quarry toward the centre |
| Z6 | Ferrous Quay crane 1 back-reach (1840, 95, -560) | C4 beach huts (1690, 14, 300) | ~875 | Long coastal zip (keep under 1000) |

Zipline cable sag ≤ 3% of length; clearance above terrain and roofs ≥ 10 studs everywhere
along the line; lines never cross a location's landmark silhouette from the drop ship's
main view.

### 5.5 Updraft balloons (redeploy)

Original fiction: Meridian Hydraulic Authority **storm-watch balloons**, tethered weather
balloons with a winch cable you grab to be pulled up and thrown into a skydive. Six on the
map (Apex World's Edge had 15 on ~2.6× our area; scaled ≈ 6):

| Id | Where (x, z) | Ground y | Near |
|---|---|---|---|
| U1 | -1400, 1350 | 30 | Between Cinder Yard and Headwater |
| U2 | -540, -200 | 58 | On the Shelf crest, north of the road cut |
| U3 | 800, 1000 | 12 | Canal bank, between Pumpline, Copperline and Tidewall |
| U4 | 1300, -800 | 20 | Between Ferrous Quay and Relay Ridge |
| U5 | -900, -1300 | 10 | Between Saltworks and Basalt Cut |
| U6 | 250, 300 | 4 | North of Glasshouse, central |

Top of the ride: 390 studs above the base (~110 m). With the existing glide numbers
(15 m/s forward, 5 m/s sink) that is ≈ 330 m of glide, enough to reach any neighbouring
location. Each balloon is a landmark too (bright orange envelope, MHA teal gondola).

---

## 6. Sightlines, cover and high ground (design rules)

These are Driftline rules (design choices informed by the Apex sources in §2; Apex does not
publish numbers for them). Every location file restates the ones that apply.

1. **Open ground:** cover (rock, wall, container, vehicle wreck, berm) at least every
   15-25 m (55-90 studs) along any route. No unbroken sightline across open terrain longer
   than **900 studs (~250 m)**; break long views with landforms, tree clumps or structures.
2. **Every location** has ≥ 3 ground entrances from different directions and ≥ 1 vertical
   entrance (zipline, ramp to roof, climbable ≤ 21 face).
3. **Every building** with an upper floor has ≥ 2 ways up (ramp/stairs + zipline or
   climbable face) and ≥ 2 exits per floor.
4. **High point rule:** each location's highest playable point is reachable by ≥ 2 routes,
   and from it at least 40% of the location's floor area is *not* visible (roofs, canopies,
   interiors). It must have hard cover on its top (parapet 3 studs).
5. **Fight range mix** per major/medium location: at least one interior close-range space,
   one mid-range yard/street, one long-range perch.
6. **No dead ends without a vertical exit** (a window you can vault, a zipline, a drop).
7. **Doorways** 6 × 8 minimum (big doors 10 × 11), ramps ≤ 35°, ceilings ≥ 8 (kit rules).
8. **Ring end-zone variety:** each location file names one end-zone candidate nearby on
   open or semi-open ground (§8).

---

## 7. Loot tiers and gameplay markers

The loot system itself is specced in `docs/specs/02-loot-inventory.md` (parts A and B already merged). The map's job
is to **place markers**; it never spawns loot. Marker contract (agreed with the loot/knockdown
spec thread 2026-12-13 and written into `02-loot-inventory.md` §6.3 and `01-downed-revive-respawn.md` §6.6):

| Marker | How | Attributes |
|---|---|---|
| Loot spot | Invisible anchored Part 1×1×1 (Transparency 1, CanCollide/CanQuery/CanTouch false) tagged `DriftlineLootSpot` | `LootKind` = Floor / Bin / Rack / Vault / CarePackageSite; `LootTier` = Low / Mid / High; `Poi` = location name or camp id |
| Respawn beacon site | Marker Part tagged `DriftlineRespawnBeaconSite` (CFrame = base, LookVector = front) | `Poi` |
| Ring console site | Marker Part tagged `DriftlineRingConsoleSite` | `Poi` |
| Survey beacon site | Marker Part tagged `DriftlineSurveyBeaconSite` | `Poi` |
| Location tier | Attribute on the location folder | `DriftlineLootTier` = Low / Mid / High |

Bins reserve a 4 × 2.5 × 2.5 stud footprint facing the marker's LookVector; floor spots sit
on a floor or table surface (marker centre 0.5 above the surface).

### 7.1 Counts per location (targets; builders ±15%)

Sized to the loot spec's budget (`02-loot-inventory.md` §6.3: fewer than 1,500 floor items on
the 1.2 km map, 1-3 items per spot, denser in higher tiers). The loot spec decides what
spawns on a spot; the map only decides where spots are.

| Class / tier | Floor spots | Bins | Racks | Respawn beacons | Ring console | Survey beacon |
|---|---|---|---|---|---|---|
| Major, High | 45-60 | 6-8 | 2 | 1 | 1 | 1 |
| Medium, Mid | 30-40 | 4-5 | 1 | 1 | 0-1 | 1 |
| Minor, Low | 14-20 | 2-3 | 0 | 1 | 0 | 0-1 |
| Camp, Low | 5-8 | 1 | 0 | 0 (every second camp: 1) | 0 | 0 |

Map total ≈ 600 floor spots (≈ 1,200 items at ~2 per spot), ~80 bins, ~21 respawn beacon
sites (15 locations + 6 camps), ~6 ring consoles. Distribution inside a location: 60% inside
buildings, 25% in yards on cover, 15% at the high point (loot pulls players upward,
rewarding the risk). High tier locations put their `Rack` and `Vault` spots in the
hardest-to-reach room.

Care package sites (`CarePackageSite`): 2 per major location + 12 in open ground spread
over the map, each with a clear 12 × 12 landing area and open sky above (check with a
raycast upward).

---

## 8. Ring end zones and out of bounds

Details: `map/p0c-ring-endzones.md`.

- **End-zone candidates:** 36 authored points in `MapLayout.EndZones`, each with a kind
  (`Ridge`, `Field`, `Compound`, `Canal`, `Quarry`, `Coast`), weighted. None inside a
  building; final circle centre ≥ 40 studs from any roof edge.
- **Backwards schedule (Apex-style):** pick the end zone at match start, then build rings
  5 → 1 backwards so each ring contains the next; ring 1 is centred near the map centre.
  The existing forward picker stays as a fallback.
- **Playable mask:** `MapHeight.isPlayable(x, z)` is false over the sea, the inlet's deep
  middle, boundary cliffs and out-of-bounds; each ring must keep ≥ 60% of its area playable
  (Apex: > 50%).
- **Out of bounds:** volumes tagged `DriftlineOutOfBounds` on boundary ridges, the sea
  beyond the beach and above y 260. Inside: a HUD warning and a 15 s countdown, then
  elimination (Apex: 15 s). Server-checked.

---

## 9. Hard gameplay rules for builders (checked in review)

1. Kit measurements from `docs/WORLD.md` (floor 12, door 6 × 8, sill 3.5, parapet 3,
   ramps ≤ 35°, containers 8.6 / 17.2).
2. Only big readable shapes collide; detail never collides (WorldKit rule). Glass collides.
3. Every location module exposes `Name`, `Radius`, `build(structure, detail, origin)`,
   `probes` (validator routes, ≥ 12 per major, ≥ 8 per medium, ≥ 5 per minor) and new:
   `markers(origin) -> {MarkerSpec}` if markers are not placed inside `build`.
4. The validator report must be clean (0 FAIL) for all routes in Studio.
5. Locations are built **at their pad height**: `origin = CFrame.new(center + Vector3.new(x,
   groundY, z))`. Never move a built location; if terrain disagrees, terrain changes.
6. No location places anything outside its radius except roads, rail, ziplines and
   balloons, which belong to the network packages.
7. Original names and art only. Signage uses the five organisations of the art bible.

---

## 10. Roblox technical design

### 10.1 Terrain vs Parts

**Decision: smooth Terrain for all ground, Parts/MeshParts for everything built.**

- Terrain gives natural slopes, cliffs, river beds and real water, and costs far fewer
  instances than wedge hills; distant terrain stays visible through Roblox's terrain level
  of detail when not streamed ([Roblox streaming docs](https://create.roblox.com/docs/workspace/streaming)).
- The map slice already generates terrain column by column with `Terrain:WriteVoxels`
  (`src/server/MapSlice/TerrainGen.luau`); the full map reuses that approach with a shared
  height function.
- Terrain is generated **on the server at startup** in chunks of 64 × 64 columns (4-stud
  voxels) with a `task.wait()` between chunks. Keep each `WriteVoxels` region well under the
  engine limit (community-measured ≈ 268 M studs³ per call,
  [devforum](https://devforum.roblox.com/t/maximum-region-info-for-terrain-readvoxels-and-writevoxels/178723)).
  Budget: **≤ 30 s** on a Studio server. The match must not start before the map is ready
  (§10.5). If the budget is blown, fall back to a **baked** terrain: generate once in
  Studio, `Terrain:CopyRegion` into a `TerrainRegion` saved as an `.rbxm` in the repo, and
  paste it at startup (`p0a-foundation.md` describes both).

### 10.2 Streaming

Set in `default.project.json` under `Workspace.$properties` (verify the property names and
enum spelling against Rojo when building; `StreamingEnabled` cannot be changed at runtime):

| Property | Value | Why |
|---|---|---|
| `StreamingEnabled` | true | Required for SLIM and for a 1.2 km map on phones |
| `StreamingMinRadius` | 64 (default) | Roblox recommends the default for low-end devices |
| `StreamingTargetRadius` | 1024 (default) | Roblox: "a good balance"; matches ~290 m view of detail |
| `StreamOutBehavior` | Opportunistic | Recommended by Roblox |
| `ModelStreamingBehavior` | Improved | Recommended by Roblox |
| `StreamingIntegrityMode` | PauseOutsideLoadedArea | Recommended; needed for fast skydive landings |

Source: [Roblox instance streaming docs](https://create.roblox.com/docs/workspace/streaming).

- **Persistent models are rare.** Today `DriftlineArena` is entirely `Persistent`. With the
  full map that would push every collision part to every phone. New rule: a per-location
  **`Silhouette` model** (≤ 150 large parts: landmark, main building masses, no interiors)
  is `Persistent` so the drop ship sees every location; everything else (structure and
  detail) streams (`Nonatomic`). Roads/rail piers stream too; only the rail deck silhouette
  in 400-stud chunks is persistent.
- When a skydiver enters the landing pose (≤ 30 m above ground), the client calls
  `Player:RequestStreamAroundAsync(landingPoint)`; the server also calls it when a balloon
  launches a player.
- **SLIM:** set `Model.LevelOfDetail = SLIM` on every location's static structure model.
  It needs StreamingEnabled, a published place and Team Create; it falls back to normal LOD
  otherwise, so it is safe to set now
  ([Roblox SLIM docs](https://create.roblox.com/docs/workspace/streaming/slim)). Never on
  models with animation, Humanoids or runtime part changes (spinning rotors, doors stay
  outside the SLIM model).

### 10.3 Budgets per location (counted by the Lune harness; measured in Studio later)

| Budget | Major | Medium | Minor | Camp |
|---|---|---|---|---|
| Silhouette parts (persistent) | ≤ 150 | ≤ 100 | ≤ 60 | 0 |
| Colliding structure parts | ≤ 900 | ≤ 600 | ≤ 300 | ≤ 80 |
| Detail parts (no collision) | ≤ 2,500 | ≤ 1,600 | ≤ 800 | ≤ 150 |
| MeshPart triangles (any one mesh) | ≤ 20k (engine cap) | | | |
| Lights total / with shadows | ≤ 60 / ≤ 16 | ≤ 40 / ≤ 10 | ≤ 20 / ≤ 4 | ≤ 4 / 0 |
| Neon parts | ≤ 120 | ≤ 80 | ≤ 40 | ≤ 10 |
| Animated (client) objects | ≤ 30 | ≤ 20 | ≤ 10 | ≤ 4 |

Whole map target: ≤ 45k parts total, ≤ 2,000 persistent. On the **Low** preset the existing
rules apply: `DriftlineDecor` hidden, local lights without shadows, animation radius 140.
Reference: Coil Station is ~1.9k parts for one interior (`docs/tracking/PERFORMANCE_REPORT.md`).

### 10.4 Collision and queries

Terrain collides. Detail parts: `CanCollide`, `CanQuery`, `CanTouch` false, `CastShadow`
mostly false. Markers: never collide, never query. Water surfaces: terrain water only.

### 10.5 Map ready gate

`Arena.build()` becomes async-friendly: it sets `Workspace:SetAttribute("DriftlineMapReady",
false)` at start and `true` when terrain, locations and markers are done. `MatchService`
does not start the lobby countdown until it is true (lobby still works meanwhile). The
loading screen can show "Building map…" from that attribute.

### 10.6 Water and the movement controller

Roblox Humanoids switch to `Swimming` in deep terrain water, which the custom movement
controller does not handle. Therefore **all playable water is ≤ 2.5 studs deep** and the
builder must verify in Studio that walking, sprinting, sliding and crouching through river
water keep the normal states. Wading penalty: 5% speed (Apex 4.7%), applied by the movement
controller when the feet are in water (`p0a` adds a `MapHeight.waterDepthAt` query; the
movement thread wires the penalty, see open item O-3).

### 10.7 Minimap

The HUD minimap only draws Parts. With terrain it would draw nothing. `p0d-minimap.md`
adds a terrain layer drawn once from `MapHeight` (EditableImage 512 × 512 if "Enable Mesh /
Image APIs" is on, else a 64 × 64 grid of frames), plus rivers, roads and location labels
from `MapLayout`.

---

## 11. Code architecture

### 11.1 Coordinate convention (must fix first)

The world code (`docs/WORLD.md`, `Backdrop.luau`, all three locations, `Arena` AREAS)
treats **+Z as north**. The HUD (`src/client/Hud/Compass.luau` line ~134,
`Minimap.luau`) treats **-Z as north**. So today the compass shows Old Observatory as
south. Decision for this spec: **+Z = north everywhere**; P0-A fixes the compass heading
(`atan2(look.X, look.Z)`) and the minimap's north marker and rotation, and adds a unit test.

### 11.2 New and changed files

| File | Package | What |
|---|---|---|
| `src/shared/Map/MapLayout.luau` | P0-A | All data: locations, camps, roads, river/canal polylines, rail, crossings, ziplines, balloons, end zones, OOB boxes. Pure data + small helpers |
| `src/shared/Map/MapHeight.luau` | P0-A | Deterministic height/material/water/playable functions (shared so client and server agree) |
| `src/shared/Map/MapConfig.luau` | P0-A | Tunables (§13) |
| `src/server/Map/MapTerrain.luau` | P0-A | Writes terrain from MapHeight in chunks; baked fallback |
| `src/server/Map/Network.luau` | P0-A (roads, bridges), P0-E (rail) | Roads, bridges, rail line |
| `src/server/Match/Arena.luau` | P0-A | Uses MapLayout instead of AREAS; terrain instead of ground tiles; ready gate; per-location greybox placeholders |
| `src/server/Map/Greybox.luau` | P0-E | Deterministic placeholder block clusters per unbuilt location, seeded by name |
| `src/server/Map/Markers.luau` | P0-E | Places markers; helper `Markers.loot(parent, cframe, kind, tier, poi)` used by locations |
| `src/shared/Traversal/*`, `src/client/Traversal/*`, `src/server/Traversal/*` | P0-B | Ziplines and balloons |
| `src/shared/Match/RingMath.luau`, `src/server/Match/Ring.luau`, `MatchService.luau` | P0-C | End zones, backwards schedule, playable mask, OOB |
| `src/client/Hud/Minimap.luau`, `Compass.luau` | P0-A (north fix), P0-D (terrain layer) | |
| `src/server/World/<Location>.luau` | P1-P13 | One module per new location, registered in `World/init.luau` |
| `tools/harness/map_check.luau` | P0-A | Lune: samples MapHeight, checks pads, slopes, water depth, spacing, budgets |

### 11.3 Ownership

World/location modules: world builders. Traversal: a movement-capable builder (it touches
`MovementController`). Ring/OOB: match-loop builder. Minimap/compass: HUD builder. Loot
spawning: loot builder (reads markers only).

---

## 12. Server authority and security

- **Map data is shared and deterministic**, so the server can validate positions (OOB,
  water, playable) without trusting clients.
- **Ziplines/balloons:** the client asks to attach via one remote (`TraversalRequest`); the
  server checks distance to the cable (≤ 8 studs), cooldowns and state (not downed, not
  skydiving), then confirms. Riding is client-simulated like the rest of movement; the
  server's `MovementMonitor` already allows 80 studs/s horizontal and 60 up: zipline
  46 studs/s and balloon 46 up stay under it. While riding, the server checks the player
  stays within 10 studs of the cable each 0.25 s; otherwise it detaches them.
- **Balloon launch into skydive is server-started** (reuses the skydive state the drop
  ship uses), so clients cannot start a skydive on their own.
- **OOB elimination** is purely server-side (position test every 0.5 s).
- **Markers** are server-read; loot spawns server-side.
- Remote validation follows `RemoteGuard` (rate limits, type checks).

---

## 13. Config values (`src/shared/Map/MapConfig.luau`)

| Key | Value | Note |
|---|---|---|
| `Voxel` | 4 | studs |
| `ChunkColumns` | 64 | columns per WriteVoxels call per axis |
| `TerrainBudgetSeconds` | 30 | warn above this |
| `WaterLevel.River` / `.Canal` / `.Inlet` | -4 / -6 / -3 | y |
| `MaxWaterDepth` | 2.5 | studs |
| `WadingSpeedScale` | 0.95 | |
| `PadFlatShare` / `PadBlendShare` | 0.8 / 1.3 | × radius |
| `BoundaryCliffAngle` | 52 | degrees |
| `OOB.Countdown` | 15 | seconds |
| `OOB.CeilingY` | 260 | above map centre Y |
| `Zipline.Speed` | 46 | studs/s (600 hu/s) |
| `Zipline.VerticalSpeed` | 37 | studs/s (480 hu/s), cables steeper than 45° |
| `Zipline.Accel` | 31 | studs/s² (400 hu/s²) |
| `Zipline.MountTime` | 0.5 | s |
| `Zipline.JumpOffSpeed` | 31 | studs/s (400 hu/s) |
| `Zipline.ExitSpeedManual` | 34 | studs/s (445 hu/s) |
| `Zipline.AttachRange` | 6 | studs (client), 8 server |
| `Zipline.AttachesPerAirtime` | 3 | reset on landing/mantle or after 3 s off a line |
| `Balloon.RiseSpeed` | 46 | studs/s |
| `Balloon.TopHeight` | 390 | studs above base |
| `Balloon.Cooldown` | 2 | s per player |
| `Ring.EndZoneMinPlayableShare` | 0.6 | |

---

## 14. Phasing

Each package = one builder thread = one PR, merged when CI is green. Foundation first;
after P0-A and P0-E the whole map is playable as terrain + greybox, and locations can be
built in any order, in parallel (they don't share files except `World/init.luau`, one line
each; rebase on main before merging).

| Order | Package | File | Depends on | Size |
|---|---|---|---|---|
| 1 | **P0-A Foundation**: MapLayout, MapHeight, terrain, roads/bridges, Arena integration, ready gate, north fix, Lune checks | `map/p0a-foundation.md` | — | L |
| 2 | **P0-E Greybox, rail and markers**: placeholder clusters for all unbuilt locations and camps, rail line, marker helper, markers in the 3 built locations | `map/p0e-greybox-rail-markers.md` | P0-A | M |
| 3 | **P0-C Ring end zones + OOB** | `map/p0c-ring-endzones.md` | P0-A | M |
| 4 | **P0-D Minimap terrain layer** | `map/p0d-minimap.md` | P0-A | S |
| 5 | **P0-B Ziplines and balloons** (touches the movement controller; consider Opus, ask the person) | `map/p0b-traversal.md` | P0-A | L |
| 6+ | Locations P1-P12 (priority order below) | `map/p<N>-<name>.md` + `map/locations-common.md` | P0-A, P0-E (P0-B for ziplines; until then they place zipline *anchors* only) | M-L each |
| last | **P13 Retrofit built locations** (terrain fit, markers, ziplines, silhouettes) | `map/p13-retrofit-built.md` | P0-A, P0-B, P0-E | M |
| after | Performance pass in Studio by the person + a builder | §16 | all | — |

Location priority (hot drops and the vertical slice first): P1 Cinder Yard, P3 Ferrous
Quay, P2 Pumpline, P4 Low Line Station, P6 Basalt Cut, P5 Saltworks, P8 Highstep, P9 Gannet
Point, P7 Relay Ridge, P11 Copperline, P12 Gale Row, P10 Headwater.

---

## 15. Package index

| File | Contents |
|---|---|
| `map/p0a-foundation.md` | Terrain, layout data, roads/bridges, Arena, ready gate, north fix, streaming |
| `map/p0b-traversal.md` | Ziplines and updraft balloons |
| `map/p0c-ring-endzones.md` | End zones, backwards ring schedule, playable mask, out of bounds |
| `map/p0d-minimap.md` | Minimap terrain layer |
| `map/p0e-greybox-rail-markers.md` | Greybox placeholders, camps, rail line, markers |
| `map/locations-common.md` | Shared rules, acceptance criteria, test plan and prompt template for P1-P12 |
| `map/p1-cinder-yard.md` … `map/p12-gale-row.md` | One file per new location (concept, landmark, spaces, high point, ziplines, loot, connections, story, build prompt) |
| `map/p13-retrofit-built.md` | Tidewall, Glasshouse, Old Observatory upgrades |

## 16. Map-level acceptance criteria

1. Pressing Play builds the whole arena (terrain + all 15 locations or placeholders + 12
   camps + network) with no errors; `[Map] ready in N s` printed, N ≤ 45 in Studio.
2. `tools/harness/map_check.luau` passes in CI: pads flat, no walkable route needs a slope
   > 45.6°, water ≤ 2.5 deep, all locations ≥ 700 studs apart and ≥ 280 from the edge, no
   location radius overlaps the river/canal/rail except where the spec says so, budgets in
   §10.3 respected.
3. Every location's validator: 0 FAIL routes.
4. A full debug match (short-match mode) runs: ship flies, squads land anywhere, ring ends
   on an end zone, nobody gets stuck in water or terrain.
5. From the drop ship (altitude 420 m) every named location's landmark is visible on the
   Medium preset.
6. Compass north points to +Z; Old Observatory reads as north.
7. Minimap shows terrain, water, roads and labels.
8. On a phone (Studio device emulator, Low preset): no streaming pause longer than 2 s
   after landing; client memory reported in the PR.

## 17. Test plan

- **CI (automatic):** StyLua, Selene, luau-lsp, Lune unit tests: `MapHeight` determinism
  (same output for the same input), pad flatness, water depth, end-zone validity, ring
  schedule containment (each ring inside the previous), OOB box tests, zipline geometry
  (clearance, length, sag), marker counts per location (from the Lune world harness).
- **Studio (person):** Play → check output lines; fly the ship; land at 3 locations;
  ride 2 ziplines and 1 balloon; walk through the river; stand on Relay Ridge and look for
  any sightline > 250 m; run Performance stats at Cinder Yard on High and Low. A checklist
  goes into `docs/tracking/VERTICAL_SLICE.md`-style notes per PR.

## 18. Open items and risks

| Id | Item | Owner |
|---|---|---|
| O-1 | Terrain generation time on a live server is unknown; baked fallback ready | P0-A |
| O-2 | SLIM needs a published place + Team Create; until then it silently falls back | person |
| O-3 | Wading speed penalty needs a hook in `MovementController` (movement thread) | movement builder |
| O-4 | `default.project.json` Workspace properties: if Rojo can't set an enum, the person sets it once in Studio (documented in the PR) | P0-A |
| O-5 | The drop ship path is random; with terrain up to 220 at the edges, check ship altitude 420 m still clears the boundary ridges (it does by ~1,200 studs) | P0-A |
| O-6 | Marker names match `02-loot-inventory.md` §6.3 and `01-downed-revive-respawn.md` (respawn beacon sites); if they ever differ, those specs win | loot builder |
| O-7 | Moving trains, gravity-cannon-style launchers, vaults with keys, wildlife: out of scope | later |

## Sources

- EA, Storm Point map blog: https://www.ea.com/news/stormpoint-map-blog
- The Loadout, Storm Point designer interview: https://www.theloadout.com/apex-legends/storm-point-biggest-map
- EA, E-District deep dive: https://ea.com/news/apex-edistrict-deep-dive
- The Global Gaming, map sizes: https://theglobalgaming.com/apex-legends/biggest-map
- PC Gamer, loot tiers per location: https://pcgamer.com/apex-legends-map
- Apex wiki, Map Features: https://apexlegends.wiki.gg/wiki/Map_Features
- Apex wiki, Evac Tower: https://apexlegends.wiki.gg/wiki/Evac_Tower
- Dexerto, jump tower count: https://dexerto.com/apex-legends/all-apex-legends-jump-tower-locations-flight-ranges-in-season-6-1418873
- Apex Movement wiki, zipline basics and velocities: https://apexmovement.tech/wiki/tech/General_Tech%3EZip_Tech%3EZipline_Basics%3EZipline_basics_article and https://apexmovement.tech/wiki/articles/Wiki%20help%3EVelocities%20collected%20in%20one%20place
- Community end-zone guide: https://github-wiki-see.page/m/ccamfpsApex/ApexLegendsGuide/wiki/Endzone-&-Ring-Prediction
- Roblox, instance streaming: https://create.roblox.com/docs/workspace/streaming
- Roblox, SLIM: https://create.roblox.com/docs/workspace/streaming/slim
- Roblox, EditableImage: https://create.roblox.com/docs/reference/engine/classes/EditableImage
- Roblox devforum, WriteVoxels region limit: https://devforum.roblox.com/t/maximum-region-info-for-terrain-readvoxels-and-writevoxels/178723
