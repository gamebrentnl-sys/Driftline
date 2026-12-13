# P0-C Ring end zones, playable mask and out of bounds

Parent spec: `docs/specs/full-map.md` (§2 end-zone research, §8, §12, §13).
Package size: M. Builder: Sonnet. Depends on: P0-A (MapLayout, MapHeight).

## 1. Goal and feel

Final circles should land in places that make good last fights, differ from match to
match, and never end over water or a cliff. Like Apex (per the community end-zone guide
cited in full-map §2): a finite set of end zones, chosen at match start, rings built
**backwards** from the last one so each ring contains the next, rings pull away from
unplayable ground and keep most of their area playable, and they don't end inside buildings.

## 2. Scope

In scope:
1. Fill `MapLayout.EndZones` with the 36 candidates in §4.
2. `MapHeight.isPlayable(x, z) -> boolean` and `MapHeight.playableShare(cx, cz, r,
   samples) -> number` (0..1).
3. `RingMath.buildScheduleBackward(...)` (new) next to the existing forward
   `buildSchedule`, which stays as the fallback.
4. `MatchService`/`Ring.luau`: use the backward builder when `MapLayout.EndZones` is not
   empty; pass `isValid` built from `playableShare`.
5. Out of bounds: `MapLayout.OutOfBounds` boxes, a server `OutOfBounds.luau` checker and a
   client warning.
6. Debug: Workspace attribute `DriftlineForceEndZone` (number, index) to force a zone in
   Studio; Output prints the chosen zone each match.
7. Tests in `tests/specs/Match.spec.luau` (extend) or a new `RingEndZones.spec.luau`.

Out of scope: ring console / survey beacon gameplay (markers only, P0-E), ring visuals.

## 3. Rules

- `isPlayable` is false where: water depth > 0 **and** inside the inlet or the Ferrous Quay
  basin (river and canal water count as playable: it is shallow), terrain slope > 45.6°,
  height > 200 (boundary ridges), outside the square, or inside an OOB box.
- Each ring (rounds 1-5) must have `playableShare ≥ 0.6` (64 sample points: centre + 3
  rings of 21) and stay inside the map inset by `EdgeBias × radius` (existing rule).
- Final point (ring 6 shrinks to it) = the end zone point + random jitter up to 25 studs,
  re-checked: not within 40 studs of any roof (server raycast down from y 400 hits terrain
  first; do the check at match start on the server, 5 rays in a cross 40 studs apart).
- Radii come from `MatchConfig.Ring.Rounds[k].Diameter × mapSize / 2` (unchanged):
  r1 1286, r2 696, r3 429, r4 214, r5 107 studs.

## 4. End-zone candidates (local studs; weights let us tune frequency later)

Kinds: Ridge (high ground), Field (open with outcrops), Canal (banks/river shallows),
Quarry, Coast (dunes/beach), Compound (an open yard inside a location; the location
builder keeps a 40-stud radius free of roofs around the point).

| # | Kind | x | z | Weight | Near |
|---|---|---|---|---|---|
| 1 | Ridge | -560 | -260 | 1 | Shelf crest, north of the road cut |
| 2 | Ridge | -790 | 330 | 1 | Shelf crest, west of Low Line |
| 3 | Ridge | -910 | 600 | 1 | Shelf north end |
| 4 | Ridge | 1160 | -1210 | 1 | Relay hill north-east shoulder (P7 keeps it open) |
| 5 | Ridge | 1120 | -90 | 1 | Gale Row plateau north |
| 6 | Ridge | 850 | -440 | 1 | Gale Row plateau south-west |
| 7 | Ridge | 1330 | 1690 | 1 | Gannet headland, landward |
| 8 | Field | -900 | -700 | 1 | Between Saltworks and the Shelf |
| 9 | Field | -1400 | 300 | 1 | Between Highstep and Cinder Yard |
| 10 | Field | -480 | 1320 | 1 | North of the river, west of the Observatory |
| 11 | Field | 320 | -700 | 1 | South of Glasshouse |
| 12 | Field | 700 | -1000 | 1 | Between Gale Row and Relay Ridge |
| 13 | Field | 0 | -1000 | 1 | North of Basalt Cut |
| 14 | Field | -1650 | 1100 | 1 | North-west uplands foot |
| 15 | Field | 200 | 1700 | 1 | North field |
| 16 | Field | 900 | 1700 | 1 | North-east field |
| 17 | Field | 1300 | 250 | 1 | Coast road field |
| 18 | Field | 1450 | -1500 | 1 | South-east hills foot |
| 19 | Field | -1700 | -1550 | 1 | South-west corner |
| 20 | Field | -1000 | -450 | 1 | West of the road cut |
| 21 | Field | -300 | 550 | 1 | South of the trestle B3 |
| 22 | Field | 650 | -1650 | 1 | South hills foot |
| 23 | Canal | 600 | 820 | 1 | Wedge between river and canal |
| 24 | Canal | 920 | 560 | 1 | East bank of the canal |
| 25 | Canal | 150 | 820 | 1 | River north bank |
| 26 | Quarry | -230 | -1500 | 0.5 | Basalt Cut pit floor (deadly; rarer) |
| 27 | Coast | 1930 | -100 | 1 | Dunes |
| 28 | Coast | 1950 | 1450 | 1 | Beach north of the inlet |
| 29 | Coast | 1880 | -1250 | 1 | South beach |
| 30 | Compound | -1200 | 640 | 0.7 | Cinder Yard ash yard |
| 31 | Compound | -1050 | -1160 | 0.7 | Saltworks evaporation pools |
| 32 | Compound | 1640 | -760 | 0.7 | Ferrous Quay container yard |
| 33 | Compound | 1250 | 830 | 0.7 | Tidewall cargo apron |
| 34 | Compound | -1760 | -250 | 0.7 | Highstep top plaza |
| 35 | Compound | -600 | 260 | 0.7 | Low Line saddle (station canopy is not a roof over the point) |
| 36 | Compound | 760 | 1480 | 0.7 | North of Copperline |

The spec writer checked all 36 against the river/canal/inlet polylines (≥ 64 studs from
deep water, inlet excluded) and the map inset. The builder re-checks them with
`playableShare` in a unit test; a candidate that fails is moved ≤ 60 studs or removed,
and reported.

## 5. Backward schedule (algorithm)

```
pick end zone E by weight (rng); F = E + jitter(≤25)
c6 = F (radius 0)
for k = 5 down to 1:
    room = r_k - r_{k+1}           (r6 = 0)
    repeat up to 30 times:
        dir = normalize(0.5 * randomUnit + 0.5 * toward(mapCentre))   -- counter-pull
        c_k = c_{k+1} + dir * room * rng:NextNumber(0.3, 0.9)
        accept if inside map inset and playableShare(c_k, r_k) ≥ 0.6
    if none accepted: c_k = c_{k+1} (concentric) if valid, else fall back to the forward builder for the whole match
ring 0 (start) = map centre, radius as today
```

Containment check (unit test): for every k, `|c_k - c_{k+1}| + r_{k+1} ≤ r_k + 0.01`.
Timings and damage stay exactly as `MatchConfig.Ring.Rounds`.

## 6. Out of bounds

- Boxes in `MapLayout.OutOfBounds`: west uplands above the cliff line (x < -1950, y > 120),
  north ridge (z > 2000, y > 120, except the gorge), anything outside the square
  (|x| or |z| > 2143), anything above y 260 that is not skydiving.
- Server `src/server/Match/OutOfBounds.luau`: every 0.5 s for each alive player not
  skydiving/on the ship: if inside an OOB box, start a 15 s timer (character attribute
  `DriftlineOOBUntil` = server time when they die), clear it when they leave; when it runs
  out, `MatchService:eliminate(player, "OutOfBounds")` (existing hook).
- Client: a centred warning "RETURN TO THE COMBAT AREA  15" with the HUD style
  (`HudStyle`), counting down from the attribute. HUD owner may restyle later.
- Water beyond the beach (outside the square) is covered by the square rule.

## 7. Server authority

End zone and all ring centres are chosen on the server (as today); clients only receive
the schedule. OOB is server-only. No new remotes.

## 8. Acceptance criteria

1. CI green; tests: every candidate passes `playableShare ≥ 0.6` for r5; 1,000 seeded
   schedules all satisfy containment and validity; forced zone attribute works in a test.
2. Studio: 5 debug matches end at 5 different zones (print shows which); no final ring
   over the inlet or a boundary cliff.
3. Standing on the west uplands above the cliff line shows the warning and kills after 15 s;
   stepping back cancels it.

## 9. Studio test plan

1. Play with the debug match on; watch Output `[Ring] end zone #N (Kind) at x, z`.
2. Set Workspace attribute `DriftlineForceEndZone = 26` (quarry), run again, follow the ring.
3. Climb the west uplands (or teleport to local (-2000, 200, 0) → world (-2000, 200, 9000))
   and wait 15 s.

## 10. Build prompt

> You are building package **P0-C Ring end zones and out of bounds** for Driftline (repo
> gamebrentnl-sys/Driftline, Roblox + Rojo + Luau). Read `docs/specs/full-map.md` §2, §8,
> §12 and your spec `docs/specs/map/p0c-ring-endzones.md`. Then read
> `src/shared/Match/RingMath.luau`, `src/shared/Match/MatchConfig.luau`,
> `src/server/Match/Ring.luau`, `src/server/Match/MatchService.luau`,
> `src/client/Match/RingClient.luau`, `src/client/Hud/HudStyle.luau`,
> `src/shared/Map/MapLayout.luau` and `MapHeight.luau` (P0-A), and `tests/specs/Match.spec.luau`.
> Build exactly §2 "In scope". Keep the forward ring builder working as the fallback and
> keep all ring timings/damage unchanged. Everything is decided on the server. Add the
> tests. If a candidate end zone fails the playable check, move it ≤ 60 studs or drop it and
> say so. List any deviation under "Deviations from spec" in the PR, include the Studio
> test plan from §9, and report the PR link back.
