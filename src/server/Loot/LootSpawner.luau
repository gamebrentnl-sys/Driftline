--[[
	LootSpawner (server)

	Fills the arena with floor loot at match start and removes it at the end.

	Where: hand-placed spots (CollectionService tag DriftlineLootSpot with attributes
	LootKind, LootTier, Poi) when the map has them, otherwise procedural points inside
	every DriftlinePoi area of Workspace.DriftlineArena plus sparse points over the rest.
	What: LootTables.rollPoint per spot (tier from the area, one random hot zone per
	match gets High tables and bonus rolls).
	How many: LootTables.planSpots scales everything to LootConfig.Budget.MaxFloorParts.
	Cost: parts are made in batches of LootConfig.Budget.SpawnBatch per frame.

	Workspace.DriftlineLoot gets the attribute HotZone (area name) for the UI.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local LootTables = require(ReplicatedStorage.Shared.Loot.LootTables)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local LootRegistry = require(script.Parent.LootRegistry)

local LootSpawner = {}

local SPOT_TAG = "DriftlineLootSpot"
local generation = 0 -- bumps on clear so an old spawn run stops
local lastReport: { [string]: any } = {}

type Spot = { position: Vector3, tier: string, poi: string }

local function areaFolders(): { { name: string, position: Vector3 } }
	local out = {}
	local arena = Workspace:FindFirstChild("DriftlineArena")
	if not arena then
		return out
	end
	for _, child in arena:GetChildren() do
		local name = child:GetAttribute("DriftlinePoi")
		local position = child:GetAttribute("DriftlinePoiPosition")
		if type(name) == "string" and typeof(position) == "Vector3" then
			table.insert(out, { name = name, position = position })
		end
	end
	return out
end

local function tierOf(name: string): string
	return LootConfig.Spawn.PoiTiers[name] or LootConfig.Spawn.DefaultTier
end

-- Hand-placed spots from the map.
local function taggedSpots(): ({ Spot }, { [string]: boolean })
	local spots: { Spot } = {}
	local covered: { [string]: boolean } = {}
	for _, instance in CollectionService:GetTagged(SPOT_TAG) do
		local position
		if instance:IsA("BasePart") then
			position = instance.Position
		elseif instance:IsA("Attachment") then
			position = instance.WorldPosition
		end
		if position then
			local poi = instance:GetAttribute("Poi")
			local tier = instance:GetAttribute("LootTier")
			poi = if type(poi) == "string" then poi else ""
			if type(tier) ~= "string" or not LootConfig.Zones[tier] then
				tier = tierOf(poi)
			end
			covered[poi] = true
			table.insert(spots, { position = position, tier = tier, poi = poi })
		end
	end
	return spots, covered
end

-- Random points inside a circle, snapped to the ground below.
local function scatter(
	rng: Random,
	center: Vector3,
	radius: number,
	count: number,
	tier: string,
	poi: string,
	out: { Spot }
)
	local top = center.Y + LootConfig.Spawn.RayHeight
	local attempts = 0
	local made = 0
	while made < count and attempts < count * 4 do
		attempts += 1
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = radius * math.sqrt(rng:NextNumber())
		local x, z = center.X + math.cos(angle) * distance, center.Z + math.sin(angle) * distance
		local ground = LootRegistry.surfaceAt(x, z, top, LootConfig.Spawn.RayDepth)
		if ground then
			made += 1
			table.insert(out, { position = ground, tier = tier, poi = poi })
		end
	end
end

function LootSpawner.clear()
	generation += 1
	LootRegistry.clear()
	local folder = Workspace:FindFirstChild("DriftlineLoot")
	if folder then
		folder:SetAttribute("HotZone", nil)
	end
end

function LootSpawner.report(): { [string]: any }
	return lastReport
end

-- Builds the floor loot. Yields (batches); call from a task. Returns the item count.
function LootSpawner.spawn(rng: Random?): number
	LootSpawner.clear()
	local myGeneration = generation
	local random = rng or Random.new()
	local map = MatchConfig.Map
	local areas = areaFolders()
	local spots, covered = taggedSpots()

	local planAreas = {}
	local names = {}
	for _, area in areas do
		table.insert(names, area.name)
		if not covered[area.name] then
			table.insert(planAreas, {
				name = area.name,
				tier = tierOf(area.name),
				area = math.pi * LootConfig.Spawn.PoiRadius ^ 2,
			})
		end
	end
	local plan =
		LootTables.planSpots(planAreas, LootConfig.Spawn.WildernessPoints, LootConfig.Budget.MaxFloorParts)

	local hot = LootTables.pickHotZone(random, names)
	local folder = Workspace:FindFirstChild("DriftlineLoot")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DriftlineLoot"
		folder.Parent = Workspace
	end
	if hot then
		folder:SetAttribute("HotZone", hot)
	end

	-- procedural points (ray casts in small slices so a spawn never freezes the server)
	for _, area in areas do
		if not covered[area.name] then
			scatter(
				random,
				area.position,
				LootConfig.Spawn.PoiRadius,
				plan.points[area.name] or 0,
				tierOf(area.name),
				area.name,
				spots
			)
			if generation ~= myGeneration then
				return 0
			end
			task.wait()
		end
	end
	local half = MatchConfig.studs(map.SizeMeters) / 2 * 0.9
	local wilderness = {}
	scatter(random, map.Center, half * 1.2, plan.wilderness, "Low", "", wilderness)
	for _, spot in wilderness do
		-- keep wilderness spots inside the square map and away from the named areas' own tables
		if
			math.abs(spot.position.X - map.Center.X) <= half
			and math.abs(spot.position.Z - map.Center.Z) <= half
		then
			table.insert(spots, spot)
		end
	end

	local placed = 0
	local inBatch = 0
	for _, spot in spots do
		if generation ~= myGeneration then
			return placed
		end
		local rolls = LootTables.rollPoint(spot.tier, random, { hot = hot ~= nil and spot.poi == hot })
		for i, roll in rolls do
			if placed >= LootConfig.Budget.MaxFloorParts then
				break
			end
			local angle = (i / #rolls) * math.pi * 2
			local offset = if #rolls > 1
				then Vector3.new(math.cos(angle), 0, math.sin(angle)) * LootConfig.Spawn.SpotSpread
				else Vector3.zero
			LootRegistry.spawn({ id = roll.id, count = roll.count }, spot.position + offset)
			placed += 1
			inBatch += 1
			if inBatch >= LootConfig.Budget.SpawnBatch then
				inBatch = 0
				task.wait()
				if generation ~= myGeneration then
					return placed
				end
			end
		end
	end
	lastReport = { items = placed, spots = #spots, hotZone = hot, planned = plan.items, scale = plan.scale }
	print(string.format("[Loot] %d floor items at %d spots, hot zone: %s", placed, #spots, tostring(hot)))
	return placed
end

return LootSpawner
