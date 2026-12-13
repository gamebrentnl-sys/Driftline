# Spec: Visual art pass ("from toy world to grit")

Status: ready for builders · Author: spec thread (Opus) · Date: 2026-12-13
Scope owner after merge: one builder thread per task below (Sonnet). Builders follow this spec and
**report deviations back instead of guessing**.

---

## 0. TL;DR for builders

The first real Studio test (2026-12-13, Coil Station interior, screenshots in the project folder
`1_coil_station_reactor_kestrel_ar.jpg`, `2_coil_station_reactor_wide.jpg`) looks like a bright,
clean toy world. Measured on those screenshots (section 4) the environment is **too bright
(median L\* 58-61), too evenly lit (29-31 % of pixels are bright, only 14-17 % real shadow) and far
too colourful (mean chroma 34-48, 21-42 % of pixels "loud")**. The reference game's look is the
opposite: dark steel and concrete, pools of motivated light with dark gaps between them, colour
only in lights, signage and small accents, and wear on everything.

Nine small tasks fix this. Four are **code only** and give most of the win with no Studio uploads:

| # | Task | Type | Depends on | Studio step for the person |
|---|---|---|---|---|
| T0 | Photo-mode cameras + metrics baseline | code | – | none |
| T1 | Interior lighting foundation (zone profiles, shadow budget, debug readout) | code | T0 | none |
| T2 | Coil Station light rig (pools of light instead of a lamp grid) | code | T1 | none |
| T3 | Palette pass (desaturate kit colours, kill the blue checkerboard) | code | T2 | none |
| T4 | Training dummies look like Driftline, not default avatars (**moved to firing-range.md FR-B**) | code | – | none (better with step C done) |
| T5 | Grime card kit (Blender atlas + placement module) | Blender + code | T3 | import 1 FBX + paste 1 script |
| T6 | Material library v2 (rougher, macro variation, worn variants) | Blender/Python + code | T3 | re-run step B |
| T7 | ~~Weapon look v3~~ **superseded by [spec 09 weapon models](weapon-models.md)**, do not build | – | – | – |
| T8 | Coil Station props re-bake in the new palette with wear | Blender | T3 | re-run step F (6 props) |

Order: T0 → T1 → T2 → T3 strictly sequential (T2 and T3 both edit `SciFiKit.luau`). T4 and T7 can
run in parallel with anything. T5, T6, T8 start after T3 is merged (they bake against the new
palette). Every task is its own PR; merge into `main` once CI is green (project rule).

Ready-to-paste build prompts are in section 12.

---

## 1. Goal and feel

**Goal:** an interior that a player would screenshot and mistake for a modern hero shooter at a
glance: heavy, used, industrial, moody, but still perfectly readable in a fight.

**Feel words:** grit and glamour; heavy; lived-in; cold steel lit by a few warm and cool lamps;
the glowing reactor is the hero, everything else steps back.

"Grit and Glamour" is literally the brief the reference game's art director gave the texture team:
weathering separates the flashy hero assets from the grimy base world
([Adobe Substance interview with Respawn, 2019][sub]). That is our north star: **the world is grimy
so that heroes, weapons, energy and pickups can glow.**

Everything stays original (project rule 3): no names, characters, art, sounds, logos, layouts or
textures from the reference game. We copy principles and numbers, never content.

---

## 2. Diagnosis: why it looks like a toy (with code references)

| # | Symptom in the screenshots | Root cause in code |
|---|---|---|
| D1 | Interior evenly lit "like midday" | `SciFiKit.ceiling` puts a shadowed `SurfaceLight` fixture in **every other 12-stud cell** (`SciFiKit.luau` ~l.361-387): the 64×96 hall gets ~20 identical lamps on a grid. Every 3rd wall panel adds a `SurfaceLight` strip (`SciFiKit.wall`, `lightEvery = 3`). Coils/reactor add PointLights with Range 32-40. Zone profile `ReactorHall` then **adds +0.3 exposure** (`LightingZones.luau`). Result: no dark gaps anywhere. |
| D2 | Walls read as clean white | `SciFiKit.Colors.Panel = (196,204,216)` is L\* 82, `PanelInset` L\* 66. The ceiling backing uses `PanelInset`, so lit ceiling cells read as skylights. Painted industrial metal should sit at L\* 30-45. |
| D3 | Toy palette | Saturated albedos side by side: `Duct (70,96,190)` C\* 56, `Band (196,58,48)` C\* 66, `Hazard (255,196,30)` C\* 80, blue-tinted `Floor/FloorAlt` in a **checkerboard**, `Steel` and `Navy` both blue-tinted. Yellow floor lines on every coil. |
| D4 | Blue glow everywhere | Every wall panel has a full-width neon strip in `Glow (110,190,255)`, plus catwalk edge glow, plus coil/reactor glass. Zone bloom threshold 1.1 lets most of it bloom. |
| D5 | No wear, no story | Tileable MaterialVariants only; no contact grime, no leaks, no edge wear, no decals or stencils. The only "AO" is a 0.3-stud skirting part. |
| D6 | Weapon looks plastic/toy | Kestrel `body = (0.018,0.045,0.13)` linear = saturated blue, `accent = (0.85,0.52,0.02)` = bright yellow over large plates; `define_standard_looks` roughness 0.38-0.42 → glossy. Measured weapon region: chroma 22-30, 22-25 % loud pixels. |
| D7 | Default Roblox dummies | `FiringRange.makeDummy` and `TestRange` use `CreateHumanoidModelFromDescription` with light grey limbs and the default face. |
| D8 | "Interior lighting not active?" | Could not be confirmed from screenshots. `ZoneLighting` only blends Ambient/Env scales/bloom/CC; nothing on screen tells the tester which profile is active. **T1 adds a readout so this is never a guess again.** |
| D9 | Main menu floats over open sky | Out of scope here (frontend thread). Logged as a finding; see section 13. |

The good news: D1-D4 and D7 are pure code changes with no uploads. They are most of the gap.

---

## 3. Research: how the reference look is built, mapped to Roblox

### 3.1 What we know from the reference team (sourced)

- **Grit and glamour.** Weathering is the tool that separates hero assets from the base world;
  heavy grime sits high in the layer stack; edge wear follows the real grooves and bevels of the
  model ([Substance interview][sub], Brian Burrell, Patrick Yeung).
- **Darker albedo ranges for weapons and characters than for environments**, enforced by a custom
  PBR chart and an **in-game value checker** used in playtests ([same source][sub]). We copy the
  idea: our `tools/art/screenshot_metrics.py` is our value checker.
- **Weapons: base layers carry scratches; decals, wear, weathering and screws come after; masks do
  the work** ([same][sub], Wonjae Kim).
- **Tonemap matters:** matching the texturing tonemap to the game avoids washed-out art ([same][sub]).
- Engine: deferred renderer, TAA, SSAO ([Valve dev wiki][vdc]). We cannot add SSAO in Roblox, so we
  fake contact darkening with grime cards (T5) and dark contact strips.

### 3.2 Principles we derive (our analysis, not quotes)

These are the art rules builders apply. Numbers are design targets, calibrated against our own
screenshots via the metrics in section 4.

1. **Value structure ~ 40 / 45 / 15.** About 40 % of an interior frame is real shadow (L\* < 20),
   45 % mid-tones, at most ~15 % bright (lamps, lit pools, sky through doors). Today we are at
   14-17 / 53-56 / 29-31.
2. **Motivated light, pools and gaps.** Every light has a visible source; lights are placed for
   gameplay (doors, cover, routes, the hero object), not on a grid. Between pools, floor drops 2-3
   stops (≈ 4-8× darker).
3. **Temperature contrast.** Cool "work light" overheads (≈ 5600-6500 K) against warm practicals
   (≈ 2700-3500 K) at doors, desks and under the catwalk; energy colour (cyan) only from the
   reactor/coils. Global ambient near-neutral and very low.
4. **Colour lives in light and accents, not in surfaces.** ≥ 85 % of surfaces are near-neutral
   (C\* < 10). Loud accents (hazard orange/yellow, red, energy cyan) ≤ 5-8 % of the frame, used to
   mark doors, hazards, interactables and the hero object.
5. **Wear tells where people go.** Contact grime where walls meet floors, soot above lamps, leak
   streaks under pipes and vents, scuffs along walk lanes, chipped edges on anything people touch.
6. **Readability first.** Players/dummies must separate from the background: backgrounds get
   darker and calmer so characters pop; no crushed black on character faces at gameplay range.

### 3.3 Roblox engine facts that constrain the design (sourced, Dec 2026)

| Fact | Consequence for us | Source |
|---|---|---|
| `Lighting.LightingStyle = Realistic` is the full shadow model; `ShadowSoftness` works only in Realistic. | Keep Realistic (already set by `LightingApplier`). | [Roblox docs: Global lighting][rbx-light] |
| `PrioritizeLightingQuality = true` keeps advanced shadows/shaders at closer distances when quality drops; `false` keeps view distance instead. | Set **true while the camera is in an interior zone on High+**, false outdoors (BR sightlines). | [same][rbx-light] |
| `Ambient` applies indoors and outdoors; `OutdoorAmbient` only where the sky is visible. | Interior darkness is driven by `Ambient` + `EnvironmentDiffuseScale` + our local lights. | [same][rbx-light] |
| Light `Range` max is **120** studs since 2025-09-23 (was 60); cost rises sharply with range; Roblox recommends **fewer, larger lights**. | Replace the lamp grid with a few larger spot/point lights. | [DevForum: Extended light ranges][range] |
| Community reports: about **16 shadow-casting lights** render at once; above that the engine swaps "most important" lights → **flicker**. Not officially documented. | Cap our `ShadowBudget` at ≤ 12 on every tier. | [DevForum flicker thread, Jan 2026][flicker] |
| Light attenuation/falloff control is still not exposed (feature request open; v748 notes mention work, no toggle). | Shape pools with `SpotLight.Angle` and placement, not falloff curves. | [Falloff request][falloff], [Release notes 748][rn748] |
| `ColorGradingEffect` has one property, `TonemapperPreset` (`Default`/`Retro`). LUT colour grading is announced as "coming soon". | Grade with `ColorCorrectionEffect` for now; leave a hook for LUTs. | [API ref][cge], [RN 748 comments][rn748] |
| 4K textures render since **2026-01-30** on MeshPart, SurfaceAppearance, Texture, Decal, MaterialVariant via Texture Streaming; up to 8K import, 4096² rendered; built-in materials not upgraded. | Atlases may be 2048-4096. Streaming protects low-end devices. | [DevForum: 4k texture rendering][4k] |
| SurfaceAppearance `AlphaMode`: Overlay, Transparency (cut-out), TintMask, Opaque. Maps cannot be changed by scripts at runtime (only `Color` tint). Normal maps: OpenGL tangent space. | Grime cards = MeshParts with SurfaceAppearance `AlphaMode = Transparency`, set once by a Studio command-bar script. | [Roblox docs: PBR textures][sa] |
| MaterialVariant `AlphaMode` is a **Studio beta** (2026-02-18). | Don't depend on it for shipping. | [DevForum beta][mvalpha] |
| Emissive masks (`EmissiveMaskContent`, `EmissiveStrength`, `EmissiveTint`) on SurfaceAppearance/MaterialVariant are **live** (since 2026-02-12). | Future: weapon screens/sights and props glow without Neon parts. Out of scope for this pass except as a note in T7/T8. | [DevForum emissive masks][emissive] |
| Many decals on one big part via `UVOffset/UVScale` is slow (each pixel shaded ~40×); engine team recommends **separate small parts** for many small decals. | Grime = small separate cards, never stacked offset decals on walls. | [DevForum decal perf, Sept 2026][decalperf] |
| Roblox's own realism demo puts heavy wear on unique maps and uses trim sheets kept clean; ColorMap/Roughness can often drop 1-2 mip sizes without visible loss. | Tileables stay fairly clean; wear comes from cards (T5) and baked props (T8). | [Duvall Drive: Materialize the world][duvall] |
| MeshPart triangle cap 20 000 per mesh (project note). | Props stay split per part where needed. | project memory |

---

## 4. Measurable targets (the value checker)

Tool (added with this spec): `tools/art/screenshot_metrics.py`
(`python tools/art/screenshot_metrics.py shot.png --region=world`). It converts to CIE L\*a\*b\* and
reports lightness percentiles, dark/bright/mid shares, mean chroma and "loud" pixel share.
Regions: `world` (left/upper environment, avoids HUD and viewmodel), `weapon` (viewmodel),
`hud` (everything but HUD corners), `full` (photo-mode shots).

### 4.1 Baseline (measured on today's Studio screenshots)

| Shot / region | L\* p50 | dark % (L\*<20) | bright % (L\*>80) | chroma mean | loud % (C\*>45) |
|---|---|---|---|---|---|
| 1 reactor+AR / world | 58.1 | 16.7 | 28.7 | 33.9 | 20.8 |
| 2 wide / world | 61.2 | 13.8 | 30.9 | 47.8 | 41.8 (yellow door in foreground) |
| 1 / weapon | 5.5 | 67.3 | 3.6 | 22.5 | 22.6 |
| 2 / weapon | 26.2 | 43.3 | 2.6 | 30.1 | 25.1 |

### 4.2 Targets (photo-mode shots from T0, region `full`, High tier, 1920×1080)

| Metric | Interior target | Hard fail |
|---|---|---|
| L\* p50 | 24-38 | > 45 or < 15 |
| L\* p95 | ≥ 80 (lamps and pools must exist) | < 70 |
| dark_share | 30-50 % | < 22 % or > 65 % |
| bright_share | 4-14 % | > 20 % |
| chroma_mean | ≤ 14 | > 20 |
| loud_share | ≤ 7 % (reactor shot ≤ 12 %) | > 15 % |
| Weapon region chroma_mean | ≤ 12 | > 18 |
| Weapon region loud_share | ≤ 5 % | > 10 % |

Calibration: if the person wants to compare with the reference game, they may grab 3-5 of their
own gameplay screenshots of interiors and run the tool locally. **Never commit reference-game
images to the repo.** If the numbers for those differ a lot from these targets, report and adjust
the targets in this file (one PR), don't silently drift.

### 4.3 Visual checklist (person judges side-by-side, before/after)

1. From the corridor you see three separate pools of light on the floor with darker floor between.
2. The reactor is clearly the brightest, most colourful thing in the hall.
3. Walls read as painted steel (mid-dark grey), not white plastic. No blue checkerboard floor.
4. At most two loud accent colours visible in any shot (e.g. hazard orange + energy cyan).
5. Every wall/floor join has a dark contact line; at least one leak streak, one soot mark and one
   stencil are visible in every photo-mode shot (after T5).
6. The Kestrel AR reads as dark gunmetal with small coloured markings, not as a blue-yellow toy.
7. Dummies look like training robots/frames in matte grey with orange markings, not avatars.
8. A dummy at 30 studs in the darkest pool is still clearly visible (silhouette + rim).

---

## 5. Palette (hex, L\*, C\*, and how much of the frame)

All values sRGB. L\*/C\* computed with the metrics tool. Final values may move ±6 L\* after Studio
review; report if more is needed.

### 5.1 Structure neutrals (≈ 70 % of surface area)

| Key (`SciFiKit.Colors`) | Old | New | Hex | L\* | C\* | Used for |
|---|---|---|---|---|---|---|
| Panel | 196,204,216 | 100,104,110 | #64686E | 44 | 4 | main wall panels |
| PanelInset | 150,160,178 | 76,79,84 | #4C4F54 | 33 | 3 | insets, upper panels, ceiling backing |
| Steel | 88,100,122 | 60,63,68 | #3C3F44 | 27 | 4 | structure, pilasters, legs, over-door |
| Navy (keep key name) | 34,42,66 | 40,42,46 | #282A2E | 17 | 3 | beams, dark trims, catwalk |
| Floor | 58,66,92 | 52,53,55 | #343537 | 22 | 1 | floor tiles |
| FloorAlt | 66,76,104 | 56,57,58 | #38393A | 24 | 1 | alternate tile (near-identical: no checkerboard) |
| Dark | 24,27,34 | 30,31,33 | #1E1F21 | 12 | 1 | seams, skirting, fixture housings |
| Concrete (new) | – | 118,115,108 | #76736C | 49 | 4 | apron, structural concrete |
| OffWhite (new) | – | 160,158,150 | #A09E96 | 65 | 5 | signage panels only, ≤ 3 % |

### 5.2 Secondary (≈ 20 %)

| Key | New | Hex | L\* | C\* | Used for |
|---|---|---|---|---|---|
| Duct | 70,74,70 | #464A46 | 31 | 3 | insulated ducts (was saturated blue) |
| DuctAccent (new) | 56,86,92 | #38565C | 35 | 12 | one duct run per room may use this muted teal |
| Rust (new) | 104,72,52 | #684834 | 34 | 21 | flanges, old pipes, grime tint |
| Grime (new) | 38,34,29 | #26221D | 14 | 4 | contact strips, soot |
| Glass | 110,128,136 | #6E8088 | 52 | 8 | observation glass (was bright blue) |

### 5.3 Accents (≤ 5-8 % of the frame combined)

| Key | Old | New | Hex | L\* | C\* | Rule |
|---|---|---|---|---|---|---|
| Band | 196,58,48 | 150,74,42 | #964A2A | 41 | 44 | kick-plate band: only on **one wall per room** (door wall); others use `Steel` |
| Orange | 255,132,36 | 206,112,44 | #CE702C | 57 | 61 | door trims, warm lamp housings |
| Hazard | 255,196,30 | 190,156,58 | #BE9C3A | 66 | 54 | hazard stripes, keep-clear boxes (reactor only) |
| Glow | 110,190,255 | 70,170,225 | #46AAE1 | 66 | 38 | energy neon (reactor, coils, a few status lights) |
| LampWhite | 220,236,255 | 236,238,240 | #ECEEF0 | 94 | 1 | lamp tubes (neutral, not blue) |

### 5.4 Light colours (Kelvin approximations)

| Name | Kelvin | RGB | Use |
|---|---|---|---|
| WorkCool | ~6500 K | 255,249,253 → use 236,242,255 | overhead high-bay pools |
| Neutral | ~4500 K | 255,219,186 | catwalk/aisle lamps |
| WarmPractical | ~3000 K | 255,180,107 | doors, desks, under catwalk |
| SodiumOld | ~2200 K | 255,147,44 | one broken/old lamp per location, optional |
| Energy | – | 90,190,255 | reactor and coils only |
| ScreenAmber | – | 255,140,50 | control room screens (exists) |

Put these in a new table `SciFiKit.LightColors` (T2) so every builder uses the same names.

---

## 6. Lighting design

### 6.1 Global/outdoor (light touch in this pass)

`Frontier` stays the outdoor preset. Only two changes (T1): `Post.ColorCorrection.Saturation`
0 → **-0.05**, `OutdoorAmbient` (92,100,116) → **(86,92,104)** (less blue). Outdoor art is a later
spec.

### 6.2 Interior zone profiles (T1, `LightingZones.Profiles`)

Retune the existing profiles and add the new fields below. `ExposureOffset` is added to the
preset's -0.05, so `-0.35` means a final exposure of -0.40.

| Field | Corridor | ReactorHall | ControlRoom | Interior (generic) |
|---|---|---|---|---|
| ExposureOffset | -0.30 (was +0.15) | -0.35 (was +0.30) | -0.25 (was +0.25) | -0.30 (was +0.30) |
| Ambient | 14,15,18 | 12,13,16 | 18,15,14 | 14,15,18 |
| EnvironmentDiffuseScale | 0.10 | 0.08 | 0.10 | 0.12 |
| EnvironmentSpecularScale | 0.55 | 0.60 | 0.50 | 0.55 |
| Bloom (Intensity/Size/Threshold) | 0.45 / 20 / 1.7 | 0.60 / 28 / 1.55 | 0.40 / 22 / 1.65 | 0.45 / 22 / 1.65 |
| Contrast | 0.22 | 0.24 | 0.20 | 0.22 |
| Saturation | -0.10 | -0.08 | -0.06 | -0.10 |
| TintColor | 250,250,248 | 248,250,255 | 255,248,240 | 250,250,248 |
| PrioritizeLightingQuality (new) | true | true | true | true |

`BrightInterior` and `Presentation` profiles are used by Glasshouse and the menu hangar: **do not
change them** in this pass.

Bloom: the threshold goes **up** so only true emitters (Neon, lamp tubes, reactor glass) bloom;
intensity goes up so those few bloom nicely. Painted surfaces must never bloom.

Starting values are an educated estimate. Expect ±0.15 exposure / ±4 ambient tuning in Studio;
tune until section 4.2 targets pass, then write the final numbers back here (same PR).

### 6.3 ZoneLighting changes (T1)

- Add `PrioritizeLightingQuality: boolean?` to `Profile`. `ZoneLighting.apply` sets
  `Lighting.PrioritizeLightingQuality = profile value` while `alpha > 0.5` and tier is High, Ultra
  or Cinematic; otherwise `false` (outdoor default from `LightingApplier`). Use `pcall` like
  `LightingApplier.trySet`.
- Negative `Saturation` already works (it's a target value); add a test that a profile with
  negative saturation blends correctly.
- Add an optional `Atmosphere` override `{ Density, Offset, Color, Decay, Glare, Haze }?` blended
  like the other fields, for a subtle hall haze. **Experimental**: ReactorHall gets
  `{ Density = 0.32, Offset = 0.05, Color = (58,60,64), Decay = (40,42,48), Glare = 0, Haze = 0 }`.
  If it makes the doorways or outdoors look wrong in Studio, set it to nil and report.
- Debug readout (fixes D8): `Graphics.client` already shows preset + tier for a few seconds after
  a key press. Add the **active zone name and profile** (or "outdoor") and `shadows on/managed`
  from `ShadowBudget.stats()`; show it permanently while photo mode (T0) is on, and for 3 s after
  each zone change when `RunService:IsStudio()`.

### 6.4 Shadow budget (T1, `GraphicsQuality.Tiers[*].ShadowLights`)

Engine flickers above ~16 shadowed lights (section 3.3). New caps:

| Tier | Old | New |
|---|---|---|
| Cinematic | 40 | 12 |
| Ultra | 24 | 12 |
| High | 14 | 10 |
| Medium | 6 | 5 |
| Low | 0 | 0 |

Update the comments in `GraphicsQuality.luau` and `ShadowBudget.luau`, and the tests.

### 6.5 Coil Station light rig (T2)

Rule: **no lamp grids.** Ceiling cells without a lamp are dark; lamps are where the gameplay is.

New kit API (in `SciFiKit`):

- `SciFiKit.ceiling(parent, base, width, depth, cell, options?)` gains
  `options.fixtures: { Vector2 }?` = list of fixture positions in ceiling-local XZ studs. When
  given, only those get `lightFixture`; when nil, current behaviour stays (other locations don't
  change in this task).
- `SciFiKit.lightFixture(parent, base, options?)`: `options.kind = "Spot" | "Surface"`
  (default "Surface" = current), `angle`, `range`, `brightness`, `color`, `shadows`. Spot = a
  `SpotLight` facing `Bottom`.
- `SciFiKit.wall(..., options)` gains `options.stripLights = false` (no SurfaceLights on strips)
  and `options.stripEvery = n` (only every n-th panel gets a neon strip; default 1 = current).
- New `SciFiKit.LightColors` table (section 5.4).

Light list per room (positions in **hall-local** studs, origin = hall floor centre,
-Z = front door; W 64, D 96, H 24):

**Corridor (36 × 14 × 10, local z -49 … -85):** 4 lights, 1 shadowed.

| Light | Pos (x,y,z) | Type | Color | Range | Bright | Angle | Shadows |
|---|---|---|---|---|---|---|---|
| C1 | 0, 9.6, -56 | Spot ↓ | WorkCool | 16 | 1.8 | 100 | no |
| C2 | 0, 9.6, -67 | Spot ↓ | WorkCool | 16 | 2.0 | 100 | **yes** |
| C3 | 0, 9.6, -78 | Spot ↓ | WorkCool | 16 | 1.8 | 100 | no |
| Outer door | exists (warmLight 16 / 1.4) | Point | WarmPractical | 16 | 1.4 | – | no |

Corridor walls: `stripLights = false`, `stripEvery = 2`, neon strip colour `Dark`-housed
`Glow` at reduced size is fine. The corridor's own built-in mid light (`SciFiKit.corridor`, l.~1068)
is replaced by C1-C3 (remove its loop for Coil Station via an option `lights = false`).

**Hall (64 × 96 × 24):** 13 lights, ≤ 7 shadowed.

| Light | Pos | Type | Color | Range | Bright | Angle | Shadows | Why |
|---|---|---|---|---|---|---|---|---|
| Reactor core | exists (40 / 2.6) | Point | Energy | 40 → **36** | 2.6 → **2.4** | – | **yes** | hero light |
| Reactor crown | exists (22 / 1.6) | Spot ↑ | Energy | 22 | 1.6 | – | no | ceiling glow |
| Coil A (-14,_,14) | exists (32 / 2.2) | Point | Energy | 32 → **24** | 2.2 → **1.6** | – | **yes** | |
| Coil B (10,_,22) | exists | Point | Energy | **24** | **1.6** | – | no | |
| H1 front aisle | -4, 23, -36 | Spot ↓ | WorkCool | 34 | 2.2 | 70 | **yes** | entry pool |
| H2 crate cluster L | -18, 23, -28 | Spot ↓ | Neutral | 30 | 1.8 | 60 | **yes** | cover fight |
| H3 mid lane | -4, 23, 6 | Spot ↓ | WorkCool | 34 | 2.0 | 70 | no | |
| H4 crates R | 14, 23, 2 | Spot ↓ | Neutral | 30 | 1.8 | 60 | **yes** | |
| H5 back door | -8, 23, 40 | Spot ↓ | WorkCool | 30 | 2.0 | 70 | no | |
| H6 control door | -26, 23, 0 | Spot ↓ | Neutral | 26 | 1.6 | 60 | no | |
| Under catwalk ×3 | 27, 9, z = -30 / -6 / 18 | Point | WarmPractical | 10 | 0.8 | – | no | practicals |
| Front/back door warm | exist (18 / 1.6) | Point | WarmPractical | 18 | 1.6 | – | no | |

Visible fixtures: H1-H6 get the `LightFixture` model (prop or part version) at those positions;
**no other ceiling cells get fixtures**. Wall strips in the hall: `stripLights = false`,
`stripEvery = 3`. Catwalk edge glow: keep but colour `Hazard` at 50 % size (it is a gameplay
edge marker) or remove; builder picks, report which.

**Control room (20 × 30 × 13):** 4 lights, 1 shadowed: status screen SurfaceLight (exists), one
desk practical Spot ↓ WarmPractical range 14 brightness 1.4 angle 80 over the middle console
(replaces the current `warmLight` there, **shadows on**), one WorkCool Spot ↓ range 18 brightness
1.2 near the back door, console screens (exist, no shadows).

Light count totals: **21 lights, 9 shadow-capable** in the whole station (today: ~50+ lights).
With the High cap of 10, all hero shadows stay on.

Contrast ratio check (photo-mode `hall_entry`): floor in the H1 pool should measure L\* ≈ 60-70,
floor between H1 and H3 L\* ≈ 20-30 (≈ 2-3 stops). Measure with an image editor or by cropping
and running the tool with `--region=full` on the crop.

---

## 7. Per-asset changes

| Asset | File | Change | Task |
|---|---|---|---|
| Kit colours | `src/server/Interior/SciFiKit.luau` `Colors` | section 5 table; add new keys | T3 |
| Wall panel band | `SciFiKit.wallPanel` | default band colour → `Steel`; `opts.bandColor` = `C.Band` only on the door wall of each room (CoilStation passes it) | T3 |
| Floor | `SciFiKit.floor` | keep two tones (now near-identical); add `options.tone = "plain"` to disable alternation | T3 |
| Floor lines | `CoilStation.hall` | keep keep-clear box only around the reactor; the two coils lose theirs; walk lane colour → `OffWhite` at 60 % width | T3 |
| Ducts | `SciFiKit.duct` | colour → `Duct`; the long hall duct may use `DuctAccent` | T3 |
| Pipes | CoilStation pipes | middle pipe `Band` → `Rust` | T3 |
| Glass | `windowPanel` | `Glass` new value, Transparency unchanged | T3 |
| Apron | `CoilStation.build` | colour → `Concrete` | T3 |
| Neon strips | `SciFiKit.wallPanel` | strip size 0.25 → 0.18 tall; colour stays `Glow` | T2 |
| Light fixtures | `SciFiKit.lightFixture` | tubes `LampWhite` (now neutral); Spot option | T2 |
| Hangar / Tidewall / Glasshouse / Observatory | use SciFiKit | inherit new colours. **Take before/after screenshots of each** (one shot each) and attach; if one breaks badly, pass its old colours explicitly in that location module and report | T3 |
| MaterialVariants | `tools/textures/generate_materials.py`, `assets/textures/materials.json` | see 7.1 | T6 |
| Grime cards | new `tools/blender/build_grime_kit.py`, new `src/server/Interior/Grime.luau` | section 8 | T5 |
| Kestrel/Wisp/Breaker | `tools/blender/weapon_kit.py`, `build_*.py` | section 9 | T7 |
| Coil Station props | `tools/blender/build_props.py`, `prop_baker.py` | bake in new palette + edge wear + grime; Reactor glow stays separate Neon | T8 |
| Dummies | `FiringRange.luau`, `TestRange.luau`, `Match/Dummies.luau` | section 10 | T4 |

### 7.1 Material library v2 (T6)

Today's tileables are clean and fairly glossy. Changes in `generate_materials.py`:

- Paint roughness range 0.55-0.75 (was lower; read current values and report them in the PR).
- Add a **macro variation** layer: low-frequency grime blotches (scale ≈ 2-3 tiles) at 8-12 %
  darkening, and roughness +0.08 in the dirty areas, so large walls don't look uniform.
- New entries in `MaterialLibrary.Materials` and `materials.json`:
  `PaintedPanelWorn` (Metal, tint nil, chipped paint showing `RawSteel` in 3-5 % of area),
  `ConcreteStained` (Concrete, white tint, water stains), `SteelGrimy` (Metal, white tint).
- `libraryMaterial()` in SciFiKit: Steel-coloured Metal parts → `SteelGrimy`; Concrete →
  `ConcreteStained`. Panels stay `PaintedPanel` (tinted by colour).
- Swatches: extend `build_material_swatches.py` so step B creates the 3 new variants; keep
  texture size 1024² (2048² only for Concrete). New uploads: 3 materials × 4 maps = 12 images.
- Update step B in `docs/ASSET_IMPORT.md`.

---

## 8. Grime and decal kit (T5)

### 8.1 Why cards, not Decals

Roblox Decals need one uploaded image each and stacking them on big parts is slow (section 3.3).
Instead: **one 2048² RGBA atlas** baked in Blender, mapped onto ~14 flat card meshes in **one FBX**
(`assets/models/GrimeKit.fbx`). The person imports it once with Import 3D (1-2 image uploads), then
pastes `tools/studio/SetupGrimeKit.lua` in the command bar, which sets every card's
`SurfaceAppearance.AlphaMode = Transparency` and moves the model to
`ReplicatedStorage.DriftlineAssets.Grime`. Game code clones cards from there. No kit imported →
`Grime.luau` does nothing (game still looks like after T3).

### 8.2 Card list (all original art, procedurally made in Blender)

| Card | Size (studs) | Content | Placement rule |
|---|---|---|---|
| ContactStrip | 8 × 1.6 | dark gradient, ragged top edge | every wall panel base, 0.03 off the wall |
| CornerAO | 1.6 × 12 | vertical dark gradient | every inside corner, both sides |
| CeilingSoot | 6 × 3 | soft dark oval | wall above each warm light and each vent |
| LeakStreak | 1.2 × 6 | drip streaks with rust tint | under pipe flanges/elbows on walls, under vents |
| RustBloom | 2 × 2 | rust ring/splotch | pipe flanges, bolts on crates (decor) |
| FloorTraffic | 8 × 4 | lighter scuffed path, rubber marks | along walk lanes, in front of doors |
| OilStain | 3 × 3 | dark glossy-looking puddle stain | next to consoles, crates, reactor base |
| Scuffs | 4 × 2 | scratches/scrapes | low on walls near doors and crate stacks |
| EdgeChips | 8 × 0.4 | chipped paint strip | top and side edges of door frames, crate edges |
| HazardWorn | 6 × 1 | worn hazard stripe (muted Hazard colour) | door thresholds (2 per door max) |
| Stencil_C02 | 3 × 1.5 | "C-02" sector stencil (Corvane Power) | 1 per wall near each door |
| Stencil_Arrow | 2 × 2 | flow arrow | on pipes and floors near the reactor |
| Stencil_KeepClear | 6 × 1 | "KEEP CLEAR · HIGH VOLTAGE" | reactor keep-clear box sides |
| Stencil_Logo | 3 × 3 | original Corvane Power mark (design in Blender: simple geometric bolt in a hexagon) | 2 per hall |

Stencil text uses our own lore (`docs/WORLD.md`: Corvane Power owns Coil Station). Use a plain
stencil-style font built from Blender text objects (FreeSans/DejaVu bundled with Blender), rasterised
into the atlas.

Atlas layout: 2048², 4×4 grid of 512² cells (some cards span two cells). Alpha = coverage. Colour
mostly dark neutral; RustBloom/LeakStreak tinted `Rust`; HazardWorn uses `Hazard`; stencils
`OffWhite` at ~85 % alpha with breakup noise. Optional second map: none (no normal map; keeps it
to one upload). Each card mesh: 2 triangles, UVs into its cell.

### 8.3 Placement module `src/server/Interior/Grime.luau`

```
Grime.available(): boolean                         -- kit imported?
Grime.place(parent, cardName, cframe, size?, alpha?) -> MeshPart?   -- one card
Grime.dress(folder: Instance, options: { seed: number, density: number? })  -- rule-based pass
```

- `dress` walks the built station once after `CoilStation.build` (tags/names it already uses:
  `WallPanel`, `Floor`, `Vent`, `LightFixture`, `Crate`, `Console`, `Pipe`, `WarmLight`), applying
  the rules in 8.2 with `Random.new(seed)` (deterministic per location) for rotation (±8°),
  scale (0.8-1.2) and skipping (keep 60-80 % so it doesn't look stamped).
- Cards: `Anchored`, `CanCollide/CanQuery/CanTouch = false`, `CastShadow = false`,
  offset 0.02-0.04 studs from the surface (avoid z-fighting), parented in a `Grime` folder inside
  the location folder (so it streams with detail).
- Tags: contact strips, corner AO and stencils are **not** decor (they carry the look on every
  tier). Scuffs, RustBloom, EdgeChips, OilStain get `DriftlineDecor` (hidden on Low).
- Budget: hall ≤ 180 cards, corridor ≤ 40, control room ≤ 40 (assert in a test with a mock kit).
- Hook: `CoilStation.build` calls `Grime.dress(folder, { seed = 1 })` at the end.

---

## 9. Weapon look v3 (T7)

> **Superseded (2026-12-13)** by [weapon-models.md](weapon-models.md) sections 7-8. Kept for history.

In `tools/blender/weapon_kit.py` `define_standard_looks`:

| Look | Old | New |
|---|---|---|
| Body roughness | 0.42 | **0.58** |
| Accent roughness | 0.38 | **0.55** |
| Dark metallic / roughness | 0.75 / 0.36 | 0.75 / **0.46** |
| Polymer roughness | 0.62 | **0.70** |
| Body wear | 0.45 | 0.55 (more edge wear on corners; keep bevel) |
| New look `Signal` | – | small markings (selector, charge indicator, mag witness): colour passed per weapon, roughness 0.5 |

Per weapon (linear RGB):

| Weapon | Body | Accent (≤ 15 % of surface) | Signal (≤ 3 %) |
|---|---|---|---|
| Kestrel AR (Vanta Arms) | gunmetal (0.030, 0.032, 0.036) | deep Vanta blue (0.012, 0.030, 0.075) | signal yellow (0.62, 0.42, 0.04) |
| Wisp SMG (Halcyon) | warm grey polymer (0.05, 0.048, 0.044) | muted teal (0.02, 0.06, 0.06) | orange (0.70, 0.24, 0.04) |
| Breaker SG (Brask) | dark olive steel (0.035, 0.038, 0.030) | rust-red (0.12, 0.03, 0.02) | off-white (0.5, 0.5, 0.48) |

Kestrel mesh-group mapping: the big side plates that are `Accent` today (the yellow ones in the
screenshot) become `Body`; `Accent` only on the upper receiver strip and mag well; `Signal` on the
fire selector, charge handle tip and ammo-counter frame. Report the final area % per look from
Blender (sum of face areas per material) in the PR.

Arms: `HeroVisuals` Kestrel `Glove` tint → mid grey (0.22, 0.22, 0.23), `Sleeve` → (0.10, 0.11,
0.13); gloves were "too white/noisy" (person feedback, 2026-12-13). Lower `Glove` pattern_strength
0.25 → 0.15.

Re-render the 9 review shots per weapon; run the metrics tool with `--region=full` on the in-game
hip pose render: target chroma_mean ≤ 12. Person re-imports steps G/H (and E for arms).
Note for later: emissive masks could replace the Neon ammo counter; not in this task.

---

## 10. Training dummies (T4)

Goal: dummies read as "Driftline training frames", not Roblox avatars. Gameplay (hitboxes,
health, shields, bars, TTK readout) **must not change**.

1. Shared helper `src/shared/Characters/TrainingFrame.luau`:
   `TrainingFrame.dress(model: Model)`.
   - If `DriftlineAssets.Characters.Kestrel` exists: call `HeroArmor.apply(model, "Kestrel")`
     then recolour every armor part: `SurfaceAppearance.Color` (or `Color` for plain parts) to
     frame grey (0.35, 0.36, 0.38) for Armor, (0.10, 0.10, 0.11) for Sleeve/suit, and
     **orange (0.80, 0.35, 0.08) on the Head visor and chest plate** as target markings.
     If `HeroArmor.apply` needs a player attribute or does something player-specific, report
     instead of patching HeroArmor.
   - Fallback (no import): body colours matte grey (92,94,98) / dark (44,46,50), Material
     `SmoothPlastic` → `Metal` via `MaterialLibrary` ("PaintedPanel"), **remove the face decal**,
     add a thin orange stripe part welded to UpperTorso front (0.2 × 1.2 × 0.05, `Orange`,
     non-colliding, massless) and a small orange square on the head front.
2. Use it in `FiringRange.makeDummy`, `TestRange` (its CreateHumanoidModelFromDescription call)
   and `Match/Dummies.makeDummy` right after the model is created and before parenting.
3. Test: dressing does not change part sizes, CFrames, CanCollide, CanQuery of body parts
   (spec in `tests/specs/Characters.spec.luau`).

---

## 11. Performance budget per tier

Measured in the Coil Station hall, photo-mode `hall_entry`, Studio Play (client), person's PC.

| Tier | Shadowed lights (cap) | Total interior lights | Grime cards | Bloom | Target FPS (PC) |
|---|---|---|---|---|---|
| Cinematic | 12 | 21 | all | 1.25× | ≥ 50 (screenshots) |
| Ultra | 12 | 21 | all | 1× | ≥ 60 |
| High | 10 | 21 | all | 1× | ≥ 60 |
| Medium | 5 | 21 | non-decor only | 0.8× | ≥ 60 on mid PC, ≥ 30 phone |
| Low | 0 | 21 | non-decor only | off | ≥ 30 phone |

Other limits: parts in the Coil Station folder may grow by at most +15 % vs today (count before and
after in the PR; T5 adds MeshParts); no light Range above 40 in interiors; no SurfaceLight on
neon strips; every new card/detail part `CastShadow = false`. Report Studio's
`Ctrl+Shift+F2` render stats (draw calls) before/after for T2 and T5 in the PR body.

---

## 12. Build prompts (paste one per builder thread, Sonnet)

Common preamble for every prompt (paste above the task):

> You are a builder for Driftline (repo gamebrentnl-sys/Driftline, Roblox, Rojo, Luau). Read
> `docs/specs/visual-art-pass.md` fully first; your task is one section of it. Follow the spec
> exactly; if something in the code doesn't match the spec or a value clearly fails in practice,
> **report the deviation in your PR and to the coordinator instead of guessing**. Keep all content
> original (no names, art or sounds from other games). Keep gameplay unchanged (hitboxes, damage,
> movement). Run StyLua and Selene; add/adjust Lune specs in `tests/specs` where the spec asks.
> Open a PR to main, assign gamebrentnl-sys, and merge once CI is green (project rule). Reply to
> the person in Dutch, short. The person tests in Studio on Windows; any Studio step must be added
> to `docs/ASSET_IMPORT.md` as short numbered steps.

**T0 – Photo-mode cameras + baseline**
> Implement spec section 4 tooling in game: a Studio-only photo mode (client). Key `\` (backslash)
> cycles 5 fixed cameras in the Coil Station, then back to normal. Hall origin is
> `CFrame.new(-1500, 40, 200)` (`InteriorPoi.server.luau`); camera eye → target in hall-local
> studs: corridor (0,5.5,-80)→(0,5,-50); hall_entry (0,6,-44)→(0,8,0); reactor (-12,5.5,-30)→(0,8,-16);
> catwalk (28.5,15.5,-40)→(-10,6,20); control_room (-43,6,12)→(-43,5,-15). FOV 70. Camera type
> Scriptable while active; set LocalPlayer attribute `DL_PhotoMode = true` and make the HUD root
> hide while it is true (find the HUD root ScreenGui(s); if hiding is not clean, report). Hide the
> viewmodel too. Show the shot name in the corner for 1 s (so screenshots stay clean afterwards).
> Put camera data in `src/shared/Graphics/PhotoCams.luau` so later locations can add theirs. Then
> write `docs/art/BASELINE.md` with the baseline table from spec 4.1 and instructions: how to take
> the 5 shots (Studio Play, window 1920×1080, High tier, Windows snipping tool Win+Shift+S or
> Roblox's own screenshot button) and run `python tools/art/screenshot_metrics.py shots/*.png --region=full`.

**T1 – Interior lighting foundation**
> Implement spec sections 6.1-6.4: Frontier saturation/OutdoorAmbient tweak; retune
> `LightingZones.Profiles` Corridor/ReactorHall/ControlRoom/Interior to the table (leave
> BrightInterior and Presentation alone); add `PrioritizeLightingQuality` and optional
> `Atmosphere` to `Profile` and blend them in `ZoneLighting` (pcall writes; restore outdoor
> Atmosphere from the preset when leaving); new `ShadowLights` caps in `GraphicsQuality`; zone
> + shadow readout in `Graphics.client`. Update `docs/GRAPHICS.md` (zones and shadow caps section)
> and `tests/specs/Graphics.spec.luau` (caps ≤ 12, profile fields present, blending at alpha 0/1).
> The look will still be too bright until T2/T3; that's expected. In the PR, list what the person
> should check in Studio: readout shows `ReactorHall` inside the hall.

**T2 – Coil Station light rig**
> Implement spec section 6.5 and the T2 rows of section 7: `SciFiKit.LightColors`, the new
> options on `ceiling`, `lightFixture`, `wall`, `corridor`; then rebuild the Coil Station lights
> exactly per the three light tables (positions are hall-local; the corridor helper's built-in
> lights are replaced). Other locations must render exactly as before (defaults unchanged); prove
> it with `tools/luau-smoke` or a Lune harness dump of light counts per location before/after.
> Report total lights and shadow-capable lights in the PR. Add a Cycles review render via
> `tools/blender/render_interior.py` of hall_entry if the harness supports the new SpotLights;
> otherwise say so.

**T3 – Palette pass**
> Implement spec section 5 and the T3 rows of section 7 in `SciFiKit.Colors`, `wallPanel`
> (band only where passed), `floor`, `duct`, `CoilStation` (floor lines, pipes, apron, band on
> door walls). Other locations inherit the new colours: render or screenshot each (Tidewall,
> Glasshouse, Observatory, menu Hangar) via the existing harness/renders, attach before/after, and
> if one breaks badly pin its old colours locally and report. Update `docs/tracking/ART_DIRECTION.md`
> "Color" section to the new rules (structure ≥ 85 % near-neutral, accents ≤ 5-8 %, colour lives
> in light).

**T4 – Training dummies**
> Implement spec section 10 (`TrainingFrame.luau`, used by FiringRange, TestRange and
> Match/Dummies) with the import-present path and the fallback path; add the Characters spec test.
> Gameplay must not change.

**T5 – Grime card kit**
> Implement spec section 8: `tools/blender/build_grime_kit.py` (procedural atlas 2048², 14 cards,
> one FBX with embedded texture, preview render of all cards on a grey wall in
> `assets/renders/grime/`), `tools/studio/SetupGrimeKit.lua` (AlphaMode Transparency + move to
> `ReplicatedStorage.DriftlineAssets.Grime`), `src/server/Interior/Grime.luau` with `available`,
> `place`, `dress`, the per-room budgets, and the call at the end of `CoilStation.build`. Add an
> ASSET_IMPORT step "I: grime kit". Use the bpy setup from project notes (uv venv, bpy 5.0.1,
> Cycles CPU; bake via EMIT for colour). No uploads from the container; the person imports.

**T6 – Material library v2**
> Implement spec section 7.1 in `tools/textures/generate_materials.py`,
> `build_material_swatches.py`, `assets/textures/materials.json`, `MaterialLibrary.luau` and
> `SciFiKit.libraryMaterial`. Report old vs new roughness ranges. Regenerate swatch previews.
> Update ASSET_IMPORT step B (re-run).

**T7 – Weapon look v3**
> Implement spec section 9 in `tools/blender/weapon_kit.py` and `build_kestrel.py`,
> `build_wisp.py`, `build_breaker.py`, plus HeroVisuals glove/sleeve tints. Re-export the three
> FBX files and re-render the review shots; run the metrics tool on the hip-pose renders and put
> the numbers in the PR. Report area % per look. Update ASSET_IMPORT G/H (re-import) and E if the
> arms change.

**T8 – Props re-bake**
> Re-bake the 6 Coil Station props (Reactor, Crate, Console, DoorFrame, LightFixture, Vent) in
> `tools/blender/build_props.py` with the section 5 palette (body = Steel/Panel/Navy values, accents
> per section 5.3 limits), stronger edge wear on exposed edges, grime in cavities, roughness
> 0.55-0.75 for paint. Keep mesh names, markers and the Atlas UV rules from project notes
> (strip extra UV layers; bake base colour via EMIT). Reactor glass/energy stays a separate Neon
> part. Re-render previews; update ASSET_IMPORT step F (re-import 6 props).

---

## 13. Out of scope (and where it goes)

- Outdoor map art, terrain, sky (later spec "outdoor look").
- Characters beyond glove/sleeve tint (separate character art spec).
- Main menu floats over open sky in the Studio test (screenshot `3_kestrel_character_menu.jpg`):
  the hangar set is not visible. **Coordinator: route to the frontend thread as a bug.**
- LUT colour grading (wait for Roblox to ship it; then add `Lut` to presets).
- Emissive masks for weapons/props (note in T7/T8, do later).
- Audio, HUD.

## 14. Test plan

1. CI: StyLua, Selene, Rojo build, Lune specs (`Graphics`, `Characters`, new grime budget test).
2. Offline: `tools/luau-smoke` / Lune harness dumps of light counts per location (T2), part counts
   (T3/T5).
3. Studio (person, ~5 min per task, after T1, T2, T3, T5): press Play, go to Coil Station pad,
   press `\` five times taking a screenshot each, send them in the thread. Builder or spec thread
   runs the metrics tool and compares to section 4.2. A task is done when every hard-fail limit
   passes and the visual checklist items for that task pass.
4. Performance: section 11 table on the person's PC (FPS from Shift+F5).

## 15. Acceptance criteria (whole pass)

- All five photo-mode shots meet the section 4.2 targets on High.
- Visual checklist 4.3 items 1-8 all "yes" by the person.
- No gameplay change: Combat/Gunplay/Movement specs unchanged and green.
- Performance table section 11 met; no visible shadow flicker walking the hall.
- Every Studio step the person needs is in `docs/ASSET_IMPORT.md` (B re-run, E/F/G/H re-import, I new).

## Sources

[sub]: https://www.adobe.com/products/substance3d/magazine/apex-legends-texturing-battle-royale-phenomenon-2019.html
[vdc]: https://developer.valvesoftware.com/wiki/Apex_Legends
[rbx-light]: https://create.roblox.com/docs/en-us/environment/lighting
[range]: https://devforum.roblox.com/t/extended-light-ranges-doubling-the-limit-to-120/3954367
[flicker]: https://devforum.roblox.com/t/please-fix-roblox-lighting-flicker-prioritizelightingquality-is-enabled/4239728
[falloff]: https://devforum.roblox.com/t/light-fall-off-curves/4650235
[rn748]: https://devforum.roblox.com/t/release-notes-for-748/4994771
[cge]: https://create.roblox.com/docs/reference/engine/classes/ColorGradingEffect
[4k]: https://devforum.roblox.com/t/4k-texture-rendering/4316229
[sa]: https://create.roblox.com/docs/en-us/art/modeling/surface-appearance
[mvalpha]: https://devforum.roblox.com/t/studio-beta-introducing-alpha-mode-to-materialvariant/4406303
[emissive]: https://devforum.roblox.com/t/studio-beta-emissive-masks/4034414
[decalperf]: https://devforum.roblox.com/t/decal-uvoffset-uvscale-causes-significant-performance-impact/4802916
[duvall]: https://create.roblox.com/docs/en-us/resources/the-mystery-of-duvall-drive/materialize-the-world

- Respawn texturing interview (Adobe Substance, 2019): [link][sub]
- Valve Developer Community, Apex Legends engine notes: [link][vdc]
- Roblox docs, Global lighting: [link][rbx-light]
- DevForum, Extended light ranges to 120 (2025-09-23): [link][range]
- DevForum, lighting flicker / ~16 shadowed lights (2026-01): [link][flicker]
- DevForum, light fall-off request (2026-05): [link][falloff]; Release notes 748 (2026-11-17): [link][rn748]
- Roblox API, ColorGradingEffect: [link][cge]
- DevForum, 4k texture rendering (2026-01-30): [link][4k]
- Roblox docs, PBR textures / SurfaceAppearance: [link][sa]
- DevForum, MaterialVariant AlphaMode beta (2026-02-18): [link][mvalpha]
- DevForum, emissive masks (live 2026-02-12): [link][emissive]
- DevForum, decal UVOffset performance (2026-09): [link][decalperf]
- Roblox docs, Mystery of Duvall Drive, Materialize the world: [link][duvall]
