# P1 Cinder Yard

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: L. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/CinderYard.luau`, registry name `"Cinder Yard"` |
| Centre (local studs) | x -1290, z 750 (world (-1290, 8, 9750)) |
| Ground (pad) y | 8 |
| Radius | 220 |
| Class / loot tier | Major / High |
| Organisation | Corvane Power (Authority-era station, corporate-era control upgrades) |
| End zone | #30 local (90, -110) |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-1290, 20, 9750))` |

## 1. Concept and feel

A decommissioned coal-and-biomass generating station that Corvane keeps as a standby plant. Big simple masses: a long turbine hall, a tall boiler house, two hollow cooling towers and a 110-stud chimney. The west of the map's hot drop: lots of loot, many roofs, and the cooling towers make round arena fights.

## 2. Landmark

Two hyperbolic cooling towers (base radius 42, 95 high, hollow, collide) at local (-130, -60) and (-130, 70), plus the chimney (8 × 8 base tapering to 6, 110 high, red-white bands, two red beacons) at local (-10, 100). Not climbable (curved faces > 52°, chimney has no ladder).

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Turbine hall** | x -50..90, z -25..25, 36 high: ground floor with 3 turbine-generator sets (each 30 × 10 × 9, hard cover), crane rail, catwalks along both long walls at 12 and 24, cross bridge at 24, roof at 36 with walkable skylight bands | Big doors W and E (10 × 11), 2 side doors S, 1 door N into the boiler house | Two ramps to catwalk 12, stairs 12→24 at both ends, roof hatch + vertical zipline `CinderYard.HallWest` on the west gable | Close (between turbines) and mid (catwalks) |
| **Boiler house** | x -50..20, z 25..75, 4 floors (12 each), roof 48 with 3-stud parapet = **high point** | Door from the hall, doors W and N at ground | Internal switchback ramps W side, vertical zipline `CinderYard.BoilerEast` on the east face (ground → roof), conveyor gantry from the ash yard arriving at floor 3 (36) | Close interiors, long from the roof (over the ash yard and west fields) |
| **Cooling towers (×2)** | Hollow, inside floor at -2 (dry basin) with pipe headers (cover 3-6 high), 4 openings 10 × 11 between the legs | 4 leg openings each | None (open sky inside) | Round mid-range arena; grenades shine |
| **Ash yard** | x 60..180, z -160..-40, open, ash heaps (wedge parts 10-18 high, climbable), 2 dumpers, conveyor foot | Open on 3 sides | Conveyor gantry catwalk (25°, 4 wide, rails) up to boiler floor 3 | Mid range, end-zone #30 at local (90, -110): keep 40 studs free of roofs |
| **Control block** | x 20..80, z -70..-35, 2 floors; control room on floor 2 with a glass wall looking into the hall | Front door S, door N into the hall, back door E | Internal ramp; exterior stair to the roof (24 is above the climb cap) | Close |
| **Switchyard** | x -80..-10, z -150..-80: 4 transformers (hard cover), 2 gantries, fence with gaps | Gaps in the fence N, W, S | None | Mid, broken sightlines |
| **Gatehouse** | South gate at local (0, -190) on the access road; Z4 lands on a 10-stud pole here | Road | None | Small |

## 4. High point and routes

Boiler house roof (y 48 local): routes 1) internal ramps, 2) east vertical zipline, 3) conveyor gantry to floor 3 then ramps. Turbine hall roof (36) is the secondary perch. The cooling tower interiors and hall ground floor are not visible from the boiler roof.

## 5. Ziplines

`CinderYard.HallWest` (vertical, ground → hall roof), `CinderYard.BoilerEast` (vertical, ground → boiler roof), long zipline **Z4** ends at the south gate pole (local (0, 8, -190)).

## 6. Loot and gameplay markers

Major/High (full-map §7.1): 45-60 floor, 6-8 bins, 2 racks (turbine hall control gallery and boiler house top floor), 1 respawn beacon site (control block courtyard), 1 ring console site (control room), 1 survey beacon site (switchyard). Vault: none. Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

Road R3 leaves from the north-east (local (110, 150)); camp C1 to the north-west, C2 to the south-east; balloon U1 to the north; Highstep via Z4 to the south.

## 8. Environmental storytelling

Standby notice on the gate ("Station on reserve, call Corvane dispatch"), one turbine opened for maintenance with its casing on the floor, coal residue streaks down the conveyor, a 2050s Authority plaque beside a 2070s corporate control-room refit with clean white panels.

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

> You are building location package **P1 Cinder Yard** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p1-cinder-yard.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Cinder Yard exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Major class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Corvane Power (Authority-era station, corporate-era control upgrades)).
> Run the Lune world harness on Cinder Yard and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
