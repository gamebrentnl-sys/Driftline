# P0-E Greybox placeholders, camps, rail line and gameplay markers

Parent spec: `docs/specs/full-map.md` (§3.2, §3.3, §5.3, §7, §10). Package size: M.
Builder: Sonnet. Depends on: P0-A.

## 1. Goal

Make the whole map **playable now**, before the 12 new locations are built: every unbuilt
location gets a sensible greybox block-out at the right height and size, the 12 camps
exist, the freight rail line crosses the map, and every location (built or greybox) carries
the gameplay markers the loot, respawn and ring-console systems will read. A builder of a
real location later deletes nothing: the greybox is skipped automatically once
`World.get(name)` returns a module.

## 2. Scope

1. `src/server/Map/Greybox.luau`: `Greybox.build(location, parent)` deterministic per
   location (rng seeded from the name's bytes), replacing Arena's old random clusters:
   - Major: 8-11 blocks 30-70 wide, 1-3 floors (12 per floor), one landmark block of the
     landmark's height (full-map §3.2), on the pad height.
   - Medium: 6-8 blocks; Minor: 3-5 blocks.
   - Every block with an upper floor gets an exterior ramp (35°) to its roof, and two 6 × 8
     door gaps at ground level, so greybox matches are playable.
   - Custom-pad locations: Highstep: one block per terrace; Basalt Cut: a crusher block on
     the pit floor + rim sheds; Relay Ridge: mast + bunker on the summit; Low Line: a
     canopy block on the saddle and the tunnel mouths as open boxes; Headwater: a deck across
     the river at B1.
2. Camps (full-map §3.3): 2-4 small blocks or containers each, folder attribute
   `DriftlineCamp = "C1"`, etc., no `DriftlinePoi`.
3. `src/server/Map/Rail.luau`: the freight line from `MapLayout.Rail` (full-map §5.3):
   piers every 30 studs (3 × 3, colliding), deck 14 wide at ground + 22 on open stretches
   (follow MapHeight; at grade where the ground is within 4 studs of deck level), parapets
   3 high with 6-stud gaps every 40 studs, access stairs (35° ramps with rails) every
   250-350 studs and at every location the line touches, 8 freight wagons as deck cover.
   The deck silhouette (merged in 400-stud lengths) goes in the persistent arena model;
   piers, parapets and stairs stream (`DriftlineWorldStructure`).
   The tunnel under the Shelf (T1) is built by Low Line Station (P4); this package leaves a
   40 × 30 opening: build portal boxes at both ends and a plain concrete tube between them
   (P4 replaces it).
4. `src/server/Map/Markers.luau`: helpers used by everyone:
   `Markers.loot(parent, cframe, kind, tier, poi)`, `Markers.site(parent, cframe, tag, poi)`
   (respawn beacon / ring console / survey beacon), all following the contract in
   full-map §7. Plus `Markers.scatterGreybox(locationFolder, location)` that places the
   §7.1 counts inside greybox buildings and yards (floor spots on floors and roofs, bins
   against walls).
5. Markers for the **three built locations** (Tidewall, Glasshouse, Old Observatory):
   hand-placed lists in a new `src/server/World/Markers/<Location>.luau` each (positions in
   the location's local frame, read the location module and `docs/WORLD.md` room tables).
   Counts per full-map §7.1 (Tidewall Major/High, the other two Medium/Mid).
6. Care package sites: 12 open-ground `CarePackageSite` markers (pick spots 150+ studs from
   locations, flat, open sky: raycast up 300 studs).
7. Debug view: Workspace attribute `DriftlineShowMarkers = true` (Studio) makes markers
   visible (small coloured cubes: Low grey, Mid blue, High purple; beacons green, consoles
   orange).
8. Tests: marker counts per location within §7.1 ranges (Lune, via the world harness or a
   spec that builds greybox into a mock), rail stair spacing, greybox determinism.

Out of scope: loot spawning, beacon/console gameplay, real location art.

## 3. Rules

- Greybox colours from `MapLayout.Locations[i].color`, SmoothPlastic, colliding.
- Greybox and camps never exceed the minor/medium/major colliding part budgets (§10.3).
- Markers are invisible, non-colliding, non-querying, tagged, parented to the streamed
  detail model of the location (server sees all; clients don't need them).
- Do not move the three built locations or change their modules except to add a `markers`
  require hook if needed (prefer the separate Markers files).

## 4. Acceptance criteria

1. CI green; marker count tests pass; greybox is deterministic (same parts twice).
2. Studio: every one of the 15 locations has something to land on at the right height and
   size; all 12 camps exist; the rail line is continuous from the west edge to Ferrous Quay,
   boardable at every stair and at each location it touches.
3. `DriftlineShowMarkers` shows plausible marker spreads (60% indoors, 25% yards, 15% high
   points) at Tidewall, Glasshouse, Old Observatory and two greybox locations.
4. Full debug match runs with no errors.

## 5. Build prompt

> You are building package **P0-E Greybox placeholders, camps, rail line and gameplay
> markers** for Driftline (repo gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read
> `docs/specs/full-map.md` (whole) and your spec `docs/specs/map/p0e-greybox-rail-markers.md`.
> Then read `src/server/Match/Arena.luau`, `src/server/World/*` (all three locations,
> WorldKit, Validator), `docs/WORLD.md`, `src/shared/Map/*` and `src/server/Map/*` from P0-A,
> and `tools/harness/README.md`. Build §2 exactly. Use the marker contract in full-map §7
> exactly (tag and attribute names matter: the loot and knockdown systems read them; if
> `docs/specs/` already contains a loot spec with different names, follow the loot spec and
> say so). Keep the kit measurements from `docs/WORLD.md`. List deviations in the PR,
> include a Studio test plan (where to look, the `DriftlineShowMarkers` attribute), and
> report the PR link back.
