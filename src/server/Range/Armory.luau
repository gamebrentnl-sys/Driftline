--[[
	Armory (server)

	The racks, shelves, armor stands and hooks of the Proving Yard shed hold
	real floor loot (docs/specs/firing-range.md 7.6): every slot of
	ArmoryPlan.slots() is a LootRegistry.spawn item with the normal pickup
	prompt, validation and pings. A slot whose item was taken refills after
	RangeConfig.Armory.RestockDelay.

	The shed is only stocked while somebody is in the range and no match is
	live. When the last visitor leaves (after LeaveGrace) or a match starts,
	every range item is removed, so a match never starts with range loot lying
	around. Weapons, armor and backpacks that players drop in the range vanish
	after DropDespawn seconds, and loose items are capped at MaxFloorItems.
]]

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmoryPlan = require(ReplicatedStorage.Shared.Range.ArmoryPlan)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local LootRegistry = require(script.Parent.Parent.Loot.LootRegistry)

local Armory = {}

local CFG = RangeConfig.Armory

local slots = ArmoryPlan.slots()
local floorIds: { [string]: number } = {}
local missingSince: { [string]: number } = {}
local firstSeen: { [number]: number } = {}
local leftSince: number? = nil
local started = false

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function spawnSlot(slot: ArmoryPlan.Slot)
	local id = LootRegistry.spawn({ id = slot.id, count = slot.count }, slot.position)
	if id then
		floorIds[slot.key] = id
		missingSince[slot.key] = nil
		-- The loot blocks are neon (white at common rarity); on the racks they read as harsh
		-- glare, so range slot items are lit plastic of the same colour.
		local floor = LootRegistry.get(id)
		if floor and floor.part then
			floor.part.Material = Enum.Material.SmoothPlastic
			floor.part:SetAttribute("RangeDisplay", slot.key)
			local beam = floor.part:FindFirstChild("Beam")
			if beam then
				beam:Destroy()
			end
		end
	end
end

-- Removes every range item (slots and loose drops tracked so far).
function Armory.clear()
	for _, id in floorIds do
		LootRegistry.remove(id)
	end
	for id in firstSeen do
		LootRegistry.remove(id)
	end
	floorIds = {}
	missingSince = {}
	firstSeen = {}
	leftSince = nil
end

function Armory.isStocked(): boolean
	return next(floorIds) ~= nil
end

local function slotIdSet(): { [number]: boolean }
	local set = {}
	for _, id in floorIds do
		set[id] = true
	end
	return set
end

-- Dropped weapons, armor and backpacks despawn; loose items stay under the cap.
local function cleanLoose(t: number)
	local own = slotIdSet()
	local loose: { ArmoryPlan.Loose } = {}
	local present: { [number]: boolean } = {}
	for _, floor in LootRegistry.near(CFG.LooseCenter, CFG.LooseRadius, 400) do
		if floor.kind == "Item" and not own[floor.id] and ItemCatalog.Items[floor.item.id] then
			present[floor.id] = true
			local seen = firstSeen[floor.id]
			if not seen then
				seen = t
				firstSeen[floor.id] = seen
				floor.part:SetAttribute("RangeDrop", true)
			end
			table.insert(loose, { id = floor.id, itemId = floor.item.id, firstSeen = seen })
		end
	end
	for id in firstSeen do
		if not present[id] then
			firstSeen[id] = nil
		end
	end
	for _, id in ArmoryPlan.looseToRemove(loose, t, CFG.DropDespawn, CFG.MaxFloorItems) do
		LootRegistry.remove(id)
		firstSeen[id] = nil
	end
end

-- One pass. `visitors` = players in the range (not in a match), `matchLive` = a match is
-- dropping or playing.
function Armory.tick(visitors: number, matchLive: boolean)
	local t = now()
	if not ArmoryPlan.stockWanted(visitors, matchLive) then
		if matchLive then
			Armory.clear()
		elseif Armory.isStocked() or next(firstSeen) ~= nil then
			leftSince = leftSince or t
			if t - leftSince >= CFG.LeaveGrace then
				Armory.clear()
			end
		end
		return
	end
	leftSince = nil
	for _, slot in slots do
		local id = floorIds[slot.key]
		if not id then
			spawnSlot(slot)
		elseif LootRegistry.get(id) then
			missingSince[slot.key] = nil
		else
			missingSince[slot.key] = missingSince[slot.key] or t
			if ArmoryPlan.restockDue(missingSince[slot.key], t, CFG.RestockDelay) then
				spawnSlot(slot)
			end
		end
	end
	cleanLoose(t)
end

-- `visitors()` -> number of players in the range outside a match; `matchLive()` -> boolean.
function Armory.start(visitors: () -> number, matchLive: () -> boolean)
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(CFG.RestockCheck)
			local ok, err = pcall(function()
				Armory.tick(visitors(), matchLive())
			end)
			if not ok then
				warn("[Range] armory tick failed: " .. tostring(err))
			end
		end
	end)
end

return Armory
