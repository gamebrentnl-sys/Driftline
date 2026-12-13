--[[
	Pumpline (Medium location, Mid loot)

	The place where the river is caught and turned into the flood canal: a lock chamber with a
	lock gantry, a weir with a screen house, a pump house, two lock-keeper offices and the road
	bridge B4 (spec: docs/specs/map/p2-pumpline.md). Local frame: origin = pad centre at ground
	level, +X east, +Z north. The river arrives from the north-west and ends at the origin; the
	canal leaves to the north-east. Terrain makes the water (Pumpline is a `terrainWater`
	location); the freight line (P0-E) crosses over the origin at deck ~20.

	   z +170
	      west office (-52..-28)   covered walkway (y 12)   east office (34..58)      z 100..116
	                      \                R5 / B4 deck 4           |
	     weir + screen house  \     river  ● origin ●  canal  lock chamber, gantry (NE)
	     (river leg, NW)           \                         /
	                                    pump house (-50..30, -105..-65), pump yard
	   z -170

	Landmark (persistent): the lock gantry, a teal portal frame 62 studs up on two winch houses
	over the chamber, with sweeping beacons. Everything else streams. The deck (30), the house
	roofs (42) and the portal's cross beam are the high point (parapets 3).

	Two helper frames keep the diagonal parts axis-aligned: `cenv` has +Z along the canal
	(+X to the right of the flow, south-east), `renv` has +Z along the river's flow (+X to the
	south-west bank).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local RailPath = require(ReplicatedStorage.Shared.Map.RailPath)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local Structures = require(script.Parent.Structures)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local glow = SciFiKit.glow

local Pumpline = {}

Pumpline.Name = "Pumpline"
Pumpline.Radius = 170

local TEAL = C.AuthorityTeal
local TEAL_STEEL = Color3.fromRGB(44, 118, 128)
local TEAL_DARK = Color3.fromRGB(32, 82, 92)
local PANEL = Color3.fromRGB(196, 204, 200)
local SAND = Color3.fromRGB(176, 160, 118)

-- Canal: (430, 430) -> (800, 700). River's last leg: (100, 650) -> (430, 430).
local CANAL_YAW = math.atan2(370 / 458.04, 270 / 458.04)
local RIVER_YAW = math.atan2(330 / 396.61, -220 / 396.61)

-- Frame (x, z) -> pad-local (X, Z) for a frame rotated by `yaw`.
local function toPad(yaw: number, x: number, z: number): (number, number)
	local s, c = math.sin(yaw), math.cos(yaw)
	return x * c + z * s, -x * s + z * c
end

-- Probe points in the two helper frames, as pad-local points.
local function cp(x: number, y: number, z: number): { number }
	local px, pz = toPad(CANAL_YAW, x, z)
	return { px, y, pz }
end
local function rp(x: number, y: number, z: number): { number }
	local px, pz = toPad(RIVER_YAW, x, z)
	return { px, y, pz }
end

-- Road bridge B4 axis (bisector of R5's last two legs at the crossing) and its sideways direction.
local AX, AZ = 0.2, 0.98
local RX, RZ = 0.98, -0.2

local GATE1, GATE2 = 52, 172 -- lock gates along the canal (canal frame z)
local DECK = 30 -- gantry deck
local ROOF = 42 -- winch house roofs

type Ctx = {
	env: Structures.Env,
	cenv: Structures.Env,
	renv: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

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

local function audio(model: Instance, cue: string)
	model:SetAttribute("Cue", cue)
	model:AddTag("DriftlineAudioSource")
end

-- Slab whose top surface runs through a and b (a deck or an approach ramp).
local function deckBetween(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material
): Part
	local length = (b - a).Magnitude
	local cframe = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -thickness / 2, 0)
	return part(parent, name, Vector3.new(width, thickness, length), cframe, color, material)
end

-- Ladder painted on a wall face (paint only; the chamber is left by ramps).
local function paintedLadder(ctx: Ctx, x: number, y: number, z: number, height: number)
	decor(ctx.D, "Ladder", Vector3.new(0.3, height, 1.6), ctx.cenv.at(x, y, z), C.Rust, Enum.Material.Metal)
end

-- ─── Lock chamber ───────────────────────────────────────────────────────────

local function buildLock(ctx: Ctx)
	local cenv, W, D = ctx.cenv, ctx.W, ctx.D
	local at, pt, box = cenv.at, cenv.pt, cenv.box
	local lock = WorldKit.model(W, "Lock")

	-- Walkways over both gates (deck 1.5, like the chamber's wall tops).
	for _, z in { GATE1, GATE2 } do
		Structures.catwalk(
			cenv,
			lock,
			{ x0 = -26, x1 = 26, z0 = z - 2.5, z1 = z + 2.5 },
			1.5,
			{ "S", "N" },
			TEAL_DARK
		)
	end
	-- Gate 1 stands open: both leaves folded against the walls.
	for _, side in { -1, 1 } do
		part(
			lock,
			"Gate1Leaf",
			Vector3.new(1.6, 8.9, 14),
			at(side * 17.2, -4.05, GATE1),
			TEAL_DARK,
			Enum.Material.Metal
		)
	end
	-- Gate 2 is stuck half shut (fault tag): the left leaf closed, the right leaf jammed at 60 degrees.
	part(
		lock,
		"Gate2LeafClosed",
		Vector3.new(18, 8.9, 1.6),
		at(-9, -4.05, GATE2),
		TEAL_DARK,
		Enum.Material.Metal
	)
	part(
		lock,
		"Gate2LeafJammed",
		Vector3.new(1.6, 8.9, 16),
		at(14, -4.05, GATE2 + 6.93) * CFrame.Angles(0, -math.rad(30), 0),
		TEAL_DARK,
		Enum.Material.Metal
	)
	WorldKit.sign(
		D,
		at(0, 3.4, GATE2 - 2.7),
		"GATE 2 · FAULT",
		Vector2.new(9, 2.2),
		"hazard",
		"Locked out · MHA Operations"
	)
	WorldKit.sign(
		D,
		at(-2, 3.4, GATE1 - 2.7),
		"MHA · KOLK 1",
		Vector2.new(8, 1.8),
		"authority",
		"Meridian Hydraulic Authority"
	)
	-- Ladders painted into both walls, flood marks and the water line.
	for i = 0, 5 do
		for _, side in { -1, 1 } do
			paintedLadder(ctx, side * 17.9, -3.3, 64 + i * 18, 10.4)
		end
	end
	for _, side in { -1, 1 } do
		local face = if side < 0 then "E" else "W"
		for _, mark in { { "'71", -2.4, 128 }, { "'84", 0, 146 } } do
			WorldKit.letters(D, at(side * 17.8, mark[2], mark[3], face), mark[1], 1.6, C.Warning)
		end
		decor(
			D,
			"WaterLine",
			Vector3.new(0.1, 0.35, 118),
			at(side * 17.95, -6.1, 111),
			C.Rust,
			Enum.Material.Metal
		)
	end
	-- Silt blocks on the chamber floor (low cover, under water).
	for _, b in { { -12, -6, 90, 96 }, { 6, 12, 128, 134 }, { -10, -4, 148, 154 }, { 4, 10, 64, 70 } } do
		box(lock, "SiltBlock", b[1], b[2], -8.5, -6.7, b[3], b[4], C.ConcreteDark, Enum.Material.Concrete)
	end
	-- Chamber ramp on the right wall up to a gangway over the wall (the other ways out are the
	-- canal ramp B5 and the river end).
	WorldKit.ramp(lock, pt(15, -8.5, 85), pt(15, 1.5, 69.6), 5, { name = "ChamberRamp" })
	Structures.catwalk(
		cenv,
		lock,
		{ x0 = 11, x1 = 25, z0 = 63.4, z1 = 69.6 },
		1.5,
		{ "S", "W", { "N", 18.5, 25 } },
		TEAL_DARK
	)
	-- Light masts on the banks and a hoist on gate 1.
	for _, p in { { -24.5, 60 }, { 24.5, 164 } } do
		WorldKit.floodMast(D, at(p[1], 0, p[2]), 14)
	end
	WorldKit.hoistDrum(lock, at(21, 1.5, GATE1 + 0.0), C.Safety)
	audio(lock, "Water")
end

-- ─── Lock gantry (the landmark) ─────────────────────────────────────────────

-- One leg (stair tower, 3 floors of 10) with a winch house on top (30 -> 42).
local function buildGantryLeg(ctx: Ctx, sign: number)
	local cenv, W = ctx.cenv, ctx.W
	local x0, x1 = if sign > 0 then 16 else -30, if sign > 0 then 30 else -16
	local outer, inner = if sign > 0 then "E" else "W", if sign > 0 then "W" else "E"
	local name = if sign > 0 then "South" else "North"
	-- Lane 1 (outer) takes flights 0 and 2, lane 2 (inner) flight 1; the stairwell above the
	-- top flight is in the outer lane, so the inner lane stays walkable on the house floor.
	local laneOuter, laneInner = sign * 26, sign * 20
	local ramps = {}
	for _, r in Structures.switchback(102, 16, laneOuter, laneInner, 3) do
		table.insert(
			ramps,
			{ a = { r.a[2], r.a[1] }, b = { r.b[2], r.b[1] }, width = r.width, level = r.level }
		)
	end
	local lamps = {}
	for f = 0, 2 do
		table.insert(lamps, { x = sign * 23, z = 110, floor = f, color = C.LampCool })
	end
	Structures.building(cenv, {
		parent = W,
		name = "GantryLeg" .. name,
		x0 = x0,
		x1 = x1,
		z0 = 98,
		z1 = 122,
		floors = 3,
		floorHeight = 10,
		parapet = 0,
		color = TEAL_STEEL,
		material = Enum.Material.Metal,
		jointSpacing = 10,
		openings = {
			{ side = "S", at = laneOuter },
			{ side = outer, at = 117 },
		},
		windows = {
			{
				side = outer,
				floors = { 1, 2 },
				spacing = 7,
				width = 3,
				bottom = 3,
				top = 7,
				from = 104,
				to = 120,
			},
		},
		ramps = ramps,
		lamps = lamps,
	})
	-- Winch house: floor 30, roof 42 (3 parapet). The roof is reached by a ramp from the deck (see
	-- buildGantry), which lands in a parapet gap in the inner wall; the north house also has a gap
	-- in its outer wall for the zipline bridge.
	local gaps = if sign < 0 then { E = { { -3.5, 6 } }, W = { { 0, 6 } } } else { W = { { -3.5, 6 } } }
	Structures.building(cenv, {
		parent = W,
		name = "WinchHouse" .. name,
		x0 = x0,
		x1 = x1,
		z0 = 98,
		z1 = 122,
		baseY = DECK,
		floors = 1,
		floorHeight = 12,
		groundSlab = false,
		color = TEAL,
		material = Enum.Material.Metal,
		jointSpacing = 9,
		openings = { { side = inner, at = if sign > 0 then 106 else 113 } },
		windows = {
			{
				side = outer,
				floors = { 0 },
				spacing = 7,
				width = 3,
				bottom = 4,
				top = 9,
				from = 104,
				to = 118,
			},
			{
				side = "S",
				floors = { 0 },
				spacing = 7,
				width = 3,
				bottom = 4,
				top = 9,
				from = x0 + 4,
				to = x1 - 4,
			},
		},
		parapetGaps = gaps,
		lamps = { { x = sign * 26, z = 110, floor = 0, color = C.LampWarm } },
	})
	-- Machinery in the house (cover on the roof lane: the winch drum).
	WorldKit.hoistDrum(W, cenv.at(sign * 26.4, DECK, 112), C.Safety)
end

local function buildGantry(ctx: Ctx)
	local cenv, W, D, S = ctx.cenv, ctx.W, ctx.D, ctx.S
	local at, pt = cenv.at, cenv.pt
	buildGantryLeg(ctx, 1)
	buildGantryLeg(ctx, -1)
	-- Deck between the houses: a 12-wide catwalk over the chamber.
	local deck = Structures.catwalk(
		cenv,
		W,
		{ x0 = -16, x1 = 16, z0 = 104, z1 = 116 },
		DECK,
		{ "S", "N" },
		TEAL_DARK
	)
	deck.Name = "GantryDeck"
	-- Ramps from the deck up to both house roofs (they land in the inner parapet gaps).
	WorldKit.ramp(W, pt(-1.1, DECK, 113.5), pt(16, ROOF, 113.5), 5, { name = "RoofRampSouth" })
	WorldKit.ramp(W, pt(1.1, DECK, 106.5), pt(-16, ROOF, 106.5), 5, { name = "RoofRampNorth" })
	-- Vertical zipline GantryNorth on the north (left) leg: a mast beside the leg, a bridge to the roof.
	local mast = WorldKit.model(W, "GantryNorthMast")
	part(mast, "Column", Vector3.new(1.2, 46, 1.2), at(-35.6, 23, 110), C.SteelDark, Enum.Material.Metal)
	Structures.catwalk(
		cenv,
		mast,
		{ x0 = -35.6, x1 = -30, z0 = 107, z1 = 113 },
		ROOF,
		{ "S", "N" },
		TEAL_DARK
	)
	Structures.zipAnchors(cenv, mast, "Pumpline.GantryNorth", pt(-34.4, 1.2, 110), pt(-34.4, ROOF + 3.4, 110))

	-- Persistent silhouette: corner buttresses, girders under the deck, the portal frame and beacons.
	local sil = WorldKit.model(S, "Gantry")
	for _, sx in { -31, -15, 15, 31 } do
		for _, z in { 97.2, 122.8 } do
			part(sil, "Buttress", Vector3.new(1.6, 44, 1.6), at(sx, 22, z), TEAL_STEEL, Enum.Material.Metal)
		end
	end
	for _, z in { 105, 115 } do
		part(
			sil,
			"DeckGirder",
			Vector3.new(34, 2.6, 1.2),
			at(0, DECK - 2.1, z),
			TEAL_STEEL,
			Enum.Material.Metal
		)
	end
	for _, sx in { -27.5, 27.5 } do
		part(sil, "PortalPost", Vector3.new(2, 20, 2), at(sx, ROOF + 10, 110), TEAL, Enum.Material.Metal)
		WorldKit.beacon(sil, at(sx, ROOF + 20, 110), C.Signal)
	end
	part(sil, "PortalBeam", Vector3.new(58, 2.2, 2.4), at(0, ROOF + 19, 110), TEAL, Enum.Material.Metal)
	part(
		sil,
		"PortalBrace",
		Vector3.new(58, 1.2, 1.2),
		at(0, ROOF + 10, 110),
		TEAL_STEEL,
		Enum.Material.Metal
	)
	WorldKit.letters(sil, at(0, DECK - 2.1, 104.3, "S"), "MHA", 2.2)
	WorldKit.letters(sil, at(0, DECK - 2.1, 115.7, "N"), "MHA", 2.2)
	-- The motor lifted out of a pump, hanging from the portal beam (story prop, above head height).
	local hook = WorldKit.model(D, "HangingMotor")
	for _, dx in { -1.6, 1.6 } do
		decor(
			hook,
			"Cable",
			Vector3.new(0.2, 11, 0.2),
			at(dx, ROOF + 13.5, 110),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	detail(
		hook,
		"Motor",
		Vector3.new(7, 4.4, 4.4),
		at(0, ROOF + 6.5, 110),
		TEAL_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	detail(hook, "Hook", Vector3.new(3.6, 0.8, 1), at(0, ROOF + 9.2, 110), C.Safety, Enum.Material.Metal)
	-- Lighting zones.
	for _, sign in { -1, 1 } do
		zone(ctx, cenv, "GantryLegZone", sign * 23, 15, 110, 14, 30, 24, "Corridor")
		zone(ctx, cenv, "WinchHouseZone", sign * 23, DECK + 6, 110, 14, 12, 24, "ControlRoom")
	end
end

-- ─── Road bridge B4 ─────────────────────────────────────────────────────────

local function buildBridge(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local function bp(t: number, w: number, y: number): Vector3
		return env.pt(t * AX + w * RX, y, t * AZ + w * RZ)
	end
	local bridge = WorldKit.model(W, "BridgeB4")
	bridge:SetAttribute("DriftlineCrossing", "B4")
	-- Water runs from t -37 to 44 along the axis; the deck (y 4) spans t -44..50, approaches at 14 degrees.
	deckBetween(bridge, "Deck", bp(-44, 0, 4), bp(50, 0, 4), 24, 2.4, C.Asphalt, Enum.Material.Asphalt)
	deckBetween(
		bridge,
		"ApproachSouth",
		bp(-60, 0, 0),
		bp(-44, 0, 4),
		24,
		2.4,
		C.Asphalt,
		Enum.Material.Asphalt
	)
	deckBetween(
		bridge,
		"ApproachNorth",
		bp(50, 0, 4),
		bp(66, 0, 0),
		24,
		2.4,
		C.Asphalt,
		Enum.Material.Asphalt
	)
	-- 3-stud parapets along the span, steel girders under the deck.
	for _, w in { -11.6, 11.6 } do
		local a, b = bp(-44, w, 4), bp(50, w, 4)
		part(
			bridge,
			"Parapet",
			Vector3.new(0.9, 3, 94),
			CFrame.lookAt((a + b) / 2 + Vector3.new(0, 1.5, 0), b + Vector3.new(0, 1.5, 0)),
			C.Concrete,
			Enum.Material.Concrete
		)
		WorldKit.beam(D, a - Vector3.new(0, 2.2, 0), b - Vector3.new(0, 2.2, 0), 2.2, TEAL_DARK, false)
	end
	for _, t in { -20, 3, 26 } do
		WorldKit.beam(D, bp(t, -9, 1.6), bp(t, 9, 1.6), 1.4, C.SteelDark, false)
	end
	decor(
		D,
		"CentreLine",
		Vector3.new(0.4, 0.05, 94),
		CFrame.lookAt((bp(-44, 0, 4.07) + bp(50, 0, 4.07)) / 2, bp(50, 0, 4.07)),
		C.Safety,
		Enum.Material.SmoothPlastic
	)
	-- Cover on the deck: a stalled MHA service truck and staggered jersey barriers.
	local yaw = math.atan2(-AZ, AX)
	local truck = WorldKit.model(bridge, "StalledTruck")
	local tbase = CFrame.new(bp(8, -6, 4)) * CFrame.Angles(0, yaw, 0)
	part(
		truck,
		"Bed",
		Vector3.new(11, 3.4, 4.6),
		tbase * CFrame.new(-1.5, 2.1, 0),
		TEAL_STEEL,
		Enum.Material.Metal
	)
	part(
		truck,
		"Cab",
		Vector3.new(3.6, 4.6, 4.6),
		tbase * CFrame.new(5.2, 2.5, 0),
		C.Safety,
		Enum.Material.Metal
	)
	for _, p in { { -14, 6 }, { 22, -6 }, { 38, 6 } } do
		WorldKit.barrier(bridge, CFrame.new(bp(p[1], p[2], 4)) * CFrame.Angles(0, yaw + math.pi / 2, 0), 7)
	end
	WorldKit.sign(
		D,
		CFrame.lookAt(bp(3, -12.2, 5.6), bp(3, -20, 5.6)),
		"B4 · PUMPLINE",
		Vector2.new(9, 1.8),
		"authority"
	)
	for _, p in { { -52, -11 }, { 58, 11 } } do
		WorldKit.floodMast(D, CFrame.new(bp(p[1], p[2], 0)) * CFrame.Angles(0, yaw, 0), 13)
	end
end

-- Under the freight line's deck (P0-E): it crosses the river end on a steel truss (Rail skips its
-- piers over water), so Pumpline adds the girders. Samples come from RailPath.
local function buildRailTruss(ctx: Ctx)
	local env, D = ctx.env, ctx.D
	local pad = { x = 430, z = 430 }
	local pts = {}
	for _, s in RailPath.samples() do
		local lx, lz = s.x - pad.x, s.z - pad.z
		if math.abs(lx) < 60 and math.abs(lz) < 60 and s.ground < -3 then
			table.insert(pts, { lx, s.deck, lz, s.dx, s.dz })
		end
	end
	if #pts < 2 then
		return
	end
	local first, last = pts[1], pts[#pts]
	-- Anchor the truss at the piers just outside the water.
	local prev = { first[1] - first[4] * 30, first[2], first[3] - first[5] * 30 }
	local nxt = { last[1] + last[4] * 30, last[2], last[3] + last[5] * 30 }
	local path = { prev }
	for _, point in pts do
		table.insert(path, point)
	end
	table.insert(path, nxt)
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		if math.abs(a[1] - b[1]) + math.abs(a[3] - b[3]) > 1 then
			local dx, dz = b[1] - a[1], b[3] - a[3]
			local len = math.sqrt(dx * dx + dz * dz)
			local nx, nz = -dz / len, dx / len
			for _, side in { -5.5, 5.5 } do
				WorldKit.truss(
					D,
					env.pt(a[1] + nx * side, a[2] - 6.2, a[3] + nz * side),
					env.pt(b[1] + nx * side, b[2] - 6.2, b[3] + nz * side),
					6.2,
					C.SteelDark
				)
			end
		end
	end
end

-- ─── Weir and screen house (river leg) ──────────────────────────────────────

local function buildWeir(ctx: Ctx)
	local renv, W, D = ctx.renv, ctx.W, ctx.D
	local at, pt, box = renv.at, renv.pt, renv.box
	local weir = WorldKit.model(W, "Weir")
	-- Stepped concrete weir across the river (crest just above the water at -4).
	box(weir, "WeirCrest", -37, 37, -7, -3.2, -112, -109, C.Concrete, Enum.Material.Concrete)
	box(weir, "WeirStep1", -37, 37, -7, -4.8, -109, -105, C.ConcreteWet, Enum.Material.Concrete)
	box(weir, "WeirStep2", -37, 37, -7, -5.8, -105, -101, C.ConcreteWet, Enum.Material.Concrete)
	-- Walkway at 2 over the crest, with ramps down to both banks.
	Structures.catwalk(
		renv,
		weir,
		{ x0 = -44, x1 = 44, z0 = -118.5, z1 = -114.5 },
		2,
		{ "S", "N" },
		TEAL_DARK
	)
	Structures.supports(renv, weir, -40, 40, -116.5, 1.2, 20, -6.5)
	for _, side in { -1, 1 } do
		WorldKit.ramp(weir, pt(side * 49, 0, -116.5), pt(side * 44, 2, -116.5), 4, { name = "WeirRamp" })
	end
	-- Trash screen bars upstream of the crest, a surge mark and the MHA plate.
	for i = -9, 9 do
		decor(
			D,
			"ScreenBar",
			Vector3.new(0.3, 7.6, 0.3),
			at(i * 3.6, -3, -122),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	WorldKit.letters(D, at(0, 1.2, -112.2, "S"), "'71", 1.5, C.Warning)
	WorldKit.sign(D, at(-22, 3.8, -118.8), "WEIR 2 · MHA", Vector2.new(8, 1.6), "authority")
	for _, x in { -30, 30 } do
		WorldKit.floodMast(D, at(x, 2, -118.6), 11)
	end
	-- Screen house on the south bank: one floor, rake carriage, screen drum and cabinets.
	local house = Structures.building(renv, {
		parent = W,
		name = "ScreenHouse",
		x0 = 53,
		x1 = 77,
		z0 = -137,
		z1 = -111,
		floors = 1,
		floorHeight = 10,
		color = PANEL,
		material = Enum.Material.Concrete,
		jointSpacing = 10,
		openings = {
			{ side = "W", at = -116.5 },
			{ side = "E", at = -116.5 },
			{ side = "S", at = 65 },
			{ side = "N", at = 65 },
		},
		windows = {
			{
				side = "E",
				floors = { 0 },
				spacing = 7,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = -134,
				to = -124,
			},
		},
		lamps = {
			{ x = 60, z = -124, floor = 0, color = C.LampCool },
			{ x = 71, z = -124, floor = 0, color = C.LampCool },
		},
	})
	box(house, "RakeCarriage", 55, 61, 0, 3.4, -131, -124, TEAL_DARK, Enum.Material.Metal)
	part(
		house,
		"ScreenDrum",
		Vector3.new(12, 6, 6),
		at(70, 4, -129) * CFrame.Angles(0, math.pi / 2, 0),
		C.Steel,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	WorldKit.cabinets(house, at(58, 0, -135.4, "S"), 2)
	zone(ctx, renv, "ScreenHouseZone", 65, 5, -124, 24, 10, 26, "Interior")
	-- Sandbags along the north bank where the river overtopped.
	for i = 0, 4 do
		local z = -75 + i * 11
		part(
			weir,
			"Sandbags",
			Vector3.new(8, 1.7, 1.6),
			at(-47, 0.85, z) * CFrame.Angles(0, math.rad(8), 0),
			SAND,
			Enum.Material.Fabric
		)
	end
	audio(weir, "Water")
end

-- ─── Pump house (south-east bank, between the freight line and the canal) ───

local function buildPumpHouse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local lamps = {}
	for _, x in { 82, 102, 122 } do
		table.insert(lamps, { x = x, z = -17, floor = 0, color = C.LampCool })
	end
	table.insert(lamps, { x = 102, z = -38, floor = 0, color = C.LampCool })
	local house = Structures.building(env, {
		parent = W,
		name = "PumpHouse",
		x0 = 62,
		x1 = 142,
		z0 = -45,
		z1 = -5,
		floors = 2,
		floorHeight = 12,
		slabLevels = { 2 },
		color = C.Concrete,
		material = Enum.Material.Concrete,
		jointSpacing = 12,
		openings = {
			{ side = "W", at = -25, width = 10, top = 11 },
			{ side = "S", at = 92 },
			{ side = "S", at = 112 },
			{ side = "E", at = -38 },
			{ side = "N", at = 82 },
		},
		windows = {
			{ side = "N", floors = { 1 }, spacing = 9, width = 5, bottom = 3, top = 9, from = 70, to = 134 },
			{ side = "S", floors = { 1 }, spacing = 9, width = 5, bottom = 3, top = 9, from = 70, to = 134 },
		},
		parapetGaps = { E = { { 12, 6 } } },
		lamps = lamps,
	})
	-- Three big pumps (hard cover) with intake pipes out of the north wall toward the canal.
	for i, x in { 82, 102, 122 } do
		WorldKit.pumpHousing(house, at(x, 0, -28), 14, 6, TEAL)
		WorldKit.valveWheel(D, at(x + 8.4, 3.6, -28), 2.4)
		SciFiKit.pipe(D, { pt(x, 4.5, -22), pt(x, 4.5, -3), pt(x, 2.5, 12) }, 2.4, C.Steel)
		if i == 3 then
			WorldKit.steam(D, at(x, 8.5, -32), 5)
		end
	end
	-- Internal ramp (west wall) up to the control gallery at 12.
	WorldKit.ramp(house, pt(67, 0, -40), pt(67, 12, -22.9), 5, { name = "GalleryRamp" })
	local gallery = Structures.catwalk(
		env,
		house,
		{ x0 = 63, x1 = 70, z0 = -23, z1 = -6.2 },
		12,
		{ { "E", -23, -12 } },
		TEAL_DARK
	)
	gallery.Name = "GalleryWest"
	Structures.catwalk(
		env,
		house,
		{ x0 = 63, x1 = 140.8, z0 = -12, z1 = -6.2 },
		12,
		{ { "S", 70, 140.8 } },
		TEAL_DARK
	)
	Structures.supports(env, house, 72, 136, -9, 11.2, 16, 0)
	-- Control gallery: a console bank and the survey desk.
	SciFiKit.console(house, at(92, 12, -7.2, "N"), 6)
	WorldKit.screen(D, at(120, 16, -5.6, "N"), Vector2.new(9, 3.4), "PUMP 1-3 · FLOW", TEAL)
	WorldKit.cabinets(house, at(122, 12, -7, "N"), 2)
	WorldKit.cabinets(house, at(82, 0, -43.4, "N"), 3)
	-- Exterior stair up the east wall to the roof (24, parapet 3, gap at the top).
	WorldKit.ramp(house, pt(145, 0, -50.3), pt(145, 24, -16), 5, { name = "RoofStair" })
	Structures.catwalk(
		env,
		house,
		{ x0 = 141.5, x1 = 148, z0 = -16, z1 = -10 },
		24,
		{ "N", { "E", -16, -10 } },
		TEAL_DARK
	)
	Structures.supports(env, house, 142.3, 147.7, -13, 23.2, 5.4, 0)
	-- Roof: vent stacks (cover).
	for _, x in { 82, 102, 122 } do
		part(house, "VentStack", Vector3.new(3, 3.4, 3), at(x, 25.7, -25), C.Galvanized, Enum.Material.Metal)
	end
	WorldKit.sign(
		D,
		at(102, 8.4, -45.6, "S"),
		"MHA · PUMP HOUSE 1",
		Vector2.new(14, 2.4),
		"authority",
		"Pumpline"
	)
	-- Yard: fuel tank, transformer, pallets and barriers.
	Structures.tank(env, W, 80, -62, 9, 7, C.Rust)
	Structures.transformer(env, W, 106, -62, math.pi / 2)
	box(W, "PalletStack", 118, 123, 0, 3.2, -64, -58, C.Safety, Enum.Material.Wood)
	for _, p in { { 92, -54 }, { 114, -54 } } do
		WorldKit.barrier(W, at(p[1], 0, p[2]), 8)
	end
	WorldKit.floodMast(D, at(94, 0, -50), 14)
	WorldKit.floodMast(D, at(136, 0, 0), 14)
	zone(ctx, env, "PumpHouseZone", 102, 12, -25, 80, 24, 40, "Interior")
	audio(house, "Pump")
end

-- ─── Lock-keeper offices and the covered walkway ────────────────────────────

-- A one-floor office. Its roof ramp climbs along the west wall and lands in a parapet gap.
local function buildOffice(ctx: Ctx, name: string, x0: number, x1: number, gapAt: number, gapWidth: number)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local box = env.box
	local cx = (x0 + x1) / 2
	local rampX = x0 - 3
	local landingZ1 = gapAt + gapWidth / 2
	local walkSide = if name == "OfficeWest" then "E" else "W"
	local gaps: { [string]: { { number } } } = { W = { { -(gapAt - 108), gapWidth } } }
	if walkSide == "W" then
		table.insert(gaps.W, { 0, 6 })
	else
		gaps.E = { { 0, 6 } }
	end
	local office = Structures.building(env, {
		parent = W,
		name = name,
		x0 = x0,
		x1 = x1,
		z0 = 100,
		z1 = 116,
		floors = 1,
		floorHeight = 12,
		color = PANEL,
		material = Enum.Material.Concrete,
		jointSpacing = 8,
		openings = {
			{ side = "S", at = cx },
			{ side = "N", at = cx },
			{ side = walkSide, at = 108 },
		},
		windows = {
			{
				side = "S",
				floors = { 0 },
				spacing = 6,
				width = 3,
				bottom = 3.5,
				top = 9,
				from = x0 + 4,
				to = x1 - 4,
			},
			{
				side = "N",
				floors = { 0 },
				spacing = 6,
				width = 3,
				bottom = 3.5,
				top = 9,
				from = x0 + 4,
				to = x1 - 4,
			},
		},
		parapetGaps = gaps,
		lamps = {
			{ x = cx - 5, z = 108, floor = 0, color = C.LampWarm },
			{ x = cx + 5, z = 108, floor = 0, color = C.LampWarm },
		},
	})
	-- Furniture: desks and cabinets (cover), a status screen.
	box(office, "Desk", cx - 8, cx - 2, 0, 2.6, 103, 105.4, C.ConcreteDark, Enum.Material.Wood)
	box(office, "Desk", cx + 2, cx + 8, 0, 2.6, 111, 113.4, C.ConcreteDark, Enum.Material.Wood)
	WorldKit.cabinets(office, env.at(cx + 8, 0, 115.2, "N"), 2)
	WorldKit.screen(D, env.at(cx - 5, 6, 100.7, "N"), Vector2.new(5, 2.8), "LOCK LEVELS", TEAL)
	-- Exterior ramp up the west wall to the roof (12) with a landing at the parapet gap.
	WorldKit.ramp(office, env.pt(rampX, 0, 83.9), env.pt(rampX, 12, 101), 5, { name = "RoofRamp" })
	Structures.catwalk(
		env,
		office,
		{ x0 = rampX - 2.5, x1 = x0 + 0.5, z0 = 101, z1 = landingZ1 },
		12,
		{ "N", "W" },
		TEAL_DARK
	)
	Structures.supports(env, office, rampX - 1.8, x0 - 0.7, (101 + landingZ1) / 2, 11.2, 5, 0)
	WorldKit.sign(D, env.at(cx, 9.2, 99.4, "S"), "LOCK KEEPER", Vector2.new(9, 1.8), "authority", name)
	zone(ctx, env, name .. "Zone", cx, 6, 108, x1 - x0, 12, 16, "BrightInterior")
end

local function buildOffices(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	buildOffice(ctx, "OfficeWest", -52, -28, 103.5, 5)
	buildOffice(ctx, "OfficeEast", 34, 58, 103, 4)
	-- Covered walkway between the roofs (floor 12) over the road: 6 wide, walls with window slots.
	local walk = WorldKit.model(W, "CoveredWalkway")
	Structures.catwalk(env, walk, { x0 = -28, x1 = 34, z0 = 105, z1 = 111 }, 12, nil, TEAL_DARK)
	local slots = {}
	for i = -2, 2 do
		table.insert(slots, { center = i * 12, width = 6, bottom = 2.6, top = 6 })
	end
	for _, side in { { 105, "S" }, { 111, "N" } } do
		WorldKit.wall(walk, at(3, 12, side[1], side[2]), 62, 8, 1, slots, {
			name = "WalkwayWall",
			color = TEAL_STEEL,
			material = Enum.Material.Metal,
			noCap = true,
			jointSpacing = 20,
		})
	end
	Structures.slab(
		env,
		walk,
		"WalkwayRoof",
		{ x0 = -28, x1 = 34, z0 = 105, z1 = 111 },
		20.8,
		0.8,
		nil,
		TEAL_DARK
	)
	for _, x in { -6, 25 } do
		for _, z in { 104.4, 111.6 } do
			part(
				walk,
				"WalkwayColumn",
				Vector3.new(1.4, 12, 1.4),
				at(x, 6, z),
				C.ConcreteDark,
				Enum.Material.Concrete
			)
		end
	end
	Structures.lamp(env, walk, -2, 19.6, 108, C.LampWarm)
	Structures.lamp(env, walk, 18, 19.6, 108, C.LampWarm)
	zone(ctx, env, "WalkwayZone", 3, 16, 108, 62, 8, 6, "Corridor")
	-- North-bank storytelling: a sandbag line where the river overtopped.
	for i = 0, 3 do
		part(
			W,
			"Sandbags",
			Vector3.new(7, 1.7, 1.6),
			at(-24 + i * 9, 0.85, 124 + (i % 2) * 3),
			SAND,
			Enum.Material.Fabric
		)
	end
	WorldKit.floodMast(D, at(-18, 0, 120), 13)
	WorldKit.floodMast(D, at(28, 0, 120), 13)
end

-- ─── East pipe yard and the valve shed ──────────────────────────────────────

local function buildYards(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, box = env.at, env.box
	local yard = WorldKit.model(W, "PipeYard")
	-- Lengths of intake pipe on cradles (cover), two containers of sluice parts, a transformer.
	for i = 0, 4 do
		local z = -80 + i * 5.5
		part(
			yard,
			"PipeSection",
			Vector3.new(14, 3.2, 3.2),
			at(118 + (i % 2) * 5, 1.8, z) * CFrame.Angles(0, math.rad(i * 3), 0),
			TEAL_STEEL,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		box(yard, "Cradle", 117 + (i % 2) * 5, 120 + (i % 2) * 5, 0, 0.6, z - 1, z + 1, C.ConcreteDark)
	end
	WorldKit.container(yard, at(138, 0, -68) * CFrame.Angles(0, math.rad(90), 0), TEAL_DARK, "MHA-0417")
	WorldKit.container(yard, at(138, 0, -56) * CFrame.Angles(0, math.rad(84), 0), C.Rust, "MHA-0233")
	Structures.transformer(env, yard, 112, -88, math.pi)
	box(yard, "SluiceParts", 140, 146, 0, 3.4, -88, -82, C.Safety, Enum.Material.Metal)
	WorldKit.floodMast(D, at(124, 0, -60), 14)
	-- Surge warning posts along the canal's right bank.
	for i = 0, 3 do
		decor(
			D,
			"SurgePost",
			Vector3.new(0.5, 6, 0.5),
			at(70 + i * 22, 3, 0 + i * 8),
			C.Safety,
			Enum.Material.Metal
		)
	end
	-- West of the origin: a small valve shed on the south bank of the river.
	local shed = WorldKit.model(W, "ValveShed")
	Structures.building(env, {
		parent = shed,
		name = "ValveShedBox",
		x0 = -92,
		x1 = -76,
		z0 = -22,
		z1 = -8,
		floors = 1,
		floorHeight = 9,
		color = C.ConcreteLight,
		material = Enum.Material.Concrete,
		openings = { { side = "N", at = -84 }, { side = "E", at = -15 } },
		lamps = { { x = -84, z = -15, floor = 0, color = C.LampWarm } },
	})
	WorldKit.valveWheel(D, at(-83, 3.4, -22.5, "S"), 3)
	zone(ctx, env, "ValveShedZone", -84, 4.5, -15, 16, 9, 14, "Interior")
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function Pumpline.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		cenv = Structures.env(origin * CFrame.Angles(0, CANAL_YAW, 0)),
		renv = Structures.env(origin * CFrame.Angles(0, RIVER_YAW, 0)),
		S = WorldKit.model(structure, "Pumpline"),
		W = WorldKit.model(streamed or detailParent, "Pumpline"),
		D = WorldKit.model(detailParent, "Pumpline"),
	}
	buildLock(ctx)
	buildGantry(ctx)
	buildBridge(ctx)
	buildRailTruss(ctx)
	buildWeir(ctx)
	buildPumpHouse(ctx)
	buildOffices(ctx)
	buildYards(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 85 -- billboard height above ground (over the gantry portal)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

local function bp(t: number, w: number, y: number): { number }
	return { t * AX + w * RX, y, t * AZ + w * RZ }
end

local function gantryProbes(sign: number, name: string)
	local o, i = sign * 26, sign * 20 -- outer / inner stair lane
	local doorZ = if sign > 0 then 106 else 113
	local rampZ = if sign > 0 then 113.5 else 106.5
	return {
		{
			name = name .. " stair tower to the winch house floor",
			points = {
				cp(o, 0, 92),
				cp(o, 0, 102),
				cp(o, 10, 117.7),
				cp(o, 10, 119.4),
				cp(i, 10, 119.4),
				cp(i, 10, 118),
				cp(i, 20, 102),
				cp(i, 20, 100.6),
				cp(o, 20, 100.6),
				cp(o, 20, 102),
				cp(o, 30, 117.7),
			},
		},
		{
			name = name .. " house floor to the deck door",
			points = {
				cp(o, 30, 117.7),
				cp(o, 30, 119.4),
				cp(i, 30, 119.4),
				cp(i, 30, doorZ),
				cp(sign * 13, 30, doorZ),
				cp(sign * 5, 30, doorZ),
			},
		},
		{
			name = name .. " deck ramp to the roof",
			points = {
				cp(sign * -2, 30, rampZ),
				cp(sign * -1.1, 30, rampZ),
				cp(sign * 16, 42, rampZ),
				cp(sign * 19, 42, rampZ),
				cp(sign * 25, 42, rampZ),
				cp(sign * 25, 42, 106),
			},
		},
		{
			name = name .. " tower side door to the first flight",
			points = {
				cp(sign * 40, 0, 117),
				cp(sign * 26, 0, 117),
				cp(i, 0, 112),
				cp(i, 0, 104),
				cp(i, 0, 100.6),
				cp(o, 0, 100.6),
				cp(o, 0, 101.5),
			},
		},
	}
end

Pumpline.probes = {
	{
		name = "Chamber floor, gate 1 to the gap in gate 2",
		points = { cp(0, -8.5, 40), cp(0, -8.5, 120), cp(4, -8.5, 165), cp(4, -8.5, 200) },
	},
	{
		name = "Chamber ramp up to the gangway and out",
		points = { cp(15, -8.5, 92), cp(15, -8.5, 85), cp(15, 1.5, 69.6), cp(15, 1.5, 66), cp(28, 1.5, 66) },
	},
	{
		name = "Gate 1 walkway across the chamber",
		points = { cp(-30, 1.5, GATE1), cp(0, 1.5, GATE1), cp(30, 1.5, GATE1) },
	},
	{
		name = "Gate 2 walkway across the chamber",
		points = { cp(-30, 1.5, GATE2), cp(0, 1.5, GATE2), cp(30, 1.5, GATE2) },
	},
	{
		name = "Road bridge B4 south approach to north approach",
		points = { bp(-62, 0, 0.3), bp(-45, 0, 4), bp(0, 0, 4), bp(50, 0, 4), bp(64, 0, 0.5) },
	},
	{
		name = "Road bridge B4 zigzag past the cover",
		points = { bp(-40, 0, 4), bp(-20, -3, 4), bp(0, 2, 4), bp(20, 3, 4), bp(35, -3, 4), bp(48, 0, 4) },
	},
	{
		name = "Weir walkway bank to bank",
		points = {
			rp(-55, 0, -116.5),
			rp(-49, 0, -116.5),
			rp(-44, 2, -116.5),
			rp(44, 2, -116.5),
			rp(49, 0, -116.5),
			rp(55, 0, -116.5),
		},
	},
	{
		name = "Screen house west door to east door",
		points = { rp(50, 0, -116.5), rp(65, 0, -116.5), rp(82, 0, -116.5) },
	},
	{
		name = "Screen house south door to north door",
		points = { rp(65, 0, -143), rp(65, 0, -124), rp(65, 0, -105) },
	},
	{
		name = "Pump house south doors, between the pumps",
		points = { { 92, 0, -52 }, { 92, 0, -30 }, { 92, 0, -12 } },
	},
	{ name = "Pump house second south door", points = { { 112, 0, -52 }, { 112, 0, -30 }, { 112, 0, -12 } } },
	{
		name = "Pump house roller door to the gallery ramp",
		points = {
			{ 56, 0, -25 },
			{ 66, 0, -25 },
			{ 71.4, 0, -28 },
			{ 71.4, 0, -41 },
			{ 67, 0, -41 },
			{ 67, 0, -40 },
		},
	},
	{
		name = "Pump house gallery ramp and control gallery",
		points = {
			{ 67, 0, -40 },
			{ 67, 12, -22.9 },
			{ 66.5, 12, -20 },
			{ 66.5, 12, -10 },
			{ 80, 12, -9.5 },
			{ 130, 12, -9.5 },
		},
	},
	{
		name = "Pump house exterior stair to the roof",
		points = {
			{ 145, 0, -58 },
			{ 145, 0, -50.3 },
			{ 145, 24, -16 },
			{ 145, 24, -13 },
			{ 136, 24, -13 },
			{ 110, 24, -13 },
		},
	},
	{
		name = "Pump house east door",
		points = { { 154, 0, -38 }, { 148, 0, -38 }, { 138, 0, -38 }, { 138, 0, -30 } },
	},
	{
		name = "Pump house north door to the canal bank",
		points = { { 82, 0, 4 }, { 82, 0, -3 }, { 82, 0, -10 } },
	},
	{
		name = "Covered walkway over the road",
		points = { { -44, 12, 108 }, { -28, 12, 108 }, { 3, 12, 108 }, { 34, 12, 108 }, { 44, 12, 108 } },
	},
	{ name = "Road R5 under the walkway", points = { { 9, 0, 90 }, { 9, 0, 126 } } },
	{ name = "Valve shed doors", points = { { -84, 0, -2 }, { -84, 0, -15 }, { -70, 0, -15 } } },
	{ name = "Pipe yard lane", points = { { 120, 0, -48.5 }, { 132, 0, -48.5 }, { 132, 0, -80 } } },
	{
		name = "West office doors",
		points = { { -40, 0, 94 }, { -40, 0, 108 }, { -40, 0, 122 } },
	},
	{
		name = "West office roof ramp to the walkway",
		points = {
			{ -55, 0, 80 },
			{ -55, 0, 83.9 },
			{ -55, 12, 101 },
			{ -55, 12, 103.5 },
			{ -46, 12, 103.5 },
			{ -46, 12, 108 },
			{ -28, 12, 108 },
		},
	},
	{
		name = "East office doors",
		points = { { 46, 0, 94 }, { 46, 0, 108 }, { 46, 0, 122 } },
	},
	{
		name = "East office roof ramp to the walkway",
		points = {
			{ 31, 0, 80 },
			{ 31, 0, 83.9 },
			{ 31, 12, 101 },
			{ 31, 12, 103 },
			{ 40, 12, 103 },
			{ 40, 12, 108 },
			{ 34, 12, 108 },
			{ 20, 12, 108 },
		},
	},
}
for _, list in { gantryProbes(1, "South gantry leg"), gantryProbes(-1, "North gantry leg") } do
	for _, probe in list do
		table.insert(Pumpline.probes, probe)
	end
end

return Pumpline
