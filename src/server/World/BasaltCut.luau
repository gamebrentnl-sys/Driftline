--[[
	Basalt Cut (Major location, High loot)

	The Meridian Hydraulic Authority's armour-stone quarry (spec: docs/specs/map/p6-basalt-cut.md).
	Local frame: origin = pit centre at rim level (world y 30), +X east, +Z north. The pit itself is
	terrain (MapHeight, landform BasaltPit): floor at -60, benches at -45, -30, -15 and the rim
	bench at 0, a haul road spiralling down from the south-east (also terrain).

	   rim bench (r 232..257, y 0)  weighbridge (20 deg), site office (50), conveyor foot (90),
	                                workshop (125), blasting magazine (160, dug in)
	   pit floor                    the crusher tower at (20, 50): stair tower x 4..36, z 34..66,
	                                10 floors from -60 to 40, crusher house on the deck at 0,
	                                conveyor bridge from the 40 deck north to the rim.

	Landmark (persistent): the crusher tower, a yellow plant on four stilts with red beacons and the
	conveyor. The roof deck (40, parapet 3) is the high point; the long zipline Z5 starts there.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local Structures = require(script.Parent.Structures)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor

local BasaltCut = {}

BasaltCut.Name = "Basalt Cut"
BasaltCut.Radius = 220

local CENTRE_X, CENTRE_Z, PAD_Y = -300, -1450, 30
local FLOOR = -60
local YELLOW = Color3.fromRGB(214, 170, 40)
local YELLOW_DARK = Color3.fromRGB(150, 118, 34)
local RED = Color3.fromRGB(255, 52, 40)
local BASALT = Color3.fromRGB(70, 72, 78)

-- Tower footprint and heights.
local TX0, TX1, TZ0, TZ1 = 4, 36, 34, 66
local RING_R = 244

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

-- Ground height at a pad-local point, in pad-local y.
local function ground(x: number, z: number): number
	return MapHeight.heightAt(CENTRE_X + x, CENTRE_Z + z) - PAD_Y
end

-- A frame on the rim bench at `degrees` from east, +Z of the frame pointing out of the pit.
local function ring(ctx: Ctx, degrees: number, radius: number?): Structures.Env
	local a = math.rad(degrees)
	local r = radius or RING_R
	local cx, cz = r * math.cos(a), r * math.sin(a)
	local yaw = math.pi / 2 - a
	local env = Structures.env(ctx.env.origin * CFrame.new(cx, 0, cz) * CFrame.Angles(0, yaw, 0))
	return env
end

local function zone(
	ctx: Ctx,
	env: Structures.Env,
	name: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	profile: string
)
	LightingZones.makeZone(ctx.D, name, env.at(x, y, z), Vector3.new(sx, sy, sz), profile)
end

local function box(
	env: Structures.Env,
	parent: Instance,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3?,
	material: Enum.Material?
)
	return env.box(
		parent,
		name,
		x0,
		x1,
		y0,
		y1,
		z0,
		z1,
		color or C.Concrete,
		material or Enum.Material.Concrete
	)
end

-- ─── Crusher tower ──────────────────────────────────────────────────────────

local function buildTower(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local lane1, lane2 = 17, 9
	local ramps = {}
	for _, r in Structures.switchback(40, 16, lane1, lane2, 10) do
		table.insert(
			ramps,
			{ a = { r.a[2], r.a[1] }, b = { r.b[2], r.b[1] }, width = r.width, level = r.level }
		)
	end
	local lamps = {}
	for f = 0, 9 do
		table.insert(lamps, { x = 28, z = 50, floor = f, color = C.LampWarm })
	end
	local windows = {
		{
			side = "E",
			floors = { 1, 2, 4, 5, 7, 8 },
			spacing = 9,
			width = 3,
			bottom = 3,
			top = 7,
			from = 40,
			to = 60,
		},
		{
			side = "N",
			floors = { 1, 2, 4, 5, 7, 8 },
			spacing = 9,
			width = 3,
			bottom = 3,
			top = 7,
			from = 8,
			to = 32,
		},
	}
	Structures.building(env, {
		parent = W,
		name = "CrusherTower",
		x0 = TX0,
		x1 = TX1,
		z0 = TZ0,
		z1 = TZ1,
		floors = 10,
		floorHeight = 10,
		baseY = FLOOR,
		parapet = 3,
		parapetGaps = { N = { { 0, 6 } }, W = { { -2, 6 } } },
		color = YELLOW_DARK,
		roofColor = C.ConcreteDark,
		material = Enum.Material.Metal,
		jointSpacing = 8,
		openings = {
			{ side = "S", at = lane1, width = 6, bottom = 0, top = 8 },
			{ side = "E", at = 50, floor = 6, width = 6, bottom = 0, top = 8 },
			{ side = "E", at = 50, floor = 3, width = 6, bottom = 0, top = 8 },
			{ side = "N", at = 20, floor = 0, width = 6, bottom = 0, top = 8 },
		},
		windows = windows,
		ramps = ramps,
		lamps = lamps,
	})
	-- Corner stilts (colliding, thick) and diagonal bracing paint.
	for _, x in { 2.6, 37.4 } do
		for _, z in { 32.6, 67.4 } do
			part(W, "Stilt", Vector3.new(2.6, 100, 2.6), at(x, FLOOR + 50, z), YELLOW, Enum.Material.Metal)
		end
	end
	-- Mast and bridge for the vertical zipline BasaltCut.Crusher (west face).
	local mast = WorldKit.model(W, "CrusherMast")
	part(
		mast,
		"Column",
		Vector3.new(1.2, 106, 1.2),
		at(-2.6, FLOOR + 53, 52),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.catwalk(env, mast, { x0 = -2.6, x1 = 4.5, z0 = 49, z1 = 55 }, 40, { "S", "N" }, C.SteelDark)
	Structures.zipAnchors(
		env,
		mast,
		"BasaltCut.Crusher",
		env.pt(-1.4, FLOOR + 1.2, 52),
		env.pt(-1.4, 43.4, 52)
	)
	-- Catwalk outside the deck doors at -30 and 0 on the east side.
	Structures.catwalk(env, W, { x0 = 36, x1 = 58, z0 = 44, z1 = 56 }, -30, { "S", "N", "E" }, C.SteelDark)
	for _, x in { 56.4 } do
		part(W, "DeckStilt", Vector3.new(1.4, 30, 1.4), at(x, -45, 45), YELLOW, Enum.Material.Metal)
		part(W, "DeckStilt", Vector3.new(1.4, 30, 1.4), at(x, -45, 55), YELLOW, Enum.Material.Metal)
	end
	zone(ctx, env, "TowerZone", 20, -10, 50, 32, 100, 32, "Interior")
	WorldKit.letters(D, at(20, 36, 33.4, "S"), "BASALT CUT", 3, C.SteelDark)
end

-- Crusher house on the deck at 0: a platform east of the tower, an enclosed house on it.
local function buildCrusherHouse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	Structures.slab(
		env,
		W,
		"HouseDeck",
		{ x0 = 36, x1 = 62, z0 = 38, z1 = 62 },
		0,
		1,
		nil,
		C.SteelDark,
		Enum.Material.Metal
	)
	for _, x in { 40, 60 } do
		for _, z in { 40, 60 } do
			part(W, "HouseStilt", Vector3.new(2, 60, 2), at(x, -30, z), YELLOW, Enum.Material.Metal)
		end
	end
	Structures.building(env, {
		parent = W,
		name = "CrusherHouse",
		x0 = 38,
		x1 = 60,
		z0 = 40,
		z1 = 60,
		floors = 1,
		floorHeight = 12,
		baseY = 0,
		groundSlab = false,
		parapet = 0,
		color = YELLOW,
		material = Enum.Material.Metal,
		openings = { { side = "W", at = 50, width = 6 }, { side = "N", at = 54, width = 5 } },
		lamps = { { x = 49, z = 50, floor = 0, color = C.LampWarm } },
	})
	-- Crusher jaw and feed chute inside, hopper on the pit floor below.
	box(env, W, "CrusherJaw", 48, 58, 0, 5, 43, 52, C.SteelDark, Enum.Material.Metal)
	decor(D, "JawPlate", Vector3.new(10, 1, 0.4), at(53, 5.4, 43.2), C.Rust, Enum.Material.Metal)
	box(env, W, "Hopper", 40, 56, FLOOR, FLOOR + 6, 14, 24, YELLOW_DARK, Enum.Material.Metal)
	decor(D, "HopperLip", Vector3.new(18, 0.5, 12), at(48, FLOOR + 6.3, 19), C.Rust, Enum.Material.Metal)
	zone(ctx, env, "HouseZone", 49, 6, 50, 24, 12, 22, "ControlRoom")
end

-- Conveyor bridge: from the roof deck north to a support tower on the rim, with piers.
local function buildBridge(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at, pt = env.at, env.pt
	local a, b = Vector3.new(20, 40, 66), Vector3.new(0, 15, 246)
	WorldKit.ramp(W, pt(a.X, a.Y, a.Z), pt(b.X, b.Y, b.Z), 4, { name = "ConveyorWalk", color = C.SteelDark })
	-- Belt, side trusses and piers.
	local belt = (pt(b.X, b.Y, b.Z) - pt(a.X, a.Y, a.Z))
	local mid = (pt(a.X, a.Y, a.Z) + pt(b.X, b.Y, b.Z)) / 2
	decor(
		D,
		"Belt",
		Vector3.new(1.6, 0.5, belt.Magnitude),
		CFrame.lookAt(mid + Vector3.new(0, 0.9, 0), mid + belt + Vector3.new(0, 0.9, 0)),
		C.SteelDark,
		Enum.Material.Metal
	)
	for i = 1, 4 do
		local t = i / 5
		local x, y, z = a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t
		local g = ground(x, z)
		local h = y - 1 - g
		if h > 2 then
			part(W, "BridgePier", Vector3.new(2.4, h, 2.4), at(x, g + h / 2, z), YELLOW, Enum.Material.Metal)
			part(W, "BridgeCap", Vector3.new(7, 1, 3), at(x, y - 1.5, z), YELLOW_DARK, Enum.Material.Metal)
		end
	end
	-- Silhouette: the conveyor line, visible from the whole pit.
	local sil = ctx.S
	detail(
		sil,
		"ConveyorSilhouette",
		Vector3.new(4, 1.2, belt.Magnitude),
		CFrame.lookAt(mid, mid + belt),
		YELLOW,
		Enum.Material.Metal
	)
	-- Rim support tower and the ramp down to the bench.
	box(env, W, "ConveyorFoot", -5, 5, 0, 14, 245, 255, YELLOW, Enum.Material.Metal)
	Structures.catwalk(env, W, { x0 = -5, x1 = 5, z0 = 245, z1 = 255 }, 15, { "W" }, C.SteelDark)
	WorldKit.ramp(W, pt(5, 15, 250), pt(29, 0, 250), 4, { name = "ConveyorFootRamp" })
	WorldKit.sign(
		D,
		at(-5.4, 8, 250, "W"),
		"CRUSHER FEED 2",
		Vector2.new(8, 1.6),
		"hazard",
		"Do not walk on the belt"
	)
	if S then
		WorldKit.beacon(S, at(0, 15.2, 250), RED)
	end
end

-- ─── Pit props ──────────────────────────────────────────────────────────────

local function truck(ctx: Ctx, name: string, x: number, z: number, yaw: number, halfLoaded: boolean)
	local env, W = ctx.env, ctx.W
	local y = ground(x, z)
	local base = env.origin * CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
	local m = WorldKit.model(W, name)
	part(m, "Chassis", Vector3.new(9, 2, 22), base * CFrame.new(0, 3.4, 0), C.SteelDark, Enum.Material.Metal)
	part(m, "Bed", Vector3.new(9, 4, 14), base * CFrame.new(0, 6, 3), YELLOW, Enum.Material.Metal)
	part(m, "Cab", Vector3.new(8.6, 5, 6), base * CFrame.new(0, 6, -8), YELLOW_DARK, Enum.Material.Metal)
	if halfLoaded then
		detail(m, "Load", Vector3.new(8, 2.4, 9), base * CFrame.new(0, 8.4, 5), BASALT, Enum.Material.Slate)
	end
	for _, wx in { -4.6, 4.6 } do
		for _, wz in { -8, 0, 8 } do
			part(
				m,
				"Wheel",
				Vector3.new(1.6, 4.4, 4.4),
				base * CFrame.new(wx, 2.2, wz) * CFrame.Angles(0, 0, math.pi / 2),
				C.SteelDark,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
end

local function armourUnit(ctx: Ctx, x: number, z: number, yaw: number, label: boolean)
	local W, D = ctx.W, ctx.D
	local y = ground(x, z)
	local base = ctx.env.origin * CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
	local m = WorldKit.model(W, "ArmourUnit")
	part(
		m,
		"Leg",
		Vector3.new(4, 4, 11),
		base * CFrame.new(0, 2.6, 0),
		C.ConcreteLight,
		Enum.Material.Concrete
	)
	part(
		m,
		"Leg",
		Vector3.new(11, 4, 4),
		base * CFrame.new(0, 6.6, 0),
		C.ConcreteLight,
		Enum.Material.Concrete
	)
	if label then
		WorldKit.letters(D, base * CFrame.new(0, 2.6, -5.7), "TIDEWALL S2", 1.1, C.SteelDark)
	end
end

local function sirenPost(ctx: Ctx, x: number, z: number)
	local y = ground(x, z)
	local base = ctx.env.origin * CFrame.new(x, y, z)
	part(
		ctx.W,
		"SirenPole",
		Vector3.new(0.8, 12, 0.8),
		base * CFrame.new(0, 6, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	local horn = detail(
		ctx.D,
		"SirenHorn",
		Vector3.new(2.4, 1.6, 2.4),
		base * CFrame.new(0, 12.4, 0),
		RED,
		Enum.Material.Neon
	)
	horn:SetAttribute("Siren", true)
end

local function buildPit(ctx: Ctx)
	local D, W = ctx.D, ctx.W
	truck(ctx, "DumpTruckA", -60, -25, 0.6, false)
	truck(ctx, "DumpTruckB", -45, -80, -0.4, true)
	truck(ctx, "DumpTruckBench", -150, 90, 2.4, true)
	for i, p in ipairs({
		{ -20, -40 },
		{ 10, -70 },
		{ 70, -30 },
		{ -90, 30 },
		{ 30, 90 },
		{ 150, 40 },
		{ -70, -125 },
		{ 160, -60 },
	}) do
		armourUnit(ctx, p[1], p[2], i * 0.9, i == 1 or i == 5)
	end
	for _, p in ipairs({ { 100, 150 }, { -60, 180 }, { 200, -40 }, { -200, -30 } }) do
		sirenPost(ctx, p[1], p[2])
	end
	-- Collapse barrier on the third bench with a geotech warning.
	local env = ring(ctx, 250, 207)
	local at = env.at
	for i = -3, 3 do
		WorldKit.barrier(W, at(i * 6, 0, 0), 6, YELLOW)
	end
	WorldKit.sign(
		D,
		at(0, 4, -0.6, "S"),
		"BENCH 3 · GEOTECH",
		Vector2.new(8, 1.8),
		"hazard",
		"Unstable face · keep out"
	)
	-- Flood masts around the rim and floor.
	for _, p in ipairs({ { 0, -70 }, { 110, -20 }, { -110, 20 } }) do
		WorldKit.floodMast(W, ctx.env.at(p[1], ground(p[1], p[2]), p[2]), 22, C.SteelDark)
	end
end

-- ─── Rim buildings ──────────────────────────────────────────────────────────

local function buildOffice(ctx: Ctx)
	local env = ring(ctx, 50)
	local W, D = ctx.W, ctx.D
	local ramps = Structures.switchback(-7, 14, -3.2, 3.2, 2)
	Structures.building(env, {
		parent = W,
		name = "SiteOffice",
		x0 = -11,
		x1 = 11,
		z0 = -7,
		z1 = 7,
		floors = 2,
		floorHeight = 8,
		parapet = 3,
		color = C.ConcreteLight,
		openings = { { side = "S", at = -8, width = 5 }, { side = "N", at = 6, width = 5 } },
		windows = {
			{ side = "S", floors = { 0, 1 }, spacing = 6, width = 3, bottom = 3, top = 7, from = -2, to = 8 },
			{ side = "N", floors = { 0, 1 }, spacing = 6, width = 3, bottom = 3, top = 7, from = -6, to = 2 },
		},
		ramps = ramps,
		lamps = {
			{ x = -4, z = 0, floor = 0, color = C.LampWarm },
			{ x = 6, z = 0, floor = 1, color = C.LampWarm },
		},
	})
	box(env, W, "Desk", -8, -3, 0, 3, 4, 5.4, C.SteelDark, Enum.Material.Metal)
	WorldKit.sign(
		D,
		env.at(0, 6, 7.6, "N"),
		"SITE OFFICE",
		Vector2.new(7, 1.6),
		"authority",
		"Meridian Hydraulic Authority"
	)
	zone(ctx, env, "OfficeZone", 0, 8, 0, 22, 16, 14, "BrightInterior")
end

local function buildWorkshop(ctx: Ctx)
	local env = ring(ctx, 125)
	local W, D = ctx.W, ctx.D
	Structures.building(env, {
		parent = W,
		name = "Workshop",
		x0 = -13,
		x1 = 13,
		z0 = -8,
		z1 = 8,
		floors = 1,
		floorHeight = 14,
		parapet = 0,
		color = YELLOW_DARK,
		material = Enum.Material.Metal,
		openings = {
			{ side = "S", at = 0, width = 10, bottom = 0, top = 11 },
			{ side = "N", at = -8, width = 5 },
			{ side = "E", at = 0, width = 5 },
		},
		lamps = {
			{ x = -6, z = 0, floor = 0, color = C.LampWarm },
			{ x = 6, z = 0, floor = 0, color = C.LampWarm },
		},
	})
	-- A dump truck on a lift.
	box(env, W, "Lift", -4, 4, 0, 1.8, -3.5, 3.5, C.SteelDark, Enum.Material.Metal)
	box(env, W, "TruckOnLift", -3.4, 3.4, 1.8, 6.4, -3.3, 3.3, YELLOW, Enum.Material.Metal)
	decor(D, "LiftArm", Vector3.new(0.6, 1.8, 10), env.at(-5.4, 0.9, 0), C.Rust, Enum.Material.Metal)
	WorldKit.sign(D, env.at(0, 8, 8.6, "N"), "WORKSHOP 2", Vector2.new(7, 1.6), "authority")
	zone(ctx, env, "WorkshopZone", 0, 7, 0, 26, 14, 16, "Interior")
end

local function buildWeighbridge(ctx: Ctx)
	local env = ring(ctx, 20)
	local W, D = ctx.W, ctx.D
	Structures.building(env, {
		parent = W,
		name = "WeighbridgeHut",
		x0 = -4,
		x1 = 4,
		z0 = -4,
		z1 = 4,
		floors = 1,
		floorHeight = 8,
		parapet = 0,
		color = C.ConcreteLight,
		openings = { { side = "S", at = 0, width = 4 } },
		windows = {
			{ side = "N", floors = { 0 }, spacing = 4, width = 3, bottom = 3, top = 6, from = 0, to = 0 },
		},
		lamps = { { x = 0, z = 0, floor = 0, color = C.LampWarm } },
	})
	box(env, W, "WeighPlate", -16, -6, 0, 0.4, -4, 4, C.SteelDark, Enum.Material.Metal)
	WorldKit.sign(
		D,
		env.at(-11, 4, 4.6, "N"),
		"WEIGHBRIDGE",
		Vector2.new(7, 1.4),
		"hazard",
		"Axle loads checked"
	)
end

-- The blasting magazine: a concrete bunker dug into the rim bench, a ramp down from the bench, a
-- steel door and a vault room. The terrain void is in MapLayout.TerrainVoids.
local function buildMagazine(ctx: Ctx)
	local env = ring(ctx, 160)
	local W, D = ctx.W, ctx.D
	local m = WorldKit.model(W, "BlastingMagazine")
	local floorY = -8
	WorldKit.ramp(m, env.pt(0, 0, -14), env.pt(0, floorY, -1), 7, { name = "MagazineRamp", railing = false })
	box(env, m, "RoomFloor", -6.5, 6.5, floorY - 1, floorY, -1, 13, C.ConcreteDark)
	box(env, m, "RoomRoof", -7, 7, -1.2, 0, -1, 13.5, C.Concrete)
	box(env, m, "RoomBack", -7, 7, floorY - 1, 0, 13, 14, C.Concrete)
	for _, sx in { -1, 1 } do
		box(env, m, "RoomWall", sx * 6.5 - 0.5, sx * 6.5 + 0.5, floorY - 1, 0, -1, 14, C.Concrete)
		box(env, m, "RampWall", sx * 4 - 0.5, sx * 4 + 0.5, floorY - 1, 0, -14, -1, C.Concrete)
	end
	box(env, m, "DoorFrame", -4, 4, -1.2, 0, -1.4, -0.4, C.Concrete)
	decor(
		D,
		"SteelDoor",
		Vector3.new(5, 7, 0.4),
		env.at(0, floorY + 3.5, -0.6),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.lamp(env, D, 0, -2, 6, C.LampWarm, 30, false)
	WorldKit.sign(
		D,
		env.at(0, -1.5, -0.9, "S"),
		"MAGAZINE · EXPLOSIVES",
		Vector2.new(7, 1.5),
		"hazard",
		"Authorised blasters only"
	)
	for i = 0, 3 do
		box(
			env,
			m,
			"Crate",
			-5 + (i % 2) * 7,
			-2 + (i % 2) * 7,
			floorY,
			floorY + 2.4,
			8 + math.floor(i / 2) * 3,
			10.4 + math.floor(i / 2) * 3,
			C.Rust,
			Enum.Material.Metal
		)
	end
	zone(ctx, env, "MagazineZone", 0, floorY + 4, 6, 14, 8, 16, "Interior")
end

-- ─── Haul road dressing ─────────────────────────────────────────────────────

local function buildRoadDressing(ctx: Ctx)
	local D = ctx.D
	for i = 1, 30 do
		local t = i / 31
		local x, z, y = MapHeight.pitRoadPoint(t)
		local lx, lz = x - CENTRE_X, z - CENTRE_Z
		local t2 = math.min(1, t + 0.01)
		local x2, z2 = MapHeight.pitRoadPoint(t2)
		local forward = Vector3.new(x2 - x, 0, z2 - z).Unit
		local right = Vector3.new(-forward.Z, 0, forward.X)
		local at = ctx.env.origin * CFrame.new(lx, y - PAD_Y + 0.1, lz)
		decor(
			D,
			"RoadDash",
			Vector3.new(0.6, 0.1, 6),
			CFrame.lookAt(at.Position, at.Position + forward),
			C.Safety
		)
		if i % 3 == 0 then
			for _, side in { -1, 1 } do
				local p = at.Position + right * side * 8.4
				decor(
					D,
					"RoadPost",
					Vector3.new(0.5, 3, 0.5),
					CFrame.new(p + Vector3.new(0, 1.5, 0)),
					C.Signal,
					Enum.Material.Metal
				)
			end
		end
	end
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

local function silhouette(ctx: Ctx)
	local S, at = ctx.S, ctx.env.at
	detail(S, "ToweShell", Vector3.new(32, 100, 32), at(20, -10, 50), YELLOW, Enum.Material.Metal)
	for _, x in { 2.6, 37.4 } do
		for _, z in { 32.6, 67.4 } do
			detail(
				S,
				"StiltShell",
				Vector3.new(2.8, 100, 2.8),
				at(x, -10, z),
				YELLOW_DARK,
				Enum.Material.Metal
			)
			WorldKit.beacon(S, at(x, 40.2, z), RED)
		end
	end
	for i = 0, 8 do
		decor(
			S,
			"Band",
			Vector3.new(32.4, 1.6, 32.4),
			at(20, -52 + i * 12, 50),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	detail(S, "CrusherHouseShell", Vector3.new(24, 12, 22), at(49, 6, 50), YELLOW, Enum.Material.Metal)
	detail(S, "RoofHousing", Vector3.new(10, 4, 10), at(24, 42, 54), C.SteelDark, Enum.Material.Metal)
end

function BasaltCut.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "BasaltCut"),
		W = WorldKit.model(streamed or detailParent, "BasaltCut"),
		D = WorldKit.model(detailParent, "BasaltCut"),
	}
	buildTower(ctx)
	buildCrusherHouse(ctx)
	buildBridge(ctx)
	silhouette(ctx)
	buildPit(ctx)
	buildOffice(ctx)
	buildWorkshop(ctx)
	buildWeighbridge(ctx)
	buildMagazine(ctx)
	buildRoadDressing(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 130 -- billboard height above ground (over the crusher tower)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

-- Rotated-frame points as pad-local points.
local function rp(degrees: number, fx: number, y: number, fz: number): { number }
	local a = math.rad(degrees)
	local yaw = math.pi / 2 - a
	local cx, cz = RING_R * math.cos(a), RING_R * math.sin(a)
	return { cx + fx * math.cos(yaw) + fz * math.sin(yaw), y, cz - fx * math.sin(yaw) + fz * math.cos(yaw) }
end

local function towerStair(): { { number } }
	local points = { { 17, FLOOR, 28 }, { 17, FLOOR, 36.2 } }
	for level = 0, 9 do
		local y0, y1 = FLOOR + level * 10, FLOOR + (level + 1) * 10
		if level % 2 == 0 then
			table.insert(points, { 17, y0, 40 })
			table.insert(points, { 17, y1, 56 })
			table.insert(points, { 17, y1, 60 })
			table.insert(points, { 9, y1, 60 })
			table.insert(points, { 9, y1, 58 })
		else
			table.insert(points, { 9, y0, 56 })
			table.insert(points, { 9, y1, 40 })
			table.insert(points, { 9, y1, 38 })
			table.insert(points, { 17, y1, 38 })
		end
	end
	return points
end

local function bridgeProbe(): { { number } }
	local a, b = Vector3.new(20, 40, 66), Vector3.new(0, 15, 246)
	local points = { { 20, 40, 63 }, { 20, 40, 66 } }
	for i = 1, 4 do
		local p = a:Lerp(b, i / 4.2)
		table.insert(points, { p.X, p.Y, p.Z })
	end
	table.insert(points, { 0, 15, 249 })
	table.insert(points, { 5, 15, 250 })
	table.insert(points, { 29, 0, 250 })
	return points
end

local function roadProbe(): { { number } }
	local points = {}
	for i = 0, 8 do
		local x, z, y = MapHeight.pitRoadPoint(i / 8)
		table.insert(points, { x - CENTRE_X, y - PAD_Y + 1, z - CENTRE_Z })
	end
	return points
end

BasaltCut.probes = {
	{ name = "Haul road, rim to pit floor", points = roadProbe() },
	{ name = "Tower stair, ground floor to the roof", points = towerStair() },
	{
		name = "Roof deck, ring walk to the conveyor and the mast bridge",
		points = {
			{ 9, 40, 40 },
			{ 9, 40, 37 },
			{ 28, 40, 37 },
			{ 28, 40, 62 },
			{ 20, 40, 63.4 },
			{ 20, 40, 68 },
			{ 20, 40, 52 },
			{ 6, 40, 52 },
			{ 0, 40, 52 },
		},
	},
	{
		name = "Deck door at 0 into the crusher house",
		points = {
			{ 28, 0, 50 },
			{ 34, 0, 50 },
			{ 41, 0, 50 },
			{ 45, 0, 50 },
			{ 45, 0, 56 },
			{ 54, 0, 56 },
			{ 54, 0, 63 },
		},
	},
	{
		name = "Deck door at -30 onto the east catwalk",
		points = { { 28, -30, 50 }, { 34, -30, 50 }, { 44, -30, 50 }, { 56, -30, 50 } },
	},
	{
		name = "Conveyor bridge, roof deck to the rim",
		points = bridgeProbe(),
	},
	{
		name = "Site office, door to roof",
		points = {
			rp(50, -8, 0, -9),
			rp(50, -8, 0, -4),
			rp(50, -7, 0, -3.2),
			rp(50, 7, 8, -3.2),
			rp(50, 8.5, 8, -3.2),
			rp(50, 8.5, 8, 3.2),
			rp(50, 7, 8, 3.2),
			rp(50, -7, 16, 3.2),
			rp(50, -8.5, 16, 3.2),
			rp(50, -8.5, 16, 0),
		},
	},
	{
		name = "Workshop through the roller door",
		points = {
			rp(125, 0, 0, -12),
			rp(125, 0, 0, -7.5),
			rp(125, 0, 0, -5.3),
			rp(125, -8, 0, -5.3),
			rp(125, -8, 0, 5.5),
			rp(125, -8, 0, 12),
		},
	},
	{
		name = "Weighbridge hut",
		points = { rp(20, 0, 0, -8), rp(20, 0, 0, -2), rp(20, 0, 0, 1.4) },
	},
	{
		name = "Magazine ramp and vault room",
		points = {
			rp(160, 0, 0, -18),
			rp(160, 0, 0, -14),
			rp(160, 0, -8, -1),
			rp(160, 0, -8, 6),
			rp(160, 0, -8, 11),
		},
	},
	{
		name = "Zipline mast bridge to the roof",
		points = { { 4, 40, 52 }, { 0.5, 40, 52 } },
	},
	{
		name = "Pit floor along the hopper and the tower foot",
		points = { { 17, FLOOR, 5 }, { 17, FLOOR, 20 }, { 17, FLOOR, 29 }, { 70, FLOOR, 29 } },
	},
}

return BasaltCut
