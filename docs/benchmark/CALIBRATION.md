# Renderer calibration room

Why: Studio round 1 of the benchmark was overexposed (world p50 56-87, up to 53 % clipped). We fix
the renderer baseline first in a neutral room, then judge art.

## In the game

Pad **TO CALIBRATION ROOM** at (-30, 0.2, -32), next to the benchmark pad. Room `AAA_Calibration` at
(-4000, 300, -1300), built by `src/server/Benchmark/CalibrationRoom.luau`:

- material board `CalibrationBoard` (step K2 below): 7 families, each a sphere (r 1.2) and a
  chamfered panel, on 18 % grey pedestals. Left to right: PaintedSteel, BrushedSteel, DarkAnodized,
  MattePolymer, Rubber, TechFabric, Concrete;
- cards white (sRGB 243), 18 % grey (118), black (52); a Glass sphere; Neon spheres at 3 levels;
- one shadowed neutral key spot, one soft fill;
- zone profile `Calibration`: bloom 0, contrast/saturation 0, haze 0, exposure = preset.

Check: the 18 % grey card should read about sRGB 118 (L* ~50) and the white card must not clip.
`Lighting:GetAttribute("DL_ActiveZone")` on the client says which zone profile is live.

## Materials (`tools/calibration/pbr_families.py`)

| Family | Source | Albedo (linear) | Roughness | Metal |
|---|---|---|---|---|
| PaintedSteel | Poly Haven `blue_metal_plate` (Rob Tuytel, CC0), luminance detail re-coloured to off-white | 0.50 | 0.38-0.62 | 0 |
| BrushedSteel | procedural (brushing streaks) | 0.56 | 0.22-0.38 | 1 |
| DarkAnodized | procedural (bead blast) | 0.07 | 0.38-0.48 | 1 |
| MattePolymer | procedural (moulded stipple) | 0.035 | 0.62-0.74 | 0 |
| Rubber | Poly Haven `rubber_tiles` (Amal Kumar, CC0) | 0.025 | 0.82-0.95 | 0 |
| TechFabric | Poly Haven `denim_fabric_05` (Rico Cilliers, colormass, CC0) | 0.055 | 0.78-0.92 | 0 |
| Concrete | Poly Haven `hangar_concrete_floor` (Dimitrios Savva, CC0) | 0.22 | 0.72-0.95 | 0 |

The scans were downloaded by Blender MCP on the art PC into `art_source/polyhaven/` (not committed;
re-download with the ids above). Maps: Color + Normal 1024, Roughness 512, Metalness constant.
Rebuild: `python -I tools/calibration/pbr_families.py --size 1024` then
`python -I tools/calibration/build_board.py --render` (Cycles review:
`docs/benchmark/renders/calibration_board_cycles.jpg`).

## Benchmark fixes in the same change

Profile `Benchmark`: exposure -1.0 (was +0.35), bloom 0.12 / threshold 2.4 (was 0.5 / 1.4), indoor
haze off (the outdoor density 0.24 / haze 1 was leaking in), less grade. Neon colours about 1.5 stops
lower (`KitLibrary.GlowColors`), baked white tinted x0.86 through `SurfaceAppearance.Color`, all
layout lights x0.7 (`Builder.LightScale`). `-` cameras: Corridor no longer starts on the return
pad, and every camera now holds its look direction for 0.5 s so the camera module adopts it.
