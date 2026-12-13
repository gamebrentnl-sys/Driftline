# Studio test checklist

The automated tests (`tests/`) cover maths and config. Everything here needs a
real Roblox client, so it must be run by hand in Studio. **Every result is
UNTESTED until someone fills it in**; write PASS / FAIL / BLOCKED plus the
commit you tested (`git log -1 --oneline`).

Setup for every run
1. `git pull`, `rojo serve`, connect the Rojo plugin, press **Play** (F5).
2. Open **View > Output** and keep it visible. Any red error line is a FAIL for the test that caused it.
3. Press **F3** for the developer overlay (movement, FPS, frame time, ping). It is hidden by default.
4. Short-match debug mode is on automatically in Studio.

Where things are
- Spawn / lobby: the movement course. Firing range is behind spawn, running toward −Z (dummies at 10/25/50/75/100 m, one strafing dummy).
- Ability test range: x = −200, z ≈ −100.
- Coil Station interior: around (−1500, 40, 200). Map slice: around (2600, 0, 300). Match arena: centre (0, 0, 9000).

Keys: WASD, Shift sprint, Ctrl crouch/slide, Space jump, 1/2/3 weapons, R reload, B fire mode, right mouse ADS, Q tactical, Z ultimate, E pick up, L legend menu, P settings, ] lighting preset, [ quality tier, F3 debug HUD.

## 1. Movement (compare with the feel the person approved on 2026-12-13)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| M1 | Walk / sprint speed | Walk then sprint on flat ground, read F3 | ~13.5 studs/s walking, ~20 sprinting | UNTESTED |
| M2 | Slide from sprint | Sprint, press Ctrl | Boost to ~26-31 studs/s, slows, becomes crouch below 9 | UNTESTED |
| M3 | Slide boost cooldown | Slide twice within 2 s | Second slide gets no boost | UNTESTED |
| M4 | Downhill slide | Slide down the course hill | Speed builds, capped ~42 studs/s | UNTESTED |
| M5 | 40° hill | Walk/sprint up the 40° slope | Climbable without stalling | UNTESTED |
| M6 | Jump, coyote time | Run off a ledge, jump right after | Jump still works within 0.2 s | UNTESTED |
| M7 | Landing | Jump from high, land | Momentum bleeds, no dead stop; fall stun only from big heights | UNTESTED |
| M8 | Mantle / wall climb | Run at a chest-high wall and a tall wall, hold W + Space | Mantle onto the ledge; one climb per jump | UNTESTED |
| M9 | Superglide, wall bounce, lurch | Per docs | Each works as before | UNTESTED |
| M10 | Repeated transitions | 60 s of sprint/slide/jump/crouch spam | No stuck state, no camera drift, no Output errors | UNTESTED |
| M11 | Doorways and interiors | Run and slide through Coil Station doors, along walls | No snagging on door frames, no camera clipping into walls | UNTESTED |
| M12 | Detailed geometry | Run across the map slice POIs | No sudden stops on small trims or props | UNTESTED |
| M13 | Respawn | Reset (Esc > Reset), move again | Movement works the same after respawn | UNTESTED |

## 2. Weapons

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| W1 | Single fire | Kestrel, press B for Single, click | One shot per click, ammo −1 | UNTESTED |
| W2 | Auto fire | Hold fire with Kestrel and Wisp | Fixed recoil pattern, empties the mag | UNTESTED |
| W3 | Reload | Fire 5 shots, R | Tactical reload ~2.3 s, mag full | UNTESTED |
| W4 | Empty reload | Empty the mag, R | Longer reload (~3.0 s) | UNTESTED |
| W5 | Interrupted reload | R then press 2 before it ends | Reload cancels, ammo unchanged on Kestrel | UNTESTED |
| W6 | Weapon switch | 1/2/3 rapidly for 20 s | Draw animation each time, no wrong model, no errors | UNTESTED |
| W7 | ADS | Hold right mouse | Zoom, slower move speed, tighter spread | UNTESTED |
| W8 | Sprint while equipped | Sprint, then fire | Short raise delay before the first shot | UNTESTED |
| W9 | Damage numbers and shields | Shoot range dummies with each shield colour | Shield takes damage first, overflow to health, break sound | UNTESTED |
| W10 | Headshot range | Headshot the 100 m dummy with Wisp | Counts as body (beyond Wisp's headshot range) | UNTESTED |
| W11 | Death during fire | Stand in the ring while firing until you die | No Output errors, weapon state reset after respawn | UNTESTED |
| W12 | Ammo sync | Fire fast, then watch for "AmmoCorrected" jumps in the ammo counter | Counter never jumps unexpectedly | UNTESTED |
| W13 | Multiple players | Test > Clients and Servers > 2 players, shoot each other | Tracers visible on the other client, damage matches, kill registers | UNTESTED |
| W14 | Rejected hits | Output with `LogRejectedHits = true` during W13 | Few or no rejected hits at normal ping | UNTESTED |

### 2b. Combat state machine, attachments and hit validation

Run cases **S1-S14** in `docs/COMBAT_TEST_MATRIX.md` (gunplay thread, PR 21): empty-mag reload, double R, cancelled vs completed reload, death while firing, ADS vs sprint, inspect, shield hitmarkers, TTK readout, attachment bench, wall-blocked hit refusal, Coil Station range and moving dummies. Record results in that file's table; all UNTESTED as of 2026-12-13.

Security fixes to confirm in Studio (unit tests already cover the maths): firing is refused in the drop ship and while skydiving (G5); the L menu legend switch refuses mid-match (B4/A1); Output shows at most one `[Security] refused ...` line per 10 s per reason.

## 3. Abilities

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| A1 | Kestrel Tailwind | Q twice, then Q again | Two dashes, third refused until a charge returns (9 s) | UNTESTED |
| A2 | Kestrel ult | L menu > fill ult, Z | Crosswind Gate deploys | UNTESTED |
| A3 | Lumen Sonar Dart / Tideline | At the ability range | Dummies revealed to you | UNTESTED |
| A4 | Halden Anchor Post / Breakwall | Deploy, shoot it, pick up with E | Takes damage, can be destroyed, refund on pickup | UNTESTED |
| A5 | Abilities + movement | Tailwind mid-slide and mid-air | Speed never drops below current, no stuck state | UNTESTED |
| A6 | Respawn | Use abilities, reset | Cooldowns sensible after respawn, HUD correct | UNTESTED |

## 4. Match flow (short-match debug mode)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| F1 | Lobby countdown | Press Play, wait | Countdown 8 s, ship launches | UNTESTED |
| F2 | Drop and skydive | Jump from ship, dive and glide | Landing pose near ground, control returns | UNTESTED |
| F3 | Ring | Watch rounds | Preview then closing, damage ticks outside, bypasses shield | UNTESTED |
| F4 | Dummy eliminations | Wait | Ring eliminates dummy squads; feed shows placements | UNTESTED |
| F5 | Champion screen | Survive to the end | Champion screen, back to lobby after 10 s | UNTESTED |
| F6 | Repeated matches | Let 3 matches run back to back | No Output errors, no growing instance count (see P3) | UNTESTED |
| F7 | Death in match | Die in the ring | Eliminated, respawn in lobby, can join next match | UNTESTED |

## 5. Graphics presets

Take every screenshot from the same spots with the same camera so runs compare:
G-shot A = spawn looking at the course; B = lookdev area behind spawn; C = Coil Station interior from the door; D = map slice Saltworks; E = firing range from the start line in first person with Kestrel. Save as `docs/qa/screens/<commit>_<spot>_<preset>_<tier>.png`.

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| G1 | Lighting presets | ] through Frontier, Canyon, Glacier, Coast at spot A | Each applies, no leftover sky/atmosphere from the previous one | UNTESTED |
| G2 | Quality tiers | [ through all tiers at spot E while firing | Low hides decor and clouds; combat effects stay readable | UNTESTED |
| G3 | Interior zones | Walk into Coil Station | Lighting blends in, no black interior, back to normal outside | UNTESTED |
| G4 | Exposure | Look at the sun and at shade | No blown-out whites, shadows not crushed | UNTESTED |
| G5 | Materials | Spots C, D | No stretched textures, no missing materials | UNTESTED |
| G6 | Viewmodel | Spot E, all 3 weapons, ADS | No clipping into the camera, sights line up | UNTESTED |
| G7 | UI readability | All presets at spots A and C | HUD text readable on bright and dark backgrounds | UNTESTED |

## 6. Performance (record real numbers only)

Use **Ctrl+Shift+F1** (summary), **Ctrl+F6** (MicroProfiler), and the **Developer Console** (F9) Memory tab.

| # | Scenario | Measure | Result |
|---|---|---|---|
| P1 | Idle at spawn, High tier | FPS, frame time, memory (MB), `workspace:GetDescendants()` count | UNTESTED |
| P2 | 30 s full-auto at the firing range, High and Low | FPS min/avg, particle count, sound count | UNTESTED |
| P3 | Before/after 3 debug matches | Memory and instance count (should not grow) | UNTESTED |
| P4 | Coil Station interior | FPS and frame time | UNTESTED |
| P5 | Loading | Time from Play to control | UNTESTED |

Instance count snippet (paste in the Command Bar while playing):
```lua
print(#workspace:GetDescendants(), #game:GetService("Lighting"):GetDescendants())
```

## 7. Devices and UI

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| D1 | Resolutions | Device emulator: 1920×1080, 1366×768, 2560×1440, 21:9 | HUD inside safe area, nothing cut off | UNTESTED |
| D2 | Phone | Device emulator: a phone preset | Medium tier picked, touch controls usable | UNTESTED |
| D3 | Controller | Gamepad (if available): LB tactical, LB+RB ult, DPad up legend menu | All work | UNTESTED |

## 8. HUD and menu (PRs 13, 16, 20)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| H1 | Lobby HUD | Play, look around | Compass top centre turns with you, heading number matches; status panel top left; no debug text | UNTESTED |
| H2 | Vitals | Get shot by the firing range or ring | Shield cells empty from the right in tier colour, red-pink chip trails then drains, health bar slanted; edge flash blue on shield, red on health | UNTESTED |
| H3 | Low health | Stand in the ring until under 30% | Soft red pulsing screen edge; none / steady with Settings > Reduce flashes | UNTESTED |
| H4 | Weapon panel | Fire, reload, switch 1/2/3, B | Big magazine number, amber under 25%, red + "[R] RELOAD" at 0, slot underline moves, fire mode chip changes | UNTESTED |
| H5 | Abilities | Q, Z, wait | Icons in boxes, cooldown seconds when empty, pips for charges, READY pulse on ultimate | UNTESTED |
| H6 | Minimap in match | Debug match, land | Map shows hills and buildings (light = tall), turns with you, area names, purple ring + white next ring | UNTESTED |
| H7 | Location banner | Walk into Glasshouse | "ENTERING / GLASSHOUSE" under the compass for ~3 s; area name under the minimap | UNTESTED |
| H8 | Signs | Walk to an area landmark | Four small signs at the foot of the tower; no giant floating names | UNTESTED |
| H9 | Minimap zones | Pad to Coil Station, walk inside | Minimap shows the station floor plan zoomed in, no roof; hidden on the lobby course | UNTESTED |
| H10 | Menu | L, P, gamepad Select / B | LEGENDS / ARSENAL / SETTINGS tabs, mouse free, Play switches legend, Close works | UNTESTED |
| H11 | Settings | Change HUD size, FOV, minimap rotation, compass, reduce camera motion | Each takes effect immediately | UNTESTED |

## 9. Downed, revive, banners, beacons (spec 01; see docs/DOWNED.md for the setup)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| D1 | Test mode | Set Workspace attribute `DriftlineDownedTest` = true (and `DriftlineDownedBleedout` = 15), Play, finish the drop | Two blue dummy squadmates stand next to you | UNTESTED |
| D2 | Down + revive a dummy | Command bar on the server: `workspace:SetAttribute("DriftlineDownTestAction","down")`; walk up, hold E 5 s | Dummy gets "Revive" prompt, marker with seconds over it; after 5 s it stands with 20 health; let go early = nothing | UNTESTED |
| D3 | Bleedout, banner, beacon | Action `kill`, then take the banner (hold E 1 s), action `spawnbeacon`, hold E at the beacon 5 s | Banner + countdown marker, banner disappears when taken, beacon marker shows, dummy is back at the beacon | UNTESTED |
| D4 | You go down | Attribute `DriftlineDownTestTarget` = "self", action `down` | You crawl slowly, lower camera, red edge pulse, bleed bar with seconds, gun lowered, Q/Z do nothing, cannot jump/slide/sprint | UNTESTED |
| D5 | Real downing (2 players) | Test tab > 2 players, shoot your friend to 0 | They crawl instead of dying; you cannot hit them for shield damage; 100 shots of pool | UNTESTED |
| D6 | Real revive + pod | Friend revives you (hold E 5 s); let one die, carry banner to a beacon | 20 health after revive; pod falls with a trail, lands, invulnerable ~9 s | UNTESTED |
| D7 | Wipe | Down/kill everyone on a squad | Squad placement banner shows, end screen correct, banners vanish | UNTESTED |
| D8 | Spectate | Die while a squadmate lives | Camera follows a squadmate, arrows switch, banner timer shown, you do not respawn in the lobby | UNTESTED |
| D9 | Numbers | Play the above | Report crawl speed, revive range, pod time that feel wrong | UNTESTED |


## 11. Ping (`docs/PING.md`)

Keys: middle mouse or `G` (tap, double-tap, hold). Set Workspace boolean attribute `DriftlinePingTest = true` to get tagged test objects near the spawn.

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| P1 | Solo pings | Play solo in Studio; tap on the ground, double-tap, hold and pick each wheel sector, tap your own marker | Marker at once, red diamond after a double-tap, wheel places each kind, tapping your marker removes it, text line in the feed bottom left | UNTESTED |
| P2 | Items | Turn the test flag on, look at a test item or loot and tap | Marker with the item name in its rarity colour; the name matches the object | UNTESTED |
| P3 | Edge | Ping, then turn around and look up/down | Marker sticks to the screen edge with an arrow pointing to it, also behind you | UNTESTED |
| P4 | Squad | Test > Clients and Servers, 3 players, two in one squad | Squad sees the ping within a moment; the player in the other squad sees nothing; pinging a mate's marker adds a pip and a line | UNTESTED |
| P5 | Gamepad | RB tap, double-tap, hold with the right stick; LB+RB | Pings work; LB+RB casts the ultimate and does not ping | UNTESTED |
| P6 | Blocked | Open the menu (`P`), type in a text box | Middle mouse / `G` do nothing | UNTESTED |
| P7 | Skydive / downed | Ping while skydiving; ping while downed | 4-sector wheels; downed tap sends "need help" | UNTESTED |
| P8 | Minimap and compass | Ping a spot nearby | Small square on the minimap, triangle on the compass strip | UNTESTED |
| P9 | Settings | Settings > Communication: size, voice, feed, beam | Each takes effect at once | UNTESTED |
| P10 | Flood | Set `DriftlineSecurityTests = true`, start with a client | Server Output shows throttled "refused PingRequest" lines; no errors | UNTESTED |
| P11 | Feel | Play a match with friends | Report: is the wheel too slow/fast, are markers too big, are lifetimes right? | UNTESTED |


## 10. Loot and inventory (spec 02, `docs/LOOT.md`)

Start a debug match (see `docs/match-loop.md`). Keys: `F` pick up, `Tab` inventory, `1` `2` weapons, `3` fists, `4`-`7` Patch / Field kit / Cell / Battery.

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| E1 | Start empty | Start the match, jump, land | No weapon in hand on the ship, fists panel, 10 slots, no shield cells; lobby/training range still give the full loadout and endless ammo | UNTESTED |
| E2 | Loot on the ground | Land in Tidewall, Glasshouse or Old Observatory | Coloured items on the floor, tall light beams on purple/gold ones; fewer items outside the areas | UNTESTED |
| E3 | Pick up | Walk to an item, look at it | Prompt with name and rarity, `F` picks it up, "+" line in the feed; far items do nothing | UNTESTED |
| E4 | Gun and ammo | Pick up a gun and Light ammo, reload | Gun appears in hand, panel shows `mag / reserve`, reserve drops by what you load; empty reserve: `R` does nothing | UNTESTED |
| E5 | Swap weapon | Hold two guns, pick up a third | Active gun replaced and dropped with its magazine; pick it up again, magazine unchanged | UNTESTED |
| E6 | Heals | Get shot, press `4` / `6`, press the key again halfway | Progress bar fills, you walk slower, cancel works, count drops only when it finishes | UNTESTED |
| E7 | Armor | Pick up two armors, then a worse one | Better one swaps in, old one lands on the floor; a worse one says "better armor equipped", hold `F` swaps anyway | UNTESTED |
| E8 | Inventory screen | `Tab`, click an item, Drop / Use / Equip | Mouse free, list matches what you carry, drop puts the item at your feet, Tab closes | UNTESTED |
| E9 | Full inventory | Fill all slots with ammo, try one more item | "Inventory full" toast, item stays on the floor | UNTESTED |
| E11 | Death box | Die (ring or a dummy squad) with items | A glowing box lies where you fell, colour = best item; another player looks at it, presses `F`, list opens, clicking takes an item, "Take all" takes what fits, box disappears when empty | UNTESTED |
| E12 | Leave | Leave the match with items (Studio: second client) | One box drops, nothing duplicated | UNTESTED |
| E10 | Feel | Play a whole debug match | Is there too much or too little loot? Are the numbers fun? Report back | UNTESTED |

## 11. Squads and legend select (spec squads-dropship, PR A; see docs/SQUADS.md)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| Q1 | Squad forming | 3 clients, `DriftlineDebugMatch` off, `MinPlayersToStart` 2; start | The 3 players are one squad (same `SquadId`) | UNTESTED |
| Q2 | Party test hook | Set attribute `PartyId` = 1 on two players, start with 4 clients | The two share a squad, the others fill | UNTESTED |
| Q3 | Fill off | Both party members `FireServer("SetFill", false)` | They play as a duo | UNTESTED |
| Q4 | Invite by remote | Client A `FireServer("Invite", B.UserId)`, B `FireServer("AcceptInvite", A.UserId)` | Both show `LobbySquadId` > 0 | UNTESTED |
| Q5 | Legend select | Start a match | State LegendSelect, overlay with squad in pick order, countdown, turn highlight | UNTESTED |
| Q6 | Lock + taken | On your turn click a legend; the next player tries the same | Locked card greys with the name; the second pick is refused | UNTESTED |
| Q7 | Timeout | Do nothing on your turn | Auto-lock after 8 s (2 s in debug) | UNTESTED |
| Q8 | Jumpmaster | Finish select | Last picker has the jumpmaster banner and goes first in the ship | UNTESTED |
| Q9 | Disabled | `MatchConfig.LegendSelect.Enabled = false` | Straight to the ship as before | UNTESTED |
| Q10 | Security probe | Run with SecurityProbe | Server logs refused bad legend id / invite flood, no errors | UNTESTED |
| Q11 | Ship unlink | Aboard, press X as follower, jumpmaster presses Space | Jumpmaster leaves with the linked mates, you stay and can launch alone with Space | UNTESTED |
| Q12 | Hand-off | Jumpmaster presses H twice quickly | Role passes once (1 s cooldown) to the next linked slot, banner for the new one | UNTESTED |
| Q13 | Drop panel | Board the ship | Panel shows role + 3 rows, "Doors open in N", then "Auto-drop in N" in the last 10 s | UNTESTED |
| Q14 | Trails | Skydive with a squad and look at other squads | Own squad slot colours, others warm white, gone after landing | UNTESTED |
| Q15 | Squad cards | Land, get shot / shoot a mate (friendly fire off) | Cards show shield/health, distance, state; leaving mate shows LEFT | UNTESTED |
| Q16 | Nameplates | Stand behind a wall from a mate | Chevron + name through the wall, none for enemies, no Roblox default names | UNTESTED |
| Q17 | Formation gap | Teleport a follower 100 m away mid-dive | After 2 s follower is unlinked with a banner | UNTESTED |
| Q18 | Lobby panel | In the lobby press J with 2 clients | Panel with your squad, other players, Invite works, toast with Accept / Decline appears for the invitee, Fill toggle, Leave squad | UNTESTED |
| Q19 | Spectate | Die while a squadmate lives | Top bar "SPECTATING · name", arrows switch (server confirms), camera follows, far areas stream in (StreamingEnabled) | UNTESTED |
| Q20 | Leave match | Hold Backspace 1.5 s while spectating | Ring fills, you are back in the lobby, squad plays on, no more spectate | UNTESTED |
| Q21 | Squad out | Kill the last squadmate while you spectate | Spectate ends, end flow / placement as before | UNTESTED |
| Q22 | Legend select stage | Start a match with a menu open | Hovered legend appears on the stage, lineup during the 3 s reveal | UNTESTED |

## 12. Proving Yard firing range (specs firing-range, `docs/RANGE.md`)

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| R1 | Spawn and pad | Press Play, turn around, stand on the PROVING YARD pad | Pad with sign behind the spawn; you land at the shed entry, no streaming pause over 1 s | UNTESTED |
| R2 | Gate and shed | Walk the road to the gate and into the shed | Under 10 s sprinting; warm and cool lights, racks left, shelves and armor right, three consoles; no floating text anywhere | UNTESTED |
| R3 | Photo cams | Press `=` repeatedly in the range | Cams yard_firing_line, yard_shed, yard_gate, yard_overview show, HUD hidden; save 4 screenshots and run `tools/art/screenshot_metrics.py --region=full --sky` | UNTESTED |
| R4 | Pick up loot | In the shed press F on a rack gun, a shelf item, armor and a backpack | Items go into the inventory (empty before); the slot refills within 3 s | UNTESTED |
| R5 | Use items | Use the Shield battery and a Patch | They are consumed like in a match; armor tier shows on the shield bar | UNTESTED |
| R6 | Range mode ends | Walk outside the bounds for 3 s, or die | Back to the plain lobby loadout; no inventory UI | UNTESTED |
| R7 | Console K | Press K in the range | Panel opens, mouse free, gun does not fire; K or Esc closes it | UNTESTED |
| R8 | Leader only | Solo you are the leader: set Lane movement = Strafe, speed = Run, Lane shield = Red. With 2 clients, the second sees the rows read-only | Lane dummies strafe at run speed with a red shield; the second client cannot change anything and can press TAKE LEAD only after the leader was away 20 s | UNTESTED |
| R9 | Dummy bars | Shoot a lane dummy, then stop | Shield and health bars over it for 4 s, then gone; nothing over dummies you did not hit | UNTESTED |
| R10 | Dummy distances | Look at the lanes, towers, pit and yard pens | Lane dummies at 10/25/50/75/100 m, tower dummies at 12/24/36 high, one in the pit, yard dummies strafe; none inside props | UNTESTED |
| R11 | Steel plates | Shoot the plate stands at 50 m and 200 m | Head disc flashes gold, torso red, a damage number appears, steel tink; the stats strip counts shots but not hits | UNTESTED |
| R12 | Carriages | Watch the rails at 20/40/80 m; set Target speed Off/Slow/Fast/Random | Silhouettes slide with random reversals; Off parks them in the middle; two clients see the same positions | UNTESTED |
| R13 | Long field | Shoot the silhouettes on the 250 m and 300 m berms | They flash and show a number (damage drops with range as for the weapon) | UNTESTED |
| R14 | Stats strip | Fire 10 shots, knock a dummy, then press Reset stats | Strip shows SHOTS, HITS, ACC, HS, DMG, TTK; fades after 3 s without shooting; resets when you equip another weapon | UNTESTED |
| R15 | Infinite ammo | Console You > Infinite ammo On, reload several times, then Off | On: panel shows no reserve number and reloads never run dry; Off: ammo comes only from ammo items | UNTESTED |
| R16 | Legend console | Use the Change legend prompt, pick another legend | Legend select opens; inventory and weapons stay; abilities reset | UNTESTED |
| R17 | Bench console | Use the Attachments prompt in the shed | The N bench opens (attachments); N still works anywhere in the range | UNTESTED |
| R18 | Debug match | In the range press F6, then F7 | F6 starts the match with a fresh match inventory and no range items on the floor; F7 returns to the lobby; walking into the range re-enters range mode | UNTESTED |
| R19 | Coil Station | Go to the Coil Station pad (combat matrix S13) | Dummies spawn and look like training frames | UNTESTED |
| R20 | Performance | Stand on the firing line and in the shed, F3 overlay, High preset | 60 FPS or more; part count under 2,500 | UNTESTED |

## 13. Skinned first-person arms (spec 10, H3; import step J in `docs/ASSET_IMPORT.md`)

Set Workspace attribute `DL_ViewmodelDebug = true` first (Output prints framing numbers every 2 s).

| # | Test | Steps | Expected | Result |
|---|---|---|---|---|
| H1 | Import sanity | Import `KestrelArmsV3.fbx` (Rig Type Custom), put it at `DriftlineAssets.Arms.Kestrel`, Play | No `[Driftline] Arms 'Kestrel'` warning in Output; gloved hands and sleeves, not the blocks | UNTESTED |
| H2 | Fist check | Command bar, game running: curl the right index/middle/ring/pinky `_01_r` bones 70 degrees about X (snippet in ASSET_IMPORT step J, item 6.5) | Fingers curl towards the palm | UNTESTED |
| H3 | Framing FOV 80 | Hip, standing still, Kestrel AR | Debug line: muzzle x 58-62 / y 52-58 %, support hand x 60-72 / y 64-72 %, fov scale 1.198; hands read as gloved hands | UNTESTED |
| H4 | Framing FOV 70 and 100 | Settings > Field of View | Gun and hands keep the same size on screen (coverage within +-2 points), no stretch at 100 | UNTESTED |
| H5 | Trigger finger | Hold fire | Right index moves to the trigger and back, smoothly | UNTESTED |
| H6 | Reload reach | Reload (normal and empty) | Left arm bends to the mag and back, fingers open then close, no popping, elbow stays out of the view | UNTESTED |
| H7 | ADS | Aim down sights | Sight centred, arms do not cross the sight picture | UNTESTED |
| H8 | Other guns | Equip Wisp and Breaker | Hands still on the gun (rigid or skinned), no errors in Output; Breaker support hand rides the pump | UNTESTED |
| H9 | Sprint / slide | Sprint, slide, jump | No forearm clipping into the camera, arms follow the gun | UNTESTED |
| H10 | Equip clip | Switch weapon / respawn | Gun rises from below with a small overshoot, hands close on the gun at the end, no pop | UNTESTED |
| H11 | Reload clip | Reload with rounds left | Gun tilts, support hand goes to the magazine, pulls it down, brings it back, seat knock at 72 % of the reload, hand returns to the guard; reload duration unchanged | UNTESTED |
| H12 | Empty reload clip | Fire until empty, reload | As H11 plus the hand grabs the charging handle, pulls and lets it snap forward | UNTESTED |
| H13 | Inspect clip | Press T | Gun turns to show the left side, hand slides along the receiver, flips, taps the magazine, returns; cancel by firing or sprinting works | UNTESTED |
| H14 | Clip off | Set `GunplayConfig.Viewmodel.Ik.ClipsEnabled = false` (command bar before Play) and reload | The old procedural reload plays, no errors | UNTESTED |
