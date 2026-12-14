# Driftline · Kelvin-9 · 13 December 2026

## Ownership and recovery

Local branch astra/aaa-visual-overhaul from main 0221333. Restore point astra/pre-visual-0221333. Original checkout and active play session preserved. Local backup in work/baseline-place.rbxl (SHA256 DFC26D43A5B026023217BBAEB17E216CEAA22C81D648297D516AB33983527F90) and work/checkpoint-art. No publishing, paid tools, live data edits, pushes or uploads. The branch bundle requires 0221333. Fetch into a new local branch with git fetch <bundle> refs/heads/astra/aaa-visual-overhaul:refs/heads/kelvin-review.

Rojo owns scripts. The saved place has 335 ModuleScripts compared with 356 on the starting branch. Its 243 MeshParts and 78 SurfaceAppearance objects include Studio-owned content. The benchmark kit was absent. Preserve the Studio place separately. Never connect lock.project.json to the game. Both Studio and Blender MCP were unavailable from this session. Used local Studio with Rojo 7.7.1 and Blender 5.2.3 background mode.

## What failed and what changed

The supplied Headwater view shows a pale roof and featureless wall against a cyan sky with little middle-distance relief. Map/Greybox used SmoothPlastic throughout. The health display loses contrast on this roof. The reference uses cliff silhouettes, worn surfaces, layered vegetation and a dark HUD base. The visual distance is primarily geometry, dressing and lighting. See [environment reference](https://deadecko.artstation.com/projects/mzW3Dy) and [Roblox developer interviews](https://about.roblox.com/newsroom/2026/07/roblox-studio-fidelity-creator-interviews-twin-atlas-fluorlite-maximillian-ecos).

In the benchmark, a missing Studio kit exposed the collision hull, fixtures sat above the fallback ceiling and the cinematic grade overlapped the zone. Adjusted fixtures, light gain, interior exposure and bloom. Default project requests Realistic lighting. The Headwater material pass preserves contact properties. Vitals now has dark backing. Both changes need full-match visual review.

## Art registry

Seven original Blender modules in assets/models/lock. One source unit per stud. Lock01 6420 triangles, ServiceWall 3194, DrainDeck 2300, ReturnAir 7336, Desk 1104, Pier 1006 and LightWell 644. Shared 1024 square trim sheet with reusable UVs. Four active maps cover colour, normal, metalness and roughness. Emission is reserved. The 16 source swatches include cells repurposed for K9, A1 and air signage. Scanned input from [Poly Haven Blue Metal Plate](https://polyhaven.com/a/blue_metal_plate) under CC0. Five Cycles renders and seven topology sheets in docs/benchmark/lock. These are inspection views. UVs overlap intentionally and do not provide a unique bake layout.

From the repo root run Python 3.12 tools/lock/surface.py with NumPy, Pillow and Windows Arial Bold, then blender --background --python tools/lock/build.py, then Python tools/lock/pack.py with Pillow and zstandard. Commit generated server data, FBX files, atlas, renders and the packed blend. Studio uses the directly packed geometry. Independent FBX reimport remains unverified.

## Review and tests

Open Kelvin9-Review.rbxl and use F5. B switches the preview and its bounce lights against the collision shell. N cycles three views and free movement. P toggles post effects. In the full Studio build, minus selects the lock first. Existing imported kits retain priority. Server collision stays intact. Only Studio receives the local preview data. Live deployment still needs an approved asset import workflow.

Studio Play with Rojo sync verified in the isolated review place. Earlier trials exposed a hidden wall, gray consoles and an EditableMesh allocation failure. Five mesh resources now share UVs and normals and include seven designs. Three local bounce lights were reduced to 38 percent after the bright trial. Review shots in outputs show baseline.jpg, studio.jpg, raw.jpg and angle.jpg. First view FOV 70, eye (1,5.2,-50). Baseline shows the shell in this test, not the original outdoor game. The post toggle leaves scene lighting and exposure active. Approximate 8-bit luma p5/median/p95 over x 12–1474 and y 255–879 was 22/56/171 for the shell, 6/95/218 graded and 17/71/196 with effects off. Graded pixels below 20 reached 10.7 percent. Below 0.01 percent reached 250 or above.

Studio on RTX 3060 Ti showed 16.7 ms mean, 60 fps, 2314 MB total over a two-second sample. No isolated GPU timing, sustained load, mobile or multiplayer measurements. Baseline and final Lune 512/512, security 16/16 final, Selene clean on changed handwritten Luau, Rojo builds succeeded. Lune initially lacked EncodingService, now requested at decode time.

## Remaining work

Hold wider deployment. Improve contact shadows and black trim, reduce repeated panels, resolve side gaps and check alignment while walking. Recheck the full match with the Studio library at Headwater and the first-person camera. Compare the same rooftop before and after at matched quality. Validate HUD scaling, inspect clipping and profile a populated match. The full outdoor landscape, first-person models, Kestrel character, animation, effects and broad HUD redesign remain unfinished.
- 2026-12-13. See PRACTICE.md for the headless weighted glove and Yard display pass. Review EditableMesh allocation, wrist seams, finger clipping and render cost in Studio before rollout.
- 2026-12-13. See PRACTICE.md for the full Yard exterior and shared PBR atlas pass. Live Studio allocation, visual and performance checks remain open.
- 2026-12-14. Yard contact shading and directional enamel graphics are covered in PRACTICE.md. Check tint response and allocation in Studio.

## 2026-12-14 | Kestrel storm courier preview

Original local showcase art based on the Free Couriers biography. The orange jacket, route markings, courier bag, scarf, hair and face are generated from scratch in tools/courier/model.py. Seven shared EditableMesh surfaces total 31,012 triangles at roughly 5.84 studs. Pigments use vertex colors with no external textures or asset IDs. Lobby idle, head turns and ready gestures drive rigid groups. The legs, fingers and expression are fixed. The match character and server collision stay unchanged.

Generate with Python, numpy and zstandard using python tools/courier/model.py path/to/courier.json. Rebuild the place with Rojo. Run lune run tools/courier/check path/to/place.rbxl path/to/courier.json to exercise the composer and extract the pose and payload. Decode the .b64 as Base64 then Zstandard and compare against the generated JSON. Render with blender -b --python tools/courier/render.py -- path/to/courier.json output-directory.

The assembled payload matched and the Blender studies used the client base pose. Studio lighting, visual placement at different UI scales, gesture intersections and device allocation remain unverified. If mesh creation fails, HeroPreview retains the imported character. Test three players, open and closed squad panel, narrow displays and switching legends before wider rollout.
Rojo tests passed 545/545, security 16/16 and saved assets 533/545 with the same twelve failures as the previous build.

## 2026-12-14 | Coastal lobby and mode selection

Play now stages the squad on a separate local deck. Camera and cast share the same 90 stud vertical offset. The hangar remains available to other pages. Destination artwork is original procedural geometry from tools/lobby/coast.py. Run with an output folder and Python with numpy, Pillow and zstandard to rebuild both 1024 by 512 images. Each decoded RGBA image uses 2 MiB before overhead. The stage and cards reuse the decoded images. Gradients provide a fallback.

Squad starts closed. The tab, invite controls and J open it. Back closes the picker or drawer first. The mode picker reflects available destinations and leadership. The gamepad focus group and named selection keep the choice visible. Check with an actual controller, reduced motion, narrow displays, three members and changing queue state in Studio. The local HTML study approximates the design and does not run Roblox. No screen access or Studio rendering was used.

Rojo and assembly checks passed. Both image streams matched generated source pixels. Default 547/547, security 16/16 and saved assets 535/547 with the same twelve baseline failures. Selene used its cached API library. The assembly reader warned about the donor Terrain.VoxelGridAssetContentMap. Keep the Studio-owned place separate.

## 2026-12-14 | Kestrel art reset

See assets/models/review/README.md for the source audit, CC0 provenance, material coverage, export and open gates. The R15 study reopened in Blender. It remains separate from the Studio place. The optional art-review assembly enables a Studio-only hangar and import path. Standard tests 548/548 and security 16/16. Control assembly 536/548 with the same twelve baseline failures. Both assemblies passed the library comparison. The donor terrain property still produces a Lune warning. Studio integration and user acceptance remain open. No publishing.

## 2026-12-14 | Kestrel first-person materials

The practice-only Kestrel first-person path now keeps per-corner UVs and four 1024² maps from the existing GloveHero source. See PRACTICE.md for the rebuild and test procedure. The 25-pose motion study and camera crops are offline Blender evidence. Finger shapes and the knuckle transition still need art review. Studio rendering, performance, the separate full-body import and user approval remain open. No gameplay or published place changes.

## 2026-12-14 | Glove fit and finger flexion

Both first-person practice gloves have narrower distal fabric, shaped joint folds and smoother transitions between digits. The left-hand gesture now passes the normal-direction and travel checks in tools/range/checkflex.py. See PRACTICE.md. This work does not change the full-body model or the lobby. Review status remains open for glove styling and live Studio performance.
