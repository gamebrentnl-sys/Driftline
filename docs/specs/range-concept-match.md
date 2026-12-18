# 13 · Proving Yard concept match ("make it look like image 6")

Status: spec, 2026-12-18. Owner of the look: the person. Builder model: Sonnet
(claude-sonnet-5-5), runs on the person's PC through a Remote Control session
(Blender MCP + Roblox Studio MCP). Spec author: Opus thread "Match Practice
Range to concept art".

## 0. TL;DR for builders

The person still finds the graphics "not where I want it" (2026-12-18). They
chose the Practice Range (Proving Yard) as the first screen to bring to the
level of their own concept art, image 6:
`C:/Users/Zeldr/Driftline/ArtDirection/Driftline Coastal Practice Range-6.png`
(local only, never commit it, never upload it anywhere).

You rebuild **one camera view**: the `ConceptCam` shot from inside the armory
shed looking downrange. You build it in layers, sky first, far to near, and
after every layer you take a Studio screenshot from `ConceptCam`, put it next
to image 6, measure it, fix the largest mismatch and repeat. You do not touch
gameplay: lanes, dummies, plates, console, armory pickups, collision boxes and
every coordinate in `RangeLayout` stay where they are. The new art is
cosmetic and wraps the existing collision.

Order: **RC-0** baseline cam and capture → **RC-1** sky, sun, atmosphere,
grade → **RC-2** sea and coastline terrain → **RC-3** cliff meshes, waterfall,
comms tower → **RC-4** hangar shed (foreground frame) → **RC-5** mid-ground
(tower 01, B-wall, barriers, target boards) → **RC-6** props and floor
dressing → **RC-7** walk-around pass, performance, docs.

Each layer is one PR, merged into main when CI is green (standing project
rule), then the next layer starts.

## 1. Goal and feel

Image 6 reads as: a bright, slightly hazy afternoon on a rugged coast. A dark,
heavy steel-and-concrete hangar frames the left and top of the shot. Through
its open side you see a wet concrete yard with yellow hazard markings, numbered
concrete barriers (A1, A2), a two-storey control building ("01"), a terraced
concrete wall with bays B1-B3 carrying red-silhouette target boards, then a
bay with sea stacks, and huge layered cliffs on the right with a waterfall and
a comms/radar installation on top. Clouds are big, soft cumulus over blue sky.

What makes it look "AAA" (the list the builder fixes against):

1. **Value structure.** Dark frame (hangar) against a bright, hazy far field.
   Image 6 full-frame metrics (tools/art/screenshot_metrics.py, region full):
   L* p5 5.3, p50 36.3, p95 81.8; dark share 27 %; bright share 6 %;
   mid-flat share 29 %; chroma mean 8.7; loud share 0.9 %.
   The old Yard measured p50 ~70 with 4-7 % dark: far too flat and bright.
2. **Aerial perspective.** Every layer further away is lighter, bluer and
   lower in contrast. Roblox `Atmosphere` does this if Density/Haze are tuned.
3. **Scale and silhouette.** Cliffs are 150-260 studs tall and fill the right
   third. The horizon sits at about 38-40 % from the top of the frame.
4. **Surface detail.** No flat untextured faces anywhere in the shot: concrete
   has stains and seams, steel has edge wear, the floor has plates, grates,
   puddles and painted lines.
5. **Restrained colour.** Mostly greys, navy-charcoal and concrete. Yellow
   (Driftline brand ~#E8A317) is the only loud accent, plus small red on the
   target silhouettes and the cyan console screen.
6. **Lots of small practical lights** in the hangar (linear ceiling strips,
   spot cans), warm-white, with no visible bloom halos.

Original only: Driftline logo and brand from `src/shared/Brand`, our own
signage text. No Apex names, logos or assets.

## 2. Research (sources, confidence)

- **Custom terrain materials** left early access 2026-10-22: up to 62
  editable terrain materials, enable `Workspace.ExpandedTerrain` (Studio
  property, then save and reopen). Custom physical properties are not
  respected yet; terrain thinner than 16 voxels can vanish while streaming.
  High confidence: [DevForum full launch](https://devforum.roblox.com/t/full-launch-publish-games-with-custom-terrain-materials-and-performance-improvements/4950620).
- **SDF terrain, virtual texturing, projected terrain decals** exist only in
  Early Access (Dec 2026), "for experimentation, not important projects",
  expected live next year. Do **not** use them. High confidence:
  [DevForum thread](https://devforum.roblox.com/t/create-expansive-immersive-worlds-signed-distance-fields-virtual-texturing-and-projected-decals/5012799?page=4).
- **What high-fidelity Roblox studios actually do** (Fluorlite, Twin Atlas,
  FRONTLINES): Blender-made meshes, composed and dressed in Studio; 4K
  textures; emissive maps; PBR SurfaceAppearance; custom terrain material
  variants; simplified hull collisions; instance streaming. High confidence:
  [Roblox newsroom, July 2026](https://about.roblox.com/newsroom/2026/07/roblox-studio-fidelity-creator-interviews-twin-atlas-fluorlite-maximillian-ecos).
- **Engine facts already established in this project** (memory, still valid):
  4K textures render since Jan 2026; MeshPart cap 20k triangles; light Range
  max 120; about 16 shadowed lights before flicker, keep ≤12 shadow casters in
  view; `Lighting.Technology` is deprecated, use `LightingStyle` +
  `PrioritizeLightingQuality`; `ColorGradingEffect` must sit under Lighting;
  SurfaceAppearance texture ids are PluginSecurity (set them from Studio /
  Studio MCP, not from game scripts); emissive masks are live since 2026-02;
  `LightingApplier` deletes non-`Driftline*` Sky/Atmosphere/effects in
  Lighting, so every new effect is named `Driftline*`.
- **Why earlier passes failed** (project history, 2026-12-13/15): almost
  every surface was made by Python/numpy scripts (procedural geometry and
  procedural textures), the Yard became a desert quarry
  (`src/server/Range/Quarry.luau`, sandstone terrain), and nothing was ever
  compared at a matched camera against a target. This spec fixes all three:
  scanned CC0 materials, a coastal setting that matches image 6, and a fixed
  comparison camera.

## 3. Scope and out of scope

In scope:
- `ConceptCam` and the capture/compare loop.
- Lighting profile for the Yard and the Shed, sky, clouds, atmosphere, grade.
- Coastline: sea (terrain water), shore rocks, sea stacks, distant headlands.
- Cliff meshes on the east side and behind the backstop, grass caps, waterfall
  with mist, comms tower with dishes on the cliff top.
- Hangar shed exterior and interior visuals (trusses, cable runs, light strips,
  banners, the big "DRIFTLINE / PRACTICE RANGE" wall panel, console screen).
- Mid-ground dressing: control building "01" around the existing player
  tower, B-wall facing on the existing berms, A-numbered barriers, target
  boards on the existing dummy pads, banner poles.
- Floor: steel plates, grates, painted hazard lines, puddle/wet patches.
- Replace the desert quarry look (`Quarry.luau` geology) with the coast.

Out of scope:
- Any gameplay, damage, dummy behaviour, console, armory or HUD change.
- Moving any `RangeLayout` coordinate or collision.
- The lobby (images 1/4), Kestrel, weapons, hands (later screens).
- Early-access engine features (SDF terrain, virtual texturing).
- Paid assets, AI 3D generators that need credits, Sketchfab.

## 4. Assets: where everything comes from

| Need | Source | Notes |
| --- | --- | --- |
| Concrete, painted metal, steel plate, grate, rust, rock, grass, sand textures | Poly Haven (CC0) through Blender MCP `search_assets` / `import_asset` on the PC | Record each asset name + URL in `docs/benchmark/range/PROVENANCE.md` |
| Rock / cliff shapes | Poly Haven rock and cliff scan models if `search_assets` finds them; otherwise Blender sculpt with displacement from a Poly Haven rock texture, then decimate | ≤20k tris per MeshPart; split a cliff into 4-8 chunks |
| Hangar, building 01, B-wall facing, barriers, hard cases, railings, banner poles, comms tower | Modelled in Blender on the PC (Blender MCP), textured with the Poly Haven materials via a shared trim sheet | Real bevels; no primitive Part assemblies for anything inside 60 studs of `ConceptCam` |
| Logo, signage, banner art | `src/shared/Brand` + text baked in Blender | Original only |
| Sky | Built-in `Clouds` + `Atmosphere`; a custom `Sky` only if Clouds cannot reach image 6 | Skybox = 6 uploads, ask first |

**Uploads.** Mesh import through Studio is local. Each texture used by a
SurfaceAppearance or a terrain MaterialVariant is an upload against the
monthly upload limit. Plan: one 2K hangar trim sheet (4 maps), one 2K props
atlas (4 maps), cliff rock 4K (3 maps), grass 2K (3 maps), wet concrete 2K
(3 maps), banner/sign atlas (2 maps) = **19 uploads**. The person must approve
this number in the thread before the first upload (the spec thread asks).
Never exceed the approved number; ask again if a layer needs more.

## 5. Where it plugs in (files and interfaces)

- `src/shared/Graphics/PhotoCams.luau`: add a camera `ConceptCam` under the
  `ProvingYard` origin. Starting values (tune in RC-0 until the framing
  matches image 6): position `(-44, 9, -206)`, look-at `(30, 16, -560)`,
  `FieldOfView` 60 (vertical; about 91° horizontal at 16:9).
  Composition targets: horizon line at 38-40 % from the top, hangar roof edge
  covering the top 12-15 %, hangar wall/pillar covering the left 20-25 %.
- `src/shared/Graphics/LightingZones.luau`: retune the `Yard` and `Shed`
  profiles (section 7). Do not touch other profiles.
- `src/server/Range/Quarry.luau`: remove the sandstone desert geology and
  replace it with `src/server/Range/Coast.luau` (new): terrain water, shore,
  sea stacks, headland fills and grass caps. Keep the dry-cut movement course
  gameplay pieces if any are collidable gameplay; only the look changes.
- `src/server/Range/RangeBuilder.luau`, `RangeKit.luau`: only swap visuals.
  Every new visual part is `CanCollide=false, CanQuery=false, CanTouch=false`
  (AGENTS.md); existing collision stays.
- New Studio-owned assets: `ReplicatedStorage.DriftlineAssets.Range.*`
  (Hangar, Building01, BWall, Barrier, HardCase, Railing, BannerPole,
  CliffA..H, SeaStackA..C, CommsTower, TargetBoard). The server places
  clones at fixed CFrames read from a new `src/shared/Range/RangeArt.luau`
  (pure data: asset name → CFrame list). If an asset is missing, the builder
  falls back to the current visuals, so CI and the Lune suite keep passing.
- `docs/ASSET_IMPORT.md`: add step K6 "Proving Yard concept art" listing the
  FBX files and which texture ids go where.
- `docs/benchmark/range/`: comparison sheets per round
  (`rcN_round_M.jpg` = image 6 thumbnail left is NOT committed; commit only
  our Studio shot plus the metrics JSON) and `PROVENANCE.md`.

## 6. Security and authority

Purely cosmetic. No new remotes, no client authority. Cosmetic meshes are
non-colliding and non-queryable so hit detection, ping raycasts and movement
are unchanged. The Lune suite and `run_security_tests` must stay green.

## 7. Config values (starting points, tune with the loop)

Lighting while in the Yard (`LightingZones.Yard` + global presets used by the
range, all effects named `Driftline*`):

| Setting | Start | Why |
| --- | --- | --- |
| `LightingStyle` / `PrioritizeLightingQuality` | Realistic / true | crisp sun shadows |
| `ClockTime` | 15.3 | afternoon sun, light comes from the right and behind the cliffs |
| `GeographicLatitude` | tune so the sun sits camera-right, ~35° high | matches image 6 shadow direction |
| `Brightness` | 3 | |
| `ExposureOffset` (zone) | -0.3 | targets p50 ≈ 36 |
| `Ambient` / `OutdoorAmbient` | (60,64,70) / (118,124,134) | cool sky fill |
| `EnvironmentDiffuseScale` / `EnvironmentSpecularScale` | 0.6 / 1.0 | wet floor picks up sky sheen |
| `Atmosphere` Density / Offset / Haze / Glare | 0.33 / 0.12 / 1.4 / 0.25 | layered aerial perspective |
| `Atmosphere` Color / Decay | (196,214,232) / (110,118,132) | |
| `Clouds` Cover / Density / Color | 0.6 / 0.75 / (255,255,255) | big soft cumulus |
| Bloom Intensity / Size / Threshold | 0.12 / 24 / 1.8 | light strips glow a little, no halos |
| ColorCorrection Contrast / Saturation / Tint | 0.12 / -0.1 / (255,250,244) | |
| SunRays Intensity / Spread | 0.04 / 0.6 | subtle |

Shed zone: ExposureOffset 0 (so the frame stays dark next to the bright yard),
Ambient (36,38,42), EnvironmentSpecularScale 0.9, Bloom 0.1.
Hangar lights: 14-18 `SurfaceLight`/`SpotLight` strips, warm white
(255,236,214), Brightness 1.5-2.5, Range 16-24, at most 6 with Shadows=true.

Sea: terrain water level y = -6, `WaterColor` (38,72,88),
`WaterTransparency` 0.35, `WaterReflectance` 1, `WaterWaveSize` 0.18,
`WaterWaveSpeed` 9.

Materials: concrete roughness 0.75-0.9 dry, 0.15-0.3 inside puddle masks;
painted yellow steel roughness 0.55 with edge wear to bare metal; floor plates
metalness 0.8. SurfaceAppearance `Color` tint ≤ 0.9 grey (earlier rounds
showed white albedo blows out).

World placement (all outside `RangeLayout.ForbiddenAreas`, check with
`RangeLayout.boxesOverlap` in a Lune test):
- Sea: everything west of x = -200 for z < -200, and north of z = -1260.
- East cliffs: x 190 to 700, z -300 to -1500, tops 150-260 studs, with
  stepped ledges and grass caps; waterfall at about (260, 200→0, -900).
- Comms tower: on the east cliff top near (330, 230, -1050), 70-90 studs tall,
  two dishes and guy wires.
- Sea stacks: 3-5 at x -350 to -650, z -1300 to -1800, 60-140 studs tall.
- Far headlands across the bay: x -1500 to -500, z -2200 to -3200, 200-350
  studs, fading into haze.

## 8. Build layers and gates

Every layer ends with the **compare loop**:

1. Studio must be in Edit mode. If Studio is in Play, wait; never stop the
   person's Play session, never take screen/mouse control (standing rules).
2. Set `workspace.CurrentCamera` to `ConceptCam`, hide HUD/debug, capture a
   1920×1080 screenshot through Studio MCP, copy it to the container.
3. Run `python tools/art/screenshot_metrics.py shot.png --region=full --json`
   and compare with the image 6 numbers in section 1.
4. Look at your shot next to image 6 (both read locally, image 6 is never
   committed). Write the three largest visible mismatches, fix the largest,
   go back to 2. Max 3 rounds per layer, then post the shot to the person
   with the remaining mismatches and continue with the next layer.

Gates (final, after RC-6; layers aim at them progressively):

| Metric | Image 6 | Pass band |
| --- | --- | --- |
| L* p50 | 36.3 | 30-44 |
| dark share | 27 % | 18-36 % |
| bright share | 6 % | 2-12 % |
| mid-flat share | 29 % | 18-40 % |
| chroma mean | 8.7 | 5-14 |
| loud share | 0.9 % | ≤ 4 % |

Numbers are necessary, not sufficient: the person decides when it looks right.

### RC-0 Baseline (no art)
Add `ConceptCam`, capture the current Yard, commit the shot and metrics as
`docs/benchmark/range/rc0_baseline.*`. Tune the cam until the framing targets
in section 5 match.

### RC-1 Sky, sun, atmosphere, grade
Section 7 lighting values; Clouds; retune zones. No geometry. Gate: sky
gradient and cloud mass read like image 6; far field lighter than near.

### RC-2 Sea and coastline terrain
New `Coast.luau`, remove desert geology. Enable `ExpandedTerrain` in the
saved place (Studio step, document it). Custom terrain materials: Rock
(Poly Haven cliff/rock scan), Grass (coastal grass), WetConcrete. Shore
rocks, beach strip, sea stacks as terrain first (meshes come in RC-3).

### RC-3 Cliffs, waterfall, comms tower
Blender: 6-8 cliff chunks (≤20k tris each, 4K rock maps shared), strata
ledges, baked AO into the color map. Waterfall: two `Beam`s with a scrolling
water texture + `ParticleEmitter` mist at the base. Comms tower mesh with two
dishes. Gate: right third of the frame matches image 6's cliff silhouette and
haze.

### RC-4 Hangar shed (foreground frame)
Blender hangar kit on the existing shed footprint x -56..56, z -200..-240:
heavy steel columns, roof trusses with hanging cable runs, linear light
fixtures, the big dark wall panel with the Driftline logo and "PRACTICE
RANGE" (left wall, facing camera), two hanging banners (dark with yellow
logo), yellow railings along the open edge. One 2K trim sheet. Gate: left
quarter and top strip of the frame match image 6 in value and detail.

### RC-5 Mid-ground
Building "01" wrapped around `RangeLayout.PlayerTower` (two storeys,
window band, exterior stairs, big "01"); B-wall facing on the long-field
berms with B1-B3 lettering, stairs and railing on top; concrete barriers
with yellow chevrons and A1/A2 lettering near the firing line; target boards
(dark panel, red silhouette, small lights) as cosmetic shells on the existing
dummy/plate positions without changing their hitboxes; banner poles with
yellow flags.

### RC-6 Props and floor
Hard cases (olive and black) stacked in the shed and along the yard, the
weapon console with a cyan SurfaceGui screen (Kestrel silhouette + rifle
line art, original), stool and flask, floor steel plates, grates, painted
yellow lines and hatching, wet patches (low-roughness decals), cable runs on
the floor. Gate: the final metric table passes and the person sees the
side-by-side.

### RC-7 Walk-around and performance
Walk the whole range (not only the cam): no floating props, no seams, no
z-fighting. Studio Ultra on the person's RTX 3060 Ti: ≥60 fps in the shed and
on the firing line; record triangles in view and texture memory. Update
`docs/RANGE.md` (Dutch) with what changed and the K6 import step, and record gaps in `docs/tracking/ASTRA.md` (AGENTS.md rule).

## 9. Acceptance criteria

1. `ConceptCam` exists and reproduces image 6's framing (section 5 targets).
2. Final screenshot passes the metric gate table.
3. No visible untextured flat face or primitive Part prop within 60 studs of
   `ConceptCam`.
4. Coastal setting: sea, sea stacks, cliffs with waterfall, comms tower,
   cumulus sky all present; the desert quarry look is gone.
5. Gameplay unchanged: all Range Lune tests pass unchanged, dummy positions,
   plate positions, console and armory work as before (Studio checklist R1-R20
   in `docs/qa/STUDIO_TEST_CHECKLIST.md` section 12 still passes).
6. All new visual parts are non-colliding, non-queryable, non-touching.
7. ≥60 fps at Studio Ultra on the person's PC in shed and firing line.
8. Every external asset listed with license in `PROVENANCE.md`; uploads within
   the approved count.
9. The person says the screen looks right (the real gate).

## 10. Test plan

- Lune: new `tests/specs/RangeArt.spec.luau`: every `RangeArt` CFrame lies
  inside the allowed areas (not in `ForbiddenAreas`, not inside lane volumes
  at standing height); missing assets fall back without errors; cosmetic flags.
- Existing suites: `lune run tests/run`, `lune run tests/run_security_tests`,
  Selene, StyLua, Rojo build (CI).
- Studio (builder, via Studio MCP): compare loop per layer; performance sample
  in RC-7.
- Person: walk from the lobby to the range, stand at the shed, say yes/no.

## 11. Build prompt (paste into the Sonnet builder thread)

> You are the builder for docs/specs/range-concept-match.md in
> gamebrentnl-sys/Driftline. Read the whole spec and AGENTS.md first. Goal:
> make the Proving Yard look like the person's concept image 6
> (C:/Users/Zeldr/Driftline/ArtDirection/Driftline Coastal Practice
> Range-6.png; read it, never commit or upload it). Work on the person's PC
> only through a Remote Control session using Blender MCP and Roblox Studio
> MCP. Never take screen or mouse control; never stop a Studio Play session
> (wait until Studio is in Edit). Build layers RC-0 to RC-7 in order, one PR
> per layer, each ending with the ConceptCam compare loop (section 8); merge
> into main when CI is green. Use only Poly Haven CC0 materials/models and
> your own Blender modelling; record provenance. Do not upload textures
> beyond the count the person approved in the spec thread. Do not change
> gameplay or RangeLayout coordinates; all new visuals are non-colliding,
> non-queryable, non-touching. After each layer post the ConceptCam shot and
> the metrics to the person in Dutch, with the three biggest remaining
> differences. If the spec is wrong or something is impossible in Roblox,
> report the deviation instead of guessing.

## Sources

- [Custom terrain materials full launch (DevForum)](https://devforum.roblox.com/t/full-launch-publish-games-with-custom-terrain-materials-and-performance-improvements/4950620)
- [SDF terrain / virtual texturing / projected decals early access (DevForum)](https://devforum.roblox.com/t/create-expansive-immersive-worlds-signed-distance-fields-virtual-texturing-and-projected-decals/5012799?page=4)
- [Roblox Studio fidelity creator interviews (Roblox newsroom, July 2026)](https://about.roblox.com/newsroom/2026/07/roblox-studio-fidelity-creator-interviews-twin-atlas-fluorlite-maximillian-ecos)
- Project memory and docs: docs/specs/firing-range.md, docs/specs/visual-art-pass.md, docs/tracking/ASTRA.md, AGENTS.md
