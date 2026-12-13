# Proving Yard (firing range)

Spec: `docs/specs/firing-range.md`. Built in six tasks (FR-A..FR-F). This file says what exists now.

## FR-A: environment (merged)

A Directorate weapons-proving ground behind the lobby spawn. Downrange is -Z, the firing line is at z = -240, and 1 m is the gunplay metre (3.028 studs).

| Area | Where | What |
|---|---|---|
| Approach road | x -14..14, z -32..-200 | Concrete road, kerbs, floodmasts, gate arch "PROVING YARD", checkpoint booth |
| Armory shed | x -56..56, z -200..-240 | Roofed, open towards the lanes. Racks, shelves, armor stands, hook bar, three consoles, stats board, workbench, warm and cool lamps (stocked by FR-D) |
| Firing line | z = -240, 6 bays | Painted line, bay numbers, low posts (nothing to block a slide) |
| Lanes | x -60..60, z -240..-846 | Wear lines every 10 m, numbers every 25 m, gantries at 25/50/100/150/200 m, five lane dummies (10/25/50/75/100 m) on pads with steel mantlets, sandbags at 75 and 100 m |
| Plate stands + rails | bays 1 and 6; rails at 20/40/80 m | Inside `Workspace.DriftlineRangeTargets` (Persistent): steel plates on the stands, one carriage per rail, silhouettes on the 250 and 300 m berms (FR-E) |
| Tracking yard | x 66..126, z -244..-440 | Three fenced pens (15/30/60 m) with strafing dummies |
| Height towers | x -126..-66 | Three scaffold towers (25/50/100 m, 12/24/36 high), a player tower with a ramp at the firing line, a low pit |
| Long field | z -846..-1160 | Terrain ground, two berm platforms (250 m, 300 m), a rock backstop |
| Perimeter | x +-130..170 | Rock berms (52 degrees, not climbable), containers, sandbags, barriers, floodmasts, signs |

Everything is code-built on Play into `Workspace.DriftlineProvingYard` (Default streaming, attribute `RangeOrigin`) and `Workspace.DriftlineRangeTargets` (Persistent). Dummies live in `Workspace.DriftlineRangeDummies`. The old flat range is gone (FR-B removed its code; the `UseProvingYard` flag no longer exists).

No floating text: the old labels are gone.

### Getting there

- Step on the "PROVING YARD" pad at (0, 0.2, -24) between the two lobby pads (teleports to the shed entry), or sprint down the road (about 9 s).
- Studio only: set the Workspace attribute `DriftlineRangeSpawn = true` to spawn at the entry (`DriftlineDisableCheats` is honoured).

### Part counts (Lune smoke test, `tools/luau-smoke/smoke_range.luau`)

Yard 1246 parts, targets model 97 parts (budget 2500 / 200). Lights: 32, of which 21 cast shadows over the whole 1000 stud range; `WorldKit.limitShadows` keeps one per 48 stud cell.

### Files

`src/shared/Range/RangeLayout.luau`, `RangeConfig.luau`; `src/server/Range/RangeKit.luau`, `RangeBuilder.luau`, `RangeSpawn.luau`; `src/server/Gunplay/FiringRange.luau` (entry points unchanged); lighting profile `Shed` in `LightingZones`.

### Not tested in Studio yet

Looks, scale and lighting need a Play session (see the spec's Studio checklist, section 11.3). Lune covers the layout maths and the smoke test covers the builder.

## FR-B: training frames and dummy behaviour (merged)

- `Shared/Characters/TrainingFrame`: `dress(model, tier)` makes a dummy a Directorate training frame (matte grey body, dark limbs, chest plate and visor in the shield tier colour, orange target ring, no face or accessories). With the imported Kestrel model it uses Kestrel's armor, recoloured. `setTier` only recolours. Never changes part sizes, CFrames, collision or the Hitboxes. The ability test range dummies are dressed with it; the debug-match dummies get the plate and visor but keep their squad colour.
- `Shared/Range/DummyBrain` (pure): Still / Strafe / Random movement, Walk / Run / Random speed, Fixed / Random intervals, seeded so tests are deterministic. Random mode pauses and re-rolls speed each segment.
- `Server/Range/RangeDummies`: spawns lane dummies (10/25/50/75/100 m), tower dummies (25/50/100 m, short strafe on the deck), the pit dummy and the yard dummies, plus the Coil Station dummies (group "Coil", fixed run strafe). Same respawn (2 s) and regen (3 s) as before. Time to kill goes to the shooter only (`RangeEvent` `Knock`: ttk, tier, distance, damage). Settings (movement mode per group, speed, intervals, shield override, respawn) come from `RangeConfig.DummyDefaults` until FR-C adds the console (`RangeDummies.applySettings`, `resetAll`).
- `Client/Range/DummyBars`: shield cells and a health bar appear over a dummy for 4 s after you hit it, and nowhere else. The server makes no BillboardGuis any more.
- Defaults: lane dummies stand still, yard dummies strafe at run speed. The old per-pen walk/sprint speeds are now one shared setting.

Tests: `Range.spec` covers DummyBrain (still, edges, speeds, pauses, seeds) and TrainingFrame (sizes, collision, hitboxes untouched, welded parts are non-colliding and massless, tier recolour).

## FR-C: range console, leader, stats, debug overlay (merged)

- **K** (gamepad D-pad left) in the range, or the "Range settings" prompt on the range console in the shed, opens the console. The mouse is free while it is open and the gun does not fire. B closes it on a gamepad.
- Rows (from `Shared/Range/RangeSettings`): lane and yard movement (Still / Strafe / Random), strafe speed (Walk / Run / Random), direction changes (Fixed / Random), lane and yard shield (Preset or tier 0 to 5), respawn, target speed (used by FR-E), hit markers, infinite ammo (used by FR-D), dynamic stats, debug overlay (developer only), plus Reset dummies and Reset stats.
- **Range leader**: the first player in the range. Only they change shared settings and reset the dummies; everyone else sees them read-only ("Set by <name>"). After 20 s outside the range the lead passes to whoever has been in longest, and others get a TAKE LEAD button while it is free. Solo in Studio you are the leader.
- Shared settings are attributes `Range_<Key>` on `ReplicatedStorage.DriftlineRange`, plus `Range_Leader` (userId). Personal settings are `DL_Range<Key>` attributes on your player.
- **Stats strip** (top right, under the counters): `SHOTS 120 · HITS 84 · ACC 70% · HS 12% · DMG 1,260 · TTK 1.12 s`. Fades after 3 s without shooting, resets when you equip another weapon or press Reset stats. Only server-confirmed hits count as hits. The N bench lost its accuracy block (it keeps attachments and the Studio debug lines).
- **Debug overlay** (Studio, place owner, `DriftlineDeveloper`): the old distance, tier and mode labels over every dummy plus always-on bars, built on your client only.
- Remotes `RangeSet` and `RangeAction` are listed in `docs/NETWORK_SECURITY.md` (enum names only, leader and range checks, rate limits).
- The range sets Workspace attribute `DriftlineRangeReady = true` after building, and `RangeSpawn.sendToRange(player, character)` is exported, for the main lobby's ProvingYard mode.

Tests: `Range.spec` covers the settings schema (everything outside the enum names refused, personal keys refused by the shared setter), the leader hand-over rules and the stats maths and strip text.

## FR-E: steel plates, carriages, long-field silhouettes (merged)

- **Plates**: both plate stands (bays 1 and 6) at 25/50/100/150/200 m carry a 2.2 x 3.2 torso plate and a diameter 1.2 head disc. **Carriages**: one 2 x 5.5 silhouette on a sled per rail (20/40/80 m). **Long field**: three 3 x 8 silhouettes on each of the 250 m and 300 m berm platforms. All are anchored, collidable, queryable parts tagged `DriftlineRangeTarget`, attributes `TargetZone` (Head/Body) and `TargetDistance`. Total in the targets model: 138 parts (limit 200).
- **Client only**: a bullet of yours that hits a tagged part makes `Projectiles` fire `WeaponEvents "RangeTargetHit"` (part, position, weapon, distance in studs, zone). `RangeTargets` flashes the part (head gold, body red, 0.25 s), shows a floating number via the HUD's own damage number and plays a ping. The server never hears about plate hits, so the stats strip counts them as shots but not hits.
- **Carriage motion** is a pure function of server time (`Shared/Range/TargetMath.carriageX`), so everybody sees the same without replication. Each carriage repeats a cycle of about 60 s that starts and ends at the rail middle; segments last 0.45-1.3 s, speed Slow 12 / Fast 20 studs/s, Random picks one of both per segment, Off parks at x = 0 (range console, "Target speed"). Carriages only move while you are within 400 studs.
- The personal range setting "Hit markers = Off" turns off the flash, number and ping.
- Known gaps: there is no dedicated steel-impact sound in `SoundLibrary`, so `Hit.Shield` is used until one exists. Other players' bullets do not flash plates (no hit event for remote shots).

Tests: `Range.spec` covers TargetMath (Off, determinism, rail limit, speed limit, closing cycle, segment lengths, seeds, plate damage in studs).

## FR-D: armory loot, range inventory mode, infinite ammo, legend and bench consoles (merged)

- **Range inventory mode**: walk into the range outside a match and the server activates your loot inventory with an empty kit (`RangeConfig.Armory.StartKit`), so you pick weapons, ammo, heals, shields, armor and a backpack from the shed like in a match. It ends 3 s after you leave the range (your kit is saved and handed back when you walk in again, like the reference range), at once when you die (kit gone), or when you press RESET KIT in the K console, and is left alone when a match takes over (`MatchAlive`). Legend swaps keep the inventory (`AbilityService.setLegend` only resets abilities).
- **Armory** (`Server/Range/Armory`, plan in `Shared/Range/ArmoryPlan`): 17 slots as real floor items (`LootRegistry.spawn`, normal pickup, pings): Kestrel, Wisp and Light ammo on the light rack, Breaker and Shell ammo on the shell rack, Patch + Field kit and Cell + Battery on the two gear shelves, armor 1 to 5 on the stands, backpacks 1 to 3 on the hook bar. The Heavy, Energy and Long racks stay empty until those weapons exist. A taken slot refills after 1.5 s. Weapons, armor and backpacks that players drop in the range vanish after 30 s (attribute `RangeDrop`), and loose floor items are capped at 60.
- The shed is only stocked while somebody is in the range and no match is Dropping or Playing. When the last visitor has left for 3 s, or a match starts, every range item is removed, so a match never starts with range loot lying around.
- **Infinite ammo** (console, "You" section, default On) is personal. The console sends `RangeAction InfiniteOn/InfiniteOff`, the server sets `ledger.infiniteReserve` through the new `Inventory.setInfiniteAmmo` (kept across later inventory changes) and mirrors the choice in the player attribute `RangeInfiniteAmmo`. The client's reload gating and the weapon panel (shows no reserve number) follow that attribute. Off: ammo comes from the ammo items.
- **Consoles**: the legend console prompt "Change legend" opens the legend select (`Menu.get():open("Legends")`, reachable directly, no BindableEvent needed). The bench console prompt "Attachments" opens the N bench (`TrainingPanel:setOpen(true)`; `Main.client` now passes the panel to `RangeClient.start`).

Deviations: infinite ammo is a personal action (not a shared setting, matching FR-C's schema) and `Inventory` got one small additive API, `setInfiniteAmmo`, because `LedgerSync.push` resets the flag on every inventory change.

Tests: `Range.spec` covers the armory plan (real items, full stacks, inside the shed, no overlaps, all kinds present), stocking only with visitors and no live match, the restock delay, the despawn and cap rules and the new actions.

## FR-F: photo cams, metrics, Studio checklist (merged)

- **Photo cams** (`Shared/Graphics/PhotoCams`, set `ProvingYard`, origin = `Workspace.DriftlineProvingYard` attribute `RangeOrigin`): `yard_firing_line` (bay 3, eye height, down the lanes), `yard_shed` (the racks), `yard_gate` (road, gate and shed) and `yard_overview` (from the height tower). In Studio press `=` to cycle; the HUD is hidden.
- **Metrics**: `python tools/art/screenshot_metrics.py shot.png --region=full --sky` prints the value and colour numbers plus `sky_share` (top half, L* > 60, chroma > 5, Lab hue 180-285; the spec's 180-260 misses saturated blue sky). Targets: firing line mid_flat <= 60 %, chroma <= 14, dark 8-25 %, loud <= 6 %, sky <= 35 %; shed L_p50 30-50, dark 15-40 %, bright <= 12 %, chroma <= 14; gate chroma <= 14, loud <= 5 %.
- The legacy flat range was already removed in FR-B; nothing references it.
- Rows R1-R20 in `docs/qa/STUDIO_TEST_CHECKLIST.md` (section 12) and S15-S20 in `docs/COMBAT_TEST_MATRIX.md` are all UNTESTED until someone plays them in Studio.

## Studio-checklist (kort, Nederlands)

1. Druk op Play, draai je om en loop naar de poort. Maak met `=` de vier foto's (yard_gate, yard_shed, yard_firing_line, yard_overview).
2. Pak in de schuur een geweer van het rek (F), een harnas en een batterij. Gebruik de batterij.
3. Druk op K. Zet Lane movement op Strafe, speed op Run en Lane shield op Red. Kijk naar de banen.
4. Schiet op een stalen plaat op 50 m: goud op de kop, rood op het lijf, een getal verschijnt.
5. Schakel een baan-dummy uit: de TTK verschijnt rechtsboven in de stats-balk. Reset de stats.
6. Zet Infinite ammo uit en weer aan en herlaad een paar keer.
7. Druk op F6 vanuit de range: nieuw match-inventaris, geen range-spullen op de grond. F7 brengt je terug.
8. Loop weer de range in: je krijgt weer een leeg inventaris en de schuur is gevuld.
Meld per stap PASS of FAIL met de Output-regel erbij.

