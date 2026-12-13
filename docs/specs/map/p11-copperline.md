# P11 Copperline

Parent specs: `docs/specs/full-map.md`, `docs/specs/map/locations-common.md` (read both first).
Package size: M. Builder: Sonnet. Depends on: P0-A, P0-E (P0-B for working ziplines; place anchors regardless).

| Key | Value |
|---|---|
| Module | `src/server/World/Copperline.luau`, registry name `"Copperline"` |
| Centre (local studs) | x 600, z 1350 (world (600, 12, 10350)) |
| Ground (pad) y | 12 |
| Radius | 140 |
| Class / loot tier | Minor / Low |
| Organisation | Corvane Power |
| End zone | #36 just north |
| Teleport (Studio command bar) | `game.Players:GetPlayers()[1].Character:PivotTo(CFrame.new(600, 22, 10350))` |

## 1. Concept and feel

An 11 kV substation and pylon yard where the grid line from the dam crosses toward Tidewall. Transformers and gantries make a hard-cover maze; the pylons carry the long ziplines that link the Observatory to Tidewall.

## 2. Landmark

Three 70-stud lattice pylons in a line (west-east) with insulator strings, orange aircraft balls on the lines.

## 3. Spaces

Local frame: origin at the centre on the pad, +X east, +Z north, y relative to the pad
unless a value says "world".

| Space | Layout and size | Ways in / out | Vertical links | Fights / notes |
|---|---|---|---|---|
| **Switchyard** | Fenced (fence gaps every 30), 6 transformers (hard cover, 9 high), 4 gantries, cable trenches (shallow, 2 deep = crouch cover) | Gaps | — | Close/mid maze |
| **Control building** | 1 floor + roof (12) with a parapet, relay panels inside | 2 doors | Exterior stair to the roof | Close |
| **Pylons (×3)** | Base footprint 12 × 12 with a fenced ladder cage; platform at local 70 (world 82) on pylon 1 and pylon 3 | — | Vertical ziplines `Copperline.Pylon1` and `Copperline.Pylon3` (ground → 70) | **High point** platforms (exposed, railings only; small steel shield plates as cover) |
| **Spool yard** | Cable drums (cover, 6 high, climbable), a parked crane truck | Open | — | Mid |

## 4. High point and routes

Pylon platforms (82): each reached by its zipline or by riding Z2/Z3. They are deliberately exposed (railings + one shield plate). Hidden: control building, transformer lanes.

## 5. Ziplines

`Copperline.Pylon1`, `Copperline.Pylon3` (vertical). Long ziplines: **Z2** ends on pylon 1 (world (560, 82, 1330) = local (-40, 70, -20)), **Z3** starts on pylon 3 (world (650, 82, 1380) = local (50, 70, 30)).

## 6. Loot and gameplay markers

Minor/Low: 14-20 floor, 2-3 bins, 1 respawn beacon site (spool yard). Place markers with `Markers.loot` / `Markers.site` (P0-E). Spread: ≈ 60% inside
buildings, 25% in yards on or beside cover, 15% at the high point and its routes.

## 7. Connections to the rest of the map

R3 passes through, R5 ends here from the south, Old Observatory west (Z2), Tidewall east (Z3), end-zone #36 north.

## 8. Environmental storytelling

Humming transformers (audio cue), a lockout tag on one breaker, a pylon painter's harness left at a base.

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

> You are building location package **P11 Copperline** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read, in this order:
> `docs/specs/full-map.md`, `docs/specs/map/locations-common.md`,
> `docs/specs/map/p11-copperline.md` (your spec), `docs/WORLD.md`, then the code:
> `src/server/World/Tidewall.luau` (reference), `WorldKit.luau`, `Validator.luau`,
> `init.luau`, `src/server/Map/Markers.luau`, `src/shared/Map/MapLayout.luau`,
> `src/shared/Graphics/LightingZones.luau`, `src/client/World/WorldAnimation.client.luau`,
> and `tools/harness/README.md`.
> Build Copperline exactly as the spec describes: spaces, heights, entrances, high point
> routes, ziplines (anchor pairs with the exact names), markers, storytelling and budgets
> (Minor class, full-map §10.3). Follow every rule in locations-common §2. Use only
> original names and the art bible's organisations (Corvane Power).
> Run the Lune world harness on Copperline and fix every error and route failure.
> When a number in the spec doesn't work in practice, choose the smallest change that keeps
> the gameplay intent and list it under "Deviations from spec" in the PR. Don't add
> features that aren't in the spec. Open a PR to main with the Studio test plan, the harness
> counts and a short "what to look at" list for the person, and report the PR link and
> deviations back.
