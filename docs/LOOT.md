# Loot, inventory and armor

Spec: [specs/02-loot-inventory.md](specs/02-loot-inventory.md). This page says what is built and which open choices
were decided. It grows with each of the five parts (A-E).

## Status

| Part | What | State |
|---|---|---|
| A | Catalog, config, pure rules, tests, reserve ammo in the ledger and state machine | built (Lune tested) |
| B | Server inventory, remotes, armor, match start state | planned |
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
| Fresh floor weapon | full magazine plus `WeaponComesWithMags` (2) extra magazines of ammo spawned next to it |
| Swap-on-pickup | a third weapon replaces the active one (or the slot the client names) and the old one drops with its magazine |
| Inventory mutation | `InventoryMath` mutates in place and returns a result, instead of returning a new table (cheaper; checks happen before writes) |
