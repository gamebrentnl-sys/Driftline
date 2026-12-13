--[[
	RangeBuilder

	Builds the Proving Yard (docs/specs/firing-range.md, section 6): the
	approach road and gate, the armory shed, the firing line and lanes,
	distance gantries, mantlets, the tracking yard, height towers and pit,
	the long field and the perimeter berms.

	Result (rebuilt on every Play):
	  Workspace.DriftlineProvingYard  Model, Default streaming, attribute
	                                  RangeOrigin (CFrame at the firing line centre)
	  Workspace.DriftlineRangeTargets Model, Persistent streaming: plate stands
	                                  with plates, rails with carriages, long-field
	                                  silhouettes (tag DriftlineRangeTarget).

	Everything is code-built: no uploads. Positions come from RangeLayout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local WorldKit = require(script.Parent.Parent.World.WorldKit)
local RangeKit = require(script.Parent.RangeKit)

local YARD_NAME = "DriftlineProvingYard"
local TARGETS_NAME = "DriftlineRangeTargets"

local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local K = RangeKit.Colors
local L = RangeLayout
local C = WorldKit.Colors

local RangeBuilder = {}

-- Top of the slabs is L.SlabTop; a slab `thickness` thick hangs below it.
local function slab(
	parent: Instance,
	name: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	top: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?
): Part
	local size = Vector3.new(maxX - minX, thickness, maxZ - minZ)
	local cframe = CFrame.new((minX + maxX) / 2, top - thickness / 2, (minZ + maxZ) / 2)
	return WorldKit.block(parent, name, size, cframe, color, material)
end

-- ─── Ground, road, gate ─────────────────────────────────────────────────────

local function buildGround(yard: Model)
	local pit = L.Pit
	local pitZ = L.zAt(pit.meters)
	local half = pit.size / 2
	local x0, x1 = pit.x - half, pit.x + half
	local z0, z1 = pitZ - half, pitZ + half
	local north = L.Zones.Armory.maxZ -- the lobby's own ground covers everything north of the shed's back wall
	local apronSouth = L.Zones.Lanes.minZ
	-- The apron is cut around the pit so the pit stays open.
	local function apron(minX: number, maxX: number, minZ: number, maxZ: number)
		local p = slab(yard, "Apron", minX, maxX, minZ, maxZ, -0.03, 2, K.Apron, Enum.Material.Ground)
		p.CanQuery = true
	end
	apron(-170, x0, apronSouth, north) -- west of the pit, whole length
	apron(x1, 170, apronSouth, north)
	apron(x0, x1, z1, north)
	apron(x0, x1, apronSouth, z0)
	-- Long field ground is Terrain (see buildLongField); the apron stops at z = -846.
end

local function buildRoad(yard: Model)
	local road = L.Zones.Approach
	slab(
		yard,
		"Road",
		road.minX,
		road.maxX,
		road.minZ,
		road.maxZ,
		L.SlabTop,
		1,
		K.Slab,
		Enum.Material.Concrete
	)
	for _, side in { -1, 1 } do
		local kerb = slab(
			yard,
			"Kerb",
			side * 14 - 0.4,
			side * 14 + 0.4,
			road.minZ,
			road.maxZ,
			0.55,
			0.6,
			K.Wear,
			Enum.Material.Concrete
		)
		kerb.CanCollide = false -- a lip you could catch a slide on, cosmetic only
		kerb.CanQuery = false
	end
	-- Bright painted accents: centre dashes and edge lines (the road read flat and low in highlights).
	local paint = Color3.fromRGB(228, 226, 214)
	for z = road.maxZ - 6, road.minZ + 8, -14 do
		RangeKit.strip(yard, "RoadDash", Vector3.new(0.7, 0.05, 6), CFrame.new(0, 0.09, z), paint, 0.08)
	end
	for _, side in { -1, 1 } do
		RangeKit.strip(
			yard,
			"RoadEdge",
			Vector3.new(0.5, 0.05, road.maxZ - road.minZ),
			CFrame.new(side * 12.6, 0.09, (road.maxZ + road.minZ) / 2),
			paint,
			0.12
		)
	end
	-- Floodmasts along the road.
	for _, z in { -90, -160 } do
		for _, side in { -1, 1 } do
			local base = CFrame.new(side * 17, 0, z) * CFrame.Angles(0, if side < 0 then 0.25 else -0.25, 0)
			WorldKit.floodMast(yard, base, 22, C.LampWarm)
		end
	end
end

local function buildGate(yard: Model)
	local z = L.GateZ
	local m = Instance.new("Model")
	m.Name = "Gate"
	m.Parent = yard
	for _, side in { -1, 1 } do
		WorldKit.column(m, CFrame.new(side * 17, 0, z), 22, 4, K.Slab, Enum.Material.Concrete)
	end
	part(m, "Header", Vector3.new(38, 3, 3), CFrame.new(0, 20.5, z), K.SteelDark, Enum.Material.Metal)
	WorldKit.beam(m, Vector3.new(-19, 18.5, z), Vector3.new(19, 18.5, z), 2.5, K.SteelDark, false)
	local letters =
		WorldKit.letters(m, CFrame.new(0, 20.5, z + 1.55) * WorldKit.FACE.N, L.Signs.Gate, 2.4, K.Number)
	letters.Name = "GateLetters"
	for _, side in { -1, 1 } do
		decor(
			m,
			"Stripe",
			Vector3.new(4.2, 0.6, 4.2),
			CFrame.new(side * 17, 6, z),
			K.Hazard,
			Enum.Material.SmoothPlastic
		)
	end

	-- Checkpoint booth beside the road.
	local booth = Instance.new("Model")
	booth.Name = "CheckpointBooth"
	booth.Parent = yard
	local base = CFrame.new(24, 0, -186)
	part(booth, "Body", Vector3.new(6, 9, 6), base * CFrame.new(0, 4.5, 0), K.Floor, Enum.Material.Concrete)
	detail(
		booth,
		"Roof",
		Vector3.new(8, 0.6, 8),
		base * CFrame.new(0, 9.3, 0),
		K.SteelDark,
		Enum.Material.Metal
	)
	detail(
		booth,
		"Window",
		Vector3.new(4, 2.2, 0.2),
		base * CFrame.new(-3.05, 5.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
		SciFiKit.Colors.Glass,
		Enum.Material.Glass
	)
	RangeKit.signPlate(
		booth,
		base * CFrame.new(-3.15, 7.6, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Vector2.new(5.6, 1.2),
		L.Signs.Directorate,
		K.Olive
	)
	-- The gate letters and the safety sign face the spawn.
	RangeKit.signPlate(
		yard,
		CFrame.new(-17, 6, z + 2.15) * WorldKit.FACE.N,
		Vector2.new(3.6, 1.6),
		L.Signs.Safety,
		K.Olive
	)
end

-- ─── Armory shed ────────────────────────────────────────────────────────────

-- A wall `width` long along local X, centred on `frame` (floor level). The
-- visible face (board-marked concrete below, steel panels above) is local -Z.
local function wallSegment(parent: Instance, frame: CFrame, width: number, height: number)
	part(
		parent,
		"WallLower",
		Vector3.new(width, 4, 1),
		frame * CFrame.new(0, 2, 0),
		K.Slab,
		Enum.Material.Concrete
	)
	part(
		parent,
		"WallUpper",
		Vector3.new(width, height - 4, 0.8),
		frame * CFrame.new(0, 4 + (height - 4) / 2, 0.1),
		K.Galv:Lerp(K.SteelDark, 0.45),
		Enum.Material.Metal
	)
	for i = 1, math.floor(width / 8) do
		decor(
			parent,
			"Seam",
			Vector3.new(0.2, height - 4, 0.12),
			frame * CFrame.new(-width / 2 + i * 8, 4 + (height - 4) / 2, -0.35),
			K.SteelDark,
			Enum.Material.Metal
		)
	end
	for y = 1, 3 do
		RangeKit.strip(
			parent,
			"PourLine",
			Vector3.new(width, 0.08, 0.1),
			frame * CFrame.new(0, y, -0.55),
			K.Contact,
			0.6
		)
	end
	-- Dark contact strip where the wall meets the floor.
	RangeKit.strip(
		parent,
		"Contact",
		Vector3.new(width, 0.4, 0.15),
		frame * CFrame.new(0, 0.25, -0.56),
		K.Contact,
		0.5
	)
end

local function buildArmory(yard: Model)
	local a = L.Armory
	local m = Instance.new("Model")
	m.Name = "Armory"
	m.Parent = yard
	local z0, z1 = a.FrontZ, a.BackZ
	local length = z1 - z0

	slab(m, "ShedFloor", -56, 56, z0, z1, L.SlabTop, 1, K.Floor, Enum.Material.Concrete)

	-- Back wall (visible face toward -Z, i.e. into the shed), entrance gap, header.
	local gap = a.EntranceHalfWidth
	wallSegment(m, CFrame.new(-(56 + gap) / 2, 0, z1 - 0.5), 56 - gap, a.Height)
	wallSegment(m, CFrame.new((56 + gap) / 2, 0, z1 - 0.5), 56 - gap, a.Height)
	part(
		m,
		"Header",
		Vector3.new(gap * 2, 4, 1),
		CFrame.new(0, a.Height - 2, z1 - 0.5),
		K.SteelDark,
		Enum.Material.Metal
	)
	-- Outer (road side) sign above the entrance, facing the spawn.
	RangeKit.signPlate(
		m,
		CFrame.new(0, a.Height - 2, z1 + 0.1) * WorldKit.FACE.N,
		Vector2.new(9, 1.6),
		L.Signs.Gate,
		K.SteelDark,
		K.Amber
	)
	-- Inner sign above the racks.
	RangeKit.signPlate(m, CFrame.new(-26, 12.4, z1 - 1.1), Vector2.new(7, 1.2), L.Signs.Safety, K.Olive)

	-- Side walls: the visible face points into the shed.
	for _, side in { -1, 1 } do
		local frame = CFrame.new(side * 56.5, 0, (z0 + z1) / 2) * CFrame.Angles(0, side * math.pi / 2, 0)
		wallSegment(m, frame, length, a.Height)
	end

	-- Roof: corrugated sheet, ribs, three portal beams.
	part(
		m,
		"Roof",
		Vector3.new(114, 0.6, length + 2),
		CFrame.new(0, a.Height + 0.3, (z0 + z1) / 2),
		K.Galv:Lerp(K.SteelDark, 0.3),
		Enum.Material.Metal
	)
	for x = -52, 52, 4 do
		decor(
			m,
			"Corrugation",
			Vector3.new(0.5, 0.3, length + 2),
			CFrame.new(x, a.Height + 0.75, (z0 + z1) / 2),
			K.Galv,
			Enum.Material.Metal
		)
	end
	for _, z in { -208, -224, -238 } do
		WorldKit.beam(
			m,
			Vector3.new(-56, a.Height - 1.6, z),
			Vector3.new(56, a.Height - 1.6, z),
			3,
			K.SteelDark,
			false
		)
	end

	-- Racks, shelves, armor stands, hooks (FR-D fills them with loot).
	local shelfTop = 3.3
	for _, rack in a.Racks do
		-- Racks for weapon classes that do not exist yet stay unbuilt (no empty racks).
		if not rack.stocked then
			continue
		end
		RangeKit.rack(
			m,
			CFrame.new(rack.x, 0, rack.z + 0.6) * WorldKit.FACE.S,
			rack.width,
			rack.label,
			shelfTop
		)
	end
	for _, x in a.GearShelfX do
		RangeKit.shelf(
			m,
			CFrame.new(x + a.GearShelfWidth / 2, 0, a.GearShelfZ + 0.9),
			a.GearShelfWidth,
			shelfTop
		)
	end
	for i = 0, 4 do
		local x = a.ArmorStandX[1] + i * (a.ArmorStandX[2] - a.ArmorStandX[1]) / 4
		RangeKit.armorStand(m, CFrame.new(x, L.SlabTop, a.ArmorStandZ))
	end
	RangeKit.hookBar(m, CFrame.new((a.ArmorStandX[1] + a.ArmorStandX[2]) / 2, 6, z1 - 1.2), 16)

	-- Consoles on the side walls. Attributes mark them for the later tasks.
	local function console(position: Vector3, face: string, title: string, kind: string)
		local c = RangeKit.consoleWithScreen(m, CFrame.new(position) * WorldKit.FACE[face], title)
		c:SetAttribute("RangeConsole", kind)
		c:AddTag("DriftlineRangeConsole")
	end
	console(a.RangeConsole, "E", "RANGE CONTROL", "Settings")
	console(a.LegendConsole, "E", "LEGEND SELECT", "Legend")
	console(a.BenchConsole, "W", "ARMORY BENCH", "Bench")
	local board = WorldKit.screen(
		m,
		CFrame.new(a.StatsBoard + Vector3.new(0, 7, 0)) * WorldKit.FACE.W,
		Vector2.new(12, 6),
		"YOUR STATS",
		C.AuthorityTeal
	)
	board:SetAttribute("RangeStatsBoard", true)
	-- Workbench under the bench console: vise and parts trays.
	local bench = CFrame.new(a.BenchConsole + Vector3.new(0, 0, 6)) * WorldKit.FACE.W
	part(
		m,
		"Workbench",
		Vector3.new(6, 3.2, 2.4),
		bench * CFrame.new(0, 1.6, 0),
		K.SteelDark,
		Enum.Material.Metal
	)
	for i = -1, 1 do
		detail(
			m,
			"Tray",
			Vector3.new(1.4, 0.3, 1.2),
			bench * CFrame.new(i * 1.8, 3.35, 0),
			K.Floor,
			Enum.Material.Metal
		)
	end
	detail(
		m,
		"Vise",
		Vector3.new(0.8, 0.7, 0.8),
		bench * CFrame.new(2.5, 3.5, 0.6),
		K.Galv,
		Enum.Material.Metal
	)

	-- Lamps: four warm over the racks and shelves, two cool floods at the firing line.
	local sodium = RangeKit.Light.Sodium
	for _, x in { -38, -18, 21, 42 } do
		RangeKit.hangingLamp(m, Vector3.new(x, 11, -210), sodium, 34, 1.65, 4)
	end
	for _, x in { -30, 30 } do
		RangeKit.hangingLamp(m, Vector3.new(x, 12, -236), RangeKit.Light.Flood, 34, 1.3, 3)
	end

	-- Contact strips along the base of the wall are in wallSegment; scuff band at the firing line.
	RangeKit.strip(m, "ScuffBand", Vector3.new(112, 0.04, 6), CFrame.new(0, 0.08, z0 + 3), K.Contact, 0.82)

	-- Lighting zone (profile Shed) covering the covered part of the shed.
	LightingZones.makeZone(yard, "ShedZone", CFrame.new(L.ShedZone.center), L.ShedZone.size, "Shed")
	-- Outdoor zones around it (the first zone that contains the camera wins, so none overlap
	-- the shed): lanes and long field, the road, and the two flanks of the shed.
	local zy, zh = 60, 260
	local function outdoor(name: string, minX: number, maxX: number, minZ: number, maxZ: number)
		LightingZones.makeZone(
			yard,
			name,
			CFrame.new((minX + maxX) / 2, zy, (minZ + maxZ) / 2),
			Vector3.new(maxX - minX, zh, maxZ - minZ),
			"Yard"
		)
	end
	local b = L.Bounds
	local shedMinZ = L.ShedZone.center.Z - L.ShedZone.size.Z / 2
	local shedMaxZ = L.ShedZone.center.Z + L.ShedZone.size.Z / 2
	local shedMinX = L.ShedZone.center.X - L.ShedZone.size.X / 2
	local shedMaxX = L.ShedZone.center.X + L.ShedZone.size.X / 2
	-- Disjoint zones prevent the wide yard from winning inside Transit Hall.
	outdoor("YardLanesZone", b.minX, 70, b.minZ, shedMinZ - 0.5)
	outdoor("YardEastNorth", 70, b.maxX, -556, shedMinZ - 0.5)
	outdoor("YardEastSouth", 70, b.maxX, b.minZ, -608)
	outdoor("YardEastWall", 124, b.maxX, -608, -556)
	LightingZones.makeZone(yard, "TransitZone", CFrame.new(97, 7, -582), Vector3.new(54, 16, 52), "Shed")
	outdoor("YardRoadZone", b.minX, b.maxX, shedMaxZ + 0.5, -40)
	outdoor("YardFlankWestZone", b.minX, shedMinX - 0.5, shedMinZ - 0.5, shedMaxZ + 0.5)
	outdoor("YardFlankEastZone", shedMaxX + 0.5, b.maxX, shedMinZ - 0.5, shedMaxZ + 0.5)
end

-- ─── Firing line and lanes ──────────────────────────────────────────────────

local function buildLanes(yard: Model, targets: Model)
	local lanes = L.Zones.Lanes
	slab(
		yard,
		"LaneSlab",
		lanes.minX,
		lanes.maxX,
		lanes.minZ,
		lanes.maxZ,
		L.SlabTop,
		1,
		K.Slab,
		Enum.Material.Concrete
	)

	-- Firing line: painted line, bay numbers, low divider posts.
	RangeKit.strip(
		yard,
		"FiringLine",
		Vector3.new(120, 0.04, 0.8),
		CFrame.new(0, 0.09, L.FiringZ),
		K.Number,
		0.1
	)
	for i, x in L.Bays do
		RangeKit.floorLetters(yard, Vector3.new(x, L.SlabTop, L.FiringZ - 5), tostring(i), 4, K.Number)
	end
	for i = 0, #L.Bays do
		local x = -60 + i * L.BayWidth
		detail(
			yard,
			"BayPost",
			Vector3.new(0.4, 1.2, 0.4),
			CFrame.new(x, 0.65, L.FiringZ),
			K.SteelDark,
			Enum.Material.Metal
		)
	end

	-- Worn distance lines every 10 m, numbers every 25 m at both lane edges.
	for meters = 10, 200, 10 do
		RangeKit.strip(
			yard,
			"WearLine",
			Vector3.new(120, 0.04, 0.4),
			CFrame.new(0, 0.08, L.zAt(meters)),
			K.Wear,
			0.6
		)
	end
	for _, meters in L.GantryMeters do
		for _, side in { -1, 1 } do
			RangeKit.floorLetters(
				yard,
				Vector3.new(side * 54, L.SlabTop, L.zAt(meters) + 4),
				tostring(meters),
				3,
				K.Number
			)
		end
		RangeKit.gantry(yard, CFrame.new(0, 0, L.zAt(meters)), L.GantryColumnX, L.GantryHeight, meters)
	end

	-- Lane dummy positions: pad, mantlet behind, sandbag row in front for 75 and 100 m.
	for _, d in L.LaneDummies do
		local z = L.zAt(d.meters)
		local pad = slab(
			yard,
			"DummyPad",
			d.x - 3,
			d.x + 3,
			z - 3,
			z + 3,
			L.PadTop,
			0.2,
			K.Wear,
			Enum.Material.Concrete
		)
		pad.CanCollide = true
		RangeKit.mantlet(yard, CFrame.new(d.x, L.SlabTop, z - 6) * WorldKit.FACE.N, 10, 9)
		if L.SandbagMeters[d.meters] then
			RangeKit.sandbagWall(yard, CFrame.new(d.x, L.SlabTop, z + 3.2), 7, 2)
		end
	end

	-- Plate stands (bays 1 and 6) and carriage rails: empty frames, FR-E fills them.
	for _, meters in L.PlateMeters do
		for _, x in L.PlateX do
			local stand =
				RangeKit.plateStand(targets, CFrame.new(x, L.SlabTop, L.zAt(meters)) * WorldKit.FACE.N)
			stand:SetAttribute("TargetDistance", meters)
			stand:SetAttribute("StandBay", if x < 0 then 1 else 6)
			RangeKit.plates(targets, CFrame.new(x, L.SlabTop, L.zAt(meters)) * WorldKit.FACE.N, meters)
		end
	end
	for _, meters in L.RailMeters do
		local rail = RangeKit.rail(targets, CFrame.new(0, L.SlabTop, L.zAt(meters)), L.RailHalfWidth)
		rail:SetAttribute("TargetDistance", meters)
		RangeKit.carriage(
			targets,
			CFrame.new(0, L.SlabTop, L.zAt(meters) + 1.6) * WorldKit.FACE.N,
			meters,
			meters * 31 + 7
		)
	end

	-- Floodmasts along both lane edges.
	local z = L.MastStart
	while z > -870 do
		for _, side in { -1, 1 } do
			WorldKit.floodMast(yard, CFrame.new(side * L.MastX, 0, z), 24, C.LampCool)
		end
		z -= L.MastStep
	end
end

-- ─── Side areas ─────────────────────────────────────────────────────────────

local function buildYard(yard: Model)
	for _, pen in L.YardPens do
		local c = L.yardPenPosition(pen)
		local halfW, halfD = pen.width / 2, 8
		slab(
			yard,
			"PenGravel",
			c.X - halfW - 1,
			c.X + halfW + 1,
			c.Z - halfD,
			c.Z + halfD,
			L.PadTop,
			0.4,
			K.Rock,
			Enum.Material.Pebble
		)
		local fenceY = Vector3.new(0, 0.25, 0)
		local a = Vector3.new(c.X - halfW - 1, 0, c.Z + halfD) + fenceY
		local b = Vector3.new(c.X - halfW - 1, 0, c.Z - halfD) + fenceY
		local d = Vector3.new(c.X + halfW + 1, 0, c.Z - halfD) + fenceY
		local e = Vector3.new(c.X + halfW + 1, 0, c.Z + halfD) + fenceY
		RangeKit.fence(yard, a, b)
		RangeKit.fence(yard, b, d)
		RangeKit.fence(yard, d, e)
	end
	-- The yard's own short line, painted across the pens' side of the lanes.
	local y = L.Zones.Yard
	RangeKit.strip(
		yard,
		"YardLine",
		Vector3.new(y.maxX - y.minX, 0.04, 0.8),
		CFrame.new((y.minX + y.maxX) / 2, 0.09, -244),
		K.Hazard,
		0.3
	)
	slab(yard, "YardPad", y.minX, y.maxX, -250, -244, L.SlabTop, 1, K.Slab, Enum.Material.Concrete)
end

local function buildTowers(yard: Model)
	for _, t in L.Towers do
		local z = L.zAt(t.meters)
		RangeKit.scaffoldTower(yard, CFrame.new(t.x, 0, z), t.top, 6)
		-- The dummy stands on the deck; a short mantlet closes the back.
		RangeKit.mantlet(yard, CFrame.new(t.x, t.top, z - 1.6) * WorldKit.FACE.N, 6, 6)
	end

	-- Player tower at the firing line: shoot down at the lanes. Ramp up from the +Z side.
	local pt = L.PlayerTower
	RangeKit.scaffoldTower(yard, CFrame.new(pt.x, 0, pt.z), pt.top, 12)
	local deckEdge = pt.z + 6
	local ramp = WorldKit.ramp(
		yard,
		Vector3.new(pt.x, L.SlabTop, deckEdge + 36),
		Vector3.new(pt.x, pt.top, deckEdge),
		5,
		{ name = "TowerRamp", railing = true }
	)
	ramp:SetAttribute("RangeRamp", true)

	-- Low pit: a concrete box sunk below the apron, a ramp out, one lane dummy inside.
	local pit = L.Pit
	local pz = L.zAt(pit.meters)
	local half = pit.size / 2
	local floor = -pit.depth
	slab(
		yard,
		"PitFloor",
		pit.x - half,
		pit.x + half,
		pz - half,
		pz + half,
		floor,
		1,
		K.RockDark,
		Enum.Material.Concrete
	)
	slab(
		yard,
		"PitWallW",
		pit.x - half - 1,
		pit.x - half,
		pz - half - 1,
		pz + half + 1,
		0,
		pit.depth + 1,
		K.Slab,
		Enum.Material.Concrete
	)
	slab(
		yard,
		"PitWallE",
		pit.x + half,
		pit.x + half + 1,
		pz - half - 1,
		pz + half + 1,
		0,
		pit.depth + 1,
		K.Slab,
		Enum.Material.Concrete
	)
	slab(
		yard,
		"PitWallN",
		pit.x - half,
		pit.x + half,
		pz + half,
		pz + half + 1,
		0,
		pit.depth + 1,
		K.Slab,
		Enum.Material.Concrete
	)
	slab(
		yard,
		"PitWallS",
		pit.x - half,
		pit.x + half,
		pz - half - 1,
		pz - half,
		0,
		pit.depth + 1,
		K.Slab,
		Enum.Material.Concrete
	)
	WorldKit.ramp(
		yard,
		Vector3.new(pit.x - half + 2.2, floor + 0.5, pz + half - 0.5),
		Vector3.new(pit.x - half + 2.2, 0, pz - half + 0.5),
		4,
		{ name = "PitRamp", railing = false }
	)
	RangeKit.mantlet(yard, CFrame.new(pit.dummyX, floor, pz - half + 1.6) * WorldKit.FACE.N, 8, 6)
end

-- ─── Long field, backstop, perimeter ────────────────────────────────────────

local function fillTerrain(cframe: CFrame, size: Vector3, material: Enum.Material)
	local ok, err = pcall(function()
		Workspace.Terrain:FillBlock(cframe, size, material)
	end)
	if not ok then
		warn("[RangeBuilder] Terrain fill failed: " .. tostring(err))
	end
end

local function buildLongField(yard: Model, targets: Model)
	local lf = L.Zones.LongField
	-- Ground and the backstop cliff are Terrain; Terrain:Clear is never called.
	fillTerrain(
		CFrame.new(0, -4, (lf.minZ + lf.maxZ) / 2),
		Vector3.new(340, 8, lf.maxZ - lf.minZ),
		Enum.Material.Ground
	)
	local bs = L.Zones.Backstop
	fillTerrain(
		CFrame.new(0, L.Perimeter.BackstopHeight / 2, (bs.minZ + bs.maxZ) / 2),
		Vector3.new(bs.maxX - bs.minX, L.Perimeter.BackstopHeight, bs.maxZ - bs.minZ),
		Enum.Material.Rock
	)
	-- A rock face on the near side so the cliff reads as a wall even before terrain streams in.
	slab(
		yard,
		"BackstopFace",
		bs.minX,
		bs.maxX,
		bs.maxZ - 6,
		bs.maxZ,
		L.Perimeter.BackstopHeight,
		L.Perimeter.BackstopHeight,
		K.Rock,
		Enum.Material.Rock
	)

	for _, berm in L.Berms do
		local x0, x1 = -berm.halfWidth, berm.halfWidth
		local depth = 24
		local p = slab(
			yard,
			"BermPlatform",
			x0,
			x1,
			berm.z - depth / 2,
			berm.z + depth / 2,
			berm.top,
			berm.top + 1,
			K.Slab,
			Enum.Material.Concrete
		)
		p.Name = "BermPlatform" .. berm.meters
		-- Three 3 x 8 silhouettes per platform (client-only feedback, FR-E).
		for _, fraction in { -0.5, 0, 0.5 } do
			RangeKit.silhouette(
				targets,
				CFrame.new(berm.halfWidth * fraction, berm.top + 1, berm.z) * WorldKit.FACE.N,
				berm.meters,
				3,
				8,
				0.6
			)
		end
		RangeKit.sandbagWall(yard, CFrame.new(0, berm.top, berm.z + depth / 2 - 1.5), berm.halfWidth * 1.4, 3)
		for _, side in { -1, 1 } do
			RangeKit.signPlate(
				yard,
				CFrame.new(side * (berm.halfWidth - 6), berm.top - 3, berm.z + depth / 2 + 0.15)
					* WorldKit.FACE.N,
				Vector2.new(6, 3),
				string.format("%d m", berm.meters),
				K.Number,
				K.Stencil,
				true
			)
		end
	end
end

local function buildPerimeter(yard: Model)
	local per = L.Perimeter
	local z0, z1 = L.Bounds.minZ, L.Bounds.maxZ
	local length = z1 - z0 -- positive (z1 = -200, z0 = -1200 -> 1000)
	local angle = math.rad(per.BermAngle)
	local run = per.BermHeight / math.tan(angle)
	local slopeLength = per.BermHeight / math.sin(angle)
	local midZ = (z0 + z1) / 2

	for _, side in { -1, 1 } do
		local footX = side * per.InnerX
		local mid = Vector3.new(footX + side * run / 2, per.BermHeight / 2, midZ)
		-- A slanted slab: its top surface runs from the foot to the plateau edge.
		local tilt = CFrame.Angles(0, 0, side * angle)
		local normal = (tilt * Vector3.new(0, 1, 0)) * 4
		local slope = part(
			yard,
			"BermSlope",
			Vector3.new(slopeLength, 8, length),
			CFrame.new(mid - normal) * tilt,
			K.Rock,
			Enum.Material.Rock
		)
		slope.Name = "BermSlope"
		local plateauStart = footX + side * run
		local plateau = slab(
			yard,
			"BermPlateau",
			math.min(plateauStart, side * per.OuterX),
			math.max(plateauStart, side * per.OuterX),
			z0,
			z1,
			per.BermHeight,
			per.BermHeight + 1,
			K.RockDark,
			Enum.Material.Rock
		)
		plateau.Name = "BermPlateau"
	end

	-- Dress the inner foot of the berms every 80 studs. Starts south of the
	-- yard and towers so nothing stands in their pens.
	local palette = {
		Color3.fromRGB(110, 78, 60),
		Color3.fromRGB(86, 96, 76),
		Color3.fromRGB(122, 128, 130),
	}
	local index = 0
	for z = -620, -1100, -80 do
		for _, side in { -1, 1 } do
			index += 1
			local kind = index % 4
			local position = Vector3.new(side * (per.InnerX - 8), 0, z)
			if kind == 0 then
				WorldKit.container(
					yard,
					CFrame.new(position) * CFrame.Angles(0, math.pi / 2, 0),
					palette[(index % 3) + 1],
					string.format("DY4-%03d", index * 7),
					false
				)
			elseif kind == 1 then
				RangeKit.sandbagWall(yard, CFrame.new(position) * CFrame.Angles(0, math.pi / 2, 0), 14, 3)
			elseif kind == 2 then
				WorldKit.barrier(yard, CFrame.new(position) * CFrame.Angles(0, math.pi / 2, 0), 10, K.Wear)
			else
				WorldKit.floodMast(
					yard,
					CFrame.new(position) * CFrame.Angles(0, if side < 0 then -math.pi / 2 else math.pi / 2, 0),
					22,
					C.LampCool
				)
			end
		end
	end
	-- Signs on the first berm face of each side.
	for _, side in { -1, 1 } do
		for _, dz in { -6, 6 } do
			detail(
				yard,
				"SignPost",
				Vector3.new(0.5, 8, 0.5),
				CFrame.new(side * (per.InnerX - 2), 4, -300 + dz),
				K.SteelDark,
				Enum.Material.Metal
			)
		end
		RangeKit.signPlate(
			yard,
			CFrame.new(side * (per.InnerX - 2.4), 6, -300)
				* CFrame.Angles(0, if side < 0 then -math.pi / 2 else math.pi / 2, 0),
			Vector2.new(14, 3),
			L.Signs.Live,
			K.Olive,
			K.Stencil,
			false
		)
	end

	-- Invisible walls on the outer edge so nobody walks off the plateau.
	for _, side in { -1, 1 } do
		local wall = Instance.new("Part")
		wall.Name = "RangeEdge"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CanTouch = false
		wall.Size = Vector3.new(2, 120, length)
		wall.CFrame = CFrame.new(side * (per.OuterX + 1), 60, midZ)
		wall.Parent = yard
	end
end

-- ─── Entry points ───────────────────────────────────────────────────────────

function RangeBuilder.build(): (Model, Model)
	for _, name in { YARD_NAME, TARGETS_NAME } do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	local yard = Instance.new("Model")
	yard.Name = YARD_NAME
	yard.ModelStreamingMode = Enum.ModelStreamingMode.Default
	yard:SetAttribute("RangeOrigin", CFrame.new(0, 0, L.FiringZ))

	local targets = Instance.new("Model")
	targets.Name = TARGETS_NAME
	targets.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local started = os.clock()
	buildGround(yard)
	buildRoad(yard)
	buildGate(yard)
	buildArmory(yard)
	buildLanes(yard, targets)
	buildYard(yard)
	buildTowers(yard)
	buildLongField(yard, targets)
	buildPerimeter(yard)
	require(script.Parent.Quarry).build(yard)
	WorldKit.limitShadows(yard, RangeConfig.ShadowCell)

	if game:GetService("RunService"):IsStudio() then
		local packed = script.Parent:FindFirstChild("Art")
		if packed then
			packed:Clone().Parent = yard
		end
	end
	yard.Parent = Workspace
	targets.Parent = Workspace
	-- The main lobby's ProvingYard mode checks this (docs/specs/main-lobby.md).
	Workspace:SetAttribute("DriftlineRangeReady", true)

	local count = 0
	for _, item in yard:GetDescendants() do
		if item:IsA("BasePart") then
			count += 1
		end
	end
	local targetCount = 0
	for _, item in targets:GetDescendants() do
		if item:IsA("BasePart") then
			targetCount += 1
		end
	end
	yard:SetAttribute("PartCount", count)
	targets:SetAttribute("PartCount", targetCount)
	print(
		string.format(
			"[Range] Proving Yard built in %.2f s: %d parts, %d target parts",
			os.clock() - started,
			count,
			targetCount
		)
	)
	return yard, targets
end

return RangeBuilder
