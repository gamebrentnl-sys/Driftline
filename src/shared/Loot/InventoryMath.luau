--[[
	InventoryMath

	Pure inventory rules (no engine calls, so Lune tests them). The server owns one
	inventory table per player and applies these functions to it; the client only
	ever holds a mirror built from snapshots/diffs (LootNet).

	Inventory shape
	  {
	    backpack = 0..3,                       -- 0 = no backpack
	    slots = { { id, count }, ... },        -- stackable items, in pickup order
	    weapons = { {id, mag} | false, ... },  -- WeaponSlots entries
	    activeWeapon = 0 | 1 | 2,              -- 0 = fists
	    armorTier = 0..5,
	    armorFraction = 0..1,                  -- remaining shield of the worn armor
	  }

	Floor item payload (what pickups, drops and boxes carry)
	  { id: string, count: number, mag: number?, fraction: number? }

	Functions MUTATE the inventory they are given and return a result table, but a
	call either does everything it reports or nothing (checks come before writes), so
	a rejected request never leaves a half-applied state.

	Result of add():
	  taken     how many units entered the inventory
	  leftover  units that did not fit (stay on the floor)
	  drops     items pushed out by a swap (old weapon/armor/backpack) - the server
	            puts them on the floor at the player's feet
	  reason    nil on full success, or "InventoryFull" | "BetterArmorEquipped" |
	            "BetterBackpackEquipped" | "UnknownItem" | "BadCount"
]]

local ItemCatalog = require(script.Parent.ItemCatalog)
local LootConfig = require(script.Parent.LootConfig)

export type Item = { id: string, count: number, mag: number?, fraction: number? }
export type Inventory = {
	backpack: number,
	slots: { { id: string, count: number } },
	weapons: { any },
	activeWeapon: number,
	armorTier: number,
	armorFraction: number,
}
export type AddResult = {
	taken: number,
	leftover: number,
	drops: { Item },
	reason: string?,
}

local InventoryMath = {}

function InventoryMath.new(): Inventory
	local weapons = {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		weapons[i] = false
	end
	return {
		backpack = 0,
		slots = {},
		weapons = weapons,
		activeWeapon = 0,
		armorTier = 0,
		armorFraction = 1,
	}
end

function InventoryMath.clone(inv: Inventory): Inventory
	local copy = table.clone(inv)
	copy.slots = {}
	for i, slot in inv.slots do
		copy.slots[i] = table.clone(slot)
	end
	copy.weapons = {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		copy.weapons[i] = if weapon then table.clone(weapon) else false
	end
	return copy
end

function InventoryMath.slotCapacity(backpack: number): number
	if backpack >= 1 then
		return LootConfig.Inventory.BackpackSlots[math.min(backpack, #LootConfig.Inventory.BackpackSlots)]
	end
	return LootConfig.Inventory.BaseSlots
end

function InventoryMath.freeSlots(inv: Inventory): number
	return InventoryMath.slotCapacity(inv.backpack) - #inv.slots
end

function InventoryMath.countOf(inv: Inventory, id: string): number
	local total = 0
	for _, slot in inv.slots do
		if slot.id == id then
			total += slot.count
		end
	end
	return total
end

-- Spare rounds of one ammo type (the number the HUD shows next to the magazine).
function InventoryMath.reserveOf(inv: Inventory, ammoType: string): number
	return InventoryMath.countOf(inv, ItemCatalog.ammoItemId(ammoType))
end

function InventoryMath.weaponIds(inv: Inventory): { string }
	local out = {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		if weapon then
			table.insert(out, weapon.id)
		end
	end
	return out
end

function InventoryMath.activeWeaponId(inv: Inventory): string?
	local weapon = inv.weapons[inv.activeWeapon]
	return if weapon then weapon.id else nil
end

-- Slot index of a held weapon id, or nil.
function InventoryMath.weaponSlotOf(inv: Inventory, weaponId: string): number?
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		if weapon and weapon.id == weaponId then
			return i
		end
	end
	return nil
end

local function armorItem(inv: Inventory): Item
	return { id = "Armor" .. inv.armorTier, count = 1, fraction = inv.armorFraction }
end

-- Removes slots above the capacity (after a smaller backpack) and returns them.
local function trimToCapacity(inv: Inventory): { Item }
	local cap = InventoryMath.slotCapacity(inv.backpack)
	local drops = {}
	while #inv.slots > cap do
		local slot = table.remove(inv.slots) :: any
		table.insert(drops, { id = slot.id, count = slot.count })
	end
	return drops
end

local function addStackable(inv: Inventory, id: string, count: number, stackSize: number): number
	-- returns leftover; fills existing stacks first, then opens new slots
	local left = count
	for _, slot in inv.slots do
		if left <= 0 then
			break
		end
		if slot.id == id and slot.count < stackSize then
			local put = math.min(stackSize - slot.count, left)
			slot.count += put
			left -= put
		end
	end
	while left > 0 and InventoryMath.freeSlots(inv) > 0 do
		local put = math.min(stackSize, left)
		table.insert(inv.slots, { id = id, count = put })
		left -= put
	end
	return left
end

-- opts.force: swap armor/backpack even when not an upgrade (hold-to-swap)
-- opts.replaceWeapon: weapon slot to replace when both are full (default: the active one)
function InventoryMath.add(
	inv: Inventory,
	item: Item,
	opts: { force: boolean?, replaceWeapon: number? }?
): AddResult
	local result: AddResult = { taken = 0, leftover = 0, drops = {}, reason = nil }
	local def = ItemCatalog.get(item.id)
	if not def then
		result.reason = "UnknownItem"
		return result
	end
	local count = math.floor(item.count)
	if count <= 0 then
		result.reason = "BadCount"
		return result
	end
	local force = opts ~= nil and opts.force == true

	if def.Kind == "Weapon" then
		local mag = item.mag
		for i = 1, LootConfig.Inventory.WeaponSlots do
			if not inv.weapons[i] then
				inv.weapons[i] = { id = item.id, mag = mag }
				if inv.activeWeapon == 0 then
					inv.activeWeapon = i
				end
				result.taken = 1
				return result
			end
		end
		local index = opts and opts.replaceWeapon or inv.activeWeapon
		if index < 1 or index > LootConfig.Inventory.WeaponSlots then
			index = 1
		end
		local old = inv.weapons[index]
		table.insert(result.drops, { id = old.id, count = 1, mag = old.mag })
		inv.weapons[index] = { id = item.id, mag = mag }
		inv.activeWeapon = index
		result.taken = 1
		return result
	elseif def.Kind == "Armor" then
		local tier = def.Tier :: number
		if tier > inv.armorTier or force then
			if inv.armorTier > 0 then
				table.insert(result.drops, armorItem(inv))
			end
			inv.armorTier = tier
			-- choice: picked-up armor keeps its remembered damage; fresh floor armor is full
			inv.armorFraction = if LootConfig.Armor.PickupFillsShield then 1 else (item.fraction or 1)
			result.taken = 1
		else
			result.reason = "BetterArmorEquipped"
			result.leftover = 1
		end
		return result
	elseif def.Kind == "Backpack" then
		local tier = def.Tier :: number
		if tier > inv.backpack or force then
			if inv.backpack > 0 then
				table.insert(result.drops, { id = "Backpack" .. inv.backpack, count = 1 })
			end
			inv.backpack = tier
			for _, dropped in trimToCapacity(inv) do
				table.insert(result.drops, dropped)
			end
			result.taken = 1
		else
			result.reason = "BetterBackpackEquipped"
			result.leftover = 1
		end
		return result
	end

	local left = addStackable(inv, item.id, count, def.StackSize)
	result.taken = count - left
	result.leftover = left
	if left > 0 then
		result.reason = "InventoryFull"
	end
	return result
end

-- How many units of this stackable item would fit (no writes). Used to decide a
-- pickup before touching the floor item.
function InventoryMath.roomFor(inv: Inventory, id: string): number
	local def = ItemCatalog.get(id)
	if not def then
		return 0
	end
	if def.Kind == "Weapon" or def.Kind == "Armor" or def.Kind == "Backpack" then
		return 1
	end
	local room = InventoryMath.freeSlots(inv) * def.StackSize
	for _, slot in inv.slots do
		if slot.id == id then
			room += def.StackSize - slot.count
		end
	end
	return room
end

-- Removes up to `count` of a stackable id (from the newest stack first). Returns removed.
function InventoryMath.remove(inv: Inventory, id: string, count: number): number
	local left = math.floor(count)
	local removed = 0
	for i = #inv.slots, 1, -1 do
		if left <= 0 then
			break
		end
		local slot = inv.slots[i]
		if slot.id == id then
			local take = math.min(slot.count, left)
			slot.count -= take
			left -= take
			removed += take
			if slot.count <= 0 then
				table.remove(inv.slots, i)
			end
		end
	end
	return removed
end

-- Uses one unit of a consumable. Returns true if it was there.
function InventoryMath.consume(inv: Inventory, id: string): boolean
	return InventoryMath.remove(inv, id, 1) == 1
end

-- Drops `count` (clamped to the stack) from inventory slot `index`.
function InventoryMath.dropSlot(inv: Inventory, index: number, count: number): (Item?, string?)
	local slot = inv.slots[index]
	if not slot then
		return nil, "NoSuchSlot"
	end
	local n = math.clamp(math.floor(count), 1, slot.count)
	slot.count -= n
	local item = { id = slot.id, count = n }
	if slot.count <= 0 then
		table.remove(inv.slots, index)
	end
	return item, nil
end

function InventoryMath.dropWeapon(inv: Inventory, index: number): (Item?, string?)
	local weapon = inv.weapons[index]
	if not weapon then
		return nil, "NoSuchWeapon"
	end
	inv.weapons[index] = false
	if inv.activeWeapon == index then
		inv.activeWeapon = 0
	end
	return { id = weapon.id, count = 1, mag = weapon.mag }, nil
end

function InventoryMath.dropArmor(inv: Inventory): (Item?, string?)
	if inv.armorTier <= 0 then
		return nil, "NoArmor"
	end
	local item = armorItem(inv)
	inv.armorTier = 0
	inv.armorFraction = 1
	return item, nil
end

-- 0 = fists, 1..n = a held weapon.
function InventoryMath.equip(inv: Inventory, slot: number): boolean
	if slot == 0 then
		inv.activeWeapon = 0
		return true
	end
	if inv.weapons[slot] then
		inv.activeWeapon = slot
		return true
	end
	return false
end

function InventoryMath.setMag(inv: Inventory, weaponId: string, mag: number)
	local index = InventoryMath.weaponSlotOf(inv, weaponId)
	if index then
		inv.weapons[index].mag = math.max(0, math.floor(mag))
	end
end

function InventoryMath.setArmorFraction(inv: Inventory, fraction: number)
	inv.armorFraction = math.clamp(fraction, 0, 1)
end

-- Everything the player carries as floor items (death box / leave-game drop).
function InventoryMath.contents(inv: Inventory): { Item }
	local out = {}
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local weapon = inv.weapons[i]
		if weapon then
			table.insert(out, { id = weapon.id, count = 1, mag = weapon.mag })
		end
	end
	if inv.armorTier > 0 then
		table.insert(out, armorItem(inv))
	end
	if inv.backpack > 0 then
		table.insert(out, { id = "Backpack" .. inv.backpack, count = 1 })
	end
	for _, slot in inv.slots do
		table.insert(out, { id = slot.id, count = slot.count })
	end
	return out
end

-- Empties the inventory (death). Returns what it held.
function InventoryMath.clear(inv: Inventory): { Item }
	local held = InventoryMath.contents(inv)
	local fresh = InventoryMath.new()
	inv.backpack = fresh.backpack
	inv.slots = fresh.slots
	inv.weapons = fresh.weapons
	inv.activeWeapon = fresh.activeWeapon
	inv.armorTier = fresh.armorTier
	inv.armorFraction = fresh.armorFraction
	return held
end

-- id -> units across the whole inventory (conservation checks in tests).
function InventoryMath.totals(inv: Inventory): { [string]: number }
	local totals: { [string]: number } = {}
	for _, item in InventoryMath.contents(inv) do
		totals[item.id] = (totals[item.id] or 0) + item.count
	end
	return totals
end

-- Returns a list of broken-rule descriptions (empty = valid). Used by tests and
-- as a server sanity check in Studio.
function InventoryMath.violations(inv: Inventory): { string }
	local problems = {}
	local cap = InventoryMath.slotCapacity(inv.backpack)
	if #inv.slots > cap then
		table.insert(problems, `{#inv.slots} slots used, capacity {cap}`)
	end
	for i, slot in inv.slots do
		local def = ItemCatalog.get(slot.id)
		if not def then
			table.insert(problems, `slot {i}: unknown item {slot.id}`)
		else
			if slot.count <= 0 then
				table.insert(problems, `slot {i}: count {slot.count}`)
			end
			if slot.count > def.StackSize then
				table.insert(problems, `slot {i}: {slot.count} over stack {def.StackSize}`)
			end
			if def.Kind == "Weapon" or def.Kind == "Armor" or def.Kind == "Backpack" then
				table.insert(problems, `slot {i}: {slot.id} must not sit in a stack slot`)
			end
		end
	end
	if inv.activeWeapon ~= 0 and not inv.weapons[inv.activeWeapon] then
		table.insert(problems, "active weapon slot is empty")
	end
	if inv.armorTier < 0 or inv.armorTier > 5 then
		table.insert(problems, "armor tier out of range")
	end
	return problems
end

return InventoryMath
