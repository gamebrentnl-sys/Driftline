--[[
	Low Line Station (Medium location, Mid loot)

	A disused underground freight and passenger station dug into the Shelf ridge (spec:
	docs/specs/map/p4-low-line-station.md). Local frame: origin = the saddle at ground level
	(world y 44), +X east, +Z north. Everything under y 0 sits inside terrain voids
	(MapLayout.TerrainVoids) over a flat mound (MapLayout.Landforms.StationMound).

	Underground (y relative to the saddle):
	  bore floor / track bed  -40        platform top  -39        concourse mezzanine  -28
	  hall ceiling            -16        bore ceiling  -20        surface               0
	  hall           x -90..90,  z -20..20  (island platform z -7..7, two tracks z +-11)
	  bores          x 90..150 and -150..-90, two per side, divider z -2..2, cross passages
	  stair shafts   x -30..-16 and 16..30, z 22..46, three flights down to the concourse
	Surface: the white canopy and ticket kiosk over the shafts (z 26..48), the vent tower
	(x -64..-40, z -56..-30; balcony at 30 is the high point, landmark to 60) and the vent shaft
	head (x 92..108, z -22..-6). The freight line (P0-E) passes overhead on its viaduct.
	The end zone at (50, 110) is kept free of roofs.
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

local LowLineStation = {}

LowLineStation.Name = "Low Line Station"
LowLineStation.Radius = 180

local BED = -40 -- track bed and hall floor
local PLATFORM = -39
local MEZZ = -28
local SH = 28 / 3 -- stair shaft flight rise

local TILE = Color3.fromRGB(150, 158, 150)
local WHITE = Color3.fromRGB(226, 228, 224)
local RED = Color3.fromRGB(255, 52, 40)

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

local function zone(
	ctx: Ctx,
	name: string,
	cx: number,
	cy: number,
	cz: number,
	sx: number,
	sy: number,
	sz: number,
	profile: string
)
	LightingZones.makeZone(ctx.D, name, ctx.env.at(cx, cy, cz), Vector3.new(sx, sy, sz), profile)
end

-- A solid wall piece list: x or z span with openings cut as lower and upper pieces.
local function box(
	ctx: Ctx,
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
	return ctx.env.box(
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

-- Wall along X (thickness along z) with gaps { {x0, x1, bottom, top} } cut out.
local function wallAlongX(
	ctx: Ctx,
	parent: Instance,
	name: string,
	xa: number,
	xb: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	gaps: { { number } }?,
	color: Color3?
)
	local cuts = gaps or {}
	table.sort(cuts, function(a, b)
		return a[1] < b[1]
	end)
	local cursor = xa
	for _, g in cuts do
		if g[1] > cursor then
			box(ctx, parent, name, cursor, g[1], y0, y1, z0, z1, color)
		end
		if g[3] > y0 then
			box(ctx, parent, name .. "Sill", g[1], g[2], y0, g[3], z0, z1, color)
		end
		if g[4] < y1 then
			box(ctx, parent, name .. "Lintel", g[1], g[2], g[4], y1, z0, z1, color)
		end
		cursor = g[2]
	end
	if cursor < xb then
		box(ctx, parent, name, cursor, xb, y0, y1, z0, z1, color)
	end
end

-- ─── Platform hall and concourse ────────────────────────────────────────────

local function buildHall(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local hall = WorldKit.model(W, "Hall")
	-- Floor, island platform, roof.
	box(ctx, hall, "HallBed", -93, 93, BED - 3, BED, -23, 23, C.ConcreteDark)
	box(ctx, hall, "Platform", -85, 85, BED, PLATFORM, -7, 7, C.ConcreteLight)
	box(ctx, hall, "HallRoof", -93, 93, -16, -13, -23, 23, C.ConcreteDark)
	-- Side walls with the two stair doors into the concourse (x +-26, 6 wide, 8 high).
	local doors = { { -29, -23, MEZZ, MEZZ + 8 }, { 23, 29, MEZZ, MEZZ + 8 } }
	wallAlongX(ctx, hall, "NorthWall", -93, 93, BED - 3, -13, 20, 23, doors, C.Concrete)
	wallAlongX(ctx, hall, "SouthWall", -93, 93, BED - 3, -13, -23, -20, nil, C.Concrete)
	-- End walls with the four bore mouths; lintels over them.
	for _, sx in { -1, 1 } do
		local x0, x1 = if sx > 0 then 90 else -93, if sx > 0 then 93 else -90
		box(ctx, hall, "EndPost", x0, x1, BED, -13, -23, -20, C.Concrete)
		box(ctx, hall, "EndPost", x0, x1, BED, -13, 20, 23, C.Concrete)
		box(ctx, hall, "EndDivider", x0, x1, BED, -13, -2, 2, C.Concrete)
		box(ctx, hall, "EndLintel", x0, x1, -20, -13, -20, -2, C.ConcreteDark)
		box(ctx, hall, "EndLintel", x0, x1, -20, -13, 2, 20, C.ConcreteDark)
	end
	-- Columns every 15 on the platform edges (clear of the end ramps and the bridges).
	for x = -75, 75, 15 do
		if math.abs(x) ~= 45 then
			for _, z in { -6.6, 6.6 } do
				box(ctx, hall, "Column", x - 0.8, x + 0.8, PLATFORM, -16, z - 0.8, z + 0.8, TILE)
				decor(D, "ColumnBand", Vector3.new(2, 0.8, 2), at(x, PLATFORM + 3.2, z), C.Safety)
			end
		end
	end
	-- Platform edge strips, benches, a lamp row and tile dados.
	for _, z in { -6.5, 6.5 } do
		decor(D, "EdgeStrip", Vector3.new(170, 0.12, 0.7), at(0, PLATFORM + 0.06, z), C.Safety)
	end
	for _, x in { -70, -30, 30, 70 } do
		for _, z in { -2.6, 2.6 } do
			box(
				ctx,
				hall,
				"Bench",
				x - 2.2,
				x + 2.2,
				PLATFORM,
				PLATFORM + 1.4,
				z - 0.5,
				z + 0.5,
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	for x = -75, 75, 30 do
		Structures.lamp(env, D, x, -17.2, 0, C.LampCool, 44, x == -45 or x == 45)
	end
	for _, side in { { 19.6, "S" }, { -19.6, "N" } } do
		decor(D, "TileDado", Vector3.new(180, 6, 0.3), at(0, BED + 3, side[1]), TILE, Enum.Material.Concrete)
		decor(
			D,
			"FloodLine",
			Vector3.new(180, 0.5, 0.35),
			at(0, BED + 8.5, side[1]),
			Color3.fromRGB(58, 66, 70)
		)
	end
	-- Tracks: rails and sleepers across hall and bores.
	for _, z in { -11, 11 } do
		for _, off in { -0.75, 0.75 } do
			decor(
				D,
				"Rail",
				Vector3.new(300, 0.35, 0.3),
				at(0, BED + 0.2, z + off),
				C.Rust,
				Enum.Material.Metal
			)
		end
		for x = -148, 148, 6 do
			decor(
				D,
				"Sleeper",
				Vector3.new(0.9, 0.25, 4),
				at(x, BED + 0.1, z),
				Color3.fromRGB(58, 48, 40),
				Enum.Material.Wood
			)
		end
	end
	-- Signs and the freight timetable. 'S' faces south (-z).
	WorldKit.sign(
		D,
		at(-50, -31, 19.6, "S"),
		"LOW LINE · PLATFORM 1",
		Vector2.new(9, 1.8),
		"authority",
		"Freight only · Meridian Hydraulic Authority"
	)
	WorldKit.sign(
		D,
		at(50, -31, -19.6, "N"),
		"LOW LINE · PLATFORM 2",
		Vector2.new(9, 1.8),
		"authority",
		"Freight only"
	)
	WorldKit.sign(
		D,
		at(0, -21, 19.6, "S"),
		"PASSENGER SERVICE SUSPENDED",
		Vector2.new(12, 2),
		"hazard",
		"Freight movements by notice"
	)
	WorldKit.screen(D, at(-20, -31, 19.6, "S"), Vector2.new(7, 3), "FREIGHT ONLY", C.Signal)
	WorldKit.screen(D, at(20, -31, -19.6, "N"), Vector2.new(7, 3), "NO PASSENGERS", C.Signal)
	-- Parked freight wagon on the north track (under the concourse).
	local wagon = WorldKit.model(W, "Wagon")
	box(
		ctx,
		wagon,
		"WagonBody",
		16,
		56,
		BED + 1.2,
		BED + 8,
		8,
		14,
		Color3.fromRGB(112, 70, 52),
		Enum.Material.Metal
	)
	decor(D, "WagonBand", Vector3.new(40.4, 0.8, 6.2), at(36, BED + 5, 11), C.Safety)
	for _, x in { 22, 50 } do
		for _, z in { 9, 13 } do
			decor(
				D,
				"Wheel",
				Vector3.new(2.4, 2.4, 0.6),
				at(x, BED + 1.2, z),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	zone(ctx, "HallZone", 0, -28, 0, 186, 30, 44, "Interior")
end

-- Concourse mezzanine on top of the hall: two strips over the tracks, a central void with two
-- cross bridges, end bridges, ticket barriers, a ticket office and ramps down to the platform.
local function buildConcourse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local m = WorldKit.model(W, "Concourse")
	Structures.slab(env, m, "Mezzanine", { x0 = -40, x1 = 40, z0 = -20, z1 = 20 }, MEZZ, 1.2, {
		{ x0 = -34, x1 = -23, z0 = -6, z1 = 6 },
		{ x0 = -17, x1 = 17, z0 = -6, z1 = 6 },
		{ x0 = 23, x1 = 34, z0 = -6, z1 = 6 },
	}, C.ConcreteLight)
	-- Balcony rails around the central void.
	for _, hole in { { -34, -23 }, { -17, 17 }, { 23, 34 } } do
		local a, b = hole[1], hole[2]
		for _, z in { -6, 6 } do
			SciFiKit.railing(m, env.pt(a, MEZZ, z), env.pt(b, MEZZ, z), 3.2)
		end
		for _, x in { a, b } do
			SciFiKit.railing(m, env.pt(x, MEZZ, -6), env.pt(x, MEZZ, 6), 3.2)
		end
	end
	-- Ramps from the end bridges down to the platform (33 degrees).
	for _, sx in { -1, 1 } do
		WorldKit.ramp(m, env.pt(sx * 40, MEZZ, 0), env.pt(sx * 57, PLATFORM, 0), 6, { name = "PlatformRamp" })
	end
	-- Ticket barriers: two lines across each strip with 4-wide gaps.
	for _, sx in { -32, 32 } do
		for _, zr in { { 6, 8 }, { 12, 14 }, { 18, 20 }, { -8, -6 }, { -14, -12 }, { -20, -18 } } do
			box(
				ctx,
				m,
				"FareGate",
				sx - 0.4,
				sx + 0.4,
				MEZZ + 0.6,
				MEZZ + 3,
				zr[1],
				zr[2],
				C.SteelDark,
				Enum.Material.Metal
			)
			decor(
				D,
				"FareGateLight",
				Vector3.new(0.3, 0.3, 0.3),
				at(sx, MEZZ + 3.1, (zr[1] + zr[2]) / 2),
				C.Warning,
				Enum.Material.Neon
			)
		end
	end
	-- Ticket office on the north strip (x -14..-2, z 12..20), door on the south side.
	Structures.building(env, {
		parent = m,
		name = "TicketOffice",
		x0 = -14,
		x1 = -2,
		z0 = 12,
		z1 = 20,
		floors = 1,
		floorHeight = 8,
		baseY = MEZZ,
		groundSlab = false,
		parapet = 0,
		color = C.ConcreteLight,
		openings = { { side = "S", at = -8, width = 5 } },
		lamps = { { x = -8, z = 16, floor = 0, color = C.LampWarm } },
	})
	box(ctx, m, "Counter", -12.5, -3.5, MEZZ, MEZZ + 3.4, 17.5, 18.8, C.SteelDark, Enum.Material.Metal)
	WorldKit.sign(D, at(-8, MEZZ + 6.2, 11.4, "S"), "TICKETS", Vector2.new(5, 1.2), "authority", "Closed")
	-- Flood line, benches, notices, lights.
	for _, side in { { 19.6, 1 }, { -19.6, -1 } } do
		decor(
			D,
			"FloodLine",
			Vector3.new(60, 0.45, 0.35),
			at(0, MEZZ + 2.2, side[1]),
			Color3.fromRGB(58, 66, 70)
		)
	end
	WorldKit.screen(D, at(-30, MEZZ + 4.2, 19.6, "S"), Vector2.new(5, 2.4), "TIMETABLE · FREIGHT", C.Signal)
	for _, x in { -30, 30 } do
		Structures.lamp(env, D, x, MEZZ + 8.4, 13, C.LampWarm, 36, false)
		Structures.lamp(env, D, x, MEZZ + 8.4, -13, C.LampWarm, 36, false)
	end
	zone(ctx, "ConcourseZone", 0, MEZZ + 6, 0, 82, 16, 42, "BrightInterior")
end

-- ─── Stair shafts ───────────────────────────────────────────────────────────

local function buildShaft(ctx: Ctx, sign: number)
	local env, W = ctx.env, ctx.W
	local x0, x1 = if sign > 0 then 16 else -30, if sign > 0 then 30 else -16
	local lane1, lane2 = sign * 26, sign * 20
	local ramps = {}
	for _, r in Structures.switchback(26, 16, lane1, lane2, 3) do
		table.insert(
			ramps,
			{ a = { r.a[2], r.a[1] }, b = { r.b[2], r.b[1] }, width = r.width, level = r.level }
		)
	end
	local lamps = {}
	for f = 0, 2 do
		table.insert(lamps, { x = sign * 23, z = 34, floor = f, color = C.LampCool })
	end
	Structures.building(env, {
		parent = W,
		name = if sign > 0 then "StairShaftEast" else "StairShaftWest",
		x0 = x0,
		x1 = x1,
		z0 = 22,
		z1 = 46,
		floors = 3,
		floorHeight = SH,
		baseY = MEZZ,
		parapet = 0,
		color = C.ConcreteLight,
		roofColor = C.ConcreteLight,
		openings = { { side = "S", at = lane1, width = 6, bottom = 0, top = 8 } },
		ramps = ramps,
		lamps = lamps,
	})
	zone(
		ctx,
		if sign > 0 then "ShaftEastZone" else "ShaftWestZone",
		sign * 23,
		-14,
		34,
		15,
		28,
		24,
		"Interior"
	)
end

-- ─── Bores, portals, vent shaft ─────────────────────────────────────────────

local function buildBore(ctx: Ctx, sign: number)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local m = WorldKit.model(W, if sign > 0 then "BoreEast" else "BoreWest")
	local function X(a: number, b: number): (number, number)
		if sign > 0 then
			return a, b
		end
		return -b, -a
	end
	local xa, xb = X(90, 152)
	box(ctx, m, "BoreBed", xa, xb, BED - 3, BED, -23, 23, C.ConcreteDark)
	-- Roof (with the vent shaft hole in the east bore).
	if sign > 0 then
		Structures.slab(
			env,
			m,
			"BoreRoof",
			{ x0 = xa, x1 = xb, z0 = -23, z1 = 23 },
			-17,
			3,
			{ { x0 = 97, x1 = 103, z0 = -17, z1 = -11 } },
			C.ConcreteDark
		)
	else
		box(ctx, m, "BoreRoof", xa, xb, -20, -17, -23, 23, C.ConcreteDark)
	end
	local wa, wb = X(90, 150)
	box(ctx, m, "BoreWall", wa, wb, BED, -17, 20, 23, C.Concrete)
	box(ctx, m, "BoreWall", wa, wb, BED, -17, -23, -20, C.Concrete)
	-- Divider with cross passages every 40 (x 105 and 145, 6 wide, 8 high).
	local gaps = {}
	for _, gx in { 105, 145 } do
		local a, b = X(gx - 3, gx + 3)
		table.insert(gaps, { a, b, BED, BED + 8 })
	end
	wallAlongX(ctx, m, "Divider", wa, wb, BED, -20, -2, 2, gaps, C.Concrete)
	-- Maintenance walkways 3 above the bed along the outer walls, ramped at both ends.
	for _, z in { 18.5, -18.5 } do
		local a, b = X(99, 141)
		box(ctx, m, "Walkway", a, b, BED, BED + 3, z - 1.5, z + 1.5, C.SteelDark, Enum.Material.Metal)
		local r0a, r0b = X(91, 99)
		local r1a, r1b = X(141, 149)
		WorldKit.ramp(
			m,
			env.pt(r0a, BED, z),
			env.pt(r0b, BED + 3, z),
			3,
			{ name = "WalkwayRamp", railing = false }
		)
		WorldKit.ramp(
			m,
			env.pt(r1b, BED, z),
			env.pt(r1a, BED + 3, z),
			3,
			{ name = "WalkwayRamp", railing = false }
		)
	end
	-- Portal: head wall over the crown and a trench with stepped retaining walls.
	local pa, pb = X(148, 152)
	box(ctx, m, "PortalHead", pa, pb, -20, -12, -23, 23, C.ConcreteLight)
	WorldKit.sign(
		D,
		at(sign * 152.3, -15, 0, if sign > 0 then "E" else "W"),
		"LOW LINE · FREIGHT",
		Vector2.new(14, 2.4),
		"hazard",
		"No passenger service"
	)
	local tops = if sign > 0 then { -20, -26, -32, -38 } else { -18, -18, -24, -30, -36 }
	local width = if sign > 0 then 10.5 else 15
	local startX = 150
	for i, top in tops do
		local a, b = X(startX + (i - 1) * width, startX + i * width)
		box(ctx, m, "TrenchWall", a, b, BED - 3, top, 20, 23, C.Concrete)
		box(ctx, m, "TrenchWall", a, b, BED - 3, top, -23, -20, C.Concrete)
	end
	local ta, tb = X(150, 150 + width * #tops)
	box(ctx, m, "TrenchBed", ta, tb, BED - 3, BED, -21, 21, C.ConcreteDark)
	-- Lamps in the bore (one pair) and a cart.
	for _, x in { 118, 138 } do
		Structures.lamp(env, D, sign * x, -23, 11, C.LampWarm, 36, false)
		Structures.lamp(env, D, sign * x, -23, -11, C.LampWarm, 36, false)
	end
	zone(ctx, if sign > 0 then "BoreEastZone" else "BoreWestZone", sign * 120, -30, 0, 62, 24, 44, "Corridor")
end

local function buildCart(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local m = WorldKit.model(W, "MaintenanceCart")
	box(ctx, m, "CartBody", 122, 130, BED + 0.8, BED + 3.6, 9.4, 12.6, C.Safety, Enum.Material.Metal)
	box(ctx, m, "CartTool", 123, 125, BED + 3.6, BED + 5.6, 10, 12, C.SteelDark, Enum.Material.Metal)
	for _, x in { 123.5, 128.5 } do
		for _, z in { 9.6, 12.4 } do
			decor(
				D,
				"CartWheel",
				Vector3.new(1.6, 1.6, 0.4),
				at(x, BED + 0.8, z),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	WorldKit.sign(D, at(122.6, BED + 7, 19.7, "S"), "LINE CLOSED", Vector2.new(5, 1.2), "hazard")
end

-- The vent shaft: a 6 x 6 pit from the east bore to a railed head on the surface, with the
-- vertical zipline LowLine.VentShaft.
local function buildVentShaft(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local m = WorldKit.model(W, "VentShaft")
	box(ctx, m, "ShaftWall", 96, 97, -20, 0, -18, -10, C.Concrete)
	box(ctx, m, "ShaftWall", 103, 104, -20, 0, -18, -10, C.Concrete)
	box(ctx, m, "ShaftWall", 97, 103, -20, 0, -18, -17, C.Concrete)
	box(ctx, m, "ShaftWall", 97, 103, -20, 0, -11, -10, C.Concrete)
	Structures.slab(
		env,
		m,
		"VentPlaza",
		{ x0 = 90, x1 = 110, z0 = -24, z1 = -4 },
		0.3,
		1,
		{ { x0 = 96, x1 = 104, z0 = -18, z1 = -10 } },
		C.ConcreteLight
	)
	for _, side in
		{ { 96, -18, 104, -18 }, { 96, -10, 104, -10 }, { 96, -18, 96, -10 }, { 104, -18, 104, -10 } }
	do
		SciFiKit.railing(m, env.pt(side[1], 0.3, side[2]), env.pt(side[3], 0.3, side[4]), 3.4)
	end
	-- Beam over the head with the zip anchors under it; a post beside the bottom anchor.
	for _, x in { 92, 108 } do
		part(m, "VentPost", Vector3.new(1.2, 8, 1.2), at(x, 4.3, -14), C.SteelDark, Enum.Material.Metal)
	end
	part(m, "VentBeam", Vector3.new(17, 1, 1.4), at(100, 8.2, -14), C.SteelDark, Enum.Material.Metal)
	detail(m, "VentHanger", Vector3.new(0.4, 2.4, 0.4), at(100, 6.8, -14), C.SteelDark, Enum.Material.Metal)
	part(
		m,
		"VentBottomPost",
		Vector3.new(0.8, 3.6, 0.8),
		at(97.6, BED + 1.8, -14),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.zipAnchors(env, m, "LowLine.VentShaft", env.pt(98.4, BED + 1.4, -14), env.pt(100, 5.6, -14))
	-- A louvred vent hood around the head and a warning sign.
	for i = 0, 5 do
		decor(D, "Louvre", Vector3.new(8.6, 0.3, 0.3), at(100, 0.8 + i * 0.5, -18.2), C.SteelDark)
	end
	WorldKit.sign(D, at(100, 3.2, -4.4, "S"), "VENT SHAFT 2 · NO ENTRY", Vector2.new(8, 1.6), "hazard")
end

-- ─── Surface: canopy, kiosk, plaza ──────────────────────────────────────────

local function buildSurface(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local m = WorldKit.model(W, "Canopy")
	-- Long white canopy over both stair entrances (60 x 22, roof 10) on thin columns.
	box(ctx, m, "CanopyRoof", -30, 30, 9.2, 10, 26, 48, WHITE, Enum.Material.Metal)
	for _, x in { -30, -10, 10, 30 } do
		for _, z in { 26.6, 47.4 } do
			if not (z < 30 and math.abs(x) > 12 and math.abs(x) < 28) then
				box(
					ctx,
					m,
					"CanopyColumn",
					x - 0.5,
					x + 0.5,
					0,
					9.2,
					z - 0.5,
					z + 0.5,
					WHITE,
					Enum.Material.Metal
				)
			end
		end
	end
	for x = -25, 25, 10 do
		decor(D, "CanopyRib", Vector3.new(0.5, 0.8, 22), at(x, 8.7, 37), C.ConcreteLight)
	end
	for _, x in { -22, 22 } do
		Structures.lamp(env, D, x, 8.6, 37, C.LampCool, 40, false)
	end
	WorldKit.letters(D, at(0, 6.6, 26.3, "S"), "LOW LINE", 2.2, C.SteelDark)
	-- Ticket kiosk between the shafts.
	Structures.building(env, {
		parent = m,
		name = "Kiosk",
		x0 = -8,
		x1 = 8,
		z0 = 29,
		z1 = 38,
		floors = 1,
		floorHeight = 8,
		parapet = 0,
		color = C.ConcreteLight,
		openings = { { side = "S", at = 0, width = 5 }, { side = "N", at = 0, width = 5 } },
		windows = {
			{ side = "E", floors = { 0 }, spacing = 5, width = 3, bottom = 2.5, top = 6, from = 31, to = 36 },
			{ side = "W", floors = { 0 }, spacing = 5, width = 3, bottom = 2.5, top = 6, from = 31, to = 36 },
		},
		lamps = { { x = 0, z = 33.5, floor = 0, color = C.LampWarm } },
	})
	WorldKit.screen(D, at(-4.5, 6, 28.6, "S"), Vector2.new(4.5, 1.8), "FREIGHT ONLY", C.Signal)
	WorldKit.sign(D, at(4.5, 5.2, 28.6, "S"), "SERVICE SUSPENDED", Vector2.new(5, 1.4), "hazard")
	-- Stair entrance signs and bollards.
	for _, sx in { -1, 1 } do
		WorldKit.sign(
			D,
			at(sx * 23, 4.4, 45.9, "N"),
			"LOW LINE · PLATFORMS",
			Vector2.new(6, 1.4),
			"authority",
			"Concourse level -3"
		)
		for _, z in { 58, 62 } do
			box(
				ctx,
				m,
				"Bollard",
				sx * 26 - 0.5,
				sx * 26 + 0.5,
				0,
				2.6,
				z - 0.5,
				z + 0.5,
				C.Safety,
				Enum.Material.Metal
			)
		end
	end
	zone(ctx, "KioskZone", 0, 4, 33.5, 16, 8, 9, "Interior")
end

-- ─── Vent tower ─────────────────────────────────────────────────────────────

local function buildTower(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at = env.at
	local lane1, lane2 = -58, -52
	local ramps = {}
	for _, r in Structures.switchback(-52, 16, lane1, lane2, 3) do
		table.insert(
			ramps,
			{ a = { r.a[2], r.a[1] }, b = { r.b[2], r.b[1] }, width = r.width, level = r.level }
		)
	end
	local lamps = {}
	for f = 0, 2 do
		table.insert(lamps, { x = -52, z = -43, floor = f, color = C.LampCool })
	end
	Structures.building(env, {
		parent = W,
		name = "VentTower",
		x0 = -64,
		x1 = -40,
		z0 = -56,
		z1 = -30,
		floors = 3,
		floorHeight = 10,
		parapet = 3,
		parapetGaps = { S = { { 2, 6 } } },
		color = Color3.fromRGB(150, 152, 150),
		roofColor = C.ConcreteDark,
		openings = { { side = "S", at = lane1, width = 6, bottom = 0, top = 8 } },
		windows = {
			{
				side = "E",
				floors = { 1, 2 },
				spacing = 8,
				width = 3,
				bottom = 3,
				top = 7,
				from = -50,
				to = -36,
			},
		},
		ramps = ramps,
		lamps = lamps,
	})
	-- The core above the balcony (solid, 10 x 12 x 30) and the persistent landmark shell around it.
	local core = WorldKit.model(W, "TowerCore")
	box(ctx, core, "TowerCore", -54, -44, 30, 60, -50, -38, C.ConcreteLight)
	local sil = WorldKit.model(S, "VentTower")
	detail(
		sil,
		"Shell",
		Vector3.new(10.6, 30, 12.6),
		at(-49, 45, -44),
		Color3.fromRGB(176, 178, 174),
		Enum.Material.Concrete
	)
	for i = 0, 6 do
		decor(
			sil,
			"LouvreBand",
			Vector3.new(10.9, 1.4, 12.9),
			at(-49, 33.5 + i * 3.8, -44),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	for _, sx in { -54.2, -43.8 } do
		for _, sz in { -50.2, -37.8 } do
			decor(sil, "Pilaster", Vector3.new(1, 30, 1), at(sx, 45, sz), C.ConcreteLight)
		end
	end
	detail(sil, "Cap", Vector3.new(12, 1.2, 14), at(-49, 60.6, -44), C.ConcreteDark, Enum.Material.Concrete)
	for _, sx in { -53.6, -44.4 } do
		for _, sz in { -49.6, -38.4 } do
			WorldKit.beacon(sil, at(sx, 61.2, sz), RED)
		end
	end
	WorldKit.letters(sil, at(-49, 54, -50.4, "S"), "VENT 1", 3, C.Signal)
	-- Zipline LowLine.TowerOutside: a mast beside the south face with a bridge onto the balcony.
	local mast = WorldKit.model(W, "TowerMast")
	part(mast, "Column", Vector3.new(1.2, 38, 1.2), at(-50, 19, -60.4), C.SteelDark, Enum.Material.Metal)
	Structures.catwalk(env, mast, { x0 = -53, x1 = -47, z0 = -60.8, z1 = -55 }, 30, { "W", "E" }, C.SteelDark)
	Structures.zipAnchors(
		env,
		mast,
		"LowLine.TowerOutside",
		env.pt(-50, 1.2, -59.2),
		env.pt(-50, 33.4, -59.2)
	)
	zone(ctx, "TowerZone", -52, 15, -43, 22, 30, 24, "Interior")
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function LowLineStation.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local env = Structures.env(origin)
	local ctx: Ctx = {
		env = env,
		S = WorldKit.model(structure, "LowLineStation"),
		W = WorldKit.model(streamed or detailParent, "LowLineStation"),
		D = WorldKit.model(detailParent, "LowLineStation"),
	}
	buildHall(ctx)
	buildConcourse(ctx)
	buildShaft(ctx, -1)
	buildShaft(ctx, 1)
	buildBore(ctx, 1)
	buildBore(ctx, -1)
	buildCart(ctx)
	buildVentShaft(ctx)
	buildSurface(ctx)
	buildTower(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 82 -- billboard height above ground (over the vent tower cap)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

local function shaftProbe(sign: number)
	local o, i = sign * 26, sign * 20
	local y0, y1, y2 = MEZZ, MEZZ + SH, MEZZ + 2 * SH
	return {
		name = (if sign > 0 then "East" else "West") .. " stair shaft, surface to the concourse",
		points = {
			{ o, 0, 54 },
			{ o, 0, 44 },
			{ o, 0, 42.4 },
			{ o, y2, 26 },
			{ o, y2, 24.3 },
			{ i, y2, 24.3 },
			{ i, y2, 26 },
			{ i, y1, 42 },
			{ i, y1, 43.5 },
			{ o, y1, 43.5 },
			{ o, y1, 42 },
			{ o, y0, 26 },
			{ o, y0, 24.3 },
			{ o, y0, 22 },
			{ o, y0, 17 },
		},
	}
end

LowLineStation.probes = {
	shaftProbe(1),
	shaftProbe(-1),
	{
		name = "Concourse north strip, west shaft door to the east end bridge",
		points = { { -26, MEZZ, 17 }, { -26, MEZZ, 10 }, { 0, MEZZ, 10 }, { 37, MEZZ, 10 }, { 37, MEZZ, 0 } },
	},
	{
		name = "Concourse cross bridges and the south strip",
		points = {
			{ 20, MEZZ, 10 },
			{ 20, MEZZ, 0 },
			{ 20, MEZZ, -10 },
			{ -20, MEZZ, -10 },
			{ -20, MEZZ, 0 },
			{ -20, MEZZ, 10 },
		},
	},
	{
		name = "Ticket office door",
		points = { { -8, MEZZ, 9 }, { -8, MEZZ, 12 }, { -8, MEZZ, 15 } },
	},
	{
		name = "East end ramp to the platform, along the platform",
		points = {
			{ 37, MEZZ, 0 },
			{ 40, MEZZ, 0 },
			{ 57, PLATFORM, 0 },
			{ 59.5, PLATFORM, 0 },
			{ 59.5, PLATFORM, 4.5 },
			{ 0, PLATFORM, 4.5 },
			{ -59.5, PLATFORM, 4.5 },
			{ -59.5, PLATFORM, 0 },
			{ -80, PLATFORM, 0 },
		},
	},
	{
		name = "West end ramp to the platform",
		points = { { -37, MEZZ, 0 }, { -40, MEZZ, 0 }, { -57, PLATFORM, 0 } },
	},
	{
		name = "South track, hall to the east portal and out",
		points = { { 85, BED, -11 }, { 120, BED, -11 }, { 150, BED, -11 }, { 195, BED, -11 } },
	},
	{
		name = "South track, hall to the west portal and out",
		points = {
			{ -85, BED, -11 },
			{ -120, BED, -11 },
			{ -150, BED, -11 },
			{ -200, BED, -11 },
			{ -235, BED, -11 },
		},
	},
	{
		name = "Cross passage in the east bore",
		points = { { 105, BED, -11 }, { 105, BED, 0 }, { 105, BED, 11 } },
	},
	{
		name = "Cross passage in the west bore",
		points = { { -145, BED, 11 }, { -145, BED, 0 }, { -145, BED, -11 } },
	},
	{
		name = "East bore maintenance walkway",
		points = { { 91, BED, 18.5 }, { 99, BED + 3, 18.5 }, { 141, BED + 3, 18.5 }, { 149, BED, 18.5 } },
	},
	{
		name = "Vent shaft head approach",
		points = { { 100, 0.3, -30 }, { 100, 0.3, -26 }, { 94, 0.3, -20 } },
	},
	{
		name = "Canopy plaza across both shafts",
		points = { { -26, 0, 52 }, { 0, 0, 52 }, { 26, 0, 52 }, { 12, 0, 40 }, { 0, 0, 40 } },
	},
	{
		name = "Kiosk, door to door",
		points = { { 0, 0, 25 }, { 0, 0, 29.5 }, { 0, 0, 33 }, { 0, 0, 37.5 }, { 0, 0, 41 } },
	},
	{
		name = "Vent tower, door to the balcony",
		points = {
			{ -58, 0, -64 },
			{ -58, 0, -54 },
			{ -58, 0, -52 },
			{ -58, 10, -36 },
			{ -58, 10, -34 },
			{ -52, 10, -34 },
			{ -52, 10, -36 },
			{ -52, 20, -52 },
			{ -52, 20, -53.6 },
			{ -58, 20, -53.6 },
			{ -58, 20, -52 },
			{ -58, 30, -36 },
			{ -58, 30, -34 },
		},
	},
	{
		name = "Vent tower balcony ring and the zipline bridge",
		points = {
			{ -58, 30, -34 },
			{ -48, 30, -33 },
			{ -42.5, 30, -33 },
			{ -42.5, 30, -53.5 },
			{ -50, 30, -53.5 },
			{ -50, 30, -58.2 },
		},
	},
}

return LowLineStation
