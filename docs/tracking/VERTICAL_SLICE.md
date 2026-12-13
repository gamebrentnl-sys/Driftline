# Vertical slice gate

The vertical slice is one small, finished-looking piece of Driftline that shows the intended final
quality. Until it passes, new locations, extra weapons and extra heroes stay at P2/P3 in the
[master backlog](MASTER_BACKLOG.md).

## What is in the slice

| Part | Choice | Why |
|---|---|---|
| Environment | **Coil Station benchmark interior** (corridor → reactor chamber → observation windows), reached from the blue pad behind spawn | It is the only space already built in the sci-fi style of the reference, and the graphics thread's benchmark interior builds on it |
| Weapon | **Kestrel AR** | Only weapon with a real model; already imported once |
| Hero | **Kestrel** (Skirmisher: Slipstream, Tailwind, Crosswind Gate) | Existing legend; the weapon shares the name and colours |
| Arms | Kestrel's own gloves and sleeves on the viewmodel | First-person is what the player sees 100% of the time |
| HUD | Health/shield, ammo, ability slots, hit feedback, compass/minimap, no debug text | The parts visible in the reference |
| Audio | Kestrel AR fire/reload, hit and shield-break cues, footsteps on metal, reactor room ambience | Minimum for combat to feel "real" |
| Targets | Dummies (with shield tiers) placed **inside** the interior (gunplay thread, G-07) | So shooting, feedback and abilities can be judged in the slice itself |

Not in the slice: the outdoor map, Tidewall/Observatory/Glasshouse, other weapons, other heroes,
main menu and cinematics. Those threads keep working, but the slice comes first when choices conflict.

## Gate checklist

"Code" = what Claude can verify (exists on `main`, CI green). "Studio" = what only the person can
verify by playing. A row passes when both are ticked. Backlog IDs in brackets.

| # | Requirement | Backlog | Code | Studio |
|---|---|---|---|---|
| 1 | Interior has layered geometry: panel seams, beveled trims, pipes, machinery, detailed floor and ceiling. No flat empty walls in the main sightlines | W-03, W-04, W-05 | ☑ partly (benchmark interior PR 25; Reactor, Crate, Console, DoorFrame, LightFixture, Vent meshes PR 39/43, import step F; walls/floors still part-built) | ☐ |
| 2 | PBR materials from the library on walls, floor, metal, glass and emissive parts (imported via `ASSET_IMPORT.md`) | M-03, M-08 | ☑ code (library + fallback, PR 15); import is the person's step | ☐ |
| 3 | Lighting: motivated cool blue/violet key light, warm orange accents, dark contact areas, no pop at the door (interior zone) | R-02, R-03, R-05 | ☑ partly (zones on main) | ☐ |
| 4 | Movement works everywhere in the slice: sprint, slide, slide-jump, mantle onto catwalks, no snagging on decor | M-07 | ☐ | ☐ |
| 5 | Kestrel AR reads as a premium asset: dark body, blue/yellow/cyan identity, detailed receiver, review renders committed | A-02, A-03 | ☑ (Kestrel v2, PR 41; import step G) | ☐ |
| 6 | Iron sights line up with where bullets go; ADS, reload, equip, sprint, slide poses with no jitter or snapping | A-04, A-05 | ☑ partly (layered viewmodel, PR 41; sight alignment not verified outside Studio) | ☐ |
| 7 | Kestrel gloves and sleeves on the viewmodel match the Kestrel hero palette | C-03, C-05 | ☑ (`HeroArms`, PR 41; import step E) | ☐ |
| 8 | Kestrel third-person model on the character (others see it; hitboxes unchanged). If animation upload is still blocked, a static-pose model on the R15 rig counts for the slice | C-04 | ☑ (PR 24; import step C; procedural animation stands in for authored clips) | ☐ |
| 9 | Shooting a dummy shows muzzle flash, tracer, impact, shield-hit, shield-break and elimination feedback, only after the server confirms | G-05, V-01..V-03 | ☑ flash, impacts, shield hit/break (PR 9, 26); dummies inside the interior (G-07) | ☐ |
| 10 | Tailwind and Crosswind Gate have readable, restrained VFX and sound | V-04, S-06 | ☑ (ability tells PR 26, ability sounds PR 34; sounds need import step D) | ☐ |
| 11 | HUD in the new design; debug readout hidden unless toggled | H-01, H-03 | ☑ (new HUD, F3 overlay, minimap zone for Coil Station: PRs 16, 20) | ☐ |
| 12 | Audio: Kestrel AR set, hit/shield-break cues, metal footsteps, reactor ambience that never masks footsteps | S-01, S-02, S-03, S-04, S-05 | ☑ (PR 34, synthesized; silent until import step D) | ☐ |
| 13 | Performance: ≥ 60 FPS on the person's PC on High in the reactor room during fire; Low preset noticeably cheaper | Q-01 | — | ☐ |
| 14 | Two-player Studio test: both see each other's shots, abilities and damage; no errors in Output | Q-05 | — | ☐ |
| 15 | Rubric score (graphics brief §56) recorded from a screenshot of the slice next to the reference | Q-04 | ☐ | ☐ |

## How the person tests the slice (once rows 1–12 are ticked under Code)

1. `git checkout main`, `git pull`, start `rojo serve`, connect in Studio.
2. Do every step in [`docs/ASSET_IMPORT.md`](../ASSET_IMPORT.md) that isn't done yet. Save the place.
3. Press Play, press **L** and pick Kestrel, step on the blue **TO COIL STATION** pad.
4. Walk the corridor into the reactor room. Slide, mantle onto the catwalk, shoot the dummies, use
   **Q** (Tailwind) and **Z** (Crosswind Gate).
5. Open **View → Performance Stats** and note the FPS on High and Low (press `[` to switch).
6. Take a screenshot in the reactor room and post it in the project chat.

## Current state

See the Code column above; it is updated on each re-scan. At the first scan (2026-12-13 05:20) the
slice was **not passable**: the benchmark interior, material import, weapon look fix, hero model,
new HUD and all audio were still in progress or planned.
