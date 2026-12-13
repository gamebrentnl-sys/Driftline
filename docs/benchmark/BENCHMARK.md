# AAA_VisualBenchmark

One playable interior that has to look like a current AAA shooter before anything else in the world
is rebuilt the same way. Original facility ("Kelvin-9", a flux research and energy station of the
fictional Halvard Grid Authority); no names, art or signage from any existing game.

- **Where:** `Workspace.AAA_VisualBenchmark` (Persistent model), benchmark origin
  `CFrame.new(-4000, 300, -1500)`. Orange **TO AAA BENCHMARK** pad behind the spawn; the pad at the
  corridor's back wall returns you.
- **What:** corridor (16 x 72, 14 high) with a gallery onto the reactor hall (64 x 72, 38 high, floor
  10 lower), the flux reactor (38 tall) with an observation ring and bridge at corridor level, a
  heavy mechanical door into a maintenance bay (32 x 24). Training dummy in the corridor.
- **Import:** [ASSET_IMPORT.md step K](../ASSET_IMPORT.md#step-k-aaa-visual-benchmark-kit).
  Without it you walk the grey collision blocks.

## Gap list (reference screenshot vs. Driftline before this work)

| Reference shows | Driftline had | Task here | Status |
|---|---|---|---|
| Layered walls (frame, panels, recessed equipment, fasteners, signage) | flat Parts with a MaterialVariant | 4 wall modules, 5 layers each (structure, framing, panels, recessed parts, bolts/signs) | built (M1) |
| Layered ceiling, ducts, cables, recessed lights | one flat ceiling Part | ceiling bay, I-beam, ribbed duct + coupling, cable tray, pipe run | built (M1) |
| Detailed floor (plates, seams, markings) | one noisy floor texture | tread/paint floor, rubber walkway with arrows, trench with grate + hatch | built (M1) |
| Illuminated cylindrical energy structure | Neon cylinder | 21.9k-tri reactor: plinth, service tier, ribbed housing, glass column, 10 energy bands, struts, crown conduits | built (M1) |
| White panels, dark frames, orange/red accents, blue light | saturated, bright, toy-like | 16-material PBR library; colour budget white/graphite/blue-grey + orange/red accents | built (M1) |
| Contact darkening, bevel highlights | none (Roblox has no AO) | AO with floor/wall occluders baked into colour; Bevel-node normals; chamfered geometry | built (M1) |
| Motivated light | sun + ambient | fixtures (SurfaceLight), reactor (cool Point), hall spots, warm bay, amber beacons; closed shell, zone profile `Benchmark` | first pass (needs Studio tuning) |
| Weapon + arms in frame | fists / outdoor test | `-` key puts the player on the hero camera with the Kestrel equipped | wired, needs Studio shot |
| Foreground/middle/background depth | open flat plane | hero camera: wall + column close, dummy + corridor + reactor middle, door/bay + hall background | composed (M1) |

## How it is built

`tools/benchmark/` (Blender's Python via `bpy`, see the module docstrings):

| Script | Does |
|---|---|
| `materials.py` | 16 tileable PBR materials (numpy): paint white / light grey / blue-grey / navy / orange / red, graphite, brushed steel, polymer, rubber studs, tread plate, floor paint, grate, hazard, louver, underlay |
| `signs.py` | original signage PNGs (warning plates, labels, floor arrows, stencils) |
| `envkit.py` | module pipeline: beveled primitives -> merge -> hidden-face removal -> Tile UV (real-world scale) + unique Atlas UV -> Cycles bakes (colour, roughness, metalness, normal with Bevel node, edge/noise masks, AO with occluders) -> numpy compose (contact darkening, chipped paint on edges, cavity grime) -> FBX with embedded maps, split under 19k tris per MeshPart |
| `modules.py` | the 27 module recipes |
| `layout.py` | placements, colliders, lights, cameras -> `src/shared/Benchmark/Layout.luau` + `build/benchmark/layout.json` |
| `assemble.py` | Cycles review renders of the assembled facility from the same cameras |

Game side: `src/server/Benchmark/` (KitLibrary places modules by their markers, Builder builds
visual/collision/lights/shell/zone), `src/server/BenchmarkMain.server.luau` (pads),
`FiringRange.buildBenchmark` (dummy), `src/client/Rendering/BenchmarkShot.luau` (`-` key),
`PhotoCams` set `Benchmark`, `LightingZones.Profiles.Benchmark`.

Budgets: 27 modules, 262 to 21,888 triangles each; 1K maps (512 for small pieces, 2K for reactor,
door, ring and hall pier); 454 placements; 92 colliders; 54 lights, 11 with shadows (cap 12).

## Review loop

1. Studio, Graphics quality 10, window 1920 x 1080, FOV 70 (the Layout cameras use 70 vertical).
2. In the benchmark: `-` = gameplay frames with the weapon (Hero, Corridor, Reactor, Gallery, Door,
   Maintenance); `=` = clean photo cameras.
3. Measure: `python tools/art/screenshot_metrics.py <shot>` (targets p50 24-38, p95 >= 80, dark
   30-50 %, bright 4-14 %, chroma <= 14) and put the shot next to the reference.
4. Log the shot and the largest remaining differences below, fix those first, shoot again.

| Round | Source | Shots | Largest differences | Changes |
|---|---|---|---|---|
| 0 | Cycles review render (not engine) | `docs/benchmark/renders/r0_*` | engine look unknown; hall walls a repetitive navy grid; close column plain | kit + layout v1 |
| 1 | Cycles review render (not engine) | `docs/benchmark/renders/r1_*` | engine look still unknown | 38-stud hall piers every 16 studs, window-band upper wall alternating, column seams/label/conduit |
| 2 | Cycles review render (not engine) | `docs/benchmark/renders/r2_*` | corridor wall rhythm too even, flat ceiling, empty hall floor | WallD (wall-mounted tank), WallE (recessed side door), CeilingGlass lightbox coffers alternating, FloorEdge base trim, 4 CapacitorBank machines around the reactor; benchmark zone EnvironmentSpecularScale 1 (indoor reflections, the black shell keeps the light grid sky-occluded) |

## Honest limits (Roblox, December 2026)

- No baked lightmaps, GI or SSAO: contact shadows are baked into each module's colour map, so
  they don't react to the room's lights. Bounce light has to be faked with fill lights.
- Light falloff and range (max 60 for Point/Spot/Surface) are fixed by the engine; more than about
  12 shadowed lights flicker, so most fixtures don't cast shadows.
- Emissive surfaces are Neon parts (bloom is global); SurfaceAppearance emissive masks need
  uploaded textures and are not used yet.
- 20k triangles per MeshPart: the reactor is at the limit and is split automatically if it grows.
- Signage is baked into the module textures (no alpha decals through the importer).
- The Cycles renders show the real assets and placements but not Roblox's renderer: they are for
  iterating, the Studio screenshots are the proof.
