# Shared rules for location packages P1-P12

Every location builder reads this file, `docs/specs/full-map.md` and their own
`p<N>-<name>.md`. The per-location file wins where it is more specific.

## 1. How a location plugs in

- One module `src/server/World/<ModuleName>.luau`, registered in
  `src/server/World/init.luau` under the location's exact display name (one line; rebase on
  main before merging, other builders add lines too).
- API (same as Tidewall/Glasshouse/Observatory, plus the 4th argument from P0-A):
  `Name`, `Radius`, `build(structure, detail, origin, streamedStructure)`, `probes`.
  - `origin` = `CFrame.new(MapLayout.toWorld(x, groundY, z))`. Local frame: +X east,
    +Z north, y 0 = the location's ground (pad) height.
  - `structure` = the area folder in the **persistent** arena model: put only the
    **silhouette** here (landmark and the big outer masses, within the part budget for
    silhouettes in full-map §10.3).
  - `streamedStructure` = `Workspace.DriftlineWorldStructure` (streams): all other
    colliding parts. Make one Model per location inside it named after the location and set
    `LevelOfDetail = SLIM` on it unless it contains animated parts (keep animated parts in a
    separate child model with SLIM off).
  - `detail` = `Workspace.DriftlineWorldDetail` (streams): non-colliding detail.
- Use `WorldKit` (exterior kit), `SciFiKit`/`MapSlice/Kit` measurements and
  `LightingZones` like the built locations do. Read `src/server/World/Tidewall.luau` first:
  it is the reference for structure, naming and comments.
- Markers via `src/server/Map/Markers.luau` (P0-E): loot spots, beacon/console sites.
- Ziplines via anchor pairs (P0-B §5): two Attachments named `ZiplineAnchor` with the same
  `ZiplinePair` attribute. If P0-B is not merged yet, still place the anchors.
- Animated things (fans, rotors, beacons, screens, doors) use the existing client tags
  (`DriftlineSpin`, `DriftlineBeacon`, `DriftlinePulse`, `DriftlineAutoDoor`,
  `DriftlineScreen`) from `src/client/World/WorldAnimation.client.luau`.
- Audio: set `DriftlinePoi` ambience hooks the way Tidewall does
  (`DriftlineAudioSource` + `Cue` attributes on machinery models).
- Update `docs/WORLD.md`: add a section for the location (room table in the same columns
  as Tidewall's) and set its status row to "Built".

## 2. Rules (checked in review)

1. Kit: floor 12, door 6 × 8 (big 10 × 11), window sill 3.5, parapet 3, ramps ≤ 35°,
   ceilings ≥ 8, containers 12/24 × 8.6 (stack 17.2).
2. Climb cap 21: anything a player should climb is ≤ 21; anything that must stop players is
   > 21 or steeper than 52°.
3. Every building with an upper floor: ≥ 2 ways up and ≥ 2 exits per floor.
4. ≥ 3 ground entrances from different directions + ≥ 1 vertical entrance per location.
5. High point: reachable by ≥ 2 routes, hard cover on top (parapet 3), and ≥ 40% of the
   location's floor area not visible from it.
6. Fight ranges: one interior close-range space, one mid-range yard, one long-range perch.
7. Open yards: cover every 55-90 studs (crates, barriers, vehicles, machinery).
8. Only big readable shapes collide; detail never collides; glass collides and casts no
   shadow.
9. Stay inside your radius except anchor pairs for long ziplines named in full-map §5.4.
10. Keep any end-zone point named in your file free of roofs for 40 studs around it.
11. Budgets: full-map §10.3 for your class. Report the counts from
    `tools/harness/world_check.luau` in the PR.
12. Original names and art only; use the organisations in `docs/WORLD.md`.
13. Validator: probes for every door, ramp, stair, catwalk, bridge and zipline foot;
    0 FAIL in Studio.

## 3. Common acceptance criteria

1. CI green (StyLua, Selene, luau-lsp, Rojo build, Lune tests).
2. `lune run tools/harness/world_check.luau <repo> <Name>` runs without errors and the
   route sweep passes; counts within budget.
3. Studio: Play → `[World] <Name> built in N s` and `<Name> validation: all routes clear`.
4. The landmark is visible from the drop ship on the Medium preset.
5. Marker counts within full-map §7.1 for the class/tier; `DriftlineShowMarkers` shows a
   sensible spread (≈ 60% indoors, 25% yards, 15% high point).
6. All entrances, the high point routes and zipline feet listed in the location file exist.
7. The greybox for this location no longer appears (World registry takes over).

## 4. Common Studio test plan

1. Play with the debug match off; teleport to the location (command bar line given in
   each file), walk every entrance, climb to the high point by both routes, ride the
   ziplines.
2. Toggle `DriftlineShowMarkers` and screenshot the marker spread.
3. View → Performance stats on High and Low at the busiest spot; note FPS and memory in the PR.
4. Fly the drop ship once and check the landmark from the air.

## 5. Build prompt template (each file has its filled version)

> You are building location package **P<N> <Name>** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p<N>-<file>.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build the location exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs), markers, storytelling and budgets. Follow every rule in
> locations-common §2. Use only original names and the art bible's organisations.
> Run the Lune world harness on your location and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan (common §4
> + your file's teleport line), the harness counts, and report the PR link and deviations back.
