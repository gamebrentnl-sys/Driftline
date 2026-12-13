--[[
	ArmoryPlan

	Pure plan for the armory shed (docs/specs/firing-range.md 7.6): which item
	lies where, when the shed should be stocked, when a taken slot refills and
	which loose floor items should vanish. No engine calls besides Vector3, so
	Lune can test it; Server/Range/Armory does the real LootRegistry work.

	Slot = { key, id, count, position }

	Racks hold the weapons and their ammo (only Light and Shell exist so far;
	the Heavy, Energy and Long racks stay empty until those weapons do), the
	two gear shelves hold heals and shield items, the five armor stands hold
	armor tiers 1 to 5 and the hook bar three backpacks.
]]

local ItemCatalog = require(script.Parent.Parent.Loot.ItemCatalog)
local RangeLayout = require(script.Parent.RangeLayout)

local ArmoryPlan = {}

export type Slot = { key: string, id: string, count: number, position: Vector3 }

local ITEM_LIFT = 0.9 -- floor items are centred this far above the surface they sit on

local function stackOf(id: string): number
	local def = ItemCatalog.Items[id]
	return if def then def.StackSize else 1
end

function ArmoryPlan.slots(): { Slot }
	local a = RangeLayout.Armory
	local list: { Slot } = {}
	local function add(key: string, id: string, position: Vector3)
		table.insert(list, { key = key, id = id, count = stackOf(id), position = position })
	end
	local shelfY = a.ShelfTopY + ITEM_LIFT

	-- Racks: weapons first, the matching ammo last.
	for _, rack in a.Racks do
		local items: { string } = {}
		if rack.id == "Light" then
			items = { "Kestrel", "Wisp", "AmmoLight" }
		elseif rack.id == "Shell" then
			items = { "Breaker", "AmmoShell" }
		end
		for i, id in items do
			local x = rack.x - rack.width / 2 + (i - 0.5) * rack.width / #items
			add("Rack" .. rack.id .. i, id, Vector3.new(x, shelfY, a.ShelfZ))
		end
	end

	-- Gear shelves: heals on the first, shield items on the second.
	local gear = { { "Patch", "FieldKit" }, { "Cell", "Battery" } }
	for shelf, startX in a.GearShelfX do
		for i, id in gear[shelf] do
			local x = startX + (i - 0.5) * a.GearShelfWidth / #gear[shelf]
			add("Gear" .. shelf .. i, id, Vector3.new(x, shelfY, a.GearShelfZ))
		end
	end

	-- Armor stands (chest height, in front of the form) and backpack hooks.
	for tier = 1, 5 do
		local x = a.ArmorStandX[1] + (tier - 1) * (a.ArmorStandX[2] - a.ArmorStandX[1]) / 4
		add("Armor" .. tier, "Armor" .. tier, Vector3.new(x, 3.4, a.ArmorStandZ - 0.9))
	end
	local hookX = (a.ArmorStandX[1] + a.ArmorStandX[2]) / 2
	for tier = 1, 3 do
		local x = hookX - 8 + (tier - 0.5) * 16 / 3
		add("Backpack" .. tier, "Backpack" .. tier, Vector3.new(x, 5.3, a.BackZ - 2))
	end
	return list
end

-- The shed is stocked while someone is in the range and no match is live; the
-- moment a match starts the floor must be free of range items.
function ArmoryPlan.stockWanted(visitors: number, matchLive: boolean): boolean
	return visitors > 0 and not matchLive
end

-- A slot whose item was taken refills once it has been missing for `delay`.
function ArmoryPlan.restockDue(missingSince: number?, now: number, delay: number): boolean
	return missingSince ~= nil and now - missingSince >= delay
end

export type Loose = { id: number, itemId: string, firstSeen: number }

local DROPPED_KINDS = { Weapon = true, Armor = true, Backpack = true }

--[[
	Loose floor items (dropped by players) to remove: weapons, armor and
	backpacks after `despawn` seconds, then the oldest of the rest while more
	than `cap` remain.
]]
function ArmoryPlan.looseToRemove(loose: { Loose }, now: number, despawn: number, cap: number): { number }
	local remove: { number } = {}
	local keep: { Loose } = {}
	for _, entry in loose do
		local def = ItemCatalog.Items[entry.itemId]
		if def and DROPPED_KINDS[def.Kind] and now - entry.firstSeen >= despawn then
			table.insert(remove, entry.id)
		else
			table.insert(keep, entry)
		end
	end
	if #keep > cap then
		table.sort(keep, function(a, b)
			return a.firstSeen < b.firstSeen
		end)
		for i = 1, #keep - cap do
			table.insert(remove, keep[i].id)
		end
	end
	return remove
end

return ArmoryPlan
