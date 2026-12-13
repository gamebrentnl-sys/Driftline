# P0-A Map foundation: layout data, terrain, roads, Arena integration

Parent spec: `docs/specs/full-map.md` (read §3, §4, §5.1-5.2, §9, §10, §11 first).
Package size: L. Builder: Sonnet. Depends on: nothing. Blocks: every other map package.

## 1. Goal

Replace the flat greybox ground of the match arena with smooth Terrain shaped like the
Sallow Coast: boundary ridges, the Shelf, hills, a river that becomes a canal, a tidal
inlet, beach and dunes, roads and bridges. Put every number about the map in one shared
data module so the terrain, the ring, the minimap, the loot system and later location
builders all read the same layout. The three built locations (Tidewall, Glasshouse, Old
Observatory) must stay exactly where they are and keep working.

Feel: when you land anywhere outside a location you stand on natural ground with gentle
rolls, small rock outcrops for cover, and you can see where the next location is.

## 2. Scope

In scope:
1. `src/shared/Map/MapConfig.luau` (tunables, full-map §13 keys that P0-A uses).
2. `src/shared/Map/MapLayout.luau` (all layout data, schema in §4).
3. `src/shared/Map/MapHeight.luau` (deterministic terrain function, §5).
4. `src/server/Map/MapTerrain.luau` (writes terrain, §6).
5. `src/server/Map/Network.luau` (roads are painted by MapHeight; this builds **bridges
   B2, B3, B5, B6, the canal walls and ramps**, and the road-cut retaining walls at X1;
   B1 belongs to Headwater, B4 to Pumpline, T1 to Low Line Station).
6. Changes to `src/server/Match/Arena.luau` (§7) and the map-ready gate in `MatchService` (§8).
7. North fix in `src/client/Hud/Compass.luau` and `src/client/Hud/Minimap.luau` (§9).
8. Streaming properties in `default.project.json` (§10).
9. Tests: `tests/specs/Map.spec.luau`, `tools/harness/map_check.luau` (§12).
10. `docs/MAP.md`: add a "Full map" section (short, plain language, how to see it).

Out of scope (other packages): greybox placeholders for unbuilt locations and the rail line
(P0-E), ziplines/balloons (P0-B), ring end zones/OOB (P0-C), minimap terrain layer (P0-D),
any location building (P1-P13), loot. Do **not** touch the map slice at (2600, 0, 300) or
its terrain; never call `Terrain:Clear()`.

## 3. Files it plugs into

| File | Today | Change |
|---|---|---|
| `src/shared/Match/MatchConfig.luau` | `Map.Center`, `SizeMeters`, `BuildGreybox` | Add `Map.UseTerrain = true`; keep the rest |
| `src/server/Match/Arena.luau` | Ground tiles, random hills/rocks, `AREAS` | §7 |
| `src/server/World/init.luau` | Location registry | Unchanged (P1+ add entries) |
| `src/server/MapSlice/TerrainGen.luau` | Column-by-column WriteVoxels | Read it; copy the chunk approach, do not import it |
| `src/server/Match/MatchService.luau` | Lobby countdown starts when enough players | Wait for `DriftlineMapReady` |
| `src/client/Hud/Compass.luau`, `Minimap.luau` | -Z = north | +Z = north |

## 4. MapLayout schema

Pure data, no Instances, no Roblox datatypes except none at all: use plain tables
`{x = , z = }` and numbers so Lune tests and the client can require it cheaply. Units are
local studs relative to `MatchConfig.Map.Center`; `y` is world Y (centre Y is 0).

```lua
export type Point = { x: number, z: number }
export type Location = {
	name: string,         -- exact display name, also the World registry key
	x: number, z: number, -- centre
	groundY: number,      -- pad height (for "custom" pads: reference height for the greybox)
	radius: number,       -- clear radius
	class: "Major" | "Medium" | "Minor",
	tier: "Low" | "Mid" | "High",
	pad: "Flat" | "Custom", -- Custom = a landform (terraces, pit, summit) shapes the ground
	padMaterial: string,  -- terrain material name for the flat pad, e.g. "Concrete"
	color: { number },    -- greybox colour RGB
}
export type Camp = { id: string, x: number, z: number, groundY: number, radius: number }
export type Polyline = { id: string, points: { Point }, width: number }
export type Crossing = { id: string, x: number, z: number, kind: string, width: number, deckY: number? }
export type EndZone = { x: number, z: number, kind: string, weight: number } -- P0-C fills this
export type Box = { minX: number, maxX: number, minZ: number, maxZ: number, minY: number?, maxY: number? }
```

`MapLayout` fields: `Locations` (array, full-map §3.2, 15 entries, built ones with their
exact fractional positions: Tidewall 1285.714/964.286, Glasshouse 107.143/-214.286, Old
Observatory -107.143/1392.857), `Camps` (§3.3, radius 60 each), `River`, `Canal`,
`Roads` (R1-R6 polylines, see §5.6), `Rail` (polyline, P0-E uses it), `Crossings`
(B1-B6, T1, X1, X2), `Ziplines` and `Balloons` (full-map §5.4-5.5, P0-B uses them),
`Landforms` (§5.2), `Inlet` (Box), `TerrainVoids` (list of oriented boxes `{cx, cy, cz,
sx, sy, sz, yaw}` in local studs, world y; empty now, P4/P6/P7/P9 add tunnels and bunkers),
`EndZones` (empty table; P0-C fills it), `OutOfBounds` (empty; P0-C). Helpers: `MapLayout.location(name)`, `MapLayout.toWorld(x, y, z) -> Vector3`
(the only function allowed to use a Roblox datatype; guard it so Lune can call it).

Road polylines (x, z waypoints; width 20; checked against the river, canal, inlet and
location radii on 2026-12-13 by the spec writer):
- R1 coast road: (1500, 1700) (1400, 1350) (1150, 1260) (1010, 1060) (980, 800) (1050, 600)
  (1400, 450) (1700, 300) (1680, -350) (1650, -900) (1300, -1150). Passes west of Tidewall
  (≥ 290 from its centre) and crosses the canal on bridge **B6 at (1000, 1043)**.
- R2 cross road: (-1600, -100) (-1150, 60) (-850, 120) (-650, 220) (-420, 120) (-120, -80)
  (300, -180) (800, -260) (1100, -380) (1450, -560) (1650, -620). Crosses the Shelf at the
  Low Line saddle (y 36).
- R3 north road: (-1180, 900) (-760, 1071) (-400, 1250) (-140, 1180) (300, 1300) (600, 1300)
  (900, 1250) (1150, 1260). Crosses the river on **B2**; joins R1 at (1150, 1260).
- R4 south road: (-1100, -1200) (-650, -1300) (-150, -1250) (450, -1550) (850, -1400) (1000, -1330).
  Runs along Basalt Cut's north rim; P7 adds the spiral up Relay hill.
- R5 canal road: (150, 0) (330, 280) (430, 430) (450, 650) (500, 1000) (600, 1250). Crosses the
  channel inside Pumpline on **B4** (built by P2), then runs north in the wedge between river
  and canal.
- R6 gorge road: (-1060, 1700) (-900, 1550) (-650, 1650) (-350, 1450) (-250, 1400). Starts on
  Headwater's east bank (no river crossing) and ends at Old Observatory's west ramp.

Validate every road in the Lune check (§12): grade ≤ 15°, never in water except on a
crossing, and never through a Flat location's pad core except where it ends there or the
list above says "via". If a waypoint fails, move it the smallest amount that passes and
report the new value.

## 5. MapHeight: the terrain function

`MapHeight.sample(x, z) -> (height: number, material: string, water: number?)`, where
`water` is the water surface Y if this column has water, else nil. Must be pure and
deterministic (same input → same output on client, server, Lune). Use `math.noise` with
fixed offsets (seed 1207 → add 1207.37 to inputs). Compose in this order:

### 5.1 Base ground
`base = 4 * noise(x/380, z/380) + 2 * noise(x/120 + 50, z/120 + 50)` (range ≈ ±6).

### 5.2 Landforms (combine with `max`, each returns a height or -inf)
| Id | Kind | Data | Profile |
|---|---|---|---|
| L1 West uplands | `edge` | side W, start x = -1850 | rises at 35° to y 120, then 52° to 400 (cap). Continues 300 studs past the square |
| L2 North ridge | `edge` | side N, start z = 1950; **gap** x -1240 … -960 (river gorge: gorge floor y 6 beside the river channel, 40° walls up to the ridge) | same profile |
| L3 South hills | `edge` | side S, start z = -1900 | 28° up to y 120, flat-ish tops (noise ±8); cliffs only beyond the square |
| L4 East beach | `coast` | x > 1850 | linear from y 4 at x 1850 to y -2 at x 2143; dunes: + 6 × max(0, noise(x/60, z/90)) for x 1850-2050 |
| L5 The Shelf | `ridge` | A (-400, -560), B (-950, 700), crest 60, crest half-width 60, flank 34°, end taper 200 | saddle: crest lowered to 44 within 150 of Low Line (-650, 150) |
| L6 Relay hill | `hill` | (1070, -1290), plateau r 70 at y 110, slopes 30° with two 10-stud cliff bands at y 50 and y 85 (50° for 10 studs) | |
| L7 Highstep terraces | `terraces` | centre (-1650, -250), five terraces at y 20, 38, 56, 74, 92 (18-stud faces) climbing toward the west, each 70 deep (east-west), 360 long (north-south) | retaining walls are Parts (P8); terrain makes 52° faces |
| L8 Basalt Cut | `pit` | centre (-300, -1450), rim y 30 (r 260 → falls off at 30° outside), pit floor y -30 (r 110), four benches of 15 studs, 25 wide | material Basalt |
| L9 Gale Row plateau | `hill` | (1000, -250), top r 300 at y 24-34 (noise), slopes 20° | |
| L10 Gannet headland | `hill` | (1500, 1850), plateau r 220 at y 30, sea side (x > 1650) cliff 55° to the beach | |
| L11 Cinder Yard bench | `hill` | (-1290, 750), r 260 at y 8 | gentle |

Then: `h = max(base, landforms...)` except L8 (pit) which **replaces** h inside its rim.

### 5.3 Rock outcrops (free cover)
On a jittered grid of 90 studs (hash of the cell index → offset ±30, keep 55% of cells),
skip if inside any pad, road (± 15), water, or slope > 25°: add a dome of radius 8-14
and height 5-9 (`h += height * (1 - (d/r)^2)` clamped ≥ 0), material Rock. Target count
on the map: 900-1,400 outcrops (report the count). These give the "cover every 15-25 m"
rule (full-map §6) in open ground with **zero parts**.

### 5.4 Location and camp pads
For every `Location` with `pad = "Flat"` and every `Camp`: inside 0.8 × radius,
`h = groundY`; between 0.8 and 1.3 × radius, smoothstep blend from `groundY` to the
landform height. Outcrops are suppressed inside 1.3 × radius. Locations with `pad =
"Custom"` (Highstep, Basalt Cut, Relay Ridge, Low Line Station, Headwater) only suppress
outcrops and noise inside their radius; their landform supplies the shape.

### 5.5 Water carves (applied after pads)
- **River** polyline (full-map §4): width 50 (40 at the gorge, 60 below B2), bed y -6.5,
  water y -4. Banks: from the edge, rise at 35° until meeting `h` (`h = min(h, bed +
  (d - w/2) * tan(35°))`). Bed material Mud, banks Ground → Grass.
- **Canal**: width 36, bed y -8.5, water y -6, vertical sides (the concrete walls are
  Parts from `Network.luau`, 10 high from the bed: top at y 1.5; terrain behind them at ≥ 0).
  Two ramps down to the bed (12 wide, 30°) near B5 and B6.
- **Inlet** box x 1462 … 2143, z 760 … 1170, soft edge 40: bed y -5.5, water y -3; beach
  sand around it.
- **Ferrous Quay basin** box x 1880 … 2143, z -880 … -420: bed y -5.5, water y -3
  (quay walls built by P3).
- Water depth must be ≤ 2.5 everywhere (MapConfig.MaxWaterDepth); assert in tests.

Inside Tidewall's radius there is **no terrain water** (Tidewall has its own basin part);
the inlet starts just east of its breakwater (local x 170 → world x 1456).

### 5.6 Roads
For each road, sample the pre-road height every 10 studs along the polyline, low-pass it
(moving average over 120 studs), then for columns within 10 studs of the line set
`h` to the smoothed road height, and blend over 6 more studs (shoulder). Material
Asphalt, shoulder Ground. Roads stop 10 studs before water and resume after the bridge
(the bridge deck is a Part).

### 5.7 Materials
Order of precedence: water bed → road → pad material → Basalt (inside L8) → Rock (slope
> 38° or outcrop) → Slate (slope 25-38°) → Sand (beach, dunes, within 30 of the inlet) →
Grass / LeafyGrass (flats; LeafyGrass where noise(x/70, z/70) > 0.25) → Ground (bank,
shoulder). Deep material (more than 8 below the surface) is Rock (slope > 30) or Ground.

Terrain water appearance (set once on `Workspace.Terrain`): `WaterColor` (52, 84, 92),
`WaterTransparency` 0.55, `WaterReflectance` 0.25, `WaveSize` 0.06, `WaveSpeed` 6.
Terrain material colours: leave to the graphics thread (note it in the PR).

## 6. MapTerrain (server)

- Region: the square plus a 300-stud skirt on every side (x, z ∈ [-2443, 2443]); columns of
  4 studs; chunks of 64 × 64 columns; for each chunk compute heights first (with a 1-column
  border for slopes), then `WriteVoxels` from `minH - 12` to `max(maxH, maxWater)`, then
  `task.wait()`.
- Columns outside the square but inside the skirt get the same function (boundary ridges
  keep rising, the east beach continues to y -2); the existing `Backdrop` tiles sit under
  them (y -0.4 to -1.2) and are hidden except where the terrain is lower; check visually.
- After all chunks: carve every `MapLayout.TerrainVoids` box with `Terrain:FillBlock(cframe,
  size, Enum.Material.Air)` (tunnels, the Low Line hall, dug-in bunkers).
- Print `[Map] terrain: N chunks, M voxels, T s`. Warn if T > `MapConfig.TerrainBudgetSeconds` (30).
- **Baked fallback** (only build it if T > 45 s in Studio, otherwise describe it in
  `docs/MAP.md`): a Studio command-bar snippet in `tools/studio/bake_terrain.luau` that runs
  the same generator, copies the region (`Terrain:CopyRegion`) into a `TerrainRegion` named
  `DriftlineTerrain` and saves it under `ServerStorage`; `MapTerrain` pastes it with
  `Terrain:PasteRegion` if present instead of generating.

## 7. Arena changes

1. Read locations from `MapLayout.Locations` instead of `AREAS`. Area folders keep the
   same names and the attributes `DriftlinePoi`, `DriftlinePoiPosition` (now
   `MapLayout.toWorld(x, groundY, z)`), and add `DriftlineLootTier`.
2. `MatchConfig.Map.UseTerrain = true`: skip ground tiles, random hills and random rocks.
   Keep the old code path when false (a quick way back).
3. Authored locations build at `CFrame.new(MapLayout.toWorld(x, groundY, z))` (unchanged
   for the three built ones because their groundY is 0).
4. Unbuilt locations: until P0-E lands, keep the old block clusters (same rng use, so
   `arena_dump` stays comparable), placed at `groundY`.
5. Build order: terrain → network (bridges, canal walls) → locations → backdrop. Set
   `Workspace:SetAttribute("DriftlineMapReady", false)` first and `true` at the end, then
   print `[Map] ready in N s`.
6. Streamed structure model: create `Workspace.DriftlineWorldStructure` (Model, default
   streaming) for future locations; pass it to location modules as an optional 4th argument
   (`build(structure, detail, origin, streamedStructure)`); the three built locations ignore it.

## 8. Map ready gate (MatchService)

The lobby countdown (around `countdownEnds` in `MatchService`) only starts when
`Workspace:GetAttribute("DriftlineMapReady") == true`. The movement course lobby is usable
the whole time. If the attribute is nil (old arena path), behave as today.

## 9. North fix

`Compass.luau`: heading = `math.deg(math.atan2(look.X, look.Z)) % 360` (0 = north = +Z,
90 = east = +X). `Minimap.luau`: world +Z draws **up** on the map and the north marker
follows; check the ring, ship path, labels and squad arrows all use the same mapping.
Update comments that say "-Z". Add a unit test in `tests/specs/Hud.spec.luau` (heading of
(0,0,1) is 0, (1,0,0) is 90, (0,0,-1) is 180).

## 10. Streaming properties

Add to `default.project.json`:

```json
"Workspace": {
  "$properties": {
    "StreamingEnabled": true,
    "StreamingMinRadius": 64,
    "StreamingTargetRadius": 1024,
    "StreamOutBehavior": "Opportunistic",
    "ModelStreamingBehavior": "Improved",
    "StreamingIntegrityMode": "PauseOutsideLoadedArea"
  }
}
```

If `rojo build` rejects an enum value, remove that one line and list it in the PR as a
one-time Studio setting for the person (with the exact menu path). Check that the place
still builds in CI. **Risk:** turning streaming on affects other systems (Coil Station,
movement course, map slice). Before merging, grep for code that assumes everything exists
on the client (`WaitForChild` without timeout on far-away models, `FindFirstChild` on
`DriftlineArena` children) and list what you found; the minimap reads only persistent content.

## 11. Security

No new remotes. `MapHeight` is shared and deterministic, so later packages can validate
positions on the server.

## 12. Tests

`tests/specs/Map.spec.luau` (runs in CI):
- `MapHeight.sample` returns the same values twice; returns numbers for 1,000 random points.
- Pads: 40 random points inside 0.8 × radius of each Flat location are within 0.01 of groundY.
- Built locations: height at their centres is exactly 0, and no water within their radius.
- Water depth ≤ 2.5 on 2,000 sampled water columns.
- Locations ≥ 700 apart, ≥ 280 from the edge; camps ≥ 250 from any location centre.
- Roads: grade ≤ 15° between consecutive 10-stud samples; no road sample in water except
  at crossings.
- Compass heading test (§9).

`tools/harness/map_check.luau` (Lune, manual): prints outcrop count, highest walkable
point, slope histogram, an ASCII height map (like full-map §3.1) and writes a 512 × 512
greyscale PGM image of heights to a path given on the command line (useful for review).

## 13. Acceptance criteria

1. CI green (format, lint, luau-lsp, Rojo build, all Lune tests).
2. In Studio: Play prints `[Map] terrain …` and `[Map] ready in N s` with N ≤ 45; no errors.
3. The three built locations stand on flat ground at y 0, with no terrain poking through
   floors and no water inside them; their validators still report 0 FAIL.
4. Walking: you can walk from Glasshouse to Tidewall along R2/R1 without hitting an
   unclimbable slope; the Shelf flank is walkable at 34°; boundary ridges stop you.
5. River: walking, sprinting, crouching and sliding through it never enters Swimming.
6. Compass shows N when looking toward Old Observatory from Glasshouse.
7. Drop ship flies and players land on terrain; a debug match completes.
8. Map slice and Coil Station still work exactly as before.

## 14. Studio test plan (for the PR description, step by step)

1. Pull main, `rojo serve`, connect in Studio, Play.
2. Output: look for `[Map] ready in`. Note the seconds.
3. Run the short debug match, jump, land near the Shelf, walk to the river, wade across.
4. Press F3 (debug overlay) and check the movement state stays Walking/Sprinting in water.
5. Look north from Glasshouse: compass N, Old Observatory ahead.
6. Fly over the map with the free camera (Shift+P in Studio) and screenshot: centre,
   river, inlet, Shelf.

## 15. Build prompt (paste into a Sonnet builder thread)

> You are building package **P0-A Map foundation** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox, Rojo, Luau). Read `docs/specs/full-map.md` (whole
> file) and `docs/specs/map/p0a-foundation.md` (your spec), then `src/server/Match/Arena.luau`,
> `src/server/MapSlice/TerrainGen.luau`, `src/server/World/init.luau`,
> `src/shared/Match/MatchConfig.luau`, `src/client/Hud/Compass.luau`,
> `src/client/Hud/Minimap.luau`, `tests/README.md`.
> Build exactly what the spec lists in §2 "In scope": MapConfig, MapLayout, MapHeight,
> MapTerrain, Network (bridges B2, B3, B5, B6, canal walls, X1 retaining walls), the
> Arena changes, the map-ready gate, the north fix, the streaming properties, the tests and
> the `docs/MAP.md` section. Keep the three built locations exactly where they are. Do not
> touch the map slice terrain and never call `Terrain:Clear()`.
> Rules: plain-language comments; every tunable in MapConfig; MapLayout and MapHeight use no
> Roblox APIs (except the guarded `toWorld`), so Lune tests can require them; follow the kit
> sizes in `docs/WORLD.md`; detail parts never collide. Run StyLua, Selene and the Lune
> tests locally if you can (see `tests/README.md`; in a cloud container use
> `cargo install stylua selene lune` if downloads from GitHub are blocked).
> When the spec is ambiguous or a number doesn't work (for example a road waypoint inside a
> location), pick the smallest change that satisfies the acceptance criteria and **list
> every deviation in the PR description** under "Deviations from spec". Do not invent new
> features. Open a PR to main with a Studio test plan copied from §14, and report back
> the PR link, the deviations, and anything the person must set in Studio.
