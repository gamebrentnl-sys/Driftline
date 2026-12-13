# P9 Gannet Point

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/GannetPoint.luau`, registry name `"Gannet Point"` |
| Centre (local studs) | x 1500, z 1850 (world (1500, 30, 10850)) |
| Ground (pad) y | 30 |
| Radius | 170 |
| Class / loot tier | Medium / Mid |
| Organisation | Coast Guard Directorate |
| End zone | none inside; #7 just outside the west gate |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1500, 40, 10850))` |

## 1. Concept and feel

A Coast Guard forward operations post on the north-east headland: a walled compound with a signal tower, barracks, a half-buried command bunker and a helipad, on a cliff above the beach. A strong defensive position with limited ways in.

## 2. Landmark

Signal tower: square 20 × 20 concrete tower, 70 high (5 floors of 12 + lantern room), a rotating lamp (DriftlineSpin) and a radar arm.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Perimeter wall** | Barrier wall 6 high (climbable), 2 gates (W toward R1, S toward Tidewall), 2 breaches (rubble ramps) N and E | Gates and breaches; climb anywhere | — | Wall is cover for both sides |
| **Signal tower** | 5 floors with switchback ramps, windows per floor, lantern room at 60 with a 3-stud parapet = **high point** | Ground door, a footbridge from the command bunker roof to floor 2 | Internal ramps; vertical zipline `GannetPoint.Tower` outside the north face | Long over the headland and the beach |
| **Barracks (×2)** | 1 floor each (12), bunks and lockers (cover), flat roofs | 2 doors each | Roofs climbable (12) | Close |
| **Command bunker** | Half-buried, roof at ground + 6 (walkable, sandbags), 2 rooms + ops room with map table and screens | Ramp down at both ends | Roof from the ground | Close |
| **Helipad** | Open pad 40 × 40 with landing lights, a parked utility vehicle | Open | — | Open; risky |
| **Garage** | Vehicle shed 1 tall floor (14) with a mezzanine | Roller doors, side door | Ramp to the mezzanine | Close |
| **Cliff path** | Stairs from the east breach down the 30-stud cliff to the beach, plus a zipline `GannetPoint.Cliff` from the clifftop to the beach | — | — | Escape route |

## 4. High point and routes

Tower lantern room (60): routes 1) internal ramps, 2) zipline on the north face, 3) footbridge from the bunker roof to floor 2. Hidden: barracks interiors, bunker, garage.

## 5. Ziplines

`GannetPoint.Tower` (vertical), `GannetPoint.Cliff` (clifftop → beach).

## 6. Loot and gameplay markers

Medium/Mid: 30-40 floor, 4-5 bins, 1 rack (bunker ops room), 1 respawn beacon site (helipad edge), 1 ring console site (bunker), 1 survey beacon (tower floor 3). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R1 starts at the west gate, camp C3 south, end-zones #7 (landward) and #16 (north-east field), the beach north of the inlet.

## 8. Environmental storytelling

Storm shutters half closed, a sign-in board with names crossed out, a rescue boat on a trailer, a map table with surge rescue sectors.

## Terrain voids

The command bunker is half-buried: add its interior box to `MapLayout.TerrainVoids`.

## 9. Acceptance criteria

Common criteria in `locations-common.md` §3, plus:
1. Every space in §3 exists with the listed ways in/out and vertical links.
2. The high point is reachable by every route in §4, and has a 3-stud parapet.
3. Ziplines in §5 exist as anchor pairs with the exact `ZiplinePair` names (long-line ends
   at the listed world positions ± 2 studs).
4. Marker counts match §6.
5. Probes cover every door, ramp, stair, catwalk, bridge and zipline foot (≥ 8 probes).

## 10. Studio test plan

`locations-common.md` §4, teleporting with the line in the key table above.

## 11. Build prompt (paste into a builder thread)

> You are building location package **P9 Gannet Point** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p9-gannet-point.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Gannet Point exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Medium class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Coast Guard Directorate).
> Run the Lune world harness on Gannet Point and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
