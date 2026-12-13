# Next steps

## For the person (morning)
1. `git checkout main` then `git pull`.
2. Do the Studio steps in [../ASSET_IMPORT.md](../ASSET_IMPORT.md) (import list at the top).
3. Play: check the arena outdoors, the Coil Station (blue pad behind spawn), the Kestrel.
   Press `[` to cycle graphics presets, `]` for lighting presets.
4. Note anything wrong in BUG_TRACKER.md or tell Claude.

## Rolling back
Every phase is its own merged PR, so any one can be undone without losing the others:
- On GitHub, open the PR and press **Revert**, then merge the revert PR. Or ask Claude to do it.
- Full baseline before the overhaul: commit `817143b` on main
  (`git checkout 817143b` to look at it, without changing main).
- Imported Studio assets live in the place file. Before importing, save a copy of the place
  (File → Save to File As…) so you can go back.
