--[[
	ItemCatalog

	Every item that can exist in a Driftline match: id, kind, display name, rarity,
	stack size, use time and spawn weight. Pure data plus tiny lookups; no engine
	calls. Numbers that tune the *economy* (stack sizes, heal amounts) live in
	LootConfig; this file says what the items *are*.

	Names are placeholders (original, no genre item names). Item ids are strings.

	Kinds: Weapon, Ammo, Heal, Shield, Armor, Backpack, Attachment, Grenade.
	Rarity: 1 Common (white), 2 Rare (blue), 3 Epic (purple), 4 Legendary (gold).
	Weight is the relative chance inside its category when the zone rolls that
	category; Weight 0 means "defined but never spawned" (Heavy/Energy/Long ammo,
	attachments, grenades, red armor).
]]

local LootConfig = require(script.Parent.LootConfig)

export type Item = {
	Id: string,
	Kind: string,
	Name: string,
	Rarity: number,
	Weight: number,
	StackSize: number, -- how many fit in one inventory slot (weapons/armor/bags: 1)
	UseTime: number?, -- seconds, consumables only
	AmmoType: string?, -- weapons only
	Tier: number?, -- armor and backpacks
	Usable: boolean,
}

local ItemCatalog = {}

ItemCatalog.Rarities = {
	[1] = { Name = "Common", Color = Color3.fromRGB(235, 235, 235) },
	[2] = { Name = "Rare", Color = Color3.fromRGB(45, 155, 255) },
	[3] = { Name = "Epic", Color = Color3.fromRGB(175, 85, 255) },
	[4] = { Name = "Legendary", Color = Color3.fromRGB(255, 205, 50) },
}

ItemCatalog.Kinds = { "Weapon", "Ammo", "Heal", "Shield", "Armor", "Backpack", "Attachment", "Grenade" }

ItemCatalog.AmmoTypes = { "Light", "Heavy", "Energy", "Shell", "Long" }

local items: { [string]: Item } = {}
ItemCatalog.Items = items
local order: { string } = {}

local function define(id: string, def: any)
	def.Id = id
	def.Weight = def.Weight or 0
	def.StackSize = def.StackSize or 1
	def.Usable = def.UseTime ~= nil
	items[id] = def
	table.insert(order, id)
end

-- Weapons (ids match GunplayConfig.Weapons)
define("Kestrel", { Kind = "Weapon", Name = "Kestrel AR", Rarity = 1, Weight = 10, AmmoType = "Light" })
define("Wisp", { Kind = "Weapon", Name = "Wisp SMG", Rarity = 1, Weight = 10, AmmoType = "Light" })
define("Breaker", { Kind = "Weapon", Name = "Breaker SG", Rarity = 1, Weight = 8, AmmoType = "Shell" })

-- Ammo (spawns only for types a weapon exists for)
local ammoWeights = { Light = 10, Heavy = 0, Energy = 0, Shell = 6, Long = 0 }
for _, ammoType in ItemCatalog.AmmoTypes do
	define("Ammo" .. ammoType, {
		Kind = "Ammo",
		Name = ammoType .. " ammo",
		Rarity = 1,
		Weight = ammoWeights[ammoType],
		StackSize = LootConfig.Stacks[ammoType],
		AmmoType = ammoType,
	})
end

-- Consumables
define("Patch", {
	Kind = "Heal",
	Name = "Patch",
	Rarity = 1,
	Weight = 10,
	StackSize = LootConfig.Stacks.Patch,
	UseTime = LootConfig.Use.Patch.Time,
})
define("FieldKit", {
	Kind = "Heal",
	Name = "Field kit",
	Rarity = 2,
	Weight = 5,
	StackSize = LootConfig.Stacks.FieldKit,
	UseTime = LootConfig.Use.FieldKit.Time,
})
define("Cell", {
	Kind = "Shield",
	Name = "Shield cell",
	Rarity = 1,
	Weight = 10,
	StackSize = LootConfig.Stacks.Cell,
	UseTime = LootConfig.Use.Cell.Time,
})
define("Battery", {
	Kind = "Shield",
	Name = "Shield battery",
	Rarity = 2,
	Weight = 5,
	StackSize = LootConfig.Stacks.Battery,
	UseTime = LootConfig.Use.Battery.Time,
})

-- Body armor (tier = GunplayConfig.ShieldTiers index; red 5 is crate-only later)
local armorRarity = { 1, 2, 3, 4, 4 }
local armorWeight = { 10, 7, 4, 1, 0 }
local armorName = { "White", "Blue", "Purple", "Gold", "Red" }
for tier = 1, 5 do
	define("Armor" .. tier, {
		Kind = "Armor",
		Name = armorName[tier] .. " body armor",
		Rarity = armorRarity[tier],
		Weight = armorWeight[tier],
		Tier = tier,
	})
end

-- Backpacks (slots from LootConfig.Inventory.BackpackSlots)
local bagRarity = { 1, 2, 3 }
local bagWeight = { 8, 4, 1 }
for tier = 1, 3 do
	define("Backpack" .. tier, {
		Kind = "Backpack",
		Name = "Backpack L" .. tier,
		Rarity = bagRarity[tier],
		Weight = bagWeight[tier],
		Tier = tier,
	})
end

-- Placeholders for later specs (Weight 0: never spawn in v1)
define("AttachmentCrate", { Kind = "Attachment", Name = "Attachment", Rarity = 1 })
define("Frag", { Kind = "Grenade", Name = "Frag", Rarity = 1, StackSize = 1 })

function ItemCatalog.get(id: string): Item?
	return items[id]
end

function ItemCatalog.exists(id: string): boolean
	return items[id] ~= nil
end

-- All ids in definition order (stable, for tests and UI).
function ItemCatalog.ids(): { string }
	return table.clone(order)
end

function ItemCatalog.idsOfKind(kind: string): { string }
	local out = {}
	for _, id in order do
		if items[id].Kind == kind then
			table.insert(out, id)
		end
	end
	return out
end

function ItemCatalog.ammoItemId(ammoType: string): string
	return "Ammo" .. ammoType
end

function ItemCatalog.rarityColor(rarity: number): Color3
	local entry = ItemCatalog.Rarities[math.clamp(math.floor(rarity), 1, #ItemCatalog.Rarities)]
	return entry.Color
end

-- Ids a client may ask to Use (the Use remote only accepts these).
function ItemCatalog.usableIds(): { string }
	local out = {}
	for _, id in order do
		if items[id].Usable then
			table.insert(out, id)
		end
	end
	return out
end

return ItemCatalog
