--[[
	LootBox

	Pure rules for death boxes: what colour a box gets, and taking one entry out of its list.
	The server keeps `entries` (a plain array of floor items) and calls these.
]]

local InventoryMath = require(script.Parent.InventoryMath)
local ItemCatalog = require(script.Parent.ItemCatalog)

local LootBox = {}

-- Best rarity (1-4) of everything inside; 1 for an empty list.
function LootBox.bestRarity(entries: { InventoryMath.Item }): number
	local best = 1
	for _, item in entries do
		local def = ItemCatalog.get(item.id)
		if def and def.Rarity > best then
			best = def.Rarity
		end
	end
	return best
end

-- Merges identical stackables so a box shows "Light ammo x100" once. Weapons, armor and
-- backpacks stay separate (they carry their own magazine / shield state).
function LootBox.compact(items: { InventoryMath.Item }, maxEntries: number): { InventoryMath.Item }
	local out: { InventoryMath.Item } = {}
	local index: { [string]: InventoryMath.Item } = {}
	for _, item in items do
		local def = ItemCatalog.get(item.id)
		if def and def.StackSize > 1 and item.mag == nil and item.fraction == nil then
			local existing = index[item.id]
			if existing then
				existing.count += item.count
			else
				local copy = { id = item.id, count = item.count }
				index[item.id] = copy
				table.insert(out, copy)
			end
		else
			table.insert(out, { id = item.id, count = item.count, mag = item.mag, fraction = item.fraction })
		end
	end
	-- never more entries than the UI/remote can address; the rest is dropped as a second box by the caller
	return out
end

-- Splits a list in boxes of at most `maxEntries` entries.
function LootBox.split(items: { InventoryMath.Item }, maxEntries: number): { { InventoryMath.Item } }
	local boxes = {}
	local current = {}
	for _, item in LootBox.compact(items, maxEntries) do
		if #current >= maxEntries then
			table.insert(boxes, current)
			current = {}
		end
		table.insert(current, item)
	end
	if #current > 0 then
		table.insert(boxes, current)
	end
	return boxes
end

-- Gives entry `index` to `inv`. The entry shrinks by what was taken (and disappears when
-- empty). Returns the AddResult, or nil when there is no such entry.
function LootBox.take(
	entries: { InventoryMath.Item },
	index: number,
	inv: InventoryMath.Inventory,
	opts: { force: boolean? }?
): InventoryMath.AddResult?
	local entry = entries[index]
	if not entry then
		return nil
	end
	local result = InventoryMath.add(inv, entry, opts)
	if result.taken > 0 then
		if result.leftover > 0 then
			entry.count = result.leftover
		else
			table.remove(entries, index)
		end
	end
	return result
end

return LootBox
