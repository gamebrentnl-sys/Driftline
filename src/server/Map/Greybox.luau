--[[
	Greybox

	Placeholder block-outs for locations that have no authored module yet, and
	for the 12 spill-off camps. Deterministic: the random numbers come from a
	seed made of the location's name, so two builds give identical parts.

	Buildings are hollow: floor slabs every 12 studs, four walls with two 6 x 8
	door gaps on the ground floor, a roof, and an exterior 35 degree ramp to the
	roof for multi-floor blocks, so greybox matches are playable.
	When a location gets a real module (World.get(name)), the Arena skips this.

	Spec: docs/specs/map/p0e-greybox-rail-markers.md section 2.1-2.2.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MarkerPlan = require(ReplicatedStorage.Shared.Map.MarkerPlan)

local Greybox = {}

local FLOOR = 12 -- floor height (kit)
local WALL = 1.5
local DOOR_W, DOOR_H = 6, 8
local RAMP_WIDTH = 6
local RAMP_TAN = math.tan(math.rad(35))

export type Block = {
	x: number, -- local centre
	z: number,
	w: number, -- size along x
	d: number, -- size along z
	floors: number,
	baseY: number, -- ground level at the block
	solid: boolean?, -- landmark: no interior
}

export type Result = { blocks: { Block }, landmark: { x: number, z: number, baseY: number }? }

-- Landmark heights from full-map section 3.2 (default 90).
local LANDMARK_HEIGHT: { [string]: number } = {
	["Cinder Yard"] = 110,
	Pumpline = 60,
	["Ferrous Quay"] = 90,
	["Low Line Station"] = 50,
	Saltworks = 140,
	["Basalt Cut"] = 70,
	["Relay Ridge"] = 160,
	Highstep = 70,
	["Gannet Point"] = 70,
	Headwater = 40,
	Copperline = 70,
	["Gale Row"] = 120,
}

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	if parent.Name == "Headwater" then
		-- Keep the original contact properties even on the sloped walkways.
		part.CustomPhysicalProperties = part.CurrentPhysicalProperties
		if name == "Roof" or name == "Floor" then
			part.Material = Enum.Material.Concrete
			part.Color = Color3.fromRGB(128, 121, 108)
		elseif name == "Wall" or name == "Landmark" then
			part.Material = Enum.Material.CorrodedMetal
			part.Color = Color3.fromRGB(127, 85, 63)
		elseif name == "Ramp" or name == "RampLanding" or name == "GateDeck" then
			part.Material = Enum.Material.DiamondPlate
			part.Color = Color3.fromRGB(71, 81, 84)
		end
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Local studs to world (the arena centre is added).
local function at(centre: Vector3, x: number, y: number, z: number): Vector3
	return centre + Vector3.new(x, y, z)
end

-- A hollow building. Walls reach down 3 studs below `baseY` so slopes never leave gaps.
local function building(parent: Instance, centre: Vector3, block: Block, color: Color3)
	local height = block.floors * FLOOR
	local top = block.baseY + height
	local x, z, w, d = block.x, block.z, block.w, block.d
	-- Floor slabs: the ground floor and one per upper floor, plus the roof.
	for level = 0, block.floors do
		local y = block.baseY + level * FLOOR
		makePart(
			parent,
			if level == block.floors then "Roof" else "Floor",
			Vector3.new(w, 1, d),
			CFrame.new(at(centre, x, y - 0.5, z)),
			color
		)
	end
	local wallHeight = height + 3
	local wallY = block.baseY - 3 + wallHeight / 2
	-- Side walls (along z) are solid; the north and south walls have a door gap on the ground floor.
	for _, side in { -1, 1 } do
		makePart(
			parent,
			"Wall",
			Vector3.new(WALL, wallHeight, d),
			CFrame.new(at(centre, x + side * (w - WALL) / 2, wallY, z)),
			color
		)
	end
	for _, side in { -1, 1 } do
		local wz = z + side * (d - WALL) / 2
		local piece = (w - DOOR_W) / 2
		makePart(
			parent,
			"Wall",
			Vector3.new(piece, wallHeight, WALL),
			CFrame.new(at(centre, x - (DOOR_W + piece) / 2, wallY, wz)),
			color
		)
		makePart(
			parent,
			"Wall",
			Vector3.new(piece, wallHeight, WALL),
			CFrame.new(at(centre, x + (DOOR_W + piece) / 2, wallY, wz)),
			color
		)
		-- Above the door.
		local lintelHeight = top - (block.baseY + DOOR_H)
		makePart(
			parent,
			"Lintel",
			Vector3.new(DOOR_W, lintelHeight, WALL),
			CFrame.new(at(centre, x, block.baseY + DOOR_H + lintelHeight / 2, wz)),
			color
		)
	end
	-- Exterior ramp to the roof (35 degrees) along the east wall.
	if block.floors >= 2 then
		local run = height / RAMP_TAN
		local start = at(centre, x + w / 2 + RAMP_WIDTH / 2, block.baseY, z - d / 2 + run)
		local finish = at(centre, x + w / 2 + RAMP_WIDTH / 2, top, z - d / 2)
		local middle = (start + finish) / 2
		local ramp = makePart(
			parent,
			"Ramp",
			Vector3.new(RAMP_WIDTH, 1, (finish - start).Magnitude),
			CFrame.lookAt(middle, finish) * CFrame.new(0, -0.5, 0),
			color
		)
		ramp.Color = color:Lerp(Color3.new(1, 1, 1), 0.15)
		-- A landing from the ramp top onto the roof.
		makePart(
			parent,
			"RampLanding",
			Vector3.new(RAMP_WIDTH, 1, 4),
			CFrame.new(at(centre, x + w / 2 + RAMP_WIDTH / 2, top - 0.5, z - d / 2 - 2)),
			color
		)
	end
end

local function groundMin(x: number, z: number, w: number, d: number): (number, number)
	local lo, hi = math.huge, -math.huge
	for _, offset in { { 0, 0 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local h = MapHeight.heightAt(x + offset[1] * w / 2, z + offset[2] * d / 2)
		lo, hi = math.min(lo, h), math.max(hi, h)
	end
	return lo, hi
end

local function overlaps(blocks: { Block }, x: number, z: number, w: number, d: number, gap: number): boolean
	for _, other in blocks do
		if
			math.abs(x - other.x) < (w + other.w) / 2 + gap
			and math.abs(z - other.z) < (d + other.d) / 2 + gap
		then
			return true
		end
	end
	return false
end

-- Places `count` blocks inside a circle, on gentle ground, not overlapping.
local function scatterBlocks(
	rng: Random,
	x0: number,
	z0: number,
	radius: number,
	count: number,
	minSize: number,
	maxSize: number,
	maxFloors: number,
	blocks: { Block }
)
	for _ = 1, count do
		for attempt = 1, 24 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = radius * math.sqrt(rng:NextNumber()) * 0.8
			local x, z = x0 + math.cos(angle) * distance, z0 + math.sin(angle) * distance
			local w, d = rng:NextNumber(minSize, maxSize), rng:NextNumber(minSize, maxSize)
			local floors = rng:NextInteger(1, maxFloors)
			local lo, hi = groundMin(x, z, w, d)
			local flat = hi - lo <= 3 or attempt == 24
			if flat and not overlaps(blocks, x, z, w + 12, d + 12, 6) then
				table.insert(blocks, { x = x, z = z, w = w, d = d, floors = floors, baseY = lo })
				break
			end
		end
	end
end

-- Landmark tower: a solid shaft (no interior).
local function landmark(
	parent: Instance,
	centre: Vector3,
	x: number,
	z: number,
	baseY: number,
	height: number,
	color: Color3
)
	makePart(
		parent,
		"Landmark",
		Vector3.new(16, height + 3, 16),
		CFrame.new(at(centre, x, baseY - 3 + (height + 3) / 2, z)),
		color:Lerp(Color3.new(1, 1, 1), 0.3)
	)
end

local function customBlocks(location: MapLayout.Location, rng: Random, blocks: { Block })
	local name = location.name
	if name == "Highstep" then
		local t = MapLayout.Landforms.Terraces
		for i, level in t.levels do
			local x = t.x + (#t.levels * t.depth) / 2 - t.depth * (i - 0.5)
			table.insert(blocks, {
				x = x,
				z = t.z + rng:NextNumber(-50, 50),
				w = 36,
				d = rng:NextNumber(70, 110),
				floors = if i % 2 == 0 then 2 else 1,
				baseY = level,
			})
		end
	elseif name == "Basalt Cut" then
		local pit = MapLayout.Landforms.BasaltPit
		table.insert(blocks, { x = pit.x, z = pit.z, w = 44, d = 44, floors = 3, baseY = pit.floorY })
		for i = 1, 4 do
			local angle = (i - 0.5) * math.pi / 2
			table.insert(blocks, {
				x = pit.x + math.cos(angle) * 240,
				z = pit.z + math.sin(angle) * 240,
				w = 22,
				d = 18,
				floors = 1,
				baseY = pit.rimY,
			})
		end
	elseif name == "Relay Ridge" then
		local hill = MapLayout.Landforms.RelayHill
		table.insert(
			blocks,
			{ x = hill.x + 25, z = hill.z - 15, w = 30, d = 24, floors = 1, baseY = hill.plateauY }
		)
		table.insert(
			blocks,
			{ x = hill.x - 28, z = hill.z + 20, w = 20, d = 20, floors = 1, baseY = hill.plateauY }
		)
	elseif name == "Low Line Station" then
		-- A canopy block on the saddle (the tunnel itself comes with the station package).
		table.insert(
			blocks,
			{ x = location.x, z = location.z + 20, w = 60, d = 40, floors = 2, baseY = location.groundY }
		)
		table.insert(
			blocks,
			{ x = location.x + 70, z = location.z - 30, w = 24, d = 24, floors = 1, baseY = location.groundY }
		)
	elseif name == "Headwater" then
		-- Two gate towers either side of the river at B1; the deck is built in build().
		table.insert(blocks, {
			x = location.x - 40,
			z = location.z,
			w = 16,
			d = 16,
			floors = 2,
			baseY = MapHeight.heightAt(location.x - 40, location.z),
		})
		table.insert(blocks, {
			x = location.x + 40,
			z = location.z,
			w = 16,
			d = 16,
			floors = 2,
			baseY = MapHeight.heightAt(location.x + 40, location.z),
		})
	end
end

local CLASS_BLOCKS = { Major = { 8, 11 }, Medium = { 6, 8 }, Minor = { 3, 5 } }

--[[
	Builds a greybox location into `parent` (the area folder). `centre` is the
	world position of the arena centre. Returns the blocks (for the markers) and
	where the landmark stands (for the signs).
]]
function Greybox.build(location: MapLayout.Location, parent: Instance, centre: Vector3): Result
	local rng = Random.new(MarkerPlan.seed(location.name))
	local color = Color3.fromRGB(location.color[1], location.color[2], location.color[3])
	local blocks: { Block } = {}
	local custom = location.pad == "Custom"
	if custom then
		customBlocks(location, rng, blocks)
	else
		local range = CLASS_BLOCKS[location.class]
		local count = rng:NextInteger(range[1], range[2])
		local maxFloors = if location.class == "Major" then 3 else 2
		scatterBlocks(rng, location.x, location.z, location.radius, count, 30, 62, maxFloors, blocks)
	end
	for _, block in blocks do
		building(parent, centre, block, color)
	end

	-- Headwater's deck across the river.
	if location.name == "Headwater" then
		local y = 16
		makePart(
			parent,
			"GateDeck",
			Vector3.new(80, 2, 16),
			CFrame.new(at(centre, location.x, y, location.z)),
			color
		)
	end

	-- One landmark per location, on gentle ground away from the blocks.
	local height = LANDMARK_HEIGHT[location.name] or 90
	local lx, lz = location.x, location.z
	for _ = 1, 20 do
		if not overlaps(blocks, lx, lz, 28, 28, 4) then
			break
		end
		lx += rng:NextNumber(-40, 40)
		lz += rng:NextNumber(-40, 40)
	end
	local baseY = MapHeight.heightAt(lx, lz)
	if location.name == "Relay Ridge" then
		lx, lz, baseY =
			MapLayout.Landforms.RelayHill.x,
			MapLayout.Landforms.RelayHill.z,
			MapLayout.Landforms.RelayHill.plateauY
	end
	landmark(parent, centre, lx, lz, baseY, height, color)
	return { blocks = blocks, landmark = { x = lx, z = lz, baseY = baseY } }
end

-- Camps: 2-4 small blocks or shipping containers.
function Greybox.buildCamp(camp: MapLayout.Camp, parent: Instance, centre: Vector3): Result
	local rng = Random.new(MarkerPlan.seed(camp.id))
	local blocks: { Block } = {}
	local color = Color3.fromRGB(150, 146, 134)
	local count = rng:NextInteger(2, 4)
	scatterBlocks(rng, camp.x, camp.z, camp.radius, count, 14, 22, 1, blocks)
	for i, block in blocks do
		if i % 2 == 0 then
			-- A shipping container (8.6 x 8.6 x 17.2) instead of a hut.
			makePart(
				parent,
				"Container",
				Vector3.new(8.6, 8.6, 17.2),
				CFrame.new(at(centre, block.x, block.baseY + 4.3 - 0.5, block.z)),
				Color3.fromRGB(176, 98, 66)
			)
			block.w, block.d, block.floors = 8.6, 17.2, 0
		else
			building(parent, centre, block, color)
		end
	end
	return { blocks = blocks, landmark = nil }
end

return Greybox
