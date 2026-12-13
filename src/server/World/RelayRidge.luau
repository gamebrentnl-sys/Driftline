--[[
	Relay Ridge (Minor location, Low loot)

	Coast Guard relay and radar station on the south-east hill (spec: docs/specs/map/p7-relay-ridge.md).
	Local frame: origin = pad centre at pad level (world y 20); the hill summit plateau (radius 70)
	is at local y 90 (world 110). +X east, +Z north.

	  operations bunker x -12..32, z -34..-4: lower floor 78 (dug in, MapLayout terrain void),
	    upper floor 90, roof 102 (parapet 3) with the radar dome; exterior ramp on the south face
	  mast platform x -40..-2, z 14..42 at 102 (Z1 starts at (-30, 102, 30)), 6 wide bridge from the roof
	  160 stud lattice mast (persistent) with beacons at 60, 120, 160 above the platform
	  generator shed x 46..58, z -8..8; antenna farm north-east; vertical zip RelayRidge.Bunker east
	The service road climbs the hill as the end of R4 (MapLayout.Roads); see docs/WORLD.md.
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

local RelayRidge = {}

RelayRidge.Name = "Relay Ridge"
RelayRidge.Radius = 160

local TOP = 90 -- summit plateau (pad frame)
local ROOF = 102
local WALL = Color3.fromRGB(150, 156, 160)
local WHITE = Color3.fromRGB(228, 230, 226)
local RED = Color3.fromRGB(214, 52, 44)
local NAVY = Color3.fromRGB(46, 70, 100)

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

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

local function brace(parent: Instance, a: Vector3, b: Vector3, color: Color3)
	local mid = (a + b) / 2
	detail(
		parent,
		"Brace",
		Vector3.new(0.35, 0.35, (b - a).Magnitude),
		CFrame.lookAt(mid, b),
		color,
		Enum.Material.Metal
	)
end

-- ─── Mast and platform ──────────────────────────────────────────────────────

local function buildMast(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at = env.at
	local px, pz = -30, 19
	-- Platform deck (Z1 starts on it at (-30, 102, 30)), stilts down to the plateau, bridge from the roof.
	Structures.slab(
		env,
		W,
		"MastDeck",
		{ x0 = -40, x1 = -2, z0 = 14, z1 = 42 },
		ROOF,
		0.8,
		nil,
		C.SteelDark,
		Enum.Material.DiamondPlate
	)
	for _, p in { { -39, 15 }, { -3, 15 }, { -39, 41 }, { -3, 41 }, { -21, 15 }, { -21, 41 } } do
		part(
			W,
			"Stilt",
			Vector3.new(1.2, ROOF - TOP, 1.2),
			at(p[1], (ROOF + TOP) / 2 - 0.4, p[2]),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	for _, rail in
		{
			{ -40, ROOF, 15, -40, ROOF, 42 },
			{ -2, ROOF, 15, -2, ROOF, 42 },
			{ -40, ROOF, 41.8, -35, ROOF, 41.8 },
			{ -25, ROOF, 41.8, -2, ROOF, 41.8 },
			{ -40, ROOF, 14.2, -11, ROOF, 14.2 },
		}
	do
		SciFiKit.railing(W, env.pt(rail[1], rail[2], rail[3]), env.pt(rail[4], rail[5], rail[6]), 3.4)
	end
	Structures.catwalk(env, W, { x0 = -10, x1 = -4, z0 = -4, z1 = 14 }, ROOF, { "W", "E" }, C.SteelDark)
	-- Lattice mast: four sections of 40, legs narrowing 6 -> 2, red and white.
	local widths = { 6, 4.6, 3.4, 2.4, 1.6 }
	local y = ROOF
	for i = 1, 4 do
		local w0, w1 = widths[i] / 2, widths[i + 1] / 2
		local color = if i % 2 == 1 then RED else WHITE
		local parent = if i == 1 then W else S
		local corners = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }
		for k, c in corners do
			local a = Vector3.new(px + c[1] * w0, y, pz + c[2] * w0)
			local b = Vector3.new(px + c[1] * w1, y + 40, pz + c[2] * w1)
			local mid = (a + b) / 2
			local cf = CFrame.lookAt(env.pt(mid.X, mid.Y, mid.Z), env.pt(b.X, b.Y, b.Z))
			local leg = (if i == 1 then part else detail)(
				parent,
				"Leg" .. k,
				Vector3.new(0.7, 0.7, (b - a).Magnitude),
				cf,
				color,
				Enum.Material.Metal
			)
			leg.CastShadow = false
			local c2 = corners[k % 4 + 1]
			local a2 = Vector3.new(px + c2[1] * w0, y, pz + c2[2] * w0)
			local b2 = Vector3.new(px + c2[1] * w1, y + 40, pz + c2[2] * w1)
			if i <= 3 then
				brace(S, env.pt(a.X, a.Y, a.Z), env.pt(b2.X, b2.Y, b2.Z), color)
			end
			_ = a2
		end
		y += 40
	end
	-- Beacons at 60, 120, 160 above the platform, plus the antenna cap.
	for _, h in { 60, 120, 160 } do
		WorldKit.beacon(D, at(px, ROOF + h, pz), RED)
	end
	detail(S, "Cap", Vector3.new(0.5, 6, 0.5), at(px, ROOF + 163, pz), WHITE, Enum.Material.Metal)
	-- Ring walkway at the base of the mast (service deck) is the platform itself.
	WorldKit.sign(D, at(-39.7, ROOF + 6, 28, "E"), "RELAY STATION · CGD", Vector2.new(8, 1.6), "authority")
end

-- ─── Operations bunker ──────────────────────────────────────────────────────

local function buildBunker(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "OperationsBunker",
		x0 = -12,
		x1 = 32,
		z0 = -34,
		z1 = -4,
		floors = 2,
		floorHeight = 12,
		baseY = 78,
		parapet = 3,
		parapetGaps = { S = { { -5, 6 } }, N = { { 17, 6 } }, E = { { 0, 6 } } },
		color = WALL,
		roofColor = C.ConcreteDark,
		jointSpacing = 11,
		openings = {
			{ side = "S", at = -4, floor = 1, width = 6, bottom = 0, top = 8 },
			{ side = "W", at = -19, floor = 1, width = 6, bottom = 0, top = 8 },
		},
		windows = {
			{
				side = "E",
				floors = { 1 },
				spacing = 10,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = -30,
				to = -8,
			},
			{
				side = "S",
				floors = { 1 },
				spacing = 10,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = 10,
				to = 28,
			},
		},
		ramps = { { a = { -7, -26 }, b = { 11, -26 }, width = 5, level = 0 } },
		lamps = {
			{ x = 0, z = -12, floor = 0, color = C.LampCool },
			{ x = 22, z = -12, floor = 0, color = C.LampCool },
			{ x = 0, z = -26, floor = 1, color = C.LampWarm },
			{ x = 22, z = -26, floor = 1, color = C.LampWarm },
		},
		noNosing = true,
	})
	-- Exterior ramp on the south face to the roof (lane z -36.5), landing at the parapet gap.
	WorldKit.ramp(
		W,
		env.pt(26, TOP, -36.5),
		env.pt(8, ROOF, -36.5),
		5,
		{ name = "RoofRamp", noNosing = true }
	)
	box(env, W, "RoofLanding", 2, 8, ROOF - 0.8, ROOF, -39, -33.2, C.ConcreteDark)
	-- Radar dome on the roof.
	part(
		W,
		"RadarDrum",
		Vector3.new(6, 20, 20),
		at(16, ROOF + 3, -19) * CFrame.Angles(0, 0, math.pi / 2),
		WHITE,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	part(
		W,
		"RadarDome",
		Vector3.new(20, 20, 20),
		at(16, ROOF + 6, -19),
		WHITE,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	local spin = WorldKit.model(D, "RadarArm")
	spin:SetAttribute("Axis", Vector3.new(0, 1, 0))
	spin:SetAttribute("Speed", 0.5)
	spin:AddTag("DriftlineSpin")
	local arm = detail(
		spin,
		"Feed",
		Vector3.new(0.6, 6, 0.6),
		at(16, ROOF + 17, -19),
		C.SteelDark,
		Enum.Material.Metal
	)
	detail(
		spin,
		"Reflector",
		Vector3.new(5, 0.4, 3),
		at(16, ROOF + 20.2, -19),
		C.Galvanized,
		Enum.Material.Metal
	)
	spin.PrimaryPart = arm
	-- Persistent silhouette: the dome and a stub of the bunker.
	detail(
		S,
		"Dome",
		Vector3.new(20, 20, 20),
		at(16, ROOF + 6, -19),
		WHITE,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	detail(S, "Block", Vector3.new(44.4, 24, 30.4), at(10, TOP - 0 + 0, -19), WALL, Enum.Material.Concrete)
	-- Interior: consoles, weather log, lockers (lower floor), bunks (upper).
	WorldKit.screen(D, at(-11.4, 95, -14, "E"), Vector2.new(6, 3), "WEATHER LOG", C.AuthorityTeal)
	for i = 0, 2 do
		box(
			env,
			W,
			"Console",
			20,
			30,
			78.2 + i * 0,
			81,
			-30 + i * 8,
			-27.6 + i * 8,
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	box(env, W, "LockerRow", -11, -9.4, 78, 83, -32, -29, C.Steel, Enum.Material.Metal)
	box(env, W, "Desk", 14, 24, 90, 92.6, -9.5, -7, C.SteelDark, Enum.Material.Metal)
	WorldKit.sign(D, at(2, 97, -34.6, "S"), "OPERATIONS · AUTHORISED", Vector2.new(8, 1.6), "authority")
	LightingZones.makeZone(D, "BunkerZone", at(10, 90, -19), Vector3.new(44, 24, 30), "ControlRoom")
	-- Vertical zipline RelayRidge.Bunker on the east face: mast column, bridge, parapet gap.
	local mast = WorldKit.model(W, "BunkerMast")
	part(mast, "Column", Vector3.new(1.2, 16, 1.2), at(37.2, TOP + 8, -19), C.SteelDark, Enum.Material.Metal)
	Structures.catwalk(env, mast, { x0 = 32, x1 = 37.2, z0 = -22, z1 = -16 }, ROOF, { "N", "S" }, C.SteelDark)
	Structures.zipAnchors(
		env,
		mast,
		"RelayRidge.Bunker",
		env.pt(36, TOP + 1.2, -19),
		env.pt(36, ROOF + 3.4, -19)
	)
end

-- ─── Generator shed, antenna farm, props ────────────────────────────────────

local function buildYard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "GeneratorShed",
		x0 = 46,
		x1 = 58,
		z0 = -8,
		z1 = 8,
		baseY = TOP,
		floors = 1,
		floorHeight = 10,
		parapet = 0,
		groundSlab = true,
		color = Color3.fromRGB(140, 146, 150),
		material = Enum.Material.Metal,
		openings = { { side = "W", at = 0, width = 5, bottom = 0, top = 8 } },
		lamps = { { x = 52, z = 0, floor = 0, color = C.LampWarm } },
		noNosing = true,
	})
	box(env, W, "Generator", 51, 56, TOP, TOP + 3.4, -6, -2, NAVY, Enum.Material.Metal)
	box(env, W, "FuelCan", 49.2, 50.4, TOP, TOP + 1.6, 4, 5.2, C.Warning, Enum.Material.Metal)
	box(env, W, "FuelCan", 50.6, 51.8, TOP, TOP + 1.6, 4.4, 5.6, C.Warning, Enum.Material.Metal)
	-- Antenna farm: thin masts (no collision above 6), a tangled crashed drone.
	for i, p in
		{ { 24, 14 }, { 32, 22 }, { 40, 30 }, { 28, 34 }, { 44, 16 }, { 36, 40 }, { 20, 28 }, { 48, 36 } }
	do
		local h = 14 + (i * 5) % 17
		part(
			W,
			"AntennaBase",
			Vector3.new(1.4, 6, 1.4),
			at(p[1], TOP + 3, p[2]),
			C.SteelDark,
			Enum.Material.Metal
		)
		detail(
			D,
			"AntennaMast",
			Vector3.new(0.35, h, 0.35),
			at(p[1], TOP + 6 + h / 2, p[2]),
			C.Galvanized,
			Enum.Material.Metal
		)
		detail(
			D,
			"AntennaBar",
			Vector3.new(5, 0.25, 0.25),
			at(p[1], TOP + 6 + h * 0.8, p[2]),
			C.Galvanized,
			Enum.Material.Metal
		)
	end
	decor(
		D,
		"CrashedDrone",
		Vector3.new(3, 0.6, 3),
		at(32, TOP + 17, 22) * CFrame.Angles(0.4, 0.3, 0.2),
		C.SteelDark,
		Enum.Material.Metal
	)
	for _, a in { 0, 1.57, 3.14, 4.71 } do
		decor(
			D,
			"DroneArm",
			Vector3.new(0.2, 0.2, 2.4),
			at(32, TOP + 17, 22) * CFrame.Angles(0.4, 0.3 + a, 0.2) * CFrame.new(0, 0, 1.8),
			C.Steel,
			Enum.Material.Metal
		)
	end
	-- Stencils and low cover along the road end.
	WorldKit.sign(
		D,
		at(18, TOP + 2.2, -50, "S"),
		"CGD · RELAY RIDGE",
		Vector2.new(7, 1.4),
		"authority",
		"Authorised vehicles only"
	)
	for _, p in { { 14, -50 }, { 24, -50 }, { 36, -46 } } do
		box(env, W, "Barrier", p[1] - 2.4, p[1] + 2.4, TOP, TOP + 1.8, p[2], p[2] + 1, C.Concrete)
	end
	WorldKit.floodMast(W, at(-42, TOP, -28), 12, C.SteelDark)
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function RelayRidge.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "RelayRidge"),
		W = WorldKit.model(streamed or detailParent, "RelayRidge"),
		D = WorldKit.model(detailParent, "RelayRidge"),
	}
	buildMast(ctx)
	buildBunker(ctx)
	buildYard(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 4)
	Structures.slim(ctx.W)
	return 275 -- billboard height above ground (over the relay mast)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

RelayRidge.probes = {
	{
		name = "South door, internal ramp to the lower floor",
		points = {
			{ -4, 90, -44 },
			{ -4, 90, -33 },
			{ -4, 90, -31 },
			{ 14, 90, -31 },
			{ 14, 90, -26 },
			{ 11, 90, -26 },
			{ -7, 78, -26 },
			{ -9, 78, -26 },
		},
	},
	{ name = "West door", points = { { -22, 90, -19 }, { -12, 90, -19 }, { -8, 90, -19 }, { 0, 90, -19 } } },
	{
		name = "Exterior ramp to the roof and across it",
		points = {
			{ 32, 90, -36.5 },
			{ 26, 90, -36.5 },
			{ 8, 102, -36.5 },
			{ 5, 102, -36.5 },
			{ 5, 102, -31 },
			{ 0, 102, -31 },
			{ 0, 102, -8 },
		},
	},
	{
		name = "Roof to the mast platform bridge",
		points = {
			{ 0, 102, -8 },
			{ -7, 102, -7 },
			{ -7, 102, -3 },
			{ -7, 102, 14 },
			{ -7, 102, 20 },
			{ -30, 102, 30 },
		},
	},
	{
		name = "Zip catwalk to the roof east",
		points = { { 29, 102, -19 }, { 32, 102, -19 }, { 35, 102, -19 } },
	},
	{ name = "Generator shed door", points = { { 40, 90, 0 }, { 46, 90, 0 }, { 52, 90, 0 } } },
	{
		name = "Plateau road end to the south door",
		points = { { -4, 90, -66 }, { -4, 90, -52 }, { -4, 90, -44 } },
	},
}

return RelayRidge
