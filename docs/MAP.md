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
| `src/server/MapSliceMain.server.luau` | Builds the slice on Play |

## Known limits of this blockout

- POIs are ~180 m apart; the full map should space big POIs 300-500 m apart.
- Mesa cliffs are too tall to climb. The full map needs ziplines or ramps up to high ground.
- Doors are open gaps; real doors (open, close, break) come later.
- No loot, ring or map objects yet; those come from the match-loop work.

---

# Full map (the match arena, "Sallow Coast")

The battle royale arena at (0, 0, 9000) is now smooth Terrain with the real layout: boundary
ridges, the Shelf, hills, a river that becomes a flood canal, a tidal inlet, a beach, and six
roads with bridges. Spec: `docs/specs/full-map.md` and `docs/specs/map/p0a-foundation.md`.

## How to see it

1. Press Play in Studio. In Output look for `[Map] terrain: N chunks ...` and `[Map] ready in N s`
   (the goal is under 45 s). The lobby works while it builds; the match countdown waits for
   `Workspace.DriftlineMapReady`.
2. Start the short debug match (automatic in Studio), jump from the ship and land anywhere.
3. Free camera for screenshots: Shift+P in Studio, or fly over after the drop.
4. Compass: **N is +Z**. Look from Glasshouse toward Old Observatory and the compass reads N.

## Where things are

| File | What it does |
| --- | --- |
| `src/shared/Map/MapConfig.luau` | Every tunable (voxel size, water levels, road width, outcrops, ...) |
| `src/shared/Map/MapLayout.luau` | All layout data: 15 locations, 12 camps, river, canal, inlet, roads, rail, crossings, landforms, ziplines, balloons |
| `src/shared/Map/MapHeight.luau` | The terrain function `sample(x, z) -> height, material, water`. Same answer on client, server and in tests |
| `src/server/Map/MapTerrain.luau` | Writes the terrain in 64 x 64 column chunks and the water look |
| `src/server/Map/Network.luau` | Canal walls, bridges B2, B3, B5, B6, road cut X1 walls |
| `src/server/Match/Arena.luau` | Builds terrain, network, locations (authored or greybox) and sets `DriftlineMapReady` |
| `tools/harness/map_check.luau` | Lune report: timing, outcrop count, slope histogram, ASCII map, optional height image |

Coordinates are studs from the arena centre; +X east, +Z north.

## Quick way back

Set `MatchConfig.Map.UseTerrain = false` for the old flat greybox ground (random hills and rocks).

## Checking the map without Studio

```
rojo build default.project.json --output Driftline.rbxl
lune run tools/harness/map_check Driftline.rbxl heights.pgm
lune run tests/run Driftline.rbxl Map
```

## If terrain generation is too slow (baked fallback)

Generation is expected to take roughly 10-25 s. If Output shows `[Map] terrain` above 45 s on a
live server, bake it once in Studio: run the generator from the command bar, copy the region
with `Terrain:CopyRegion`, save it under `ServerStorage` as `DriftlineTerrain`, and have
`MapTerrain` paste it with `Terrain:PasteRegion` instead of generating. This is not built yet; it
is only needed if the time budget is blown.

## Streaming

`default.project.json` turns on `StreamingEnabled` (min radius 64, target radius 1024,
opportunistic stream-out, improved model streaming, pause outside the loaded area). The arena
model stays persistent for now so the drop ship sees every location; later packages move
detail to streamed models.
