# Implementation log

Every change that reached `main`, in merge order, with what was actually verified. Times are
Europe/Amsterdam. "CI" means StyLua + Selene + Rojo build passed; it does not mean the feature was
played.

| When (12-13) | PR | Thread | What landed | Verified |
|---|---|---|---|---|
| 04:20 | #1 | movement | Rojo/CI setup; first-person movement controller (sprint, slide, slopes, mantle, coyote, fatigue, wall bounce, lurch, superglide, fall stun); greybox course | CI; person played twice and the reported slope/hill bugs were fixed |
| 04:21 | #2 | graphics | Lighting presets (Canyon/Glacier/Coast), quality tiers, lookdev area, first map slice | CI; person approved the lighting look |
| 04:22 | #3 | match | Battle royale loop: lobby, trios, drop ship, skydive, ring, champion; greybox arena | CI |
| 04:22 | #4 | gunplay | Projectile guns (Kestrel AR, Wisp SMG, Breaker SG), recoil, ADS, spread, shields, lag-compensated hits, HUD, firing range | CI |
| 04:25 | #5 | gunplay | Firing range moved back clear of the map-slice pad | CI |
| 04:29 | #6 | abilities | Legend/ability framework; Kestrel, Lumen, Halden; movement and squad hooks; ability test range | CI |
| 04:32 | #7 | gunplay | Damage-taken multiplier passives; deployables can be shot | CI |
| 04:43 | #8 | graphics | Blender-built Kestrel AR viewmodel with gloved arms; import pipeline with placeholder fallback | CI; person imported it and saw it in game |
| 04:47 | #9 | graphics | Weapon VFX: muzzle flash, sparks, dust, scorch marks, casings | CI |
| 04:48 | #10 | graphics | Sci-fi interior kit; Coil Station interior POI | CI |
| 05:02 | #11 | graphics | Frontier preset, interior lighting zones, Low–Cinematic presets | CI |
| 05:07 | #12 | graphics | Shared tracking docs (backlog, progress, bugs, assets, changelog, art direction, performance, next steps) | — |
| 05:09 | #13 | world | Floating area labels replaced by wayfinding signs; areas tagged as POIs | CI |
| 05:11 | #16 | HUD | HUD redesign: minimap from the arena geometry, compass, vitals, weapon panel, ability icons; debug readout moved behind F3 | CI |
| (this PR) | — | integration | Master backlog, vertical slice gate, project state, architecture, blockers, handoff; **fix: lookdev area moved out of the firing range lane** | CI; position change checked against every other area's bounds in code (not played) |
