--[[
	MapShading

	Renders the minimap's base picture of the terrain into an RGBA byte buffer,
	a little at a time (a "job" you step with a time budget), so joining a match
	never hitches. Pure: no Roblox instances, so the Lune tests can run it.

	Pixel (row, col): row 0 is the NORTH edge (+Z), col 0 the west edge. Colours:
	height ramp from low (60, 78, 64) to high (196, 204, 188), water (52, 84, 92),
	roads dark 2 px, the rail line dashed, location pads a little lighter, and
	simple hill shading with the light from the north-west.

	Spec: docs/specs/map/p0d-minimap.md section 2.
]]

local MapHeight = require(script.Parent.MapHeight)
local MapLayout = require(script.Parent.MapLayout)

local MapShading = {}

MapShading.LowColor = { 60, 78, 64 }
MapShading.HighColor = { 196, 204, 188 }
MapShading.WaterColor = { 52, 84, 92 }
MapShading.RoadColor = { 40, 42, 46 }
MapShading.RailColor = { 120, 110, 96 }
MapShading.LowHeight = -10
MapShading.HighHeight = 140

export type Job = {
	size: number,
	cell: number,
	pixels: buffer, -- size * size * 4 bytes, RGBA
	done: boolean,
	step: (self: Job, budgetSeconds: number) -> boolean,
	phase: string,
	row: number,
	heights: buffer,
	water: buffer,
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function setPixel(
	pixels: buffer,
	size: number,
	row: number,
	col: number,
	r: number,
	g: number,
	b: number
)
	if row < 0 or col < 0 or row >= size or col >= size then
		return
	end
	local offset = (row * size + col) * 4
	buffer.writeu8(pixels, offset, math.clamp(math.floor(r + 0.5), 0, 255))
	buffer.writeu8(pixels, offset + 1, math.clamp(math.floor(g + 0.5), 0, 255))
	buffer.writeu8(pixels, offset + 2, math.clamp(math.floor(b + 0.5), 0, 255))
	buffer.writeu8(pixels, offset + 3, 255)
end

-- Local studs to pixel (row, col) in an image of `size` pixels across the whole square.
function MapShading.toPixel(size: number, x: number, z: number): (number, number)
	local half = MapLayout.Half
	local cell = half * 2 / size
	return math.floor((half - z) / cell), math.floor((x + half) / cell)
end

-- Base colour of a terrain column: water, or the height ramp.
function MapShading.baseColor(height: number, isWater: boolean): (number, number, number)
	if isWater then
		local w = MapShading.WaterColor
		return w[1], w[2], w[3]
	end
	local t =
		math.clamp((height - MapShading.LowHeight) / (MapShading.HighHeight - MapShading.LowHeight), 0, 1)
	local lo, hi = MapShading.LowColor, MapShading.HighColor
	return lerp(lo[1], hi[1], t), lerp(lo[2], hi[2], t), lerp(lo[3], hi[3], t)
end

-- Hill shade factor (about 0.55 .. 1.35) from the four neighbouring heights; light from the north-west.
function MapShading.shade(west: number, east: number, north: number, south: number, cell: number): number
	local gx = (east - west) / (2 * cell)
	local gz = (north - south) / (2 * cell)
	-- Surface normal (x east, y up, z north) is (-gx, 1, -gz).
	local nx, ny, nz = -gx, 1, -gz
	local length = math.sqrt(nx * nx + ny * ny + nz * nz)
	local lx, ly, lz = -0.5, 0.7, 0.5
	local lightLength = math.sqrt(lx * lx + ly * ly + lz * lz)
	local dot = (nx * lx + ny * ly + nz * lz) / (length * lightLength)
	-- A flat surface has dot = ly / lightLength; shade 1 there.
	local flat = ly / lightLength
	return math.clamp(1 + (dot - flat) * 1.6, 0.55, 1.35)
end

local function drawPolyline(
	job: Job,
	points: { MapLayout.Point },
	width: number,
	color: { number },
	dashed: boolean
)
	local cell = job.cell
	local travelled = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local length = math.sqrt(dx * dx + dz * dz)
		local steps = math.max(1, math.ceil(length / (cell * 0.5)))
		for s = 0, steps do
			local d = length * s / steps
			local on = true
			if dashed then
				on = ((travelled + d) // (cell * 3)) % 2 == 0
			end
			if on then
				local row, col = MapShading.toPixel(job.size, a.x + dx * s / steps, a.z + dz * s / steps)
				for r = 0, width - 1 do
					for c = 0, width - 1 do
						setPixel(job.pixels, job.size, row + r, col + c, color[1], color[2], color[3])
					end
				end
			end
		end
		travelled += length
	end
end

local function lighten(job: Job, x: number, z: number, radius: number)
	local row0, col0 = MapShading.toPixel(job.size, x - radius, z + radius)
	local row1, col1 = MapShading.toPixel(job.size, x + radius, z - radius)
	local pixels = job.pixels
	for row = math.max(row0, 0), math.min(row1, job.size - 1) do
		for col = math.max(col0, 0), math.min(col1, job.size - 1) do
			local px = -MapLayout.Half + (col + 0.5) * job.cell
			local pz = MapLayout.Half - (row + 0.5) * job.cell
			if (px - x) ^ 2 + (pz - z) ^ 2 <= radius * radius then
				local offset = (row * job.size + col) * 4
				for k = 0, 2 do
					local value = buffer.readu8(pixels, offset + k)
					buffer.writeu8(pixels, offset + k, math.min(255, math.floor(value * 1.12 + 6)))
				end
			end
		end
	end
end

-- Creates a job that renders a `size` x `size` picture. Call job:step(seconds) until it returns true.
function MapShading.newJob(size: number): Job
	local half = MapLayout.Half
	local job = {
		size = size,
		cell = half * 2 / size,
		pixels = buffer.create(size * size * 4),
		done = false,
		phase = "heights",
		row = 0,
		heights = buffer.create(size * size * 4),
		water = buffer.create(size * size),
	} :: any

	function job.step(self: Job, budgetSeconds: number): boolean
		if self.done then
			return true
		end
		local started = os.clock()
		local n = self.size
		while os.clock() - started < budgetSeconds do
			if self.phase == "heights" then
				local row = self.row
				local z = half - (row + 0.5) * self.cell
				for col = 0, n - 1 do
					local x = -half + (col + 0.5) * self.cell
					local h, _, water = MapHeight.sample(x, z)
					buffer.writef32(self.heights, (row * n + col) * 4, h)
					buffer.writeu8(self.water, row * n + col, if water then 1 else 0)
				end
				self.row += 1
				if self.row >= n then
					self.phase, self.row = "colour", 0
				end
			elseif self.phase == "colour" then
				local row = self.row
				for col = 0, n - 1 do
					local function height(r: number, c: number): number
						r, c = math.clamp(r, 0, n - 1), math.clamp(c, 0, n - 1)
						return buffer.readf32(self.heights, (r * n + c) * 4)
					end
					local h = height(row, col)
					local wet = buffer.readu8(self.water, row * n + col) == 1
					local r, g, b = MapShading.baseColor(h, wet)
					if not wet then
						local factor = MapShading.shade(
							height(row, col - 1),
							height(row, col + 1),
							height(row - 1, col),
							height(row + 1, col),
							self.cell
						)
						r, g, b = r * factor, g * factor, b * factor
					end
					setPixel(self.pixels, n, row, col, r, g, b)
				end
				self.row += 1
				if self.row >= n then
					self.phase, self.row = "overlay", 0
				end
			else
				-- Pads, camps, roads and rail go on top, all in one go (a few thousand pixels).
				for _, location in MapLayout.Locations do
					lighten(self, location.x, location.z, location.radius * 0.8)
				end
				for _, road in MapLayout.Roads do
					drawPolyline(self, road.points, 2, MapShading.RoadColor, false)
				end
				drawPolyline(self, MapLayout.Rail.points, 2, MapShading.RailColor, true)
				self.done = true
				return true
			end
		end
		return false
	end
	return job :: Job
end

return MapShading
