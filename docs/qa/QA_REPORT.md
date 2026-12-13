# QA report: overnight session, 2026-12-13

QA thread, 04:05–06:40 UTC (05:05–07:40 Amsterdam). Everything below was run
in a Linux container without Roblox Studio. **Nothing here was tested in a
real Roblox client**, so feel, visuals, frame rate, replication and device
behaviour are still unverified. No result, screenshot or performance number
in this report is estimated or invented.

## 1. Versions

| | Commit | Notes |
|---|---|---|
| Baseline | `6374411` (04:02 UTC) | PR 11 merged; CI green. Recorded in `BASELINE.md`. |
| Final | `92ba9cd` (06:10 UTC) | PR 50 merged; CI green. 126 commits and ~40 merged PRs after the baseline. |

Restore the baseline: `git switch -c restore-baseline 6374411` (see `BASELINE.md`).
Every merge on main is a checkpoint; a single PR can be undone with GitHub's Revert button.

## 2. What runs automatically now (every PR and every push to main)

| Check | Baseline | Final |
|---|---|---|
| StyLua format | src only | src + tests |
| Selene lint (Roblox std) | yes | yes |
| Rojo build | yes | yes |
| Lune unit tests on the Rojo-built place | **none** | **162 tests in 14 specs** |
| Module-load smoke (every ModuleScript required headlessly, every Script compiled) | none | yes |
| luau-lsp static analysis (fails on syntax errors, unknown requires, unknown globals) | none | yes |
| Interior builder smoke test on a Roblox mock (`tools/luau-smoke`) | none | yes |

QA wrote 90 of the 162 tests (Gunplay, Combat, Abilities, Match, Graphics,
Movement, Hud, ModuleLoad, Security, Presentation). The gunplay, audio,
characters and frontend threads added 72 more using the same runner.

## 3. Test results (final run on `92ba9cd`)

| Suite | Executed | Passed | Failed | Blocked |
|---|---|---|---|---|
| Lune unit and integration tests | 162 | 162 | 0 | 0 |
| luau-lsp hard errors (syntax / require / global) | 184 files | 0 errors | 0 | 0 |
| Interior smoke (Coil Station on mock) | 1 | 1 | 0 | 0 |
| StyLua check | 184 files + tests | pass | 0 | 0 |
| Selene (local, `luau` std) | 184 files | 0 errors, 1 warning | 0 | 0 |
| Selene (Roblox std) | CI only | green on `92ba9cd` | 0 | 0 |
| Studio checklist (`STUDIO_TEST_CHECKLIST.md`, ~60 cases + S1–S14) | 0 | – | – | **all blocked: needs Studio** |

What the automated tests prove and what they do not:
- They cover maths and data: shields, damage, recoil, spread, TTK range, ability charges and the ult meter, legend data, ring schedule (100 seeds), placements, lighting presets and tiers, movement maths, remote validators (NaN, infinity, sparse tables, rate limits), hit validation (B5, G1–G3), and a lighting re-apply leak check.
- Lune instances hold data only. No physics, rendering, networking or real input, so movement feel, viewmodel looks, replication and performance are **not** covered.

## 4. Before and after (static measurements only)

| Metric | Baseline `6374411` | Final `92ba9cd` |
|---|---|---|
| Luau files in `src/` | – | 184 |
| Lines of Luau in `src/` | 17,688 | 42,672 |
| Automated tests | 0 | 162 |
| luau-lsp diagnostics (report-only) | 15 | 20 |
| luau-lsp hard errors | 0 | 0 |
| Main CI runs that went red | 0 | 5, all at the tool-install step (B9), none from code; green since 04:56 UTC |
| Coil Station interior (mock count) | not built | 1,936 parts (385 colliding, 194 neon), 62 lights (32 with shadows) |

Frame rate, frame times, memory, instance counts in play, particle and sound
counts, network traffic and load time were **not measured**: they need Studio.
`STUDIO_TEST_CHECKLIST.md` section 6 says how to record them.

## 5. Issues (`docs/tracking/BUG_TRACKER.md`)

19 tracked. Severity: **P0 0 · P1 4 · P2 5 · P3 10**.

| State | Count | IDs |
|---|---|---|
| Fixed and verified here (tests or CI) | 3 | B3, B8, B9 |
| Fixed in code and covered by unit tests, Studio check pending | 4 | B5, G1, G2, G3 |
| Fixed in code, Studio check pending | 9 | B4/A1, A2, A3, M1, G4, G5, G6, G7, B2 |
| Mitigated only | 1 | MV1 (movement is logged, not corrected) |
| Open | 2 | B1 (Kestrel colours, weapons), B7 (type diagnostics, low priority) |

Found by QA: B4 (also found by the networking audit), B5, B6 (merged into G3), B7, B8, B9.
Regressions introduced during the night: B8 (viewmodel lost its movement input; fixed in PR 41) and B9 (CI). Everything else was already there at the baseline.

## 6. Release blockers (for a public test, not for Studio play)

1. **MV1 (P1)**: the server does not correct movement. Speed, teleport and fly hacks are only logged. The real fix is the planned Server Authority movement port.
2. **No Studio pass yet**: no fix in sections 5 is confirmed in a real client, and there is no performance baseline. Run the Studio checklist, at least sections 1, 2, 2b, 4 and 6.
3. **Placeholder content**: greybox sounds/VFX and SurfaceAppearance textures that need uploaded assets (`ASSET_REQUIREMENTS.md`).

No P0 issue is known.

## 7. Known limitations of this QA pass

- No Studio, so no screenshots, no performance numbers and no multiplayer test.
- Selene's Roblox standard library can't download in the container. It runs in CI only; locally the `luau` std was used.
- luau-lsp uses the Roblox API definitions shipped with luau-lsp 1.62.0. A newer Roblox API may be missing from them, so only hard errors fail CI.
- The Lune environment stubs some engine methods (`tests/lib/Env.luau`). A test that relies on a stub proves the logic, not the engine behaviour.

## 8. Recommended next QA steps

1. Run `STUDIO_TEST_CHECKLIST.md` sections 1, 2, 2b and 4 on main and write PASS/FAIL with the commit.
2. Record the performance baseline (section 6, P1–P5), so the next optimisation work has real numbers.
3. After the Server Authority movement port, add movement-simulation tests: `MovementMath` is already pure and testable.
4. Bring luau-lsp report-only diagnostics (B7) to zero file by file, then make CI strict.
