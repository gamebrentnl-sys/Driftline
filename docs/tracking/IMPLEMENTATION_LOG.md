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
| 05:15 | #18 | integration | Master backlog, vertical slice gate, project state, architecture, blockers, handoff; **fix: lookdev area moved out of the firing range lane** | CI; position checked against every other area's bounds in code (not played) |
| 05:18 | #17 | QA | Headless unit tests (Lune), static analysis, bug tracker, CI job | CI runs the tests |
| 05:18 | #20 | HUD | In-game menu (P): Legends, Arsenal, Settings; minimap zones | CI |
| 05:20 | #23 | QA | Module-load smoke test, HUD config tests | unit |
| 05:21 | #19 | networking | RemoteGuard (argument validation + rate limits), movement monitor, ability and match remote checks; fixed cooldown-reset exploit | unit (security tests) |
| 05:21 | #14 | characters | Hero palette data, first-person glove/sleeve specs | CI |
| 05:21 | #22 | HUD | Styled interaction prompts; HUD Studio test checklist | CI |
| 05:22 | #15 | graphics | PBR material library (12 sets), swatch FBX + command-bar script, `MaterialLibrary` fallback, asset registry | unit |
| 05:24 | #21 | gunplay | Weapon state machine, attachments, training bench, hit-validation security fixes | unit |
| 05:24 | #25 | graphics | Benchmark interior (corridor, sliding doors, reactor, observation windows), Luau smoke test, review renders, graphics preset picker | smoke test builds it headless; renders from Blender |
| 05:25 | #27 | networking | Docs: gunplay security findings marked fixed | — |
| 05:26 | #30 | QA | RemoteGuard tests; bug tracker update | unit |
| 05:26 | #26 | graphics | Shield hit/break effects, ability tell VFX | CI |
| 05:26 | #28 | HUD | Legends menu: role, callsign, accent | CI |
| 05:27 | — | integration | `main` CI went red once: GitHub returned 403 on the Rokit install script download (infrastructure, not code). One re-run passed | CI re-run |
| 05:28 | #24 | characters | Kestrel third-person character (Blender, 65 parts), procedural third-person animation, roster docs | CI |
| 05:29 | #31 | HUD | HUD hides while a frontend stage owns the camera | CI |
| 05:29 | #32 | QA | Interior smoke test runs in CI on the Roblox mock | CI |
| 05:32 | #29 | gunplay | Server-observed speed for the muzzle check; tracers on an unreliable remote with 600 m relevance; no weapon input while menu/bench open | unit (126 passed) |
| 05:32 | #35 | integration | **Fix: menu input leaked into movement** (gamepad B closed the menu and crouched). Menu sets `DL_MenuOpen` / `DL_MenuClosedAt`; MovementInput ignores input while open and for 0.2 s after closing | CI; not played |
| 05:34 | #37 | characters | Kestrel first-person arms re-posed to the weapon-space convention | CI |
| 05:37 | #33 | world | Tidewall benchmark location in the match arena, WorldKit, route validator, world art bible | unit (validator), not played |
| 05:40 | #34 | audio | Audio engine and 109 original synthesized sounds (weapons, footsteps, combat, abilities, UI, ambience, music) | CI; silent until imported |
| 05:42 | #40 | integration | Morning import checklist completed with the character, sounds and arms; docs re-scan | — |
| 05:42 | #38 | world | Glasshouse location | unit (validator) |
| 05:45 | #36 | frontend | Loading screen, 3D hangar main menu, Stage camera director + PresentationGate, legend/weapon staging, match intro, end screen with real MatchStats, branding | unit (134 locally) |
| 05:45 | #39 | graphics | Blender props with baked PBR (Reactor, Crate, Console), deployable looks, ShadowBudget per preset | smoke test |
| 05:45 | #42 | world | Old Observatory location | unit (validator) |
| 05:49 | #43 | graphics | DoorFrame, LightFixture, Vent mesh props; per-area bloom | smoke test |
| 05:52 | #44 | QA | CI installs tools via the GitHub API (fixes the raw.githubusercontent 403) | CI |
| 05:56 | #45 | world | Distant scenery, Tidewall exterior polish, zone profiles | CI |
| 06:00 | #41 | weapons | Kestrel v2, Wisp, Breaker with baked PBR; layered viewmodel (closed-form springs); HeroArms; 24-weapon concept sheet | smoke test at 30/60/144 FPS; unit |
| 06:05 | #46 | graphics | Tidewall machinery meshes (pump, sluice gates, hoist drums, valves, elbows); stray UV channel fix | smoke test |
| 06:20 | — | integration | Re-scan 3: no overlaps or input conflicts found (frontend Stage already sinks gameplay keys and anchors the character); B8 (viewmodel got no movement state) is fixed by PR 41 | code review |
| 06:18 | #47 | integration | Full Dutch handoff; state docs for PRs 36–46 | — |
| 06:18 | #48 | QA | B8 and B9 closed in the bug tracker | — |
| 06:40 | #49 | QA | Presentation tests (Stage/PresentationGate) and a lighting leak check | unit |
| 07:10 | — | integration | Re-scan 4: only QA test/doc PRs landed; no integration issues | — |
| 07:37 | #51 | QA | Final overnight QA report (`docs/qa/QA_REPORT.md`) | — |
