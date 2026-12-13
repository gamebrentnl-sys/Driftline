# P3 Ferrous Quay

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: L. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/FerrousQuay.luau`, registry name `"Ferrous Quay"` |
| Centre (local studs) | x 1750, z -650 (world (1750, 2, 8350)) |
| Ground (pad) y | 2 |
| Radius | 220 |
| Class / loot tier | Major / High |
| Organisation | Coast freight operator (corporate era) on an Authority-era quay; customs by the Coast Guard Directorate |
| End zone | #32 local (-110, -110) |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(1750, 12, 8350))` |

## 1. Concept and feel

A rail-served container terminal on a small harbour basin at the south-east coast. A maze of container stacks with two huge portal cranes, a glass terminal office and a bonded warehouse with a locked customs cage. The east side's hot drop.

## 2. Landmark

Two portal container cranes on rails along the quay at local (110, -80) and (110, 90): legs 30 apart, 90 high, boom reaching 60 over the water, machinery house at 70, red-white boom tips, beacons.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Quay** | Along local x = 130 from z -220 to 220, deck at 0 (world y 2); harbour basin east of it (terrain water, surface -3, bed -5.5: a 5-stud drop from the quay); bollards, crane rails, 2 parked straddle carriers (cover) | Open | Ladders every 40 studs out of the water; crane legs | Long along the quay, mid across |
| **Container yard** | x -150..90, z -200..200: blocks of stacks 1-3 high (8.6 / 17.2 / 25.8), lanes 10-14 wide, stepped stacks so you can climb 1 → 2 high; 3-high stacks only from a 2-high neighbour | Lanes on all sides | Stepped stacks, a reach-stacker at the yard centre | Close in lanes, mid over the top; keep end-zone #32 at local (-110, -110) as an empty stacking bay (40-stud radius, no stacks over 8.6) |
| **Portal cranes (×2)** | Stair tower in the landward leg (switchback ramps) to a deck at 40, ladder-ramps to the machinery house at 70 | Leg stair | Vertical zipline `FerrousQuay.Crane1` and `FerrousQuay.Crane2` (ground → 70) | Long-range perch: **high point** (machinery house roof 75 with parapet) |
| **Terminal office** | x -200..-140, z 90..150, 3 floors (36), glass curtain wall, white panels, roof deck | Front W, back E, side S | Internal ramps; roof stair | Close; long from the roof over the yard |
| **Bonded warehouse** | x -110..-10, z -215..-175, 2 floors; customs cage (12 × 12, mesh walls, door) on floor 2 = Vault spot | Roller doors N (×2), door W, door E | Internal ramp, exterior stair to the roof (24) | Close |
| **Rail sidings** | Freight line descends from deck 22 to grade at local (-200, 107) and runs as 2 sidings along z ≈ 100 to buffer stops at x 100; 4 parked wagons | Open | None | Mid along the sidings |
| **Gate house** | Local (-100, 30) at the R2 end: barrier, booth, reefer plant (cover) | Road | None | Small |

## 4. High point and routes

Crane machinery houses (70-75): routes 1) leg stair, 2) vertical zipline, 3) from the 40 deck via a ladder-ramp. From a crane you cannot see into the warehouse, the office interior or the lanes between 3-high stacks.

## 5. Ziplines

`FerrousQuay.Crane1`, `FerrousQuay.Crane2` (vertical). Long zipline **Z6** starts on crane 1's landward back-reach (world (1840, 95, -560) = local (90, 93, 90)) and runs to camp C4.

## 6. Loot and gameplay markers

Major/High: 45-60 floor, 6-8 bins, 2 racks (terminal office top floor, crane 1 machinery house), Vault spot in the customs cage (LootKind Vault), 1 respawn beacon site (gate house), 1 ring console site (terminal office), 1 survey beacon (warehouse roof). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R1 coast road along the west side, R2 ends at the gate house, the freight line arrives from Gale Row (north-west), camp C5 south-west, C4 north (via Z6), balloon U4 south-west.

## 8. Environmental storytelling

Containers with original line names and codes (invent 3 shipping lines), a reefer container left humming with its door ajar, a customs seizure notice on the cage, storm lashings on the cranes, salt bloom on the quay wall.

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

> You are building location package **P3 Ferrous Quay** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p3-ferrous-quay.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Ferrous Quay exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Major class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Coast freight operator (corporate era) on an Authority-era quay; customs by the Coast Guard Directorate).
> Run the Lune world harness on Ferrous Quay and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
