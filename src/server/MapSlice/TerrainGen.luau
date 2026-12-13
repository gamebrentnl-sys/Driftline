--[[
	TerrainGen

	Builds the map slice's ground with Roblox smooth terrain, from a height
	function made of a few readable features rather than pure noise:

	  - Rolling base ground with small dunes.
	  - A dry wash (old riverbed) that snakes across the map: a low, sandy
	    route with gentle banks, good for fast rotations with little cover.
	  - Hills: broad, walkable rises for small sites with a view.
	  - Mesas: flat-topped rock plateaus with steep sides, for long-range
	    sightlines and high ground.
	  - Edge cliffs that close off the slice.
	  - Flat pads where the points of interest sit, with smooth falloff.

	Materials are painted by slope and feature: sand in the wash, rock on
	steep faces, sandstone on medium slopes and mesa tops, dry ground with
	grass patches on flats. Slopes steeper than ~45° can't be walked on
	(matching the movement controller), so cliffs act as walls.

	Coordinates: the slice is centered on CENTER. "Local" means relative to
	that center, in studs, on the X/Z plane.
]]

local Workspace = game:GetService("Workspace")

local TerrainGen = {}

local VOXEL = 4

export type Pad = {
	position: Vector2, -- Local X/Z center.
	radius: number, -- Fully flat inside 0.8 * radius, blends out to 1.3 * radius.
	height: number, -- World Y of the flat ground.
	material: Enum.Material,
}

export type Mesa = {
	position: Vector2,
	radius: number,
	height: number, -- Height of the flat top above the base ground.
}

export type Hill = {
	position: Vector2,
	radius: number, -- Gentle slope out to this distance.
	height: number,
}

export type Layout = {
	center: Vector3, -- World position of the slice's center (on the ground plane).
	halfSize: number, -- Half of the slice's width, in studs.
	pads: { Pad },
	mesas: { Mesa },
	hills: { Hill },
	wash: { Vector2 }, -- Polyline (local) the dry wash follows.
	seed: number,
}

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Fractal noise in roughly -1..1.
local function fbm(x: number, z: number, seed: number, octaves: number): number
	local total, amplitude, frequency, norm = 0, 1, 1, 0
	for _ = 1, octaves do
		total += math.noise(x * frequency, z * frequency, seed) * amplitude
		norm += amplitude
		amplitude *= 0.5
		frequency *= 2
	end
	return total / norm * 2
end

local function distanceToSegment(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function distanceToPolyline(p: Vector2, points: { Vector2 }): number
	local best = math.huge
	for i = 1, #points - 1 do
		best = math.min(best, distanceToSegment(p, points[i], points[i + 1]))
	end
	return best
end

--[[
	Returns two functions for a layout:
	  heightAt(x, z)  world Y of the ground at local x, z
	  sampleAt(x, z)  height plus info used for painting (wash and pad weights)
]]
function TerrainGen.makeHeightField(layout: Layout)
	local seed = layout.seed
	local half = layout.halfSize

	local function sample(x: number, z: number): (number, number, number)
		-- Base ground: broad rolls plus small dunes. Around 8-30 studs.
		local h = 16 + fbm(x / 420, z / 420, seed, 3) * 10 + fbm(x / 70, z / 70, seed + 7, 2) * 1.5

		-- Dry wash: carved channel with a flat sandy floor and walkable banks.
		local p = Vector2.new(x, z)
		local washDistance = distanceToPolyline(p, layout.wash)
		-- Wiggle the bank line so it doesn't look ruled.
		washDistance += fbm(x / 60, z / 60, seed + 3, 2) * 8
		local washWeight = 1 - smoothstep(26, 70, washDistance)
		h = lerp(h, 2, washWeight)

		-- Hills: broad, walkable bumps (max slope stays under ~20°).
		for _, hill in layout.hills do
			local d = (p - hill.position).Magnitude
			h += hill.height * (1 - smoothstep(0, hill.radius, d))
		end

		-- Mesas: flat tops, steep sides, noisy outline.
		for _, mesa in layout.mesas do
			local d = (p - mesa.position).Magnitude
			if d > mesa.radius * 1.15 + 50 then
				continue
			end
			local edgeNoise = fbm(x / 50, z / 50, seed + 11, 2) * mesa.radius * 0.15
			local inside = 1 - smoothstep(mesa.radius - 14, mesa.radius + 6, d + edgeNoise)
			-- A lower shelf around the top gives a step to climb onto.
			local shelf = 1 - smoothstep(mesa.radius + 6, mesa.radius + 40, d + edgeNoise)
			local top = h + mesa.height + fbm(x / 40, z / 40, seed + 13, 2) * 2
			local shelfHeight = h + mesa.height * 0.25
			h = math.max(h, lerp(h, shelfHeight, shelf))
			h = math.max(h, lerp(h, top, inside))
		end

		-- Edge cliffs: the outer 90 studs rise into a wall of rock.
		local edgeDistance = half - math.max(math.abs(x), math.abs(z))
		local edgeWeight = 1 - smoothstep(10, 90, edgeDistance)
		h = lerp(h, 150 + fbm(x / 80, z / 80, seed + 17, 2) * 20, edgeWeight)

		-- POI pads win over everything else.
		local padWeightTotal = 0
		for _, pad in layout.pads do
			local d = (p - pad.position).Magnitude
			local w = 1 - smoothstep(pad.radius * 0.8, pad.radius * 1.3, d)
			if w > 0 then
				h = lerp(h, pad.height - layout.center.Y, w)
				padWeightTotal = math.max(padWeightTotal, w)
			end
		end

		return h + layout.center.Y, washWeight, padWeightTotal
	end

	local function heightAt(x: number, z: number): number
		local h = sample(x, z)
		return h
	end

	return heightAt, sample
end

local function padMaterialAt(layout: Layout, x: number, z: number): Enum.Material?
	local p = Vector2.new(x, z)
	for _, pad in layout.pads do
		if (p - pad.position).Magnitude < pad.radius * 0.95 then
			return pad.material
		end
	end
	return nil
end

-- Picks the surface material for a column.
local function surfaceMaterial(
	layout: Layout,
	x: number,
	z: number,
	slopeDegrees: number,
	washWeight: number,
	padWeight: number,
	heightAboveBase: number
): Enum.Material
	if slopeDegrees > 40 then
		return Enum.Material.Rock
	end
	if padWeight > 0.6 then
		local padMaterial = padMaterialAt(layout, x, z)
		if padMaterial then
			return padMaterial
		end
	end
	if washWeight > 0.55 then
		return Enum.Material.Sand
	end
	if slopeDegrees > 24 then
		return Enum.Material.Sandstone
	end
	if heightAboveBase > 55 then
		-- Mesa tops: sandstone with patches of dry grass.
		return if math.noise(x / 30, z / 30, layout.seed + 23) > 0.15
			then Enum.Material.Grass
			else Enum.Material.Sandstone
	end
	local patch = math.noise(x / 45, z / 45, layout.seed + 29)
	if patch > 0.25 then
		return Enum.Material.Grass
	elseif patch < -0.35 then
		return Enum.Material.Sand
	end
	return Enum.Material.Ground
end

-- Terrain colors for the Canyon biome: warm, sun-bleached, a little stylized.
function TerrainGen.applyCanyonColors()
	local terrain = Workspace.Terrain
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(170, 116, 82))
	terrain:SetMaterialColor(Enum.Material.Sandstone, Color3.fromRGB(198, 150, 104))
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(216, 190, 146))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(156, 122, 88))
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(132, 140, 76))
	terrain:SetMaterialColor(Enum.Material.Pavement, Color3.fromRGB(150, 146, 138))
	terrain:SetMaterialColor(Enum.Material.Concrete, Color3.fromRGB(170, 164, 150))
end

--[[
	Writes the terrain, one 256 x 256 stud chunk at a time, yielding between
	chunks so the server stays responsive. Takes a few seconds.
]]
function TerrainGen.build(layout: Layout)
	local terrain = Workspace.Terrain
	local _, sample = TerrainGen.makeHeightField(layout)

	local half = layout.halfSize
	local columns = math.floor(half * 2 / VOXEL)
	local chunkColumns = 64
	local originX = layout.center.X - half
	local originZ = layout.center.Z - half

	for chunkX = 0, columns - 1, chunkColumns do
		for chunkZ = 0, columns - 1, chunkColumns do
			local nx = math.min(chunkColumns, columns - chunkX)
			local nz = math.min(chunkColumns, columns - chunkZ)

			-- Heights with a one-column border for slope.
			local heights = {}
			local washes = {}
			local pads = {}
			local minH, maxH = math.huge, -math.huge
			for i = 0, nx + 1 do
				heights[i] = {}
				washes[i] = {}
				pads[i] = {}
				for k = 0, nz + 1 do
					local localX = (chunkX + i - 1) * VOXEL + VOXEL / 2 - half
					local localZ = (chunkZ + k - 1) * VOXEL + VOXEL / 2 - half
					local h, wash, pad = sample(localX, localZ)
					heights[i][k] = h
					washes[i][k] = wash
					pads[i][k] = pad
					if i >= 1 and i <= nx and k >= 1 and k <= nz then
						minH = math.min(minH, h)
						maxH = math.max(maxH, h)
					end
				end
			end

			local y0 = math.floor((minH - 12) / VOXEL) * VOXEL
			local ny = math.ceil((maxH + VOXEL - y0) / VOXEL)

			local materials = table.create(nx)
			local occupancies = table.create(nx)
			for i = 1, nx do
				local materialPlane = table.create(ny)
				local occupancyPlane = table.create(ny)
				for j = 1, ny do
					materialPlane[j] = table.create(nz, Enum.Material.Air)
					occupancyPlane[j] = table.create(nz, 0)
				end
				materials[i] = materialPlane
				occupancies[i] = occupancyPlane

				for k = 1, nz do
					local h = heights[i][k]
					local dx = (heights[i + 1][k] - heights[i - 1][k]) / (2 * VOXEL)
					local dz = (heights[i][k + 1] - heights[i][k - 1]) / (2 * VOXEL)
					local slope = math.deg(math.atan(math.sqrt(dx * dx + dz * dz)))
					local localX = (chunkX + i - 1) * VOXEL + VOXEL / 2 - half
					local localZ = (chunkZ + k - 1) * VOXEL + VOXEL / 2 - half
					local surface = surfaceMaterial(
						layout,
						localX,
						localZ,
						slope,
						washes[i][k],
						pads[i][k],
						h - layout.center.Y
					)
					local deep = if slope > 30 then Enum.Material.Rock else Enum.Material.Sandstone

					for j = 1, ny do
						local cellBottom = y0 + (j - 1) * VOXEL
						local occupancy = math.clamp((h - cellBottom) / VOXEL, 0, 1)
						if occupancy > 0 then
							materialPlane[j][k] = if h - cellBottom <= 8 then surface else deep
							occupancyPlane[j][k] = occupancy
						end
					end
				end
			end

			local regionMin = Vector3.new(originX + chunkX * VOXEL, y0, originZ + chunkZ * VOXEL)
			local regionMax = regionMin + Vector3.new(nx * VOXEL, ny * VOXEL, nz * VOXEL)
			terrain:WriteVoxels(Region3.new(regionMin, regionMax), VOXEL, materials, occupancies)
			task.wait()
		end
	end
end

return TerrainGen
