# Map slice

A first ~450 m slice of Driftline's map, built by code on every Play: canyon terrain, two
points of interest and a small site between them. It is a blockout: the shapes, sizes and
routes are what matter, not the art.

## How to get there

Press Play, turn around, and step on the glowing teal **TO MAP SLICE** pad behind the spawn
(next to the lookdev area). You arrive at Relay Post, the hilltop with the radio mast. The
**BACK TO COURSE** pad there takes you back. The map takes a few seconds to build after you
press Play; the Output window prints `[Map] Map slice built in ... s` when it's ready.

## What's in it

| Place | Theme | Fights |
| --- | --- | --- |
| **Saltworks** | Salt plant on a flat basin: two-floor processing hall, office, warehouse, three silos with a pipe rack, white evaporation pools, a 140-stud smokestack | Close (interiors), mid (yard), long (from the roofs and pipe rack) |
| **Hollow Rest** | Village of seven houses around a plaza, water tower | Close and rooftop fights |
| **Relay Post** | Hilltop with a 160-stud radio mast, a bunker and containers | Long sightlines down to both POIs |

Around them: a sandy dry wash that snakes across the slice (fast, exposed rotation route),
two gentle hills, five mesas, and rock cliffs at the edges. Rocks are scattered on open
ground for cover roughly every 15-25 m.

## Building kit

Every building uses the same measurements (`src/server/MapSlice/Kit.luau`), so movement and
gunplay feel the same everywhere:

| Piece | Size |
| --- | --- |
| Floor height | 12 studs (~3.4 m) |
| Door | 6 wide x 8 high |
| Window | 4 wide, sill at 3.5 studs (vaultable) |
| Roof parapet | 3 studs (cover, mantle-able) |
| Ramp between floors | ~35° (walk limit is ~45°) |

A ramp along each building's left wall connects every floor and the roof. One-floor roofs
(12 studs) are under the ~21 stud climb cap, so you can also climb onto them from outside.

## Files

| File | What it does |
| --- | --- |
| `src/server/MapSlice/init.luau` | Layout (where everything goes), cover rocks, travel pads |
| `src/server/MapSlice/TerrainGen.luau` | Terrain height and materials |
| `src/server/MapSlice/Pois.luau` | The three places |
| `src/server/MapSlice/Kit.luau` | The building kit and props |
| `src/server/Map.server.luau` | Builds the slice on Play |

## Known limits of this blockout

- POIs are ~180 m apart; the full map should space big POIs 300-500 m apart.
- Mesa cliffs are too tall to climb. The full map needs ziplines or ramps up to high ground.
- Doors are open gaps; real doors (open, close, break) come later.
- No loot, ring or map objects yet; those come from the match-loop work.
