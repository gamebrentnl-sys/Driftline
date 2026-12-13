# P6 Basalt Cut

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: L. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/BasaltCut.luau`, registry name `"Basalt Cut"` |
| Centre (local studs) | x -300, z -1450 (world (-300, 30, 7550)) |
| Ground (pad) y | 30 |
| Radius | 220 |
| Class / loot tier | Major / High |
| Organisation | Meridian Hydraulic Authority quarry (armour stone for the sea defences), corporate contractor plant |
| End zone | #26 local (70, -50) on the pit floor |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-300, 40, 7550))` (rim); pit floor: `CFrame.new(-230, -25, 7500)` |

## 1. Concept and feel

A terraced basalt quarry that supplied Tidewall's armour units. A pit 60 studs deep with four benches you can climb between, a haul road spiralling down, a crusher tower on stilts in the pit and a conveyor bridge to the rim. Vertical, dangerous and loot-rich; the pit floor is the rarest and nastiest end zone.

## 2. Landmark

Crusher tower on four stilts in the pit, top deck at local y 40 (world 70), with the conveyor bridge rising from it to the north rim; yellow plant, red beacons.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Pit floor** | World y -30 (local -60), radius 110, crusher feed hopper, broken armour units (cover), 2 dump trucks | Haul road, bench climbs | Crusher stilts stair | Close/mid; end-zone #26 at local (70, -50): keep 40 studs free of roofs |
| **Benches** | Rings at world -15, 0, 15 and rim 30; 25 wide; faces 15 high (climbable everywhere, ≤ 21); Basalt terrain | Anywhere along the faces | Climb face to face | Mid, layered sightlines |
| **Haul road** | Spiral ramp 16 wide at ≤ 12° from the rim (south-east) to the floor | Rim and each bench | — | Fast but exposed |
| **Crusher tower** | Stilts with an internal stair (switchback ramps) from the floor to decks at world 0, 30 and 70; crusher house on the 30 deck (enclosed, close-range) | Stair foot on the floor; deck at 30 reachable from the bench at 30 via a short catwalk | Vertical zipline `BasaltCut.Crusher` floor → 70 deck | **High point** (70 deck, parapet 3) |
| **Conveyor bridge** | Inclined truss with a 4-wide catwalk from the 70 deck down to the north rim at local (0, 260) (world y ~45 on a support tower) | Both ends | — | Exposed connector |
| **Rim buildings** | Site office (2 floors), workshop (1 tall floor with a dump truck on a lift), weighbridge hut, **blasting magazine** (small concrete bunker, steel door, Vault spot) | Doors per building | Office internal ramp | Close |

## 4. High point and routes

Crusher 70 deck: routes 1) stilt stair, 2) vertical zipline, 3) conveyor bridge from the north rim. Hidden from it: crusher house interior, rim building interiors, the bench faces directly below the rim.

## 5. Ziplines

`BasaltCut.Crusher` (vertical). Long zipline **Z5** starts on the 70 deck and runs north to camp C8.

## 6. Loot and gameplay markers

Major/High: 45-60 floor (spread across benches, floor, tower, rim), 6-8 bins, 2 racks (crusher house, site office), Vault spot in the blasting magazine, 1 respawn beacon site (rim by the office), 1 ring console site (site office), 1 survey beacon (weighbridge). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R4 runs along the north rim; Saltworks west, camp C6 east, field end-zone #13 north, balloon U5 north-west, Z5 to C8.

## 8. Environmental storytelling

Blast warning siren posts, a half-loaded dump truck, a row of finished armour units marked 'Tidewall S2', a collapse barrier on one bench with a geotech warning.

## Terrain notes

The pit and benches come from landform L8 in `MapHeight` (P0-A). If the benches don't match the numbers here, adjust L8's data in `MapLayout`, not the generator code, and report it. The blasting magazine is dug into the rim: add a `TerrainVoids` box.

## 9. Acceptance criteria

Common criteria in `locations-common.md` §3, plus:
1. Every space in §3 exists with the listed ways in/out and vertical links.
2. The high point is reachable by every route in §4, and has a 3-stud parapet.
3. Ziplines in §5 exist as anchor pairs with the exact `ZiplinePair` names (long-line ends
   at the listed world positions ± 2 studs).
4. Marker counts match §6.
5. Probes cover every door, ramp, stair, catwalk, bridge and zipline foot (≥ 12 probes).

## 10. Studio test plan

`locations-common.md` §4, teleporting with the line in the key table above.

## 11. Build prompt (paste into a builder thread)

> You are building location package **P6 Basalt Cut** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p6-basalt-cut.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Basalt Cut exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Major class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Meridian Hydraulic Authority quarry (armour stone for the sea defences), corporate contractor plant).
> Run the Lune world harness on Basalt Cut and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
