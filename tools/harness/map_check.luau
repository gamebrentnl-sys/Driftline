--!nocheck
--[[
	map_check (manual, Lune)

	Samples the shared MapHeight function over the whole map and prints what a
	reviewer wants to see without opening Studio:
	  - how long evaluating every terrain column takes (an estimate of the
	    server's terrain build time; Studio is usually within 2x of Lune)
	  - outcrop count, highest walkable point, slope histogram
	  - an ASCII height map (+Z north is up)
	  - optionally a 512 x 512 greyscale PGM image of heights

	Run from the repo root:
	  rojo build default.project.json --output Driftline.rbxl
	  lune run tools/harness/map_check Driftline.rbxl [heights.pgm]
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Env = require("../../tests/lib/Env")

local placePath = process.args[1] or "Driftline.rbxl"
local pgmPath = process.args[2]

local place = Env.loadPlace(placePath)
local MapHeight = place.require(place.find("ReplicatedStorage.Shared.Map.MapHeight"))
local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
local MapConfig = place.require(place.find("ReplicatedStorage.Shared.Map.MapConfig"))

local half = MapLayout.Half
local reach = half + MapConfig.SkirtStuds
local voxel = MapConfig.Voxel

-- 1. Time every column the terrain writer would sample.
local columns = math.ceil(reach * 2 / voxel)
local started = os.clock()
local minH, maxH = math.huge, -math.huge
local waterColumns = 0
for i = 0, columns - 1 do
	local x = -reach + i * voxel + voxel / 2
	for k = 0, columns - 1 do
		local z = -reach + k * voxel + voxel / 2
		local h, _, water = MapHeight.sample(x, z)
		minH = math.min(minH, h)
		maxH = math.max(maxH, h)
		if water then
			waterColumns += 1
		end
	end
end
print(
	string.format(
		"columns: %d x %d = %d, height %.1f .. %.1f, water columns %d",
		columns,
		columns,
		columns * columns,
		minH,
		maxH,
		waterColumns
	)
)
print(
	string.format(
		"sampling every column took %.1f s (terrain writing adds voxel work on top)",
		os.clock() - started
	)
)
print("outcrops in the playable square:", #MapHeight.allOutcrops(), "(target 900-1400)")

-- 2. Slope histogram and highest walkable point over the playable square.
local buckets = { 0, 0, 0, 0, 0, 0 } -- <10, 10-20, 20-30, 30-45.6, 45.6-60, >60
local highestWalkable = -math.huge
local step = 8
for x = -half, half, step do
	for z = -half, half, step do
		local slope = MapHeight.slopeAt(x, z, step / 2)
		local index = if slope < 10
			then 1
			elseif slope < 20 then 2
			elseif slope < 30 then 3
			elseif slope < 45.6 then 4
			elseif slope < 60 then 5
			else 6
		buckets[index] += 1
		if slope < 45.6 then
			highestWalkable = math.max(highestWalkable, (MapHeight.sample(x, z)))
		end
	end
end
local total = 0
for _, n in buckets do
	total += n
end
print(string.format("highest walkable point: %.1f", highestWalkable))
print("slope histogram (share of the playable square):")
for i, label in { "<10", "10-20", "20-30", "30-45.6", "45.6-60", ">60" } do
	print(string.format("  %-8s %5.1f %%", label, buckets[i] / total * 100))
end

-- 3. ASCII map (each character about 60 x 120 studs).
print("\nASCII map (^ ridge, + high, ~ water, = road, # location, . ground), north up:")
local locationAt = {}
for _, location in MapLayout.Locations do
	local cx = math.floor((location.x + half) / (half * 2) * 71 + 0.5)
	local cz = math.floor((half - location.z) / (half * 2) * 40 + 0.5)
	locationAt[cz * 100 + cx] = string.sub(location.name, 1, 1)
end
for row = 0, 40 do
	local line = ""
	for col = 0, 71 do
		local label = locationAt[row * 100 + col]
		if label then
			line ..= label
		else
			local x = -half + col / 71 * half * 2
			local z = half - row / 40 * half * 2
			local h, material, water = MapHeight.sample(x, z)
			local c = "."
			if water then
				c = "~"
			elseif material == "Asphalt" then
				c = "="
			elseif h > 100 then
				c = "^"
			elseif h > 35 then
				c = "+"
			elseif h < -10 then
				c = "v"
			end
			line ..= c
		end
	end
	print(line)
end

-- 4. PGM image of heights (white = high).
if pgmPath then
	local size = 512
	local rows = { "P2", `{size} {size}`, "255" }
	for row = 0, size - 1 do
		local values = table.create(size)
		local z = half - row / (size - 1) * half * 2
		for col = 0, size - 1 do
			local x = -half + col / (size - 1) * half * 2
			local h = MapHeight.sample(x, z)
			values[col + 1] = tostring(math.clamp(math.floor((h + 40) / 440 * 255), 0, 255))
		end
		table.insert(rows, table.concat(values, " "))
	end
	fs.writeFile(pgmPath, table.concat(rows, "\n"))
	print("wrote", pgmPath)
end
