# P10 Headwater

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/Headwater.luau`, registry name `"Headwater"` |
| Centre (local studs) | x -1150, z 1750 (world (-1150, 6, 10750)) |
| Ground (pad) y | 6 |
| Radius | 160 |
| Class / loot tier | Minor / Low |
| Organisation | Corvane Power (dam operator) and the Meridian Hydraulic Authority |
| End zone | none (gorge); nearest #14 |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-1150, 36, 10750))` |

## 1. Concept and feel

Where the river comes out of the northern gorge below the dam: an intake gate house straddling the river, penstock pipes along the gorge wall, a small turbine shed and a bunkhouse. A quiet corner with one choke (the gate house deck) and a way north-west that nobody else has.

## 2. Landmark

Intake gate house spanning the river on piers, deck at local 24 (world 30), with three gate hoists on top (to world 46) and a Corvane orange band.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Gate house (B1)** | 3 levels: river level gallery at world 0 (walkway over the water), machinery floor at 18, deck at 30 with the hoists; 60 long across the river, 16 wide | Both banks at the deck (ramps from the gorge floor), gallery doors at both ends | Internal ramps; vertical zipline `Headwater.Hoist` on the east pier | Choke; **high point** = hoist roofs (46, parapet) |
| **Penstocks** | Two pipes (d 8) along the west gorge wall from the north edge down to the turbine shed; walkable on top with a catwalk rail | Climb at the low end | — | Exposed path |
| **Turbine shed** | West bank, 1 tall floor (16), 1 turbine (cover), control corner | 2 doors | Roof 16 climbable | Close |
| **Bunkhouse** | East bank, 1 floor, kitchen and bunks | 2 doors | Roof climbable | Close |
| **Gorge floor** | Both banks at world ~6, rocks and fallen trees (cover), river 50 wide (wade) | — | Gorge walls 40° (walkable) | Mid |

## 4. High point and routes

Hoist roofs (46): routes 1) gate house internal ramps, 2) east pier zipline. Hidden: gallery, sheds.

## 5. Ziplines

`Headwater.Hoist` (vertical).

## 6. Loot and gameplay markers

Minor/Low: 14-20 floor, 2-3 bins, 1 respawn beacon site (east bank), 0-1 survey beacon. Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R6 starts on the east bank toward the Observatory, R3 starts south toward Cinder Yard (west bank), camp C10 east, balloon U1 south-west.

## 8. Environmental storytelling

Dam release schedule on a board, debris caught on the intake screens, a high-water mark painted on the gate house pier, a fishing rod left on the gallery.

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

> You are building location package **P10 Headwater** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p10-headwater.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Headwater exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Minor class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Corvane Power (dam operator) and the Meridian Hydraulic Authority).
> Run the Lune world harness on Headwater and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
