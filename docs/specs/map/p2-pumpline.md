# P2 Pumpline

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/Pumpline.luau`, registry name `"Pumpline"` |
| Centre (local studs) | x 430, z 430 (world (430, 0, 9430)) |
| Ground (pad) y | 0 |
| Radius | 170 |
| Class / loot tier | Medium / Mid |
| Organisation | Meridian Hydraulic Authority |
| End zone | none inside (water); nearest end zones #23 and #24 outside |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(430, 12, 9430))` |

## 1. Concept and feel

The place where the river is caught and turned into the flood canal: a lock, a weir, a pump house and the lock gantry, all board-marked concrete and teal steel. It sits on the map's central water crossing, so it is a choke point between the south (Glasshouse) and the north (Copperline, Observatory).

## 2. Landmark

Lock gantry: a teal steel portal spanning the lock chamber (legs 40 apart, deck at 30) with two winch houses on top (30 → 42), MHA lettering, sweeping beacons.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Lock chamber** | Along the canal leg (local direction north-east), 120 long, 30 wide, walls 10 high, floor at the canal bed (-8.5), water -6 inside (2.5 deep); two gates with walkway tops at 1.5 (B4 footway) | Walkways over both gates; ladders (6 per side) in the walls | Walk the chamber floor (covered from the sides, exposed from above) | Mid, deadly from above |
| **Road bridge (B4)** | R5 crosses north-south over the channel at the centre, 24 wide, deck 4, parapets 3 | Road both ends | None | Exposed crossing, the choke |
| **Weir and screen house** | On the river leg (local west/north-west): stepped concrete weir with a walkway at 2, screen house (1 floor) on the south bank | Walkway, screen house doors | None | Close/mid |
| **Pump house** | South-east bank, 80 × 40, 2 floors (24), three big pumps (hard cover), control gallery at 12 overlooking the pumps | Roller door W, doors S and E | Internal ramp; roof 24 via exterior stair | Close |
| **Lock-keeper offices** | North bank, 2 blocks of 1 floor, connected by a covered walkway | Front and back doors | Roof 12 climbable | Close |
| **Lock gantry** | Legs with internal stair towers (switchback ramps), deck at 30 spanning the chamber, winch houses on top | Stair towers in both legs | Vertical zipline `Pumpline.GantryNorth` on the north leg = second route | Long-range perch over the whole complex: **high point** |
| **Rail viaduct** | The freight line crosses the south side of the site (local z ≈ -60) at deck 22, with an access stair down to the pump house yard | Stair | Stair | Long sightline along the line |

## 4. High point and routes

Gantry deck (30) and winch house roofs (42): routes 1) north leg stair tower, 2) south leg stair tower, 3) vertical zipline on the north leg. The pump house interior, the lock chamber floor near the walls and the offices are hidden from it.

## 5. Ziplines

`Pumpline.GantryNorth` (vertical). No long zipline ends here.

## 6. Loot and gameplay markers

Medium/Mid: 30-40 floor, 4-5 bins, 1 rack (gantry winch house), 1 respawn beacon site (offices), 0-1 ring console, 1 survey beacon site (pump house gallery). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R5 (south to Glasshouse, north into the river/canal wedge), the freight line (west to Low Line, south-east to Gale Row), canal road along the east bank, footbridge B5 further north-east, camp C9 to the north-west, balloon U6 to the south-west.

## 8. Environmental storytelling

Surge markers painted on the lock walls (same years as Tidewall: '71 and '84), a stuck gate with a fault tag, sandbags along the north bank where the river overtopped, a pump with its motor lifted out on the gantry hook.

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

> You are building location package **P2 Pumpline** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p2-pumpline.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Pumpline exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Medium class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Meridian Hydraulic Authority).
> Run the Lune world harness on Pumpline and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
