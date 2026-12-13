# Kestrel build report (pipeline v2)

## Meshes

| Mesh | Triangles |
|---|---:|
| Bolt_Metal | 46 |
| Charge_Accent | 13 |
| Charge_Dark | 23 |
| Guard_Body | 1100 |
| Guard_Dark | 56 |
| Guard_Glow | 120 |
| Guard_Metal | 261 |
| Gun_Accent | 30 |
| Gun_Body | 646 |
| Gun_Dark | 2714 |
| Gun_Glow | 182 |
| Gun_Metal | 324 |
| Gun_Polymer | 472 |
| Gun_Rubber | 112 |
| Mag_Accent | 44 |
| Mag_Brass | 42 |
| Mag_Glow | 2 |
| Mag_Polymer | 62 |
| Trigger_Metal | 22 |
| **Total** | **6271** |

Largest mesh: Gun_Dark 2714 tris (pass, limit 19,500). MeshParts: 19 (target <= 20).
HIGH poly baked: 114,162 triangles.
Bounds (studs): 0.435 wide x 1.413 tall x 3.282 long. Surface area 8.836 stud^2.

## Texture set

`Kestrel_Gun`: Color + Normal 4096^2, Roughness + Metalness + Emissive 2048^2. FBX 8.3 MB, textures embedded.

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| UV use | 59.5 % | >= 70 % (hard >= 65 %) | **HARD FAIL** |
| px/stud median | 959 | 900-1100 | pass |
| px/stud p10 / p90 | 959 / 1199 | hero x1.25 | - |
| Island scale variance (non-hero) | 102.2 % | <= 15 % | **target miss** |
| Hero (camera side/top) share | 41 % | - | - |
| Island padding / bake margin | 8 px at 4096 | 16 px at 4K (>= 8 px) | pass |
| Hard edges inside UV islands | 631 | 0 (small pieces allowed, see PIPELINE_V2.md) | info |

## Materials and values (surface-area weighted)

| Material | Area |
|---|---:|
| GunmetalAnodised | 38.04 % |
| BlackPolymer | 23.61 % |
| DarkSteel | 22.47 % |
| VantaNavy | 5.85 % |
| Rubber | 4.59 % |
| VantaGold | 3.03 % |
| BareSteel | 2.14 % |
| Brass | 0.21 % |
| StencilOffWhite | 0.07 % |

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| Neutral share | 90.8 % | >= 70 % | pass |
| Brand colour (accent) | 5.8 % | 8-18 % | **target miss** |
| Signal colour | 3.10 % | 1-3 % | **target miss** |
| Emissive (mask) | 0.00 % | 0.4-1.2 % | **target miss** |
| Edge-wear chips (of painted area) | 3.00 % | 2-4 % | pass |
| Chip cores showing bare steel | 30 % of chips | ~30 % | - |
| Dielectric albedo min | 26 sRGB | >= 26 | **target miss** |
| Dielectric albedo max (no stencil) | 197 sRGB | <= 200 | pass |
| Raw metal (BareSteel, chip cores) p5 | 151 sRGB | 150-215 | pass |
| Roughness p10-p90 | 0.34-0.70 | 0.30-0.78 | pass |
| Distinct materials (>= 0.2 % area) | 8 | >= 6 | pass |

Roughness breakup per material (p90 - p10; < 0.05 looks like plastic): BareSteel 0.08, BlackPolymer 0.08, Brass 0.12, DarkSteel 0.10, Emit 0.00, GraphitePaint 0.10, GunmetalAnodised 0.09, Rubber 0.14, StencilOffWhite 0.05, VantaGold 0.15, VantaNavy 0.07

## Bake

Projection misses (normal z < 0.2): 5.99 % of covered texels (**target miss**, limit 0.5 %). Unbaked covered texels: 0.18 %.

| Step | Seconds |
|---|---:|
| bake normal | 500.9 |
| bake ids | 495.7 |
| bake pos | 518.8 |
| bake wnormal | 543.0 |
| bake ao | 724.0 |
| bake raster | 1.1 |
| uv | 22.5 |
| bake | 2795.9 |
| compose | 122.5 |
| total | 2943.3 |
| build | 7.6 |
| recompose | 131.6 |

## Markers

| Marker | Position | Previous | Delta |
|---|---|---|---:|
| Root | (0.000, 0.000, 0.000) | (0, 0, 0) | 0.0000 |
| Front | (0.000, 0.000, -1.000) | (0, 0, -1) | 0.0000 |
| Top | (0.000, 1.000, 0.000) | (0, 1, 0) | 0.0000 |
| Aim | (0.000, 0.355, 0.000) | (0, 0.355, 0.0) | 0.0000 |
| Muzzle | (0.000, 0.040, -2.240) | (0, 0.04, -2.24) | 0.0000 |
| Eject | (0.140, 0.120, -0.320) | (0.14, 0.12, -0.32) | 0.0000 |
| MagGrab | (-0.020, -0.620, -0.620) | (-0.02, -0.62, -0.62) | 0.0000 |
| LeftHand | (-0.020, -0.240, -1.340) | (-0.02, -0.24, -1.34) | 0.0000 |
| LeftHandFwd | (-0.020, -0.240, -1.440) | - | - |
| LeftHandUp | (-0.020, -0.140, -1.340) | - | - |
| Counter | (-0.148, 0.000, 0.090) | (-0.148, 0.0, 0.09) | 0.0000 |
| Charge | (-0.180, 0.150, -0.640) | (-0.18, 0.15, -0.64) | 0.0000 |
| Trigger | (0.000, -0.260, -0.090) | (0, -0.26, -0.09) | 0.0000 |

## Render metrics (spec 09 section 4.6)

| Metric | Value | Target | Verdict |
|---|---:|---|---|
| neutral/side L* p50 | 31.5 | 24-40 | pass |
| neutral/side L* p95 | 51.5 | 55-80 | **target miss** |
| neutral/side mean C* | 4.3 | <= 12 | pass |
| neutral/side loud % (C* > 45, no emissive) | 2.07 | <= 4 | pass |
| roblox_day/fp L* p50 | 27.5 | 24-40 | pass |
| roblox_day/fp L* p95 | 48.7 | 55-80 | **target miss** |
| roblox_day/fp mean C* | 4.1 | <= 12 | pass |
| roblox_day/fp loud % (C* > 45, no emissive) | 0.46 | <= 4 | pass |
| roblox_day/fp highlight continuity % | 33 | >= 60 | **HARD FAIL** |
| fp coverage % (hands spec owns framing) | 15.4 | 16-22 (gun + arms) | info |
| fp muzzle x / y % | 60 / 57 | 58-62 / 52-58 | info |

FOV 70 deg vertical (default 70 (spec 09 / hands spec)); daylight rig from LightingPresets.Frontier.
