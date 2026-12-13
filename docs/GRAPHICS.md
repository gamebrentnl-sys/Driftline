# Graphics and lighting

Driftline's look lives in code, so it is versioned with everything else and nobody has to
hand-tune the Lighting service in Studio. When you press Play, the server applies a
lighting preset and builds a small lookdev area for judging it.

## Art direction in one paragraph

Stylized realism: physically based materials, clean readable shapes and a slightly pushed,
saturated grade. The sun is a warm key light and the shadow side gets a cool blue fill from
the sky. That warm/cool split is most of the look, and it also makes shapes and players easy
to read. Shadows never crush to black, interiors stay readable, and haze is light enough that
a player 100+ m away still reads as a silhouette. Bloom only touches things that are actually
bright (neon, the sun, muzzle flashes). Sun rays stay subtle.

## Files

| File | What it does |
| --- | --- |
| `src/shared/Graphics/LightingPresets.luau` | The presets: every number that makes up the look, with comments. Edit here. |
| `src/shared/Graphics/LightingApplier.luau` | Writes a preset into `Lighting` (sun, ambient, Sky, Atmosphere, post effects). |
| `src/shared/Graphics/GraphicsQuality.luau` | High / Medium / Low tiers for phones and low-end PCs. |
| `src/server/Graphics.server.luau` | Applies the default preset on the server and builds the lookdev area. |
| `src/server/Lookdev.luau` | The lookdev area behind the spawn, right of the firing range. |
| `src/client/Graphics.client.luau` | Picks this device's quality tier, test keys, frame-rate watchdog. |

## Presets

| Preset | Time | Mood |
| --- | --- | --- |
| **Canyon** (default) | 14:36 | Dry rock canyon, hot afternoon sun, light blue haze |
| **Glacier** | 10:24 | Snow and steel, pale sun, cold haze; room for hot lava/neon accents |
| **Coast** | 17:42 | Tropical golden hour, orange sun, violet-blue shadows, stronger sun rays |

Change the default with `LightingPresets.Default`. To add a preset, copy one in
`LightingPresets.Presets`, rename it and add its name to `LightingPresets.Order`.

## Test keys (Play mode, your screen only)

- **]** cycles the lighting preset.
- **[** cycles the quality tier (High, Medium, Low).

A line in the bottom-left shows the current preset and tier for a few seconds. In Studio it
also shows the active lighting zone (`ReactorHall`, `Corridor`, ... or `outdoor`) and how many
managed lights cast shadows (`shadows 7/21 lights (cap 10)`). The readout appears for 3 seconds
after every zone change and stays on while photo mode is on.
- **=** (equals key, Studio only; Roblox uses backslash for UI navigation) cycles the fixed photo cameras (`PhotoCams.luau`); the HUD and
  weapon hide. How to take comparable screenshots: `docs/art/BASELINE.md`.

## Quality tiers

Roblox already lowers shadow distance, lighting detail and draw distance when a player's
graphics level drops. On top of that we only trim our own extras:

| Tier | Bloom | Sun rays |
| --- | --- | --- |
| High | full | full |
| Medium | 80% | 50% |
| Low | off | off |

Haze, color correction and the sun/ambient colors stay on every tier: they are cheap, and a
phone player should see the same colors and the same distance fade as a PC player.

The tier comes from the player's graphics slider (1-3 Low, 4-7 Medium, 8-10 High). On
Automatic, phones and tablets start on Medium and everything else on High. If the frame rate
stays under 40 FPS for 6 seconds, the game steps down a tier.

`Lighting.PrioritizeLightingQuality` is off outdoors, so when a device has to cut quality it keeps
view distance and gives up close shadow detail: in a battle royale, seeing someone far away
matters more. Inside an interior zone on High, Ultra and Cinematic the zone profile turns it on
(close-up shadows matter more in a hall).

### Shadow budget caps

The engine flickers once more than about 16 lights cast shadows (community reports, not
documented), so `ShadowLights` is capped at 12 on every tier: Cinematic 12, Ultra 12, High 10,
Medium 5, Low 0 (`GraphicsQuality.luau`, enforced by `ShadowBudget.luau`).

## Lookdev area

Turn around after spawning: it is behind you and to the right, next to the firing range
(around x = 190, z = -110). It used to stand inside the firing range lane and was moved
out of it on 2026-12-13.

- **Reference spheres:** white, 18% grey, black, chrome, glass. The grey ball should show a
  warm lit side and a cooler, still-readable shadow side. Black should not disappear.
- **Material board:** one block per built-in material we plan to use.
- **Shelter:** a room with a roof, door gap, window and a warm lamp, for interior light.
- **Cover props:** container, crates and a supply box with a neon strip (the only thing that
  should bloom).
- **Readability dummies:** player-sized figures at 25 to 400 studs from the orange plate,
  plus one in a doorway, one indoors and one behind cover.
- **Distant cliffs:** big rock pillars far away to show the haze layering.

## Rules for other systems

- **Per-player effects** (damage flash, low-health desaturation, ADS blur, menu blur) go
  under `workspace.CurrentCamera`, not under `Lighting`. `LightingApplier` removes any Sky,
  Atmosphere or post effect in `Lighting` whose name doesn't start with `Driftline`.
- **Bright things** should use `Neon` material or a light; bloom's threshold is set so lit
  walls don't glow.
- **Characters** should be more saturated than the environment so they separate from it.

## Custom textures later

Roblox doesn't let scripts set texture maps on `SurfaceAppearance` or `MaterialVariant` at
runtime, so textured materials will come in as assets (meshes with SurfaceAppearance from
Blender, or MaterialVariants in `MaterialService`) once we have original texture art
uploaded. The lookdev area uses Roblox's built-in materials, which are already PBR.

## Sci-fi interiors (Coil Station)

`src/server/Interior/SciFiKit.luau` is a modular kit for clean sci-fi industrial interiors
(wall panels with a red base band and blue light strips, tiled floors, coffered ceilings with
light fixtures, ribbed blue ducts, pipes, cables, glowing energy coils, door frames with orange
trim, hazard plates, consoles, crates, railings, vents). `Interior/CoilStation.luau` uses it
for one interior POI: a power hall with three coils, a catwalk, and a control room.

The style rules: chunky shapes with lots of medium detail, a cool white/steel/navy palette lit
mostly blue-white, and a few warm orange/red accents so they pop. Neon strips and coils are
the visible lamps; each has a real light next to it so bloom and lighting agree. Only every
third wall strip has a real light, to keep the light count reasonable.

Step on the blue **TO COIL STATION** pad behind the spawn to go there.

## Rendering foundation (overhaul phase 2)

- **Frontier** is the new default preset (`LightingPresets.luau`). Compared with Canyon it lowers
  the sky fill (OutdoorAmbient, EnvironmentDiffuseScale) and raises contrast, so lit and shaded
  faces separate clearly instead of reading flat and pastel. Exposure sits just under 0 so white
  panels keep their shape. Global light stays neutral; color comes from local lights.
  It also adds a cloud layer (`Clouds` under Terrain).
- **Lighting zones**: an invisible box tagged `DriftlineLightingZone` with a `Profile` attribute
  (`Interior`, `BrightInterior`, see `LightingZones.luau`). While the camera is inside, the client
  blends exposure, ambient, sky light, bloom and grade to the interior profile over 0.6 s
  (`src/client/Rendering/ZoneLighting.luau`). Only that module touches those properties after the
  preset is applied, so nothing fights over Lighting.
  Interior profiles are dark on purpose (ambient ~(12-18), exposure -0.25 to -0.35, bloom threshold
  1.55-1.7) so the few motivated lights make pools with dark gaps (`docs/specs/visual-art-pass.md`
  section 6). Profiles may also set `PrioritizeLightingQuality` and an optional `Atmosphere`
  (ReactorHall hall haze, experimental: set it to nil if doorways look wrong).
- **Graphics presets**: Low, Medium, High, Ultra and Cinematic (`GraphicsQuality.luau`). They
  scale only Driftline's own extras: bloom and sun rays, particle counts of combat effects, the
  cloud layer, and decorative parts tagged `DriftlineDecor` (hidden on Low). Cinematic adds a
  slightly stronger grade for screenshots. Roblox's own renderer settings are untouched; the
  player's graphics slider picks the starting preset. `[` cycles presets in Play mode.
- Combat information (muzzle flash, tracers, hit sparks on players, shields) is the same on
  every preset.

## Benchmark interior and review renders (PR 25)

Coil Station now has an entry corridor (ceiling 10 vs the hall's 24), sliding doors on every
opening, a hero reactor at the front of the hall and observation windows from the control
room. Door leaves are visual only (`CanCollide` and `CanQuery` off), so a door can never block
movement, abilities or bullets; the server opens them when a player is within 14 studs
(`SciFiKit.runDoors`, started from `InteriorPoi.server.luau`).

Review renders without Studio:

    tools/luau-smoke/runner/target/release/luaurun tools/luau-smoke/dump_interior.luau > /tmp/interior.tsv
    python tools/blender/render_interior.py /tmp/interior.tsv docs/renders/coil_station --fast

The renders use the library materials as they look after the material import (step B) and
Cycles lighting, so they show layout and material read, not exact Roblox brightness or bloom.
Latest set: `docs/renders/coil_station/`.

Graphics presets can be picked in the settings menu (P): `GraphicsQuality.SupportsPlayerChoice`
is on, the menu writes the player attribute `DL_GraphicsQuality` ("Auto" or a preset name) and
`Graphics.client` applies it. "Auto" goes back to the device-based pick and the fps watchdog.

## Mesh props and per-area light (PR 39, PR 43)

`tools/blender/build_props.py` builds Reactor, Crate, Console, DoorFrame (10 x 11 openings
only), LightFixture, Vent, and for Tidewall PumpHousing (28 x 8 only), SluiceGateWide/Narrow (21 / 11 wide),
HoistDrum, ValveWheel and PipeElbow45 (WorldKit builders) with one baked PBR set each; `PropLibrary` swaps them in when they
are imported into `ReplicatedStorage.DriftlineAssets.Props` (ASSET_IMPORT step F). The Part
version stays as invisible collision and keeps its lights; `options.keep` names parts the swap
leaves alone (the pump's animated status light). The Coil Station uses three lighting
zone profiles (`Corridor`, `ReactorHall`, `ControlRoom` in `LightingZones.luau`) so bloom suits
each space; other areas can keep using `Interior` / `BrightInterior` or add their own profile.

## Coil Station light rig (visual art pass T2)

The station is lit by about 22 placed lights instead of a lamp grid (before: 62 lights, 32 casting
shadows; now 32 lights including 10 tiny screen and door-status lights, 7 casting shadows). The
kit gained `SciFiKit.LightColors`, `SciFiKit.lamp` (bare point/spot light), spot fixtures
(`lightFixture` options `kind = "Spot"`), explicit ceiling placement (`ceiling` option
`fixtures`), and wall options `stripLights`, `stripEvery`, `stripHeight`. Defaults are unchanged,
so the other locations build exactly as before. `tools/luau-smoke/count_lights.luau` lists every
light and the smoke test asserts the budget (<= 44 lights, <= 9 shadowed).

### Live tuning (Studio only)

Rooms are independent: each light belongs to one room (Corridor, Hall, ControlRoom, Energy) and each zone profile is its own table, so tuning one cannot move another (except by light physically spilling through the glass).

- Lights: set a Workspace attribute `DL_Gain_<Room>` (number, default 1) from the server side while playing. It scales that room's lights from their built brightness (`src/server/Interior/Tuning.luau`).
- Zone profiles: set `DL_Zone_<Profile>_<Field>` on Workspace (client). Fields: `ExposureOffset`, `EnvironmentDiffuseScale`, `Contrast`, `Saturation` (numbers), `Ambient` (Color3). Profiles: `Corridor`, `ReactorHall`, `ControlRoom`, `Interior`. Applies immediately while the camera is in that zone.
- Measure with the photo shots, then bake the final numbers into `CoilStation.luau` (`GAIN`, `ENERGY_GAIN`, fixture values) and `LightingZones.luau`.
