--[[
	Ferrous Quay (Major location, High loot)

	A rail-served container terminal on a harbour basin in the south-east (spec:
	docs/specs/map/p3-ferrous-quay.md). Local frame: origin = pad centre at ground level, +X east
	(the quay edge is x 130, the basin is east of it), +Z north.

	   z +220
	     terminal office (-150..-102, 120..156)      crane 1 (110, 90)
	     rail sidings z 100 / 112 ────────── buffer stops x 76          ┃
	     gate house (-100, 30)   CONTAINER YARD  x -150..90        quay ┃ basin
	     reach-stacker (0, 0)    stacks 1-3 high, lanes 12 wide        ┃ (terrain water)
	     end-zone bay (-110, -110): single stacks only                  ┃ crane 2 (110, -80)
	     bonded warehouse (-100..-20, -190..-155)
	   z -220

	Landmark (persistent): two portal cranes, 90 high with booms reaching 60 over the water and
	red-white tips. Everything else streams. Each crane has a stair tower (five switchback
	flights) up to the machinery house, whose roof (75, parapet 3) is the high point.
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

local FerrousQuay = {}

FerrousQuay.Name = "Ferrous Quay"
FerrousQuay.Radius = 220

local QUAY_X = 130
local CRANE_STEEL = Color3.fromRGB(104, 116, 128)
local CRANE_RED = Color3.fromRGB(190, 56, 44)
local CRANE_WHITE = Color3.fromRGB(226, 224, 218)
local BRICK = Color3.fromRGB(122, 118, 112)
local PANEL_WHITE = Color3.fromRGB(214, 218, 216)
local GLASS_TEAL = Color3.fromRGB(110, 150, 160)

-- Three invented shipping lines.
local LINES = {
	{ code = "HLM", name = "Halcyon Marine", color = Color3.fromRGB(34, 108, 116) },
	{ code = "ORF", name = "Orrin Freight", color = Color3.fromRGB(150, 66, 46) },
	{ code = "VSN", name = "Vessin & Daughters", color = Color3.fromRGB(190, 162, 100) },
	{ code = "HLM", name = "Halcyon Marine", color = Color3.fromRGB(60, 74, 96) },
	{ code = "ORF", name = "Orrin Freight", color = Color3.fromRGB(78, 108, 82) },
	{ code = "VSN", name = "Vessin & Daughters", color = Color3.fromRGB(150, 56, 52) },
}

local CRANES = { { id = "Crane1", z = 90 }, { id = "Crane2", z = -80 } }

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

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

local function audio(model: Instance, cue: string)
	model:SetAttribute("Cue", cue)
	model:AddTag("DriftlineAudioSource")
end

-- ─── Quay ───────────────────────────────────────────────────────────────────

local function buildQuay(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local quay = WorldKit.model(W, "Quay")
	-- One solid apron from the yard edge to the water, down to the basin bed so the edge is a clean wall.
	box(quay, "QuayDeck", 88, QUAY_X + 2, -6.2, 0.05, -232, 232, C.ConcreteLight, Enum.Material.Concrete)
	for _, x in { 124, 128.4 } do
		decor(
			D,
			"QuayLine",
			Vector3.new(0.5, 0.05, 460),
			at(x, 0.1, 0),
			C.Safety,
			Enum.Material.SmoothPlastic
		)
	end
	-- Crane rails along the quay (the cranes' wheels run on them).
	for _, x in { 95, 125 } do
		WorldKit.beam(D, pt(x, 0.2, -228), pt(x, 0.2, 228), 0.6, C.SteelDark, false)
	end
	-- Bollards and ladders along the edge, salt bloom on the wall face.
	for i = 0, 15 do
		local z = -225 + i * 30
		detail(
			D,
			"Bollard",
			Vector3.new(1.6, 1.8, 1.6),
			at(QUAY_X - 1.6, 0.9, z),
			C.SteelDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	for i = 0, 11 do
		local z = -220 + i * 40
		decor(D, "Ladder", Vector3.new(0.4, 6.4, 1.8), at(QUAY_X + 2.1, -2.8, z), C.Rust, Enum.Material.Metal)
		local bloom = decor(
			D,
			"SaltBloom",
			Vector3.new(0.1, 3 + i % 3, 10 + (i * 7) % 8),
			at(QUAY_X + 2.1, -2, z + 14),
			Color3.fromRGB(212, 212, 204),
			Enum.Material.Sand
		)
		bloom.Transparency = 0.35
	end
	-- Two straddle carriers parked on the quay (cover: legs and a body).
	for i, p in { { 112, -150, 0 }, { 112, 30, math.pi } } do
		local carrier = WorldKit.model(quay, "StraddleCarrier" .. i)
		local base = at(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0)
		for _, dx in { -4.5, 4.5 } do
			for _, dz in { -8, 8 } do
				part(
					carrier,
					"Leg",
					Vector3.new(1.4, 10, 1.4),
					base * CFrame.new(dx, 5, dz),
					CRANE_RED,
					Enum.Material.Metal
				)
			end
		end
		part(
			carrier,
			"Body",
			Vector3.new(11, 2.4, 20),
			base * CFrame.new(0, 10.6, 0),
			CRANE_RED,
			Enum.Material.Metal
		)
		detail(
			carrier,
			"Cab",
			Vector3.new(3, 2.4, 3),
			base * CFrame.new(-3.4, 12.8, -8),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	for _, z in { -190, -120, -30, 50, 130, 195 } do
		WorldKit.floodMast(D, at(QUAY_X - 12, 0, z), 26)
	end
	-- Storm lashings: chains hanging off the sea-side crane legs are added in buildCrane.
end

-- ─── Portal cranes ──────────────────────────────────────────────────────────

local function buildCrane(ctx: Ctx, id: string, cz: number)
	local env, S, W, D = ctx.env, ctx.S, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box

	-- Persistent skeleton: legs, portal beams, house columns, boom, mast, back-reach, beacons.
	local frame = WorldKit.model(S, id)
	for _, lx in { 95, 125 } do
		for _, dz in { -10, 10 } do
			part(frame, "Leg", Vector3.new(3, 40, 3), at(lx, 20, cz + dz), CRANE_STEEL, Enum.Material.Metal)
		end
		part(frame, "PortalCross", Vector3.new(3, 3, 23), at(lx, 38.5, cz), CRANE_STEEL, Enum.Material.Metal)
	end
	for _, dz in { -10, 10 } do
		part(
			frame,
			"PortalBeam",
			Vector3.new(34, 3, 3),
			at(110, 38.5, cz + dz),
			CRANE_STEEL,
			Enum.Material.Metal
		)
		for _, cx in { 100, 106 } do
			part(
				frame,
				"Column",
				Vector3.new(3, 26, 3),
				at(cx, 53, cz + dz),
				CRANE_STEEL,
				Enum.Material.Metal
			)
		end
	end
	-- Boom (four segments, the outer two painted) reaching 60 studs over the water.
	for i = 0, 3 do
		part(
			frame,
			"Boom",
			Vector3.new(15, 4, 4),
			at(116 + i * 15, 81, cz),
			if i == 2 then CRANE_RED elseif i == 3 then CRANE_WHITE else CRANE_STEEL,
			Enum.Material.Metal
		)
	end
	for _, dz in { -7, 7 } do
		part(frame, "Mast", Vector3.new(3, 20, 3), at(106, 85, cz + dz), CRANE_STEEL, Enum.Material.Metal)
	end
	part(frame, "BackReach", Vector3.new(50, 3, 3), at(85, 94.5, cz), CRANE_STEEL, Enum.Material.Metal)
	part(frame, "Counterweight", Vector3.new(6, 6, 9), at(62, 93, cz), CRANE_RED, Enum.Material.Metal)
	WorldKit.beacon(frame, at(176, 83, cz), Color3.fromRGB(255, 60, 40))
	WorldKit.beacon(frame, at(106, 96, cz), Color3.fromRGB(255, 60, 40))
	-- Tie rods from the mast head to the boom (paint only).
	SciFiKit.cylinderBetween(
		D,
		"TieRod",
		pt(106, 95, cz),
		pt(164, 83, cz),
		0.5,
		C.SteelDark,
		Enum.Material.Metal,
		true
	)
	SciFiKit.cylinderBetween(
		D,
		"TieRod",
		pt(106, 95, cz),
		pt(62, 94, cz),
		0.5,
		C.SteelDark,
		Enum.Material.Metal,
		true
	)

	-- Streamed: deck at 40, stair tower with five switchback flights, landings, machinery house.
	local crane = WorldKit.model(W, id)
	local rails = { "S", "E", { "N", 98, 127 }, { "W", cz - 13, cz + 8 } }
	Structures.catwalk(env, crane, { x0 = 94, x1 = 127, z0 = cz - 13, z1 = cz + 13 }, 40, rails, C.SteelDark)
	local heights = { 0, 13.3, 26.6, 40, 53, 66 }
	local laneA, laneB = 86, 91
	local flights = {
		{ laneA, cz - 10, cz + 10 },
		{ laneB, cz + 10, cz - 10 },
		{ laneA, cz - 10, cz + 10 },
		{ laneB, cz + 10, cz - 10 },
		{ laneA, cz - 10, cz + 10 },
	}
	for i, f in flights do
		WorldKit.ramp(
			crane,
			pt(f[1], heights[i], f[2]),
			pt(f[1], heights[i + 1], f[3]),
			4,
			{ name = "Flight" .. i }
		)
	end
	-- Landings at the ends of the flights (y 13.3 / 26.6 north-south alternating, 40 joins the deck, 53).
	local landings = {
		{ z0 = cz + 10, z1 = cz + 13, y = heights[2], rails = { "N", "W", "E" } },
		{ z0 = cz - 13, z1 = cz - 10, y = heights[3], rails = { "S", "W", "E" } },
		{ z0 = cz + 10, z1 = cz + 13, y = heights[4], rails = { "N", "W" } },
		{ z0 = cz - 13, z1 = cz - 10, y = heights[5], rails = { "S", "W", "E" } },
	}
	for _, l in landings do
		Structures.catwalk(env, crane, { x0 = 82, x1 = 94, z0 = l.z0, z1 = l.z1 }, l.y, l.rails, C.SteelDark)
		for _, px in { 82.6, 93.4 } do
			part(
				crane,
				"LandingPost",
				Vector3.new(1, l.y, 1),
				at(px, l.y / 2, (l.z0 + l.z1) / 2),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	-- Machinery house: floor at 66, roof at 75 with a 3-stud parapet (the high point).
	local houseLamps = { { x = 90, z = cz, floor = 0 }, { x = 102, z = cz, floor = 0 } }
	local house = Structures.building(env, {
		parent = crane,
		name = "MachineryHouse",
		x0 = 82,
		x1 = 108,
		z0 = cz - 14,
		z1 = cz + 14,
		baseY = 66,
		floors = 1,
		floorHeight = 9,
		groundSlab = false,
		color = CRANE_STEEL,
		material = Enum.Material.Metal,
		jointSpacing = 8,
		windows = {
			{
				side = "S",
				floors = { 0 },
				spacing = 9,
				width = 5,
				bottom = 3.5,
				top = 7.5,
				from = 90,
				to = 102,
			},
			{
				side = "N",
				floors = { 0 },
				spacing = 9,
				width = 5,
				bottom = 3.5,
				top = 7.5,
				from = 90,
				to = 102,
			},
			{
				side = "E",
				floors = { 0 },
				spacing = 9,
				width = 5,
				bottom = 3.5,
				top = 7.5,
				from = cz - 6,
				to = cz + 6,
			},
		},
		ramps = { { a = { 105, cz - 8 }, b = { 92, cz - 8 }, width = 6, level = 0 } },
		lamps = houseLamps,
	})
	Structures.slab(
		env,
		house,
		"Floor",
		{ x0 = 83, x1 = 107, z0 = cz - 13, z1 = cz + 13 },
		66,
		1,
		{ { x0 = 83.6, x1 = 88.4, z0 = cz - 10, z1 = cz + 10 } },
		C.ConcreteDark
	)
	-- Machinery: winch drum and a cabinet bank as cover in the house.
	WorldKit.hoistDrum(house, at(100, 66, cz + 8), C.Safety)
	box(house, "Switchgear", 99, 106, 66, 69.2, cz + 9, cz + 11.2, C.SteelDark, Enum.Material.Metal)
	audio(house, "Winch")
	-- Stair-tower corner posts.
	part(crane, "TowerPost", Vector3.new(1, 66, 1), at(81, 33, cz + 13.4), C.SteelDark, Enum.Material.Metal)
	part(crane, "TowerPost", Vector3.new(1, 66, 1), at(81, 33, cz - 13.4), C.SteelDark, Enum.Material.Metal)

	-- Vertical zipline on the landward side: ground to just above the house roof.
	local mast = WorldKit.model(W, id .. "Mast")
	part(mast, "Mast", Vector3.new(1.2, 78, 1.2), at(77, 39, cz), C.SteelDark, Enum.Material.Metal)
	detail(mast, "Arm", Vector3.new(5, 0.6, 0.6), at(79.4, 77, cz), C.SteelDark, Enum.Material.Metal)
	Structures.zipAnchors(env, mast, "FerrousQuay." .. id, pt(77, 1.5, cz), pt(78.4, 77, cz))

	-- Storm lashings: chains hanging from the seaward legs; sign on the landward leg.
	for _, dz in { -10, 10 } do
		SciFiKit.cylinderBetween(
			D,
			"Lashing",
			pt(125, 30, cz + dz + 1.6),
			pt(128.5, 6, cz + dz + 1.6),
			0.25,
			C.SteelDark,
			Enum.Material.Metal,
			true
		)
	end
	WorldKit.sign(
		D,
		at(95, 12, cz - 11.8) * CFrame.Angles(0, math.pi, 0),
		"QUAY CRANE " .. (if id == "Crane1" then "1" else "2"),
		Vector2.new(6, 1.6),
		"hazard",
		"SWL 45 t · AUTHORISED OPERATORS"
	)
	zone(ctx, id .. "HouseZone", 95, 70, cz, 26, 9, 26, "Interior")
end

-- ─── Container yard ─────────────────────────────────────────────────────────

local function hashOf(ix: number, iz: number): number
	return (ix * 73 + iz * 151 + ix * iz * 31 + 17) % 97
end

local PATTERNS = { { 3, 2, 1 }, { 1, 2, 3 }, { 2, 3, 2 }, { 2, 1, 2 }, { 1, 2, 2 } }

local function inRect(x: number, z: number, x0: number, x1: number, z0: number, z1: number): boolean
	return x >= x0 and x <= x1 and z >= z0 and z <= z1
end

-- Why a stacking block at (x0, z0) is skipped, or nil.
local function blockBlocked(x0: number, z0: number): boolean
	local cx, cz = x0 + 12, z0 + 12
	if math.sqrt(cx * cx + cz * cz) > 196 then
		return true
	end
	-- Rail sidings band, reach-stacker spot, gate house, office, warehouse, crane towers.
	if z0 < 120 and z0 + 24 > 86 and x0 < 90 then
		return true
	end
	if math.sqrt(cx * cx + cz * cz) < 24 then
		return true
	end
	if math.sqrt((cx + 100) ^ 2 + (cz - 30) ^ 2) < 34 then
		return true
	end
	if inRect(cx, cz, -166, -88, 104, 172) then
		return true
	end
	if inRect(cx, cz, -114, -6, -204, -142) then
		return true
	end
	for _, crane in CRANES do
		if inRect(cx, cz, 56, 100, crane.z - 30, crane.z + 30) then
			return true
		end
	end
	return false
end

local function buildYard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local yard = WorldKit.model(W, "ContainerYard")
	local made, blocks = 0, 0
	for ix = 0, 5 do
		for iz = 0, 10 do
			local x0, z0 = -144 + 36 * ix, -196 + 36 * iz
			local h = hashOf(ix, iz)
			if not blockBlocked(x0, z0) and h % 3 ~= 0 then
				blocks += 1
				local cx, cz = x0 + 12, z0 + 12
				local bay = math.sqrt((cx + 110) ^ 2 + (cz + 110) ^ 2) < 56
				local pattern = if bay then { 1, 0, 1 } else PATTERNS[h % #PATTERNS + 1]
				for row = 1, 3 do
					for level = 1, pattern[row] do
						local line = LINES[(h + row + level) % #LINES + 1]
						local y = (level - 1) * 8.6
						local z = z0 + 4 + (row - 1) * 8
						if (ix + iz) % 3 == 0 then
							for k, dx in { 6, 18 } do
								local pick = LINES[(h + row + level + k) % #LINES + 1]
								Structures.container(env, yard, x0 + dx, y, z, 0, pick.color)
								made += 1
							end
						else
							Structures.container(env, yard, x0 + 12, y, z, 0, line.color, true)
							made += 1
						end
					end
				end
				-- Painted lane number on the block corner.
				WorldKit.sign(
					D,
					at(x0 + 1, 3, z0 - 0.3),
					string.format("%s %02d", LINES[h % #LINES + 1].code, h),
					Vector2.new(6, 1.2),
					"stencil"
				)
			end
		end
	end
	ctx.D:SetAttribute("YardContainers", made)
	-- Reach-stacker at the yard centre: chassis, cab and a boom lying along it (cover).
	local rs = WorldKit.model(yard, "ReachStacker")
	part(rs, "Chassis", Vector3.new(7, 4, 16), at(0, 3, 0), Color3.fromRGB(196, 150, 40), Enum.Material.Metal)
	detail(rs, "Cab", Vector3.new(4, 3.4, 4), at(-1.4, 6.6, -4), C.SteelDark, Enum.Material.Metal)
	part(
		rs,
		"Boom",
		Vector3.new(2, 2, 18),
		at(2.4, 7.6, 4),
		Color3.fromRGB(196, 150, 40),
		Enum.Material.Metal
	)
	for _, dx in { -3, 3 } do
		for _, dz in { -5, 5 } do
			part(
				rs,
				"Wheel",
				Vector3.new(2, 4, 4),
				at(dx * 1.1, 2, dz) * CFrame.Angles(0, 0, 0),
				C.SteelDark,
				Enum.Material.Rubber,
				Enum.PartType.Cylinder
			)
		end
	end
	-- The empty stacking bay for end zone 32 gets a painted outline and a floodmast.
	decor(
		D,
		"BayMarking",
		Vector3.new(36, 0.05, 36),
		at(-110, 0.1, -110),
		Color3.fromRGB(226, 200, 90),
		Enum.Material.SmoothPlastic
	).Transparency =
		0.7
	WorldKit.floodMast(D, at(-110, 0, -90), 24)
	for _, p in { { -60, 60 }, { 40, -40 }, { -30, -120 }, { 60, 150 }, { -130, 70 } } do
		WorldKit.floodMast(D, at(p[1], 0, p[2]), 22)
	end
	-- A reefer container left humming with its door ajar (pulsing indicator, hum cue).
	local reefer = WorldKit.model(yard, "Reefer")
	local base = at(70, 0, 40) * CFrame.Angles(0, 0.3, 0)
	part(
		reefer,
		"Body",
		Vector3.new(12, 8.6, 8),
		base * CFrame.new(0, 4.3, 0),
		Color3.fromRGB(226, 228, 226),
		Enum.Material.Metal
	)
	detail(
		reefer,
		"DoorLeaf",
		Vector3.new(0.3, 7.4, 3.6),
		base * CFrame.new(7.2, 4.3, 2.6) * CFrame.Angles(0, math.rad(55), 0),
		C.Steel,
		Enum.Material.Metal
	)
	local lamp = detail(
		reefer,
		"Indicator",
		Vector3.new(0.4, 0.8, 0.8),
		base * CFrame.new(-6.1, 6, 0),
		Color3.fromRGB(70, 220, 120),
		Enum.Material.Neon
	)
	lamp:AddTag("DriftlinePulse")
	lamp:SetAttribute("Period", 2)
	lamp:SetAttribute("Min", 0.1)
	lamp:SetAttribute("Max", 0.7)
	audio(reefer, "Hum")
	return blocks
end

-- ─── Rail sidings ───────────────────────────────────────────────────────────

local function buildSidings(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, box = env.at, env.box
	local sidings = WorldKit.model(W, "Sidings")
	-- Two tracks at grade (the elevated line from the north-west ends at local (-200, 107)).
	for _, z in { 100, 112 } do
		decor(
			D,
			"Ballast",
			Vector3.new(278, 0.15, 5.4),
			at(-114, 0.08, z),
			Color3.fromRGB(96, 92, 88),
			Enum.Material.Pebble
		)
		for _, dz in { -0.72, 0.72 } do
			detail(
				D,
				"Rail",
				Vector3.new(272, 0.28, 0.2),
				at(-114, 0.3, z + dz),
				C.Galvanized,
				Enum.Material.Metal
			)
		end
		for x = -246, 22, 4 do
			decor(
				D,
				"Sleeper",
				Vector3.new(0.5, 0.2, 3.4),
				at(x, 0.2, z),
				Color3.fromRGB(70, 56, 46),
				Enum.Material.Wood
			)
		end
		-- Buffer stops (cover) at the east end.
		box(sidings, "BufferStop", 74, 76.6, 0, 3.4, z - 1.6, z + 1.6, CRANE_RED, Enum.Material.Metal)
	end
	-- Four parked wagons, two per track, open gaps between (a lane across every 40 studs).
	for i, w in { { -120, 100 }, { -60, 100 }, { -150, 112 }, { 0, 112 } } do
		local wagon = WorldKit.model(sidings, "Wagon" .. i)
		local line = LINES[i]
		part(wagon, "Body", Vector3.new(16, 6, 3.4), at(w[1], 3.9, w[2]), line.color, Enum.Material.Metal)
		detail(
			wagon,
			"Chassis",
			Vector3.new(17, 0.8, 3),
			at(w[1], 0.9, w[2]),
			C.SteelDark,
			Enum.Material.Metal
		)
		for _, dx in { -5.5, 5.5 } do
			detail(
				wagon,
				"Bogie",
				Vector3.new(3.2, 1.2, 3),
				at(w[1] + dx, 0.7, w[2]),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	WorldKit.sign(
		D,
		at(60, 5, 106) * CFrame.Angles(0, -math.pi / 2, 0),
		"END OF LINE",
		Vector2.new(6, 1.4),
		"hazard",
		"BUFFER STOPS · 5 km/h"
	)
end

-- ─── Terminal office ────────────────────────────────────────────────────────

local function buildOffice(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, box = env.at, env.box
	local ramps = Structures.switchback(-146, 20, 125, 133, 3)
	for _, r in Structures.switchback(-146, 20, 144, 151, 3) do
		table.insert(ramps, r)
	end
	local lamps = {}
	for f = 0, 2 do
		for _, p in Structures.lampGrid(-122, -106, 124, 152, 1, 2) do
			table.insert(lamps, { x = p[1], z = p[2], floor = f, color = C.LampCool })
		end
	end
	local office = Structures.building(env, {
		parent = W,
		name = "TerminalOffice",
		x0 = -150,
		x1 = -102,
		z0 = 120,
		z1 = 156,
		floors = 3,
		color = PANEL_WHITE,
		material = Enum.Material.SmoothPlastic,
		jointSpacing = 12,
		openings = {
			{ side = "W", at = 138 },
			{ side = "E", at = 138 },
			{ side = "S", at = -126 },
		},
		windows = {
			{
				side = "S",
				floors = { 1, 2 },
				spacing = 14,
				width = 10,
				bottom = 1,
				top = 9.5,
				from = -140,
				to = -112,
			},
			{
				side = "W",
				floors = { 1, 2 },
				spacing = 14,
				width = 10,
				bottom = 1,
				top = 9.5,
				from = 128,
				to = 148,
			},
			{
				side = "E",
				floors = { 1, 2 },
				spacing = 14,
				width = 10,
				bottom = 1,
				top = 9.5,
				from = 128,
				to = 148,
			},
			{
				side = "N",
				floors = { 0, 1, 2 },
				spacing = 14,
				width = 10,
				bottom = 1,
				top = 9.5,
				from = -140,
				to = -112,
			},
		},
		ramps = ramps,
		lamps = lamps,
	})
	-- Curtain-wall glass in the upper floors (collides, casts no shadow).
	for _, pane in
		{
			{ "S", 1 },
			{ "S", 2 },
		}
	do
		for x = -140, -112, 14 do
			local y = pane[2] * 12
			local glass = box(
				office,
				"Glass",
				x - 5,
				x + 5,
				y + 1,
				y + 9.5,
				120.1,
				120.5,
				GLASS_TEAL,
				Enum.Material.Glass
			)
			glass.Transparency = 0.5
			glass.CastShadow = false
		end
	end
	-- Roof deck furniture (cover) and signage.
	box(office, "RoofUnitA", -146, -138, 36, 39.5, 126, 132, C.Galvanized, Enum.Material.Metal)
	box(office, "RoofUnitB", -122, -114, 36, 39.5, 140, 146, C.Galvanized, Enum.Material.Metal)
	WorldKit.letters(
		D,
		at(-126, 30, 119.4) * CFrame.Angles(0, math.pi, 0),
		"HALCYON MARINE",
		3.4,
		PANEL_WHITE
	)
	WorldKit.sign(
		D,
		at(-146, 5, 119.4) * CFrame.Angles(0, math.pi, 0),
		"TERMINAL OFFICE",
		Vector2.new(7, 1.5),
		"authority",
		"Port Services · Customs: Coast Guard Directorate"
	)
	-- Control-room fit-out on the top floor: consoles and a vessel board.
	for i, x in { -134, -124, -114 } do
		box(office, "Desk" .. i, x - 3, x + 3, 24, 27, 148, 150, C.SteelDark, Enum.Material.Metal)
		WorldKit.screen(
			D,
			at(x, 30, 147.8),
			Vector2.new(5, 2),
			if i == 2 then "VESSEL BOARD" else "GATE LOG",
			if i == 2 then C.AuthorityTeal else C.Safety
		)
	end
	zone(ctx, "OfficeZone", -126, 18, 138, 48, 36, 36, "Interior")
end

-- ─── Bonded warehouse and customs cage ──────────────────────────────────────

local function buildWarehouse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local lamps = {}
	for f = 0, 1 do
		for _, p in Structures.lampGrid(-90, -30, -184, -162, 3, 1) do
			table.insert(lamps, { x = p[1], z = p[2], floor = f })
		end
	end
	local ramps = {
		{ a = { -96, -163 }, b = { -76, -163 }, width = 6, level = 0 },
		{ a = { -28, -183 }, b = { -48, -183 }, width = 6, level = 0 },
	}
	local warehouse = Structures.building(env, {
		parent = W,
		name = "BondedWarehouse",
		x0 = -100,
		x1 = -20,
		z0 = -190,
		z1 = -155,
		floors = 2,
		color = BRICK,
		jointSpacing = 12,
		openings = {
			{ side = "N", at = -80, width = 10, top = 11 },
			{ side = "N", at = -45, width = 10, top = 11 },
			{ side = "W", at = -172 },
			{ side = "E", at = -160 },
		},
		windows = { { side = "S", floors = { 1 }, spacing = 14, width = 5, from = -90, to = -30 } },
		ramps = ramps,
		-- Roof ramp enters through a gap in the east parapet.
		parapetGaps = { E = { { -7.5, 8 } } },
		lamps = lamps,
	})
	-- Exterior roof ramp up the east face (rises west into the parapet gap).
	WorldKit.ramp(warehouse, pt(20, 0, -180), pt(-20, 24, -180), 6, { name = "RoofRamp" })
	-- Customs cage on floor 2: mesh walls 6 high, one door gap, a seizure notice.
	local cage = WorldKit.model(warehouse, "CustomsCage")
	local cx0, cx1, cz0, cz1 = -70, -58, -184, -172
	for _, wall in
		{
			{ cx0, cx1, cz0, cz0 + 0.3 },
			{ cx0, cx1, cz1 - 0.3, cz1 },
			{ cx0, cx0 + 0.3, cz0, cz1 },
			{ cx1 - 0.3, cx1, cz0, cz0 + 4 },
			{ cx1 - 0.3, cx1, cz0 + 10, cz1 },
		}
	do
		local mesh = box(
			cage,
			"Mesh",
			wall[1],
			wall[2],
			12,
			18,
			wall[3],
			wall[4],
			C.Galvanized,
			Enum.Material.DiamondPlate
		)
		mesh.Transparency = 0.45
		mesh.CastShadow = false
	end
	WorldKit.sign(
		D,
		at(cx1 + 0.2, 15, -178.2) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, math.pi, 0),
		"SEIZED · COAST GUARD",
		Vector2.new(4, 1.4),
		"hazard",
		"Bonded goods · do not remove"
	)
	-- Crates on both floors as cover.
	for i, p in { { -90, -178 }, { -52, -178 }, { -40, -163 }, { -66, -160 } } do
		box(
			warehouse,
			"Crates" .. i,
			p[1] - 3,
			p[1] + 3,
			0,
			4.4,
			p[2] - 3,
			p[2] + 3,
			C.Rust,
			Enum.Material.Wood
		)
	end
	for i, p in { { -90, -170 }, { -38, -166 } } do
		box(
			warehouse,
			"Crates2F" .. i,
			p[1] - 3,
			p[1] + 3,
			12,
			16.4,
			p[2] - 3,
			p[2] + 3,
			C.Rust,
			Enum.Material.Wood
		)
	end
	box(warehouse, "RoofUnit", -60, -52, 24, 27.5, -176, -170, C.Galvanized, Enum.Material.Metal)
	WorldKit.letters(D, at(-60, 17, -190.4), "BONDED WAREHOUSE 2", 3.2, CRANE_WHITE)
	zone(ctx, "WarehouseZone", -60, 12, -172, 80, 24, 35, "Interior")
end

-- ─── Gate house and yard entrance ───────────────────────────────────────────

local function buildGate(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, box = env.at, env.box
	Structures.building(env, {
		parent = W,
		name = "GateHouse",
		x0 = -108,
		x1 = -92,
		z0 = 24,
		z1 = 36,
		floors = 1,
		color = BRICK,
		openings = { { side = "S", at = -100 }, { side = "N", at = -100 } },
		windows = { { side = "W", floors = { 0 }, spacing = 6, width = 4, from = 28, to = 32 } },
		lamps = { { x = -100, z = 30, floor = 0 } },
	})
	-- Barrier arms across the road (paint-level, never blocks) and the reefer plant (cover).
	detail(D, "BarrierArm", Vector3.new(0.6, 0.6, 10), at(-86, 4.6, 30), C.Safety, Enum.Material.Metal)
	local plant = WorldKit.model(W, "ReeferPlant")
	box(plant, "Plant", -118, -110, 0, 5, 40, 52, C.Steel, Enum.Material.Metal)
	local fan = WorldKit.rotor(D, at(-114, 5.4, 46) * CFrame.Angles(math.pi / 2, 0, 0), 5, 4, 5, C.Galvanized)
	audio(fan, "Vent")
	WorldKit.sign(
		D,
		at(-100, 6.5, 23.4) * CFrame.Angles(0, math.pi, 0),
		"GATE 2",
		Vector2.new(5, 1.4),
		"authority",
		"All vehicles stop · Port Services"
	)
	for x = -120, -60, 10 do
		decor(
			D,
			"RoadDash",
			Vector3.new(6, 0.05, 0.7),
			at(x, 0.1, 30),
			Color3.fromRGB(226, 200, 90),
			Enum.Material.SmoothPlastic
		)
	end
end

-- ─── Public ─────────────────────────────────────────────────────────────────

function FerrousQuay.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local env = Structures.env(origin)
	local ctx: Ctx = {
		env = env,
		S = WorldKit.model(structure, "Ferrous Quay"),
		W = WorldKit.model(streamed or detailParent, "Ferrous Quay"),
		D = WorldKit.model(detailParent, "Ferrous Quay"),
	}
	buildQuay(ctx)
	for _, crane in CRANES do
		buildCrane(ctx, crane.id, crane.z)
	end
	buildYard(ctx)
	buildSidings(ctx)
	buildOffice(ctx)
	buildWarehouse(ctx)
	buildGate(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 12)
	Structures.slim(ctx.W)
	return 105 -- billboard height above ground (over the crane booms)
end

local function craneProbes(name: string, cz: number)
	return {
		{
			name = name .. " stair tower flights 1-3 to the deck",
			points = {
				{ 86, 0, cz - 17 },
				{ 86, 0, cz - 10 },
				{ 86, 13.3, cz + 10 },
				{ 86, 13.3, cz + 11.4 },
				{ 91, 13.3, cz + 11.4 },
				{ 91, 13.3, cz + 10 },
				{ 91, 26.6, cz - 10 },
				{ 91, 26.6, cz - 11.4 },
				{ 86, 26.6, cz - 11.4 },
				{ 86, 26.6, cz - 10 },
				{ 86, 40, cz + 10 },
				{ 86, 40, cz + 11.4 },
			},
		},
		{
			name = name .. " landing -> deck -> across the portal",
			points = {
				{ 86, 40, cz + 11.4 },
				{ 96, 40, cz + 11.4 },
				{ 96, 40, cz + 4 },
				{ 120, 40, cz + 4 },
				{ 120, 40, cz - 8 },
			},
		},
		{
			name = name .. " stair tower flights 4-5 to the house floor",
			points = {
				{ 91, 40, cz + 11.4 },
				{ 91, 40, cz + 10 },
				{ 91, 53, cz - 10 },
				{ 91, 53, cz - 11.4 },
				{ 86, 53, cz - 11.4 },
				{ 86, 53, cz - 10 },
				{ 86, 66, cz + 10 },
				{ 86, 66, cz + 11.5 },
				{ 96, 66, cz + 11.5 },
				{ 96, 66, cz + 4 },
			},
		},
		{
			name = name .. " house ramp -> roof",
			points = {
				{ 105, 66, cz + 4 },
				{ 105, 66, cz - 8 },
				{ 105, 66, cz - 8 },
				{ 92, 75, cz - 8 },
				{ 88, 75, cz - 8 },
				{ 88, 75, cz + 8 },
			},
		},
		{ name = name .. " under the portal", points = { { 102, 0, cz - 22 }, { 102, 0, cz + 22 } } },
		{ name = name .. " zipline mast foot", points = { { 70, 0, cz }, { 74, 0, cz }, { 74, 0, cz + 6 } } },
	}
end

FerrousQuay.probes = {
	{ name = "Yard lane north-south (x -6)", points = { { -6, 0, -175 }, { -6, 0, -12 }, { -6, 0, 82 } } },
	{ name = "Yard lane west-east (z -22)", points = { { -125, 0, -22 }, { -12, 0, -22 }, { 80, 0, -22 } } },
	{ name = "Yard lane north-south (x -78)", points = { { -78, 0, -175 }, { -78, 0, 10 } } },
	{ name = "Quay along the edge (x 112)", points = { { 112, 0, -215 }, { 112, 0, 215 } } },
	{ name = "Quay to the yard (z 20)", points = { { 126, 0, 20 }, { 60, 0, 20 }, { 40, 0, 20 } } },
	{ name = "Sidings between the tracks", points = { { -190, 0, 106 }, { 60, 0, 106 } } },
	{
		name = "Gate house south door -> north door",
		points = { { -100, 0, 20 }, { -100, 0, 30 }, { -100, 0, 40 } },
	},
	{
		name = "Office west door -> west stack ground ramp",
		points = {
			{ -154, 0, 138 },
			{ -147.5, 0, 138 },
			{ -147.5, 0, 125 },
			{ -146, 0, 125 },
			{ -126, 12, 125 },
		},
	},
	{
		name = "Office west stack floors 1-3",
		points = {
			{ -126, 12, 125 },
			{ -122, 12, 125 },
			{ -122, 12, 133 },
			{ -126, 12, 133 },
			{ -146, 24, 133 },
			{ -147.6, 24, 133 },
			{ -147.6, 24, 125 },
			{ -146, 24, 125 },
			{ -126, 36, 125 },
		},
	},
	{
		name = "Office east stack ground ramp",
		points = { { -147.5, 0, 138 }, { -147.5, 0, 144 }, { -146, 0, 144 }, { -126, 12, 144 } },
	},
	{
		name = "Office back door E and south door",
		points = {
			{ -98, 0, 138 },
			{ -104, 0, 138 },
			{ -114, 0, 138 },
			{ -114, 0, 123 },
			{ -126, 0, 123 },
			{ -126, 0, 116 },
		},
	},
	{
		name = "Warehouse roller door N1 -> hall",
		points = { { -80, 0, -150 }, { -80, 0, -158 }, { -80, 0, -170 } },
	},
	{
		name = "Warehouse roller door N2 -> hall",
		points = { { -45, 0, -150 }, { -45, 0, -158 }, { -45, 0, -170 } },
	},
	{
		name = "Warehouse west door and east door",
		points = { { -104, 0, -172 }, { -96, 0, -172 }, { -30, 0, -172 }, { -30, 0, -160 }, { -17, 0, -160 } },
	},
	{
		name = "Warehouse internal ramp to floor 2",
		points = { { -97.5, 0, -163 }, { -96, 0, -163 }, { -76, 12, -163 }, { -72, 12, -163 } },
	},
	{
		name = "Warehouse second ramp to floor 2",
		points = { { -24, 0, -183 }, { -28, 0, -183 }, { -48, 12, -183 }, { -52, 12, -183 } },
	},
	{
		name = "Warehouse floor 2 into the customs cage",
		points = { { -72, 12, -165 }, { -52, 12, -165 }, { -52, 12, -177 }, { -64, 12, -177 } },
	},
	{
		name = "Warehouse roof ramp",
		points = { { 24, 0, -180 }, { 20, 0, -180 }, { -20, 24, -180 }, { -26, 24, -180 }, { -26, 24, -168 } },
	},
}
for _, crane in CRANES do
	for _, probe in craneProbes(crane.id, crane.z) do
		table.insert(FerrousQuay.probes, probe)
	end
end

return FerrousQuay
