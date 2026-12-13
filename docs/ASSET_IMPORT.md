# Importing Blender models into Studio

## Morning checklist (everything that needs Studio, in order)

Save a copy of your place first (**File → Save to File As…**) so you can always go back.

| Step | What | Time | Status |
|---|---|---|---|
| A | Kestrel viewmodel (`assets/models/Kestrel.fbx`) | done | imported 2026-12-13 |
| B | Material library: import `assets/models/MaterialSwatches.fbx`, paste one script | ~5 min | to do |
| C | Kestrel third-person character (`assets/models/KestrelCharacter.fbx`), see [below](#import-the-kestrel-character-third-person-hero-armor) | ~5 min | to do |
| D | Sounds: 25 files from `assets\audio\upload\` into `ReplicatedStorage → DriftlineAudio`, see [AUDIO.md](AUDIO.md#import-the-sounds-once-about-10-minutes) | ~10 min | to do |
| E | Kestrel first-person arms (`assets/models/KestrelArms.fbx`), see [below](#import-the-kestrel-first-person-arms-hands--forearms-weapon-independent). Optional for now: no code reads it yet | ~3 min | optional |
| F | Coil Station props: import the 12 FBX files in `assets/models/props/` (Coil Station: Reactor, Crate, Console, DoorFrame, LightFixture, Vent; Tidewall: PumpHousing, SluiceGateWide, SluiceGateNarrow, HoistDrum, ValveWheel, PipeElbow45) | ~5 min | to do (optional) |

Everything else (lighting, presets, interior, Tidewall, effects) is built by code and needs nothing.
Without an import the game still runs: it falls back to placeholders, built-in materials, your own
avatar, or silence.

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

Edit `tools/blender/build_kestrel.py`, then run one of these from the repo folder:

```
blender --background --python tools/blender/build_kestrel.py -- --out assets/models --render
python tools/blender/build_kestrel.py --out assets/models --render   # needs: pip install bpy (Python 3.11)
```

`--render` also writes preview images next to the FBX. After rebuilding, import again (delete
the old `Kestrel` model first, then follow the steps above).

## Limits to know about

- Every model is procedural (hard-surface shapes, bevels, boolean cuts, panel grooves). There
  are no hand-sculpted details or painted textures yet. Colors come from Roblox materials.
  That reads well for the clean sci-fi style, but a hand-made model by a 3D artist would have
  more detail.
- Roblox caps a single mesh at 20,000 triangles. The Kestrel's largest part is about 2,500.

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

## Import the Kestrel first-person arms (hands + forearms, weapon-independent)

`assets/models/KestrelArms.fbx` holds Kestrel's own gloves and sleeves, separate from any gun,
for the viewmodel's per-hero arms (convention in `docs/VIEWMODEL_ARMS.md`). Import it like the
others (Merge Meshes OFF, Anchored ON), then put it at
`ReplicatedStorage → DriftlineAssets → Arms → Kestrel` (make the `Arms` folder, rename the
model to `Kestrel`). Until the viewmodel code reads `DriftlineAssets.Arms`, this model does
nothing in game.

## Import the sounds

All game audio (25 files in `assets\audio\upload\`) is imported through Studio's Asset
Manager into a `ReplicatedStorage → DriftlineAudio` folder. Step-by-step instructions and a
command-bar check are in [AUDIO.md](AUDIO.md#import-the-sounds-once-about-10-minutes).
