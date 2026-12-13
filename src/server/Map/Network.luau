--[[
	Network

	The built parts of the map's rotation network that Terrain cannot make:

	  - the flood canal's concrete walls (10 studs high from the bed, with gaps
	    at the two access ramps) and the end wall at the culvert portal
	  - road bridge B2 (river) and B6 (canal), footbridges B3 (steel trestle
	    over the river, deck 14 studs up) and B5 (over the canal)
	  - the retaining walls of the road cut X1 through the Shelf

	Not built here: B1 (Headwater), B4 (Pumpline), T1 (Low Line Station); those
	belong to their location packages. Roads themselves are painted by MapHeight.

	Everything is derived from MapLayout and MapHeight, so moving a crossing in
	the layout moves its bridge. Spec: docs/specs/map/p0a-foundation.md section 2.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapConfig = require(ReplicatedStorage.Shared.Map.MapConfig)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)

local Network = {}

local CONCRETE = Color3.fromRGB(150, 148, 142)
local DARK_CONCRETE = Color3.fromRGB(96, 98, 100)
local ASPHALT = Color3.fromRGB(58, 60, 64)
local STEEL = Color3.fromRGB(88, 98, 108)
local MHA_TEAL = Color3.fromRGB(46, 132, 140)

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function world(centre: Vector3, x: number, y: number, z: number): Vector3
	return centre + Vector3.new(x, y, z)
end

-- A slab between two points (top surface through both points), `thickness` thick, `width` wide.
local function slab(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?
)
	local length = (b - a).Magnitude
	local middle = (a + b) / 2
	local cframe = CFrame.lookAt(middle, b) * CFrame.new(0, -thickness / 2, 0)
	return part(parent, name, Vector3.new(width, thickness, length), cframe, color, material)
end

-- ─── Canal walls ────────────────────────────────────────────────────────────

local WALL_THICKNESS = 3
local RAMP_GAP = MapConfig.Canal.RampWidth + 2

local function canalWalls(parent: Instance, centre: Vector3)
	local points = MapLayout.Canal.points
	local half = MapConfig.Canal.Width / 2
	local bed = MapConfig.BedLevel.Canal
	local height = MapConfig.Canal.WallTop - bed
	local middleY = bed + height / 2

	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local length = math.sqrt(dx * dx + dz * dz)
		local tx, tz = dx / length, dz / length
		local nx, nz = -tz, tx -- left of the flow direction
		for _, side in { 1, -1 } do
			-- Gaps for ramps on this side of this segment.
			local gaps = {}
			for _, ramp in MapLayout.CanalRamps do
				if ramp.side == side then
					local along = (ramp.x - a.x) * tx + (ramp.z - a.z) * tz
					local across = math.abs((ramp.x - a.x) * nx + (ramp.z - a.z) * nz)
					if along > -RAMP_GAP and along < length + RAMP_GAP and across < half + 20 then
						table.insert(gaps, { along - RAMP_GAP / 2, along + RAMP_GAP / 2 })
					end
				end
			end
			table.sort(gaps, function(p, q)
				return p[1] < q[1]
			end)
			-- Wall pieces between the gaps, a little long at the ends so corners close.
			local cursor = -WALL_THICKNESS
			local pieces = {}
			for _, gap in gaps do
				if gap[1] > cursor then
					table.insert(pieces, { cursor, gap[1] })
				end
				cursor = math.max(cursor, gap[2])
			end
			if cursor < length + WALL_THICKNESS then
				table.insert(pieces, { cursor, length + WALL_THICKNESS })
			end
			for _, piece in pieces do
				local pieceLength = piece[2] - piece[1]
				local middle = (piece[1] + piece[2]) / 2
				local x = a.x + tx * middle + nx * side * (half + WALL_THICKNESS / 2)
				local z = a.z + tz * middle + nz * side * (half + WALL_THICKNESS / 2)
				local cframe =
					CFrame.lookAt(world(centre, x, middleY, z), world(centre, x + tx, middleY, z + tz))
				part(parent, "CanalWall", Vector3.new(WALL_THICKNESS, height, pieceLength), cframe, CONCRETE)
			end
		end
	end

	-- End wall at the culvert portal (Tidewall's pumps take the water underground from here).
	local last, before = points[#points], points[#points - 1]
	local dx, dz = last.x - before.x, last.z - before.z
	local length = math.sqrt(dx * dx + dz * dz)
	local tx, tz = dx / length, dz / length
	local capX, capZ = last.x + tx * WALL_THICKNESS / 2, last.z + tz * WALL_THICKNESS / 2
	local capFrame =
		CFrame.lookAt(world(centre, capX, middleY, capZ), world(centre, capX + tx, middleY, capZ + tz))
	part(
		parent,
		"CanalCap",
		Vector3.new(MapConfig.Canal.Width + WALL_THICKNESS * 2, height, WALL_THICKNESS),
		capFrame,
		DARK_CONCRETE
	)
end

-- ─── Bridges ────────────────────────────────────────────────────────────────

-- Axis of a bridge: along the road if there is one at the crossing, else across the channel.
local function bridgeAxis(crossing: MapLayout.Crossing, channel: string): (number, number)
	local roadDistance, _, tx, tz = MapHeight.roadAt(crossing.x, crossing.z)
	if roadDistance < 12 then
		return tx, tz
	end
	local _, cx, cz = MapHeight.channelAt(channel, crossing.x, crossing.z)
	return -cz, cx -- perpendicular to the channel
end

local function railings(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	width: number,
	height: number,
	color: Color3
)
	local right = CFrame.lookAt(a, b).RightVector
	for _, side in { -1, 1 } do
		local offset = right * side * (width / 2 - 0.4)
		local rail = slab(
			parent,
			"Rail",
			a + offset + Vector3.new(0, height, 0),
			b + offset + Vector3.new(0, height, 0),
			0.8,
			height,
			color
		)
		rail.CanCollide = true
	end
end

-- Piers under a deck line, down to the channel bed.
local function piers(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	width: number,
	bedY: number,
	count: number,
	color: Color3
)
	for i = 1, count do
		local t = i / (count + 1)
		local top = a:Lerp(b, t)
		local bottom = bedY - 1
		local height = top.Y - 2 - bottom
		if height > 1 then
			local cframe = CFrame.lookAt(
				Vector3.new(top.X, bottom + height / 2, top.Z),
				Vector3.new(b.X, bottom + height / 2, b.Z)
			)
			part(parent, "Pier", Vector3.new(width - 2, height, 3), cframe, color)
		end
	end
end

-- A road or foot bridge over a river or canal.
local function crossingBridge(parent: Instance, centre: Vector3, id: string, channel: string, road: boolean)
	local crossing = MapLayout.crossing(id)
	if not crossing then
		return
	end
	local axX, axZ = bridgeAxis(crossing, channel)
	local d, channelX, channelZ, channelWidth = MapHeight.channelAt(channel, crossing.x, crossing.z)
	if d == math.huge then
		return
	end
	local isCanal = channel == "Canal"
	local bank = if isCanal then 14 else 24
	-- A road that crosses at an angle needs a longer span than the channel width.
	local sine = math.max(0.35, math.abs(axX * channelZ - axZ * channelX))
	local half = channelWidth / 2 / sine + bank
	local minDeck = if isCanal then MapConfig.Canal.WallTop + 0.6 else 1.5
	local ax, az = crossing.x - axX * half, crossing.z - axZ * half
	local bx, bz = crossing.x + axX * half, crossing.z + axZ * half
	local yA = math.max(MapHeight.heightAt(ax, az), minDeck)
	local yB = math.max(MapHeight.heightAt(bx, bz), minDeck)
	if crossing.deckY then
		yA, yB = crossing.deckY, crossing.deckY
	end
	local a, b = world(centre, ax, yA, az), world(centre, bx, yB, bz)
	local folder = Instance.new("Model")
	folder.Name = "Bridge" .. id
	folder:SetAttribute("DriftlineCrossing", id)

	local thickness = if road then 2.4 else 1.2
	slab(
		folder,
		"Deck",
		a,
		b,
		crossing.width,
		thickness,
		if road then ASPHALT else STEEL,
		if road then Enum.Material.Asphalt else Enum.Material.DiamondPlate
	)
	railings(folder, a, b, crossing.width, if road then 1.6 else 3.6, if road then CONCRETE else STEEL)

	local bed = if isCanal then MapConfig.BedLevel.Canal else MapConfig.BedLevel.River
	if crossing.deckY and crossing.deckY > 6 then
		-- Steel trestle: pairs of legs every 24 studs, and access ramps down to the banks on both ends.
		local count = math.max(1, math.floor(half * 2 / 24) - 1)
		for i = 1, count do
			local t = i / (count + 1)
			local top = a:Lerp(b, t)
			for _, side in { -1, 1 } do
				local right = CFrame.lookAt(a, b).RightVector
				local legPos = top + right * side * (crossing.width / 2 - 1)
				local legHeight = top.Y - 1.2 - (bed - 1)
				part(
					folder,
					"Leg",
					Vector3.new(1.4, legHeight, 1.4),
					CFrame.new(legPos.X, bed - 1 + legHeight / 2, legPos.Z),
					STEEL,
					Enum.Material.Metal
				)
			end
		end
		for _, end_ in { { a, -1 }, { b, 1 } } do
			local start = end_[1] :: Vector3
			local sign = end_[2] :: number
			local groundY = MapHeight.heightAt(start.X + axX * sign * 4, start.Z + axZ * sign * 4)
			local run = (crossing.deckY - groundY) / math.tan(math.rad(24))
			local foot = Vector3.new(start.X + axX * sign * run, groundY, start.Z + axZ * sign * run)
			slab(folder, "AccessRamp", start, foot, crossing.width, 1.2, STEEL, Enum.Material.DiamondPlate)
		end
	else
		piers(folder, a, b, crossing.width, bed, if road then 3 else 2, CONCRETE)
	end

	-- Abutments: solid blocks under both ends, hidden in the ground.
	for _, end_ in { a, b } do
		part(
			folder,
			"Abutment",
			Vector3.new(crossing.width, 8, 4),
			CFrame.lookAt(
				end_ - Vector3.new(0, 4 + thickness, 0),
				end_ - Vector3.new(0, 4 + thickness, 0) + Vector3.new(axX, 0, axZ)
			),
			DARK_CONCRETE
		)
	end
	folder.Parent = parent
end

-- ─── Road cut X1 ────────────────────────────────────────────────────────────

local function roadCutWalls(parent: Instance, centre: Vector3)
	local cut = MapLayout.crossing("X1")
	if not cut then
		return
	end
	local shelf = MapLayout.Landforms.Shelf
	local dx, dz = shelf.bx - shelf.ax, shelf.bz - shelf.az
	local length = math.sqrt(dx * dx + dz * dz)
	local ux, uz = dx / length, dz / length -- along the ridge
	local cx, cz = -uz, ux -- along the cut
	for _, side in { -1, 1 } do
		local x = cut.x + ux * side * (cut.width / 2 + 1.5)
		local z = cut.z + uz * side * (cut.width / 2 + 1.5)
		local wallHeight = 9
		local floor = 6
		local cframe = CFrame.lookAt(
			world(centre, x, floor + wallHeight / 2, z),
			world(centre, x + cx, floor + wallHeight / 2, z + cz)
		)
		part(parent, "CutRetainingWall", Vector3.new(3, wallHeight, 110), cframe, CONCRETE)
		-- A teal MHA warning stripe on the wall face.
		local stripe = part(
			parent,
			"CutStripe",
			Vector3.new(0.2, 1.2, 100),
			cframe * CFrame.new(-side * 1.6, 2, 0),
			MHA_TEAL,
			Enum.Material.SmoothPlastic
		)
		stripe.CanCollide = false
	end
end

--[[
	Builds the network parts into `parent`. `centre` is the world position of
	the arena centre. Returns the model that holds them.
]]
function Network.build(parent: Instance, centre: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Network"
	canalWalls(model, centre)
	crossingBridge(model, centre, "B2", "River", true)
	crossingBridge(model, centre, "B3", "River", false)
	crossingBridge(model, centre, "B5", "Canal", false)
	crossingBridge(model, centre, "B6", "Canal", true)
	roadCutWalls(model, centre)
	model.Parent = parent
	return model
end

return Network
