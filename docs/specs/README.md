# Build specs

Build-ready briefs for the features Driftline still lacks compared with a full battle royale. Each
spec is written so that a build thread can execute it without guessing: researched target
behaviour, exact scope, the existing files it plugs into, security rules, tuning values, acceptance
criteria, tests and a ready-to-paste build prompt.

Written by the spec thread (2026-12-13) from `main` at `a5066f7`. Specs do not change code.

## Index and build order

| # | Spec | Status | Depends on | Touches (owner today) |
|---|---|---|---|---|
| 01 | [Downed, revive, banners, respawn beacons](01-downed-revive-respawn.md) | Ready to build | none | `Gunplay/Combat` (gun), `Match/Roster`, `Match/MatchService` (match), new `Server/Downed/*` |
| 02 | [Loot, rarity, inventory, armor](02-loot-inventory.md) | Built (parts A-E merged; Studio untested, see docs/LOOT.md) | 01 only for the death box (can ship a stub) | `Gunplay/AmmoLedger`, `Combat` (shield), `GunplayConfig.Loadout`, HUD `WeaponPanel`, new `Server/Loot/*` |
| 03 | [Ping system](ping-system.md) | Built (docs/PING.md; Studio untested) | none | new `Server/Ping/*`, `Client/Ping/*`, additive hooks in HUD minimap/compass/settings |
| 04 | Trios with real players, jumpmaster | Planned | 01 | not written yet |
| 05 | [Full battle royale map](full-map.md) (+ 18 packages in [map/](map/)) | Ready to build (start with P0-A) | 02 (loot markers contract) | new `src/shared/Map/*`, `src/server/Map/*`, `src/server/Traversal/*`, `Match/Arena`, `Match/Ring*`, HUD minimap/compass, new `World/<Location>` modules |
| 06 | More weapons and legends | Planned | 02 | not written yet |
| 07 | Server movement correction (MV1) | Planned | none | not written yet |
| 08 | [Firing range (Proving Yard)](firing-range.md) | Ready to build (FR-A first) | none | new `src/*/Range/*`, `Gunplay/FiringRange`, one hook in `Gunplay/Projectiles`, `LightingZones`, `PhotoCams`; absorbs visual-art-pass T4 |
| 09 | [Weapon models at reference quality](weapon-models.md) (W0-W5) | Ready to build (W0 first; supersedes visual-art-pass T7) | none | `tools/blender/*` weapon pipeline, `build_kestrel/wisp/breaker.py`, `ImportedViewmodel`/`ViewmodelLooks` (W4), new `tools/roblox/*` |
| 10 | [First-person hands and third-person characters](hands-and-characters.md) | Building (H0 done; H1, C1, C2, C3 and H2 Kestrel arms v3 + hand poses merged; H3 next) | weapon-models spec for markers/world LOD (fallbacks exist) | new `Gunplay/SkinnedArms`, `ArmIK`, `ViewmodelFov`, `ClipPlayer`, `Characters/HeroBody`, `HandPoses`; `Viewmodel`, `HeroArms`, `HeroArmor`, `CharacterPresentation`; Blender `human_base.py` |
| 11 | [Main lobby](main-lobby.md) (LB-A..LB-E) | Built (LB-A to LB-E merged; Studio test pending, see docs/LOBBY.md) | none (uses UiTheme) | `Match/MatchService` (queue), `Frontend/Stage`, `HeroPreview`/`HeroPoses`, `Hangar`, new `src/*/Lobby/*`, `FrontendMain`, `MatchEnd` |
| 12 | [HUD and interface design system](hud-interface.md) | Ready to build (U0 first) | none (coordinates with 08 firing range) | new `src/shared/Ui/*`, `src/client/Ui/*`, every HUD module under `Hud/`, `Abilities/AbilityHud`, `Match/MatchHud`, `Loot/InventoryHud`, `Gunplay/GunplayHud` (look only) |
| 13 | [Proving Yard concept match (image 6)](range-concept-match.md) (RC-0..RC-7) | Ready to build (RC-0 first; Sonnet builder via Remote Control on the PC) | 08 built | `PhotoCams` (ConceptCam), `LightingZones` Yard/Shed, `Range/Quarry` -> new `Range/Coast`, new `Range/RangeArt`, Studio-owned `DriftlineAssets.Range.*` |

Build 01 and 02 as two threads at the same time only if the file-ownership table below is
respected. Safer: start 01 first (smaller, no new UI system), then 02. Both only add; they must not
rename anything listed under "Interfaces to keep stable" in `docs/tracking/ARCHITECTURE.md`.

## Shared rules for every build thread

1. **Original content only.** No Apex names, art, sounds, or item names. Mechanics may match
   (the ping mechanic is free to copy; revive, loot tiers and armor tiers are generic genre
   mechanics). Names in these specs are Driftline names.
2. **Server authority.** The client asks, the server decides and writes. Every new
   client-to-server remote goes through `Security/RemoteGuard` (type checks, ranges, limiter) and is
   added to the table in `docs/NETWORK_SECURITY.md`.
3. **Tuning in one Config module** under `src/shared/...`. No magic numbers in logic.
4. **Pure logic in its own module** under `src/shared` with no engine calls, so Lune can test it
   (`tests/specs/<Name>.spec.luau`, see `tests/README.md`). Engine-facing code stays thin.
5. **Studio is untested ground.** Claude cannot play. Each spec ends with a Studio checklist for
   the person (Windows, new to git). Do not mark anything "Tested" in the backlog without a Lune
   run or the person's confirmation.
6. **CI must be green**: `stylua src tests` (run twice on new files), `selene src` (warnings fail;
   use `UDim2.fromOffset/fromScale`), `rojo build`, `lune run tests/run`, security tests, luau-lsp
   static check. Then merge into `main` (standing wish of the person).
7. **Docs**: update `docs/tracking/MASTER_BACKLOG.md` rows you finish (new rows with the next free
   id), `docs/tracking/ARCHITECTURE.md` (subsystem table, interfaces, remotes), `CHANGELOG.md`,
   and add `docs/<feature>.md` describing what was built.
8. **Debug path in Studio.** Each feature gets a Studio-only switch (Workspace attribute) so the
   person can test alone: dummy squads that down and revive, a loot test room. Off on live servers
   (`RunService:IsStudio()` plus `DriftlineDisableCheats` honoured).
9. **Dutch to the person**, English in code and docs.

## File ownership and conflict map

| File or area | Specs that edit it | Rule |
|---|---|---|
| `src/server/Gunplay/Combat.luau` | 01 (lethal-damage interceptor), 02 (shield from inventory) | Add small, separate functions; 01 lands first. Do not change `applyDamage`'s signature or return type |
| `src/server/Match/Roster.luau`, `MatchService.luau` | 01, later 04 | Spec 01 owns the downed/dead split. Keep `MatchService:eliminate(player, cause)` working |
| `src/shared/Gunplay/GunplayConfig.luau` (`Loadout`, `ShieldTiers`) | 02 | `Loadout` stays as the Studio/training default; matches use the inventory |
| `src/client/Hud/*` | 01 (downed banner, revive bar), 02 (inventory panel) | New files per feature; `Vitals.luau` and `WeaponPanel.luau` get minimal hooks only |
| `src/shared/Match/MatchShared.luau` | 01 | Add attributes and events, never rename |
| Keys | 01: `E` hold (revive/pickup, shared with ability pickup via ProximityPrompt), 02: `Tab` inventory, `F` or `E` loot | See each spec's key table. Taken keys: Q, Z, E (abilities), L, P, N, B, R, 1-3, C, H, X, F3, `[` `]` |

## Spec template (copy for new specs)

```
# NN · Feature name
Status · Owner thread · Depends on · Written <date> from main <sha>
## 1. Goal and feel
## 2. Researched behaviour (with sources and confidence)
## 3. Scope / out of scope
## 4. Roblox constraints and APIs
## 5. Where it plugs in (files, interfaces)
## 6. Design: states, data, server/client split, remotes
## 7. Tuning table (Config keys and defaults)
## 8. Security and exploit cases
## 9. UI, audio, VFX hooks
## 10. Acceptance criteria
## 11. Tests (Lune) and Studio checklist
## 12. Task breakdown (PR-sized)
## 13. Build prompt (paste into the build thread)
```
