--[[
	MapTerrain

	Writes the smooth Terrain of the whole battle royale map from the shared
	height function (MapHeight). Chunk by chunk (64 x 64 columns of 4 studs),
	yielding between chunks so the server stays responsive. It paints the
	surface material, deep rock and shallow river / canal / inlet water.

	Region: the playable square plus a skirt of MapConfig.SkirtStuds on every
	side, so the boundary ridges keep rising past the edge.

	Never calls Terrain:Clear(): the map slice and other test areas have terrain
	of their own. Spec: docs/specs/map/p0a-foundation.md section 6.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapConfig = require(ReplicatedStorage.Shared.Map.MapConfig)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)

local MapTerrain = {}

local VOXEL = MapConfig.Voxel

-- Material names used by MapHeight, turned into engine enums once.
local MATERIALS: { [string]: Enum.Material } = {
	Grass = Enum.Material.Grass,
	LeafyGrass = Enum.Material.LeafyGrass,
	Ground = Enum.Material.Ground,
	Sand = Enum.Material.Sand,
	Rock = Enum.Material.Rock,
	Slate = Enum.Material.Slate,
	Basalt = Enum.Material.Basalt,
	Mud = Enum.Material.Mud,
	Asphalt = Enum.Material.Asphalt,
	Concrete = Enum.Material.Concrete,
	Pavement = Enum.Material.Pavement,
	Cobblestone = Enum.Material.Cobblestone,
}

local function materialOf(name: string): Enum.Material
	return MATERIALS[name] or Enum.Material.Ground
end

-- Colours and water look, set once on Workspace.Terrain. Material colours are left to the graphics thread.
function MapTerrain.applyWater()
	local terrain = Workspace.Terrain
	local look = MapConfig.WaterAppearance
	terrain.WaterColor = look.Color
	terrain.WaterTransparency = look.Transparency
	terrain.WaterReflectance = look.Reflectance
	terrain.WaterWaveSize = look.WaveSize
	terrain.WaterWaveSpeed = look.WaveSpeed
end

export type Stats = { chunks: number, voxels: number, seconds: number }

--[[
	Builds the terrain. `centre` is the world position of the arena centre.
	Yields (task.wait) between chunks. Returns simple statistics.
]]
function MapTerrain.build(centre: Vector3): Stats
	local started = os.clock()
	local terrain = Workspace.Terrain
	local reach = MapLayout.Half + MapConfig.SkirtStuds
	local minLocal = -math.ceil(reach / VOXEL) * VOXEL
	local columns = math.ceil(reach * 2 / VOXEL)
	local chunkColumns = MapConfig.ChunkColumns
	local sample = MapHeight.sample
	local surfaceMaterial = MapHeight.surfaceMaterial
	local deepFill = MapConfig.DeepFill
	local surfaceDepth = MapConfig.SurfaceDepth
	local chunks, voxels = 0, 0

	for chunkX = 0, columns - 1, chunkColumns do
		for chunkZ = 0, columns - 1, chunkColumns do
			local nx = math.min(chunkColumns, columns - chunkX)
			local nz = math.min(chunkColumns, columns - chunkZ)

			-- Height, material and water per column, with a one-column border for slopes.
			local heights, names, fixedFlags, waters = {}, {}, {}, {}
			local minH, maxH = math.huge, -math.huge
			for i = 0, nx + 1 do
				local hRow, nameRow, fixedRow, waterRow = {}, {}, {}, {}
				local localX = minLocal + (chunkX + i - 1) * VOXEL + VOXEL / 2
				for k = 0, nz + 1 do
					local localZ = minLocal + (chunkZ + k - 1) * VOXEL + VOXEL / 2
					local h, name, water, fixed = sample(localX, localZ)
					hRow[k], nameRow[k], fixedRow[k], waterRow[k] = h, name, fixed, water or false
					if i >= 1 and i <= nx and k >= 1 and k <= nz then
						minH = math.min(minH, h)
						maxH = math.max(maxH, water or h, h)
					end
				end
				heights[i], names[i], fixedFlags[i], waters[i] = hRow, nameRow, fixedRow, waterRow
			end

			local y0 = math.floor((minH - deepFill) / VOXEL) * VOXEL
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
					local surface = materialOf(surfaceMaterial(names[i][k], fixedFlags[i][k], slope))
					local deep = if slope > 30 then Enum.Material.Rock else Enum.Material.Ground
					local water = waters[i][k]

					for j = 1, ny do
						local bottom = y0 + (j - 1) * VOXEL
						local solid = (h - bottom) / VOXEL
						if solid > 0 then
							materialPlane[j][k] = if h - bottom <= surfaceDepth then surface else deep
							-- Under water the surface cell is full so no gap shows between ground and water.
							occupancyPlane[j][k] = if water and solid < 1 then 1 else math.min(solid, 1)
							voxels += 1
						elseif water then
							local wet = (water - bottom) / VOXEL
							if wet > 0 then
								materialPlane[j][k] = Enum.Material.Water
								occupancyPlane[j][k] = math.min(wet, 1)
								voxels += 1
							end
						end
					end
				end
			end

			local regionMin = Vector3.new(
				centre.X + minLocal + chunkX * VOXEL,
				centre.Y + y0,
				centre.Z + minLocal + chunkZ * VOXEL
			)
			local regionMax = regionMin + Vector3.new(nx * VOXEL, ny * VOXEL, nz * VOXEL)
			terrain:WriteVoxels(Region3.new(regionMin, regionMax), VOXEL, materials, occupancies)
			chunks += 1
			task.wait()
		end
	end

	-- Tunnels, the Low Line hall and dug-in bunkers: boxes cut out of the finished terrain.
	for _, void in MapLayout.TerrainVoids do
		local cframe = CFrame.new(centre + Vector3.new(void.cx, void.cy, void.cz))
			* CFrame.Angles(0, void.yaw, 0)
		terrain:FillBlock(cframe, Vector3.new(void.sx, void.sy, void.sz), Enum.Material.Air)
	end

	MapTerrain.applyWater()
	local seconds = os.clock() - started
	print(string.format("[Map] terrain: %d chunks, %d voxels, %.1f s", chunks, voxels, seconds))
	if seconds > MapConfig.TerrainBudgetSeconds then
		warn(
			string.format(
				"[Map] terrain took %.1f s (budget %d s). If it stays above %d s, use the baked fallback in docs/MAP.md.",
				seconds,
				MapConfig.TerrainBudgetSeconds,
				MapConfig.BakeThresholdSeconds
			)
		)
	end
	return { chunks = chunks, voxels = voxels, seconds = seconds }
end

return MapTerrain
