# P13 Retrofit the built locations (Tidewall, Glasshouse, Old Observatory)

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`.
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-B, P0-E.

## 1. Goal

Bring the three locations built overnight (PR 33, 38, 42) up to the full-map rules without
moving them or changing how they play: split silhouettes from streamed structure, fit them
to the terrain, add their vertical ziplines and the long-zipline ends, and check every rule
in `locations-common.md` §2. Markers were added by P0-E; check their counts.

## 2. Scope

1. **Streaming split.** Today each location puts every colliding part into the persistent
   arena model. Move everything except the silhouette (landmark + big outer masses, budget
   full-map §10.3: Tidewall ≤ 150 parts, Glasshouse and Observatory ≤ 100) into
   `streamedStructure` (`DriftlineWorldStructure/<Name>` model, `LevelOfDetail = SLIM`
   for the static part; animated parts in a child model without SLIM). Keep the area folder
   with its `DriftlinePoi` attributes in the persistent model (HUD and audio read it).
   Keep `Validator` working (pass both roots, as Arena does for detail).
2. **Terrain fit.** Check in Studio that no terrain pokes into floors, ramps or the Tidewall
   basin, and that the ground around each location meets its edges without steps over 2
   studs (adjust `MapLayout` pad material/blend for the location, not the location code).
   Observatory: the plateau is Parts on a flat pad; make sure the 12-high cliff faces still
   read as rock next to terrain rock (material/colour match; report).
3. **Ziplines (anchor pairs):**
   - Tidewall: `Tidewall.GateTowerN` (crown → north gate tower top platform, add a 10 × 10
     platform with parapet at 64 if none exists), `Tidewall.CargoCrane` (apron → Gantry 4
     crane deck). Long zipline **Z3** ends in the north yard at world (1180, 20, 1110):
     add a pole there.
   - Glasshouse: `Glasshouse.WaterTower` (ground → water tower gallery), `Glasshouse.Vault`
     (chamber floor → north mezzanine, vertical).
   - Old Observatory: `Observatory.Mast` (plateau → a platform on the lattice mast at world y 50,
     38 above the plateau top). Long zipline **Z2** starts on that platform; the spec assumed
     world (-90, 50, 1420): use the mast's real position and report the change.
4. **Rule check.** Go through `locations-common.md` §2 for each location and list what
   fails; fix what is cheap (missing second route up, missing parapet, missing cover in a
   yard). Leave bigger redesigns as a list in the PR for the coordinator.
5. **End zone #33** (Tidewall cargo apron, world (1250, 9830) = local (-36, -134)): keep
   40 studs free of roofs (containers are fine).
6. `docs/WORLD.md`: update the three sections (ziplines, streaming note).

## 3. Acceptance criteria

1. CI green; Lune harness runs for all three with route sweeps passing.
2. Studio: validators 0 FAIL; the three landmarks are visible from the drop ship;
   joining on a phone emulator no longer downloads their interiors before you are near
   (check with Performance stats memory: report before/after numbers).
3. Ziplines in §2.3 work; Z2 and Z3 connect.
4. Counts per location under the budgets in full-map §10.3 (report).

## 4. Build prompt

> You are building package **P13 Retrofit the built locations** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read `docs/specs/full-map.md`,
> `docs/specs/map/locations-common.md` and your spec `docs/specs/map/p13-retrofit-built.md`,
> then `src/server/World/Tidewall.luau`, `Glasshouse.luau`, `Observatory.luau`,
> `WorldKit.luau`, `Validator.luau`, `src/server/Match/Arena.luau`, `src/shared/Map/*`,
> `src/server/Traversal/*` (P0-B) and `docs/WORLD.md`. Do not move any location or change
> its layout beyond what §2 asks. Build §2, run the Lune world harness for all three, list
> deviations and the rule-check findings in the PR, include before/after counts and a Studio
> test plan, and report the PR link back.
