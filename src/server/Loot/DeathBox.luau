--[[
	DeathBox (server)

	When a player is out for good, everything they carry becomes a lootable box where they
	fell: weapons (with their magazine), armor (with its remaining shield), backpack, ammo and
	consumables. The box is a floor entry of kind "Box" in LootRegistry:

	  DeathBox.drop(player, position?)   takes the player's whole inventory (once per life)
	  DeathBox.take(player, boxId, entry)  one entry into the taker's inventory
	  DeathBox.entriesOf(floor)          entry list for LootNear

	A box vanishes when it is empty or after LootConfig.DeathBox.LifetimeSeconds. Taking is
	atomic: the entry leaves the box before the taker's inventory changes is reported.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LootBox = require(ReplicatedStorage.Shared.Loot.LootBox)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local Inventory = require(script.Parent.Inventory)
local LootRegistry = require(script.Parent.LootRegistry)

local DeathBox = {}

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- Returns the box ids made (usually one; a very full inventory can need two).
function DeathBox.drop(player: Player, fallback: Vector3?): { number }
	local position = rootPosition(player) or fallback
	local held = Inventory.takeAll(player)
	if #held == 0 or not position then
		return {}
	end
	local ground = LootRegistry.groundBelow(
		position + Vector3.new(0, 2, 0),
		if player.Character then { player.Character } else nil
	)
	local ids = {}
	for _, entries in LootBox.split(held, LootConfig.DeathBox.MaxEntries) do
		local id = LootRegistry.spawnBox(
			entries,
			ground,
			{ userId = player.UserId, name = player.DisplayName },
			LootBox.bestRarity(entries)
		)
		table.insert(ids, id)
		task.delay(LootConfig.DeathBox.LifetimeSeconds, function()
			LootRegistry.remove(id)
		end)
	end
	return ids
end

-- Summary list for the client: { { id, count, mag, fraction } ... }.
function DeathBox.entriesOf(floor: LootRegistry.Floor): { any }
	local out = {}
	for _, entry in floor.entries or {} do
		table.insert(out, { id = entry.id, count = entry.count, mag = entry.mag, fraction = entry.fraction })
	end
	return out
end

-- One entry into the taker's inventory. Returns the AddResult or nil.
function DeathBox.take(player: Player, floor: LootRegistry.Floor, index: number, force: boolean?)
	local entries = floor.entries
	if not entries or not entries[index] then
		return nil
	end
	-- Entries leave the box first (no yields), then the inventory is changed.
	local entry = entries[index]
	local result = Inventory.give(player, entry, { force = force == true })
	if result.taken > 0 then
		if result.leftover > 0 then
			entry.count = result.leftover
		else
			table.remove(entries, index)
		end
		if #entries == 0 then
			LootRegistry.remove(floor.id)
		end
	end
	return result
end

-- Takes everything that fits, in box order (backpack, armor and weapons come first, so
-- the room they bring is there for the stacks). Returns how many entries moved in whole or part.
function DeathBox.takeAll(player: Player, floor: LootRegistry.Floor): number
	local entries = floor.entries
	if not entries then
		return 0
	end
	local moved = 0
	local index = 1
	while index <= #entries do
		local entry = entries[index]
		local result = DeathBox.take(player, floor, index, false)
		if result and result.taken > 0 then
			moved += 1
		end
		-- a fully taken entry leaves the list (the next one slides into `index`)
		if entries[index] == entry then
			index += 1
		end
	end
	return moved
end

return DeathBox
