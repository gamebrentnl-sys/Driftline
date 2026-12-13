# Loot, inventory and armor

Spec: [specs/02-loot-inventory.md](specs/02-loot-inventory.md). This page says what is built and which open choices
were decided. It grows with each of the five parts (A-E).

## Status

| Part | What | State |
|---|---|---|
| A | Catalog, config, pure rules, tests, reserve ammo in the ledger and state machine | built (Lune tested) |
| B | Server inventory, remotes, armor, match start state | built; Lune tests for the ledger sync; **Studio untested**; off in matches |
| C | World loot spawner | planned |
| D | Inventory UI and prompts | planned |
| E | Death box, balance | planned |

## Part A: modules (`src/shared/Loot`)

- `ItemCatalog`: item ids are strings: weapons `Kestrel` `Wisp` `Breaker`; ammo `AmmoLight` `AmmoHeavy` `AmmoEnergy`
  `AmmoShell` `AmmoLong`; `Patch` `FieldKit` `Cell` `Battery`; `Armor1`-`Armor5` (= `GunplayConfig.ShieldTiers`);
  `Backpack1`-`Backpack3`. Weight 0 items (Heavy/Energy/Long ammo, red armor, attachments, grenades) never spawn.
- `LootConfig`: all numbers (stacks, use times, zones, budgets). Tune here only.
- `InventoryMath`: the one place that knows the inventory rules. Mutates the table you give it, never half-applies.
- `LootTables`: `rollPoint(tier, rng, {hot})`, `simulate(...)` (LootSim) for balancing.
- `LootNet`: remote names plus `diff` / `applyDiff` for the client mirror.
- Ammo: `AmmoLedger.infiniteReserve` and `WeaponStateMachine.infiniteReserve` default to true. A match turns them off
  and feeds the reserve from the inventory.

## Decisions on the open choices (spec marks them with a pencil)

| Choice | Decision |
|---|---|
| Armor swap rule | `PickupFillsShield = false`, `DroppedKeepsDamage = true`: armor keeps its remaining shield fraction |
| Weapon rarity | all three weapons Common in v1 (rarity only matters once attachments exist); armor tier = rarity |
| Fresh floor weapon | picked up with a full magazine; the spawner (part C) puts a pile of its ammo type next to it (`LootTables` adds that entry) |
| Swap-on-pickup | a third weapon replaces the active one (or the slot the client names) and the old one drops with its magazine |
| Inventory mutation | `InventoryMath` mutates in place and returns a result, instead of returning a new table (cheaper; checks happen before writes) |

## Part B: how the server side works (`src/server/Loot`)

- `Inventory` holds one `InventoryMath` table per player. **Active** means the inventory is the truth for weapons,
  reserve ammo and armor (live match with `LootConfig.EnabledInMatches`, or the Studio loot room). **Inactive** means
  the old behaviour: full loadout, endless ammo, purple shield. Respawning always starts a fresh gunplay state, which
  is inactive again.
- Every change goes through `Inventory.mutate`: pull from the AmmoLedger (reloads spend reserve, firing empties the
  magazine) -> change the table -> push to the ledger and character shield -> send a diff (coalesced 0.1 s). A full
  snapshot goes out on join, on activate and every 3 s while active.
- `LootService` listens to the player attribute `MatchAlive`, so `MatchService` needed no edit (deviation from the
  spec's edit table; less conflict with the downed/revive thread). Death boxes (part E) will hook the same place.
- Pickup/Drop/Use/EquipSlot/BoxTake all validate through `RemoteGuard` (see `NETWORK_SECURITY.md`). The Drop remote
  takes slot ids 1-16 for stacks, 101-102 for weapons and 201 for armor (small extension of the spec's 1-16).
- Matches stay as before until part D flips `LootConfig.EnabledInMatches` (no UI yet, so players would be unarmed).

### Studio loot room (try it alone)

1. Open the place in Studio, press Play.
2. In the Explorer select `Workspace`, in Properties click `Attributes` -> add a Boolean `DriftlineLootTest` = on.
3. Add a String attribute `DriftlineLootTestAction` and type `teleport` (Enter). You land in the room at (-3200, 5, -400).
   Other actions: `fill`, `clear`, `hurt`, `off`. The attribute empties itself after each action.
4. Without the UI (part D) you can only see the effects in the Explorer/Output: attributes `AmmoReserveLight` on your
   Player, `Shield`/`MaxShield` on your character, `DriftlineUsing` while an item is in use. Pickups need part D.
