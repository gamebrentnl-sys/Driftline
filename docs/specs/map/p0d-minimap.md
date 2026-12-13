# P0-D Minimap terrain layer

Parent spec: `docs/specs/full-map.md` (§10.7, §11.1). Package size: S. Builder: Sonnet
(HUD). Depends on: P0-A (MapHeight, MapLayout, north fix).

## 1. Goal

With terrain, the minimap (which draws Parts) shows an empty square. Draw a proper map:
terrain shaded by height with hill shading, water in blue, roads, the rail line, location
names, and the built parts on top, as cheaply as today (built once, then only moved).

## 2. Scope

1. `src/client/Hud/MapImage.luau`: builds the base layer once per session from
   `MapHeight.sample` on a grid over the 4,286-stud square:
   - **Preferred:** an `EditableImage` 512 × 512 (`AssetService:CreateEditableImage`),
     filled with `WritePixelsBuffer`, shown in the minimap's ImageLabel via
     `ImageContent = Content.fromObject(image)`; once filled, convert it with
     `AssetService:CreateDataModelContentAsync` if available and destroy the editable
     image to free client memory (Roblox EditableImage docs).
   - **Fallback** (EditableImage unavailable: the game setting "Enable Mesh / Image APIs"
     is off, or the memory budget refuses): a 64 × 64 grid of Frames coloured the same way.
   - Fill over several frames (≤ 4 ms per frame) so joining doesn't hitch.
2. Colours: height ramp from low (60, 78, 64) to high (196, 204, 188); water (52, 84, 92);
   roads (40, 42, 46) 2 px; rail (120, 110, 96) dashed; simple hill shading
   (light from the north-west: shade = dot(normal, (-0.5, 0.7, 0.5))). Location pads a
   little lighter.
3. `Minimap.luau`: base layer under the existing part footprints; parts are still drawn
   from `DriftlineArena` (persistent silhouettes). Labels from `MapLayout.Locations` (they
   already come from `DriftlinePoi` attributes; keep one source, prefer attributes).
4. Ring, ship path, squad markers unchanged, using the +Z = north mapping from P0-A.
5. The person must turn on Game Settings → Security → "Enable Mesh / Image APIs" for the
   EditableImage path in a published game; say this in the PR.

## 3. Acceptance criteria

1. CI green (static analysis, HUD tests).
2. Studio: the minimap shows the river, canal, inlet, the Shelf ridge, roads and all 15
   names in the right places (Old Observatory up/north of Glasshouse).
3. Joining causes no single frame over 16 ms from the minimap (MicroProfiler).
4. Fallback path tested by forcing it (a `HudConfig.Minimap.ForceFrameFallback` flag).

## 4. Build prompt

> You are building package **P0-D Minimap terrain layer** for Driftline (repo
> gamebrentnl-sys/Driftline). Read `docs/specs/full-map.md` §10.7 and §11.1 and your spec
> `docs/specs/map/p0d-minimap.md`, then `src/client/Hud/Minimap.luau`, `Locations.luau`,
> `HudStyle.luau`, `src/shared/Hud/HudConfig.luau`, and `src/shared/Map/MapHeight.luau` /
> `MapLayout.luau`. Build §2 exactly, with the EditableImage path and the Frame fallback.
> Keep the per-frame cost as low as today. List deviations in the PR, add a Studio test
> plan (what to look at on the minimap, and the setting the person must enable), and report
> the PR link back.
