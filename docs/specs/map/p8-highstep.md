# P8 Highstep

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/Highstep.luau`, registry name `"Highstep"` |
| Centre (local studs) | x -1650, z -250 (world (-1650, 20, 8750)) |
| Ground (pad) y | 20 |
| Radius | 200 |
| Class / loot tier | Medium / Mid |
| Organisation | Residential district (Authority-era social housing, corporate-era repairs) |
| End zone | #34 local (-110, 0) on the top plaza |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-1650, 30, 8750))` (bottom terrace); top plaza: `CFrame.new(-1760, 100, 8750)` |

## 1. Concept and feel

A district of terraced houses climbing a hillside in five steps toward the western uplands. Streets on each terrace, public stairways between them, rooftop fights and alleys. The map's only residential area.

## 2. Landmark

Water tower on the top terrace (tank on 4 legs, top at world 152, MHA teal band), a gallery at world 120 around the legs.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Terraces 1-5** | Local x bands (east → west): T1 105..175 at world 20, T2 35..105 at 38, T3 -35..35 at 56, T4 -105..-35 at 74, T5 -175..-105 at 92; each 360 long (z -180..180); terrace faces 18 high (climbable) with concrete retaining walls (Parts) | Along every street | Public stairways (35°, 8 wide) at z -150, 0 and 150 on every face; you can also climb the faces | Layered: you shoot up or down terraces |
| **Terraced houses** | Rows on each terrace facing east, 2 floors (24) + flat roofs with parapets; units 14 wide with door, back door and 2 windows per floor (sill 3.5, vaultable); every third unit open inside | Doors and windows | Internal stair per open unit; roofs connect along a row (gaps ≤ 4 to jump) | Close inside, mid on roofs |
| **Top plaza** | On T5: open plaza around the water tower, kiosk, benches, a bus shelter | Stairways | Vertical zipline `Highstep.Tower` to the gallery at 120 | Keep end-zone #34 at local (-110, 0) free of roofs for 40 |
| **Corner shop and clinic** | On T3 centre: two larger 2-floor buildings with interiors | Doors front and back | Internal ramps | Close |
| **Funicular** | An inclined cable from T1 (local (160, 24, -40)) to T5 (local (-150, 100, -40)), a regular zipline `Highstep.Funicular` (two anchors) | Ends | — | Fast up/down the hill |

## 4. High point and routes

T5 rooftops and the water tower gallery (120): routes 1) stairways, 2) climbing the faces, 3) funicular, 4) tower zipline. Hidden from it: house interiors, streets on T1-T2 behind the rows.

## 5. Ziplines

`Highstep.Tower` (vertical, plaza → gallery 120), `Highstep.Funicular` (inclined). Long zipline **Z4** starts on the water tower gallery (world (-1760, 120, -200)) and runs to Cinder Yard; check its clearance over the T3 roofs (≥ 10).

## 6. Loot and gameplay markers

Medium/Mid: 30-40 floor (mostly inside open units and on roofs), 4-5 bins, 1 rack (clinic), 1 respawn beacon site (T3 street), 1 survey beacon (corner shop roof). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R2 starts at the foot (east), the freight line passes the foot to the north-east, camps C12 south and C2 east, balloon U1 far north, Z4 to Cinder Yard.

## 8. Environmental storytelling

Washing lines between houses, surge-relief donation posters, a boarded-up row with an eviction notice from a corporate landlord, kids' chalk drawings of the water tower on T2.

## Terrain notes

The terraces come from landform L7. Retaining walls are Parts on each 18-stud face so the faces read as built, not natural; leave the terrain face behind them.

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

> You are building location package **P8 Highstep** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p8-highstep.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Highstep exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Medium class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Residential district (Authority-era social housing, corporate-era repairs)).
> Run the Lune world harness on Highstep and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
