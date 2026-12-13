--[[
	Gannet Point (Medium location, Mid loot)

	The Coast Guard Directorate's forward operations post on the north-east headland (spec:
	docs/specs/map/p9-gannet-point.md). Local frame: origin = pad centre at ground level (world
	y 30), +X east, +Z north. The sea cliff lies east (terrain, from x ~190), the beach 30 below.

	  perimeter wall x -100..100, z -100..100 (6 high), gates W and S, breaches N (x 40) and E (z -40)
	  signal tower x 30..50, z 30..56 (5 floors of 12, lantern room 60..70); command bunker x 28..64,
	  z 0..20 (half buried, roof 6); barracks x -64..-28 (z 30..48 and -34..-16); helipad x -70..-30,
	  z -90..-50; garage x 60..96, z 40..80; cliff stairs and the zipline `GannetPoint.Cliff` east.

	Landmark (persistent): the signal tower with its rotating lamp and radar arm. The lantern deck
	(60, parapet 3) is the high point.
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

local GannetPoint = {}

GannetPoint.Name = "Gannet Point"
GannetPoint.Radius = 170

local CENTRE_X, CENTRE_Z, PAD_Y = 1500, 1850, 30
local NAVY = Color3.fromRGB(46, 70, 100)
local WALL = Color3.fromRGB(172, 170, 160)
local WHITE = Color3.fromRGB(226, 228, 224)
local RED = Color3.fromRGB(255, 52, 40)
local ORANGE = Color3.fromRGB(236, 120, 40)

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

local function ground(x: number, z: number): number
	return MapHeight.heightAt(CENTRE_X + x, CENTRE_Z + z) - PAD_Y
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

local function zone(
	ctx: Ctx,
	name: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	profile: string
)
	LightingZones.makeZone(ctx.D, name, ctx.env.at(x, y, z), Vector3.new(sx, sy, sz), profile)
end

-- A wall along X (z0..z1 thick) or Z with gaps { {a, b, top?} }: gaps are open to `top` (default full).
local function wallRun(
	ctx: Ctx,
	name: string,
	alongX: boolean,
	a0: number,
	a1: number,
	c0: number,
	c1: number,
	height: number,
	gaps: { { number } }
)
	local W, env = ctx.W, ctx.env
	table.sort(gaps, function(p, q)
		return p[1] < q[1]
	end)
	local cursor = a0
	local function piece(from: number, to: number, y0: number, y1: number)
		if to - from < 0.05 then
			return
		end
		if alongX then
			box(env, W, name, from, to, y0, y1, c0, c1, WALL)
		else
			box(env, W, name, c0, c1, y0, y1, from, to, WALL)
		end
	end
	for _, g in gaps do
		piece(cursor, g[1], 0, height)
		if g[3] then
			piece(g[1], g[2], 0, g[3]) -- rubble breach: a low pile
		end
		cursor = g[2]
	end
	piece(cursor, a1, 0, height)
end

-- ─── Perimeter wall and breaches ────────────────────────────────────────────

local function buildWall(ctx: Ctx)
	local env, D = ctx.env, ctx.D
	local at = env.at
	wallRun(ctx, "WallS", true, -102, 102, -102, -100, 6, { { -6, 6 } })
	wallRun(ctx, "WallN", true, -102, 102, 100, 102, 6, { { 33, 47, 2.4 } })
	wallRun(ctx, "WallW", false, -100, 100, -102, -100, 6, { { -6, 6 } })
	wallRun(ctx, "WallE", false, -100, 100, 100, 102, 6, { { -47, -33, 2.4 } })
	-- Rubble at the breaches (paint) and gate lamps.
	for i = 0, 5 do
		decor(
			D,
			"Rubble",
			Vector3.new(3 + i % 3, 1.4, 2.6),
			at(33 + i * 2.6, 2.6, 101) * CFrame.Angles(0, i, i * 0.3),
			WALL,
			Enum.Material.Slate
		)
		decor(
			D,
			"Rubble",
			Vector3.new(2.6, 1.4, 3 + i % 3),
			at(101, 2.6, -47 + i * 2.6) * CFrame.Angles(i * 0.3, i, 0),
			WALL,
			Enum.Material.Slate
		)
	end
	for _, p in { { -100, 8 }, { 8, -100 } } do
		WorldKit.floodMast(ctx.W, at(p[1], 0, p[2]), 14, C.SteelDark)
	end
	WorldKit.sign(
		D,
		at(-97.6, 5, 8.4, "E"),
		"GANNET POINT · COAST GUARD",
		Vector2.new(9, 1.8),
		"authority",
		"Forward operations post"
	)
	WorldKit.sign(
		D,
		at(9, 5, -99.4, "S"),
		"SOUTH GATE · SIGN IN",
		Vector2.new(8, 1.8),
		"hazard",
		"All vessels and vehicles"
	)
end

-- ─── Signal tower ───────────────────────────────────────────────────────────

local function buildTower(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at = env.at
	local lane1, lane2 = 35, 45
	local ramps = {}
	for _, r in Structures.switchback(34, 17, lane1, lane2, 5) do
		table.insert(
			ramps,
			{ a = { r.a[2], r.a[1] }, b = { r.b[2], r.b[1] }, width = r.width, level = r.level }
		)
	end
	local lamps = {}
	for f = 0, 4 do
		table.insert(lamps, { x = 40, z = 43, floor = f, color = C.LampCool })
	end
	Structures.building(env, {
		parent = W,
		name = "SignalTower",
		x0 = 30,
		x1 = 50,
		z0 = 30,
		z1 = 56,
		floors = 5,
		floorHeight = 12,
		parapet = 3,
		parapetGaps = { N = { { 0, 6 } } },
		color = WALL,
		roofColor = C.ConcreteDark,
		jointSpacing = 10,
		openings = {
			{ side = "S", at = lane1, width = 6, bottom = 0, top = 8 },
			{ side = "S", at = lane2, floor = 1, width = 5, bottom = 0, top = 8 },
		},
		windows = {
			{
				side = "E",
				floors = { 0, 1, 2, 3, 4 },
				spacing = 8,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 36,
				to = 50,
			},
			{
				side = "W",
				floors = { 0, 1, 2, 3, 4 },
				spacing = 8,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 36,
				to = 50,
			},
			{
				side = "N",
				floors = { 0, 1, 2, 3, 4 },
				spacing = 8,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 34,
				to = 46,
			},
		},
		ramps = ramps,
		noNosing = true,
		lamps = lamps,
	})
	-- Lantern room on the roof (60..70), glass walls, and the rotating lamp and radar arm.
	local lantern = WorldKit.model(W, "LanternRoom")
	box(env, lantern, "LanternFloor", 40, 46, 60, 61, 40, 46, C.ConcreteDark)
	for _, p in { { 40, 40 }, { 45, 40 }, { 40, 45 }, { 45, 45 } } do
		box(
			env,
			lantern,
			"LanternPost",
			p[1],
			p[1] + 1,
			61,
			68,
			p[2],
			p[2] + 1,
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	local glass =
		box(env, lantern, "LanternGlass", 40.9, 45.1, 62, 67, 40.9, 45.1, C.Glass, Enum.Material.Glass)
	glass.Transparency = 0.6
	glass.CanCollide = false
	box(env, lantern, "LanternRoof", 39.6, 46.4, 68, 69, 39.6, 46.4, C.SteelDark, Enum.Material.Metal)
	local spin = WorldKit.model(D, "LampSpin")
	spin:SetAttribute("Axis", Vector3.new(0, 1, 0))
	spin:SetAttribute("Speed", 1.2)
	spin:AddTag("DriftlineSpin")
	local lamp = detail(
		spin,
		"LampHead",
		Vector3.new(2.4, 1.6, 2.4),
		at(43, 64.5, 43),
		Color3.fromRGB(255, 244, 200),
		Enum.Material.Neon
	)
	detail(spin, "LampShade", Vector3.new(4.6, 0.3, 1), at(43, 64.5, 43.9), C.SteelDark, Enum.Material.Metal)
	spin.PrimaryPart = lamp
	local radar = WorldKit.model(D, "RadarSpin")
	radar:SetAttribute("Axis", Vector3.new(0, 1, 0))
	radar:SetAttribute("Speed", 0.6)
	radar:AddTag("DriftlineSpin")
	local hub =
		detail(radar, "RadarHub", Vector3.new(0.8, 4, 0.8), at(43, 71, 43), C.SteelDark, Enum.Material.Metal)
	detail(radar, "RadarArm", Vector3.new(8, 0.5, 1.2), at(43, 73, 43), C.Galvanized, Enum.Material.Metal)
	radar.PrimaryPart = hub
	WorldKit.beacon(D, at(43, 69.2, 40.3), RED)
	-- Persistent silhouette: the tower shaft and lantern.
	local sil = WorldKit.model(S, "SignalTower")
	detail(sil, "Shaft", Vector3.new(20.6, 60, 26.6), at(40, 30, 43), WALL, Enum.Material.Concrete)
	for i = 0, 4 do
		decor(
			sil,
			"Band",
			Vector3.new(20.8, 1, 26.8),
			at(40, 6 + i * 12, 43),
			if i % 2 == 0 then NAVY else WHITE,
			Enum.Material.Concrete
		)
	end
	detail(sil, "LanternShell", Vector3.new(7, 8, 7), at(43, 65, 43), C.Glass, Enum.Material.Glass).Transparency =
		0.5
	-- Vertical zipline GannetPoint.Tower on the north face.
	local mast = WorldKit.model(W, "TowerMast")
	part(mast, "Column", Vector3.new(1.2, 62, 1.2), at(40, 31, 61.8), C.SteelDark, Enum.Material.Metal)
	Structures.catwalk(env, mast, { x0 = 37, x1 = 43, z0 = 56, z1 = 61.8 }, 60, { "W", "E" }, C.SteelDark)
	Structures.zipAnchors(env, mast, "GannetPoint.Tower", env.pt(40, 1.2, 60.6), env.pt(40, 63.4, 60.6))
	zone(ctx, "TowerZone", 40, 30, 43, 20, 60, 26, "Interior")
	-- Storm shutters, half closed, on the lower windows.
	for i = 0, 3 do
		decor(D, "Shutter", Vector3.new(0.2, 2, 3.2), at(50.2, 5, 37 + i * 8), NAVY)
	end
end

-- ─── Command bunker ─────────────────────────────────────────────────────────

local function buildBunker(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "CommandBunker",
		x0 = 28,
		x1 = 64,
		z0 = 0,
		z1 = 20,
		floors = 1,
		floorHeight = 12,
		baseY = -6,
		parapet = 0,
		color = C.ConcreteDark,
		roofColor = C.Concrete,
		openings = {
			{ side = "W", at = 10, width = 6, bottom = 0, top = 8 },
			{ side = "E", at = 10, width = 6, bottom = 0, top = 8 },
		},
		lamps = {
			{ x = 34, z = 10, floor = 0, color = C.LampWarm },
			{ x = 46, z = 10, floor = 0, color = C.LampCool },
			{ x = 58, z = 10, floor = 0, color = C.LampWarm },
		},
	})
	-- Interior walls with doors into the ops room.
	for _, x in { 40, 52 } do
		box(env, W, "BunkerWall", x, x + 0.8, -6, 6, 1, 7, C.ConcreteDark)
		box(env, W, "BunkerWall", x, x + 0.8, -6, 6, 13, 19, C.ConcreteDark)
		box(env, W, "BunkerLintel", x, x + 0.8, 2, 6, 7, 13, C.ConcreteDark)
	end
	-- Ramps down at both ends (21 degrees) and the roof ramp on the south side.
	WorldKit.ramp(W, env.pt(11, 0, 10), env.pt(28, -6, 10), 6, { name = "BunkerRampW", noNosing = true })
	WorldKit.ramp(W, env.pt(81, 0, 10), env.pt(64, -6, 10), 6, { name = "BunkerRampE", noNosing = true })
	WorldKit.ramp(
		W,
		env.pt(28, 0, -2.5),
		env.pt(45, 6, -2.5),
		5,
		{ name = "BunkerRoofRamp", noNosing = true, railing = false }
	)
	-- Sandbags on the roof, the ops room map table and screens.
	for _, x in { 32, 38, 56, 62 } do
		box(
			env,
			W,
			"Sandbags",
			x - 2,
			x + 2,
			6,
			7.4,
			4,
			6,
			Color3.fromRGB(176, 160, 118),
			Enum.Material.Fabric
		)
	end
	box(env, W, "MapTable", 43, 49, -6, -2.8, 14, 18, C.SteelDark, Enum.Material.Metal)
	WorldKit.screen(D, at(46, -1.5, 19.4, "S"), Vector2.new(8, 3.4), "RESCUE SECTORS", C.AuthorityTeal)
	WorldKit.screen(D, at(41, -2, 19.4, "S"), Vector2.new(3, 2), "TIDE", C.Signal)
	for i = 0, 1 do
		box(env, W, "Locker", 29.5, 31.5, -6, -2, 3 + i * 2.6, 5 + i * 2.6, C.Steel, Enum.Material.Metal)
	end
	WorldKit.sign(D, at(24, -1, 9.5, "E"), "COMMAND · AUTHORISED", Vector2.new(6, 1.4), "hazard")
	zone(ctx, "BunkerZone", 46, 0, 10, 38, 12, 22, "ControlRoom")
	-- Footbridge from the bunker roof to the tower's floor 1.
	WorldKit.ramp(W, env.pt(45, 6, 20), env.pt(45, 12, 30.4), 4, { name = "Footbridge", noNosing = true })
end

-- ─── Barracks, helipad, garage ──────────────────────────────────────────────

local function buildBarracks(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	for i, z0 in { 30, -34 } do
		local z1 = z0 + 18
		local zc = z0 + 9
		Structures.building(env, {
			parent = W,
			name = "Barracks" .. i,
			x0 = -64,
			x1 = -28,
			z0 = z0,
			z1 = z1,
			floors = 1,
			floorHeight = 12,
			parapet = 3,
			parapetGaps = { W = { { 0, 5 } } },
			color = WALL,
			roofColor = C.ConcreteDark,
			openings = { { side = "S", at = -52, width = 5 }, { side = "N", at = -36, width = 5 } },
			windows = {
				{
					side = "S",
					floors = { 0 },
					spacing = 8,
					width = 3,
					bottom = 3.5,
					top = 8,
					from = -44,
					to = -32,
				},
				{
					side = "N",
					floors = { 0 },
					spacing = 8,
					width = 3,
					bottom = 3.5,
					top = 8,
					from = -60,
					to = -44,
				},
			},
			lamps = {
				{ x = -52, z = zc, floor = 0, color = C.LampWarm },
				{ x = -38, z = zc, floor = 0, color = C.LampWarm },
			},
		})
		for _, k in { 0, 2, 3 } do
			box(
				env,
				W,
				"Bunks",
				-61 + k * 8,
				-57 + k * 8,
				0,
				2.6,
				z0 + 2 + (i % 2) * 11,
				z0 + 4.2 + (i % 2) * 11,
				C.SteelDark,
				Enum.Material.Metal
			)
		end
		box(env, W, "Lockers", -63, -61, 0, 5, zc - 3, zc + 3, C.Steel, Enum.Material.Metal)
		WorldKit.ramp(
			W,
			env.pt(-85, 0, zc),
			env.pt(-64.5, 12, zc),
			5,
			{ name = "RoofRamp" .. i, noNosing = true }
		)
		zone(ctx, "BarracksZone" .. i, -46, 6, zc, 36, 12, 18, "Interior")
	end
	WorldKit.sign(D, env.at(-46, 9, 29.4, "S"), "BARRACKS 1", Vector2.new(6, 1.4), "authority")
	WorldKit.sign(D, env.at(-46, 9, -34.6, "S"), "BARRACKS 2", Vector2.new(6, 1.4), "authority")
end

local function buildHelipad(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	box(env, W, "HelipadSlab", -70, -30, 0, 0.3, -90, -50, C.ConcreteDark)
	decor(
		D,
		"HelipadRing",
		Vector3.new(24, 0.08, 24),
		at(-50, 0.34, -70),
		WHITE,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	).CFrame = at(
		-50,
		0.34,
		-70
	) * CFrame.Angles(0, 0, math.pi / 2)
	decor(D, "HelipadH", Vector3.new(2, 0.08, 12), at(-50, 0.4, -70), WHITE)
	decor(D, "HelipadH", Vector3.new(8, 0.08, 2), at(-50, 0.4, -70), WHITE)
	for i = 0, 11 do
		local a = i * math.pi / 6
		decor(
			D,
			"HelipadLight",
			Vector3.new(0.8, 0.3, 0.8),
			at(-50 + 18 * math.cos(a), 0.4, -70 + 18 * math.sin(a)),
			ORANGE,
			Enum.Material.Neon
		)
	end
	-- A parked utility vehicle.
	box(env, W, "Utility", -38, -32, 0.8, 4.6, -62, -52, NAVY, Enum.Material.Metal)
	box(env, W, "UtilityCab", -37.6, -32.4, 4.6, 7, -55, -52, C.Glass, Enum.Material.Metal)
	-- Rescue boat on a trailer.
	box(env, W, "Trailer", 14, 20, 0.6, 1.6, -80, -64, C.SteelDark, Enum.Material.Metal)
	box(env, W, "BoatHull", 14.4, 19.6, 1.6, 4, -79, -65, ORANGE, Enum.Material.Metal)
	WorldKit.sign(D, at(-50, 3, -90.4, "S"), "HELIPAD · KEEP CLEAR", Vector2.new(8, 1.6), "hazard")
end

local function buildGarage(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	Structures.building(env, {
		parent = W,
		name = "Garage",
		x0 = 60,
		x1 = 96,
		z0 = 40,
		z1 = 80,
		floors = 1,
		floorHeight = 14,
		parapet = 0,
		color = Color3.fromRGB(150, 156, 162),
		material = Enum.Material.Metal,
		jointSpacing = 12,
		openings = {
			{ side = "S", at = 70, width = 10, bottom = 0, top = 11 },
			{ side = "S", at = 86, width = 10, bottom = 0, top = 11 },
			{ side = "W", at = 60, width = 5 },
		},
		lamps = {
			{ x = 70, z = 60, floor = 0, color = C.LampWarm },
			{ x = 86, z = 60, floor = 0, color = C.LampWarm },
		},
	})
	-- Mezzanine at 7 on the east half, reached by a ramp from the floor.
	Structures.slab(
		env,
		W,
		"Mezzanine",
		{ x0 = 80, x1 = 95, z0 = 54, z1 = 79 },
		7,
		0.8,
		nil,
		C.SteelDark,
		Enum.Material.Metal
	)
	WorldKit.ramp(W, env.pt(67, 0, 66), env.pt(80, 7, 66), 5, { name = "MezzanineRamp", noNosing = true })
	SciFiKit.railing(W, env.pt(80, 7, 54), env.pt(80, 7, 63), 3.2)
	SciFiKit.railing(W, env.pt(80, 7, 69), env.pt(80, 7, 79), 3.2)
	box(env, W, "GarageTruck", 61.6, 66.6, 0.8, 5, 44, 54, NAVY, Enum.Material.Metal)
	WorldKit.sign(D, env.at(78, 11, 39.4, "S"), "GARAGE · VEHICLES", Vector2.new(8, 1.6), "authority")
	zone(ctx, "GarageZone", 78, 7, 60, 36, 14, 40, "Interior")
end

-- ─── Cliff path and zipline ─────────────────────────────────────────────────

local function buildCliff(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	-- Cliff path: one 30 degree flight from the cliff edge down to the beach along z -40.
	local stairTop = ground(190, -40) + 0.3
	local stairBottom = stairTop - 30
	WorldKit.ramp(
		W,
		env.pt(190, stairTop, -40),
		env.pt(242, stairBottom, -40),
		5,
		{ name = "CliffStair", noNosing = true }
	)
	box(env, W, "BeachLanding", 242, 252, stairBottom - 0.6, stairBottom, -43, -37, C.ConcreteDark)
	WorldKit.ramp(
		W,
		env.pt(176, stairTop, -40),
		env.pt(190, stairTop, -40),
		5,
		{ name = "CliffApproach", noNosing = true }
	)
	GannetPoint.stairEnd = Vector3.new(252, stairBottom, -40)
	-- Zipline GannetPoint.Cliff: clifftop mast to a beach mast.
	local top = Vector3.new(184, ground(184, -90), -90)
	local bottom = Vector3.new(256, ground(256, -90), -90)
	local mast = WorldKit.model(W, "CliffMasts")
	part(
		mast,
		"TopMast",
		Vector3.new(1.2, 10, 1.2),
		env.at(185.4, top.Y + 5, -90),
		C.SteelDark,
		Enum.Material.Metal
	)
	part(
		mast,
		"BeachMast",
		Vector3.new(1.2, 10, 1.2),
		env.at(257.4, bottom.Y + 5, -90),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.zipAnchors(
		env,
		mast,
		"GannetPoint.Cliff",
		env.pt(256.2, bottom.Y + 8, -90),
		env.pt(184.2, top.Y + 8, -90)
	)
	WorldKit.sign(
		D,
		env.at(176, 5, -37, "E"),
		"CLIFF PATH · BEACH ACCESS",
		Vector2.new(8, 1.6),
		"hazard",
		"Tide tables at the sign-in board"
	)
end

local function buildStory(ctx: Ctx)
	local env, D = ctx.env, ctx.D
	-- Sign-in board by the south gate with names crossed out.
	box(env, ctx.W, "BoardPost", -8, -7.5, 0, 6, -96, -95.5, C.SteelDark, Enum.Material.Metal)
	box(env, ctx.W, "BoardPost", -3, -2.5, 0, 6, -96, -95.5, C.SteelDark, Enum.Material.Metal)
	WorldKit.screen(D, env.at(-5, 4.6, -95.2, "S"), Vector2.new(5, 2.8), "SIGN IN / OUT", C.AuthorityTeal)
	for i = 0, 5 do
		decor(D, "CrossedName", Vector3.new(3.6, 0.1, 0.1), env.at(-5, 5.6 - i * 0.45, -95.1), C.Warning)
	end
	for _, p in { { -10, 10 }, { 10, 90 }, { -90, 90 }, { 90, -90 } } do
		WorldKit.floodMast(ctx.W, env.at(p[1], 0, p[2]), 14, C.SteelDark)
	end
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function GannetPoint.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "GannetPoint"),
		W = WorldKit.model(streamed or detailParent, "GannetPoint"),
		D = WorldKit.model(detailParent, "GannetPoint"),
	}
	buildWall(ctx)
	buildTower(ctx)
	buildBunker(ctx)
	buildBarracks(ctx)
	buildHelipad(ctx)
	buildGarage(ctx)
	buildCliff(ctx)
	buildStory(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 95 -- billboard height above ground (over the signal tower)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

local function towerStair(): { { number } }
	local points = { { 35, 0, 26 }, { 35, 0, 31.6 } }
	for level = 0, 4 do
		local y0, y1 = level * 12, (level + 1) * 12
		if level % 2 == 0 then
			table.insert(points, { 35, y0, 34 })
			table.insert(points, { 35, y1, 51 })
			table.insert(points, { 35, y1, 53.4 })
			table.insert(points, { 45, y1, 53.4 })
		else
			table.insert(points, { 45, y0, 51 })
			table.insert(points, { 45, y1, 34 })
			table.insert(points, { 45, y1, 32.2 })
			table.insert(points, { 35, y1, 32.2 })
		end
	end
	return points
end

GannetPoint.probes = {
	{
		name = "South gate through the compound",
		points = { { 0, 0, -112 }, { 0, 0, -96 }, { 0, 0, -60 }, { 0, 0, 0 } },
	},
	{ name = "West gate", points = { { -112, 0, 0 }, { -96, 0, 0 }, { -76, 0, 0 } } },
	{ name = "North breach", points = { { 40, 0, 112 }, { 40, 2.4, 101 }, { 40, 0, 88 } } },
	{
		name = "East breach to the cliff stairs",
		points = {
			{ 84, 0, -40 },
			{ 101, 2.4, -40 },
			{ 112, 0, -40 },
			{ 176, ground(176, -40) + 0.3, -40 },
			{ 190, ground(190, -40) + 0.3, -40 },
			{ 242, ground(190, -40) - 29.7, -40 },
			{ 250, ground(190, -40) - 29.7, -40 },
		},
	},
	{ name = "Signal tower, ground door to the lantern deck", points = towerStair() },
	{
		name = "Tower roof ring and the zipline bridge",
		points = { { 35, 60, 53.4 }, { 45, 60, 53.4 }, { 40, 60, 53.4 }, { 40, 60, 59 } },
	},
	{
		name = "Bunker west ramp and ops room",
		points = {
			{ 8, 0, 10 },
			{ 11, 0, 10 },
			{ 28, -6, 10 },
			{ 34, -6, 10 },
			{ 46, -6, 10 },
			{ 58, -6, 10 },
			{ 64, -6, 10 },
			{ 81, 0, 10 },
		},
	},
	{
		name = "Bunker roof ramp, footbridge to the tower",
		points = {
			{ 26, 0, -2.5 },
			{ 28, 0, -2.5 },
			{ 45, 6, -2.5 },
			{ 45, 6, 8 },
			{ 45, 6, 20 },
			{ 45, 12, 30.4 },
			{ 45, 12, 33 },
		},
	},
	{ name = "Barracks 1 door", points = { { -52, 0, 24 }, { -52, 0, 32 }, { -52, 0, 40 } } },
	{
		name = "Barracks roof ramp",
		points = { { -90, 0, 39 }, { -85, 0, 39 }, { -64.5, 12, 39 }, { -60, 12, 39 } },
	},
	{ name = "Barracks 2 door", points = { { -52, 0, -40 }, { -52, 0, -32 }, { -52, 0, -25 } } },
	{
		name = "Garage roller door and mezzanine ramp",
		points = {
			{ 70, 0, 32 },
			{ 70, 0, 41 },
			{ 70, 0, 56 },
			{ 64, 0, 56 },
			{ 64, 0, 66 },
			{ 67, 0, 66 },
			{ 80, 7, 66 },
			{ 88, 7, 66 },
		},
	},
	{ name = "Helipad", points = { { -80, 0, -70 }, { -50, 0, -70 }, { -34, 0, -70 } } },
}

return GannetPoint
