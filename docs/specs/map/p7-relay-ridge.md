# P7 Relay Ridge

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/RelayRidge.luau`, registry name `"Relay Ridge"` |
| Centre (local studs) | x 1070, z -1290 (world (1070, 20, 7710)) |
| Ground (pad) y | 20 |
| Radius | 160 |
| Class / loot tier | Minor / Low |
| Organisation | Coast Guard Directorate |
| End zone | #4 local (90, 80) on the shoulder |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1070, 125, 7710))` |

## 1. Concept and feel

A Coast Guard relay and radar station on the hill summit in the south-east. Little loot, but the best view on the east side and a fast zipline exit north. A place squads pass through or hold late in the game.

## 2. Landmark

160-stud lattice relay mast (red-white, red beacons at 60, 120, 160) on the summit, with a radar dome (r 10) on the operations bunker.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Summit plateau** | World y 110 (local 90), radius 70: mast base, bunker, generator shed, antenna farm (thin masts, no collision above 6) | Service road (R4b), climb the cliff bands | — | Long-range in all directions; small cover |
| **Operations bunker** | 2 floors, half dug into the summit: lower floor at world 98, upper at 110 with the radar dome on the roof (122) | Door from the road side, door from the antenna farm, internal stair | Internal ramp; roof via exterior stair = **high point** (122, parapet 3) | Close inside |
| **Mast platform** | Platform at world 122 around the mast (P0-B long zipline Z1 starts here) | From the bunker roof via a 6-wide bridge | — | Exposed |
| **Service road R4b** | Switchbacks from the hill foot (1000, -1330) up to the summit, ≤ 15° grade, 12 wide; **add it to `MapLayout.Roads`** (P0-A road logic paints it) with explicit waypoints you design | Hill foot | — | Exposed approach |
| **Cliff bands** | 10-stud bands at world 50 and 85 (climbable) | Anywhere | Climb | Cover for attackers |
| **North-east shoulder** | Keep end-zone #4 at world (1160, -1210) (local (90, 80)) on open slope: no buildings within 40 | — | — | Open |

## 4. High point and routes

Bunker roof (122) and mast platform: routes 1) bunker internal ramp + exterior stair, 2) climbing the cliff bands then the plateau edge, 3) the service road. Hidden from it: bunker interior, the steep slopes right under the cliff bands.

## 5. Ziplines

Long zipline **Z1** starts on the mast platform (world (1040, 122, -1260)) and runs north to Gale Row. Add one short vertical zipline `RelayRidge.Bunker` (plateau → bunker roof).

## 6. Loot and gameplay markers

Minor/Low: 14-20 floor, 2-3 bins, 1 respawn beacon site (plateau), 0-1 survey beacon (bunker upper floor). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R4 ends at the hill foot, R1 passes to the east, Ferrous Quay north-east, camp C6 west, field end-zones #12 and #18.

## 8. Environmental storytelling

Weather log on the bunker wall, a crashed drone tangled in the antenna farm, Coast Guard stencils, a generator with a fuel can beside it.

## Terrain voids

The bunker's lower floor is dug into the summit: add its box to `MapLayout.TerrainVoids` (see P4 for how voids work).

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

> You are building location package **P7 Relay Ridge** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p7-relay-ridge.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Relay Ridge exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Minor class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Coast Guard Directorate).
> Run the Lune world harness on Relay Ridge and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
