--[[
	LootRegistry

	Every item lying on the ground. The server owns the truth (a table by id); the
	Part in Workspace.DriftlineLoot is just its visible body. A spatial hash (cells of
	24 studs) answers "what is near position p" without scanning everything.

	Item ids are server counters (never reused), so a client cannot guess one.
	Removing an item is atomic: remove() returns the item once, later calls get nil.

	Part tags / attributes (also used by the ping system, spec 03):
	  tag DriftlineLoot, DriftlinePingable
	  LootId, ItemId, Count, Rarity (1-4); PingKind "Item", PingItemId, PingLabel, PingRarity
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local InventoryMath = require(ReplicatedStorage.Shared.Loot.InventoryMath)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)

local CELL = 24

export type Floor = {
	id: number,
	item: InventoryMath.Item,
	part: BasePart,
	position: Vector3,
	cell: string,
	kind: string, -- "Item" or "Box" (death box: `entries` instead of `item`)
	entries: { InventoryMath.Item }?,
	ownerUserId: number?,
	ownerName: string?,
}

local LootRegistry = {}

local byId: { [number]: Floor } = {}
local cells: { [string]: { [number]: true } } = {}
local nextId = 1
local total = 0
local folder: Folder? = nil

local function cellKey(position: Vector3): string
	return string.format("%d,%d", math.floor(position.X / CELL), math.floor(position.Z / CELL))
end

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = Workspace:FindFirstChild("DriftlineLoot")
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = "DriftlineLoot"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

local function partSize(def: ItemCatalog.Item): Vector3
	if def.Kind == "Weapon" then
		return Vector3.new(0.5, 0.5, 2.6)
	elseif def.Kind == "Armor" then
		return Vector3.new(1.4, 1.6, 0.6)
	elseif def.Kind == "Backpack" then
		return Vector3.new(1.3, 1.6, 0.9)
	elseif def.Kind == "Ammo" then
		return Vector3.new(0.9, 0.6, 0.9)
	end
	return Vector3.new(0.7, 0.7, 0.7)
end

local function buildPart(floor: Floor, def: ItemCatalog.Item, position: Vector3)
	local part = Instance.new("Part")
	part.Name = "Loot_" .. def.Id
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = false
	part.Size = partSize(def)
	part.Material = Enum.Material.Neon
	part.Color = ItemCatalog.rarityColor(def.Rarity)
	part.CFrame = CFrame.new(position)
	pcall(function()
		part.CollisionGroup = GunplayNet.CollisionGroups.Effects
	end)
	part:SetAttribute("LootId", floor.id)
	part:SetAttribute("ItemId", def.Id)
	part:SetAttribute("Count", floor.item.count)
	part:SetAttribute("Rarity", def.Rarity)
	part:SetAttribute("PingKind", "Item")
	part:SetAttribute("PingItemId", def.Id)
	part:SetAttribute("PingLabel", def.Name)
	part:SetAttribute("PingRarity", def.Rarity)
	CollectionService:AddTag(part, "DriftlineLoot")
	CollectionService:AddTag(part, "DriftlinePingable")
	part.Parent = getFolder()
	return part
end

-- Tall thin light for Epic and Legendary items (the client fades it with distance).
local function buildBeam(part: BasePart, rarity: number): BasePart
	local beam = Instance.new("Part")
	beam.Name = "Beam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanTouch = false
	beam.CanQuery = false
	beam.CastShadow = false
	beam.Size = Vector3.new(0.35, LootConfig.Beams.Height, 0.35)
	beam.Material = Enum.Material.Neon
	beam.Color = ItemCatalog.rarityColor(rarity)
	beam.Transparency = 0.55
	beam.CFrame = CFrame.new(part.Position + Vector3.new(0, LootConfig.Beams.Height / 2, 0))
	beam:AddTag("DriftlineLootBeam")
	beam.Parent = part
	return beam
end

-- Puts an item on the ground at `position` (the middle of the item). Returns its id.
function LootRegistry.spawn(item: InventoryMath.Item, position: Vector3): number?
	local def = ItemCatalog.get(item.id)
	if not def or item.count < 1 then
		return nil
	end
	local id = nextId
	nextId += 1
	local floor = {
		id = id,
		item = { id = item.id, count = math.floor(item.count), mag = item.mag, fraction = item.fraction },
		position = position,
		cell = cellKey(position),
		kind = "Item",
	} :: any
	floor.part = buildPart(floor, def, position)
	if def.Rarity >= LootConfig.Beams.MinRarity then
		buildBeam(floor.part, def.Rarity)
	end
	byId[id] = floor
	cells[floor.cell] = cells[floor.cell] or {}
	cells[floor.cell][id] = true
	total += 1
	return id
end

-- A death box: a lootable container with a list of entries. Colour and beam follow its best item.
function LootRegistry.spawnBox(
	entries: { InventoryMath.Item },
	position: Vector3,
	owner: { userId: number, name: string }?,
	rarity: number
): number
	local id = nextId
	nextId += 1
	local floor = {
		id = id,
		item = { id = "Box", count = 1 },
		entries = entries,
		position = position,
		cell = cellKey(position),
		kind = "Box",
		ownerUserId = owner and owner.userId,
		ownerName = owner and owner.name,
	} :: any
	local part = Instance.new("Part")
	part.Name = "DeathBox"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = false
	part.Size = Vector3.new(2.6, 1.4, 1.8)
	part.Material = Enum.Material.Neon
	part.Color = ItemCatalog.rarityColor(rarity)
	part.CFrame = CFrame.new(position)
	pcall(function()
		part.CollisionGroup = GunplayNet.CollisionGroups.Effects
	end)
	part:SetAttribute("LootId", id)
	part:SetAttribute("Rarity", rarity)
	part:SetAttribute("PingKind", "DeathBox")
	part:SetAttribute("PingLabel", (if owner then owner.name else "Unknown") .. "'s box")
	part:SetAttribute("PingRarity", rarity)
	if owner then
		part:SetAttribute("PingOwnerUserId", owner.userId)
	end
	CollectionService:AddTag(part, "DriftlineLoot")
	CollectionService:AddTag(part, "DriftlineDeathBox")
	CollectionService:AddTag(part, "DriftlinePingable")
	part.Parent = getFolder()
	floor.part = part
	buildBeam(part, math.max(rarity, LootConfig.Beams.MinRarity))
	byId[id] = floor
	cells[floor.cell] = cells[floor.cell] or {}
	cells[floor.cell][id] = true
	total += 1
	return id
end

function LootRegistry.get(id: number): Floor?
	return byId[id]
end

-- Removes and returns the item (nil if it is already gone: second pickups lose here).
function LootRegistry.remove(id: number): InventoryMath.Item?
	local floor = byId[id]
	if not floor then
		return nil
	end
	byId[id] = nil
	total -= 1
	local bucket = cells[floor.cell]
	if bucket then
		bucket[id] = nil
		if next(bucket) == nil then
			cells[floor.cell] = nil
		end
	end
	if floor.part then
		floor.part:Destroy()
	end
	return floor.item
end

-- A partly picked-up stack stays on the floor with the rest.
function LootRegistry.setCount(id: number, count: number)
	local floor = byId[id]
	if not floor then
		return
	end
	if count < 1 then
		LootRegistry.remove(id)
		return
	end
	floor.item.count = count
	floor.part:SetAttribute("Count", count)
end

-- Floor items within `radius` of `position`, nearest first, at most `limit`.
function LootRegistry.near(position: Vector3, radius: number, limit: number?): { Floor }
	local out: { Floor } = {}
	local reach = math.ceil(radius / CELL)
	local cx, cz = math.floor(position.X / CELL), math.floor(position.Z / CELL)
	for dx = -reach, reach do
		for dz = -reach, reach do
			local bucket = cells[string.format("%d,%d", cx + dx, cz + dz)]
			if bucket then
				for id in bucket do
					local floor = byId[id]
					if floor and (floor.position - position).Magnitude <= radius then
						table.insert(out, floor)
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		return (a.position - position).Magnitude < (b.position - position).Magnitude
	end)
	if limit and #out > limit then
		for i = #out, limit + 1, -1 do
			out[i] = nil
		end
	end
	return out
end

function LootRegistry.count(): number
	return total
end

function LootRegistry.clear()
	for id in table.clone(byId) do
		LootRegistry.remove(id)
	end
	byId = {}
	cells = {}
	total = 0
end

-- Ground height below `origin` (or `origin` itself when nothing is hit).
function LootRegistry.groundBelow(origin: Vector3, ignore: { Instance }?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	params.CollisionGroup = GunplayNet.CollisionGroups.WorldOnly
	local ok, result = pcall(function()
		return Workspace:Raycast(origin, Vector3.new(0, -12, 0), params)
	end)
	if ok and result then
		return result.Position + Vector3.new(0, 0.5, 0)
	end
	return origin
end

-- Ground below a far-off point: casts down through the arena, ignoring loot and characters.
function LootRegistry.surfaceAt(x: number, z: number, topY: number, depth: number): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { getFolder() }
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(Vector3.new(x, topY, z), Vector3.new(0, -depth, 0), params)
	if result and result.Material ~= Enum.Material.Water then
		return result.Position + Vector3.new(0, 0.6, 0)
	end
	return nil
end

-- Drops items around `origin` (the player's feet). Spread so they don't stack.
function LootRegistry.dropAround(items: { InventoryMath.Item }, origin: Vector3, ignore: { Instance }?)
	local ids = {}
	for i, item in items do
		local angle = (i / math.max(#items, 1)) * math.pi * 2
		local offset = if #items > 1
			then Vector3.new(math.cos(angle), 0, math.sin(angle)) * 2.2
			else Vector3.zero
		local spot = LootRegistry.groundBelow(origin + offset + Vector3.new(0, 2, 0), ignore)
		local id = LootRegistry.spawn(item, spot)
		if id then
			table.insert(ids, id)
		end
	end
	return ids
end

return LootRegistry
