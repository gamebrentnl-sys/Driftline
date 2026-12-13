--[[
	Saltworks (Medium location, Mid loot)

	A salt plant on a flat basin (spec: docs/specs/map/p5-saltworks.md). Local frame: origin = pad
	centre at ground level, +X east, +Z north.

	  silos (x -45, -15, 15; z 60)       smokestack (50, 50)
	  processing hall x -70..20, z -30..15   (2 floors, roof 24)       pools x 76..174, z -100..-36
	  office x -150..-128, z -48..-30      warehouse x -150..-90, z -120..-80   brine tanks x 62

	Landmark (persistent): a 140 stud banded smokestack and the three silos. The high point is the
	top of the middle silo (30, parapet 3): ramp spiral from the catwalks, vertical zipline
	`Saltworks.Silo2` on its east side, pipe rack from the hall roof to the first silo.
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

local Saltworks = {}

Saltworks.Name = "Saltworks"
Saltworks.Radius = 200

local SALT = Color3.fromRGB(238, 236, 228)
local SALT_DIRTY = Color3.fromRGB(208, 204, 192)
local STEEL = Color3.fromRGB(150, 156, 160)
local BLUE = Color3.fromRGB(64, 98, 132)
local RED = Color3.fromRGB(196, 54, 44)
local RUSTY = Color3.fromRGB(150, 82, 52)

local SILO_Z, SILO_R = 60, 8
local SILOS = { -45, -15, 15 }
local HIGH = 30 -- silo tops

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

-- A straight piece tangent to a circle: centre (cx, cz), angle degrees, radius r, at height y.
local function tangent(
	env: Structures.Env,
	parent: Instance,
	name: string,
	cx: number,
	cz: number,
	degrees: number,
	r: number,
	y: number,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	solid: boolean
)
	local a = math.rad(degrees)
	local cf = env.at(cx + r * math.cos(a), y, cz + r * math.sin(a)) * CFrame.Angles(0, -a - math.pi / 2, 0)
	if solid then
		return part(parent, name, size, cf, color, material or Enum.Material.Metal)
	end
	return detail(parent, name, size, cf, color, material or Enum.Material.Metal)
end

-- ─── Processing hall ────────────────────────────────────────────────────────

local function buildHall(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local lamps = {}
	for _, f in { 0, 1 } do
		for _, x in { -55, -25, 5 } do
			table.insert(lamps, { x = x, z = -7.5, floor = f, color = C.LampWarm })
		end
	end
	Structures.building(env, {
		parent = W,
		name = "ProcessingHall",
		x0 = -70,
		x1 = 20,
		z0 = -30,
		z1 = 15,
		floors = 2,
		floorHeight = 12,
		parapet = 3,
		parapetGaps = { N = { { 20, 6 } }, E = { { 12.5, 6 } } },
		color = C.ConcreteLight,
		jointSpacing = 12,
		openings = {
			{ side = "S", at = -25, width = 8, bottom = 0, top = 9 },
			{ side = "N", at = -25, width = 8, bottom = 0, top = 9 },
			{ side = "W", at = -7.5, width = 6 },
			{ side = "E", at = -7.5, width = 6 },
		},
		windows = {
			{
				side = "S",
				floors = { 1 },
				spacing = 10,
				width = 4,
				bottom = 3.5,
				top = 8,
				from = -62,
				to = 12,
			},
			{
				side = "N",
				floors = { 1 },
				spacing = 10,
				width = 4,
				bottom = 3.5,
				top = 8,
				from = -62,
				to = 12,
			},
		},
		-- Internal ramp (floor 0 to 1) along the south side; a hole in the upper floor over the vats.
		ramps = { { a = { -62, -22 }, b = { -40, -22 }, width = 6, level = 0 } },
		holes = { { level = 1, x0 = -20, x1 = 10, z0 = -22, z1 = -8 } },
		lamps = lamps,
	})
	for _, seg in { { -20, 10, -22 }, { -20, 10, -8 } } do
		SciFiKit.railing(W, env.pt(seg[1], 12, seg[3]), env.pt(seg[2], 12, seg[3]), 3.2)
	end
	for _, x in { -20, 10 } do
		SciFiKit.railing(W, env.pt(x, 12, -22), env.pt(x, 12, -8), 3.2)
	end
	-- Brine vats, crystallisers and a conveyor (hard cover).
	for _, p in { { -52, 5 }, { -36, 6 } } do
		Structures.tank(env, W, p[1], p[2], 8, 5, STEEL)
	end
	for _, p in { { -10, 8 }, { 2, 8 } } do
		Structures.tank(env, W, p[1], p[2], 7, 4.5, BLUE)
	end
	box(env, W, "Conveyor", -30, 14, 1.2, 2.8, -1, 1, C.SteelDark, Enum.Material.Metal)
	for x = -28, 12, 8 do
		part(W, "ConveyorLeg", Vector3.new(0.8, 1.2, 0.8), at(x, 0.6, 0), C.SteelDark, Enum.Material.Metal)
	end
	for _, x in { -42, 14 } do
		box(env, W, "SaltHeap", x - 3, x + 3, 0, 2.4, 8 - 2, 8 + 2, SALT, Enum.Material.Sand)
	end
	-- Exterior stair to the roof (34 degrees) on the east wall.
	WorldKit.ramp(W, env.pt(57, 0, 5), env.pt(21.5, 24, 5), 5, { name = "RoofStair" })
	-- Pipe rack from the roof to the first silo's catwalk.
	WorldKit.ramp(W, env.pt(-45, 24, 15), env.pt(-45, 18, 50.5), 3.2, { name = "PipeRack" })
	for _, off in { -1.2, 1.2 } do
		SciFiKit.pipe(D, { env.pt(-45 + off, 22, 16), env.pt(-45 + off, 17, 50) }, 0.7, RUSTY)
	end
	WorldKit.sign(
		D,
		at(-25, 7.5, -30.6, "S"),
		"BRINE HALL 1",
		Vector2.new(9, 1.8),
		"authority",
		"Sallow Salt Cooperative"
	)
	WorldKit.screen(D, at(-8, 6, -30.4, "S"), Vector2.new(6, 3), "HARVEST SCHEDULE", C.Signal)
	zone(ctx, "HallZone", -25, 12, -7.5, 90, 24, 45, "Interior")
end

-- ─── Silos and pipe rack ────────────────────────────────────────────────────

local function buildSilos(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	for i, x in SILOS do
		Structures.tank(env, W, x, SILO_Z, SILO_R * 2, HIGH, C.ConcreteLight)
		-- Catwalk ring at 18: eight tangent decks and rails.
		for k = 0, 7 do
			local deg = k * 45
			tangent(
				env,
				W,
				"RingDeck",
				x,
				SILO_Z,
				deg,
				9.5,
				17.6,
				Vector3.new(9.4, 0.8, 3.4),
				C.SteelDark,
				Enum.Material.Metal,
				true
			)
			local a = math.rad(deg)
			local t = Vector3.new(-math.sin(a), 0, math.cos(a)) * 4.7
			local mid = env.pt(x + 11 * math.cos(a), 18, SILO_Z + 11 * math.sin(a))
			local tx = env.pt(0, 0, 0)
			local _ = tx
			local open = (deg == 0 and i < 3) or (deg == 180 and i > 1) or (deg == 270 and i == 1)
			if not open then
				SciFiKit.railing(W, mid - t, mid + t, 3.2)
			end
		end
		zone(ctx, "SiloZone" .. i, x, 10, SILO_Z, 22, 24, 22, "Interior")
	end
	-- Bridges between the rings.
	for _, x in { -30, 0 } do
		box(
			env,
			W,
			"SiloBridge",
			x - 5.5,
			x + 5.5,
			17.6,
			18.4,
			SILO_Z - 1.6,
			SILO_Z + 1.6,
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	-- Spiral ramp around silo 2 from its west bridge to the top (angles 180 to 315, radius 14).
	local cx = SILOS[2]
	local angles = { 180, 207, 234, 261, 288, 315 }
	local pts = {}
	for i, deg in angles do
		local a = math.rad(deg)
		table.insert(
			pts,
			Vector3.new(
				cx + 14 * math.cos(a),
				18 + (HIGH - 18) * (i - 1) / (#angles - 1),
				SILO_Z + 14 * math.sin(a)
			)
		)
	end
	for i = 1, #pts - 1 do
		WorldKit.ramp(
			W,
			env.pt(pts[i].X, pts[i].Y, pts[i].Z),
			env.pt(pts[i + 1].X, pts[i + 1].Y, pts[i + 1].Z),
			3.4,
			{ name = "SiloRamp" .. i, railing = i < #pts - 1 }
		)
	end
	-- Plank from the ramp end onto the silo top.
	local last = pts[#pts]
	local a = math.rad(315)
	local mid = Vector3.new(cx + 10.1 * math.cos(a), HIGH - 0.4, SILO_Z + 10.1 * math.sin(a))
	part(
		W,
		"TopPlank",
		Vector3.new(3.4, 0.8, 4.6),
		env.at(mid.X, mid.Y, mid.Z) * CFrame.Angles(0, math.pi / 2 - a, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	local _ = last
	-- Parapet ring on the top (3 high), open at 315 and 0 (plank and zipline bridge).
	for k = 0, 7 do
		local deg = k * 45
		if deg ~= 315 and deg ~= 0 then
			tangent(
				env,
				W,
				"TopParapet",
				cx,
				SILO_Z,
				deg,
				7.6,
				HIGH + 1.5,
				Vector3.new(6.3, 3, 0.8),
				C.ConcreteDark,
				Enum.Material.Concrete,
				true
			)
		end
	end
	-- Vertical zipline Saltworks.Silo2: mast east of the silo, plank onto the top.
	local mast = WorldKit.model(W, "Silo2Mast")
	part(
		mast,
		"Column",
		Vector3.new(1.2, 36, 1.2),
		at(cx + 13.4, 18, SILO_Z),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.catwalk(
		env,
		mast,
		{ x0 = cx + 6.8, x1 = cx + 14, z0 = SILO_Z - 3, z1 = SILO_Z + 3 },
		HIGH,
		{ "S", "N" },
		C.SteelDark
	)
	Structures.zipAnchors(
		env,
		mast,
		"Saltworks.Silo2",
		env.pt(cx + 12.2, 1.2, SILO_Z),
		env.pt(cx + 12.2, HIGH + 3.4, SILO_Z)
	)
	WorldKit.sign(D, at(-15, 12, SILO_Z - 8.4, "S"), "SILO 2 · SALT", Vector2.new(6, 1.6), "authority")
end

-- ─── Evaporation pools, brine tanks ─────────────────────────────────────────

local function buildPools(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	for ix, x0 in { 76, 110, 144 } do
		for iz, z0 in { -100, -66 } do
			local drained = ix == 2 and iz == 1
			local floor = detail(
				D,
				"PoolSalt",
				Vector3.new(30, 0.12, 30),
				at(x0 + 15, 0.07, z0 + 15),
				if drained then SALT_DIRTY else SALT,
				Enum.Material.Sand
			)
			floor:SetAttribute("Pool", true)
			-- Walls 1.5 high with a 6-wide gap in the middle of every side.
			local x1, z1 = x0 + 30, z0 + 30
			for _, z in { z0, z1 - 1 } do
				box(env, W, "PoolWall", x0, x0 + 12, 0, 1.5, z, z + 1, C.ConcreteLight)
				box(env, W, "PoolWall", x0 + 18, x1, 0, 1.5, z, z + 1, C.ConcreteLight)
			end
			for _, x in { x0, x1 - 1 } do
				box(env, W, "PoolWall", x, x + 1, 0, 1.5, z0 + 1, z0 + 12, C.ConcreteLight)
				box(env, W, "PoolWall", x, x + 1, 0, 1.5, z0 + 18, z1 - 1, C.ConcreteLight)
			end
		end
	end
	-- The drained pool: a parked excavator.
	local ex = WorldKit.model(W, "Excavator")
	box(env, ex, "Tracks", 118, 134, 0, 2, -92, -86, C.SteelDark, Enum.Material.Metal)
	box(env, ex, "Cab", 121, 129, 2, 6, -92, -87, Color3.fromRGB(214, 170, 40), Enum.Material.Metal)
	part(
		ex,
		"Boom",
		Vector3.new(2, 2, 12),
		at(125, 6, -80) * CFrame.Angles(math.rad(-22), 0, 0),
		Color3.fromRGB(214, 170, 40),
		Enum.Material.Metal
	)
	WorldKit.sign(
		D,
		at(125, 5, -64.6, "S"),
		"POOL 5 · DRAINED",
		Vector2.new(7, 1.6),
		"hazard",
		"Under repair"
	)
	-- Brine tanks (14 high, climbable) beside the pools.
	for _, z in { -45, -85 } do
		Structures.tank(env, W, 62, z, 12, 14, BLUE)
	end
	zone(ctx, "PoolZone", 125, 4, -68, 100, 12, 70, "BrightInterior")
end

-- ─── Office, warehouse, smokestack ──────────────────────────────────────────

local function buildOffice(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	Structures.building(env, {
		parent = W,
		name = "Office",
		x0 = -150,
		x1 = -128,
		z0 = -48,
		z1 = -30,
		floors = 1,
		floorHeight = 10,
		parapet = 3,
		parapetGaps = { S = { { -7, 6 } } },
		color = C.ConcreteLight,
		openings = { { side = "E", at = -39, width = 5 }, { side = "N", at = -139, width = 5 } },
		windows = {
			{
				side = "S",
				floors = { 0 },
				spacing = 7,
				width = 3,
				bottom = 3.5,
				top = 7,
				from = -144,
				to = -132,
			},
			{
				side = "W",
				floors = { 0 },
				spacing = 7,
				width = 3,
				bottom = 3.5,
				top = 7,
				from = -44,
				to = -34,
			},
		},
		lamps = { { x = -139, z = -39, floor = 0, color = C.LampWarm } },
	})
	-- Roof access: a ramp along the south wall to a landing at the parapet gap.
	WorldKit.ramp(W, env.pt(-120, 0, -50.5), env.pt(-144, 10, -50.5), 5, { name = "OfficeRoofRamp" })
	Structures.catwalk(env, W, { x0 = -150, x1 = -142.4, z0 = -53, z1 = -48 }, 10, { "S", "W" }, C.SteelDark)
	box(env, W, "Desk", -147, -141, 0, 3, -34, -32.6, C.SteelDark, Enum.Material.Metal)
	WorldKit.cabinets(W, at(-139, 0, -30.8, "N"), 2)
	WorldKit.sign(
		D,
		at(-139, 5, -48.6, "S"),
		"OFFICE · GATE 1",
		Vector2.new(7, 1.6),
		"authority",
		"Sallow Salt Cooperative"
	)
	WorldKit.sign(
		D,
		at(-132, 5, -29.4, "N"),
		"LOAD SHEDDING 18:00-22:00",
		Vector2.new(8, 1.6),
		"hazard",
		"Corvane Power · notice"
	)
	zone(ctx, "OfficeZone", -139, 5, -39, 22, 10, 18, "BrightInterior")
end

local function buildWarehouse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local lamps = {}
	for _, x in { -135, -105 } do
		for _, z in { -110, -90 } do
			table.insert(lamps, { x = x, z = z, floor = 0, color = C.LampWarm })
		end
	end
	Structures.building(env, {
		parent = W,
		name = "Warehouse",
		x0 = -150,
		x1 = -90,
		z0 = -120,
		z1 = -80,
		floors = 1,
		floorHeight = 16,
		parapet = 0,
		color = SALT_DIRTY,
		material = Enum.Material.Metal,
		jointSpacing = 12,
		openings = {
			{ side = "S", at = -110, width = 10, bottom = 0, top = 11 },
			{ side = "E", at = -100, width = 6, bottom = 1.2, top = 9 },
			{ side = "N", at = -140, width = 5 },
		},
		lamps = lamps,
	})
	-- Mezzanine at 8 on the west third, reached by a ramp from the hall floor.
	Structures.slab(
		env,
		W,
		"Mezzanine",
		{ x0 = -149, x1 = -125, z0 = -119, z1 = -81 },
		8,
		0.8,
		nil,
		C.SteelDark,
		Enum.Material.Metal
	)
	WorldKit.ramp(W, env.pt(-105, 0, -90), env.pt(-125, 8, -90), 5, { name = "MezzanineRamp" })
	SciFiKit.railing(W, env.pt(-125, 8, -119), env.pt(-125, 8, -93), 3.2)
	SciFiKit.railing(W, env.pt(-125, 8, -87), env.pt(-125, 8, -81), 3.2)
	-- Bagged-salt stacks (cover), loading dock on the east wall.
	for i, p in
		{ { -135, -105 }, { -130, -112 }, { -118, -108 }, { -120, -98 }, { -100, -112 }, { -118, -83 } }
	do
		box(
			env,
			W,
			"SaltBags",
			p[1] - 3,
			p[1] + 3,
			0,
			2.6 + (i % 2),
			p[2] - 2,
			p[2] + 2,
			SALT,
			Enum.Material.Fabric
		)
	end
	box(env, W, "LoadingDock", -90, -85, 0, 1.2, -108, -92, C.Concrete)
	WorldKit.sign(
		D,
		at(-110, 12, -120.6, "S"),
		"WAREHOUSE 3 · BAGGED SALT",
		Vector2.new(10, 1.8),
		"authority",
		"Sallow Salt Cooperative"
	)
	zone(ctx, "WarehouseZone", -120, 8, -100, 60, 16, 40, "Interior")
end

local function buildStack(ctx: Ctx)
	local env, S, D = ctx.env, ctx.S, ctx.D
	local at = env.at
	local sil = WorldKit.model(S, "Smokestack")
	part(
		sil,
		"StackLower",
		Vector3.new(70, 11, 11),
		at(50, 35, 50) * CFrame.Angles(0, 0, math.pi / 2),
		SALT_DIRTY,
		Enum.Material.Concrete,
		Enum.PartType.Cylinder
	)
	part(
		sil,
		"StackUpper",
		Vector3.new(70, 8, 8),
		at(50, 105, 50) * CFrame.Angles(0, 0, math.pi / 2),
		SALT_DIRTY,
		Enum.Material.Concrete,
		Enum.PartType.Cylinder
	)
	for i = 0, 3 do
		decor(
			sil,
			"StackBand",
			Vector3.new(7, 8.4, 8.4),
			at(50, 100 + i * 10, 50) * CFrame.Angles(0, 0, math.pi / 2),
			if i % 2 == 0 then RED else C.VerdanceWhite,
			Enum.Material.Concrete,
			Enum.PartType.Cylinder
		)
	end
	WorldKit.beacon(sil, at(50, 140.5, 50), RED)
	-- Salt crust on the ground around the plant.
	for i = 1, 24 do
		local a = i * 2.399
		local r = 20 + (i * 37) % 150
		decor(
			D,
			"SaltCrust",
			Vector3.new(6 + (i % 4) * 2, 0.08, 4 + (i % 3) * 2),
			at(r * math.cos(a), 0.06, r * math.sin(a)) * CFrame.Angles(0, a, 0),
			SALT,
			Enum.Material.Sand
		)
	end
	for _, p in { { -60, 40 }, { 40, -20 }, { -110, -60 }, { 100, -20 } } do
		WorldKit.floodMast(ctx.W, at(p[1], 0, p[2]), 18, C.SteelDark)
	end
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function Saltworks.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "Saltworks"),
		W = WorldKit.model(streamed or detailParent, "Saltworks"),
		D = WorldKit.model(detailParent, "Saltworks"),
	}
	buildHall(ctx)
	buildSilos(ctx)
	buildPools(ctx)
	buildOffice(ctx)
	buildWarehouse(ctx)
	buildStack(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 150 -- billboard height above ground (over the smokestack)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

local function spiralProbe(): { { number } }
	local cx = SILOS[2]
	local points = {}
	for i, deg in { 180, 207, 234, 261, 288, 315 } do
		local a = math.rad(deg)
		table.insert(points, { cx + 14 * math.cos(a), 18 + 12 * (i - 1) / 5, SILO_Z + 14 * math.sin(a) })
	end
	local a = math.rad(315)
	table.insert(points, { cx + 8 * math.cos(a), HIGH, SILO_Z + 8 * math.sin(a) })
	table.insert(points, { cx, HIGH, SILO_Z })
	return points
end

Saltworks.probes = {
	{
		name = "Hall, west door to east door",
		points = { { -80, 0, -7.5 }, { -66, 0, -7.5 }, { -30, 0, -7.5 }, { 10, 0, -7.5 }, { 26, 0, -7.5 } },
	},
	{ name = "Hall, south door", points = { { -25, 0, -36 }, { -25, 0, -26 }, { -25, 0, -12 } } },
	{
		name = "Hall ramp to the upper floor",
		points = { { -66, 0, -22 }, { -62, 0, -22 }, { -40, 12, -22 }, { -36, 12, -22 }, { -36, 12, -14 } },
	},
	{
		name = "Hall exterior stair to the roof",
		points = { { 60, 0, 5 }, { 57, 0, 5 }, { 21.5, 24, 5 }, { 15, 24, 5 }, { 5, 24, 5 } },
	},
	{
		name = "Pipe rack, hall roof to the first silo",
		points = { { -45, 24, 8 }, { -45, 24, 15 }, { -45, 18, 50.5 }, { -45, 18, 52 } },
	},
	{
		name = "Silo catwalk bridge and the spiral to the top",
		points = { { -34, 18, 60 }, { -29, 18, 60 }, table.unpack(spiralProbe()) },
	},
	{ name = "Zipline mast bridge onto the silo top", points = { { -6, 30, 60 }, { -4, 30, 60 } } },
	{
		name = "Office door and roof ramp",
		points = { { -124, 0, -39 }, { -128.4, 0, -39 }, { -139, 0, -39 }, { -139, 0, -44 } },
	},
	{
		name = "Office roof ramp",
		points = {
			{ -116, 0, -50.5 },
			{ -120, 0, -50.5 },
			{ -144, 10, -50.5 },
			{ -146, 10, -50.5 },
			{ -146, 10, -46 },
		},
	},
	{
		name = "Warehouse roller door and mezzanine ramp",
		points = {
			{ -110, 0, -126 },
			{ -110, 0, -118 },
			{ -110, 0, -100 },
			{ -105, 0, -90 },
			{ -125, 8, -90 },
			{ -140, 8, -90 },
		},
	},
	{
		name = "Pool walk-in and walkway",
		points = { { 91, 0, -30 }, { 91, 0, -34 }, { 91, 0, -51 }, { 108, 0, -51 }, { 125, 0, -51 } },
	},
	{
		name = "Warehouse east door",
		points = { { -80, 1.2, -100 }, { -90, 1.2, -100 }, { -100, 1.2, -100 } },
	},
}

return Saltworks
