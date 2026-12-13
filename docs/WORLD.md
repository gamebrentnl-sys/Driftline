# Driftline world: art bible and location status

This is the reference for every authored location in the match arena. It says what the
world is, how its places look and why, and (at the bottom) what is actually built versus
what is still a concept. Code lives in `src/server/World/`.

## 1. World art bible

### Setting
**The Sallow Coast**, a cold-temperate shelf of coastline and uplands on a settled frontier
world. Low grey-green hills run down to a wide tidal sea; inland the ground climbs to
basalt ridges with snow on the high peaks. The arena is a 1.2 km square cut from this coast:
the sea side is east (+X), the uplands are west and north.

### Climate
Maritime and storm-prone. Long overcast seasons, short bright spells with low sun, frequent
sea fog in the mornings. The defining hazard is the **surge**: storm tides that push the sea
several metres above normal. People here measure their history in surge lines.

### The name
The "driftline" is the line of debris a surge leaves at its highest point. Barrier crews
paint each surge's driftline on their walls with the year and height. Old lines are low;
new lines are higher. The game's name comes from it, and painted driftlines appear at every
coastal location as storytelling.

### Technology
Mature, practical, slightly worn. Fusion-cell power is common but expensive, so most heavy
plant still runs on grid power from hydro and tidal turbines. Everything is built to be
repaired: bolted panels, exposed services, modular cabinets. No floating architecture;
nothing anti-gravity. Holographic displays do not exist; screens are physical panels.

### Architectural history (three periods)
| Period | Years | Look | Where |
| --- | --- | --- | --- |
| **Survey era** | 2010s-2030s | Dressed stone, brass, timber, riveted iron, domes and arches | Old Observatory core, old quay walls |
| **Authority era** | 2040s-2060s | Board-marked cast concrete, galvanised steel, big simple masses, painted teal steel | Tidewall, pump stations, pylons, relay posts |
| **Corporate era** | 2070s-now | White composite panels, dark machinery, glass, clean lines, controlled green/cyan light | Glasshouse, new additions bolted onto older sites |

Older buildings are never torn down; they get newer equipment bolted on. That contrast
(stone dome with a composite antenna farm; concrete wall with a new control booth) is the
main storytelling device.

### Infrastructure and energy
- **Flood control:** a chain of barriers, sluices and pump stations run by the Meridian
  Hydraulic Authority. Sluice gates are raised radial gates between concrete towers.
- **Power:** tidal turbines in the sluice culverts, a hydro dam in the uplands, an 11 kV
  grid on lattice pylons, transformer yards at every station.
- **Transport:** a coastal road, an elevated freight line on concrete piers, container
  cargo moved by portal cranes. Inland: maintenance tunnels and an underground line.
- **Communications:** relay masts on high ground, dish arrays on the old observatory.

### Organisations (all original)
| Name | Role | Colour / mark |
| --- | --- | --- |
| **Meridian Hydraulic Authority (MHA)** | Public flood-control agency; runs Tidewall | Authority teal on concrete, white sans lettering |
| **Halden Astronomical Trust** | Old scientific trust; built the observatory, now mostly gone | Brass on dark, serif lettering |
| **Verdance Biosystems** | Corporation; climate-resilient crops and seed vaults at Glasshouse | White panels, green lettering, cyan glow |
| **Corvane Power** | Grid and generation | Signal orange |
| **Coast Guard Directorate** | Small military presence: checkpoints, a forward operations post | Olive and black stencils |

### Environmental hazards (visual, not gameplay)
Surge flooding, salt corrosion (rust streaks, white bloom on concrete), sea fog, high wind
(spinning anemometers, flags), cracked repair patches. None of these change gameplay unless
a later, separately tested feature adds it.

### Manufacturing standards (the kit rules)
- Floor height 12 studs, doors 6 x 8 (large 10 x 11), window sill 3.5, parapet 3.
- Ramps and stairs at or under 35 degrees. Ceilings that you walk under are at least 8 high.
- Containers are 12 or 24 long, 8.6 high (two stacked = 17.2, under the 21-stud climb cap).
- Only big readable shapes collide; detail never does (WorldKit rule).

## 2. Material palette
| Role | Material | Colour |
| --- | --- | --- |
| Structure (Authority) | Concrete | light grey 156/158/154, darker wet band at the foot |
| Structural steel | Metal | steel 78/90/104, dark steel 46/52/62 |
| Authority paint | Metal | teal 38/140/150 |
| Safety | SmoothPlastic | yellow 240/186/34, signal orange 232/92/40 |
| Walk surfaces | DiamondPlate, Pavement, Asphalt | dark steel / dark concrete / 62/64/66 |
| Glass | Glass, 0.45-0.55 transparent, no shadow | 160/200/210 |
| Trust (old) | Slate, Cobblestone, brass Metal | stone 176/164/146, brass 170/140/86 |
| Verdance | SmoothPlastic / Glass / Neon accents | white 226/232/230, green 80/220/150 |

The Roblox built-in materials are placeholders for real PBR texture sets (SurfaceAppearance
needs uploaded textures; see the asset list at the bottom).

## 3. Five visual layers
| Layer | What carries it now |
| --- | --- |
| 1 Macro | Arena ground and hills (greybox, still flat colour), the sea basin, distant scenery (not built yet) |
| 2 Architecture | Seawall, gate towers and gantry, pump station shell, tide office, cranes, pipe rack |
| 3 Functional | Doors with frames, ramps with treads and rails, catwalks, cabinets, roof units, vents, lamps |
| 4 Surface | Pour lines, panel joints, tide band, algae, rain streaks, repair patches, stencils, signs |
| 5 Atmosphere | Turning rotors/fans/anemometer, sweeping beacons, pulsing status lights, sliding doors, live screens, spray and steam, interior lighting zones, ambience hooks |

## 4. Tidewall (benchmark location, built)

A Meridian Hydraulic Authority flood barrier at the arena's east edge. The landmark is the
**Sluice 2 gate towers**: two 64-stud concrete towers joined by a teal gantry with TIDEWALL
lettering and sweeping beacons, visible from the drop ship. Two smaller tower pairs mark
Sluices 1 and 3.

### Room by room
| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Seawall crown** (y 24) | Walkway on top of the barrier | Two crown ramps (N, S), pump station roof, observation platform | Ramps to ground; drop into the basin | Gate towers | Concrete, steel rails | Crown flood masts, beacons | Crane rails, bollards, crates | Crown access, Sluice 2 warning | Parapets 3 (land) / 3.5 (sea), barriers; long sightlines |
| **Maintenance gallery** (inside the wall, y 0-10) | Service tunnel along the barrier | Doors G-N, G-S at the ends; G-1 (pump hall), G-2, G-3 (yard) | none | Sluice control niches | Panelled walls, tiled floor | Interior zone, coffered ceiling lights | Water main, cable trays, consoles, live screens | Gallery G-N/G-S, Sluice head screens | Close-range corridor, five exits |
| **Pump hall** (double height) | Two discharge pumps; pump 2 out of service | Roller door N, door S, G-1 to gallery, two doors from the electrical room | Ramp to the south catwalk; catwalks N and S at 12; cross bridge | The two pump housings | Concrete, teal and galvanised steel | Skylight bands (sun), high-bay lamps, bright-interior zone | Pumps, motors, raised discharge pipes, travelling crane, trusses, ducts | Pump Station 2 discharge screen, SWL 40 t, out-of-service tag | Pumps and motors are waist/head cover; catwalks give height |
| **Electrical room** (west block ground floor) | 11 kV distribution | Main west door, two doors into the hall | Ramp up to the control room | Cabinet banks | Tiled floor, steel cabinets | Battens, interior zone | Cabinets with LEDs, cable runs | 11 kV warning | Cabinets as cover, tight angles |
| **Control room** (west block, y 12) | Station control | Ramp from electrical room; doors onto both catwalks | Viewing opening (3.5 parapet, vaultable) into the hall | Surge forecast screen | Panelled, coffered ceiling | Interior zone, screens | Three consoles, screens, abandoned shift log | Tide / surge forecast, grid load | Overlooks the hall; parapet cover |
| **Pump station roof** (y 24) | Plant deck | Flush with the crown | none | Roof fans | Concrete, glass skylights (walkable) | Sun | Two roof units with turning fans, steam vent, beacon | none | Roof units are cover |
| **Intake basin** (sea side) | Flooded intake in front of the wall | Drop from crown, breakwater openings N and S | none | Raised radial gates | Slate bed, shallow water (visual) | Daylight, nav lights | Armour-unit clusters, bollards, spray | Painted surge driftlines on the wall | Armour units as cover; open water is exposed |
| **Observation platform** (crown, north end) | Surge watch | From the crown | none | Glass booth | Concrete deck, glass, steel | Daylight | Viewers, anemometer, console | Surge Watch | Long sightline over the basin |
| **Cargo apron** (south) | Relief cargo staging | Open ground | Containers (8.6 / 17.2, climbable) | Gantry 4 portal crane | Asphalt, painted containers | Flood masts, beacon | Container stacks, sandbag pallets, barriers | MHA container codes, relief cargo stencil | Container maze, mid range |
| **North yard** | Tide office, transformers, pipe rack | Open ground; tide office doors front/back/right | Tide office interior ramp to roof | Pipe rack | Concrete, steel | Beacon, flood masts | 4 transformers, overhead pipes on a rack | Tide Office, T1-T4 11 kV | Transformers as cover; office for close fights |

### Environmental storytelling at Tidewall
- Two painted driftlines on the sea face (surges of '71 and '84), the newer one higher.
- Pump 2 is out of service: hatch open, seal-failure tag, tool crate beside it.
- Repair patches of fresher concrete on the land face.
- Sandbag pallets and a "relief cargo" stencil: the station also supports flood relief.
- A shift log left open on a control console.

### Gameplay validation (how it is checked)
`src/server/World/Validator.luau` runs on Play in Studio only and prints a report to Output:
`[World] Tidewall validation: N/15 routes clear, ...`. It sweeps a character-sized box
(2.2 x 4.4 x 2.2, 1 stud above the feet; 2.4 high for crouch routes) along 15 routes:
every door, both ramps, catwalks, cross bridge, gallery end to end, crown, roof, basin,
breakwater openings. It also flags ramps over 35 degrees and decorative parts that collide.
A FAIL line names the part in the way.

What the validator cannot judge (needs a person in Studio): how it feels, sightlines,
whether fights are fun, whether the slide and mantle *feel* right on these surfaces.

## 4b. Cinder Yard (Major, High loot, built)

Corvane Power's standby coal-and-biomass station in the west of the map (local centre
(-1290, 750), pad y 8, radius 220). Authority-era masonry (2058) with a white 2074 corporate
control-room refit. The landmark is two hyperbolic **cooling towers** (95 high, hollow, four
10 x 11 leg openings) and a 110-stud red-and-white **chimney** with two red beacons; they are
the only persistent parts (145). Everything else streams. Shared builders live in
`World/Structures.luau` (walled building with floors, ramps and parapet, catwalks, tower shells).

### Room by room (local studs, y relative to the pad)
| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Turbine hall** x -50..90, z -25..25, 36 high | Three turbine-generator sets | Big doors W and E (10 x 11), two south doors, north door to the boiler house, floor-2 door from the control bridge | Ramps ground to 12 (south rises east, north rises west), 12 to 24, cross bridge at 24 (x 17..23), roof ramp 24 to 36 through the roof hatch, vertical zipline `CinderYard.HallWest` on the west gable | Turbine sets, skylight bands (walkable glass) | Brick masonry, galvanised steel, diamond plate | Interior zone, 8 hall lamps, window ribbons | Turbines (unit 2 opened, casing on the floor), crane rail and bridge crane, roof fans | UNIT 2 LOCKED OUT, Authority plaque 2058 | Turbines are hard cover; catwalks at 12 and 24 on both long walls |
| **Boiler house** x -50..20, z 25..75, 4 floors, roof 48 | **High point** | Doors W, N, E (ground), S to the hall, bridge door on floor 3 (y 36, z 35) | Two ramp stacks (west rises east/west alternately in lanes z 34/42, east mirrors in lanes z 66/58), vertical zipline `CinderYard.BoilerEast` on the east face | Roof parapet 3, steam vents | Brick, steel | Interior zone, 8 lamps | Boiler drums, crates per floor, roof units | BOILER HOUSE 1, CORVANE POWER lettering | Close interiors; long sightlines from the roof over the ash yard and west fields |
| **Cooling towers** (-130, -60) and (-130, 70) | Round arena fights | Four 10 x 11 leg openings each | none (open sky) | Hyperbolic shells | Concrete | Daylight | Pipe headers (5 high) and a low spray-pond sill | CORVANE lettering | Mid range, grenades |
| **Ash yard** x 60..180, z -160..-40 | Open mid range | Open on three sides | Ash heaps (33 degree wedge ridges, 10 to 18 high), conveyor belt ramp (25 degrees, 4 wide) up to the bridge | Conveyor gantry | Slate ash heaps, steel | Flood masts | Two dump trucks, hopper | none | End zone 30 at (90, -110) stays roof-free |
| **Control block** x 20..80, z -70..-35, 2 floors | Close fights | Front door S, door N, back door E | Internal ramp to floor 2 and a second to the roof, exterior roof ramp on the east side, bridge across the alley to the hall's south catwalk | Glass wall onto the hall side | Brick, white refit panels | Control-room zone upstairs | Consoles with animated screens | CONTROL ROOM, REFIT 2074 | Consoles as cover |
| **Switchyard** x -80..-10, z -150..-80 | Broken sightlines | Fence gaps N, W, S | none | Two gantries | Steel, galvanised | Flood mast | Four transformers (hard cover), fence | SWITCHYARD 2 | Mid range |
| **Gatehouse** (0, -190) | Road end, Z4 landing | Road | Zipline Z4 lands on a 10-stud pole | none | Brick | One lamp | Barrier arm | STATION ON RESERVE, call Corvane dispatch | Small |

### Environmental storytelling
- Standby notice on the gate: station on reserve, call Corvane dispatch.
- Turbine unit 2 opened for maintenance with its casing on the floor and a lock-out sign.
- Coal residue streaks down the conveyor; ash patches on the yard.
- Authority plaque (2058) in the hall next to the clean white 2074 control-room refit.

## 4c. Ferrous Quay (Major, High loot, built)

A rail-served container terminal on the south-east harbour basin (local centre (1750, -650),
pad y 2, radius 220). Coast-freight operator on an Authority-era quay, customs by the Coast
Guard Directorate. Three invented shipping lines (Halcyon Marine, Orrin Freight, Vessin &
Daughters). The landmark is two **portal container cranes** (90 high, booms reaching 60
studs over the water with red-white tips and beacons): the only persistent parts (48).
Terrain keeps the harbour water inside the pad (`terrainWater` in `MapLayout`); the quay
is one concrete apron down to the basin bed. The freight line now ends at grade in the yard
(local (-200, 107)) and the module continues it as two sidings to buffer stops.

### Room by room (local studs, y relative to the pad)
| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Quay** x 88..132 | Long fights along the water | Open | Salt-stained wall 5.5 down to the basin (mantle out), painted ladders | Crane rails, bollards | Concrete | Flood masts | Two straddle carriers (cover) | none | Long along the quay, mid across |
| **Container yard** x -150..90 | Maze of stacks 1-3 high, 12-wide lanes | Lanes on all sides | Stepped stacks (3-high only beside a 2-high), reefer left humming | Stacks | Painted steel | Flood masts | Reach-stacker at the centre | Line codes on block corners | End zone 32 stays an empty bay (single stacks only) |
| **Portal cranes (x2)** at (110, 90) and (110, -80) | Long-range perch, high point | Stair tower (five switchback flights) on the landward side | Deck at 40, machinery house floor 66, roof 75 with parapet 3, vertical zipline on the landward mast | Booms, beacons | Steel | Beacons, house lamps | Winch drum, switchgear | Quay Crane 1 / 2 | Cannot see into the warehouse or office |
| **Terminal office** x -150..-102, z 120..156 | Close fights, roof deck | W front, E back, S side | Two switchback ramp stacks to the roof | Glass curtain wall, white panels | Panels, glass | Interior zone | Vessel board, desks | Terminal Office, Halcyon lettering | Close, long from the roof over the yard |
| **Bonded warehouse** x -100..-20, z -190..-155 | Customs cage = Vault spot | Roller doors N (x2), W door, E door | Two internal ramps to floor 2, exterior ramp to the roof (24) | Cage with seizure notice | Brick, wood crates | Interior zone | Crates, cage | Bonded Warehouse 2 | Close |
| **Rail sidings** z 100 / 112 | Mid fights along the line | Open | none | Buffer stops | Ballast, rails | none | Four parked wagons | End of line | Wagons as cover |
| **Gate house** (-100, 30) | R2 end | Road | none | Barrier arms | Brick | One lamp | Reefer plant (cover) | Gate 2 | Small |

### Environmental storytelling
- Original container lines and codes; one reefer left humming with its door ajar.
- Customs seizure notice on the warehouse cage.
- Chain lashings on the seaward crane legs; salt bloom on the quay wall.

## 4d. Pumpline (Medium, Mid loot, built)

Meridian Hydraulic Authority's lock and pumping station where the river is caught and turned
into the flood canal (local centre (430, 430), pad y 0, radius 170). The river arrives from the
north-west and ends at the pad centre, the canal leaves to the north-east, so Pumpline is the
map's central water crossing. Terrain makes both channels (`terrainWater`); the module builds
the lock around the canal's first 120 studs. The landmark is the **lock gantry**: two teal stair
towers with winch houses (floor 30, roof 42) over the chamber, a portal frame up to 62 with two
sweeping beacons and a pump motor hanging from its hook; the persistent parts (20) are the
buttresses, deck girders and portal. Everything else streams. The freight line (P0-E) crosses
over the river end on a steel truss (no piers in water), and R5 crosses it on bridge B4.

### Room by room (local studs, y relative to the pad)
| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Lock chamber** canal z 50..172, 36 wide, walls 10 | Mid fights, deadly from above | River end upstream, gap in gate 2 downstream, canal ramp B5 on the left wall, chamber ramp (33 degrees) to a gangway over the right wall | Walkways at 1.5 over both gates; painted ladders (6 per side, paint only) | Gate 1 open, gate 2 stuck half shut | Concrete, teal steel | Flood masts on the banks | Silt blocks, hoist, flood marks '71 and '84 | KOLK 1, GATE 2 FAULT | Covered from the sides, exposed from the gantry |
| **Road bridge B4** | The choke | R5 both ends (approaches 14 degrees) | Deck at 4 over the river end and canal head | Parapets 3 | Asphalt, concrete | Flood masts | Stalled MHA truck, staggered jersey barriers | B4 PUMPLINE | Exposed |
| **Lock gantry** (canal frame x +-16..30, z 98..122) | High point | Door S and outer door per tower, deck door on each house | Three switchback flights per tower (30), house roof ramps from the deck (30 to 42), vertical zipline `Pumpline.GantryNorth` on the north tower | Portal frame, beacons, hanging motor | Teal steel | Corridor / control room zones | Winch drums | MHA lettering on the deck girders | Perch over the whole complex |
| **Weir and screen house** (river leg) | Close/mid fights | Walkway at 2 over the weir with ramps on both banks, house doors W/E/S/N | none | Stepped weir, trash screen | Concrete, panels | Masts | Rake carriage, screen drum, cabinets | WEIR 2 | Sandbag line on the north bank |
| **Pump house** x 62..142, z -45..-5 | Close fights | Roller door W, doors S (x2), E and N | Internal ramp to the gallery at 12; exterior stair (35 degrees) to the roof (24, parapet 3) | Three pumps (hard cover) | Concrete | Interior zone | Console, cabinets, steam | MHA PUMP HOUSE 1 | Pumps as cover; the gallery overlooks them |
| **Lock-keeper offices** x -52..-28 and 34..58, z 100..116 | Close fights | Doors S, N and on the walkway side | Roof ramps (12) on the west walls; covered walkway at 12 over the road | Covered walkway | Panels | Bright interior | Desks, cabinets | LOCK KEEPER | Roofs climbable |
| **Pipe yard** and **valve shed** | Mid cover | Open | none | none | Steel | Masts | Pipe sections on cradles, containers, transformer | MHA container codes | Cover rows |

### Environmental storytelling
- Surge marks '71 and '84 painted in the chamber and on the weir.
- Gate 2 jammed half shut with a fault tag; sandbags where the river overtopped the north bank.
- A pump motor lifted out and left hanging from the gantry hook.

## 4e. Low Line Station (Medium, Mid loot, built)

A disused underground freight and passenger station dug into the Shelf ridge (local centre
(-650, 150), saddle y 44, radius 180). A flat mound (`MapLayout.Landforms.StationMound`) makes the
saddle; boxes in `MapLayout.TerrainVoids` cut the hall, concourse, shafts, bores and portal trenches
out of it, and `World/LowLineStation.luau` builds the rooms inside. The landmark is the **vent tower**
(18 x 26 base, balcony at 30, core and louvred shell up to 60, red aircraft lights); the persistent
parts (22) are the shell, louvres and beacons. The freight line (P0-E) crosses overhead on its
viaduct (deck 56, no piers inside the portal trenches).

### Room by room (local studs, y relative to the saddle)
| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Saddle plaza** | Open ring fights | All sides | Two stair shafts, canopy | White canopy 60 x 22 (roof 10) | Concrete, white metal | Daylight | Kiosk, bollards | LOW LINE, FREIGHT ONLY | Kiosk and shaft walls |
| **Stair shafts** x -30..-16 and 16..30, z 22..46 | Choke into the station | Surface landing (the stairwell is open to the sky), door S to the concourse | Three 30 degree flights (-28 to 0) | none | Concrete | Interior | Lamps | PLATFORMS | Corners |
| **Concourse** mezzanine -28, 80 x 40 | Mid fights over the tracks | Both shaft doors, end ramps (33 degrees) to the platform | Ticket office (rack), central void with balcony rails, two cross bridges | Ticket barriers | Light concrete | Bright interior | Fare gates, timetable | TICKETS, FREIGHT TIMETABLE | Office and gates as cover |
| **Platform hall** x -90..90, z -20..20, floor -40 | Close fights, the dark core | Concourse ramps, four bore mouths | Island platform at -39 | Parked freight wagon (north track) | Concrete, tile | Dark interior zone | Benches, columns every 15 | PLATFORM 1 and 2 | Wagon, columns, benches |
| **Bores** x 90..150 and -150..-90 (18 wide, 20 high) | Long sightlines | Hall, portal trenches | Maintenance walkways at -37, cross passages at +-105 and +-145 | Portal head walls | Concrete | Corridor zone | Maintenance cart (east) | LOW LINE, LINE CLOSED | Divider wall, cart |
| **Vent shaft head** x 92..108, z -22..-6 | Surface access | Open | Vertical zipline `LowLine.VentShaft` from the east bore (rail-guarded shaft) | Louvres, beam | Steel | Daylight | none | VENT SHAFT 2 | Railing |
| **Vent tower** x -64..-40, z -56..-30 | High point | Door S, balcony | Three flights (0 to 30), vertical zipline `LowLine.TowerOutside` on the south face with a bridge | Tower core, shell, beacons | Concrete | Interior | none | VENT 1 | Balcony ring of 3 studs plus a 3 stud parapet |

### Environmental storytelling
- Passenger service suspended; the timetable lists only freight movements.
- A flood line on the platform walls, a maintenance cart left in the east bore.

## 4f. Basalt Cut (Major, High loot, built)

The Authority's armour-stone quarry (local centre (-300, -1450), rim y 30, radius 220). The pit is
terrain (landform `BasaltPit`: floor -60, benches -45/-30/-15, rim bench 0 in local y) with a haul
road spiral cut into it (`BasaltPit.road`, 16 wide, 7 degrees, from the south-east rim to the floor).
`World/BasaltCut.luau` builds the **crusher tower** (stair tower x 4..36, z 34..66 with ten 30 degree
flights from -60 to the roof deck at 40, stilts, crusher house on the deck at 0, feed hopper), the
conveyor bridge from the roof deck to a support tower on the north rim, and the rim buildings: site
office, workshop (truck on a lift), weighbridge hut and the dug-in blasting magazine (Vault spot,
terrain void). Pit props: dump trucks, armour units marked TIDEWALL S2, siren posts, a collapse
barrier on bench 3. Vertical zipline `BasaltCut.Crusher` on the tower's west face; the long line Z5
starts on the roof deck (high point, parapet 3).

## 4g. Saltworks (Medium, Mid loot, built)

A salt cooperative plant on a flat basin (local centre (-1180, -1070), pad y 4, radius 200). The
landmark is the 140 stud banded smokestack (persistent) and three silos (30 high, catwalk rings at
18). Spaces: the two-floor processing hall (4 doors, internal ramp, vats and a conveyor as cover,
exterior roof stair, pipe rack to silo 1), the silo spiral ramp to the top of the middle silo (high
point, parapet 3) plus the vertical zipline `Saltworks.Silo2`, six evaporation pools (low walls with
gaps, one drained with a parked excavator), two climbable brine tanks, the office with a roof ramp
(beacon and console), and the warehouse (mezzanine ramp, bagged-salt cover, loading dock).
Storytelling: salt crust, harvest schedule board, load-shedding notice from Corvane Power.

## 4h. Highstep (Medium, Mid loot, built)

The map's residential district (local centre (-1650, -250), pad y 20 = the bottom terrace, radius
200): five terraces (terrain landform `Terraces`, faces now linear so the retaining wall panels lie
flat), each with a street and rows of two-unit houses facing east (2 floors of 12, internal
switchback stair to the roof in the first unit, 25 deep). Public stairways (8 wide, 34.5 degrees)
climb every face at z -150, 0 and 150. T3 has the corner shop and clinic, T5 the plaza (kiosk,
benches, bus shelter) and the **water tower** (landmark: teal-banded tank on four legs, gallery at
100, top 132). The vertical zipline `Highstep.Tower` runs plaza to gallery; the long line Z4 starts
on the gallery; the funicular `Highstep.Funicular` runs T1 to T5 from masts at y 24 and 100.
Storytelling: washing lines, a boarded-up row with an eviction notice, chalk drawings, surge relief
notices.

## 4i. Gannet Point (Medium, Mid loot, built)

The Coast Guard Directorate's forward post on the north-east headland (local centre (1500, 1850),
pad y 30, radius 170; the sea cliff starts at pad x ~190). A 6 high perimeter wall (square, gates
W and S, rubble breaches N and E), the **signal tower** (landmark, 20x26 footprint rather than the
spec's 20x20 so the switchback runs have landings; 5 floors of 12, lantern room at 60 with a
spinning lamp and radar arm, parapet 3 = high point), the half buried command bunker (floor -6,
roof 6, terrain voids in `MapLayout`, ramps at both ends, roof ramp, footbridge from the roof to the
tower's floor 1, ops room with map table), two barracks (roof ramps), a helipad, the garage with a
mezzanine ramp, and the cliff path: one 30 degree flight from the east breach down to the beach plus
the zipline `GannetPoint.Cliff`. `GannetPoint.Tower` is the vertical line on the tower's north
face. Deviations: the cliff path is a single straight flight (the cliff is steeper than any
walkable ramp, so it overhangs the terrain), tower 20x26. Storytelling: half closed storm shutters,
sign-in board with crossed-out names, rescue boat on a trailer, rescue sector map table.

## 4j. Relay Ridge (Minor, Low loot, built)

The Coast Guard relay and radar station on the hill summit in the south-east (local centre
(1070, -1290), pad y 20, summit plateau r 70 at world y 110, radius 160). Landmark: the 160 stud
red-white lattice mast (persistent, beacons at 60, 120, 160) on a platform at world 122, and the
radar dome on the operations bunker roof. The bunker has a lower floor dug into the summit (world
98, terrain void in `MapLayout`) and an upper floor at 110 with doors S (road side) and W (antenna
farm), an internal ramp, and an exterior ramp on the south face to the roof (122, parapet 3 = high
point). A 6 wide bridge runs from the roof to the mast platform, where Z1 starts at (1040, 122,
-1260). The vertical zipline `RelayRidge.Bunker` runs plateau to roof on the east face. Also a
generator shed with fuel cans, an antenna farm of thin masts with a tangled drone, and stencilled
signs. Deviations: the service road is the end of R4 (it now spirals clockwise up the hill to the
plateau instead of stopping at the "hill foot", which is half way up the hill), because a separate
R4b could not share R4's height profile; the road is 20 wide (global `MapConfig.Road.Width`), not 12.

## 4k. Copperline (Minor, Low loot, built)

Corvane Power's 11 kV substation and pylon yard (local centre (600, 1350), pad y 12, radius 140).
Landmark: three 70 stud lattice pylons along a line (cross arms with insulators, conductors with
orange aircraft balls). Pylons 1 and 3 have a railed platform at 70 (Z2 ends on pylon 1 at
(560, 82, 1330), Z3 starts on pylon 3 at (650, 82, 1380)) plus the vertical zips
`Copperline.Pylon1` and `Copperline.Pylon3` (column on the south side, fence gap on the west).
The fenced switchyard (gaps every 30) has six transformers (humming, `Machine.Generator` cue),
four gantries and cable ducts; the control building (relay panels, doors S and W) has a roof ramp
on the north face; the spool yard has cable drums and a crane truck. R3 passes through the pad and R5
ends on it, so `Map.spec` lists both as allowed crossings. Deviations: the cable "trenches" are
2 high raised ducts (terrain cannot be dug 2 deep without a void for each), the three pylons run
on the diagonal (-40,-20), (5,5), (50,30) because Z2 and Z3 fix the first and last positions.

## 4l. Gale Row (Minor, Low loot, built)

Corvane Power's wind farm service yard on the plateau (local centre (1000, -250), pad y 24, radius
150). Landmark: four 110 stud turbines (towers persistent, rotors 80 across turning via
`DriftlineSpin`, red nacelle beacons), each with a small base room and a door. The two-floor
service building (control room and stores, internal switchback ramps, exterior ramp on the south
face, vertical zip `GaleRow.Service` on the north face) has the roof as high point (24, parapet 3).
The blade yard has three 55 long spare blades on cradles (one storm damaged, tagged for return) and
a nacelle on a transport frame with crates to climb. The freight line runs through the centre:
**`RailPath.Halts` lowers the deck to 0.6 above the ground within 80 studs of the centre** (the grade
limit ramps it back up over about 200 studs on each side, parapets are skipped there), so the rail halt
is a true at-grade stop with a platform (ramps at both ends), shelter, bench and signal on the east
leg. Also the substation kiosk (fenced, humming) and a Corvane van with its doors open. R2 passes
through the pad (listed in the `Map.spec` crossing table). Z1 ends outside the pad at (980, 30, -430) and
needs no structure here.

## 5. Other locations

| Location | Status |
| --- | --- |
| Tidewall | Built (benchmark). Not yet tested in Studio by a person. |
| Glasshouse | Built (section 6). Not yet tested in Studio by a person. |
| Old Observatory | Built (section 7). Not yet tested in Studio by a person. |
| Cinder Yard | Built (section 4b, `World/CinderYard.luau`, spec P1). Not yet tested in Studio by a person. |
| Ferrous Quay | Built (section 4c, `World/FerrousQuay.luau`, spec P3). Not yet tested in Studio by a person. |
| Pumpline | Built (section 4d, `World/Pumpline.luau`, spec P2). Not yet tested in Studio by a person. |
| Low Line Station | Built (section 4e, `World/LowLineStation.luau`, spec P4). Not yet tested in Studio by a person. |
| Basalt Cut | Built (section 4f, `World/BasaltCut.luau`, spec P6). Not yet tested in Studio by a person. |
| Saltworks | Built (section 4g, `World/Saltworks.luau`, spec P5). Not yet tested in Studio by a person. |
| Highstep | Built (section 4h, `World/Highstep.luau`, spec P8). Not yet tested in Studio by a person. |
| Gannet Point | Built (section 4i, `World/GannetPoint.luau`, spec P9). Not yet tested in Studio by a person. |
| Copperline | Built (section 4k, `World/Copperline.luau`, spec P11). Not yet tested in Studio by a person. |
| Gale Row | Built (section 4l, `World/GaleRow.luau`, spec P12). Not yet tested in Studio by a person. |
| Relay Ridge | Built (section 4j, `World/RelayRidge.luau`, spec P7). Not yet tested in Studio by a person. |
| Distant scenery | Built (section 10, `World/Backdrop.luau`). Not yet seen in Studio. |


### Further location concepts (not built)
Energy plant (Corvane tidal hall), Coast Guard forward operations post, underground
transit station, fabrication works, container freight hub, terraced residential district,
research lab, relay tower, mountain installation, maintenance tunnel network.

## 6. Glasshouse (built)

Verdance Biosystems' climate-crop station near the middle of the arena. Landmark: the
**greenhouse chamber**, an 80-stud single-skin glass barrel vault, 36 high, with white
ribs, a green ridge light and GLASSHOUSE lettering; inside, a glowing **climate column**.
Second landmark: a white water tower with VERDANCE lettering. Glass is one layer only,
never casts shadows, and collides (you can't shoot through it).

| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Chamber floor** | Growing bays | Big doors W and E, glass corridor S, two side doors S, two doors N | Ramps to both mezzanines | Climate column | Glass, white composite, dark resin floor | Daylight through the vault, grow lights, column glow, bright-interior zone | Planting beds with irrigation, misting, end-wall fans | Bay A / Bay C crop signs, climate readout | Beds 2.6 high (crouch cover), planters with small trees; plants never block bullets |
| **Mezzanines** (y 12) | Service walkways | Ramps, the cross bridge, east door to the deck | Drop to floor | View down the chamber | Diamond plate, white columns | Daylight | Misting nozzles | none | Height advantage over the beds |
| **Glass corridor** | Link to the lab | Chamber door, lab door (auto door) | none | none | Glass walls and roof, white frames | Cyan strip | none | Green floor line | Exposed: glass all round |
| **Lab, ground floor** | Germplasm lab | Corridor door, two south doors, west door | Ramp to the control room | Island benches | White composite, tiled floor, slate bench tops | Ceiling panels, interior zone | Benches with microscopes and samples, freezer cabinets | Lab 3, quarantine notice | Benches as waist cover |
| **Control room** (lab, y 12) | Climate control | Ramp | Window bands look into the chamber | Climate screen | Panelled, coffered ceiling | Interior zone, screens | Consoles, server cabinets | Chamber climate screen | Overlooks the chamber's south side |
| **Climate plant** (north) | Water and cooling | Open ground | Tanks (14 high) are climbable | Water tower | White tanks, galvanised chillers | Flood masts | 3 greywater tanks, 3 chillers with fans, pipes into the chamber | W-1..W-3 greywater | Tanks and chillers as hard cover |
| **Seed vault** | Seed bank | Front door (6 x 8) | Earth berms (~30 degrees) up to its roof | Round vault door | Concrete, grass berms | Cyan strip, interior zone | Seed racks | Seed Vault 3, -18 C | Close-quarters room |
| **Observation deck** (east, y 12) | Visitor deck | Ramp from the ground, door from the north mezzanine | none | none | Diamond plate, glass windbreaks | Flood mast | none | Observation sign | Overlooks the east approach |

Storytelling: line 7 samples are on quarantine hold (notice and a sealed red case on a
bench); crop bays are labelled for drought and salt tolerance, which is why Verdance is
on a surge coast.

## 7. Old Observatory (built)

The Halden Astronomical Trust's survey station on a 12-high rock plateau in the north of the
arena, taken over twice. Three construction periods side by side: **survey-era** limestone
drum, copper dome, brass and timber (2030s); **Authority-era** concrete data annex and a
service tunnel cut through the plateau (2050s); **corporate** antenna farm, white uplink
cabin and a red-and-white lattice mast (2070s). Landmarks: the copper dome with its open
slit and the brass telescope pointing out of it; the 50-stud mast with red beacons.

| Space | Purpose | Ways in / out | Vertical links | Landmark | Materials | Light | Machinery / props | Signage | Cover / readability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Plateau top** | Site grounds | West ramp, south road ramp, north ramp, trench ramp from the tunnel; 12-high cliffs are climbable all round | Drop into the trench or off the cliffs | Dome, mast | Basalt rock, grass, gravel path | Flood masts (warm and cool) | Dishes on plinths, uplink cabin, viewer | Survey station road sign, uplink lease | Plinths, cabin and storehouse as cover; long views west from the balcony |
| **Dome floor** | Telescope hall | South door, east door | Ramp to the gallery ring | Brass telescope on its stone pier | Limestone, timber floor, copper, brass | Brass sconces, sky through the slit, interior zone | Telescope, chart table with star catalogue, plate cabinets, crates, tarp | Dedication plaque, dome-drive fault tag | Pier is hard cover in the middle; windows are glazed slots |
| **Gallery ring** (y 20) | Observing gallery | Ramp | Drop to the floor | View of the telescope | Timber, brass brackets | Sconces | none | none | Height over the dome floor |
| **Data annex** (2 floors) | MHA seismic and tide relay | Front, left (towards the dome), back | Standard kit ramp to floor 2 and roof | none | Board-marked concrete, teal trim | Interior | Server cabinets, tide-gauge screen, cable runs | MHA data annex | Kit windows (sill 3.5, vaultable) |
| **Service tunnel** (ground level, through the plateau) | Cable and access tunnel | Portals east and west, trench ramp up | Trench ramp to the plateau top | Concrete portals | Concrete ribs, rock | Warm tunnel lamps, interior zone | Cabinets, generator, water main, cables, uplink-queue screen | Service Tunnel T-1 | Long straight corridor: one fast but exposed route |
| **Storehouse** (1 floor) | Survey-era store | Front, right | Kit ramp to roof | none | Cobblestone, brass trim | Interior | Crates | none | Small close-range building |
| **West balcony** | Panoramic edge | Along the west cliff | West ramp | none | Stone balustrade | Warm flood mast | Brass viewer, anemometer | none | Balustrade is 3-high cover |

Storytelling: the dome drive has failed and the telescope sits under a tarp; the Authority
patched concrete where its annex meets the old stone; the corporate dishes run their cables
across the grass to a leased cabin.

## 8. Performance approach
- The arena model is persistent (the drop ship must see it); location **detail** goes into
  a separate streamed model (`DriftlineWorldDetail`), so a phone only loads detail near it.
- Small detail is tagged `DriftlineDecor` and hidden on the Low preset.
- Detail parts never collide, never take queries and (mostly) don't cast shadows.
- Lights: only a few shadow-casting lights per space; most fill lights have Shadows off or
  short ranges.
- Animation runs on the client, only within 320 studs (140 on Low), screens only within 90.

## 9. Required external assets (not made, not uploaded)
- PBR texture sets (concrete board-marked, painted steel, galvanised, diamond plate, glass
  grime) as SurfaceAppearance / MaterialVariant: need Studio import + upload by the owner.
- Ambient audio is handled by the sound thread (`DriftlinePoi`, `DriftlineAudioSource` hooks
  are already set on Tidewall's model, pumps, rotors and fans).
- A proper water shader/texture for the basin (currently a semi-transparent glass part).

## 10. Distant scenery (built)
`src/server/World/Backdrop.luau` builds the persistent model `DriftlineBackdrop` around the
arena square (called at the end of `Arena.build`). Everything is far outside the playable
square, with CanCollide, CanQuery and CastShadow off, so it cannot touch gameplay.

- Land, beach and sea tiles beyond the arena edge (each tile at most 2048 studs).
- Mountain ranges west and north: 45 degree ridges with a shoulder each, snow above
  560 studs, colour fading to blue-grey with distance (aerial perspective).
- Corvane hydro dam in a northern valley, a south-west city with lit window bands,
  two villages, relay masts with red beacons, the coastal barrier continuing past Tidewall,
  a tidal turbine array offshore and a freight bridge.
- About 700 parts, all large. Untested in Studio: check it reads well with the Canyon,
  Glacier and Coast presets and through the Atmosphere haze, and that it stays far enough
  out that the drop ship never flies through it.

Preview renders (Blender Cycles, from `tools/harness/world_export.luau`) are only a check of
shapes and colours; they do not show Roblox lighting.
