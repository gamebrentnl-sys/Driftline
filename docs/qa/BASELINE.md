# QA baseline (2026-12-13)

Recorded before the QA thread changed anything. Use it to tell pre-existing
bugs from regressions.

## Version

- main at **`6374411`** (merge of PR 11, rendering foundation), 2026-12-13 04:02 UTC.
- CI on that commit: **green** (StyLua, Selene, Rojo build). The five CI runs before it were green too.
- Open PRs at the time: 12 (tracking docs), 13 (POI signs), 14 (hero palette). Merged since: 12, 13, 16 (HUD).

### Restoring this version

Every merge on main is a checkpoint. To go back to the baseline in a local copy:

```
git fetch origin
git checkout 6374411      # look around (detached)
git switch -c restore-baseline 6374411   # or start a branch from it
```

To undo a single merged PR on main without losing later work, revert its merge
commit on GitHub (the PR page has a Revert button), which opens a new PR.

## Static checks on the baseline (run in the QA container)

| Tool | Version | Result |
|---|---|---|
| StyLua `--check src` | 2.6.0 | pass |
| Selene (std `luau`, Roblox std not downloadable in the container) | 0.33.0 | 0 errors, 1 warning, 0 parse errors |
| Selene with the Roblox std | 0.33.0 | runs in CI only; green on `6374411` |
| Rojo build | 7.7.1 | pass, 17,688 lines of Luau in `src/` |
| luau-lsp analyze (Roblox definitions from luau-lsp 1.62.0) | 1.62.0 | 15 diagnostics, **0 syntax errors, 0 unknown requires, 0 unknown globals** |

## Known limitations of the baseline

- Movement is client-owned (no Server Authority yet), so a modified client can move freely.
- Sounds and ability VFX are greybox; SurfaceAppearance textures need uploaded assets.
- No lobby legend select yet; the L debug menu is the only way to switch legend.
- Pre-existing bugs found by review are in `docs/tracking/BUG_TRACKER.md` (Origin = pre-existing).

## Not measured (no Studio access from the QA thread)

Screenshots, frame rate, frame-time percentiles, memory, instance counts,
particle and sound counts, and network traffic all need Studio. Nothing is
recorded here rather than inventing numbers. `STUDIO_TEST_CHECKLIST.md` says
how to capture them so a later run has a real baseline.
