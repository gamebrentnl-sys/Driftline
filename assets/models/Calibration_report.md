# Calibration build report (pipeline v2)

## Meshes

| Mesh | Triangles |
|---|---:|
| Gun_Body | 1416 |
| **Total** | **1416** |

Largest mesh: Gun_Body 1416 tris (pass, limit 19,500). MeshParts: 1 (target <= 20).
HIGH poly baked: 35,412 triangles.
Bounds (studs): 0.272 wide x 0.368 tall x 1.800 long. Surface area 1.957 stud^2.

## Texture set

`Calibration_Gun`: Color + Normal 2048^2, Roughness + Metalness + Emissive 1024^2. FBX 1.9 MB, textures embedded.

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| UV use | 67.0 % | >= 70 % (hard >= 65 %) | **target miss** |
| px/stud median | 1061 | 900-1100 | pass |
| px/stud p10 / p90 | 1061 / 1327 | hero x1.25 | - |
| Island scale variance (non-hero) | 0.0 % | <= 15 % | pass |
| Hero (camera side/top) share | 49 % | - | - |
| Island padding / bake margin | 8 px at 2048 | 16 px at 4K (>= 8 px) | pass |
| Hard edges inside UV islands | 186 | 0 (small pieces allowed, see PIPELINE_V2.md) | info |

## Materials and values (surface-area weighted)

| Material | Area |
|---|---:|
| GunmetalAnodised | 57.64 % |
| DarkSteel | 19.89 % |
| VantaNavy | 10.87 % |
| BlackPolymer | 6.86 % |
| BareSteel | 2.47 % |
| VantaGold | 0.78 % |
| Emit | 0.78 % |
| Rubber | 0.58 % |
| StencilOffWhite | 0.14 % |

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| Neutral share | 87.4 % | >= 70 % | pass |
| Brand colour (accent) | 10.9 % | 8-18 % | pass |
| Signal colour | 0.93 % | 1-3 % | **target miss** |
| Emissive (mask) | 0.78 % | 0.4-1.2 % | pass |
| Edge-wear chips (of painted area) | 3.00 % | 2-4 % | pass |
| Chip cores showing bare steel | 30 % of chips | ~30 % | - |
| Dielectric albedo min | 26 sRGB | >= 26 | pass |
| Dielectric albedo max (no stencil) | 198 sRGB | <= 200 | pass |
| Raw metal (BareSteel, chip cores) p5 | 156 sRGB | 150-215 | pass |
| Roughness p10-p90 | 0.40-0.61 | 0.30-0.78 | pass |
| Distinct materials (>= 0.2 % area) | 8 | >= 6 | pass |

Roughness breakup per material (p90 - p10; < 0.05 looks like plastic): BareSteel 0.05, BlackPolymer 0.13, Brass 0.01, DarkSteel 0.13, Emit 0.05, GunmetalAnodised 0.09, Rubber 0.04, StencilOffWhite 0.05, VantaGold 0.23, VantaNavy 0.05

## Bake

Projection misses (normal z < 0.2): 0.33 % of covered texels (pass, limit 0.5 %). Unbaked covered texels: 0.00 %.

| Step | Seconds |
|---|---:|
| bake normal | 15.5 |
| bake ids | 16.1 |
| bake pos | 15.4 |
| bake wnormal | 15.3 |
| bake ao | 23.2 |
| bake raster | 0.4 |
| uv | 11.8 |
| bake | 89.0 |
| compose | 22.8 |
| total | 124.1 |
| build | 1.1 |

## Markers

| Marker | Position | Previous | Delta |
|---|---|---|---:|
| Root | (0.000, 0.000, 0.000) | - | - |
| Front | (0.000, 0.000, -1.000) | - | - |
| Top | (0.000, 1.000, 0.000) | - | - |
| Aim | (0.000, 0.290, 0.100) | - | - |
| Muzzle | (0.000, 0.040, -1.320) | - | - |
| LeftHand | (-0.020, -0.160, -0.700) | - | - |

## Render metrics (spec 09 section 4.6)

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| neutral/side L* p50 | 23.9 | 24-40 | **target miss** |
| neutral/side L* p95 | 55.4 | 55-80 | pass |
| neutral/side mean C* | 3.8 | <= 12 | pass |
| neutral/side loud % (C* > 45, no emissive) | 0.35 | <= 4 | pass |
| roblox_day/fp L* p50 | 21.8 | 24-40 | **target miss** |
| roblox_day/fp L* p95 | 44.7 | 55-80 | **HARD FAIL** |
| roblox_day/fp mean C* | 3.7 | <= 12 | pass |
| roblox_day/fp loud % (C* > 45, no emissive) | 0.45 | <= 4 | pass |
| roblox_day/fp highlight continuity % | 21 | >= 60 | **HARD FAIL** |
| fp coverage % (hands spec owns framing) | 4.4 | 16-22 (gun + arms) | info |
| fp muzzle x / y % | 59 / 65 | 58-62 / 52-58 | info |

FOV 70 deg vertical (default 70 (spec 09 / hands spec)); daylight rig from LightingPresets.Frontier.
