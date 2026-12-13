# P4 Low Line Station

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/LowLineStation.luau`, registry name `"Low Line Station"` |
| Centre (local studs) | x -650, z 150 (world (-650, 44, 9150)) |
| Ground (pad) y | 44 |
| Radius | 180 |
| Class / loot tier | Medium / Mid |
| Organisation | Authority-era public transit, now used by freight; corporate-era refit of the surface building |
| End zone | #35 local (50, 110) on the saddle |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(-650, 52, 9150))` (saddle); platform hall: `CFrame.new(-650, 8, 9150)` |

## 1. Concept and feel

Where the freight line dives under the Shelf ridge. On the surface: a station canopy and a ventilation tower on the ridge saddle, open and windy. Underneath: a dark station hall with an island platform, a concourse mezzanine and two long tunnel bores. The map's covered west-east rotation and its best close-quarters fight.

## 2. Landmark

Ventilation tower on the saddle: concrete, 16 × 16, 60 high above the saddle (top y 104), louvre bands, red aircraft lights; next to it a long white canopy over the stair entrances.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Saddle surface** | The ridge saddle at y 44 (local 0): canopy (60 × 20, roof at 10 on thin columns, does not count as a roof over end-zone #35 which is at local (50, 110)), ticket kiosk, two stair entrances, vent tower door | Open on all sides; R2 crosses the saddle | Stair shafts down; vent tower internal ramp to a balcony at 30 (local) | Mid/long along the ridge; keep 40 studs around local (50, 110) free of roofs |
| **Stair shafts (×2)** | Switchback ramps (35°) from the surface (44) to the concourse (16) and the platform (5); 8 wide | Surface entrances, concourse, platform | — | Tight corners |
| **Concourse** | Mezzanine at world y 16 over the platform, 80 × 30, ticket barriers (waist cover), balcony rail looking down on the platform | Both stair shafts; maintenance door to the vent shaft | Ramps down to the platform at both ends | Close, height over the platform |
| **Platform hall** | Island platform at y 5 between two tracks (track bed at 4), 180 long, hall 40 wide, 24 high, columns every 15 (hard cover), benches, a parked freight wagon on the north track | From the tunnels E and W, from the stairs | Ramps up to the concourse at both ends | Close/mid along the platform; dark interior lighting zone |
| **Tunnel bores** | Two bores from the hall to portals at local x -150 (west) and +150 (east), 18 wide each, 20 high, joined by cross-passages every 40; maintenance walkways at 3 | Portals and the hall | Ventilation shaft ladder-zipline `LowLine.VentShaft` from the east bore to the surface vent tower door | Long straight sightlines; the dangerous fast route |
| **Portals** | Concrete portals with wing walls; the freight line on the outside continues at grade then rises to its viaduct (P0-E) | Rail line | — | Choke |

## 4. High point and routes

Vent tower balcony (local y 30, world 74): routes 1) internal ramp from the tower door, 2) vertical zipline `LowLine.TowerOutside` on the tower's south face. It sees the saddle and both ridge flanks, not the canopy's underside, the stairs or anything underground.

## 5. Ziplines

`LowLine.TowerOutside` (vertical, saddle → balcony), `LowLine.VentShaft` (vertical, east bore → surface).

## 6. Loot and gameplay markers

Medium/Mid: 30-40 floor (70% underground), 4-5 bins, 1 rack (concourse ticket office), 1 respawn beacon site (saddle by the kiosk), 1 survey beacon site (concourse). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

Freight line through the tunnel (west to C2/Highstep foot, east to Glasshouse north/Pumpline), R2 over the saddle, the Shelf crest both ways (balloon U2 to the south), saddle path X2 to the north-west.

## 8. Environmental storytelling

Timetable board with freight-only notices, a passenger service suspended sign, flood line on the platform wall from a tunnel flood, maintenance cart left in the east bore.

## Terrain voids

The tunnel bores, the platform hall, the concourse and both stair shafts are under the Shelf's terrain. Add oriented boxes to `MapLayout.TerrainVoids` (P0-A carves them with `Terrain:FillBlock(..., Enum.Material.Air)` after generation; if P0-A has not added `TerrainVoids` support yet, add it in `MapTerrain.luau` as a small, separate change and say so in the PR). Keep ≥ 8 studs of terrain above the hall crown; if `MapHeight` is lower there, add a small `hill` landform over the hall in `MapLayout.Landforms` and report it.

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

> You are building location package **P4 Low Line Station** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p4-low-line-station.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Low Line Station exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Medium class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Authority-era public transit, now used by freight; corporate-era refit of the surface building).
> Run the Lune world harness on Low Line Station and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
