# 08 · Weapon models at reference quality (Kestrel AR, Wisp SMG, Breaker SG)

Status: **Ready to build** · Spec thread "Spec Apex-quality weapon models" · Written 2026-12-13
from `main` at `f0017a9` · Depends on: nothing (W0 first) · Supersedes visual-art-pass **T7**
(weapon look v3): do not build T7 separately, its colour goals are folded into section 7.

Companion spec (separate thread): **hands and characters** owns the viewmodel FOV, the hip/ADS
framing, the first-person arms and `docs/VIEWMODEL_ARMS.md`. This spec owns the gun meshes,
their textures, the Blender pipeline, sights and the weapon-side markers. The contract between the
two is section 5.3 and must not change without telling the other thread.

---

## 0. Summary for the coordinator

The three guns look like toys because of the **pipeline**, not because of the Blender scripts'
effort level: every part is a straight extrusion, bevels are split into flat facets, there is no
high-poly to low-poly bake, two thirds of the texture sheet is under-used, ~15 % of the painted
surface is baked as bright bare-metal chips (the white edge lines in the screenshot) and the
colours are saturated. The fix is a new pipeline (**W0**) that does what a AAA weapon artist does
in Maya + Marmoset + Substance, but scripted in `bpy` + `numpy`:

1. two-view shape modelling (side profile ∩ top profile) instead of flat slabs,
2. a dense **high-poly** (soft bevels, floaters for screws/text/grilles) and a clean **low-poly**
   (chamfers + weighted normals, no flat facet splitting),
3. uniform texel density at **4K** (Roblox renders 4K since 2026-01-30),
4. Cycles bakes high → low: normal, AO, material ID, position, plus curvature derived from the
   normal map,
5. a **numpy texture composer** that layers base materials, subtle edge wear, cavity grime,
   dust, handling polish, scratches and stencil decals using 3D noise (no seams),
6. an **emissive mask** for sight inserts and readouts,
7. objective review: a Roblox-matched lighting rig, a neutral rig, a silhouette sheet and a
   `weapon_metrics.py` report with pass/fail limits.

Then each gun is rebuilt on it (**W1 Kestrel, W2 Wisp, W3 Breaker**), **W4** gives the
person a one-command Studio route (Open Cloud upload + Studio MCP wiring), and **W5** makes
3k-triangle world versions for the guns other players hold in third person.

| Task | What | Model | Depends on | Studio step for the person |
|---|---|---|---|---|
| W0 | Hard-surface pipeline v2 + review rig + metrics, proven on a calibration part | **Opus recommended** (bake/numpy maths, many silent failure modes) | – | none |
| W1 | Kestrel AR v3 (vertical slice gun) | Sonnet | W0 | re-import Kestrel (W4 route or step G) |
| W2 | Wisp SMG v2 | Sonnet | W0 (W1 merged is better: copy its patterns) | re-import Wisp |
| W3 | Breaker SG v2 | Sonnet | W0 (W1 merged is better) | re-import Breaker |
| W4 | Studio route: emissive mask support in code, Open Cloud texture upload script, MCP wiring script, ASSET_IMPORT update | Sonnet | W0 (can run parallel with W1) | one-time API key |
| W5 | World (third-person) LODs of the three guns for held weapons | Sonnet | W1-W3 (each gun's HIGH) | import 3 small FBX |

Build order: **W0 → W1 → (W2 ‖ W3 ‖ W4) → W5**. W2 and W3 touch different build scripts and can run
in parallel; both edit `ARSENAL.md` only in their own section.

---

## 1. Goal and feel

**Goal:** a player looking at the Kestrel in first person should read it as a real, heavy,
manufactured, maintained-but-used rifle from a modern hero shooter: crisp soft highlights rolling
over every edge, several clearly different materials, small mechanical detail that rewards a close
look in the inspect animation, and a colour scheme where the gun is mostly dark neutral metal and
polymer, with the brand colour as a deliberate accent.

**Feel words:** machined, heavy, purposeful, grounded sci-fi, "grit and glamour".

**What we copy from the reference game:** principles, proportions and numbers. **Never** names,
shapes of specific guns, logos, textures, decals or sounds (project rule 3). Our three guns keep
their Driftline identities and layouts.

---

## 2. Research: how the reference game's weapons are made and presented

Confidence: **H** = stated by the developer, **M** = industry practice with sources, **L** = our
inference from looking at the game.

### 2.1 Design principles (developer statements)

| # | Finding | Conf. | Source |
|---|---|---|---|
| R1 | Weapons start as **silhouettes** that define the shape, then become full designs. | H | Respawn 3D art director Ryan Lastimosa via [Dexerto 2020][dex] |
| R2 | **Show the working parts**: visible mechanisms tell how the gun works and give a "snap read" at distance. Reload animations are planned in the concept. | H | [Dexerto 2020][dex] |
| R3 | "Make everything completely and totally **practical**", no "big dial or knob for no reason"; mechanics (loading, ammo type, ejection, internals) decide the look. Real platforms projected 40-100 years forward; kit-bash real parts, then add sci-fi attachments while staying practical. | H | Lastimosa, [Xbox Wire 2014][xbox] |
| R4 | Shapes are built **for the view model**, so the gun reads from the player's perspective. | H | [Xbox Wire 2014][xbox] |
| R5 | One clear job per weapon; role readable from shape ("broadsword or scalpel"). | H | [Xbox Wire 2014][xbox] |
| R6 | Each weapon concept includes an **orthographic profile and a first-person camera view**. The team builds a **high-poly** model and a **fully unwrapped viewmodel** (low-poly). | H | Senior weapons artist Wonjae Kim, [Adobe Substance 2019][sub] |
| R7 | Bakes: AO, thickness, and a **custom cavity bake** (better than the real-time one). | H | [Adobe Substance 2019][sub] |
| R8 | Every part gets a base material varied with filters/bumpiness: "weapons need **enough material variety** or they look too simple in the engine". Scratches live in the base layer and depend on the material. Then decals, wear, weathering and screws, via generator masks + hand painting. | H | [Adobe Substance 2019][sub] |
| R9 | Art direction "**Grit and Glamour**": aspirational but combat-worn; base weapons grimier, legendary skins flashier. Weathering is chosen per rarity. | H | AD Todd Sue in [Adobe Substance 2019][sub] |
| R10 | Their PBR guide allows a **darker non-metal black** for weapons and characters than for the environment, for contrast. | H | [Adobe Substance 2019][sub] |
| R11 | Respawn hard-surface artists own high poly, low poly, bakes and textures per weapon (Maya, Substance Painter, Marmoset Toolbag). | H | [Gary Do, ArtStation][gary], [80.lv Nemesis skin][nem] |

### 2.2 Craft norms for game weapons (industry)

| # | Finding | Conf. | Source |
|---|---|---|---|
| C1 | High poly bevels should be **softer than in real life** so highlights read. | M | [Polycount AAA prop breakdown][pc] |
| C2 | **Every hard edge on the low poly must be a UV seam**, otherwise the normal bake shows gradients/artefacts. Triangulate the low poly before baking. | M | [Polycount][pc]; [80.lv Wingman recreation][wing] |
| C3 | Keep **texel density uniform** across the asset (average island scale), no magic number; one 4K set and ~20k triangles is a typical hero-prop budget. | M | [Polycount][pc] |
| C4 | Floaters (separate detail meshes floating on the high poly) add screws, text, grilles without boolean cost; they bake into the normal map. | M | [80.lv Wingman][wing] |
| C5 | Normal + AO + curvature bakes drive the texture layers; metal finish via a rough filter, then tone variation, dirt, grime, edge wear, roughness variation; "anchor points" put wear on height details. | M | [80.lv Wingman][wing] |
| C6 | PBR value limits: dark dielectric albedo **not below 30-50 sRGB**, bright dielectric **≤ 240 sRGB**, raw metal base colour **180-255 sRGB**. (R10: the reference game goes a bit darker than 30 on weapons; we allow **26**.) | H (guide) | [Adobe PBR guide part 2][pbr] |

### 2.3 What the reference weapons look like (our reading, L)

These are observations to steer taste, not things to copy:

- **Colour:** base weapons are overwhelmingly neutral (graphite, gunmetal, black polymer, worn
  steel). Brand/role colour appears on one or two secondary panels and small markings. Glow is
  tiny (sight inserts, an indicator, an energy window), never a whole panel.
- **Form hierarchy:** 3 levels. Primary masses (receiver, barrel/shroud, stock, mag) are chunky
  and readable as a thumbnail; secondary forms (side plates, rails, ribs, vents, mag well flare)
  break each mass; tertiary detail (screws, pins, text, small chamfers, knurling, labels) only
  shows near the camera. Rough split by visible area: **70 % calm primary, 20 % secondary, 10 %
  dense tertiary clusters** placed where the eye goes (receiver left side, sight, mag well).
- **Edges:** every visible edge has a soft highlight 2-6 px wide at 1080p in first person. There
  are no razor edges and no flat-faceted bevels.
- **Wear:** chips are small and mostly on corners hands and holsters would hit; cavities are a bit
  darker; contact surfaces (grip, handguard, mag base) are slightly polished. Base guns are
  "used", not "destroyed".
- **First person:** the camera-facing left side and top carry most of the detail; the right side
  and underside are simpler. The gun sits low right, muzzle toward the screen centre.

### 2.4 Numbers the developer does not publish

Respawn has never published triangle counts or texture sizes for weapons. We therefore set our
budgets from Roblox limits and screen-space maths (section 4), not from guessed reference numbers.
Fan-made remakes of the reference weapons are not used as a source.

### 2.5 Roblox facts that shape this spec (checked 2026-12-13)

| Fact | Consequence | Source |
|---|---|---|
| A single mesh cannot exceed **20,000 triangles**. | Split by `<Group>_<Look>` (already the convention); keep every mesh ≤ 19,500. | [Roblox mesh specs][rbxmesh] |
| **4K textures render in published games since 2026-01-30** on MeshPart, SurfaceAppearance, Texture, Decal, MaterialVariant, via **texture streaming** (automatic, no property). Images up to 8K can be uploaded (stored, transcoded to 4K). Devices without memory get lower mips; low-end Android (< 3.5 GB) never gets 4K. | Gun set at 4096². Uniform texel density matters because streaming picks mips by screen size. | [DevForum 4K rendering][4k], [Texture streaming][ts] |
| SurfaceAppearance maps: Albedo RGB, **Normal = OpenGL tangent space** (Blender's default), Roughness / Metalness / **Emissive mask** single channel 8-bit. | Bake normals in Blender as is (no green flip). | [Roblox texture specs][rbxtex] |
| Emissive masks (`EmissiveMaskContent`, `EmissiveStrength`, `EmissiveTint`) are live. | Sight inserts and readouts glow without extra Neon parts. | visual-art-pass spec §3 ([DevForum][emissive]) |
| Open Cloud Assets API: create `POST https://apis.roblox.com/assets/v1/assets` with an API key (`x-api-key`), types Decal/Image (png, jpeg, bmp, tga, < 8000 px) and Model (fbx, gltf, glb; uploaded as packages); **20 MB per call**; poll `operations/{id}` for `assetId`. | Upload textures individually (a 4K FBX with embedded maps can pass 20 MB). | [Open Cloud assets guide][oc] |

---

## 3. Diagnosis of today's guns (measured)

Measured on `main` `f0017a9` from `assets/models/*.fbx`, `assets/models/textures/*_Gun_*.png`
and `assets/renders/weapons/`, plus the person's in-game screenshot (2026-12-13).

| # | Symptom | Root cause (code) | Measured |
|---|---|---|---|
| D1 | Slab-sided, boxy, "printed from a side view" | Nearly every part is `kit.prism(points, "x", lo, hi)`: one side profile extruded straight across X. No taper, draft, top-view shaping or rounded transitions. | Kestrel receiver = 1 profile, width constant 0.26 |
| D2 | Facetted, plastic-looking edges | `kit.bevel` uses 1-3 segments, then `driftline_kit._sharp_split` splits every edge > 32°, so each chamfer face shades flat. FBX `mesh_smooth_type="FACE"`. No weighted normals. | visible in `Kestrel_detail.jpg` |
| D3 | Detail looks pasted on / missing at mm scale | No high → low bake. The normal map only holds procedural grain and a Bevel-node edge round from the same mesh. Text and screws are real booleans on the game mesh. | – |
| D4 | Blurry at the camera | Smart-project UVs (55°) packed into one 2048² set; no texel density control. | UV use **41 %** (Kestrel), 48 % (Wisp), 54 % (Breaker); ≈ **350 px/stud** effective vs ≈ 585-780 px/stud on screen (section 4.2) |
| D5 | White outlines on every edge | `define_standard_looks(..., wear=0.45)` + `bare=(0.42, 0.44, 0.47)` turns every convex edge into bright bare steel. | **22-27 %** of texels are metallic (Metal parts are only 5-11 % of area) → ~15 % chips |
| D6 | Saturated "toy" colours | Kestrel Body (0.018, 0.045, 0.13) lin = sRGB ≈ (37, 60, 101) on 37 % of the area, Accent (0.85, 0.52, 0.02) = bright yellow on 11 %. | Area: Body 37 %, Polymer 22 %, Dark 18 %, Accent 11 %, Rubber 5 %, Metal 5 %, Glow 2 % |
| D7 | Too much glow | Kestrel: 3 coil windows + mag window + peep ring + post dot = 2 % of area, Neon at full brightness outdoors. | 2 % |
| D8 | Renders do not predict the game | `weapon_preview.py` lights with a blue key on a navy background; the gun looks moody there and royal blue in daylight Studio. HIP_OFFSET etc. are hard-coded copies of `GunplayConfig`. | render L\* p50 ≈ 7 vs game far brighter |
| D9 | Little tertiary detail where the eye looks | Detail is spread evenly and sparsely; the camera-facing left side has an engraving and 4 screws. | – |

Triangle counts are **not** the problem (Kestrel ≈ 29k gun triangles, Gun_Body 7k). The new
low polys stay in the same range.

---

## 4. Targets

### 4.1 Scale

1 stud ≈ 0.28 m (Kestrel 3.29 studs ≈ 0.92 m, a full-size rifle). So **1 mm ≈ 0.0036 stud**.
All sizes below are in studs with millimetres in brackets.

### 4.2 Why 4K: screen density maths

Roblox `FieldOfView` is vertical; game default 80° (`MovementConfig.BaseFieldOfView`). Pixels per
stud on screen at distance d: `H / (2 · d · tan(40°)) = H / (1.678 d)`.

| Part | Distance from camera (hip) | 1080p | 1440p |
|---|---|---|---|
| Rear receiver / sight | ≈ 1.1 stud | 585 px/stud | 780 px/stud |
| Handguard | ≈ 1.8 stud | 358 | 477 |
| Muzzle | ≈ 2.4 stud | 268 | 358 |

Kestrel surface area is ≈ 11.5 stud². At 70 % UV use: 2048² → ≈ 505 px/stud, 4096² → **≈ 1010
px/stud**. Only 4K keeps the receiver at ≥ 1.3× screen density at 1440p (no blur in inspect). The
engine streams lower mips on weaker devices automatically.

### 4.3 Budgets per first-person weapon

| Item | Target | Hard limit |
|---|---|---|
| Low-poly gun triangles (no arms) | 18k-28k | every mesh ≤ 19,500 |
| High-poly triangles | 0.5-3 M | bake time ≤ 25 min on 4 CPU |
| Gun texture set | 4096²: Color, Normal; 2048²: Roughness, Metalness, Emissive | – |
| Texel density, Gun set | 900-1100 px/stud; camera-facing left side + top + sight × 1.25 | island scale variance ≤ 15 % (except the × 1.25 group) |
| UV use of the 4K sheet | ≥ 70 % | ≥ 65 % |
| Padding (bake margin) | 16 px at 4K | ≥ 8 px |
| MeshParts per weapon | ≤ 20 | ≤ 28 |

Arms stay in their own set and are owned by the hands spec.

### 4.4 Shape targets

| Item | Target |
|---|---|
| Primary masses | 4-6 per gun, each recognisable in a 64 px tall black silhouette |
| Secondary forms | each primary mass broken by 2-4 secondary forms (plates, ribs, steps, lightening cuts) |
| Tertiary detail | concentrated in 3 clusters: receiver left side, sight/top, mag well. ≥ 25 tertiary items (screws, pins, labels, small cuts) on the left side and top together |
| Cross-section | no primary mass may be a constant-width extrusion over > 60 % of its length: use two-view shaping, side chamfers, top taper or a step |
| Bevel radii, high poly | large outer edges 0.011-0.018 (3-5 mm); panel edges 0.0055-0.009 (1.5-2.5 mm); small parts 0.0028-0.004 (0.8-1.1 mm). Profile 0.5-0.7, 3-5 segments |
| Low-poly chamfer | only on edges whose high-poly radius ≥ 0.009 and that show in silhouette or near the camera: 1 segment, width = high-poly radius, `harden_normals`, then WeightedNormal (FACE_AREA, keep sharp). Everything else is a plain hard edge = UV seam |
| Shading | no `_sharp_split` on the new low poly; custom split normals exported in the FBX |

### 4.5 Material and value targets (judged on the neutral rig and the texture maps)

| Item | Target | Hard fail |
|---|---|---|
| Dielectric albedo floor | ≥ 26 sRGB | < 22 |
| Dielectric albedo ceiling | ≤ 200 sRGB except stencil paint | > 240 |
| Raw metal base colour | 150-215 sRGB, metalness ≥ 0.9 | < 120 |
| Neutral share (graphite, gunmetal, black polymer, steel) | ≥ 70 % of gun area | < 60 % |
| Brand colour (Accent) | 8-18 % | > 22 % |
| Signal colour (markings, small parts) | 1-3 % | > 4 % |
| Emissive (mask + Glow parts) | 0.4-1.2 % | > 1.5 % |
| Edge-wear chips on painted surfaces | Vanta 2-4 %, Halcyon 1-3 %, Brask 5-9 % of painted area | > 2× target |
| Roughness spread | p10-p90 of 0.30-0.78 over the gun, per material ±0.06 breakup | a material with p90-p10 < 0.05 (looks like plastic) |
| Distinct materials | ≥ 6 per gun (e.g. painted steel, anodised alloy, polymer, rubber, bare steel, stencil paint, glass/emissive) | < 5 |

### 4.6 Review metrics (rendered, `tools/art/weapon_metrics.py`, W0)

Renders have a transparent background, so the gun mask is exact (alpha). Values on the
**neutral rig, side view** unless noted. Baselines are today's Kestrel.

| Metric | Baseline (approx.) | Target | Hard fail |
|---|---|---|---|
| Gun L\* p50 (neutral rig) | n/a (today's renders are tinted) | 24-40 | > 48 |
| Gun L\* p95 | – | 55-80 (highlights exist) | < 45 (dead, no highlights) |
| Mean chroma C\* | game crop ≈ 20 | ≤ 12 | > 16 |
| Loud pixels (C\* > 45), emissive excluded | game crop ≈ 19 % | ≤ 4 % | > 7 % |
| Highlight continuity: share of silhouette-adjacent convex edges with a highlight band 2-6 px wide (Roblox-match rig, fp shot, 1920×1080) | – | ≥ 60 % | < 40 % |
| Silhouette distinctness (64 px tall masks, pairwise IoU between the 3 guns) | – | ≤ 0.65 | > 0.75 |
| Coverage in `fp` shot (gun + arms alpha, 16:9, 70° vertical) | 7 % (render, 80°) | 16-22 %, muzzle at 58-62 % x / 52-58 % y (**owned by the hands spec**) | – |

---

## 5. Where it plugs in

### 5.1 Files

| File | Change | Task |
|---|---|---|
| `tools/blender/hardsurface.py` (new) | Two-view shape library, dual high/low build, floaters, weighted normals, UV density + packing, explode-bake | W0 |
| `tools/blender/bake_maps.py` (new) | High → low Cycles bakes: Normal, AO, ID, world position, world normal; curvature from normal (numpy) | W0 |
| `tools/blender/texture_composer.py` (new, **pure numpy**, no bpy) | Layered material synthesis → Color, Roughness, Metalness, Emissive | W0 |
| `tools/blender/weapon_materials.py` (new) | Material presets (section 7) and per-manufacturer wear profiles | W0 |
| `tools/blender/weapon_kit.py` | `export_weapon_v2` (custom normals, 4K/2K sets, report v2); keep v1 functions until W3 lands, then delete the dead ones | W0, W3 |
| `tools/blender/driftline_kit.py` | No behaviour change for props (props keep v1). Add `is_cutter` cleanup only if needed | – |
| `tools/blender/weapon_preview.py` | Review v2: reads `HipOffset`, `HipRotation`, `AdsDistance` from `GunplayConfig.luau` and FOV from `MovementConfig.luau` (regex), three rigs (section 9), transparent film, silhouette sheet, contact sheet | W0 |
| `tools/art/weapon_metrics.py` (new) | Metrics from section 4.6 + texture-map metrics (4.3/4.5) → JSON + Markdown | W0 |
| `tests/blender/test_texture_composer.py` (new) | Pure-numpy unit tests (no bpy) | W0 |
| `tools/blender/build_kestrel.py`, `build_wisp.py`, `build_breaker.py` | Rebuilt on the v2 library | W1, W2, W3 |
| `docs/weapons/sheets/<Weapon>.md` (new) + `assets/renders/weapons/<Weapon>_sheet.png` | Reference sheet per weapon (section 8) | W1-W3 |
| `docs/weapons/ARSENAL.md` | Update each built weapon's palette/material lines | W1-W3 |
| `src/client/Gunplay/ImportedViewmodel.luau`, `ViewmodelLooks.luau` | Accept the `Emit` emissive mask on SurfaceAppearance, drive `EmissiveTint` from the weapon glow colour (amber on low ammo, same rule as Glow) | W4 |
| `tools/roblox/upload_textures.py` (new), `tools/roblox/wire_surface_appearance.luau` (new) | Open Cloud upload + Studio MCP wiring | W4 |
| `docs/ASSET_IMPORT.md` | Steps G/H rewritten for v3 | W1-W4 |
| `docs/specs/visual-art-pass.md` | Mark T7 "superseded by spec 08" | this PR |

### 5.2 What must not change (gameplay and code contracts)

- Mesh naming `<Group>_<Look>`, groups `Gun`, `Guard`, `Mag`, `Bolt`, `Charge`, `Trigger`,
  `Pump`, markers `Root`, `Front`, `Top` (required) and `Aim`, `Muzzle`, `Eject`, `MagGrab`,
  `LeftHand`, `Charge`, `Trigger`, `Counter` (see `ImportedViewmodel.luau` header).
- **New markers (for the hands spec's IK):** `Marker_LeftHandFwd` (0.1 stud from
  `Marker_LeftHand` in the direction the support fingers point) and `Marker_LeftHandUp` (0.1 stud
  toward the back of the support hand). Every rebuilt weapon FBX has them. Each build task also
  reports the weapon's support-hand pose name for `GunplayConfig.Viewmodel.PerWeapon[id].LeftHandPose`
  (Kestrel `Handguard`, Wisp `Handguard` if the new hand-stop fits, else `Narrow`, Breaker `Pump`);
  the hands thread owns that config and the pose library.
- Marker positions: **within ±0.01 stud of today's values** unless a deviation is reported and
  agreed with the hands thread (they author hand poses against them). Current values are the
  constants at the top of each `build_*.py`.
- Gun stats, recoil, fire modes (gunplay thread). Coil heat colour logic for `Glow` parts.
- Ammo screen: `Marker_Counter` + SurfaceGui created by the game.

### 5.3 Contract with the hands/characters spec (agreed 2026-12-13 via the coordinator)

- Design space: studs, X right, Y up, gun points −Z; root at the top of the shared
  `weapon_kit.pistol_grip()`; that grip's shape and position do not change (right-hand pose).
- `Marker_LeftHand` per weapon is the support palm target. Support surfaces where the left hand
  goes are **0.33-0.36 wide** (hero hands are authored for 0.35): this fixes the Wisp's narrow
  shroud issue in W2.
- The hands spec owns FOV, `HipOffset/HipRotation/AdsDistance`, arms meshes and
  `docs/VIEWMODEL_ARMS.md`. It adds viewmodel FOV compensation: the gun is drawn as if the camera
  had a fixed **70° vertical** FOV (`ViewmodelFov`), whatever the world FOV. Review renders read
  the live values from config (`ViewmodelFov` if present, else 70) so both specs see the same
  framing. Framing targets from the hands spec (theirs to change): gun + hands **16-22 %** of a
  16:9 frame at hip, muzzle at **58-62 % x / 52-58 % y**, grip leaving the frame bottom-right.
- Arms become one skinned mesh per hero with finger bones and IK (hands spec). The weapon-built
  arms in `viewmodel_arms.py` stay only as a fallback: **no effort on them** in W1-W3 beyond
  keeping the build working.
- Third person: the hands spec puts a held weapon on every character and needs a **world LOD**
  per gun (task W5).

---

## 6. Pipeline v2 (W0) in detail

All code runs headless in the container (`uv venv -p 3.11`, `uv pip install bpy` → bpy 5.0.1,
Cycles CPU). Verified in this thread: bevel modifier has `harden_normals`, `profile`,
`face_strength_mode`; WeightedNormal modifier applies and leaves custom normals
(`mesh.has_custom_normals`); `BakeSettings.use_selected_to_active`, `cage_extrusion`,
`max_ray_distance`, `margin_type`; selected-to-active NORMAL and AO bakes run (0.2-0.5 s at 512²
on a test cube); `Mesh.set_sharp_from_angle` exists.

### 6.1 Shape modelling (`hardsurface.py`)

Each part is defined **once** as a recipe and built twice (HIGH and LOW). API sketch:

```python
part = hs.Part("upper_receiver", group="Gun", material="PaintedSteel", detail_side="-x")
part.two_view(side=[(z, y), ...], top=[(z, x), ...])     # extrude side over X, extrude top over Y, INTERSECT
part.chamfer_top(0.018)                                    # 45° chamfer on the top long edges (both sides)
part.inset_panel(face="-x", rect=(z0, y0, z1, y1), depth=0.006, lip=0.004)  # recessed panel with a raised lip
part.cut(hs.slot_row(...), hs.hex_pocket(...))             # boolean (EXACT), applied on both levels
part.edges(radius=0.014, small=0.006)                      # bevel radii by edge length/angle class
hs.floater(part, hs.screw_hex(r=0.016), at=..., normal=(-1,0,0))  # HIGH only, baked into the low
hs.floater(part, hs.stencil_text("KR-7", size=0.04), ...)  # HIGH only (raised 0.0015) + ID "Stencil"
```

Primitives to provide (all original shapes, parameterised):
`two_view`, `revolve` (barrels, knobs, caps), `rounded_rect_prism`, `chamfer_box`, `inset_panel`,
`rib_array`, `slot_row`, `hex_pocket`, `vent_grille` (floater on HIGH, real cut on LOW only if
≥ 0.02 wide), `rail` (Driftline T-rail: original 0.12-wide profile with 0.035 pitch teeth),
`knurl_patch` (HIGH floater, diamond 0.006 pitch), `screw_hex`, `screw_torx_like` (original
6-lobe), `pin`, `rivet`, `spring`, `cable` (curve), `label_plate` (thin plate + ID Stencil),
`stencil_text`, `chevron_mark`, `bolt_face`.

HIGH build: booleans applied, then bevel (segments 4, profile 0.6, `limit_method="ANGLE"` 30°,
`use_clamp_overlap=True`, `miter_outer="MITER_ARC"`), then optional `SUBSURF` level 1 only on
parts flagged `organic=True` (grips, rubber). Floaters added. Every face carries an integer
**material ID** attribute from `weapon_materials.py`.

LOW build: same booleans, bevel only on edges in the "large" class (1 segment, width = radius,
`harden_normals=True`), `WEIGHTED_NORMAL` (`mode="FACE_AREA"`, `keep_sharp=True`,
`weight=50`), triangulate (BEAUTY). Mark sharp from angle 40° → those edges become **UV seams**
(rule C2). Small cuts narrower than 0.02 are left out of the LOW (they come from the bake).

### 6.2 UVs

1. Seams = sharp edges + smart project islands (angle 66°) on the LOW.
2. `bpy.ops.uv.average_islands_scale()` across all gun objects, then multiply islands whose faces
   face the camera side (normal·(−1,0,0) > 0.5 or normal·(0,1,0) > 0.5, or part flag
   `hero=True` like the sight) by **1.25**.
3. `bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=16/4096, shape_method="CONCAVE")`.
4. Report UV use (% of 4096² covered) and px/stud per island → fail the build if section 4.3
   hard limits fail.
5. Keep only one UV layer (Roblox reads the first; lesson from PR 46).

### 6.3 Bakes (`bake_maps.py`)

- **Explode** before baking: each mesh group (Gun, Mag, Bolt, Charge, Trigger, Pump, Guard) is
  offset by `i · 5` studs on +X, HIGH and LOW together, so parts do not project onto each other;
  moved back after baking.
- Per group: select HIGH objects + active LOW, `use_selected_to_active=True`,
  `cage_extrusion=0.012`, `max_ray_distance=0.03`, `margin=16`, `margin_type="EXTEND"`.
- Maps (all 4096² while composing, float where noted):
  `Normal` (TANGENT, OpenGL), `AO` (16 samples, distance 0.08), `ID` (EMIT of a flat colour per
  material ID from HIGH, nearest-colour decode in numpy), `WorldPos` (EMIT of object-space
  position remapped by the gun's bounding box, float), `WorldNormal` (EMIT of object-space normal
  from HIGH, float).
- **Curvature** is derived in numpy from the tangent normal map: `k = ∂n_x/∂u + ∂n_y/∂v`
  (Sobel), computed at radius 2 and 6 px and combined; convex > 0.5, concave < 0.5; islands
  masked by the UV coverage so seams do not create false edges. This matches the "cavity from
  normal" approach artists use (R7, C5) and avoids Cycles pointiness on the dense mesh.
- Bake samples: 1 for Normal/ID/WorldPos/WorldNormal (no noise), 16 for AO, then a 3 px
  edge-aware blur on AO.
- Sanity: fail if > 0.5 % of covered texels have a normal with z < 0.2 (projection misses), and
  write `<Weapon>_bake_debug.png` showing them.

### 6.4 Texture composer (`texture_composer.py`, pure numpy)

Inputs: the baked maps + a material table (section 7). Output: `Color` (sRGB 8-bit 4K),
`Roughness` (2K), `Metalness` (2K), `Emissive` (2K), plus `Normal` passed through with the
composer's height details (stencil emboss, scratches) added as a normal perturbation.

Layers, in order, per texel:

1. **Base**: colour, roughness, metalness of the ID's material. Tone variation: 3D value noise on
   `WorldPos` (scale 3/stud, ±3 % value) so it never seams.
2. **Material breakup** (R8): per-material filter: brushed (anisotropic noise stretched ×30 along
   the part's long axis in world space) for steel, fine orange-peel for paint, matte stipple for
   polymer, knurl from HIGH for rubber. Roughness ±0.06.
3. **Scratches in the base layer** (R8): thin line noise in world space, density per material
   (paint high, anodised medium, polymer low), reveal the primer/undercoat colour (not bare steel)
   on paint; on bare steel raise brightness +6 % and lower roughness −0.08.
4. **Edge wear**: `convex_curvature × noise(12/stud) × exposure`, thresholded to hit the chip
   coverage target of section 4.5 (the composer searches the threshold so the target % is met).
   `exposure` boosts outer silhouette edges, the mag base, the muzzle, stock heel and corners
   within 0.15 stud of `contact` markers; it is 0 inside recesses. Chips show **bare steel only
   at their core** (≈ 30 % of the chip), the rest is primer.
5. **Cavity grime**: `(1 − AO) × concave_curvature`, colour (20, 19, 17) sRGB, max 35 % opacity,
   roughness +0.15.
6. **Dust**: top-facing (`WorldNormal.y > 0.6`) × low-frequency noise, max 12 % opacity, light
   warm grey, roughness +0.1. Brask ×2, Halcyon ×0.5.
7. **Handling polish**: within contact zones (grip sides, handguard where the left palm sits,
   mag base, charging handle, pump) roughness −0.12 and slightly darker, smoothly falloff.
8. **Stencils/decals**: ID `Stencil` gets the signal or off-white paint with 10-20 % wear
   breakup; text and chevrons come from HIGH floaters, so they are also in the normal map.
9. **Emissive**: ID `Emit` → mask 1.0 (edges softened 1 px). Colour stays white in the albedo
   (tint is set in game).

Unit tests (`tests/blender/test_texture_composer.py`, run with `python -m pytest` in CI if a
Python job exists, otherwise in `tools/blender/selftest.py` called from the W0 PR description):
threshold search hits the target chip % within ±0.5 %; output ranges respect section 4.5
floors/ceilings; ID decode is exact on a synthetic map; 3D noise is identical across a fake UV
seam (same WorldPos → same value); deterministic for a fixed seed.

### 6.5 Export (`export_weapon_v2`)

- FBX: `mesh_smooth_type="OFF"` (custom normals exported as-is; verify in Studio, see §11
  step S2), `use_tspace=True`, axis −Z forward, Y up, apply unit scale as today.
- Textures: written to `assets/models/textures/<Weapon>_Gun_{Color,Normal}.png` (4096) and
  `_{Roughness,Metalness,Emissive}.png` (2048). Embed them in the FBX **only if the FBX stays
  ≤ 60 MB**; otherwise export without textures and rely on W4's route (say so in the report).
  Glow parts keep the flat Glow material.
- Report v2 `assets/models/<Weapon>_report.md`: triangles per mesh, total, largest mesh,
  bounds, UV use, px/stud (median, p10, p90), area % per material, chip %, emissive %, bake time,
  marker table vs previous values (Δ), and the metrics from §4.6. CI-independent: the builder
  pastes it into the PR.

### 6.6 Calibration part (W0 acceptance)

W0 proves the pipeline on a **calibration receiver**: a 1.2-stud receiver block built with
`two_view`, one inset panel, a slot row, 6 screws, a stencil text, a knurl patch, a rail, an
emissive window, and a revolved barrel stub. Output: `assets/renders/weapons/Calibration_*.jpg`
(three rigs + close-up) and its metrics report. Before/after comparison image: the same block
built with v1 (`kit.prism` + `kit.bevel` + old bake) next to v2.

---

## 7. Materials and weapon palettes (`weapon_materials.py`)

Values are sRGB 8-bit for base colour (what the texture map contains); metalness 0-1;
roughness 0-1. The composer converts as needed. These replace `define_standard_looks` colours.

### 7.1 Shared material library

| Material ID | Base colour | Metal | Rough | Breakup | Notes |
|---|---|---|---|---|---|
| `GunmetalAnodised` | (46, 48, 52) | 0.85 | 0.42 | fine brushed | receivers, bolts covers |
| `GraphitePaint` | (40, 42, 46) | 0.0 | 0.58 | orange peel | painted steel; primer under chips (70, 72, 74) |
| `BlackPolymer` | (30, 31, 33) | 0.0 | 0.66 | stipple | furniture; R10 dark allowance |
| `Rubber` | (28, 28, 29) | 0.0 | 0.82 | knurl (HIGH) | grips |
| `BareSteel` | (170, 172, 176) | 1.0 | 0.32 | brushed ×30 | barrel, bolt, pins, chip cores |
| `DarkSteel` (parkerised) | (88, 90, 92) | 1.0 | 0.55 | stipple | barrels/blocks that should not shine |
| `Brass` | (196, 160, 98) | 1.0 | 0.35 | – | cartridges only |
| `StencilOffWhite` | (196, 192, 182) | 0.0 | 0.6 | worn 15 % | text, witness marks |
| `Lens` | – | – | – | – | Glass part, untextured (as today) |
| `Emit` | (230, 236, 240) albedo, emissive mask 1 | 0 | 0.4 | – | sight inserts, readout frame, energy slits |

### 7.2 Per weapon

| Weapon | Neutral base (≥ 70 %) | Brand colour (Accent 8-18 %) | Signal (1-3 %) | Energy (Glow/Emit ≤ 1.2 %) | Wear profile |
|---|---|---|---|---|---|
| **Kestrel AR** (Vanta Arms) | GunmetalAnodised receiver, BlackPolymer furniture, DarkSteel barrel | `VantaNavy` paint (34, 44, 66), rough 0.55: upper-receiver cover and handguard side panels only | `VantaGold` (196, 150, 52): fire selector, charging-handle tip, mag witness stripe, small chevron | cyan (game colour, default (90, 200, 255)): one coil band under the shroud slits + sight inserts | medium: chips 2-4 % |
| **Wisp SMG** (Halcyon) | Graphite anodised receiver, BlackPolymer lower/mag, BareSteel wire stock | `HalcyonBone` off-white ceramic paint (178, 174, 164), rough 0.5: shroud cap + hand-stop panel | `HalcyonTeal` (40, 120, 122): indicator ring, selector; orange (204, 96, 34) only on the safety | pale cyan reflex dot + 2 shroud vents | low: 1-3 %, little dust |
| **Breaker SG** (Brask) | DarkSteel/oxide receiver (62, 60, 56), BlackPolymer ribbed pump, Rubber butt pad | `BraskBronze` burnt bronze paint (92, 66, 44), rough 0.6: heat shield + receiver side plate | worn safety yellow (190, 150, 40): pump band, cap ring; shells oxide red (120, 38, 30) | cyan bead + charge strip | heavy: 5-9 %, dust ×2, grime ×1.5 |

The old bright yellow Kestrel plates become `VantaNavy` (secondary) or GunmetalAnodised (body).
Gold is only a signal colour.

---

## 8. Per-weapon reference sheets (original designs)

Each build task first writes `docs/weapons/sheets/<Weapon>.md` and renders
`assets/renders/weapons/<Weapon>_sheet.png` from a **blockout** (LOW only, flat material colours
by ID, no bakes): orthographic left, top, front, rear + the `fp` camera shot + a 64 px silhouette
strip of all three guns. The sheet is the gate: proceed to HIGH detail only when the blockout
silhouette passes §4.6 distinctness and keeps the markers (§5.2).

Everything below is original. Do not look up or model any real or reference-game gun.

### 8.1 Kestrel AR v3 — Vanta Arms KR-7 (role: all-round workhorse rifle)

- **Story / mechanism** (R3): gas-piston rifle with a "flux" assist coil around the barrel inside
  a ventilated shroud. Mag-fed (30), side-charging on the left, ejection port on the right
  (`Eject` marker); the camera-facing left side shows the charging-handle slot and the readout.
- **Primary masses (5):** upper receiver (long, flat-topped, chamfered top edges, steps down
  toward the handguard), lower receiver + mag well (flared), handguard/shroud (octagonal section
  narrowing 8 % toward the muzzle), stock (skeleton, two struts + butt pad), magazine (slight
  curve, ribbed lower third).
- **Secondary:** left side plate on the upper receiver as a separate bolted plate (VantaNavy)
  with a recessed readout window at the rear; top rail (T-rail) full length of the upper; shroud
  side panels (VantaNavy) with 4 angled slits each showing the coil band; front sight tower and
  rear aperture tower; flared mag well with a bevelled lip; barrel with a three-chamber brake.
- **Tertiary clusters:** (a) left receiver: 6 hex screws on the plate, stencil `KR-7` and
  `VANTA ARMS · DL-0427`, selector with 3 positions (gold tip), charging slot with a gold-tipped
  handle, 2 pins, a small warning chevron; (b) top/sight: rail teeth, aperture ring with
  protective wings, post with tritium-like insert (Emit), tiny elevation dial; (c) mag well: lip
  bevel, release button, witness stripe on the mag (gold), mag floor plate with 2 rivets.
- **Keep:** today's markers (AIM (0, 0.355, 0), MUZZLE (0, 0.04, −2.24), LEFT_HAND
  (−0.02, −0.24, −1.34), COUNTER (−0.148, 0, 0.09), CHARGE, TRIGGER, MAG_GRAB, EJECT), receiver
  width ≈ 0.26, handguard width at LEFT_HAND 0.34-0.36.
- **Changes vs v2:** 3 coil windows → 1 coil band behind slits; yellow plates gone; glow area from
  2 % to ≤ 1.2 %; receiver gets two-view taper (top narrower by 0.02 than the bottom) and a step.

### 8.2 Wisp SMG v2 — Halcyon Dynamics SM-3 (role: close-range, fast handling)

- **Mechanism:** compact closed-bolt SMG, straight 25-round mag, charging knob on top-left,
  hex-ported shroud around a short barrel, folding wire stock.
- **Primary masses (5):** compact receiver (taller than wide, rounded top corners r 0.03),
  shroud (hex outer section, short), mag (straight, slim), reflex sight (hex frame, glass),
  wire stock (two rods + pad).
- **Secondary:** HalcyonBone shroud cap and a **hand-stop panel 0.34 wide** under the front of
  the receiver at `LEFT_HAND` (fixes the hero-hand fit); ribbed mag base; sight base clamp; side
  lightening pockets on the receiver.
- **Tertiary:** left side: 4 screws, stencil `SM-3` and `HALCYON DYNAMICS`, teal indicator ring
  around the selector, orange safety dot; sight: 2 clamp screws, a brightness dial, glass with a
  subtle edge tint; shroud: 6 hex ports (2 lit), front sling loop.
- **Keep:** AIM (0, 0.36, −0.3), MUZZLE (0, 0.03, −1.3), MAG_GRAB, LEFT_HAND (−0.02, −0.2, −0.9)
  (Y may move to −0.22 if the hand-stop needs it; report the Δ).

### 8.3 Breaker SG v2 — Brask Heavy Industries SG-12 (role: close-range burst damage)

- **Mechanism:** pump-action, tube-fed (6), side-saddle with 4 shells on the left, heat shield
  over the barrel, bead + ghost ring sights, cyan "charge strip" on the receiver as the only
  energy element.
- **Primary masses (5):** thick receiver (two-view: wider at the bottom, heavy chamfers), barrel +
  tube with clamp, heat shield (vented, BraskBronze), ribbed pump (BlackPolymer), solid stock with
  cheek riser and rubber pad.
- **Secondary:** bolted side plate on the receiver (BraskBronze, 6 exposed hex bolts), side-saddle
  bracket, tube cap with a worn yellow ring, barrel clamp with 2 bolts, loading port.
- **Tertiary:** stencil `SG-12` and `BRASK HEAVY INDUSTRIES`, weld seams (HIGH floater beads)
  on the bracket, pump ribs with yellow band, shells with brass bases and oxide-red hulls,
  rivets on the heat shield, sling swivel.
- **Keep:** AIM (0, 0.33, 0), MUZZLE (0, 0.08, −2.1), MAG_GRAB (0, −0.34, −0.38), LEFT_HAND
  (0, −0.18, −1.18) on the pump (Pump group carries the support hand), pump width 0.34-0.36.

---

## 9. Review renders v2 (`weapon_preview.py`)

All shots 1920×1080, Cycles, film transparent (alpha = gun + arms mask), filmic/AgX off
(Standard view transform) so values match Roblox more closely.

| Rig | Purpose | Lights |
|---|---|---|
| `neutral` | material/value checks (metrics) | white world 0.35, key area light 45° left-top (5600 K-equivalent white), fill 25 %, rim 40 % |
| `roblox_day` | predicts the firing range | sun from the range preset's `ClockTime`/`GeographicLatitude` direction (read `src/shared/Graphics` preset files, document which), sky ambient colour from the preset, exposure from the preset |
| `interior` | predicts Coil Station | one warm and one cool area light, dark world 0.05 |

Camera: vertical FOV = `ViewmodelFov` from config if present, else **70°** (hands spec framing;
today's script uses 80). Shots: `fp` (hip, from config), `ads`, `inspect_left` (gun rotated 35° to show the left side at
0.9 stud), `side`, `top`, `front`, `3q`, `detail_receiver`, `detail_sight`, `silhouette`
(black on white, 64 px tall strip of all built guns). A contact sheet `<Weapon>_contact.jpg`
puts `fp`/`ads`/`inspect_left` × 3 rigs in a grid. Renders are JPG 90 % in
`assets/renders/weapons/` (≤ 600 KB each; keep the repo small).

---

## 10. Studio route (W4)

Two routes; the builder documents both in `docs/ASSET_IMPORT.md`.

**Route A (no setup):** Studio → Import 3D the new FBX (Merge Meshes OFF) as today (step G/H).
If the FBX was exported without embedded textures (§6.5), the importer gives untextured parts;
then continue with route B step 3 using manually uploaded images (Asset Manager → Bulk Import the
5 PNGs, copy their ids).

**Route B (repeatable, recommended):**
1. Person creates an Open Cloud API key once (Creator Dashboard → Open Cloud → API Keys, access
   **Assets: Read + Write**, their own account) and stores it as a user environment variable
   `ROBLOX_OPEN_CLOUD_KEY` on their PC. Never in the repo, never in chat.
2. On their PC (Remote Control thread or PowerShell):
   `python tools/roblox/upload_textures.py Kestrel` → uploads the 5 PNGs as images (Decal type),
   polls `operations/{id}`, writes `assets/models/<Weapon>_assets.json` with the image ids (ids are
   not secret; commit it). Re-run after every rebuild.
3. Import the FBX via Import 3D (meshes), drag into `DriftlineAssets.Viewmodels`.
4. With Studio MCP connected, run `tools/roblox/wire_surface_appearance.luau` (the RC/MCP session
   pastes it): it reads the ids (pasted table generated by step 2) and creates/updates one
   SurfaceAppearance per textured part (`ColorMap`, `NormalMap`, `RoughnessMap`, `MetalnessMap`,
   `EmissiveMaskContent`, `EmissiveStrength = 1`), then prints a table part → maps for the PR.
5. Save the place.

Uploads of images have no monthly cap like audio (audio is 100/month, ID-verified); still, only
upload when a weapon changes. Builders mark route B **untested** until the person or the RC thread
runs it once.

Code (W4): `ImportedViewmodel` keeps SurfaceAppearances; `ViewmodelLooks` sets
`EmissiveTint` = the weapon's current glow colour (same rule as `Glow` parts: cyan, amber below
25 % ammo, heat whitening) when `EmissiveMaskContent` is set. Lune test with the Roblox mock that
the tint follows the glow colour; luau-lsp clean.

---

## 10b. World LODs (W5)

For the held weapon on third-person characters (hands spec) and later loot pickups:
`assets/models/<Weapon>_World.fbx`, meshes `World_<Look>` (one or two meshes), **≤ 3,000
triangles** total, same root, axes and scale as the viewmodel, markers `Root`, `Front`, `Top`,
`Muzzle`, `LeftHand`, `LeftHandFwd`, `LeftHandUp`. Built from the same recipe with a `lod="world"`
flag in `hardsurface.py` (drop tertiary parts and cuts under 0.05 stud, bevels off, silhouette
kept) and re-baked from the **same HIGH** into one **1024²** set (Color, Normal, Roughness,
Metalness; no emissive mask, Glow as a tiny Neon part). Check: 64 px silhouette IoU with the
viewmodel ≥ 0.9. Until W5 lands the hands spec's builder falls back to the viewmodel Gun group.

## 11. Acceptance criteria

A weapon task (W1-W3) is done when all of these hold:

1. **Budgets** (§4.3) and **materials/values** (§4.5) pass in the report; no hard fail.
2. **Metrics** (§4.6) pass on `neutral` and `roblox_day` renders; numbers pasted in the PR.
3. **Markers** within ±0.01 of the previous values (or a reported, agreed Δ); grip unchanged.
4. **Sheet** exists and the blockout silhouette distinctness passes.
5. **Visual checklist** (builder self-check on renders, then the person in Studio):
   1. No flat-faceted bevels; highlights roll along every outer edge in `fp` and `inspect_left`.
   2. At least 6 distinct materials read in `detail_receiver`.
   3. No white outline effect; chips only on exposed corners.
   4. Gun reads as dark neutral metal/polymer first, brand colour second, glow third.
   5. Text and screws are crisp in `detail_receiver` (no blur at 4K).
   6. Hero hands sit on the support surface without clipping (with `DriftlineAssets.Arms.Kestrel`).
6. **Studio** (person or RC thread, ~5 min per weapon, after import):
   - S1: training range at noon, screenshots hip / ADS / inspect (press T) for each gun.
   - S2: click a `Gun_*` part: SurfaceAppearance has 4-5 maps; edges look smooth, not facetted
     (proves custom normals survived the importer; if facetted, report it: fallback is exporting
     with `mesh_smooth_type="FACE"` and keeping chamfer segments 2).
   - S3: `python tools/art/screenshot_metrics.py shot.png --region=weapon` on the hip shot:
     mean C\* ≤ 14 and loud % ≤ 6 (baseline 19.7 and 19.3).
   - S4: Shift+F5 FPS on the person's PC with the gun on screen: no drop > 3 % vs the v2 gun.

W0 is done when the calibration part passes 1, 2, 5.1-5.3, 5.5 and the unit tests pass, and
`build_kestrel.py` v2 still builds unchanged (no regression for v1 users until W1).

---

## 12. Test plan

- **CI** (existing): StyLua, Selene, Rojo build, Lune specs, luau-lsp. Python tools are not in CI
  today; W0 adds `tools/blender/selftest.py` (numpy only) and the builder runs it and pastes the
  output. If adding a CI job is a one-file change in `.github/workflows`, add `python -m pip
  install numpy pillow && python tools/blender/selftest.py`.
- **Offline**: build script → report → renders → `weapon_metrics.py` → contact sheet.
- **Studio**: §11 step 6 (person or the Remote Control thread on DESKTOP-I3JF614).
- **Performance**: 4K maps × 2 per gun + 2K × 3, three guns ≈ 3 × (2 × 64 MB + 3 × 16 MB)
  uncompressed in the worst case; texture streaming trims mips on weaker devices. S4 checks it.

---

## 13. Out of scope

- FOV, viewmodel framing, arms and gloves, animation clips (hands/characters spec).
- New weapons from `ARSENAL.md` (they reuse this pipeline later: spec 06).
- Attachments as separate meshes (optics, mags, stocks): later; mounts stay as today.
- Skins and rarity variants (the composer's wear profiles make this cheap later).
- Weapon audio and VFX.

---

## 14. Build prompts (paste into a new thread)

Shared preamble for every prompt:

> You are building part of Driftline (repo gamebrentnl-sys/Driftline). Read
> `docs/specs/weapon-models.md` fully first; it is the source of truth. Follow it exactly and
> report deviations in the PR instead of guessing. Blender: `uv venv -p 3.11 && uv pip install
> bpy` (bpy 5.0.1, Cycles CPU; Workbench/Eevee do not work in the container). Keep everything
> original (no reference-game names, shapes, art). Do not change gameplay, markers (±0.01) or the
> shared pistol grip. Commit FBX, textures, renders and the report. One PR, merge into main once
> CI is green. Write the PR and docs in English; report to the person in Dutch. List every Studio
> step the person needs in `docs/ASSET_IMPORT.md`.

**W0 – Hard-surface pipeline v2 (recommend Opus)**
> Implement spec 08 §6 and §9: `tools/blender/hardsurface.py`, `bake_maps.py`,
> `texture_composer.py` (pure numpy), `weapon_materials.py`, `export_weapon_v2` in
> `weapon_kit.py`, review v2 in `weapon_preview.py` (config-driven framing, 3 rigs, transparent
> film, silhouette + contact sheets), `tools/art/weapon_metrics.py` (§4.3-4.6), and
> `tools/blender/selftest.py` with the composer tests of §6.4. Prove it on the calibration part
> (§6.6) with a v1-vs-v2 comparison render and the full report. Do not touch the three gun build
> scripts except to keep them working. Report bake times and any bpy 5 API differences you hit.

**W1 – Kestrel AR v3**
> Rebuild `tools/blender/build_kestrel.py` on the v2 pipeline per spec 08 §7.2 and §8.1. Start
> with the blockout sheet (`docs/weapons/sheets/Kestrel.md`, `Kestrel_sheet.png`) and check
> silhouette + markers before detailing. Then HIGH/LOW, bakes, composer, export, renders, metrics.
> Meet §11 items 1-5 and paste the report and metrics into the PR. Update `ARSENAL.md` (Kestrel
> section) and ASSET_IMPORT steps G/H (re-import Kestrel). Tag the person's Studio checks (§11.6)
> as open.

**W2 – Wisp SMG v2**
> Same as W1 for `build_wisp.py` per §7.2 and §8.2, including the 0.34-wide hand-stop at
> `LEFT_HAND` that fixes the hero-hand fit (tell the hands thread via the coordinator if
> `LEFT_HAND` moves). Reuse W1's patterns; don't edit `build_kestrel.py` or `build_breaker.py`.

**W3 – Breaker SG v2**
> Same as W1 for `build_breaker.py` per §7.2 and §8.3 (heavy wear profile, Pump group carries the
> support hand, pump 0.34-0.36 wide). After it lands, delete v1-only helpers in `weapon_kit.py`
> that no weapon uses any more (props keep `driftline_kit`/`prop_baker`).

**W5 – World LODs**
> Implement spec 08 §10b for Kestrel, Wisp and Breaker after W1-W3 are merged: `lod="world"` in
> `hardsurface.py`, `<Weapon>_World.fbx` ≤ 3k triangles with the listed markers, one 1024² set
> baked from each gun's HIGH, silhouette IoU check, renders `<Weapon>_World_3q.jpg`, an
> ASSET_IMPORT step for `DriftlineAssets.WorldWeapons.<Weapon>` (confirm the folder name with the
> hands thread via the coordinator before writing it).

**W4 – Studio route + emissive masks**
> Implement spec 08 §10: `tools/roblox/upload_textures.py` (Open Cloud Assets API, key from env
> `ROBLOX_OPEN_CLOUD_KEY`, never logged; dry-run flag; writes `<Weapon>_assets.json`),
> `tools/roblox/wire_surface_appearance.luau` (Studio MCP / command bar), and the
> `ViewmodelLooks`/`ImportedViewmodel` emissive tint support with a Lune test. Rewrite ASSET_IMPORT
> steps G/H with route A and route B. Mark route B untested until it is run on the person's PC.

---

## Sources

[dex]: https://www.dexerto.fr/apex-legends/respawn-revele-les-concepts-des-armes-dapex-r-301-r-99-et-dautres-1256644/
[xbox]: https://news.xbox.com/en-us/2014/02/13/games-titanfall-weapons/
[sub]: https://www.adobe.com/products/substance3d/magazine/apex-legends-texturing-battle-royale-phenomenon-2019.html
[gary]: https://gerridoo.artstation.com/projects/Ye6zPq
[nem]: https://80.lv/articles/a-look-at-apex-legends-superconductor-skin-for-nemesis-burst-ar
[pc]: https://polycount.com/discussion/237029/breakdown-of-the-aaa-pipeline-for-game-ready-realistic-hero-props
[wing]: https://80.lv/articles/recreating-wingman-from-apex-legends-in-maya-and-substance-painter
[pbr]: https://www.adobe.com/learn/substance-3d-designer/web/the-pbr-guide-part-2
[rbxmesh]: https://create.roblox.com/docs/art/modeling/specifications
[rbxtex]: https://create.roblox.com/docs/art/modeling/texture-specifications
[4k]: https://devforum.roblox.com/t/4k-texture-rendering/4316229
[ts]: https://devforum.roblox.com/t/introducing-texture-streaming/4144855
[oc]: https://create.roblox.com/docs/cloud/guides/usage-assets
[emissive]: https://devforum.roblox.com/t/studio-beta-emissive-masks/4034414

- Dexerto (2020), Respawn 3D art director Ryan Lastimosa on weapon concepts: [dex]
- Xbox Wire (2014), "Weaponized: Designing the Weapons of Titanfall": [xbox]
- Adobe Substance (2019), "Apex Legends – Texturing the Battle Royale Phenomenon": [sub]
- Gary Do, Respawn senior hard-surface artist, ArtStation and 80.lv: [gary], [nem]
- Polycount AAA hero prop breakdown: [pc]; 80.lv Wingman recreation (fan work, craft only): [wing]
- Adobe PBR Guide part 2: [pbr]
- Roblox docs and DevForum (mesh/texture specs, 4K, texture streaming, Open Cloud): [rbxmesh], [rbxtex], [4k], [ts], [oc]
