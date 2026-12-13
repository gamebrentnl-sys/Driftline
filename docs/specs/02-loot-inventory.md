# 02 · Ground loot, rarity tiers, inventory, backpack and armor

Status: **Ready to build** · Depends on: nothing (spec 01's death box hook is optional) ·
Written 2026-12-13 from `main` `a5066f7` · Build threads: one thread, 5 PRs (section 12).
Index and shared rules: [README.md](README.md).

## 1. Goal and feel

Today every player spawns with all three weapons, infinite reserve ammo and a purple shield. A match
is therefore only shooting. This spec turns a match into a **scavenge → fight → re-supply loop**:
land with nothing, pick up weapons, ammo, armor and heals from the ground, manage a small
inventory, and loot the death box of whoever you beat.

Feel targets (genre-standard):

- Looting is quick and readable: walk up, the nearest item gets a prompt, one press picks it up;
  rarity is clear from colour and a light beam at a distance.
- Inventory pressure creates decisions: limited slots, stack limits, ammo types, two weapon slots.
- Armor and healing are consumed with a time cost that you can be killed during, which makes
  "heal now or keep fighting" a decision. Using an item can be cancelled by switching or being forced.
- Better loot is where the risk is (hot zones, high-tier zones, death boxes).

## 2. Researched behaviour

Sources read 2026-12-13: [Ammo](https://apexlegends.wiki.gg/wiki/Ammo),
[Backpack](https://apexlegends.wiki.gg/wiki/Backpack), [Health](https://apexlegends.wiki.gg/wiki/Health),
[Helmet](https://apexlegends.wiki.gg/wiki/Helmet), [Loot](https://apexlegends.wiki.gg/wiki/Loot),
[Evo armor guide (SI)](https://www.si.com/esports/apex-legends/evo-armor-season-20-guide),
[esports.gg inventory guide](https://esports.gg/guides/apex-legends/inventory-management-apex-legends).
✔ = read on the page, ≈ community or older figure, ✎ = our decision.

| Topic | Reference | Driftline decision |
|---|---|---|
| Ammo pickup / stack per slot, current | Energy 18 / 54, Heavy 20 / 60, Light 20 / 60 (stack cut from 72 on 2026-05-05), Shotgun 10 / 20, Sniper 14 / 28 ✔ | Same shape, our names (see 7). One stack slot holds a stack, extra ammo takes another slot |
| Weapon pickup ammo | "pickup with weapon" is double ✔ | A floor weapon comes with 2 magazines worth of matching ammo |
| Inventory slots | 10 base; backpack L1/L2/L3 → 12/14/16 ✔ (L4 "Deep Pockets" raises battery/medkit stack 2→3) | 10 / 12 / 14 / 16 (L3 is the top for v1; L4 follows later) |
| Consumable use time | Syringe 25 hp 4 s; Med kit full hp 8 s; Shield cell 25 shield 2.5 s; Shield battery full shield 5 s; Phoenix kit all 10 s ✔ | Syringe (Patch), Med kit (Field kit), Cell, Battery as in 7. Phoenix kit left out v1 |
| Consumable stack per slot | syringe/cell 4, battery/medkit 2, phoenix 1, grenades 1 ≈ (older guide) | same ≈ |
| Body armor | Classic white/blue/purple/gold/red tiers; Evo armor (levels by damage dealt) and no ground armor since Season 20; Shield Cores in death boxes ✔ | Classic ground armor, tiers 1-5 with the capacities already in `GunplayConfig.ShieldTiers` (50/75/100/100/125). Evo is a later spec |
| Helmets | Headshot reduction removed in Season 24 (Feb 2025) ✔ | **No helmets**. Do not add them |
| Ground loot zones | Basic / Mid / High tier zones set higher-rarity chance; one random Hot Zone per match with better loot ✔; supply bins hold loot; batteries/med kits/ammo not on ground in some modes | We place everything on the ground and in bins; zones tiered ✎; one Hot Zone per match (with `HotZone.Enabled`) |
| Death box | Player's items dropped at death; box colour by best item (not on Loot page) ≈ | Death box with the player's whole inventory; beam colour = best rarity |
| Rarity | Common, Rare, Epic, Legendary (colours white, blue, purple, gold); Mythic exists for special items ✔ | White, Blue, Purple, Gold; Mythic out of scope |

Honest gaps: spawn **rates** and exact quantities per zone are not public. The build thread tunes
`LootConfig.Zones` by simulation (see section 11, `LootSim` in Lune) toward the targets in 7 and the
person's feedback. Weapon-specific attachment compatibility already exists in
`shared/Gunplay/Attachments.luau`.

## 3. Scope and out of scope

In scope:

1. **Item catalog** (`ItemCatalog`): weapons, ammo (5 types), heals, armor, backpack, and a
   placeholder for attachments and grenades (defined, not spawned in v1).
2. **Server-authoritative inventory** per player: slot count, stacks, 2 weapon slots, equipped
   armor, backpack tier, ammo reserve.
3. **Reserve ammo**: reloading consumes reserve ammo (partial reloads allowed); a weapon with
   an empty reserve cannot reload. Training range and lobby keep infinite ammo (flag).
4. **World loot**: spawn tables per zone, spawn at match start, rarity by zone tier, hot zone,
   supply bins, loot points, floor models with beams, despawn when picked.
5. **Pick up, swap, drop, use, equip**: prompts and an inventory screen (`Tab`), drag-free (click
   to drop/use) for v1, controller friendly list.
6. **Use items**: timed use with progress bar, cancel on switch/jump rules, server timers.
7. **Armor**: pick up a better armor to swap (old one drops), armor tiers through `Combat.setShield`.
8. **Death box**: when a player dies for good, their inventory becomes a lootable box (via the
   spec 01 hook `Downed.onDeathBox`, or a standalone call if spec 01 is not merged yet).
9. **Match start state**: match players spawn on the ship with **no weapons**, 10 slots, no
   armor (tier 0), fists only. Training range, lobby and Studio debug keep the full loadout.
10. HUD: inventory panel, ammo/reserve in the weapon panel, armor and consumable bar,
    pickup prompts, rarity colours, "inventory full" feedback, pings are not required.
11. Studio test mode: a loot room and a command to fill/clear inventory.
12. Lune tests, docs, security entries.

Out of scope (leave hooks): evo armor, shield cores, helmets (not in current genre reference),
grenades and ordnance (catalog entries exist, spawn rate 0), attachments on the ground (v1.5 is
PR E, because `Attachments.AllowInMatches` is deliberately false), supply drops from the air,
loot tick/vault/map-specific spawners, crafting, vending, ping integration (spec 03), trading
between squadmates (follow-up), saving inventories (no persistence exists).

## 4. Roblox constraints and APIs

1. **Authority.** The inventory is a server table. The client only asks. Replicate the state with a
   dedicated RemoteEvent that sends **diffs** (rate-limited) and a full snapshot on join/respawn.
   Do not use `Player` attributes per slot (cost and clutter); a snapshot table over a remote is
   better. The weapon panel needs only a few attributes (`AmmoReserveLight`, … per ammo type).
2. **Pickup input.** Use `ProximityPrompt` for the *nearest* item: one prompt per floor item would be
   hundreds of prompts. Instead use **one client-side raycast/region scan** to select the best item
   (nearest within 7 studs, line of sight not required, cone preferred) and a single key `E`
   (gamepad `X`/`ButtonX` conflicts with reload; use `ButtonA` hold) that sends `Pickup(itemId)`.
   Server re-validates distance (≤ 10 studs) and item existence. Floor items are anchored,
   `CanCollide = false`, `CanQuery = true`, collision group `DriftlineEffects` so bullets pass.
3. **Streaming.** Roblox `StreamingEnabled` is not used in this repo. Keep the number of floor
   loot parts under ~1500 (budget in 7) and use `CollectionService` tag `DriftlineLoot`. Spawn per
   zone, parts only (a `Part` + a billboard-less beam made of one thin neon `Part`), no
   per-item `Highlight` (limit 31 per player).
4. **Beams.** Use cheap neon parts or `Beam` objects only for Epic+ items, hide beams beyond
   `Loot.BeamDistance` (client toggles `Transparency` by distance with one 5 Hz loop).
5. **Weapon equipping.** Currently `GunplayConfig.Loadout` and key bindings 1-3 define weapons on
   both client and server (`GunplayController`, `AmmoLedger.new(getStats, loadout, ...)`). The new
   per-player loadout comes from the inventory. `AmmoLedger` needs `setLoadout`, `reserve` per ammo
   type and `reload` rules; `WeaponStateMachine` needs `setReserve` (client mirror). Both are pure
   shared modules with tests; keep their existing public functions.
6. **Dummies and `Combat`.** Dummies use `Combat.setShield` and are unaffected.
7. **Performance.** Spawn loot in `task.defer` batches of 60 parts per frame at match start (map
   authoring is lobby time anyway). Keep a server table `LootRegistry.byId` with spatial hash
   (cells of 24 studs) to answer "what is near position p" cheaply.
8. **UI toolkit.** Reuse `Hud/HudStyle`, `Hud/Icons` (line-art) and `Menu/MenuKit` for panels. The
   in-game menu already sets `DL_MenuOpen`; the inventory screen must set the same flag family
   (`DL_InventoryOpen`) and free the mouse with `Modal` like `Menu` does.

## 5. Where it plugs in

Read first: `src/shared/Gunplay/AmmoLedger.luau`, `WeaponStateMachine.luau`, `GunplayConfig.luau`
(`Loadout`, `ShieldTiers`, `Weapons`), `src/server/Gunplay/GunplayServer.luau` (`freshState`,
`onEquip`, `onReload`, `onFire`), `src/server/Gunplay/Combat.luau` (`setShield`),
`src/client/Gunplay/GunplayController.luau` (loadout keys, `refill`, reload flow),
`src/client/Hud/WeaponPanel.luau`, `Vitals.luau`, `src/client/Menu/Menu.luau` and `MenuKit.luau`,
`src/server/Match/MatchService.luau` (match start, `_runMatch`), `src/server/Match/Arena.luau`
(arena parts, minimap), `src/shared/Match/MatchConfig.luau`, `src/server/Security/RemoteGuard.luau`,
`docs/HUD.md`, `docs/NETWORK_SECURITY.md`, `docs/weapons/ARSENAL.md`, `docs/MAP.md`.

New files:

```
src/shared/Loot/ItemCatalog.luau        ids, kinds, rarity, names, stack sizes, use times, slot cost
src/shared/Loot/LootConfig.luau         every spawn/inventory number (section 7)
src/shared/Loot/InventoryMath.luau      pure: add/remove/stack/swap/drop, slot accounting, armor swap
src/shared/Loot/LootTables.luau         pure: weighted spawn tables per zone tier, hot zone, seeded
src/shared/Loot/LootNet.luau            remote names, snapshot/diff shapes
src/server/Loot/Inventory.luau          per-player inventory service (uses InventoryMath)
src/server/Loot/LootSpawner.luau        world loot at match start, bins, hot zone, despawn
src/server/Loot/LootRegistry.luau       spatial hash of floor items
src/server/Loot/UseItems.luau           timed consumables, cancel rules
src/server/Loot/DeathBox.luau           box from an inventory; exported `DeathBox.drop(player or combatant, position)`
src/server/Loot/TestRoom.luau           Studio loot room and fill/clear actions
src/server/LootMain.server.luau         entry
src/client/Loot/LootScanner.luau        nearest-item selection, prompt, beams
src/client/Loot/InventoryScreen.luau    Tab panel
src/client/Loot/InventoryHud.luau       consumables/armor bar, use progress, pickup feed
src/client/LootMain.client.luau         entry
tests/specs/Loot.spec.luau
docs/LOOT.md
```

Edits to existing files (list them in the PR):

| File | Edit |
|---|---|
| `shared/Gunplay/AmmoLedger.luau` | Add `reserve: {[ammoType]: number}`, `AmmoLedger:setLoadout(list)`, `AmmoLedger:grantAmmo(type, n)`; `reload` computes `need = MagSize - mag` and takes `min(need, reserve)` at `MagIn` (infinite when `infiniteReserve`). Keep all existing signatures; default `infiniteReserve = true` so existing tests pass |
| `shared/Gunplay/WeaponStateMachine.luau` | `setReserve(ammoType, n)`, `reserveOf`, and `reload` refuses when reserve is 0 (only when not infinite). Client mirrors server numbers from the snapshot |
| `shared/Gunplay/GunplayConfig.luau` | `AmmoType` per weapon (`Kestrel = "Light"`, `Wisp = "Light"`, `Breaker = "Shell"`), `Loadout` stays as the default for training; new flag `InfiniteReserveOutsideMatch = true` |
| `server/Gunplay/GunplayServer.luau` | `freshState` builds the ledger from the inventory when `MatchAlive` is true, otherwise from `Loadout` with infinite reserve. Export `GunplayServer.getLedger(player)` for `Inventory`. Equip is allowed only for weapons the inventory holds. `onReload` calls the new ledger rules and pushes `AmmoCorrected` |
| `server/Gunplay/Combat.luau` | Add `Combat.getArmorTier(character)` thin wrapper; armor swap uses the existing `setShield(character, tier, fill)` (`fill = false` on pickup: a new armor comes with **full** capacity of that tier ✎, config `Armor.PickupFillsShield = true`). No change to `applyDamage` |
| `client/Gunplay/GunplayController.luau` | Weapon slots 1-2 follow the inventory (keys `1`, `2`); key `3` = fists/unarmed in matches; no weapon equipped by default at match start; `GunplayConfig.Loadout` only used when `DL_TrainingMode` or outside a match; read `reserve` for the HUD |
| `client/Hud/WeaponPanel.luau` | Show `ammo / reserve`; pass `reserve` in the info table (additive field). No restyle |
| `client/Hud/Vitals.luau` | Armor tier colour from `ShieldTier` (already used) plus use-progress overlay (read `InventoryHud` state) |
| `server/Match/MatchService.luau` | At match start call `Inventory.beginMatch(players)` (clear, give nothing) and `LootSpawner.spawn(settings, rng)`; at end `LootSpawner.clear()`; on permanent elimination call `DeathBox.drop`. If spec 01 is merged, use its hook `Downed.onDeathBox`; otherwise call from `_eliminateCombatant` |
| `server/Gunplay/FiringRange.luau`, training bench | Unchanged (infinite reserve outside matches) |
| `server/Match/Dummies.luau` | Dummies drop nothing in v1 (optional later: random loot for the debug mode) |
| `docs/*` | `NETWORK_SECURITY.md` (new remotes), `ARCHITECTURE.md`, `MASTER_BACKLOG.md` rows, `CHANGELOG.md`, new `docs/LOOT.md`, Studio checklist |

Contract other threads rely on (keep stable): `Inventory.get(player)` snapshot shape,
`DeathBox.drop(owner, cframe)`, attributes `AmmoReserve<Type>` (player), `ShieldTier` / `MaxShield`
(character, unchanged), `LootNet` remote names.

## 6. Design

### 6.1 Items

```
Weapon      Kestrel (AR, Light), Wisp (SMG, Light), Breaker (shotgun, Shell)    rarity gates attachments later
Ammo        Light, Heavy, Energy, Shell, Long (Heavy/Energy/Long: no weapon yet, spawn at 0 weight)
Heal        Patch (syringe, +25 hp, 4 s, stack 4), Field kit (med kit, full hp, 8 s, stack 2)
Shield      Cell (+25 shield, 2.5 s, stack 4), Battery (full shield, 5 s, stack 2)
Armor       Tier 1-4 (white/blue/purple/gold) from ShieldTiers; red (5) = crate-only later
Backpack    Tier 1-3
Attachment  defined in catalog, spawn weight 0 in v1
Grenade     defined, spawn weight 0 in v1
```

Names are placeholders; the person may rename. Icons from `Icons.luau` (line-art) in rarity colours.

### 6.2 Inventory model

`InventoryMath` pure functions on a plain table:
`{ backpack = 0..3, slots = {{ id, count }...}, weapons = { w1, w2 }, armorTier = 0..5, activeWeapon = 1|2|0 }`.

- `slotCapacity(backpack)` = 10/12/14/16.
- `add(inv, itemId, count) -> leftover` fills existing stacks first (stack size from the
  catalog), then new slots; weapons go to a free weapon slot; armor goes to `armorTier` if better
  (old tier becomes a floor drop at the player's feet) else is refused; backpack replaces and
  grows slots (smaller bag cannot hold the extra: the overflow slots are **dropped**).
- `remove`, `drop(inv, slotIndex, count)`, `swapWeapon(inv, newWeaponId)` (drops the current if both
  slots full: the equipped one, or the one the player chooses), `use(inv, itemId)` returns the effect
  record for `UseItems`.
- Ammo is **slot-based** (60 per slot) to match the reference's inventory pressure. Ammo in the
  weapon's magazine is the ledger; reserve is the sum of that ammo type in slots, so inventory is
  the single source of truth and the HUD number is the same number.
- All functions are pure and return a new state or an error code; the server applies results and
  broadcasts a diff.

### 6.3 Floor loot and zones

`LootTables` (pure, seeded `Random`): `rollItem(zoneTier, rng)` with weights, `rollZone(zoneDef, rng)` returns
`{ { itemId, count, rarity, offset } }` placing items at the zone's loot points. Zone tiers (names agreed with the map spec): `Low`,
`Mid`, `High`, plus `HotZone` (one random zone per match when `HotZone.Enabled`). Loot spots are
**placed by the map spec**: invisible anchored `Part`s or `Attachment`s tagged `DriftlineLootSpot` with
attributes `LootKind` (`Floor`, `Bin`, `Rack`, `Vault`, `CarePackageSite`), `LootTier` (`Low`, `Mid`, `High`)
and `Poi` (area name); each POI folder also has `DriftlineLootTier`. `LootSpawner` reads them from
`CollectionService` on the server and never expects map builders to spawn loot. Bin spots reserve a
4 x 2.5 x 2.5 stud footprint facing `+LookVector` for our supply-bin model. Until the map lands
`LootSpawner` generates loot points procedurally inside the existing greybox arena: a jittered grid
inside every `DriftlinePoi` folder radius and around Tidewall, Observatory and Glasshouse
(`World/` modules already tag their areas; read `Arena.luau` and `World/init.luau` for the names)
plus sparse wilderness points).

Rules: a loot point holds 1-3 items (a weapon with ammo, a heal, a shield, ...) with a
"category roll" first (weapon 20%, ammo 30%, heal 18%, shield 14%, armor 10%, backpack 5%,
other 3% ✎) and a rarity roll by tier. Supply bins: a bin model opens (a prompt `Open`) and drops
its loot on the ground (v1 may spawn items directly). Density target: about 1 item per 900 m² in
Low, 1 per 450 in Mid, 1 per 250 in High ✎; total floor parts < 1500 for the 1.2 km arena.

### 6.4 Pickup flow

1. `LootScanner` (client) picks the best candidate each frame from `CollectionService:GetTagged("DriftlineLoot")`
   within 12 studs using the registry's local cache (client keeps only items near it: the server
   streams a **list of nearby item ids and positions every 0.5 s** in a `LootNear` remote, up to 30
   entries, rather than the client scanning tagged parts; this also lets us keep loot parts server-
   only for hidden-information reasons later).
2. The prompt shows name, rarity, count and the key. Press = `Pickup(itemId)`.
3. Server: validates item still exists, distance ≤ 10 studs to the player's root, player standing
   (not downed, not in ship/skydive), not in a use-item, rate limit 8/s. `InventoryMath.add`:
   success removes the floor item and sends a diff; failure (full) sends a rejection reason that
   shows "Inventory full". Partial stacks pick up what fits and update the floor item count.
4. Weapons: if both slots are occupied, pickup **swaps** with the active weapon (the old weapon
   drops with its magazine contents ✎ tracked as `item.mag`).
5. Ammo auto-pickup (walk over) is off in v1; one key for everything.

### 6.5 Using items

`UseItems`: request `Use(itemId)` (key per slot hotbar: `4` Patch, `5` Field kit, `6` Cell, `7` Battery,
or a radial from the screen; controller: d-pad), server starts a timer for the catalog
`useTime`, sets character attribute `DriftlineUsing = itemId` and `DriftlineUseEndsAt` (HUD
progress), applies effect at the end with `Humanoid.Health`/`Combat.setShield`... **through Combat**
(`Combat.heal(character, amount)` and `Combat.addShield(character, amount)` small additions so
the match HUD sees consistent attributes). Cancel on: weapon switch, starting to sprint/slide is
**allowed** to continue (Apex lets you move while healing at reduced speed ✎ speedMultiplier 0.7
through `MovementModifiers`), getting downed, firing a weapon, request cancelled by client `Use(nil)`.
Healing past max wastes the rest. A Battery also tops up the shield only to the current armor's
max. Consumable counts decrement when the effect applies, not at start.

### 6.6 Armor

Armor pickup on the floor shows its tier colour. Pick up when `tier > current`: swap. When the
equipped tier is higher or equal: the pickup is refused with "Better armor equipped" unless the
player holds the key to swap (hold E 0.4 s). Dropped armor keeps the **remaining shield fraction**
(`Armor.DroppedKeepsDamage = true` ✎ so people cannot swap to refill; the dropped piece spawns as
full only if `PickupFillsShield` true. **Choose one:** default `PickupFillsShield = false`,
`DroppedKeepsDamage = true`, which is the stricter, more Apex-like rule since swapping armor in a
fight never fully heals). Implementation: store `shieldFraction` in the floor item.

### 6.7 Death box

`DeathBox.drop(owner, cframe)` builds a box `Part`/model (tag `DriftlineLoot`, kind `Box`) holding
a copy of the owner's inventory (weapons with `mag`, armor, ammo, consumables, backpack) and
removes it from the dead player. Opening is the same pickup prompt but takes the whole list through
`InventoryScreen`'s "Loot box" side panel (v1: simple list; click to take; "take all" key). Box
despawns after `DeathBox.LifetimeSeconds` (300 ✎) or when empty. Beam colour = best item rarity.
In spec 01's flow the box is created when a player dies for good; with the banner the squad can
also loot it. The banner is separate.

### 6.8 Remotes (new, all `RemoteEvent`)

| Remote | Direction | Payload | Guard |
|---|---|---|---|
| `Pickup` | C→S | `itemId: number` | `isInteger(1, 2^31)`, limiter 8/s burst 12, distance + existence on the server |
| `Drop` | C→S | `slotIndex: 1..16`, `count: 1..stack` | `isInteger` ranges, limiter 6/s |
| `Use` | C→S | `itemId: string` from the `Heal`/`Shield` set, or `nil` to cancel | `isOneOf(CatalogUsable)`, limiter 4/s |
| `EquipSlot` | C→S | `1`, `2` or `0` | `isOneOf`, limiter 6/s |
| `BoxTake` | C→S | `boxId: number`, `entryIndex: 1..32` | integer ranges, distance ≤ 10, limiter 8/s |
| `InventorySnapshot` | S→C | full table (on join, respawn, 3 s resync) | — |
| `InventoryDiff` | S→C | op list | server-side coalescing ≥ 0.1 s |
| `LootNear` | S→C | up to 30 `{ id, kind, rarity, pos, count }` | server throttle 2 Hz per player |

All C→S handlers use `RemoteGuard` and are added to `docs/NETWORK_SECURITY.md`.

## 7. Tuning table (`LootConfig`)

```lua
Inventory = { BaseSlots = 10, BackpackSlots = { 12, 14, 16 }, WeaponSlots = 2 },
Stacks = { Light = 60, Heavy = 60, Energy = 54, Shell = 20, Long = 28,
           Patch = 4, FieldKit = 2, Cell = 4, Battery = 2 },
FloorAmmo = { Light = 20, Heavy = 20, Energy = 18, Shell = 10, Long = 14 }, -- per pickup, ✔ shape
WeaponComesWithMags = 2,
Use = { Patch = { Heal = 25, Time = 4 }, FieldKit = { HealFull = true, Time = 8 },
        Cell = { Shield = 25, Time = 2.5 }, Battery = { ShieldFull = true, Time = 5 },
        MoveSpeedMultiplier = 0.7 },
Armor = { PickupFillsShield = false, DroppedKeepsDamage = true, SwapHoldSeconds = 0.4 },
Pickup = { MaxDistance = 10, ScanDistance = 12, CooldownSeconds = 0.12 },
Zones = { Low = { ... weights ... }, Mid = { ... }, High = { ... }, HotZone = { Enabled = true, BonusRolls = 2 } },
Beams = { MinRarity = "Epic", Distance = 120 },
Budget = { MaxFloorParts = 1500, SpawnBatch = 60 },
DeathBox = { LifetimeSeconds = 300, MaxEntries = 32 },
StartingKit = { Match = {}, Training = "Loadout" },
```

Rarity colours come from `HudConfig`/`GunplayConfig.ShieldTiers` (white 235, blue 45/155/255,
purple 175/85/255, gold 255/205/50) so loot, shields and HUD match.

## 8. Security and exploit cases

| Case | Rule |
|---|---|
| Pick up from across the map | Server distance ≤ 10 to the item and to the player's root; reject and log |
| Duplicate pickup of one item (two players, double click) | Server removes the item atomically before replying; second request finds nothing |
| Item id guessing | Item ids are server counters; unknown ids rejected; `LootNear` only lists nearby items |
| Duplicate/negative/huge counts in `Drop` | Integer ranges, clamp to the stack, server derives counts from its inventory |
| Use an item you do not have | Server checks the count at start and at completion |
| Heal by spamming Use | One use at a time, `Use` limiter, cancel resets progress |
| Reload with ammo you do not have | Server ledger/inventory is the only source; client reserve is display only; `AmmoCorrected` pushes truth |
| Equip a weapon not owned | `onEquip` checks the inventory |
| Weapon-swap exploit to refill magazine | Weapon items carry their `mag`; dropping and re-picking keeps it |
| Armor swap to refill shield | `DroppedKeepsDamage` |
| Inventory dupe via death + leave | `PlayerRemoving` drops a box exactly once (flag on the inventory) |
| Box duplication | Box entries removed on `BoxTake` before sending the diff |
| Loot in the lobby/ship | Pickup requires `MatchAlive` and `Playing` or `Dropping` after landing (not in ship/skydive) |
| Spam of snapshot requests | None exist; server sends snapshots itself |

### 6.9 Contracts with other specs (agreed 2026-12-13)

- **Ping system** (`ping-system.md`): every floor item and death box gets CollectionService tag
  `DriftlinePingable` and attributes `PingKind` (`Item`, `DeathBox`, `Bin`...), `PingItemId` (our item id
  string), `PingLabel`, `PingRarity` (0-4) and for boxes `PingOwnerUserId`. Provide a client module
  `Shared.Loot.LootQuery` (put it in `src/shared/Loot/LootQuery.luau`, client-safe, reads the
  mirrored inventory) with `missingAmmoFor(weaponId) -> ammoTypeId?` and `displayName(itemId) -> string`.
- **Map spec** (`full-map.md`): loot spots as in 6.3; respawn beacon sites are markers tagged
  `DriftlineRespawnBeaconSite` (spec 01 reads them).

## 9. UI, audio, VFX hooks

- **Inventory screen (`Tab`, gamepad `Select`... keep gamepad `ButtonSelect` for the menu and use
  d-pad down)**: left list of slots with icon, name, count, rarity colour; right: weapons 1-2
  with ammo, armor tier, backpack; `Drop` and `Use` buttons; when a box is open, a side list
  "Loot" with take buttons and take-all. Mouse and controller navigation.
- **HUD**: weapon panel shows `ammo | reserve`; below the vitals a row of consumable counts with
  key hints and use progress; pickup feed ("+60 Light ammo" fading lines); "Inventory full" toast.
- **Prompts**: reuse `Hud/Prompts` styling for the loot prompt; the `LootScanner` draws one
  billboard-free prompt as a ScreenGui frame with key chip, name and rarity stripe.
- **Minimap**: no loot blips in v1 (this is a design choice: loot knowledge is part of the game).
- **Audio events** (`AudioEvents.emit`): `LootPickup{rarity}`, `LootDrop`, `ItemUseStart{item}`,
  `ItemUseComplete{item}`, `ItemUseCancel`, `ArmorSwap`, `InventoryFull`, `BoxOpen`, `AmmoEmpty`.
- **VFX**: floor item bob (anchored, server static; the client animates a decor copy only for
  items within 40 studs to keep it free), rarity beam for Epic+, tiny sparkle for Gold,
  death box pulse. All off on Low via `GraphicsQuality`.
- **Third person**: players show the equipped weapon in the hands (existing `WeaponModels`);
  armor tier could tint the chest later (`HeroArmor`), not in this spec.

## 10. Acceptance criteria

1. In a match, a player starts with no weapons, 10 slots, no armor; in the lobby, training range and
   Studio debug the existing full loadout and infinite ammo still work (no regression).
2. Floor loot appears across the arena at match start with colour-coded rarity; the target part count
   stays under budget and a match starts in < 10 s with 45 players.
3. The nearest item shows a prompt; E picks it up; the server enforces distance; full inventory is
   explained; stacks and slot rules match the tables.
4. Weapons: two slots, swap on full, per-weapon magazine stays with the weapon, equipped weapon
   changes the viewmodel and HUD; 1/2 keys switch.
5. Ammo: reload consumes reserve, partial reload works, empty reserve blocks reload, HUD shows the
   same numbers the server has.
6. Heals and shield items take their use time, can be cancelled, apply once, respect max values.
7. Armor pickup follows the swap rules; the old armor appears on the floor with its remaining shield.
8. A permanently eliminated player leaves a death box with everything; others can take items;
   the box expires.
9. No duplicated or lost items in the exploit tests of section 8 (Lune simulation).
10. Security docs updated; CI all green.

## 11. Tests

Lune (`tests/specs/Loot.spec.luau`): `InventoryMath` (add/stack/overflow/swap/drop/backpack shrink,
armor swap fraction, ammo accounting, weapon mag preserved), `LootTables` (determinism with `FakeRandom`,
rarity distribution within tolerance over 10k rolls per tier, zero-weight items never appear, hot zone
bonus), `AmmoLedger` reserve rules (partial reload, empty reserve, equip cancel keeps ammo, infinite
mode), `ItemCatalog` sanity (stack sizes positive, every spawnable id exists, use times > 0).
`LootSim` helper: simulate 10k floor items and report average items per category per zone to tune
`Zones`.

Studio checklist for the person (section E in `docs/qa/STUDIO_TEST_CHECKLIST.md`):

1. Play the debug match: you start empty-handed; loot is everywhere on the island; colours make sense.
2. Pick up a gun and ammo, reload, confirm the reserve number falls; empty it: reload refuses.
3. Hurt yourself with a dummy or the ring, use Patch and Field kit, cancel one halfway.
4. Pick up two different armors; swap; check the old one is on the floor with its damage.
5. Kill yourself with `DriftlineLootTest` action `fill`, die, find your box.
6. Report: is there too much or too little loot, are the numbers fun?

## 12. Task breakdown (PR-sized)

1. **PR A: data + pure logic.** `ItemCatalog`, `LootConfig`, `InventoryMath`, `LootTables`, `LootNet`,
   ledger reserve and state-machine mirror with tests; no gameplay change (infinite reserve default).
2. **PR B: server inventory + pickup/use/armor + remotes + security docs.** `Inventory`, `UseItems`,
   `Combat.heal/addShield`, `GunplayServer` loadout from inventory, match start state, test room.
3. **PR C: world loot.** `LootSpawner`, registry, zones (procedural points), hot zone, bins, beams,
   `LootNear` stream, performance budget check on the arena.
4. **PR D: UI.** `LootScanner`, `InventoryScreen`, `InventoryHud`, weapon panel reserve, prompts, audio events.
5. **PR E: death box + polish.** `DeathBox`, hook into elimination or spec 01, balance pass using `LootSim`,
   docs, checklist. *Stretch (separate spec):* attachment loot and enabling `Attachments.AllowInMatches`.

## 13. Build prompt (paste into the build thread)

```
Je bouwt in repo gamebrentnl-sys/Driftline (Roblox, Rojo, Luau) "ground loot, rarity, inventory,
backpack en armor". Lees eerst docs/specs/README.md en docs/specs/02-loot-inventory.md volledig;
dat is de spec en de bron van waarheid. Lees daarna de bestanden uit sectie 5 van de spec en
docs/tracking/ARCHITECTURE.md. Bouw het in vijf PR's (A: data+pure logica, B: server inventory,
C: wereld-loot, D: UI, E: death box+polish), elk op een eigen branch, en merge elke PR in main
zodra CI groen is (rebase op main, los conflicten op). Is spec 01 (downed/revive) al gemerged, gebruik
dan de hook Downed.onDeathBox; zo niet, roep DeathBox.drop direct aan vanuit MatchService.

Harde regels:
- Alles origineel (eigen namen, geen Apex-items/-art/-geluid); geen helmets bouwen.
- Server beslist; de inventory is een server-tabel. Elke nieuwe client->server RemoteEvent gaat door
  Security/RemoteGuard met type/range-checks en limiter en komt in docs/NETWORK_SECURITY.md.
- Alle getallen in src/shared/Loot/LootConfig.luau en ItemCatalog.luau. Pure logica
  (InventoryMath, LootTables) met Lune-tests in tests/specs/Loot.spec.luau, incl. een LootSim voor
  het afstellen van de spawn-tabellen.
- Bestaande publieke functies van AmmoLedger, WeaponStateMachine en Combat houden hun signatuur;
  training, lobby en Studio-debug houden de volledige loadout met oneindige ammo (geen regressie).
- Wijzig bestaande bestanden minimaal volgens de tabel in sectie 5 en noem ze in de PR-beschrijving.
- stylua src tests (2x op nieuwe bestanden), selene src (UDim2.fromOffset/fromScale), rojo build,
  lune run tests/run, tests/run_security_tests.luau en tests/static/analyze.sh moeten groen zijn.
- Update docs/tracking/MASTER_BACKLOG.md, ARCHITECTURE.md, CHANGELOG.md, schrijf docs/LOOT.md en voeg de
  Studio-checklist (sectie 11) toe aan docs/qa/STUDIO_TEST_CHECKLIST.md. Markeer niets "Tested" zonder
  Lune-run of bevestiging van de persoon; Studio kan jij niet draaien.
- De persoon is Nederlands, op Windows en nieuw met git/Rojo: geef na afloop korte stap-voor-stap
  testinstructies in het Nederlands.
Open keuzes (✎ in de spec) beslis je zelf met de standaardwaarde en noteer ze in docs/LOOT.md.
Meld per PR kort wat klaar is en wat niet getest kon worden.
```
