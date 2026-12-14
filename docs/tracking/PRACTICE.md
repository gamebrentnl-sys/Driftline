# Proving Yard • Studio review, 13 December 2026

Open Driftline-Practice.rbxl locally in Studio. Press F5, select TRIOS at lower left, choose Proving Yard and press ENTER. F collects focused items, Tab opens inventory and K opens training settings. Do not publish or sync this place to production. Keep Battle Royale development locked.

## Integrated changes

- Travel east through the quarry movement course toward Transit Hall. Skylights, practical lighting, freight crossing and regional grading separate the hall from the outdoor route. Lookdev blocks moved away from the lanes.
- The supply area presents 17 pickups. Original Blender meshes in assets/models/range include Medic (2,848 triangles), Flux (2,624), Porter (1,856) and ShellVest (1,784). Source generator and packer live in tools/range. Other displays reuse project art or simpler geometry. See ASTRA.md for shared material sources and licensing.
- Studio generates local mesh previews. Live delivery still needs approved imports and validation. Missing assets may fall back to basic shapes.
- Focus prompts, inventory clearing, use duration, practice counters and Kestrel arm accents changed. Model swaps clear cached transforms to avoid a BulkMoveTo length mismatch.
- K includes personal recovery practice and restore controls with server checks. No balance redesign.

## Evidence and limits

Screenshots show the full game in Studio with an optional local probe for positioning, Ultra settings and five-second samples. The delivered build excludes the probe. The captures precede the recovery controls, last lookdev move and transform reset. Observed collection, armor, stack drop, inventory, ability use and HUD activity. The action sample recorded ten shots and zero hits. It cannot verify target damage.

RTX 3060 Ti, Studio Ultra, short samples only. Hall 60 FPS, p95 18.0 ms, max 18.8 ms, 3079 MB. Action 60 FPS, p95 17.9 ms, max 20.0 ms, 3105 MB. Inventory switching 60 FPS, p95 18.1 ms, max 21.7 ms. No mobile, multiplayer or sustained load result.

Default Rojo build passed 516/516 and security passed 16/16. With the saved art library, 504/516 passed versus 500/512 before. The same 12 failures involve imported Hangar and TrainingFrame transforms in Lune and two assumptions about missing surface and material data. Preserve those failures until the fixtures and runtime have been checked. Serialized place verification matched 415 scripts/modules, 243 meshes, 78 surface sets and 12 material variants.

## Rebuild locally

Use a separate backup with the original Studio-owned DriftlineAssets. The Python helper requires zstandard and lz4. It removes only empty type-28 Tags from an intermediate donor and refuses populated tags. The donor matched the tested copy byte for byte. Lune warns about Terrain.VoxelGridAssetContentMap. Only the art library and material variants are copied from the donor, so keep the original place for terrain and other Studio data.

```sh
python tools/range/compat.py backup.rbxl donor.rbxl
rojo build default.project.json -o fresh.rbxl
lune run tests/run fresh.rbxl
lune run tests/run_security_tests
lune run tools/range/assemble fresh.rbxl donor.rbxl review.rbxl
lune run tools/range/verify fresh.rbxl donor.rbxl review.rbxl
lune run tests/run review.rbxl
```

Append qa to the assemble command only for a separate diagnostic build. Comma cycles inspection positions and period toggles sampling. Recover the pre-range source from a5fdca2. The incremental bundle requires base 0221333.

## Acceptance still open

First repeat larger to smaller model swaps, HALF HP / EMPTY SHIELD, timed item use, interruption and RESTORE VITALS in a fresh Studio session. Then verify target feedback, attachments, inventory edge cases, abilities and traversal in multiplayer. The first-person models, hand rig and animation, effects, sound, training targets, attachment displays and environmental detail still need art and integration work. This is a review build below the requested visual benchmark.

## First-person Yard pass • 13 December 2026

Driftline-Hands.rbxl supersedes the earlier review build for first-person work. Same entry path. T plays the inspection. The three original imported models retain their geometry and PBR maps. YardFinish adds individual tints, a short shadowless local fill, fabric and rubber materials from the place library, and a segmented counter. The fill can light nearby surfaces and still needs an indoor and outdoor visual check. No new uploads or third-party assets.

The saved Kestrel arms use separate rigid hand and forearm meshes. YardMotion rotates each sleeve about its wrist marker with bounded elbow tracking. Wisp and Breaker have separate inspection arcs. Kestrel uses its existing clip with an extra motion layer. Interruptions blend back over 145 ms. Skinned fallback validation now happens before the original meshes are removed. A new fully deforming finger rig is still outstanding.

Run lune run tools/range/posecheck Driftline-Hands.rbxl for headless verification. Lune intercepts BulkMoveTo and skips event connections. 3,072 frames ran against the packaged defaults and 3,072 against an in-memory dynamic FOV configuration at 65, 85 and 105 degrees. Max numeric wrist marker separation below 0.000001 stud. This checks joint transforms, interrupted inspection, swaps, cosmetic flags and display values. It cannot verify skin deformation, mesh clipping, light balance or visual quality. No new screenshots or FPS result. Standard suite 522/522, security 16/16, imported art 510/522 with the same 12 failures as before. Serialized content verified for 417 scripts and modules, 243 meshes, 78 surface sets and 12 material variants.

## Articulated Yard gloves • 13 December 2026

Driftline-Gloves.rbxl is the local Studio review build. Choose Kestrel in Proving Yard. The supplied Kestrel, Wisp and Breaker meshes retain their imported shapes and surface maps. Their original Blender display surrounds and insignia add 2,548, 3,028 and 2,620 triangles respectively. The paired Kestrel hands derive from assets/models/hero/GloveHero.fbx, the project CC0-based rig documented in tools/hero/glove_hero.py. Left has 7,629 triangles and right has 7,856. Blender world coordinates convert to project studs. The panel masks drive vertex colors without a new texture upload.

GloveMotion applies 30 local joint rotations to weighted vertices, including the raised finger pads. Pose timing varies across digits and phalanges. Clips supply finger channels when present. Changes blend back after interruption. The renderer caches templates, skips unchanged vertices and caps the deformation update rate at 60 Hz. Studio client support for EditableMesh is required. Existing hands stay visible until both replacements are available. No change to gameplay values.

Headless checks passed 526/526 default and 16/16 security tests. With saved art the result was 514/526 and the same 12 failures as before. The serialized build retained all 427 scripts/modules and matched the original imported asset counts. Lune posecheck with art ran 6,144 frames including a test-only dynamic FOV config and measured peak wrist anchor error under 0.000001 stud. Meshfixture substitutes an in-memory geometry sink for Roblox rendering. Live mesh allocation, clipping, frame time, shader appearance and in-game motion still require a Studio review. No screen access used.

Regenerate using Blender background mode with tools/range/gloves.py and trim.py. After assembly run the following from the repository root.

```sh
lune run tools/range/posecheck Driftline-Gloves.rbxl art
lune run tools/range/gloveframes Driftline-Gloves.rbxl frames.json
blender -b --python tools/range/glovepreview.py -- frames.json output
blender -b --python tools/range/trimreview.py -- output
```

Create the output directory first. GloveMotion shows 25 samples from the solver for an isolated left-hand gesture. YardModels shows the project FBXs with cosmetic relief, neutral review materials and blank display surfaces. Both are offline art reviews. The local bundle requires the original 0221333 base.

## Full Yard finishes • 13 December 2026

Driftline-Finishes.rbxl is the local Studio review build. F5, TRIOS, Proving Yard, ENTER. The Studio client builds the new surfaces on demand and shares templates between the first-person model and shelf decorations. Uploaded library art remains intact and visible if allocation fails. Original glass, light effects, counter, hands and animation channels remain separate. No combat tuning, new modes, uploads or live deployment.

The existing project FBXs supply the base shapes. The new bilateral ornamental geometry, UV projection, labels and procedurally generated four-map 1024 squared sheet are local to this project. The display label font is rasterized Arial Bold from the local Windows installation. The asset bundle includes static FBX studies and the Blender scene. Keep existing Studio markers and animations when reviewing. The FBX studies are not import-ready replacements for the full interactive rig.

| Finish | New client surface triangles including original base | Batches |
| --- | ---: | ---: |
| Kestrel Solar | 15,102 | 4 |
| Wisp Tidal | 21,897 | 4 |
| Breaker Oxide | 24,930 | 4 |

Rebuild from the repo root. Create output, streams and samples directories first. The first atlas run generates textures for Blender. The second packages the final exported data. Python requires NumPy, Pillow and zstandard. Use the existing assembly instructions above after rebuilding the Rojo place.

```sh
python tools/finish/atlas.py
blender -b --python tools/finish/build.py -- output
python tools/finish/atlas.py
blender -b --python tools/finish/roundtrip.py -- output
lune run tools/finish/streams output/Driftline-Finishes.rbxl streams
python tools/finish/check.py streams
lune run tools/range/posecheck output/Driftline-Finishes.rbxl art finish samples
blender -b output/Driftline-Finishes.blend --python tools/finish/camera.py -- samples output Kestrel 27
```

All four RGBA payloads and three geometry streams matched the packaged place byte for byte. All FBXs reopened with matching triangle counts and UV layers. 458 scripts/modules, 243 saved meshes, 78 surface sets and 12 material variants matched the two assembly inputs. Standard tests passed 529/529, security 16/16 and saved assets 517/529 with the same 12 known failures.

geometry.log covers 6,144 frames on the final geometry using the original hands. animation.log covers 6,144 frames with deforming gloves before the final UV adjustment and extra Breaker enamel detail. These are geometry sink tests. Camera crops use the recorded poses and final geometry in Blender with simplified suit materials, blank display surfaces and review lighting. No screen access or Studio rendering was used. Studio mesh and image allocation, actual draw cost, clipping during movement and in-game appearance remain unverified. Shared image data alone is 16 MiB before engine overhead. The local Git bundle requires base 0221333.

## 2026-12-14 | Yard surface detail

Based on fdb4caf. The lower region of the four label tiles now holds directional enamel graphics. The dark composite has a woven finish. Geometry counts and the four 1024-square maps are unchanged in size. Each animation group gets independent contact shading from twelve short samples per unique vertex and normal pair. The client shares up to fifteen tints per mesh. FBX stores the Contact attribute separately from the albedo map. Multiply the two in linear space to reproduce the Blender preview.

Rebuild using the existing finish steps. The extended roundtrip check verifies the embedded PNG bytes and corner colors. All seven streams matched the assembled place. Both pose checks completed 6,144 frames each, including a run with deforming gloves. Standard tests passed 543/543 and security 16/16. The assembled place passed 531/543 with the same twelve failures as the previous build. All three edited Luau files pass targeted formatting and lint. Global formatting still reports differences elsewhere.

Frame 27 previews use fresh pose samples with review lighting, simplified suit materials and blank displays. Live Studio rendering, allocation, performance and clipping are unverified. No external asset upload.

## 2026-12-14 | Kestrel first-person materials

The former six-color hand conversion discarded the FBX texture coordinates and mixed in forearms from a different source. Both gloves and sleeves now come from GloveHero, retaining 19,954 triangles and a shared set of four maps (16 MiB raw). The exporter rounds the stretched tips of the two dorsal plates. The untextured luminous insert is omitted. Both hands and sleeves install together. Allocation failure retries the simpler gloves with the saved sleeves. The saved presentation stays in place if either hand is unavailable.

Create empty output, samples and streams directories first. Run from the repository root with Blender, Pillow, numpy, zstandard, Rojo and Lune. Use a Studio library donor compatible with the existing yard assembly.

```sh
blender -b --python-exit-code 1 --python tools/range/gloves.py -- output
python tools/range/glovemaps.py output
rojo build default.project.json -o fresh.rbxl
lune run tools/range/assemble fresh.rbxl donor.rbxl hands.rbxl
lune run tools/range/verify fresh.rbxl donor.rbxl hands.rbxl
lune run tools/finish/streams hands.rbxl streams GloveMaps
python tools/range/glovemaps.py output streams
lune run tools/range/posecheck hands.rbxl art finish samples
lune run tools/range/gloveframes hands.rbxl frames.json
blender -b --python-exit-code 1 --python tools/range/glovepreview.py -- frames.json output
blender -b Driftline-Finishes.blend --python-exit-code 1 --python tools/finish/camera.py -- samples output Kestrel 66
```

All four decompressed streams match the exported pixels. The simulation tests every UV corner, wrist alignment across 6,144 frames, incomplete loading and fallback installation. Standard suite 550/550 and security 16/16. Library assembly 538/550 with the previous twelve failures. Lune continues to warn on the donor Terrain property. Review crops use Blender lighting and simulated transforms with blank displays. Studio permissions, actual memory use, clipping and frame rate remain unverified.

## 2026-12-14 | Glove fit and finger flexion

Run the previous export and assembly steps. After gloveframes, run `python tools/range/checkflex.py frames.json` with NumPy. An optional second argument accepts the previous gloveframes JSON from 49c34bb for the same FBX vertex order. The exporter now tapers the fabric, blends weights in the webbing and shares 122 new edge vertices between adjacent triangles while preserving independent UV coordinates. The two gloves total 15,729 triangles, plus 4,469 on the sleeves. The test suite checks open edge counts and non-manifold edges.

In 25 poses of the left-hand gesture, 0 faces reached 90 degrees from their initial normal, down from 24. Mean distal vertex positions retained 98.6–99.4% of peak travel using the same vertex sets. This metric is specific to the sampled gesture. It cannot rule out intersections or validate right-hand motion. Standard tests 552/552, security 16/16 and assembled 540/552 with unchanged failures. Blender previews are separate from in-engine review. Live clipping, performance and art approval remain unverified.
