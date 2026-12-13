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

## Greybox, camps, rail and markers (P0-E)

- Locations without an authored module get a deterministic block-out (`src/server/Map/Greybox.luau`): hollow
  buildings with two 6 x 8 doors, floors every 12 studs and a 35 degree exterior ramp to the roof, plus a landmark
  tower. The 12 camps (`DriftlineCamp = "C1"`...) get 2-4 huts or containers. A real module (`World.get(name)`) replaces
  the greybox automatically.
- Freight rail: `src/shared/Map/RailPath.luau` (geometry) and `src/server/Map/Rail.luau` (deck, piers, parapets,
  stairs, 8 wagons). The Low Line tunnel is left to its own package; the deck passes over the saddle.
- Markers (`src/server/Map/Markers.luau`): loot spots, respawn beacon / ring console / survey beacon sites and 12
  care package sites, following the contract in `docs/specs/full-map.md` section 7. To see them in Studio set the
  Workspace attribute `DriftlineShowMarkers = true` (Low grey, Mid blue, High purple, beacons green, consoles orange).
  Built locations take their numbers from `src/server/World/Markers/<Location>.luau` (hand-placed `extra` spots go there).

## Ring end zones and out of bounds (P0-C)

With terrain on, each match picks one of 36 end zones (`MapLayout.EndZones`, weighted) and builds the rings backwards
from it, so every ring contains the next and keeps at least 60% playable ground. Output prints
`[Ring] end zone #N (Kind) at x, z`. In Studio, set Workspace attribute `DriftlineForceEndZone` to 1-36 to force one.
Standing out of bounds (west uplands above the cliff line, north ridge outside the gorge, the sea, above y 260) shows
"RETURN TO THE COMBAT AREA" and eliminates you after 15 s; skydiving and the ship are exempt.

## Minimap terrain picture (P0-D)

`MapShading.newJob(size)` samples `MapHeight` per pixel (row 0 = north, +Z) and shades it (height ramp, water, hill shading with light from the north-west, then pads, roads and the dashed rail). `Minimap:_resetBase` starts it once per session for the arena; `MapImage` steps it 4 ms per frame, then shows an EditableImage (512 px). Without "Enable Mesh / Image APIs" it falls back to a 64 x 64 Frame grid. Test the fallback with `HudConfig.Minimap.ForceFrameFallback = true`. Deviation from the spec: the EditableImage is kept alive instead of converting it with `CreateDataModelContentAsync`.
