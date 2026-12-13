# P5 Saltworks

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/Saltworks.luau`, registry name `"Saltworks"` |
| Centre (local studs) | x -1180, z -1070 (world (-1180, 4, 7930)) |
| Ground (pad) y | 4 |
| Radius | 200 |
| Class / loot tier | Medium / Mid |
| Organisation | Sallow salt cooperative (Authority-era plant), Corvane power supply |
| End zone | #31 local (130, -90) |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-1180, 14, 7930))` |

## 1. Concept and feel

A salt plant on a flat basin: white evaporation pools, a two-floor processing hall, an office, a warehouse, three silos linked by a pipe rack and a 140-stud smokestack. The map slice already has a blockout of this exact place (`src/server/MapSlice/Pois.luau`): port its layout to WorldKit quality instead of inventing a new one, then apply the rules below.

## 2. Landmark

140-stud smokestack (from the map slice design) and the three silos (30 high) with the pipe rack.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Processing hall** | 2 floors (24), 90 × 45; brine vats, conveyors, crystallisers as hard cover | 4 doors (N, S, E, W) | Internal ramp, exterior stair to the roof | Close |
| **Silos and pipe rack** | 3 silos (r 8, 30 high) with a catwalk ring at 18 and a pipe rack at 16 linking them to the hall roof | Ground between silos | Ladder-ramp to the catwalk; vertical zipline `Saltworks.Silo2` to the top of the middle silo (30) = **high point** (parapet 3) | Long from the silo tops |
| **Evaporation pools** | East half: 6 pools (30 × 30), white Salt material floor 1 below the walkways, walls 1.5 high; 4-stud walkways between | Open | None | Open, mid; end-zone #31 at local (130, -90): keep 40 studs free of roofs |
| **Office** | 1 floor + roof deck, near the gate | 2 doors | Roof via exterior stair | Close |
| **Warehouse** | 1 tall floor (16) with bagged-salt stacks (cover) and a loading dock | Roller door, side door | Mezzanine at 8 via ramp | Close/mid |
| **Brine tanks** | Two tanks (14 high, climbable) by the pools | — | Climbable | Mid cover |

## 4. High point and routes

Middle silo top (30): routes 1) vertical zipline, 2) pipe rack from the hall roof to the silo catwalk (18) then a ladder-ramp. Hidden from it: hall interior, warehouse, office.

## 5. Ziplines

`Saltworks.Silo2` (vertical). The smokestack is not climbable.

## 6. Loot and gameplay markers

Medium/Mid: 30-40 floor, 4-5 bins, 1 rack (hall upper floor), 1 respawn beacon site (office), 1 ring console site (office), 1 survey beacon site (silo catwalk). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R4 to the east (Basalt Cut), camp C7 south-west, C12 north-west, balloon U5 to the east, the open field toward the Shelf (end-zone #8).

## 8. Environmental storytelling

Salt crust on everything, a harvest schedule board, a pool drained for repair with a parked excavator, Corvane power cabinet with a load-shedding notice.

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

> You are building location package **P5 Saltworks** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p5-saltworks.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Saltworks exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Medium class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Sallow salt cooperative (Authority-era plant), Corvane power supply).
> Run the Lune world harness on Saltworks and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
