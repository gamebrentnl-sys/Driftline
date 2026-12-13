--[[
	Gale Row (Minor location, Low loot)

	Corvane Power wind farm service yard on the rolling plateau (spec: docs/specs/map/p12-gale-row.md).
	Local frame: origin = pad centre at ground level (world y 24), +X east, +Z north.

	The freight rail line passes through the centre. RailPath.Halts drops its deck to grade here
	(ramping up over ~200 studs on each side), so the halt is a true at-grade stop: the east leg
	runs along (0.883, -0.470) from the centre; platform, shelter and signal sit on its north side.

	  service building x 30..62, z 16..40 (2 floors of 12, roof 24 with parapet 3)
	  blade yard z 58..104 (three 55 long spare blades, a nacelle on a transport frame)
	  four turbines at (-100, 60), (95, 70), (-110, -5), (110, -30): 110 tower, 40 radius rotor
	  rail halt (east leg), substation kiosk x 72..82, z 14..26
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local Structures = require(script.Parent.Structures)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor

local GaleRow = {}

GaleRow.Name = "Gale Row"
GaleRow.Radius = 150

local WHITE = Color3.fromRGB(226, 228, 224)
local RED = Color3.fromRGB(255, 52, 40)
local CORVANE = Color3.fromRGB(220, 130, 40)
local BLADE = Color3.fromRGB(214, 218, 216)
local YAW = math.atan2(0.470, 0.883) -- rail east leg frame: local +X along the line, +Z to its north side
local COS, SIN = math.cos(YAW), math.sin(YAW)

local TURBINES = {
	{ x = -100, z = 60, door = "E" },
	{ x = 95, z = 70, door = "W" },
	{ x = -110, z = -5, door = "E" },
	{ x = 110, z = -30, door = "W" },
}

type Ctx = {
	env: Structures.Env,
	rail: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

-- A point in the rail frame as a pad-frame point (for probes).
local function rp(fx: number, fy: number, fz: number): { number }
	return { fx * COS + fz * SIN, fy, -fx * SIN + fz * COS }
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

-- ─── Service building ───────────────────────────────────────────────────────

local function buildService(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "ServiceBuilding",
		x0 = 30,
		x1 = 62,
		z0 = 16,
		z1 = 40,
		floors = 2,
		floorHeight = 12,
		parapet = 3,
		parapetGaps = { S = { { 13.5, 5 } }, N = { { 0, 6 } } },
		color = Color3.fromRGB(190, 192, 188),
		roofColor = C.ConcreteDark,
		jointSpacing = 11,
		openings = {
			{ side = "S", at = 46, width = 5, bottom = 0, top = 8 },
			{ side = "W", at = 28, width = 5, bottom = 0, top = 8 },
			{ side = "E", at = 28, width = 5, bottom = 0, top = 8 },
		},
		windows = {
			{
				side = "S",
				floors = { 0, 1 },
				spacing = 9,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 34,
				to = 58,
			},
			{
				side = "N",
				floors = { 0, 1 },
				spacing = 9,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 34,
				to = 58,
			},
		},
		ramps = Structures.switchback(34, 18, 24, 33, 2),
		noNosing = true,
		lamps = {
			{ x = 40, z = 28, floor = 0, color = C.LampCool },
			{ x = 56, z = 28, floor = 0, color = C.LampCool },
			{ x = 40, z = 28, floor = 1, color = C.LampWarm },
			{ x = 56, z = 28, floor = 1, color = C.LampWarm },
		},
	})
	-- Control room desks (floor 1) and stores shelving (floor 0).
	for i = 0, 1 do
		box(env, W, "Desk", 55.5, 60, 12, 14.6, 20 + i * 8, 22.4 + i * 8, C.SteelDark, Enum.Material.Metal)
	end
	box(env, W, "StoreShelf", 55, 61, 0, 6, 36.5, 38.5, C.Steel, Enum.Material.Metal)
	box(env, W, "StoreShelf", 55, 61, 0, 6, 17.5, 19.5, C.Steel, Enum.Material.Metal)
	-- Exterior ramp along the south face to the roof, landing at the parapet gap.
	WorldKit.ramp(W, env.pt(22, 0, 12.5), env.pt(58, 24, 12.5), 5, { name = "RoofRamp", noNosing = true })
	box(env, W, "RoofLanding", 58, 62.5, 23.2, 24, 10, 16, C.ConcreteDark)
	-- Vertical zipline GaleRow.Service on the north face.
	local mast = WorldKit.model(W, "ServiceMast")
	part(mast, "Column", Vector3.new(1.2, 28, 1.2), at(46, 14, 43.2), C.SteelDark, Enum.Material.Metal)
	Structures.catwalk(env, mast, { x0 = 43, x1 = 49, z0 = 40, z1 = 43.2 }, 24, { "W", "E" }, C.SteelDark)
	Structures.zipAnchors(env, mast, "GaleRow.Service", env.pt(46, 1.2, 42), env.pt(46, 27.4, 42))
	-- Storytelling: wind speed board with the cut-out warning, Corvane van with its doors open.
	WorldKit.screen(D, at(46, 9, 15.6, "S"), Vector2.new(9, 3.6), "WIND 38 m/s · CUT-OUT", C.Signal)
	WorldKit.sign(D, at(62.3, 8, 34, "E"), "CORVANE WIND · SERVICE", Vector2.new(7, 1.6), "authority")
	box(env, W, "VanBody", 8, 14, 0.8, 5, 44, 56, WHITE, Enum.Material.Metal)
	box(env, W, "VanCab", 8, 14, 0.8, 5, 56, 59, CORVANE, Enum.Material.Metal)
	decor(
		D,
		"VanDoorOpen",
		Vector3.new(0.3, 4, 3),
		at(15.5, 3, 56) * CFrame.Angles(0, 1.0, 0),
		WHITE,
		Enum.Material.Metal
	)
	decor(
		D,
		"VanDoorOpen",
		Vector3.new(0.3, 4, 3),
		at(15.5, 3, 44) * CFrame.Angles(0, -1.0, 0),
		WHITE,
		Enum.Material.Metal
	)
	LightingZones.makeZone(D, "ServiceZone", at(46, 12, 28), Vector3.new(30, 24, 22), "Interior")
end

-- ─── Blade yard ─────────────────────────────────────────────────────────────

local function buildBladeYard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	for i, b in { { -20, 60 }, { -10, 80 }, { 0, 100 } } do
		local x0, z = b[1], b[2]
		local m = WorldKit.model(W, "SpareBlade" .. i)
		-- Root block (6 high) tapering to the tip (4), on two cradle stands.
		box(env, m, "BladeRoot", x0, x0 + 14, 3, 9, z - 3, z + 3, BLADE, Enum.Material.SmoothPlastic)
		box(
			env,
			m,
			"BladeMid",
			x0 + 14,
			x0 + 36,
			3.2,
			8,
			z - 2.4,
			z + 2.4,
			BLADE,
			Enum.Material.SmoothPlastic
		)
		box(
			env,
			m,
			"BladeTip",
			x0 + 36,
			x0 + 55,
			3.4,
			7,
			z - 1.6,
			z + 1.6,
			BLADE,
			Enum.Material.SmoothPlastic
		)
		for _, sx in { 8, 38 } do
			box(
				env,
				m,
				"Cradle",
				sx + x0 - 2,
				sx + x0 + 2,
				0,
				3,
				z - 4,
				z + 4,
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	-- Storm damaged blade tagged for return.
	for i = 0, 3 do
		decor(
			D,
			"StormCrack",
			Vector3.new(0.2, 0.2, 5),
			env.at(-6 + i * 4, 8.1, 80.2) * CFrame.Angles(0, 0, 0.3 * i),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	WorldKit.sign(
		D,
		env.at(-12, 5, 76.6, "S"),
		"DAMAGED · RETURN TO MANUFACTURER",
		Vector2.new(7, 1.5),
		"hazard",
		"Storm cell 14"
	)
	-- Nacelle on a transport frame (top at 8): climb via crates.
	box(env, W, "TransportFrame", 60, 78, 0, 2, 88, 98, C.SteelDark, Enum.Material.Metal)
	box(env, W, "Nacelle", 60, 78, 2, 8, 89, 97, CORVANE, Enum.Material.Metal)
	box(env, W, "CrateLow", 56, 59.6, 0, 3.6, 92, 95.6, Color3.fromRGB(150, 118, 76), Enum.Material.Wood)
	box(env, W, "CrateHigh", 59.6, 62, 3.6, 7.2, 88.2, 92, Color3.fromRGB(140, 108, 70), Enum.Material.Wood)
	WorldKit.floodMast(W, env.at(84, 0, 104), 14, C.SteelDark)
end

-- ─── Turbines ───────────────────────────────────────────────────────────────

local function buildTurbine(ctx: Ctx, index: number)
	local env, S, W, D = ctx.env, ctx.S, ctx.W, ctx.D
	local t = TURBINES[index]
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "TurbineRoom" .. index,
		x0 = t.x - 6,
		x1 = t.x + 6,
		z0 = t.z - 6,
		z1 = t.z + 6,
		floors = 1,
		floorHeight = 8,
		parapet = 0,
		color = Color3.fromRGB(196, 198, 194),
		roofColor = C.ConcreteDark,
		openings = { { side = t.door, at = t.z, width = 4.5, bottom = 0, top = 7 } },
		lamps = { { x = t.x, z = t.z, floor = 0, color = C.LampCool } },
		noNosing = true,
	})
	box(env, W, "Switchgear", t.x - 4.6, t.x - 1.6, 0, 5, t.z + 3.4, t.z + 5.2, C.Steel, Enum.Material.Metal)
	-- Tower in four tapering sections from the room roof (8) to 112, nacelle and hub on top.
	local radius = { 4.2, 3.6, 3.1, 2.6 }
	for i = 1, 4 do
		local y0 = 8 + (i - 1) * 26
		part(
			S,
			"TowerSection",
			Vector3.new(26, radius[i] * 2, radius[i] * 2),
			at(t.x, y0 + 13, t.z) * CFrame.Angles(0, 0, math.pi / 2),
			if i % 2 == 1 then WHITE else Color3.fromRGB(210, 214, 212),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
	end
	local top = CFrame.new(at(t.x, 113, t.z).Position) * CFrame.Angles(0, math.rad(35), 0)
	local nacelle = part(
		S,
		"Nacelle",
		Vector3.new(7, 7, 18),
		top * CFrame.new(0, 0, -3),
		WHITE,
		Enum.Material.SmoothPlastic
	)
	nacelle.Name = "Nacelle"
	detail(S, "Nose", Vector3.new(6, 6, 4), top * CFrame.new(0, 0, 8), WHITE, Enum.Material.SmoothPlastic)
	local rotor = WorldKit.rotor(D, top * CFrame.new(0, 0, 11), 80, 3, 0.7 + index * 0.05, BLADE)
	rotor.Name = "TurbineRotor" .. index
	WorldKit.beacon(D, CFrame.new(top.Position + Vector3.new(0, 4.4, -8)), RED)
	WorldKit.sign(
		D,
		at(t.x + (if t.door == "E" then 6.3 else -6.3), 6, t.z + 5, t.door),
		"TURBINE " .. index .. " · KEEP OUT",
		Vector2.new(4, 1.2),
		"hazard"
	)
end

-- ─── Rail halt, kiosk ───────────────────────────────────────────────────────

local function buildHalt(ctx: Ctx)
	local rail, W, D = ctx.rail, ctx.W, ctx.D
	-- Platform on the north side of the line (rail frame: x along the line, z toward the north).
	box(rail, W, "Platform", 8, 46, 0, 1, 7.6, 12.6, C.ConcreteLight, Enum.Material.Concrete)
	WorldKit.ramp(
		W,
		rail.pt(54, 0, 10.1),
		rail.pt(46, 1, 10.1),
		4,
		{ name = "PlatformRampE", noNosing = true, railing = false }
	)
	WorldKit.ramp(
		W,
		rail.pt(0, 0, 10.1),
		rail.pt(8, 1, 10.1),
		4,
		{ name = "PlatformRampW", noNosing = true, railing = false }
	)
	-- Shelter, bench, timetable and the signal.
	for _, x in { 16, 30 } do
		for _, z in { 8.4, 12 } do
			part(
				W,
				"ShelterPost",
				Vector3.new(0.5, 5, 0.5),
				rail.at(x, 3.5, z),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	box(rail, W, "ShelterRoof", 15, 31, 7.6, 8.1, 7.8, 12.6, C.ConcreteDark, Enum.Material.Metal)
	box(rail, W, "Bench", 20, 26, 1, 2.2, 11.2, 12.2, Color3.fromRGB(120, 84, 56), Enum.Material.Wood)
	WorldKit.sign(
		D,
		rail.at(23, 4, 12.9, "N"),
		"GALE ROW HALT",
		Vector2.new(5, 1.4),
		"authority",
		"Freight only · no passengers"
	)
	part(W, "SignalMast", Vector3.new(0.6, 9, 0.6), rail.at(50, 4.5, 6.6), C.SteelDark, Enum.Material.Metal)
	detail(D, "SignalHead", Vector3.new(1.4, 2.8, 1), rail.at(50, 9.4, 6.6), C.SteelDark, Enum.Material.Metal)
	detail(D, "SignalRed", Vector3.new(0.8, 0.8, 0.3), rail.at(50, 10.2, 6.0), RED, Enum.Material.Neon)
	detail(
		D,
		"SignalAmber",
		Vector3.new(0.8, 0.8, 0.3),
		rail.at(50, 9.2, 6.0),
		Color3.fromRGB(255, 180, 40),
		Enum.Material.SmoothPlastic
	)
end

local function buildKiosk(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	-- Fenced transformer, 10 x 12, gap on the west side.
	for _, f in
		{
			{ 72, 82, 14, 14.4 },
			{ 72, 82, 26, 26.4 },
		}
	do
		local fence = box(env, W, "KioskFence", f[1], f[2], 0, 3.6, f[3], f[4], C.Steel, Enum.Material.Metal)
		fence.Transparency = 0.45
	end
	local east = box(env, W, "KioskFence", 81.6, 82, 0, 3.6, 14, 26.4, C.Steel, Enum.Material.Metal)
	east.Transparency = 0.45
	local west = box(env, W, "KioskFence", 72, 72.4, 0, 3.6, 21, 26.4, C.Steel, Enum.Material.Metal)
	west.Transparency = 0.45
	local tf = WorldKit.model(W, "KioskTransformer")
	box(env, tf, "Tank", 75, 80, 0, 5, 17, 23, CORVANE, Enum.Material.Metal)
	tf:SetAttribute("Cue", "Generator")
	tf:AddTag("DriftlineAudioSource")
	WorldKit.sign(D, env.at(77, 3.2, 13.7, "S"), "11 kV · CORVANE", Vector2.new(4, 1, 0), "hazard")
	WorldKit.floodMast(W, env.at(20, 0, -20), 14, C.SteelDark)
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function GaleRow.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		rail = Structures.env(origin * CFrame.Angles(0, YAW, 0)),
		S = WorldKit.model(structure, "GaleRow"),
		W = WorldKit.model(streamed or detailParent, "GaleRow"),
		D = WorldKit.model(detailParent, "GaleRow"),
	}
	buildService(ctx)
	buildBladeYard(ctx)
	for i = 1, #TURBINES do
		buildTurbine(ctx, i)
	end
	buildHalt(ctx)
	buildKiosk(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 4)
	Structures.slim(ctx.W)
	return 160 -- billboard height above ground (over the rotors)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

GaleRow.probes = {
	{
		name = "South door and the switchback to the roof",
		points = {
			{ 46, 0, 4 },
			{ 46, 0, 19 },
			{ 32.5, 0, 19 },
			{ 32.5, 0, 24 },
			{ 34, 0, 24 },
			{ 52, 12, 24 },
			{ 53.5, 12, 24 },
			{ 53.5, 12, 33 },
			{ 52, 12, 33 },
			{ 34, 24, 33 },
			{ 32.5, 24, 33 },
			{ 32.5, 24, 22 },
		},
	},
	{ name = "West door", points = { { 22, 0, 28 }, { 30, 0, 28 }, { 33, 0, 28 } } },
	{ name = "East door", points = { { 70, 0, 28 }, { 62, 0, 28 }, { 58, 0, 28 } } },
	{
		name = "Exterior ramp to the roof",
		points = {
			{ 16, 0, 12.5 },
			{ 22, 0, 12.5 },
			{ 58, 24, 12.5 },
			{ 59.5, 24, 13 },
			{ 59.5, 24, 19 },
			{ 50, 24, 22 },
		},
	},
	{
		name = "Rail halt platform and ramps",
		points = {
			rp(60, 0, 10.1),
			rp(54, 0, 10.1),
			rp(46, 1, 10.1),
			rp(10, 1, 10.1),
			rp(8, 1, 10.1),
			rp(0, 0, 10.1),
		},
	},
	{
		name = "Rail halt crossing the line",
		points = { rp(36, 0, 20), rp(36, 0.6, 10.1), rp(36, 0.6, 0), rp(36, 0.6, -10), rp(36, 0, -20) },
	},
	{ name = "Substation kiosk gap", points = { { 66, 0, 17.5 }, { 72, 0, 17.5 }, { 73.5, 0, 17.5 } } },
	{ name = "Turbine 1 room", points = { { -80, 0, 60 }, { -94, 0, 60 }, { -98, 0, 60 } } },
	{ name = "Turbine 2 room", points = { { 80, 0, 70 }, { 89, 0, 70 }, { 93, 0, 70 } } },
	{ name = "Turbine 3 room", points = { { -90, 0, -5 }, { -104, 0, -5 }, { -107, 0, -5 } } },
	{ name = "Turbine 4 room", points = { { 90, 0, -30 }, { 104, 0, -30 }, { 107, 0, -30 } } },
	{ name = "Service zip foot", points = { { 36, 0, 42 }, { 40, 0, 42 }, { 43, 0, 42 } } },
}

return GaleRow
