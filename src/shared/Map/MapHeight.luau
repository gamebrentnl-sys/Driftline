--[[
	MapHeight

	The one terrain function for the whole battle royale map. Give it a local
	position (studs from the arena centre, +Z = north) and it returns how high
	the ground is, what it is made of and whether there is water on top.
	Pure and deterministic: the same input always gives the same answer on the
	server, the client and in the Lune tests. No Roblox objects are used.

	It is built from readable features (see MapLayout.Landforms), in this order:

	  1. base rolling ground (two noise octaves)
	  2. landforms: boundary ridges, the Shelf, hills, terraces, Basalt Cut pit,
	     the east beach, the X1 road cut
	  3. rock outcrops: free cover on open ground, from a jittered grid
	  4. flat pads under locations and camps
	  5. water: river, flood canal, tidal inlet, harbour basin
	  6. roads, smoothed so they never get steeper than MapConfig.Road.MaxGradeDegrees

	Spec: docs/specs/map/p0a-foundation.md section 5.
]]

local MapConfig = require(script.Parent.MapConfig)
local MapLayout = require(script.Parent.MapLayout)

local MapHeight = {}

local OFFSET = MapConfig.SeedOffset
local NEG_INF = -math.huge
local TAN35 = math.tan(math.rad(MapConfig.River.BankAngle))
local TAN30 = math.tan(math.rad(MapConfig.Canal.RampAngle))

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Noise with the fixed seed offset (roughly -0.7..0.7).
local function noise(x: number, z: number): number
	return math.noise(x + OFFSET, z + OFFSET)
end

-- ─── Polyline index (fast nearest-segment lookups) ──────────────────────────

type Segment = {
	ax: number,
	az: number,
	dx: number,
	dz: number,
	length: number,
	arc: number, -- distance along its polyline where this segment starts
	poly: number, -- which polyline it belongs to
}

type Index = { cell: number, grid: { [number]: { Segment } }, reach: number, polys: { { Segment } } }

local CELL = 128

local function cellKey(ix: number, iz: number): number
	return (ix + 1000) * 4096 + (iz + 1000)
end

-- Builds an index of the polylines. `reach` is how far from a segment queries care about.
local function buildIndex(polylines: { { MapLayout.Point } }, reach: number): Index
	local index: Index = { cell = CELL, grid = {}, reach = reach, polys = {} }
	for polyIndex, points in polylines do
		local list = {}
		local arc = 0
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local dx, dz = b.x - a.x, b.z - a.z
			local length = math.sqrt(dx * dx + dz * dz)
			local segment: Segment =
				{ ax = a.x, az = a.z, dx = dx, dz = dz, length = length, arc = arc, poly = polyIndex }
			table.insert(list, segment)
			arc += length
			local minX, maxX = math.min(a.x, b.x) - reach, math.max(a.x, b.x) + reach
			local minZ, maxZ = math.min(a.z, b.z) - reach, math.max(a.z, b.z) + reach
			for ix = math.floor(minX / CELL), math.floor(maxX / CELL) do
				for iz = math.floor(minZ / CELL), math.floor(maxZ / CELL) do
					local key = cellKey(ix, iz)
					local bucket = index.grid[key]
					if not bucket then
						bucket = {}
						index.grid[key] = bucket
					end
					table.insert(bucket, segment)
				end
			end
		end
		index.polys[polyIndex] = list
	end
	return index
end

-- Nearest point on any indexed polyline: distance, segment, position along it (0..1),
-- which side (+1 left of travel, -1 right) and distance travelled along the polyline.
local function nearest(index: Index, x: number, z: number): (number, Segment?, number, number, number)
	local bucket = index.grid[cellKey(math.floor(x / CELL), math.floor(z / CELL))]
	if not bucket then
		return math.huge, nil, 0, 0, 0
	end
	local bestD2, best, bestT = math.huge, nil, 0
	for _, s in bucket do
		local px, pz = x - s.ax, z - s.az
		local len2 = s.length * s.length
		local t = if len2 > 0 then math.clamp((px * s.dx + pz * s.dz) / len2, 0, 1) else 0
		local qx, qz = px - s.dx * t, pz - s.dz * t
		local d2 = qx * qx + qz * qz
		if d2 < bestD2 then
			bestD2, best, bestT = d2, s, t
		end
	end
	if not best then
		return math.huge, nil, 0, 0, 0
	end
	local side = if (best.dx * (z - best.az) - best.dz * (x - best.ax)) >= 0 then 1 else -1
	return math.sqrt(bestD2), best, bestT, side, best.arc + bestT * best.length
end

-- ─── Features from the layout ───────────────────────────────────────────────

local function pointsOf(polyline: MapLayout.Polyline): { MapLayout.Point }
	return polyline.points
end

-- The river is extended past the north edge so it also runs through the terrain skirt.
local riverPoints: { MapLayout.Point } = {}
do
	local source = pointsOf(MapLayout.River)
	local a, b = source[1], source[2]
	local dx, dz = a.x - b.x, a.z - b.z
	local length = math.sqrt(dx * dx + dz * dz)
	local extend = 400
	table.insert(riverPoints, { x = a.x + dx / length * extend, z = a.z + dz / length * extend })
	for _, point in source do
		table.insert(riverPoints, point)
	end
end
local riverSlopeX = (riverPoints[1].x - riverPoints[2].x) / (riverPoints[1].z - riverPoints[2].z)

local BANK_REACH = 100
local riverIndex = buildIndex({ riverPoints }, BANK_REACH)
local canalIndex = buildIndex({ pointsOf(MapLayout.Canal) }, 80)

local roadLines = {}
for _, road in MapLayout.Roads do
	table.insert(roadLines, pointsOf(road))
end
local ROAD_REACH = 40
local roadIndex = buildIndex(roadLines, ROAD_REACH)

local function riverWidthAt(z: number): number
	local table_ = MapLayout.RiverWidth
	if z >= table_[1].z then
		return table_[1].width
	end
	for i = 2, #table_ do
		if z >= table_[i].z then
			local a, b = table_[i - 1], table_[i]
			return lerp(b.width, a.width, (z - b.z) / (a.z - b.z))
		end
	end
	return table_[#table_].width
end

-- X of the river centre line north of the map (for the gorge notch).
local function gorgeCentreX(z: number): number
	local top = riverPoints[2]
	return top.x + (z - top.z) * riverSlopeX
end

-- Pads: locations and camps, flattened to a fixed height.
type Pad = {
	x: number,
	z: number,
	y: number,
	radius: number,
	flat: boolean,
	material: string,
	noWater: boolean,
}
local pads: { Pad } = {}
for _, location in MapLayout.Locations do
	table.insert(pads, {
		x = location.x,
		z = location.z,
		y = location.groundY,
		radius = location.radius,
		flat = location.pad == "Flat",
		material = location.padMaterial,
		noWater = location.built and not location.terrainWater,
	})
end
for _, camp in MapLayout.Camps do
	table.insert(pads, {
		x = camp.x,
		z = camp.z,
		y = camp.groundY,
		radius = camp.radius,
		flat = true,
		material = "Ground",
		noWater = false,
	})
end

local noWaterPads = {}
for _, pad in pads do
	if pad.noWater then
		table.insert(noWaterPads, { x = pad.x, z = pad.z, core2 = (pad.radius * MapConfig.PadFlatShare) ^ 2 })
	end
end

-- ─── Landforms ──────────────────────────────────────────────────────────────

local L = MapLayout.Landforms
local TAN_FOOT = math.tan(math.rad(MapConfig.BoundaryFootAngle))
local TAN_CLIFF = math.tan(math.rad(MapConfig.BoundaryCliffAngle))
local FOOT_RUN = MapConfig.BoundaryFootHeight / TAN_FOOT

-- Height of a boundary ridge `depth` studs past its start: 35 degrees up to 120, then 52 degrees.
local function ridgeProfile(depth: number): number
	if depth <= 0 then
		return 0
	end
	if depth <= FOOT_RUN then
		return depth * TAN_FOOT
	end
	return math.min(MapConfig.BoundaryFootHeight + (depth - FOOT_RUN) * TAN_CLIFF, MapConfig.BoundaryCap)
end

local TAN40 = math.tan(math.rad(40))
local function northRidge(x: number, z: number): number
	local depth = z - L.NorthRidge.start
	if depth <= 0 then
		return 0
	end
	local profile = ridgeProfile(depth)
	-- The river gorge: a notch with a flat floor and 40 degree walls.
	local dx = math.abs(x - gorgeCentreX(z))
	local gapHalf = (L.NorthRidge.gapMaxX - L.NorthRidge.gapMinX) / 2
	local wall = L.NorthRidge.gorgeFloor + math.max(0, dx - L.NorthRidge.gorgeFloorHalf) * TAN40
	local notched = math.min(profile, wall)
	return lerp(notched, profile, smoothstep(gapHalf, gapHalf + 60, dx))
end

local TAN28 = math.tan(math.rad(28))
local function southHills(x: number, z: number): number
	local depth = L.SouthHills.start - z
	if depth <= 0 then
		return 0
	end
	local h = math.min(depth * TAN28, L.SouthHills.topY)
	local top = math.clamp((h - 60) / 60, 0, 1)
	return h + top * L.SouthHills.topNoise * noise(x / 90 + 11, z / 90 + 11) * 2
end

local function beachHeight(x: number, z: number): number
	local b = L.EastBeach
	local t = math.clamp((x - b.start) / (b.edgeX - b.start), 0, 1)
	local h = lerp(b.startY, b.edgeY, t)
	local dunes = smoothstep(b.start - 20, b.start + 20, x) * (1 - smoothstep(b.duneEnd - 60, b.duneEnd, x))
	return h + b.duneAmp * math.max(0, noise(x / 60, z / 90)) * dunes
end

-- Distance of a point from segment A-B, plus how far it is along the axis (0..length).
local function shelfFrame(x: number, z: number): (number, number, number)
	local s = L.Shelf
	local dx, dz = s.bx - s.ax, s.bz - s.az
	local length = math.sqrt(dx * dx + dz * dz)
	local ux, uz = dx / length, dz / length
	local px, pz = x - s.ax, z - s.az
	local along = px * ux + pz * uz
	local across = math.abs(px * uz - pz * ux)
	return across, along, length
end

local function shelf(x: number, z: number): number
	local s = L.Shelf
	local across, along, length = shelfFrame(x, z)
	if across > s.halfWidth + 200 then
		return NEG_INF
	end
	local endDistance = math.min(along, length - along)
	local taper = smoothstep(0, s.taper, endDistance)
	if taper <= 0 then
		return NEG_INF
	end
	-- The crest dips to a saddle near Low Line Station.
	local sx, sz = x - s.saddleX, z - s.saddleZ
	local saddle = smoothstep(0, s.saddleRadius, math.sqrt(sx * sx + sz * sz))
	local crest = lerp(s.saddleCrest, s.crest, saddle) * taper
	local h = crest - math.max(0, across - s.halfWidth) * math.tan(math.rad(s.flank))
	return h
end

-- A hill piece by piece: list of { height, angle } steps from the top outward.
local TAN50 = math.tan(math.rad(50))
local relaySteps = {
	{ to = 85, tan = TAN30 },
	{ to = 75, tan = TAN50 },
	{ to = 50, tan = TAN30 },
	{ to = 40, tan = TAN50 },
	{ to = -20, tan = TAN30 },
}
local function relayHill(x: number, z: number): number
	local r = L.RelayHill
	local d = math.sqrt((x - r.x) ^ 2 + (z - r.z) ^ 2)
	if d > 400 then
		return NEG_INF
	end
	if d <= r.plateauR then
		return r.plateauY
	end
	local run = d - r.plateauR
	local y = r.plateauY
	for _, step in relaySteps do
		local drop = y - step.to
		local stepRun = drop / step.tan
		if run <= stepRun then
			return y - run * step.tan
		end
		run -= stepRun
		y = step.to
	end
	return y
end

local function terraces(x: number, z: number): number
	local t = L.Terraces
	local dz = math.abs(z - t.z)
	local dx = x - t.x
	local steps = #t.levels
	local total = steps * t.depth
	local fromEast = total / 2 - dx -- 0 at the east edge, growing westward
	if dz > t.length / 2 + 120 or fromEast < -120 then
		return NEG_INF
	end
	local run = t.face / math.tan(math.rad(52))
	local h
	if fromEast <= 0 then
		h = t.levels[1]
	else
		local index = math.min(steps, math.floor(fromEast / t.depth) + 1)
		h = t.levels[index]
		if index < steps then
			-- Rise to the next terrace over the last `run` studs of this one.
			local into = fromEast - (index - 1) * t.depth
			-- Linear, so Highstep's retaining walls lie flat on the face.
			local rise = math.clamp((into - (t.depth - run)) / run, 0, 1)
			h = lerp(h, t.levels[index + 1], rise)
		end
	end
	local fall = math.max(0, dz - t.length / 2) * TAN30 + math.max(0, -fromEast) * TAN30
	return h - fall
end

local function gale(x: number, z: number): number
	local g = L.GalePlateau
	local d = math.sqrt((x - g.x) ^ 2 + (z - g.z) ^ 2)
	if d > g.topR + 200 then
		return NEG_INF
	end
	local top = lerp(g.minY, g.maxY, noise(x / 140 + 5, z / 140 + 5) + 0.5)
	return top - math.max(0, d - g.topR) * math.tan(math.rad(g.slope))
end

local function gannet(x: number, z: number): number
	local g = L.GannetHead
	local d = math.sqrt((x - g.x) ^ 2 + (z - g.z) ^ 2)
	if d > g.plateauR + 120 then
		return NEG_INF
	end
	-- Gentle landward, steep on the sea side.
	local angle = lerp(30, g.cliff, smoothstep(g.seaX - 150, g.seaX + 50, x))
	return g.plateauY - math.max(0, d - g.plateauR) * math.tan(math.rad(angle))
end

local function cinderBench(x: number, z: number): number
	local c = L.CinderBench
	local d = math.sqrt((x - c.x) ^ 2 + (z - c.z) ^ 2)
	if d > c.r + 150 then
		return NEG_INF
	end
	return c.y - math.max(0, d - c.r * 0.75) * 0.14
end

-- Low Line Station mound: exactly flat inside its rectangle (the hall is dug under it), blended into
-- the old ground over `blend` studs, with `skirt` degree slopes where the old ground is lower.
local function stationMound(x: number, z: number, h: number): number
	local m = L.StationMound
	local dx = math.max(m.x0 - x, 0, x - m.x1)
	local dz = math.max(m.z0 - z, 0, z - m.z1)
	local d = math.sqrt(dx * dx + dz * dz)
	if d > 140 then
		return h
	end
	if d <= 0 then
		return m.y
	end
	local outer = math.max(h, m.y - d * math.tan(math.rad(m.skirt)))
	return lerp(m.y, outer, smoothstep(0, m.blend, d))
end

-- Basalt Cut pit: replaces the ground inside its rim. Benches of 15 studs, 25 wide.
local PIT_WALL_RUN = 15 / math.tan(math.rad(52))
local PIT_STRIDE = PIT_WALL_RUN + 25
local PIT_BENCHES = math.floor((L.BasaltPit.rimY - L.BasaltPit.floorY) / L.BasaltPit.benchHeight)
local PIT_TOP = L.BasaltPit.floorR + PIT_BENCHES * PIT_STRIDE -- distance where the rim bench ends

-- Haul road spiral: centre point (x, z, y) at parameter t in 0..1 (0 = rim, 1 = pit floor).
local function pitRoadPoint(t: number): (number, number, number)
	local p, r = L.BasaltPit, L.BasaltPit.road
	local angle = r.startAngle - r.span * t
	local radius = lerp(r.startR, r.endR, t)
	return p.x + radius * math.cos(angle), p.z + radius * math.sin(angle), lerp(p.rimY, p.floorY, t)
end

-- Returns the pit height at a point and whether the point is inside the pit.
local function basaltPitRaw(x: number, z: number): (number, boolean)
	local p = L.BasaltPit
	local d = math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2)
	if d <= p.floorR then
		return p.floorY, true
	end
	if d >= PIT_TOP then
		-- Outside the rim the ground falls away at 30 degrees from the rim height.
		return p.rimY - (d - PIT_TOP) * TAN30, false
	end
	local into = d - p.floorR
	local level = math.floor(into / PIT_STRIDE)
	local t = into - level * PIT_STRIDE
	local y = p.floorY + level * p.benchHeight
	if t < PIT_WALL_RUN then
		return y + p.benchHeight * (t / PIT_WALL_RUN), true
	end
	return y + p.benchHeight, true
end

local function basaltPit(x: number, z: number): (number, boolean)
	local h, inside = basaltPitRaw(x, z)
	if not inside then
		return h, inside
	end
	local p, r = L.BasaltPit, L.BasaltPit.road
	local d = math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2)
	local angle = math.atan2(z - p.z, x - p.x)
	local t = ((r.startAngle - angle) % (2 * math.pi)) / r.span
	if t <= 1 then
		local off = math.abs(d - lerp(r.startR, r.endR, t))
		if off < r.width / 2 + 7 then
			local weight = 1 - smoothstep(r.width / 2, r.width / 2 + 7, off)
			h = lerp(h, lerp(p.rimY, p.floorY, t), weight)
		end
	end
	return h, inside
end

-- X1: a road cut through the south end of the Shelf (24 wide, high walls on both sides).
local CUT = MapLayout.crossing("X1") :: MapLayout.Crossing
local CUT_FLOOR = 6
local function roadCut(h: number, x: number, z: number): number
	local s = L.Shelf
	local dx, dz = s.bx - s.ax, s.bz - s.az
	local length = math.sqrt(dx * dx + dz * dz)
	-- The cut runs across the ridge, so its long axis is perpendicular to the ridge axis.
	local ax, az = -dz / length, dx / length
	local px, pz = x - CUT.x, z - CUT.z
	local along = px * ax + pz * az -- distance along the cut
	local across = math.abs(px * (dx / length) + pz * (dz / length)) -- distance from its centre line
	if math.abs(along) > 200 then
		return h
	end
	local wall = CUT_FLOOR + math.max(0, across - CUT.width / 2) * math.tan(math.rad(62))
	return math.min(h, wall)
end

local function baseRoll(x: number, z: number): number
	local r = MapConfig.BaseRoll
	return r.LargeAmp * noise(x / r.LargeScale, z / r.LargeScale)
		+ r.SmallAmp * noise(x / r.SmallScale + 50, z / r.SmallScale + 50)
end

-- Ground shape from steps 1 and 2 (no outcrops, pads, water or roads).
local function shape(x: number, z: number): number
	local h = baseRoll(x, z)
	if x > L.EastBeach.start - 100 then
		h = lerp(h, beachHeight(x, z), smoothstep(L.EastBeach.start - 100, L.EastBeach.start, x))
	end
	if x < L.WestUplands.start then
		h = math.max(h, ridgeProfile(L.WestUplands.start - x))
	end
	if z > L.NorthRidge.start then
		h = math.max(h, northRidge(x, z))
	end
	if z < L.SouthHills.start then
		h = math.max(h, southHills(x, z))
	end
	h = math.max(h, shelf(x, z), relayHill(x, z), terraces(x, z), gale(x, z), gannet(x, z), cinderBench(x, z))
	h = stationMound(x, z, h)
	local pit = L.BasaltPit
	if math.abs(x - pit.x) < pit.rimR + 100 and math.abs(z - pit.z) < pit.rimR + 100 then
		local pitHeight, inside = basaltPit(x, z)
		h = if inside then pitHeight else math.max(h, pitHeight)
	end
	return roadCut(h, x, z)
end

-- ─── Water ──────────────────────────────────────────────────────────────────

local WATER = MapConfig.WaterLevel
local BED = MapConfig.BedLevel

type WaterResult = { h: number, water: number?, bed: boolean, edge: number }

-- Soft-edged box: 1 inside, falling to 0 over `soft` studs outside.
local function boxWeight(box: MapLayout.Box, x: number, z: number, soft: number): (number, number)
	local dx = math.max(box.minX - x, 0, x - box.maxX)
	local dz = math.max(box.minZ - z, 0, z - box.maxZ)
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= 0 then
		return 1, 0
	end
	return 1 - smoothstep(0, soft, dist), dist
end

-- The canal ramps, as precomputed anchors on the centre line.
type Ramp = { x: number, z: number, side: number, tx: number, tz: number }
local ramps: { Ramp } = {}
do
	local canalPoints = pointsOf(MapLayout.Canal)
	for _, ramp in MapLayout.CanalRamps do
		local bestD, bestIndex = math.huge, 1
		for i = 1, #canalPoints - 1 do
			local a, b = canalPoints[i], canalPoints[i + 1]
			local dx, dz = b.x - a.x, b.z - a.z
			local len2 = dx * dx + dz * dz
			local t = math.clamp(((ramp.x - a.x) * dx + (ramp.z - a.z) * dz) / len2, 0, 1)
			local d = math.sqrt((ramp.x - (a.x + dx * t)) ^ 2 + (ramp.z - (a.z + dz * t)) ^ 2)
			if d < bestD then
				bestD, bestIndex = d, i
			end
		end
		local a, b = canalPoints[bestIndex], canalPoints[bestIndex + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local length = math.sqrt(dx * dx + dz * dz)
		table.insert(ramps, { x = ramp.x, z = ramp.z, side = ramp.side, tx = dx / length, tz = dz / length })
	end
end
MapHeight.CanalRampFrames = ramps

local function waterStep(x: number, z: number, h: number): (number, number?, boolean, number)
	local water: number? = nil
	local bedMud = false
	local edge = math.huge -- distance to the nearest water edge, for road clearance

	-- Skip terrain water inside the clear core of the three built locations (they bring their own).
	for _, pad in noWaterPads do
		local dx, dz = x - pad.x, z - pad.z
		if dx * dx + dz * dz < pad.core2 then
			return h, nil, false, math.huge
		end
	end

	-- River
	local d, seg, t = nearest(riverIndex, x, z)
	if seg and d < BANK_REACH then
		local centreZ = seg.az + seg.dz * t
		local width = riverWidthAt(centreZ)
		local half = width / 2
		local carve = BED.River + math.max(0, d - half) * TAN35
		if carve < h then
			-- Fade the bank out near the reach so it never leaves a step in the ground.
			local fade = 1 - smoothstep(BANK_REACH * 0.6, BANK_REACH, d)
			h = math.max(lerp(h, carve, fade), BED.River)
		end
		local shore = half + (WATER.River - BED.River) / TAN35
		edge = math.min(edge, d - shore)
		if h < WATER.River and d < shore + 2 then
			water = WATER.River
		end
		if d < half then
			bedMud = true
		end
	end

	-- Flood canal: vertical sides, flat bed, ramps down at two places.
	local cd, cseg = nearest(canalIndex, x, z)
	if cseg and cd < 60 then
		local half = MapConfig.Canal.Width / 2
		if cd <= half then
			h = math.min(h, BED.Canal)
			water = math.max(water or -math.huge, WATER.Canal)
			bedMud = true
		else
			-- Ground right behind the walls stays at or above 0.
			if cd <= half + 6 and not water then
				h = math.max(h, 0)
			end
			for _, ramp in ramps do
				local rx, rz = x - ramp.x, z - ramp.z
				local along = rx * ramp.tx + rz * ramp.tz
				local out = (-rx * ramp.tz + rz * ramp.tx) * ramp.side -- distance out from the centre line, on the ramp side
				if math.abs(along) <= MapConfig.Canal.RampWidth / 2 and out > 0 then
					local surface = BED.Canal + math.max(0, out - half) * TAN30
					if surface < h then
						h = surface
						bedMud = out < half + 2
					end
				end
			end
		end
		edge = math.min(edge, cd - half)
	end

	-- Tidal inlet and harbour basin: soft-edged boxes.
	local iw, idist = boxWeight(MapLayout.Inlet, x, z, MapConfig.Inlet.SoftEdge)
	if iw > 0 then
		local carve = lerp(h, BED.Inlet, iw)
		h = math.min(h, carve)
		if h < WATER.Inlet then
			water = math.max(water or -math.huge, WATER.Inlet)
		end
		bedMud = bedMud or iw > 0.95
	end
	edge = math.min(edge, idist)
	local bw, bdist = boxWeight(MapLayout.Basin, x, z, MapConfig.Inlet.SoftEdge)
	if bw > 0 then
		h = math.min(h, lerp(h, BED.Basin, bw))
		if h < WATER.Basin then
			water = math.max(water or -math.huge, WATER.Basin)
		end
		bedMud = bedMud or bw > 0.95
	end
	edge = math.min(edge, bdist)

	-- Never deeper than the limit, so Humanoids never start swimming.
	if water and h < water - MapConfig.MaxWaterDepth then
		h = water - MapConfig.MaxWaterDepth
	end
	if water and h >= water then
		water = nil
	end
	return h, water, bedMud, edge
end

-- ─── Outcrops ───────────────────────────────────────────────────────────────

local OC = MapConfig.Outcrops

-- Small deterministic hash of a cell, 0..1 (integer maths, identical everywhere).
local function hash(ix: number, iz: number, salt: number): number
	local n = (ix * 73856093 + iz * 19349663 + salt * 83492791) % 2147483647
	if n < 0 then
		n += 2147483647
	end
	n = (n * 48271) % 2147483647
	n = (n * 48271) % 2147483647
	n = (n * 48271) % 2147483647
	return n / 2147483647
end

type Outcrop = { x: number, z: number, radius: number, height: number }

local outcropCache: { [number]: Outcrop | false } = {}
local nearCache: { [number]: { Outcrop } } = {}
local outcropCount = 0

local function padDistance(x: number, z: number): number
	-- How far inside the nearest pad's influence the point is (negative = outside everything).
	local best = math.huge
	for _, pad in pads do
		local d = math.sqrt((x - pad.x) ^ 2 + (z - pad.z) ^ 2) - pad.radius * MapConfig.PadBlendShare
		best = math.min(best, d)
	end
	return best
end

local function nearWater(x: number, z: number, margin: number): boolean
	local d, seg, t = nearest(riverIndex, x, z)
	if seg then
		local width = riverWidthAt(seg.az + seg.dz * t)
		if d < width / 2 + margin + 20 then
			return true
		end
	end
	local cd, cseg = nearest(canalIndex, x, z)
	if cseg and cd < MapConfig.Canal.Width / 2 + margin + 8 then
		return true
	end
	local iw = boxWeight(MapLayout.Inlet, x, z, MapConfig.Inlet.SoftEdge + margin)
	local bw = boxWeight(MapLayout.Basin, x, z, MapConfig.Inlet.SoftEdge + margin)
	return iw > 0 or bw > 0
end

local function outcropOfCell(ix: number, iz: number): Outcrop | false
	local key = cellKey(ix, iz)
	local cached = outcropCache[key]
	if cached ~= nil then
		return cached
	end
	local result: Outcrop | false = false
	if hash(ix, iz, 1) < OC.KeepShare then
		local x = (ix + 0.5) * OC.Cell + (hash(ix, iz, 2) * 2 - 1) * OC.Jitter
		local z = (iz + 0.5) * OC.Cell + (hash(ix, iz, 3) * 2 - 1) * OC.Jitter
		local radius = lerp(OC.MinRadius, OC.MaxRadius, hash(ix, iz, 4))
		local height = lerp(OC.MinHeight, OC.MaxHeight, hash(ix, iz, 5))
		local half = MapLayout.Half
		local inside = math.abs(x) <= half and math.abs(z) <= half
		if inside and padDistance(x, z) > radius then
			local roadD = nearest(roadIndex, x, z)
			if roadD > OC.RoadClearance + radius and not nearWater(x, z, radius) then
				-- Gentle ground only: look at the slope around the dome.
				local h0 = shape(x, z)
				local steep = false
				for _, offset in { { 8, 0 }, { -8, 0 }, { 0, 8 }, { 0, -8 } } do
					local rise = math.abs(shape(x + offset[1], z + offset[2]) - h0) / 8
					if rise > math.tan(math.rad(OC.MaxSlope)) then
						steep = true
						break
					end
				end
				if not steep then
					result = { x = x, z = z, radius = radius, height = height }
					outcropCount += 1
				end
			end
		end
	end
	outcropCache[key] = result
	return result
end

-- Outcrops that can touch the 3x3 cells around a point.
local function outcropsNear(x: number, z: number): { Outcrop }
	local ix, iz = math.floor(x / OC.Cell), math.floor(z / OC.Cell)
	local key = cellKey(ix, iz)
	local list = nearCache[key]
	if list then
		return list
	end
	list = {}
	for dx = -1, 1 do
		for dz = -1, 1 do
			local o = outcropOfCell(ix + dx, iz + dz)
			if o then
				table.insert(list, o)
			end
		end
	end
	nearCache[key] = list
	return list
end

-- ─── Ground (steps 1-4) and roads ───────────────────────────────────────────

-- Ground height, material and a flag for materials slope may not change.
local function ground(x: number, z: number): (number, string, boolean)
	local h = shape(x, z)
	local material = "Grass"
	local fixed = false

	local pit = L.BasaltPit
	if (x - pit.x) ^ 2 + (z - pit.z) ^ 2 < pit.rimR * pit.rimR then
		material, fixed = "Basalt", true
	end

	local bumped = 0
	for _, o in outcropsNear(x, z) do
		local d2 = (x - o.x) ^ 2 + (z - o.z) ^ 2
		if d2 < o.radius * o.radius then
			bumped = math.max(bumped, o.height * (1 - d2 / (o.radius * o.radius)))
		end
	end
	if bumped > 0 then
		h += bumped
		if bumped > 0.6 then
			material, fixed = "Rock", true
		end
	end

	for _, pad in pads do
		local dx, dz = x - pad.x, z - pad.z
		local reach = pad.radius * MapConfig.PadBlendShare
		if dx < reach and dx > -reach and dz < reach and dz > -reach and pad.flat then
			local d = math.sqrt(dx * dx + dz * dz)
			local weight = 1 - smoothstep(pad.radius * MapConfig.PadFlatShare, reach, d)
			if weight >= 1 then
				h = pad.y
			elseif weight > 0 then
				h = lerp(h, pad.y, weight)
			end
			if d < pad.radius and weight > 0.5 then
				material, fixed = pad.material, true
			end
		end
	end
	return h, material, fixed
end

-- Beach and dune sand, grass patches.
local function plainMaterial(x: number, z: number): string
	if x > L.EastBeach.start - 20 then
		return "Sand"
	end
	local _, inletDistance = boxWeight(MapLayout.Inlet, x, z, 1)
	local _, basinDistance = boxWeight(MapLayout.Basin, x, z, 1)
	if inletDistance < 30 or basinDistance < 30 then
		return "Sand"
	end
	if noise(x / 70, z / 70) > 0.25 then
		return "LeafyGrass"
	end
	return "Grass"
end

type Profile = { values: { number }, step: number }
local roadProfiles: { Profile }? = nil

local function buildRoadProfiles(): { Profile }
	local profiles = {}
	local R = MapConfig.Road
	local maxStep = R.SampleStep * math.tan(math.rad(R.MaxGradeDegrees - 3))
	for polyIndex, segments in roadIndex.polys do
		local total = 0
		for _, s in segments do
			total = math.max(total, s.arc + s.length)
		end
		local count = math.ceil(total / R.SampleStep) + 1
		local raw = table.create(count, 0)
		for i = 1, count do
			local arc = math.min((i - 1) * R.SampleStep, total)
			-- Find the point at this distance along the road.
			local px, pz = segments[1].ax, segments[1].az
			for _, s in segments do
				if arc <= s.arc + s.length or s == segments[#segments] then
					local t = if s.length > 0 then math.clamp((arc - s.arc) / s.length, 0, 1) else 0
					px, pz = s.ax + s.dx * t, s.az + s.dz * t
					break
				end
			end
			raw[i] = (ground(px, pz))
		end
		-- Moving average, then a grade limit (forward and backward) so roads stay drivable.
		local window = math.max(1, math.floor(R.SmoothWindow / R.SampleStep / 2))
		local smooth = table.create(count, 0)
		for i = 1, count do
			local sum, n = 0, 0
			for j = math.max(1, i - window), math.min(count, i + window) do
				sum += raw[j]
				n += 1
			end
			smooth[i] = sum / n
		end
		for i = 2, count do
			smooth[i] = math.clamp(smooth[i], smooth[i - 1] - maxStep, smooth[i - 1] + maxStep)
		end
		for i = count - 1, 1, -1 do
			smooth[i] = math.clamp(smooth[i], smooth[i + 1] - maxStep, smooth[i + 1] + maxStep)
		end
		profiles[polyIndex] = { values = smooth, step = R.SampleStep }
	end
	return profiles
end

local function profileAt(polyIndex: number, arc: number): number
	local profiles = roadProfiles
	if not profiles then
		profiles = buildRoadProfiles()
		roadProfiles = profiles
	end
	local profile = (profiles :: { Profile })[polyIndex]
	local position = math.max(0, arc) / profile.step + 1
	local i = math.min(#profile.values - 1, math.max(1, math.floor(position)))
	local t = math.clamp(position - i, 0, 1)
	return lerp(profile.values[i], profile.values[i + 1], t)
end

-- ─── Public API ─────────────────────────────────────────────────────────────

--[[
	The terrain at local (x, z).
	Returns: height, material name (before slope rules), water surface Y or nil,
	and a flag that is true when slope must not change the material.
	Apply slope rules with MapHeight.surfaceMaterial.
]]
function MapHeight.sample(x: number, z: number): (number, string, number?, boolean)
	local h, material, fixed = ground(x, z)
	local natural = h

	local wetH, water, mud, edge = waterStep(x, z, h)
	h = wetH
	if mud or water then
		material, fixed = "Mud", true
	elseif h < natural - 0.01 and not fixed then
		material = "Ground" -- river banks and ramps
	end

	-- Roads (they stop short of water; the bridge decks are Parts).
	local R = MapConfig.Road
	local d, seg, _, _, arc = nearest(roadIndex, x, z)
	if seg and d < R.Width / 2 + R.Shoulder and edge > R.WaterClearance then
		local roadH = profileAt(seg.poly, arc)
		if d <= R.Width / 2 then
			h = roadH
			material, fixed = "Asphalt", true
			water = nil
		else
			local blend = 1 - smoothstep(R.Width / 2, R.Width / 2 + R.Shoulder, d)
			h = lerp(h, roadH, blend)
			if blend > 0.3 then
				material, fixed = "Ground", true
			end
		end
	end

	if not fixed and material == "Grass" then
		material = plainMaterial(x, z)
	end
	return h, material, water, fixed
end

-- Height only (cheaper than keeping everything else).
function MapHeight.heightAt(x: number, z: number): number
	return (MapHeight.sample(x, z))
end

-- Applies the slope rules of the material precedence: rock above 38 degrees, slate 25-38.
function MapHeight.surfaceMaterial(material: string, fixed: boolean, slopeDegrees: number): string
	if fixed then
		return material
	end
	if slopeDegrees > 38 then
		return "Rock"
	elseif slopeDegrees > 25 then
		return "Slate"
	end
	return material
end

-- Slope in degrees at a point from four neighbours `step` studs away.
function MapHeight.slopeAt(x: number, z: number, step: number?): number
	local s = step or 4
	local dx = (MapHeight.heightAt(x + s, z) - MapHeight.heightAt(x - s, z)) / (2 * s)
	local dz = (MapHeight.heightAt(x, z + s) - MapHeight.heightAt(x, z - s)) / (2 * s)
	return math.deg(math.atan(math.sqrt(dx * dx + dz * dz)))
end

-- Water depth at a point (0 when dry).
function MapHeight.waterDepthAt(x: number, z: number): number
	local h, _, water = MapHeight.sample(x, z)
	if water and water > h then
		return water - h
	end
	return 0
end

-- Nearest road: distance, height of the smoothed road there, direction, road id, distance along it.
function MapHeight.roadAt(x: number, z: number): (number, number, number, number, string?, number)
	local d, seg, _, _, arc = nearest(roadIndex, x, z)
	if not seg then
		return math.huge, 0, 0, 0, nil, 0
	end
	local length = seg.length
	return d, profileAt(seg.poly, arc), seg.dx / length, seg.dz / length, MapLayout.Roads[seg.poly].id, arc
end

-- Direction (unit x, z) of the river or canal centre line nearest a point, with the width there.
function MapHeight.channelAt(kind: string, x: number, z: number): (number, number, number, number)
	if kind == "Canal" then
		local d, seg = nearest(canalIndex, x, z)
		if not seg then
			return math.huge, 0, 0, 0
		end
		return d, seg.dx / seg.length, seg.dz / seg.length, MapConfig.Canal.Width
	end
	local d, seg, t = nearest(riverIndex, x, z)
	if not seg then
		return math.huge, 0, 0, 0
	end
	return d, seg.dx / seg.length, seg.dz / seg.length, riverWidthAt(seg.az + seg.dz * t)
end

function MapHeight.riverWidthAt(z: number): number
	return riverWidthAt(z)
end

-- True where a squad can stand and fight: inside the square, not over the inlet or harbour basin water,
-- not on a slope steeper than the walk limit, not on the boundary ridges, not inside an out-of-bounds box.
function MapHeight.isPlayable(x: number, z: number): boolean
	local half = MapLayout.Half
	if math.abs(x) > half or math.abs(z) > half then
		return false
	end
	local h, _, water = MapHeight.sample(x, z)
	if h > 200 then
		return false
	end
	if water then
		for _, box in { MapLayout.Inlet, MapLayout.Basin } do
			if MapLayout.insideBox(box, x, 0, z) then
				return false
			end
		end
	end
	if MapHeight.slopeAt(x, z, 4) > MapConfig.WalkableSlope then
		return false
	end
	for _, box in MapLayout.OutOfBounds do
		if MapLayout.insideBox(box, x, h, z) then
			return false
		end
	end
	return true
end

-- Share (0..1) of a circle that is playable, from `samples` points: the centre plus three rings.
function MapHeight.playableShare(cx: number, cz: number, radius: number, samples: number?): number
	local total = samples or 64
	local perRing = math.floor((total - 1) / 3)
	local good, count = 0, 0
	local function test(x: number, z: number)
		count += 1
		if MapHeight.isPlayable(x, z) then
			good += 1
		end
	end
	test(cx, cz)
	for ring = 1, 3 do
		local r = radius * ring / 3
		for i = 0, perRing - 1 do
			local angle = i / perRing * math.pi * 2 + ring * 0.37
			test(cx + math.cos(angle) * r, cz + math.sin(angle) * r)
		end
	end
	return good / count
end

-- Number of outcrops created so far (call after sampling the whole map; used by map_check).
function MapHeight.outcropCount(): number
	return outcropCount
end

-- Builds every outcrop in the playable square and returns them (for counting and tests).
function MapHeight.allOutcrops(): { Outcrop }
	local list = {}
	local cells = math.ceil(MapLayout.Half / OC.Cell) + 1
	for ix = -cells, cells do
		for iz = -cells, cells do
			local o = outcropOfCell(ix, iz)
			if o then
				table.insert(list, o)
			end
		end
	end
	return list
end

MapHeight.pitRoadPoint = pitRoadPoint

return MapHeight
