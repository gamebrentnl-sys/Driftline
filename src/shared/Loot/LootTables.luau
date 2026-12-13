--[[
	LootTables

	Pure spawn rolls. Everything takes an `rng` with NextNumber()/NextInteger(a, b)
	(Roblox `Random` in the game, tests/lib/FakeRandom in Lune), so a seed gives the
	same loot every time.

	A loot *point* rolls 1-3 items (zone tier decides how many). Each item:
	  1. category by the tier's Category weights ("Other" = attachments/grenades; weight
	     0 items inside never appear, so in v1 an "Other" roll falls back to Ammo),
	  2. rarity by the tier's Rarity weights,
	  3. an item of that category with that rarity by catalog Weight; when the
	     category has no item of that rarity, the nearest lower rarity is used, then the
	     nearest higher one.
	Weapons spawn with their bonus ammo as a second entry (LootConfig.WeaponComesWithMags).
]]

local ItemCatalog = require(script.Parent.ItemCatalog)
local LootConfig = require(script.Parent.LootConfig)

export type Roll = { id: string, count: number, rarity: number }
export type Rng = {
	NextNumber: (any, number?, number?) -> number,
	NextInteger: (any, number, number) -> number,
}

local LootTables = {}

LootTables.Tiers = { "Low", "Mid", "High" }

local CATEGORY_KINDS: { [string]: { string } } = {
	Weapon = { "Weapon" },
	Ammo = { "Ammo" },
	Heal = { "Heal" },
	Shield = { "Shield" },
	Armor = { "Armor" },
	Backpack = { "Backpack" },
	Other = { "Attachment", "Grenade" },
}

-- Stable category order so a seed always walks the table the same way.
local CATEGORY_ORDER = { "Weapon", "Ammo", "Heal", "Shield", "Armor", "Backpack", "Other" }

local function pickWeighted(rng: Rng, keys: { string }, weightOf: (string) -> number): string?
	local total = 0
	for _, key in keys do
		total += weightOf(key)
	end
	if total <= 0 then
		return nil
	end
	local r = rng:NextNumber() * total
	for _, key in keys do
		local w = weightOf(key)
		if w > 0 then
			if r < w then
				return key
			end
			r -= w
		end
	end
	-- floating point edge: last positive key
	for i = #keys, 1, -1 do
		if weightOf(keys[i]) > 0 then
			return keys[i]
		end
	end
	return nil
end

-- Candidates of a category (spawnable only, Weight > 0), grouped by rarity.
local function candidates(category: string): { [number]: { string } }
	local byRarity: { [number]: { string } } = {}
	for _, id in ItemCatalog.ids() do
		local def = ItemCatalog.Items[id]
		if def.Weight > 0 and table.find(CATEGORY_KINDS[category], def.Kind) then
			byRarity[def.Rarity] = byRarity[def.Rarity] or {}
			table.insert(byRarity[def.Rarity], id)
		end
	end
	return byRarity
end

local candidateCache: { [string]: { [number]: { string } } } = {}
local function candidatesCached(category: string)
	if not candidateCache[category] then
		candidateCache[category] = candidates(category)
	end
	return candidateCache[category]
end

local function rollRarity(rng: Rng, weights: { number }): number
	local keys = {}
	for i = 1, #weights do
		keys[i] = tostring(i)
	end
	local picked = pickWeighted(rng, keys, function(key)
		return weights[tonumber(key) :: number]
	end)
	return if picked then tonumber(picked) :: number else 1
end

local function itemOfRarity(rng: Rng, byRarity: { [number]: { string } }, rarity: number): string?
	local order = {}
	for r = rarity, 1, -1 do
		table.insert(order, r)
	end
	for r = rarity + 1, #ItemCatalog.Rarities do
		table.insert(order, r)
	end
	for _, r in order do
		local list = byRarity[r]
		if list and #list > 0 then
			return pickWeighted(rng, list, function(id)
				return ItemCatalog.Items[id].Weight
			end)
		end
	end
	return nil
end

local function countFor(def: ItemCatalog.Item): number
	if def.Kind == "Ammo" then
		return LootConfig.FloorAmmo[def.AmmoType :: string]
	end
	return 1
end

-- One item roll for a zone tier ("Low" | "Mid" | "High"). Never nil.
function LootTables.rollItem(tier: string, rng: Rng): Roll
	local zone = LootConfig.Zones[tier]
	local categories = {}
	for _, name in CATEGORY_ORDER do
		table.insert(categories, name)
	end
	local rarity = rollRarity(rng, zone.Rarity)
	-- an empty category (nothing spawnable, e.g. v1 "Other") re-rolls without it
	for _ = 1, #categories do
		local category = pickWeighted(rng, categories, function(name)
			return zone.Category[name] or 0
		end)
		if not category then
			break
		end
		local id = itemOfRarity(rng, candidatesCached(category), rarity)
		if id then
			local def = ItemCatalog.Items[id]
			return { id = id, count = countFor(def), rarity = def.Rarity }
		end
		table.remove(categories, table.find(categories, category) :: number)
	end
	-- Fallback: light ammo, so a table with all-zero weights still yields something
	return { id = "AmmoLight", count = LootConfig.FloorAmmo.Light, rarity = 1 }
end

-- A weapon roll also yields its bonus ammo (a separate floor entry next to it).
local function withBonus(roll: Roll, out: { Roll })
	table.insert(out, roll)
	local def = ItemCatalog.Items[roll.id]
	if def.Kind == "Weapon" and def.AmmoType and LootConfig.WeaponComesWithMags > 0 then
		table.insert(out, {
			id = ItemCatalog.ammoItemId(def.AmmoType),
			count = LootConfig.FloorAmmo[def.AmmoType],
			rarity = 1,
		})
	end
end

-- All items at one loot point. opts.hot: hot zone (High tables, extra rolls).
function LootTables.rollPoint(tier: string, rng: Rng, opts: { hot: boolean? }?): { Roll }
	local hot = opts ~= nil and opts.hot == true and LootConfig.Zones.HotZone.Enabled
	local useTier = if hot then "High" else tier
	local range = LootConfig.Zones[useTier].Items
	local n = rng:NextInteger(range[1], range[2])
	if hot then
		n += LootConfig.Zones.HotZone.BonusRolls
	end
	local out: { Roll } = {}
	for _ = 1, n do
		withBonus(LootTables.rollItem(useTier, rng), out)
	end
	return out
end

-- How many loot points an area of `area` square studs holds for a tier.
function LootTables.pointsForArea(tier: string, area: number): number
	local zone = LootConfig.Zones[tier]
	local avgItems = (zone.Items[1] + zone.Items[2]) / 2
	return math.max(1, math.floor(area / zone.SquareStudsPerItem / avgItems + 0.5))
end

-- Plans how many loot points each area gets and scales everything down to the part
-- budget. areas = { { name, tier, area } } (area in studs squared).
-- Returns { points = { [name] = n }, wilderness = n, items = estimated total, scale }.
function LootTables.planSpots(
	areas: { { name: string, tier: string, area: number } },
	wildernessPoints: number,
	maxParts: number
)
	local points = {}
	local items = 0
	local lowAvg = (LootConfig.Zones.Low.Items[1] + LootConfig.Zones.Low.Items[2]) / 2
	for _, area in areas do
		local n = LootTables.pointsForArea(area.tier, area.area)
		points[area.name] = n
		local zone = LootConfig.Zones[area.tier]
		items += n * (zone.Items[1] + zone.Items[2]) / 2
	end
	items += wildernessPoints * lowAvg
	items *= 1.15 -- weapons add an ammo pile
	local scale = if items > maxParts then maxParts / items else 1
	local total = 0
	if scale < 1 then
		for name, n in points do
			points[name] = math.max(1, math.floor(n * scale))
		end
		wildernessPoints = math.floor(wildernessPoints * scale)
	end
	for _, n in points do
		total += n
	end
	return {
		points = points,
		wilderness = wildernessPoints,
		items = math.min(items, maxParts),
		scale = scale,
		pointTotal = total + wildernessPoints,
	}
end

-- Picks the hot zone among poi names (nil when disabled or none).
function LootTables.pickHotZone(rng: Rng, names: { string }): string?
	if not LootConfig.Zones.HotZone.Enabled or #names == 0 then
		return nil
	end
	return names[rng:NextInteger(1, #names)]
end

-- LootSim: roll `points` loot points and report what comes out. Used by tests and by
-- the balance pass (print the table, tune LootConfig.Zones, repeat).
function LootTables.simulate(tier: string, rng: Rng, points: number, opts: { hot: boolean? }?)
	local report = {
		points = points,
		items = 0,
		byCategory = {} :: { [string]: number },
		byRarity = { 0, 0, 0, 0 },
		byId = {} :: { [string]: number },
	}
	for _ = 1, points do
		for _, roll in LootTables.rollPoint(tier, rng, opts) do
			local def = ItemCatalog.Items[roll.id]
			report.items += 1
			report.byCategory[def.Kind] = (report.byCategory[def.Kind] or 0) + 1
			report.byRarity[roll.rarity] += 1
			report.byId[roll.id] = (report.byId[roll.id] or 0) + 1
		end
	end
	return report
end

return LootTables
