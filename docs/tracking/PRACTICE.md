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
