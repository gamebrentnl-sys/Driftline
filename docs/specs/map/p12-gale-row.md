# P12 Gale Row

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/GaleRow.luau`, registry name `"Gale Row"` |
| Centre (local studs) | x 1000, z -250 (world (1000, 24, 8750)) |
| Ground (pad) y | 24 |
| Radius | 150 |
| Class / loot tier | Minor / Low |
| Organisation | Corvane Power (wind) |
| End zone | #5 and #6 on the plateau, outside the yard |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1000, 34, 8750))` |

## 1. Concept and feel

A wind farm service yard on the rolling plateau between Glasshouse and the coast, with a small rail halt. Turning turbines are visible from everywhere; giant blades on stands make long cover. A crossroads that squads rotate through.

## 2. Landmark

Four wind turbines (tower 110 + rotor radius 40, nacelle not accessible), rotors turning (DriftlineSpin), red nacelle lights.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Service building** | 2 floors (24) with a control room and stores, roof with parapet | 3 doors | Internal ramp; exterior stair | Close; **high point** = roof (24 + parapet) |
| **Blade yard** | 3 spare blades (55 long, 4-6 high) on stands, a nacelle on a transport frame (cover) | Open | Climb the nacelle frame (8) | Mid, long cover lines |
| **Turbine bases (×4)** | Tower bases with a door to a small ground room (close) | Doors | — | Small |
| **Rail halt** | The freight line passes the yard at grade: a short platform with a shelter and a signal | Platform ramps | — | Mid along the line |
| **Substation kiosk** | Small fenced transformer | — | — | Cover |

## 4. High point and routes

Service building roof: routes 1) internal ramp, 2) exterior stair, 3) vertical zipline `GaleRow.Service`. Hidden: building interior, the far side of the blades.

## 5. Ziplines

`GaleRow.Service` (vertical). Long zipline **Z1** from Relay Ridge ends south of the yard (world (980, 30, -430)).

## 6. Loot and gameplay markers

Minor/Low: 14-20 floor, 2-3 bins, 1 respawn beacon site (rail halt). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R2 passes, the freight line passes, Ferrous Quay south-east, Glasshouse west, end-zones #5 and #6 on the plateau.

## 8. Environmental storytelling

A blade with storm damage tagged for return, wind speed board showing a cut-out warning, Corvane maintenance van with its doors open.

## 9. Acceptance criteria

Common criteria in `locations-common.md` §3, plus:
1. Every space in §3 exists with the listed ways in/out and vertical links.
2. The high point is reachable by every route in §4, and has a 3-stud parapet.
3. Ziplines in §5 exist as anchor pairs with the exact `ZiplinePair` names (long-line ends
   at the listed world positions ± 2 studs).
4. Marker counts match §6.
5. Probes cover every door, ramp, stair, catwalk, bridge and zipline foot (≥ 5 probes).

## 10. Studio test plan

`locations-common.md` §4, teleporting with the line in the key table above.

## 11. Build prompt (paste into a builder thread)

> You are building location package **P12 Gale Row** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p12-gale-row.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Gale Row exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Minor class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Corvane Power (wind)).
> Run the Lune world harness on Gale Row and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
