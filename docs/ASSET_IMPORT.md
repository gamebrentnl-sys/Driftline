# Importing Blender models into Studio

## Morning checklist (everything that needs Studio, in order)

Save a copy of your place first (**File → Save to File As…**) so you can always go back.

| Step | What | Time | Status |
|---|---|---|---|
| A | Kestrel viewmodel (`assets/models/Kestrel.fbx`) | done | imported 2026-12-13 |
| B | Material library: import `assets/models/MaterialSwatches.fbx`, paste one script | ~5 min | to do |
| C | Kestrel third-person character (`assets/models/KestrelCharacter.fbx`), see [below](#import-the-kestrel-character-third-person-hero-armor) | ~5 min | to do |
| D | Sounds: 25 files from `assets\audio\upload\` into `ReplicatedStorage → DriftlineAudio`, see [AUDIO.md](AUDIO.md#import-the-sounds-once-about-10-minutes) | ~10 min | to do |
| E | Kestrel first-person arms (`assets/models/KestrelArms.fbx`), see [below](#import-the-kestrel-first-person-arms-hands--forearms-weapon-independent). Replaces the gun's built-in arms with Kestrel's own | ~3 min | to do |
| F | Mesh props: import the 12 FBX files in `assets/models/props/` (Coil Station: Reactor, Crate, Console, DoorFrame, LightFixture, Vent; Tidewall: PumpHousing, SluiceGateWide, SluiceGateNarrow, HoistDrum, ValveWheel, PipeElbow45) | ~5 min | to do (optional) |
| G | Kestrel AR v2 (premium model with baked PBR textures): replace the old `Kestrel` viewmodel, see [Steps G and H](#steps-g-and-h-weapon-viewmodels-with-baked-textures) | ~5 min | superseded by Hero Kestrel import on 2026-12-14 |
| H | Wisp SMG and Breaker shotgun viewmodels (`Wisp.fbx`, `Breaker.fbx`), same section | ~5 min | imported into Studio on 2026-12-14; equipped view pending verification |
| I | Kestrel body v3 (`assets/models/KestrelBody.fbx`, skinned), see [below](#step-i-kestrel-body-v3-skinned-third-person-body). Only visible in game once task C2 is merged; importing earlier is safe | ~5 min | to do |
| J | Kestrel first-person arms **v3** (skinned, finger bones: `assets/models/KestrelArmsV3.fbx`), see [below](#import-the-kestrel-first-person-arms-v3-skinned-spec-10-h2). Do it when H3 (the skinned-arms runtime) is merged | ~5 min | ready (H3 merged) |
| K | **AAA visual benchmark kit**: 27 FBX files in `assets/models/benchmark/` into `ReplicatedStorage → DriftlineAssets → Benchmark`, see [Step K](#step-k-aaa-visual-benchmark-kit) | ~10 min | to do |
| K2 | **Calibration board**: import `assets/models/calibration/CalibrationBoard.fbx` into `ReplicatedStorage → DriftlineAssets → Benchmark`, see [Step K2](#step-k2-calibration-board) | ~3 min | to do |
| K3 | **Hero wall module**: import `assets/models/hero/WallHero.fbx` into `ReplicatedStorage → DriftlineAssets → Benchmark`, see [Step K3](#step-k3-hero-wall-module) | ~3 min | to do |
| K4 | **Hero Kestrel AR** (hand-modelled, 4K): import `assets/models/hero/KestrelHero.fbx` as the `Kestrel` viewmodel, see [Step K4](#step-k4-hero-kestrel-ar) | ~5 min | imported into Studio on 2026-12-14; equipped view pending verification |
| K5 | **Hero gloves** (Kestrel FP arms with moulded knuckle plate, finger pads, wrist strap; 2K): import `assets/models/hero/GloveHero.fbx` as `Arms.Kestrel`, see [Step K5](#step-k5-hero-gloves) | ~5 min | imported into Studio on 2026-12-14; finger animation pending verification |

Everything else (lighting, presets, interior, Tidewall, effects) is built by code and needs nothing.
Without an import the game still runs: it falls back to placeholders, built-in materials, your own
avatar, or silence.

The 2026-12-14 Studio import is saved locally as `outputs/Driftline-HeroFBX.rbxl` in the Codex
workspace. The imported weapon folder and Hero gloves are also committed as
`assets/models/Viewmodels-Imported.rbxm` and `assets/models/KestrelGloves-Imported.rbxm`.
`default.project.json` maps these files to `ReplicatedStorage.DriftlineAssets.Viewmodels` and
`ReplicatedStorage.DriftlineAssets.Arms.Kestrel`, so a fresh Rojo sync includes them. The
viewmodel export contains the active Kestrel, Wisp, and Breaker plus archived earlier versions.
These are local Studio and Git assets; publishing the Roblox experience is a separate step.

### Step K: AAA visual benchmark kit

The kit for `AAA_VisualBenchmark` ([docs/benchmark/BENCHMARK.md](benchmark/BENCHMARK.md)): mid-poly
Blender meshes with baked PBR maps (colour with contact shadows, normal, roughness, metalness)
embedded in the FBX. Built by `tools/benchmark/modules.py`. Without this step the benchmark shows
its grey collision blocks only.

1. In the Explorer, under `ReplicatedStorage → DriftlineAssets`, add a **Folder** named `Benchmark`.
2. **Home → Import 3D** → pick one file from `assets\models\benchmark\` → in the import window
   set **Merge Meshes OFF**, leave everything else default → **Import**. Do this for all 27 files:
   `Beam16, Bridge8, CableTray8, CapacitorBank, CeilingBay, CeilingGlass, Column, Console, DuctJoint,
   Duct8, FloorEdge, FloorPlate, FloorTrench, FloorWalkway, HallPillar, MechDoor, PipeRun8, PlatformRing,
   Railing8, Reactor, WallA, WallB, WallC, WallD, WallE, WallUpper, WallUpperB`. (The importer can take several files at once if you multi-select.)
3. Move each imported model into `DriftlineAssets → Benchmark`. Its name must be the file name
   (`WallA`, `Reactor`, ...). Keep the `Marker_Root`, `Marker_Front` and `Marker_Top` parts.
4. Paste this in the **Command Bar** (View → Command Bar) and press Enter. It gives every kit mesh
   the cheapest collision (the benchmark collides with its own simple boxes) and keeps full detail
   at distance on the three hero pieces:

   ```lua
   local hero = { Reactor = true, HallPillar = true, MechDoor = true }
   for _, m in game.ReplicatedStorage.DriftlineAssets.Benchmark:GetChildren() do for _, d in m:GetDescendants() do if d:IsA("MeshPart") then d.CollisionFidelity = Enum.CollisionFidelity.Box; d.CanCollide = false; if hero[m.Name] then d.RenderFidelity = Enum.RenderFidelity.Precise end end end end
   ```
5. Check one: `Benchmark → WallA → Body_Baked` must contain a **SurfaceAppearance** with
   ColorMap, NormalMap, RoughnessMap and MetalnessMap filled in. `Reactor` has `Body_Baked`,
   `Cool_Glow` and `Window_Glass`.
6. Save, press Play, step on the orange **TO AAA BENCHMARK** pad behind the spawn (left of the Coil
   Station pad). In Studio: `-` (minus) cycles the gameplay cameras with the weapon in hand
   (Hero first), `=` cycles the clean photo cameras (`bench_*`).

Collision is separate simple boxes, so the import never changes movement. If a module looks wrong,
delete it from `Benchmark`: that module is then simply missing (the collision stays).

Rebuild: `.venv/bin/python -I tools/benchmark/materials.py`, then
`.venv/bin/python -I tools/benchmark/modules.py [--only WallA]` (about 1 min per module, 5 min
for the reactor and the door at 2K), then re-import the changed FBX (delete the old model first).

### Step B: material library (12 PBR materials)

1. Pull the latest `main` and start Rojo as usual.
2. **Home → Import 3D** → pick `assets\models\MaterialSwatches.fbx` → **Merge Meshes OFF** → **Import**.
   This uploads all textures (48 images) and creates 12 cubes named `Swatch_...`, each with a
   SurfaceAppearance inside. It can take a few minutes.
3. Check one cube in the Explorer: it should contain a **SurfaceAppearance** with ColorMap,
   NormalMap, RoughnessMap and MetalnessMap filled in.
4. **View → Command Bar**. Open `tools\studio\CreateMaterialVariants.lua` in VS Code, copy all of
   it, paste it into the Command Bar and press **Enter**. The Output window should say
   `Created/updated 12 MaterialVariants`.
5. Move the swatch model into `ReplicatedStorage > DriftlineAssets` (or delete it; the variants
   keep their textures). Save the place (Ctrl+S).
6. Press Play and go to the Coil Station: walls, floors, ducts and pipes now show real textures.

**If step 3 shows no SurfaceAppearance** (the importer didn't pick up the embedded textures):
use the plain image files instead. Run `python tools/textures/generate_materials.py` to create
them in `assets/textures/`, then in Studio open **View → Material Manager**, create a
MaterialVariant per material named `Driftline_<Name>` (for example `Driftline_PaintedPanel`) and
pick its four images from that folder. Base material and studs-per-tile per material are in
`assets/textures/materials.json`. This takes longer but always works.

### Steps G and H: weapon viewmodels with baked textures

The three guns now carry baked PBR textures (paint, chips, grime, engravings, knurling) inside
the FBX. The 3D Importer uploads them and puts a SurfaceAppearance in every textured part.

1. Pull the latest `main`, start Rojo.
2. In the Explorer, open **ReplicatedStorage → DriftlineAssets → Viewmodels**, right-click the old
   `Kestrel` → **Delete** (it is the old model; the new FBX replaces it).
3. **Home → Import 3D** → pick `assets\models\Kestrel.fbx` → **Merge Meshes OFF**,
   **Anchored ON** → **Import**. Wait until the upload finishes (textures take a minute).
4. Drag the new `Kestrel` model into **DriftlineAssets → Viewmodels**. Name must be exactly `Kestrel`.
5. Repeat 3–4 for `assets\models\Wisp.fbx` (name `Wisp`) and `assets\models\Breaker.fbx`
   (name `Breaker`).
6. Check: click a `Gun_Body` part inside `Kestrel`. It should contain a **SurfaceAppearance** with
   four maps filled in. `Gun_Glow` and `Gun_Glass` parts have none on purpose (Neon/Glass).
7. Save the place (Ctrl+S). Press Play: 1 = Kestrel, 2 = Wisp, 3 = Breaker.

What you should see: Kestrel in deep blue with yellow plates and cyan coils, a live ammo
counter on the left side of every gun, the bolt moving when you fire and locking back on an
empty mag, the mag window turning amber when low, gloves in your hero's colors. Press T to
inspect.

**If a part has no SurfaceAppearance** (the importer dropped the textures): the gun still works
with flat colors. To add textures by hand, upload the four PNGs from `assets\models\textures\`
(for example `Kestrel_Gun_Color.png`, `_Normal`, `_Roughness`, `_Metalness`) with **Asset
Manager → Bulk Import**, insert a SurfaceAppearance into one `Gun_*` part, set its four maps, then
copy it into every other textured part of that gun (`Gun_*`, `Guard_*`, `Mag_*`, `Bolt_*`,
`Charge_*`, `Trigger_*`, `Pump_*` except Glow/Glass). Arms use `Kestrel_Arms_*` the same way.

### Step G (W1): Kestrel AR v3 (4K, rebuilt on pipeline v2)

The Kestrel FBX was rebuilt in spec 09 task W1. It has **no arms any more** (the hero arms come
from `DriftlineAssets.Arms.Kestrel`, step J), 19 meshes, one 4096 Color/Normal + 2048
Roughness/Metalness set in `assets\models\textures\Kestrel_Gun_*.png` and custom (weighted)
normals. Untested in Studio. For the Remote Control session on the PC (about 5 minutes):

1. Pull `main`, start Rojo, open `Driftline.rbxl`.
2. Delete the old `ReplicatedStorage.DriftlineAssets.Viewmodels.Kestrel`.
3. **Import 3D** `assets\models\Kestrel.fbx`, **Merge Meshes OFF**, **Anchored ON**. Wait for the
   textures to upload (the FBX is about 9 MB with the maps embedded). Rename the model `Kestrel`
   and put it in `DriftlineAssets.Viewmodels`.
4. **Check S2 (smooth edges, spec 09 section 11):** select `Gun_Body` in the viewport, zoom to a
   receiver edge. Edges must look rounded and smooth, not facetted. The FBX carries custom
   normals (`mesh_smooth_type OFF`). If the edges look facetted, report it: the fallback is an
   export with `mesh_smooth_type="FACE"` and 2 chamfer segments (not built yet).
5. Check: every textured part (`Gun_*` except `Gun_Glow`, `Guard_*` except `Guard_Glow`,
   `Mag_*` except `Mag_Glow`, `Bolt_*`, `Charge_*`, `Trigger_*`) has a **SurfaceAppearance** with
   Color, Normal, Roughness and Metalness maps. `*_Glow` parts have none on purpose.
6. **Markers:** `Marker_LeftHandFwd` and `Marker_LeftHandUp` exist (0.1 stud from
   `Marker_LeftHand`, gun axes: forward -Z, up +Y); the support hand must sit under the handguard
   exactly as before (the hands code reads them, `SkinnedArms.leftFrame` stays identity).
7. Play the training range at noon. Take screenshots: hip, ADS, inspect (T). Then
   `python tools/art/screenshot_metrics.py shot.png --region=weapon` on the hip shot
   (S3: mean C* <= 14 and loud % <= 6; baseline 19.7 and 19.3). Press Shift+F5 (S4) and note the
   FPS with the Kestrel on screen against the old one (no drop above 3 %).
8. Save the place.

### Step F: Coil Station props (reactor, crate, console, door frame, light fixture, vent)

These are Blender meshes with baked textures (wear and contact shadows painted in). Without
them the Coil Station uses the block versions, so this step is optional.

1. In the Explorer, make sure `ReplicatedStorage > DriftlineAssets` exists (it does after the
   Kestrel import) and add a **Folder** in it named `Props`.
2. **Home → Import 3D** → pick `assets\models\props\Reactor.fbx` → **Merge Meshes OFF** →
   **Import**. Repeat for `Crate.fbx`, `Console.fbx`, `DoorFrame.fbx`, `LightFixture.fbx`, `Vent.fbx`, and for Tidewall `PumpHousing.fbx`, `SluiceGateWide.fbx`, `SluiceGateNarrow.fbx`, `HoistDrum.fbx`, `ValveWheel.fbx` and `PipeElbow45.fbx`.
3. Move each imported model into `DriftlineAssets > Props` and make sure it is named exactly
   `Reactor`, `Crate`, `Console`, `DoorFrame`, `LightFixture`, `Vent`, `PumpHousing`, `SluiceGateWide`, `SluiceGateNarrow`, `HoistDrum`, `ValveWheel` or `PipeElbow45` (the file name). Keep the `Marker_...` parts inside (the game needs them).
4. Check `Reactor > Reactor_Baked`: it should contain a **SurfaceAppearance** with four maps.
5. Save, press Play, go to the Coil Station. The reactor, crates, consoles, door frames, ceiling
   lights and vents should now be the
   detailed versions. Collision is still the simple block shape, so movement doesn't change.

If something looks wrong, delete the model from `Props`: the game goes back to the block version.

---

Driftline's detailed models (first-person guns and arms, later the interior kit) are built by
Python scripts in `tools/blender/`, not by hand. The scripts export FBX files to
`assets/models/`, and those files are committed, so you don't need Blender to use them.

Roblox doesn't let game scripts or Rojo upload meshes. Meshes only become usable after
Studio's **3D Importer** uploads them to your account. That's a one-time step per model,
described below. Until you do it, the game keeps using the block placeholders, so nothing
breaks.

## Import the Kestrel viewmodel (Windows, Studio)

1. Open the Driftline place in Studio and start `rojo serve` + connect the Rojo plugin as
   usual (so the latest code is in).
2. In the top bar, open the **Home** tab (or **Avatar** tab) and click **Import 3D**.
   (Older Studio: **File → Import 3D**.)
3. Pick `assets\models\Kestrel.fbx` from your Driftline folder and click **Open**.
4. The 3D Importer window opens with a preview. On the left, click the top line
   (the file name) to see the settings, then check:
   - **Merge Meshes**: OFF (each part must stay a separate MeshPart).
   - **Anchored**: ON.
   - **Import Only As Model**: ON if you see it.
   - Leave scale, "World Forward" and "World Up" at their defaults. The game finds the
     right size and direction by itself from the small `Marker_...` cubes in the file.
   - Warnings about tiny parts (the markers) are fine.
5. Click **Import**. A model named `Kestrel` appears in the Workspace, somewhere near the
   camera. Studio uploads the meshes to your account. This can take a minute.
6. In the **Explorer**:
   1. Right-click **ReplicatedStorage → Insert Object → Folder**. Rename it to
      `DriftlineAssets` (exact spelling, capital D and A).
   2. Right-click `DriftlineAssets` **→ Insert Object → Folder**. Rename it to `Viewmodels`.
   3. Drag the `Kestrel` model from Workspace into `Viewmodels`.
      Check its name is exactly `Kestrel`.
7. Save the place (**File → Save to Roblox**, or Ctrl+S). The meshes live in the place,
   not in Git, so this save matters. Rojo leaves `DriftlineAssets` alone.
8. Press **Play**. With the Kestrel equipped you should see the new gun with gloved arms.
   If the output window says the markers are missing, the import merged or dropped them:
   delete the model and import again with Merge Meshes off.

The folder should look like this:

```
ReplicatedStorage
  DriftlineAssets   (Folder)
    Viewmodels      (Folder)
      Kestrel       (Model with Gun_Body, Gun_Dark, ..., Marker_Root, ...)
```

## How the game uses the model

`src/client/Gunplay/ImportedViewmodel.luau` reads the imported model:

- Mesh names are `<Group>_<Look>`. Group decides animation: `Gun`, `Mag` (follows the mag in
  reloads), `Pump`, `LeftArm` (the support hand that grabs the mag), `RightArm`.
- Look (`Body`, `Dark`, `Accent`, `Glow`, `Rubber`, `Glove`, `Sleeve`, `Armor`) picks color
  and material from `GunplayConfig.Viewmodel.Looks`. `Body` and `Accent` use the weapon's
  `Color` and `AccentColor`; `Glow` is Neon, so it blooms.
- If you add a SurfaceAppearance to a mesh part in Studio (texture maps), the game keeps it
  and skips the flat color for that part.
- Markers: `Root` (top of the grip), `Front` (1 stud forward), `Top` (1 stud up) set the
  position, direction and scale. `Aim`, `Muzzle`, `Eject`, `MagGrab` and `LeftHand` are the
  sight, muzzle-flash point, casing ejection point and reload hand targets.

Hip position and tilt are in `GunplayConfig.Viewmodel.HipOffset` and `HipRotation`.

## Rebuilding a model

Weapon scripts: `build_kestrel.py`, `build_wisp.py`, `build_breaker.py` (shared helpers:
`weapon_kit.py`, `viewmodel_arms.py`, `driftline_pbr.py` for the texture bake,
`weapon_preview.py` for the review renders). Edit one, then run from the repo folder:

```
blender --background --python tools/blender/build_kestrel.py -- --out assets/models --render
python tools/blender/build_kestrel.py --out assets/models --render   # needs: pip install bpy (Python 3.11)
```

`--render` also writes review renders next to the FBX (first person, ADS, both sides, front,
rear, three-quarter, close-up, neutral light). `--no-bake` skips the ~5 minute texture bake for a
quick geometry check. After rebuilding, import again (delete the old model first).

The viewmodel code has a smoke test that runs without Studio:
`tools/luau-smoke/runner/target/release/luaurun tools/luau-smoke/smoke_viewmodel.luau`
(build the runner once, see `tools/luau-smoke/README.md`).

## Limits to know about

- Every model is procedural (hard-surface shapes, bevels, boolean cuts, panel grooves). There
  are no hand-sculpted details or painted textures yet. Colors come from Roblox materials.
  That reads well for the clean sci-fi style, but a hand-made model by a 3D artist would have
  more detail.
- Roblox caps a single mesh at 20,000 triangles. Per-part triangle counts are in
  `assets/models/<Weapon>_report.md` (Kestrel's largest part is about 8,000).
- Textures are 2048² (gun) and 1024² (arms). They are baked from procedural materials, not
  hand-painted; there is no separate sculpted high-poly model. Edge rounding, grain, knurling
  and wear come from the bake.

## Import the Kestrel character (third-person hero armor)

This dresses every Kestrel player in the Kestrel suit and armor in third person (what other
players see, and you in skydive/orbit camera). Without it, players keep their own Roblox avatar.
Hitboxes, collisions and movement are the same either way.

1. Studio, Rojo connected as usual. **Home → Import 3D**, pick
   `assets\models\KestrelCharacter.fbx`.
2. Same settings as the viewmodel: **Merge Meshes OFF**, **Anchored ON**, scale/axes default.
   Warnings about the three tiny `Marker_` cubes are fine.
3. Click **Import**. A model `KestrelCharacter` appears (65 parts plus 3 markers).
4. In **Explorer**, under `ReplicatedStorage → DriftlineAssets` (made for the viewmodel), add a
   **Folder** named `Characters`. Drag the imported model into it and **rename it to `Kestrel`**
   (exactly the legend id).
5. **File → Save to Roblox** (the meshes live in the place, not in Git).
6. Press **Play** and switch the camera out of your head, or use **Test → Clients and Servers**
   with 2 players and look at the other player. With the debug legend menu (L) you can switch to
   Lumen and back: Lumen shows the normal avatar, Kestrel the armor.

```
ReplicatedStorage
  DriftlineAssets
    Viewmodels
      Kestrel           (the gun + arms)
    Characters
      Kestrel           (the character armor: Head_Armor, UpperTorso_Suit, ..., Marker_Root)
```

If the output says the markers are missing, the import merged or dropped them: delete and import
again with Merge Meshes off. Rebuild with
`python tools/blender/build_kestrel_character.py --out assets/models --render`.

## Step I: Kestrel body v3 (skinned third-person body)

`assets/models/KestrelBody.fbx` is Kestrel's new body (spec 10, task C1): one skinned character
with 5 meshes (`Body_Suit`, `Body_Armor`, `Body_Accent`, `Body_Energy`, `Body_Visor`) on 16 joints
named like the R15 parts. It replaces the rigid v2 set once the C2 runtime is merged.

1. **Home → Import 3D** → `assets\models\KestrelBody.fbx`.
2. In the import window: **Rig General → Rig Type = Custom** (not R15: with R15 the body stays
   rigid, see spec 10 section 14), **Merge Meshes OFF**, keep the bones, Anchored ON. Import.
3. Check the class tree: a Model with five MeshParts; the Bones (16) sit inside a MeshPart, plus
   `InitialPoses` and an `AnimationController`. Paste this into the **Command Bar** (View ->
   Command Bar) with the imported model selected in the Explorer and send the output
   (Output window) to the thread; it says where the Bones are and how big the body is:
   ```lua
   local m = game.Selection:Get()[1]
   local n = 0
   for _, d in m:GetChildren() do
       if d:IsA("MeshPart") then
           local b = 0
           for _, c in d:GetDescendants() do if c:IsA("Bone") then b += 1 end end
           print(d.Name, "bones:", b, "size:", d.Size, "pos:", d.Position)
       end
   end
   print("model size", m:GetExtentsSize(), "(want about 3.4 x 6 x 2 studs, 6 tall)")
   ```
   `HeroBody` handles three layouts: Bones in every mesh, Bones in one mesh only (copied into the
   others), and the layout the real KestrelBody import gives (checked in Studio 2026-12-13): all 16
   Bones under a separate Part `RootPart` (2 x 2 x 1), the five meshes without Bones and not at the
   origin (for example `Body_Suit` at 0.46, 2.99, 0.80). For that layout each clone is placed at
   `HumanoidRootPart * RootPart^-1 * mesh` and the bone tree is copied into every mesh, so nothing
   needs to be moved by hand. Keep `RootPart` in the model; do not delete it.

   **v3b re-export (2026-12-13, after the Studio test of PR 160).** The first FBX imported facing
   backwards and its bone frames bent knees backward and elbows forward. `build_kestrel_body.py` now
   exports with the body turned 180 degrees about the vertical axis (Blender's own "front" is -Y, the
   design faces +Y) and with every bone's rest frame equal to the armature axes (bones point along +Y
   with roll 0) instead of along the limb. After re-importing check, in the command bar with the model
   selected (the numbers tell the thread what the importer did):
   ```lua
   local m = game.Selection:Get()[1]
   local root = m:FindFirstChild("RootPart")
   print("RootPart look", root.CFrame.LookVector, "up", root.CFrame.UpVector)
   for _, d in root:GetDescendants() do
       if d:IsA("Bone") and (d.Name == "LeftLowerLeg" or d.Name == "RightLowerArm" or d.Name == "Head") then
           local rel = root.CFrame:ToObjectSpace(d.TransformedWorldCFrame)
           print(d.Name, "look", rel.LookVector, "up", rel.UpVector, "pos", rel.Position)
       end
   end
   local visor = m:FindFirstChild("Body_Visor")
   print("visor in RootPart space", root.CFrame:ToObjectSpace(visor.CFrame).Position)
   ```
   Wanted: every bone `look` = (0, 0, -1) and `up` = (0, 1, 0) in RootPart space, and the visor at
   negative Z (in front). (v3b measured look (0,1,0) / up (0,0,1): the importer keeps bone frames in
   Blender's Z-up axes, so the later versions turn the bones about X to land on the identity: v3c -90 gave Rx(180), v3d +90 is expected to give the identity.) Anything else: send the output. `HeroBody` turns the body by itself when
   the visor ends up behind the spine axis, so a correct export needs no turn.
4. `Body_Suit`, `Body_Armor` and `Body_Accent` must each have a **SurfaceAppearance** with four
   maps. `Body_Accent` looks light grey on purpose (the game tints it gold).
5. **Move it into place** (the game uses it automatically, nothing else to switch): move the old
   `ReplicatedStorage -> DriftlineAssets -> Characters -> Kestrel` to ServerStorage as
   `Kestrel_v2` (rollback) and put this model there, named **`Kestrel`**. `HeroArmor` sees the
   `Body_*` meshes and uses the skinned path; without them it uses the old rigid meshes.
6. Save the place. Nothing is uploaded except the textures the importer makes for you.
7. Play and check: your own avatar is hidden in your match (standard body for everyone), so look
   at a second player or a dummy, or press the hangar preview: the suit must bend at knees and
   elbows while walking, no blocks poke through, and the head sits on the neck.

## Import the Kestrel first-person arms (hands + forearms, weapon-independent)

`assets/models/KestrelArms.fbx` holds Kestrel's own gloves and sleeves, separate from any gun,
for the viewmodel's per-hero arms (convention in `docs/VIEWMODEL_ARMS.md`). Import it like the
others (Merge Meshes OFF, Anchored ON), then put it at
`ReplicatedStorage → DriftlineAssets → Arms → Kestrel` (make the `Arms` folder, rename the
model to `Kestrel`). The viewmodel then uses Kestrel's own hands and forearms on every gun
instead of the gun's built-in arms (`src/client/Gunplay/HeroArms.luau`); remove the model to go
back.

## Import the Kestrel first-person arms v3 (skinned, spec 10 H2)

`assets/models/KestrelArmsV3.fbx`: one skinned rig (39 bones, fingers included) with the meshes
`Arms_Glove`, `Arms_Sleeve`, `Arms_Armor`, `Arms_Energy` and the `Marker_*` cubes; textures are
embedded. The runtime that drives the bones is `src/client/Gunplay/SkinnedArms.luau` (task H3, merged). With the
model in place the support arm bends with two-bone IK and the fingers follow the trigger and the
magazine; without it the old rigid arms stay (`HeroArms`).

1. Studio: **Home → Import 3D** (or Asset Manager → Bulk Import) → `assets/models/KestrelArmsV3.fbx`.
2. In the import window: **Rig General → Rig Type: Custom** (keeps the bones; R15 breaks them, see
   the H0 results), **Merge Meshes: off**, **Import Only As Model: on**. Do not delete the Bones.
3. Move the old `ReplicatedStorage → DriftlineAssets → Arms → Kestrel` (v2) to `ServerStorage`
   and rename it `Kestrel_v2` (rollback).
4. Rename the new model to `Kestrel` and put it in `ReplicatedStorage → DriftlineAssets → Arms`.
5. Check: the model has four skin MeshParts (`Arms_Glove`, `Arms_Sleeve`, `Arms_Armor`, `Arms_Energy`)
   with a `SurfaceAppearance` each except `Arms_Energy`. **No manual restructuring is needed.** The
   raw import layout (one bone tree under a separate `RootPart`, Motor6Ds on the meshes, 39 bones
   in total) is accepted as is: `SkinnedArms` copies the tree into every skin mesh at runtime
   (bone CFrame = `mesh.CFrame:ToObjectSpace(RootPart.CFrame * bone.CFrame)`). A model whose meshes
   already carry their own bones (the earlier hand-made fix) keeps working too.
6. **H3 check (10 minutes, Studio command bar + Play):**
   1. Set Workspace attribute `DL_ViewmodelDebug = true` (Properties > Attributes) and press Play.
   2. Output prints every 2 s `[ViewmodelDebug] coverage .. % | muzzle x .. y .. | support hand x .. y ..
      | fov scale .. | ik clamped=..`. Expected at FOV 80, standing, Kestrel: muzzle x 58-62 / y 52-58 %,
      support hand x 60-72 / y 64-72 %, `fov scale 1.198`. Box-hull coverage prints about 27 %
      (it overestimates; the silhouette target 16-22 % was 18.6 % in the Blender check).
   3. If the Output says `Arms 'Kestrel' miss Marker_...` or `bone ... missing`, the import lost
      markers or bones: re-import with Rig Type Custom and do not delete anything.
   4. Screenshots (1920x1080, High): hip standing; same at FOV 70 and 100 (Settings > Field of View);
      ADS; reload mid-way (mag out); inspect (T); sprint. Compare with spec 10 section 11.
   5. **Fist check** (the one thing nobody could verify without Studio). In **Play** use the
      switch: set Workspace attribute `DL_ArmsFist = true` (Explorer > Workspace > Properties >
      Attributes; with the Play window running, select Workspace in the **Client** view of the
      Explorer, not Server). `SkinnedArms` then writes both hands in the Fist pose every frame
      through the real finger path (`HandPoses`), so this tests exactly what the game does. Both
      hands must curl towards the palm, not splay sideways. Set it back to false afterwards.
      Why the old command-bar script did nothing in Play: the command bar runs on the server, the
      viewmodel only exists in the client's camera, so those writes never reached it. In Edit mode
      the same script works (it shows the bone axes survived the import):
      `for _, d in workspace.CurrentCamera:GetDescendants() do if d:IsA("Bone") and string.find(d.Name, "_0[123]_r$") then d.Transform = CFrame.Angles(math.rad(70), 0, 0) end end`
      Hand pose and clip rotations are re-expressed at runtime in each imported bone's own frame,
      using the rig's rest frames from Blender (`Shared.Characters.ArmRest`, written by
      `tools/blender/export_arm_rest.py`; maths in `Shared.Gunplay.BoneFrames`), so import bone axes do
      not matter for the fingers or for the arm during equip, reload and inspect. Re-run that script
      after changing the rig. Fist deltas are relative to the rest hold, so the left hand only closes
      about 30 degrees further and the right hand mostly the index.

## Import the sounds

All game audio (25 files in `assets\audio\upload\`) is imported through Studio's Asset
Manager into a `ReplicatedStorage → DriftlineAudio` folder. Step-by-step instructions and a
command-bar check are in [AUDIO.md](AUDIO.md#import-the-sounds-once-about-10-minutes).

## Skinning spike (task H0, hands and characters spec)

Dev-only test, safe to skip. Import `assets/models/spikes/SkinTestArms.fbx` and `SkinTestBody.fbx`
into `ReplicatedStorage.DriftlineAssets.Spikes` (names `SkinTestArms`, `SkinTestBody`), set Workspace
attribute `DL_SkinSpike = true`, press Play. Full steps and the results table:
`docs/specs/hands-and-characters.md` section 14.

## Step K2: Calibration board

1. **Home → Import 3D** → `assets\models\calibration\CalibrationBoard.fbx` → **Merge Meshes OFF** → **Import**
   (7 meshes, 4,156 tris each, each with its own SurfaceAppearance; 28 texture maps upload).
2. Move the model into `ReplicatedStorage → DriftlineAssets → Benchmark`, named `CalibrationBoard`; keep the
   three `Marker_*` parts.
3. Play, step on **TO CALIBRATION ROOM**. Shoot 1920 x 1080 at graphics 10 from the arrival spot, and one with
   bloom/grade the same but `Workspace:SetAttribute("DL_Zone_Calibration_ExposureOffset", x)` for x = -1, -0.5, 0.5.
   Details: docs/benchmark/CALIBRATION.md.

## Step K3: Hero wall module

1. **Home → Import 3D** → `assets\models\hero\WallHero.fbx` → **Merge Meshes OFF** → **Import**
   (6 meshes, 3,693 tris in total; 5 SurfaceAppearances with 2048 Color/Normal/Roughness maps; `White_Glow` has none).
2. Move the model into `ReplicatedStorage → DriftlineAssets → Benchmark`, named `WallHero`; keep the three
   `Marker_*` parts.
3. Play, step on **TO CALIBRATION ROOM** and look left: three modules stand on the wall left of the board. Shoot
   1920 x 1080 at graphics 10: one wide (whole wall), one close-up of the vent/pipes, one of the plinth.
   Quality gate: docs/benchmark/HERO_ASSETS.md.

## Step K4: Hero Kestrel AR

1. Keep the old viewmodel as a backup: in `ReplicatedStorage → DriftlineAssets → Viewmodels`, rename `Kestrel`
   to `Kestrel_W1` (the game only loads the model named `Kestrel`).
2. **Home → Import 3D** → `assets\models\hero\KestrelHero.fbx` → **Merge Meshes OFF** → **Import**
   (8 meshes, 26.4k tris; 6 share one 4096 Color/Normal + 2048 Roughness/Metalness set; `Gun_Glow` and
   `Guard_Glow` have no textures and become Neon in game).
3. Move it into `Viewmodels`, name it `Kestrel`; keep all `Marker_*` parts (same positions as v3, so the hands
   and animations line up).
4. Play, equip the Kestrel. Shoot hip fire, ADS and an inspect (T) at graphics 10, plus the calibration room.
   Quality gate: docs/benchmark/HERO_ASSETS.md. To go back: delete `Kestrel`, rename `Kestrel_W1` to `Kestrel`.

## Step K5: Hero gloves

Same rig, bone names, markers and hand poses as step J (v3), so `SkinnedArms` needs no change.

1. Keep the current arms as a backup: rename `ReplicatedStorage → DriftlineAssets → Arms → Kestrel` to
   `Kestrel_V3` (the game only loads the model named `Kestrel`).
2. **Home → Import 3D** → `assets\models\hero\GloveHero.fbx` → **Rig Type: Custom**, **Merge Meshes OFF**,
   **Import Only As Model ON** → **Import**. Do not delete the bones.
3. Name it `Kestrel` and move it into `Arms`. Check: `Arms_Glove`, `Arms_Sleeve`, `Arms_Armor` with a
   SurfaceAppearance each (one shared 2048 set), `Arms_Energy` without.
4. Play with the Kestrel (K4) equipped, `DL_ViewmodelDebug = true`: expect no `miss Marker_` / `bone missing`
   warnings, support hand x 60-72 / y 64-72 %. Screenshots: hip, ADS, reload, inspect (T), and a close
   look at the right hand. Quality gate: docs/benchmark/HERO_ASSETS.md.
   To go back: delete `Kestrel`, rename `Kestrel_V3` to `Kestrel`.

## Kestrel Solar finish

`assets/models/Viewmodels-Imported.rbxm` now includes four uploaded Solar meshes inside
`DriftlineAssets.Viewmodels.Kestrel`: `Gun_Finish_0`, `Gun_Finish_2`, `Mag_Finish_1`, and
`Mag_Finish_3`. Rojo syncs this bundle directly. The imported viewmodel keeps the Hero
markers, moving parts, and gloves, while displaying the Solar receiver and magazine.
`assets/models/finish/KestrelSolar.fbx` is the reproducible import source. To rebuild it,
run `tools/finish/build.py` and then `tools/finish/export_static.py` against the generated
Blender scene. The static meshes avoid the Studio-only EditableMesh finish path.
