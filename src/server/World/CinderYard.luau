--[[
	Cinder Yard (Major location, High loot)

	A decommissioned coal-and-biomass power station that Corvane Power keeps as a standby plant
	(spec: docs/specs/map/p1-cinder-yard.md). Big simple masses so it reads from the drop ship:
	two hyperbolic cooling towers, a red-and-white chimney, a long turbine hall and a boiler
	house. Local frame: origin = pad centre at ground level, +X east, +Z north.

	            N (z +220)
	   tower 2 (-130,70)   chimney (-10,100)
	                       ┌──── boiler house ────┐ gantry bridge (y 36, z 35) ──→ conveyor ramp
	                       │ x -50..20, z 25..75   │                                  up from the
	   ┌── turbine hall x -50..90, z -25..25 ─────────┐                              ash yard foot
	   tower 1 (-130,-60)    control block x 20..80, z -70..-35        ash yard x 60..180, z -160..-40
	   switchyard x -80..-10, z -150..-80
	                       gatehouse (0, -190)  ← road, zipline Z4 lands on its pole

	Heights: floors 12; turbine hall 36 (catwalks at 12 and 24); boiler house 48 (the high
	point, 3-stud parapet); control block 24; towers 95; chimney 110.
	Persistent silhouette (landmark only): two cooling towers + chimney. Everything else collides
	in the streamed model, detail never collides.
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

local CinderYard = {}

CinderYard.Name = "Cinder Yard"
CinderYard.Radius = 220

-- Corvane palette: warm brick-grey masonry, white refit panels, signal red.
local BRICK = Color3.fromRGB(128, 112, 104)
local BRICK_DARK = Color3.fromRGB(96, 84, 80)
local ASH = Color3.fromRGB(78, 76, 74)
local CORVANE_RED = Color3.fromRGB(184, 52, 42)
local PANEL_WHITE = Color3.fromRGB(214, 218, 216)

type Ctx = {
	env: Structures.Env,
	S: Instance, -- persistent silhouette
	W: Instance, -- streamed colliding structure
	D: Instance, -- streamed detail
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

-- ─── Landmark: cooling towers and chimney (persistent) ──────────────────────

local TOWER_THROAT, TOWER_BASE, TOWER_HEIGHT, THROAT_Y = 30, 42, 95, 62

local function towerRadius(y: number): number
	local k2 = (TOWER_BASE ^ 2 - TOWER_THROAT ^ 2) / THROAT_Y ^ 2
	return math.sqrt(TOWER_THROAT ^ 2 + k2 * (y - THROAT_Y) ^ 2)
end

local function buildTowers(ctx: Ctx)
	local env = ctx.env
	for i, spot in { { -130, -60 }, { -130, 70 } } do
		local model = WorldKit.model(ctx.S, "CoolingTower" .. i)
		Structures.tower(
			env,
			model,
			spot[1],
			spot[2],
			TOWER_HEIGHT,
			5,
			12,
			towerRadius,
			2,
			Color3.fromRGB(150, 142, 134),
			Enum.Material.Concrete,
			{ 0, math.pi / 2, math.pi, math.pi * 1.5 },
			10,
			11
		)
		-- Painted band and the owner's name on the lettering side (detail, streamed).
		WorldKit.letters(
			ctx.D,
			env.at(spot[1], 78, spot[2] - towerRadius(78) - 1.3) * CFrame.Angles(math.rad(-4), 0, 0),
			"CORVANE",
			9,
			Color3.fromRGB(232, 228, 220)
		)
		-- Inside: pipe headers as round-arena cover (3-6 high) and a dry basin ring.
		local inside = WorldKit.model(ctx.W, "TowerInterior" .. i)
		for j, offset in
			{ { -16, -12, 0 }, { 14, 14, math.pi / 2 }, { -20, 20, 0 }, { 20, -18, math.pi / 2 } }
		do
			local pipe = part(
				inside,
				"Header",
				Vector3.new(22, 5, 5),
				env.at(spot[1] + offset[1], 2.5, spot[2] + offset[2]) * CFrame.Angles(0, offset[3], 0),
				Color3.fromRGB(96, 104, 110),
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
			pipe.Name = "Header" .. j
			decor(
				inside,
				"Flange",
				Vector3.new(0.6, 5.8, 5.8),
				env.at(spot[1] + offset[1], 2.5, spot[2] + offset[2])
					* CFrame.Angles(0, offset[3], 0)
					* CFrame.new(5, 0, 0),
				C.SteelDark,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
		-- Spray-pond sill: a low concrete ring, 1.5 high, with the same four openings.
		for k = 0, 11 do
			local theta = k / 12 * math.pi * 2
			if k % 3 ~= 0 then
				part(
					inside,
					"Sill",
					Vector3.new(14, 1.5, 3),
					env.at(spot[1] + math.cos(theta) * 26, 0.75, spot[2] + math.sin(theta) * 26)
						* CFrame.Angles(0, -theta + math.pi / 2, 0),
					BRICK_DARK,
					Enum.Material.Concrete
				)
			end
		end
	end
end

local function buildChimney(ctx: Ctx)
	local env = ctx.env
	local model = WorldKit.model(ctx.S, "Chimney")
	local x, z = -10, 100
	local segments = 5
	for i = 1, segments do
		local y0, y1 = 110 * (i - 1) / segments, 110 * i / segments
		local width = 8 - 2 * (i - 1) / (segments - 1)
		local red = i % 2 == 0
		part(
			model,
			"Segment",
			Vector3.new(width, y1 - y0, width),
			env.at(x, (y0 + y1) / 2, z),
			if red then CORVANE_RED else Color3.fromRGB(226, 224, 218),
			Enum.Material.Concrete
		)
	end
	for _, corner in { { -3, -3 }, { 3, 3 } } do
		WorldKit.beacon(
			model,
			env.at(x + corner[1] * 0.6, 110, z + corner[2] * 0.6),
			Color3.fromRGB(255, 60, 40)
		)
	end
	-- Base plinth and stencilled number (streamed).
	part(
		ctx.W,
		"ChimneyPlinth",
		Vector3.new(11, 2, 11),
		env.at(x, 1, z),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	WorldKit.sign(ctx.D, env.at(x, 9, z - 4.2), "STACK 1", Vector2.new(5, 1.2), "stencil")
end

-- ─── Turbine hall ───────────────────────────────────────────────────────────

local function buildHall(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local lamps = {}
	for i, p in Structures.lampGrid(-40, 80, -14, 14, 4, 2) do
		table.insert(lamps, { x = p[1], z = p[2], floor = 2, shadows = i <= 3, color = C.LampWarm })
	end
	local hall = Structures.building(env, {
		parent = W,
		name = "TurbineHall",
		x0 = -50,
		x1 = 90,
		z0 = -25,
		z1 = 25,
		floors = 3,
		slabLevels = { 3 },
		color = BRICK,
		jointSpacing = 14,
		openings = {
			{ side = "W", at = 0, width = 10, top = 11 },
			{ side = "E", at = 0, width = 10, top = 11 },
			{ side = "S", at = 0 },
			{ side = "S", at = 60 },
			{ side = "S", at = 50, floor = 1 },
			{ side = "N", at = -10 },
		},
		windows = {
			{ side = "S", floors = { 2 }, spacing = 14, width = 6, from = -40, to = 82 },
			{ side = "N", floors = { 2 }, spacing = 14, width = 6, from = -40, to = 82 },
		},
		ramps = { { a = { 60, -15 }, b = { 80, -15 }, width = 6, level = 2 } },
		holes = {
			{ x0 = -40, x1 = 50, z0 = -10, z1 = -5, glass = true, level = 3 },
			{ x0 = -40, x1 = 50, z0 = 5, z1 = 10, glass = true, level = 3 },
		},
		lamps = lamps,
	})

	-- Ground-floor ramps up to catwalk level 12 (south rises east, north rises west).
	WorldKit.ramp(hall, pt(-46, 0, -15), pt(-26, 12, -15), 6, { name = "RampSouth" })
	WorldKit.ramp(hall, pt(84, 0, 15), pt(64, 12, 15), 6, { name = "RampNorth" })
	-- 12 -> 24 ramps (south rises east, north rises west).
	WorldKit.ramp(hall, pt(-20, 12, -15), pt(0, 24, -15), 6, { name = "RampSouth2" })
	WorldKit.ramp(hall, pt(58, 12, 15), pt(38, 24, 15), 6, { name = "RampNorth2" })

	local function deck(x0: number, x1: number, z0: number, z1: number, y: number, rails: { any }?)
		Structures.catwalk(env, hall, { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }, y, rails)
	end
	-- Level 12.
	deck(-26, -20, -24, -12, 12, { "S", { "W", -24, -18 }, "N" })
	deck(-20, 84, -24, -18, 12, { { "N", 0, 84 }, "E" })
	deck(58, 64, 12, 24, 12, { { "E", 18, 24 }, "S" })
	deck(-40, 58, 18, 24, 12, { { "S", -40, 58 }, "W" })
	-- Level 24 with the cross bridge at x 17..23.
	deck(0, 6, -24, -12, 24, { { "W", -24, -18 }, "N" })
	deck(6, 52, -24, -18, 24, { { "N", 6, 17 }, { "N", 23, 52 } })
	deck(52, 60, -24, -12, 24, { "N" })
	deck(60, 84, -24, -18, 24, { "E" })
	deck(32, 38, 12, 24, 24, { "S" })
	deck(-40, 32, 18, 24, 24, { { "S", -40, 17 }, { "S", 23, 32 }, "W" })
	deck(17, 23, -18, 18, 24, { "W", "E" })
	-- Support columns under the catwalks.
	Structures.supports(env, hall, -20, 84, -24, 11.2, 16, 0)
	Structures.supports(env, hall, -40, 58, 24, 11.2, 16, 0)
	Structures.supports(env, hall, 6, 84, -24, 23.2, 16, 12)
	Structures.supports(env, hall, -40, 32, 24, 23.2, 16, 12)
	part(hall, "BridgeSupportS", Vector3.new(1, 24, 1), at(20, 12, -18.5), C.SteelDark, Enum.Material.Metal)
	part(hall, "BridgeSupportN", Vector3.new(1, 24, 1), at(20, 12, 18.5), C.SteelDark, Enum.Material.Metal)

	-- Three turbine-generator sets (hard cover). The middle one is open for maintenance.
	for i, x in { -20, 15, 50 } do
		local set = WorldKit.pumpHousing(
			hall,
			at(x, 0, 0),
			30,
			9,
			if i == 2 then C.SteelDark else Color3.fromRGB(70, 96, 112)
		)
		set.Name = "TurbineSet" .. i
		audio(set, "Turbine")
	end
	-- Casing removed from unit 2 and left on the floor, with a lock-out sign.
	box(hall, "CasingHalf", 10, 26, 0, 3.4, -16, -9, Color3.fromRGB(92, 106, 116), Enum.Material.Metal)
	WorldKit.sign(
		D,
		at(15, 6.5, -4.7),
		"UNIT 2 · LOCKED OUT",
		Vector2.new(6, 1.4),
		"hazard",
		"OPEN FOR MAINTENANCE · DO NOT ENERGISE"
	)
	-- Crane rail along both long walls and a bridge crane over the middle unit.
	for _, z in { -22.5, 22.5 } do
		WorldKit.beam(D, pt(-47, 31, z), pt(87, 31, z), 2.2, C.Steel, false)
	end
	WorldKit.beam(D, pt(28, 31.5, -22.5), pt(28, 31.5, 22.5), 3, C.Steel, false)
	WorldKit.hoistDrum(D, at(28, 29, -6), C.Safety)
	-- Roof extractor fans on the ridge (animated) and hard cover on the roof.
	for i, x in { -30, 5, 40 } do
		local fan =
			WorldKit.rotor(D, at(x, 38, -14) * CFrame.Angles(math.pi / 2, 0, 0), 5, 4, 3, C.Galvanized)
		audio(fan, "Vent")
		box(hall, "RoofUnit" .. i, x - 4, x + 4, 36, 39.5, 12, 18, C.Galvanized, Enum.Material.Metal)
	end
	box(hall, "RoofUnit4", 58, 66, 36, 39.5, 8, 14, C.Galvanized, Enum.Material.Metal)
	zone(ctx, "HallZone", 20, 18, 0, 138, 36, 48, "Interior")
	-- Plaque from the Authority days.
	WorldKit.sign(
		D,
		at(-49.2, 6, -8) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, math.pi, 0),
		"CINDER GENERATING STATION",
		Vector2.new(5, 1.4),
		"trust",
		"COMMISSIONED 2058 · COAST AUTHORITY WORKS"
	)

	-- Roof access on the west gable: vertical zipline (anchors on a mast against the gable).
	local mast = WorldKit.model(W, "HallWestMast")
	part(mast, "Mast", Vector3.new(1.2, 42, 1.2), at(-54, 21, 14), C.SteelDark, Enum.Material.Metal)
	detail(mast, "Arm", Vector3.new(4.4, 0.6, 0.6), at(-51.8, 41, 14), C.SteelDark, Enum.Material.Metal)
	Structures.zipAnchors(env, mast, "CinderYard.HallWest", pt(-54, 1.5, 14), pt(-53, 40, 14))
end

-- ─── Boiler house (the high point) ──────────────────────────────────────────

local function buildBoiler(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local lamps = {}
	for f = 0, 3 do
		for i, p in Structures.lampGrid(-40, 12, 30, 70, 1, 2) do
			table.insert(lamps, { x = p[1], z = p[2], floor = f, shadows = f == 0 and i == 1 })
		end
	end
	-- Two switchback stacks. West: floors 0->1 and 2->3 rise east in lane z 34, 1->2 and 3->roof rise west
	-- in lane z 42. East stack mirrors it (lanes z 66 / 58). Each stack's holes alternate between lanes.
	local ramps = {}
	for level = 0, 3 do
		local even = level % 2 == 0
		table.insert(ramps, {
			a = { if even then -46 else -26, if even then 34 else 42 },
			b = { if even then -26 else -46, if even then 34 else 42 },
			width = 6,
			level = level,
		})
		table.insert(ramps, {
			a = { if even then 16 else -4, if even then 66 else 58 },
			b = { if even then -4 else 16, if even then 66 else 58 },
			width = 6,
			level = level,
		})
	end
	local boiler = Structures.building(env, {
		parent = W,
		name = "BoilerHouse",
		x0 = -50,
		x1 = 20,
		z0 = 25,
		z1 = 75,
		floors = 4,
		color = BRICK,
		jointSpacing = 14,
		openings = {
			{ side = "S", at = -10 },
			{ side = "W", at = 50 },
			{ side = "N", at = -15 },
			{ side = "E", at = 45 },
			{ side = "E", at = 35, floor = 3 },
		},
		windows = {
			{ side = "W", floors = { 1, 2, 3 }, spacing = 18, width = 5, from = 36, to = 66 },
			{ side = "N", floors = { 1, 2, 3 }, spacing = 18, width = 5, from = -40, to = 14 },
			{ side = "E", floors = { 1, 2 }, spacing = 18, width = 5, from = 33, to = 69 },
		},
		ramps = ramps,
		lamps = lamps,
	})
	-- Boiler drums on the ground floor and hard cover on the upper floors.
	for _, p in { { -34, 60 }, { -20, 66 } } do
		local drum = Structures.tank(env, boiler, p[1], p[2], 9, 11, Color3.fromRGB(84, 92, 100))
		audio(drum, "Boiler")
	end
	for f = 1, 3 do
		local y = f * 12
		box(boiler, "Crate" .. f .. "a", -22, -14, y, y + 4, 52, 56, C.Rust, Enum.Material.Metal)
		box(boiler, "Crate" .. f .. "b", 2, 8, y, y + 3.5, 40, 46, C.Galvanized, Enum.Material.Metal)
		box(boiler, "Crate" .. f .. "c", -20, -12, y, y + 4.5, 66, 70, C.SteelDark, Enum.Material.Metal)
	end
	-- Roof: hard cover on top, vents with steam.
	box(boiler, "RoofUnitA", -30, -22, 48, 51.5, 40, 48, C.Galvanized, Enum.Material.Metal)
	box(boiler, "RoofUnitB", -8, 0, 48, 51.5, 56, 62, C.Galvanized, Enum.Material.Metal)
	box(boiler, "RoofUnitC", 6, 12, 48, 51, 34, 42, C.SteelDark, Enum.Material.Metal)
	WorldKit.steam(D, at(-26, 52, 66), 5)
	WorldKit.steam(D, at(8, 52, 66), 4)
	zone(ctx, "BoilerZone", -15, 24, 50, 68, 48, 48, "Interior")
	WorldKit.sign(
		D,
		at(-15, 9, 24.4) * CFrame.Angles(0, math.pi, 0),
		"BOILER HOUSE 1",
		Vector2.new(7, 1.6),
		"hazard",
		"HOT SURFACES · RESERVE STATUS"
	)

	-- East face: vertical zipline from the ground to the roof.
	local mast = WorldKit.model(W, "BoilerEastMast")
	part(mast, "Mast", Vector3.new(1.2, 54, 1.2), at(23.5, 27, 60), C.SteelDark, Enum.Material.Metal)
	detail(mast, "Arm", Vector3.new(3.6, 0.6, 0.6), at(21.9, 51.5, 60), C.SteelDark, Enum.Material.Metal)
	Structures.zipAnchors(env, mast, "CinderYard.BoilerEast", pt(23.5, 1.5, 60), pt(23, 52.5, 60))
end

-- ─── Control block ──────────────────────────────────────────────────────────

local function buildControl(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt, box = env.at, env.pt, env.box
	local lamps = {
		{ x = 36, z = -52, floor = 0 },
		{ x = 64, z = -52, floor = 0 },
		{ x = 40, z = -55, floor = 1, color = C.LampCool },
		{ x = 62, z = -55, floor = 1, color = C.LampCool },
	}
	local block = Structures.building(env, {
		parent = W,
		name = "ControlBlock",
		x0 = 20,
		x1 = 80,
		z0 = -70,
		z1 = -35,
		floors = 2,
		color = BRICK,
		jointSpacing = 12,
		openings = {
			{ side = "S", at = 50 },
			{ side = "N", at = 40 },
			{ side = "W", at = -50 },
			{ side = "E", at = -62 },
			-- Floor 2: bridge door to the hall catwalk and the glass wall onto the hall side.
			{ side = "N", at = 50, floor = 1 },
			{ side = "N", at = 33, floor = 1, width = 12, bottom = 1, top = 9 },
			{ side = "N", at = 67, floor = 1, width = 12, bottom = 1, top = 9 },
		},
		windows = { { side = "S", floors = { 1 }, spacing = 14, width = 6, from = 28, to = 74 } },
		ramps = {
			{ a = { 44, -62 }, b = { 24, -62 }, width = 6, level = 0 },
			{ a = { 24, -50 }, b = { 44, -50 }, width = 6, level = 1 },
		},
		parapetGaps = { E = { { -43 + 52.5, 8 } } },
		lamps = lamps,
	})
	-- Glass wall panes (they collide, they cast no shadow).
	for _, x in { 33, 67 } do
		local pane = box(block, "GlassWall", x - 6, x + 6, 13, 21, -35.6, -35.2, C.Glass, Enum.Material.Glass)
		pane.Transparency = 0.55
		pane.CastShadow = false
	end
	-- Exterior roof ramp along the east side: rises west into a gap in the east parapet.
	WorldKit.ramp(block, pt(120, 0, -43), pt(80, 24, -43), 6, { name = "RoofRamp" })
	-- Bridge across the alley from control floor 2 to the hall's south catwalk.
	Structures.catwalk(env, block, { x0 = 47, x1 = 53, z0 = -35, z1 = -24 }, 12, { "W", "E" })
	-- Control room fit-out: consoles as cover, screens, white corporate refit panels.
	for i, x in { 34, 46, 58, 70 } do
		local desk =
			box(block, "Console" .. i, x - 3, x + 3, 12, 15, -56, -54, C.SteelDark, Enum.Material.Metal)
		desk.Name = "Console" .. i
		WorldKit.screen(
			D,
			at(x, 17.5, -53.8),
			Vector2.new(5, 2.2),
			if i % 2 == 0 then "UNIT 2" else "GRID",
			if i % 2 == 0 then C.Safety else C.AuthorityTeal
		)
	end
	for i = 0, 4 do
		decor(
			D,
			"RefitPanel",
			Vector3.new(7, 8, 0.3),
			at(23 + i * 9, 18, -50.2),
			PANEL_WHITE,
			Enum.Material.SmoothPlastic
		)
	end
	WorldKit.sign(
		D,
		at(78.4, 17, -45) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, math.pi, 0),
		"CONTROL ROOM · REFIT 2074",
		Vector2.new(5, 1.4),
		"verdance",
		"CORVANE POWER · STANDBY OPERATIONS"
	)
	zone(ctx, "ControlZone", 50, 18, -52, 58, 11, 32, "ControlRoom")
	zone(ctx, "ControlGroundZone", 50, 6, -52, 58, 11, 32, "Interior")
	-- Courtyard: a few parked service carts as cover.
	for i, p in { { 30, -84 }, { 70, -88 }, { 50, -98 } } do
		WorldKit.barrier(
			W,
			at(p[1], 0, p[2]) * CFrame.Angles(0, if i == 2 then math.pi / 2 else 0, 0),
			8,
			C.ConcreteLight
		)
	end
end

-- ─── Ash yard, dumpers and the conveyor gantry ──────────────────────────────

local function wedgePair(
	parent: Instance,
	env: Structures.Env,
	x: number,
	z: number,
	width: number,
	height: number,
	yaw: number
)
	-- Two wedges back to back make a ridge. Run is chosen for about 33 degrees.
	local run = height / math.tan(math.rad(33))
	for _, sign in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "AshHeap"
		wedge.Anchored = true
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Material = Enum.Material.Slate
		wedge.Color = ASH
		wedge.Size = Vector3.new(width, height, run)
		wedge.CFrame = env.at(x, height / 2 - 0.05, z)
			* CFrame.Angles(0, yaw + (if sign == -1 then 0 else math.pi), 0)
			* CFrame.new(0, 0, -run / 2)
		wedge.Parent = parent
	end
end

local function buildAshYard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, box = env.at, env.box
	local yard = WorldKit.model(W, "AshYard")
	for _, h in
		{
			{ 105, -100, 22, 14, 0 },
			{ 160, -76, 26, 12, math.pi / 2 },
			{ 72, -140, 24, 16, 0 },
			{ 132, -152, 22, 11, math.pi / 2 },
			{ 165, -125, 28, 18, 0 },
			{ 135, -92, 18, 10, math.pi / 2 },
		}
	do
		wedgePair(yard, env, h[1], h[2], h[3], h[4], h[5])
	end
	-- Two dump trucks (tray = cover) parked in the yard.
	for i, p in { { 80, -92, 0 }, { 98, -152, 0 } } do
		local truck = WorldKit.model(yard, "Dumper" .. i)
		local base = at(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0)
		part(
			truck,
			"Tray",
			Vector3.new(14, 5, 8),
			base * CFrame.new(0, 5.4, 0),
			Color3.fromRGB(196, 150, 40),
			Enum.Material.Metal
		)
		part(
			truck,
			"Cab",
			Vector3.new(4.4, 5.2, 7.4),
			base * CFrame.new(-8.6, 4.6, 0),
			Color3.fromRGB(196, 150, 40),
			Enum.Material.Metal
		)
		for _, wx in { -7, 5 } do
			for _, wz in { -4.6, 4.6 } do
				part(
					truck,
					"Wheel",
					Vector3.new(2.6, 5.6, 5.6),
					base * CFrame.new(wx, 2.8, wz) * CFrame.Angles(0, math.pi / 2, 0),
					C.SteelDark,
					Enum.Material.Rubber,
					Enum.PartType.Cylinder
				)
			end
		end
	end
	-- Conveyor foot: hopper and the start of the belt.
	box(yard, "Hopper", 126, 135, 0, 5, -52, -44, C.Rust, Enum.Material.Metal)
	-- Ash streaks and dust on the ground (paint only).
	for i = 1, 8 do
		local dust = decor(
			D,
			"AshPatch",
			Vector3.new(26 + i * 2, 0.05, 14 + (i % 3) * 5),
			at(80 + (i * 37) % 110, 0.04, -60 - (i * 53) % 90),
			ASH,
			Enum.Material.Sand
		)
		dust.Transparency = 0.25
	end
	WorldKit.floodMast(D, at(100, 0, -50), 22)
	WorldKit.floodMast(D, at(60, 0, -120), 22)
end

local function buildConveyor(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at, pt = env.at, env.pt
	local belt = WorldKit.model(W, "ConveyorGantry")
	local x = 140
	-- Belt ramp: 4 wide at 25 degrees from the hopper (z -42) up to the bridge deck at y 36, z 35.
	WorldKit.ramp(
		belt,
		pt(x, 0, -42),
		pt(x, 36, 35),
		4,
		{ name = "BeltRamp", color = Color3.fromRGB(44, 44, 46) }
	)
	-- Supports every ~19 studs under the ramp and the bridge.
	for i = 1, 4 do
		local t = i / 4.2
		local z = -42 + 77 * t
		local y = 36 * t
		part(
			belt,
			"Trestle",
			Vector3.new(1.2, y - 1, 1.2),
			at(x, (y - 1) / 2, z),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	-- Bridge deck at y 36 from the ramp head west to the boiler house door (floor 3).
	local deckColor = Color3.fromRGB(60, 62, 66)
	Structures.catwalk(
		env,
		belt,
		{ x0 = 21, x1 = 138, z0 = 33, z1 = 39 },
		36,
		{ "S", "N", { "E", 33, 34 } },
		deckColor
	)
	Structures.catwalk(env, belt, { x0 = 138, x1 = x + 2, z0 = 35, z1 = 39 }, 36, { "E", "N" }, deckColor)
	for bx = 40, 120, 20 do
		part(
			belt,
			"BridgePier",
			Vector3.new(1.4, 34.6, 1.4),
			at(bx, 17.3, 36),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	-- Coal residue streaks down the belt (paint only) and the Authority-era hazard sign.
	for i = 1, 6 do
		local t = i / 7
		local z = -42 + 77 * t
		local y = 36 * t
		local streak = decor(
			D,
			"CoalStreak",
			Vector3.new(1.4, 0.05, 6 + i % 3 * 3),
			CFrame.lookAt(pt(x, y + 0.55, z), pt(x, y + 0.55 + 36 / 77 * 6, z + 6)),
			Color3.fromRGB(26, 26, 28),
			Enum.Material.Sand
		)
		streak.Transparency = 0.1
	end
end

-- ─── Switchyard, gatehouse, yard props ──────────────────────────────────────

local function fenceRun(
	env: Structures.Env,
	parent: Instance,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	gaps: { { number } }
)
	-- Fence between two points with gaps given as { from, to } distances along the run.
	local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	local dx, dz = (bx - ax) / length, (bz - az) / length
	local cursor = 0
	local function panel(from: number, to: number)
		if to - from < 0.5 then
			return
		end
		local mid = (from + to) / 2
		local cf = CFrame.lookAt(
			env.pt(ax + dx * mid, 2.5, az + dz * mid),
			env.pt(ax + dx * (mid + 1), 2.5, az + dz * (mid + 1))
		)
		part(parent, "Fence", Vector3.new(0.3, 5, to - from), cf, C.Galvanized, Enum.Material.DiamondPlate)
		for p = from, to, 10 do
			detail(
				parent,
				"FencePost",
				Vector3.new(0.5, 5.6, 0.5),
				env.at(ax + dx * p, 2.8, az + dz * p),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	for _, gap in gaps do
		panel(cursor, gap[1])
		cursor = gap[2]
	end
	panel(cursor, length)
end

local function buildSwitchyard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local yard = WorldKit.model(W, "Switchyard")
	for i, p in { { -62, -122, 0 }, { -28, -122, math.pi }, { -62, -98, 0 }, { -28, -98, math.pi } } do
		local transformer = Structures.transformer(env, yard, p[1], p[2], p[3])
		transformer.Name = "Transformer" .. i
		audio(transformer, "Hum")
	end
	Structures.gantry(env, yard, -45, -110, 50, 18)
	Structures.gantry(env, yard, -45, -135, 50, 18)
	-- Perimeter fence x -80..-10, z -150..-80 with 10-wide gaps north (x -45), west (z -115) and south (x -45).
	fenceRun(env, yard, -80, -150, -10, -150, { { 30, 40 } })
	fenceRun(env, yard, -80, -80, -10, -80, { { 30, 40 } })
	fenceRun(env, yard, -80, -150, -80, -80, { { 30, 40 } })
	fenceRun(env, yard, -10, -150, -10, -80, {})
	WorldKit.floodMast(D, at(-18, 0, -88), 20)
	WorldKit.sign(
		D,
		at(-45, 5, -79.6) * CFrame.Angles(0, math.pi, 0),
		"SWITCHYARD 2",
		Vector2.new(6, 1.4),
		"hazard",
		"HIGH VOLTAGE · AUTHORISED ONLY"
	)
	zone(ctx, "SwitchyardZone", -45, 9, -115, 70, 18, 70, "Interior")
end

local function buildGatehouse(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local gate = Structures.building(env, {
		parent = W,
		name = "Gatehouse",
		x0 = 8,
		x1 = 20,
		z0 = -194,
		z1 = -184,
		floors = 1,
		color = BRICK_DARK,
		openings = {
			{ side = "W", at = -189 },
			{ side = "E", at = -189 },
			{ side = "S", at = 14, bottom = 3.5, top = 8, width = 4 },
		},
		lamps = { { x = 14, z = -189, floor = 0 } },
	})
	WorldKit.sign(
		D,
		at(14, 7, -194.3),
		"STATION ON RESERVE",
		Vector2.new(9, 2.4),
		"hazard",
		"Call Corvane dispatch before entering"
	)
	-- Barrier arm and posts across the road (paint-level detail, never blocks).
	for _, x in { -9, 5 } do
		detail(D, "GatePost", Vector3.new(1, 5, 1), at(x, 2.5, -190), C.SteelDark, Enum.Material.Metal)
	end
	detail(D, "BarrierArm", Vector3.new(11, 0.6, 0.6), at(-2, 5.6, -190), C.Safety, Enum.Material.Metal)
	-- Zipline Z4 lands on this pole (the cable itself is built from MapLayout.Ziplines).
	local pole = WorldKit.model(W, "Z4EndPole")
	part(pole, "Pole", Vector3.new(1, 10, 1), at(0, 5, -190), C.SteelDark, Enum.Material.Metal)
	detail(pole, "Cap", Vector3.new(2.2, 0.6, 2.2), at(0, 10.3, -190), C.Signal, Enum.Material.Metal)
	zone(ctx, "GateZone", 14, 5, -189, 12, 10, 10, "Interior")
	-- Road markings from the gate toward the yard (paint only).
	for z = -180, -40, 14 do
		decor(
			D,
			"RoadDash",
			Vector3.new(0.7, 0.05, 7),
			at(0, 0.05, z),
			Color3.fromRGB(226, 200, 90),
			Enum.Material.SmoothPlastic
		)
	end
	return gate
end

local function buildYardProps(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	-- Open yards need cover every 55-90 studs: barriers and containers around the north and east.
	for _, p in
		{
			{ 30, 110, 0 },
			{ 70, 120, 0.5 },
			{ 120, 80, 0 },
			{ 110, 20, 1.2 },
			{ 160, -10, 0 },
			{ -70, 40, 0 },
			{ -75, 150, 0.4 },
			{ -20, -50, 0 },
			{ 150, 150, 0.8 },
			{ -160, 140, 0 },
			{ -170, -20, 0 },
		}
	do
		WorldKit.barrier(W, at(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0), 8)
	end
	for i, p in
		{ { 40, 80, 0 }, { 110, 120, math.pi / 2 }, { -80, 100, 0.2 }, { 170, 40, 0 }, { 60, -170, 0.3 } }
	do
		WorldKit.container(
			W,
			at(p[1], 0, p[2]) * CFrame.Angles(0, p[3], 0),
			({ CORVANE_RED, C.Steel, C.Rust, Color3.fromRGB(70, 90, 100), C.Safety })[i],
			"CVN-" .. (400 + i * 7)
		)
	end
	-- Light poles along the road and the yard.
	for _, p in { { 12, -120 }, { -12, -60 }, { 40, 55 }, { -85, -40 } } do
		WorldKit.floodMast(D, at(p[1], 0, p[2]), 18)
	end
	-- Corvane letters on the boiler house wall.
	WorldKit.letters(
		D,
		at(-15, 38, 24.2) * CFrame.Angles(0, math.pi, 0),
		"CORVANE POWER",
		5,
		Color3.fromRGB(236, 232, 224)
	)
end

-- ─── Public ─────────────────────────────────────────────────────────────────

function CinderYard.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local env = Structures.env(origin)
	local ctx: Ctx = {
		env = env,
		S = WorldKit.model(structure, "Cinder Yard"),
		W = WorldKit.model(streamed or detailParent, "Cinder Yard"),
		D = WorldKit.model(detailParent, "Cinder Yard"),
	}
	ctx.W:SetAttribute("DriftlinePoi", "Cinder Yard")
	buildTowers(ctx)
	buildChimney(ctx)
	buildHall(ctx)
	buildBoiler(ctx)
	buildControl(ctx)
	buildAshYard(ctx)
	buildConveyor(ctx)
	buildSwitchyard(ctx)
	buildGatehouse(ctx)
	buildYardProps(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 12)
	Structures.slim(ctx.W)
	return 125 -- billboard height above ground (over the chimney)
end

CinderYard.probes = {
	-- Turbine hall.
	{
		name = "Hall west big door -> aisle -> east big door",
		points = { { -52, 0, 0 }, { -37, 0, 0 }, { -37, 0, 8 }, { 70, 0, 8 }, { 70, 0, 0 }, { 92, 0, 0 } },
	},
	{ name = "Hall gap between turbines 2 and 3", points = { { 32.5, 0, -8 }, { 32.5, 0, 8 } } },
	{ name = "Hall south door x0 -> aisle", points = { { 0, 0, -27 }, { 0, 0, -10 }, { -2, 0, -10 } } },
	{
		name = "Hall south door x60 -> north aisle",
		points = { { 60, 0, -27 }, { 60, 0, -10 }, { 70, 0, -10 }, { 70, 0, 8 } },
	},
	{ name = "Hall north door -> boiler house", points = { { -10, 0, 20 }, { -10, 0, 28 }, { -10, 0, 34 } } },
	{
		name = "Hall south ramp up to catwalk 12",
		points = { { -46, 0, -15 }, { -26, 12, -15 }, { -22, 12, -15 }, { -22, 12, -21 }, { 60, 12, -21 } },
	},
	{
		name = "Hall catwalk 12 -> ramp -> catwalk 24",
		points = {
			{ -22, 12, -15 },
			{ -20, 12, -15 },
			{ 0, 24, -15 },
			{ 3, 24, -15 },
			{ 3, 24, -21 },
			{ 17, 24, -21 },
		},
	},
	{ name = "Cross bridge at 24", points = { { 20, 24, -21 }, { 20, 24, 0 }, { 20, 24, 21 } } },
	{
		name = "North ramp up to catwalk 12",
		points = { { 84, 0, 15 }, { 64, 12, 15 }, { 61, 12, 15 }, { 61, 12, 21 }, { 0, 12, 21 } },
	},
	{
		name = "North catwalk 12 -> ramp -> catwalk 24",
		points = {
			{ 61, 12, 15 },
			{ 58, 12, 15 },
			{ 38, 24, 15 },
			{ 35, 24, 15 },
			{ 35, 24, 21 },
			{ -30, 24, 21 },
		},
	},
	{
		name = "Roof hatch ramp 24 -> 36",
		points = { { 56, 24, -21 }, { 56, 24, -15 }, { 60, 24, -15 }, { 80, 36, -15 }, { 84, 36, -15 } },
	},
	{
		name = "Hall roof walk",
		points = { { 84, 36, -15 }, { 84, 36, 4 }, { -40, 36, 4 }, { -40, 36, -14 } },
	},
	{ name = "Hall west mast foot", points = { { -62, 0, 8 }, { -57.5, 0, 8 }, { -57.5, 0, 14 } } },
	{
		name = "Hall S catwalk 12 -> control bridge door",
		points = { { 50, 12, -21 }, { 50, 12, -27 }, { 50, 12, -34 } },
	},
	-- Boiler house.
	{ name = "Boiler west door -> aisle", points = { { -52, 0, 50 }, { -40, 0, 50 }, { 15, 0, 50 } } },
	{
		name = "Boiler north door -> east stack",
		points = { { -15, 0, 77 }, { -15, 0, 72 }, { 17, 0, 72 }, { 17, 0, 66 }, { 16, 0, 66 } },
	},
	{
		name = "Boiler west stack floor 0 -> 4",
		points = {
			{ -46, 0, 34 },
			{ -26, 12, 34 },
			{ -22, 12, 34 },
			{ -22, 12, 42 },
			{ -26, 12, 42 },
			{ -46, 24, 42 },
			{ -47.5, 24, 42 },
			{ -47.5, 24, 34 },
			{ -46, 24, 34 },
			{ -26, 36, 34 },
			{ -22, 36, 34 },
			{ -22, 36, 42 },
			{ -26, 36, 42 },
			{ -46, 48, 42 },
			{ -40, 48, 42 },
		},
	},
	{
		name = "Boiler east stack floor 0 -> 4",
		points = {
			{ 16, 0, 66 },
			{ -4, 12, 66 },
			{ -8, 12, 66 },
			{ -8, 12, 58 },
			{ -4, 12, 58 },
			{ 16, 24, 58 },
			{ 17.5, 24, 58 },
			{ 17.5, 24, 66 },
			{ 16, 24, 66 },
			{ -4, 36, 66 },
			{ -8, 36, 66 },
			{ -8, 36, 58 },
			{ -4, 36, 58 },
			{ 16, 48, 58 },
			{ 17.5, 48, 58 },
		},
	},
	{ name = "Boiler east door", points = { { 22, 0, 45 }, { 10, 0, 45 }, { -2, 0, 45 } } },
	{
		name = "Boiler roof walk",
		points = { { -47.5, 48, 42 }, { -47.5, 48, 52 }, { 17.5, 48, 52 }, { 17.5, 48, 70 } },
	},
	{ name = "Boiler east mast foot", points = { { 30, 0, 56 }, { 26, 0, 56 }, { 26, 0, 62 } } },
	-- Control block.
	{
		name = "Control south door -> ramp up",
		points = { { 50, 0, -73 }, { 50, 0, -62 }, { 44, 0, -62 }, { 24, 12, -62 }, { 22.5, 12, -62 } },
	},
	{
		name = "Control floor 2 -> roof ramp",
		points = { { 22.5, 12, -62 }, { 22.5, 12, -50 }, { 24, 12, -50 }, { 44, 24, -50 }, { 50, 24, -52 } },
	},
	{ name = "Control bridge to the hall", points = { { 50, 12, -38 }, { 50, 12, -30 }, { 50, 12, -23 } } },
	{
		name = "Control exterior roof ramp",
		points = { { 122, 0, -43 }, { 120, 0, -43 }, { 80, 24, -43 }, { 70, 24, -43 } },
	},
	{ name = "Control back door E", points = { { 84, 0, -62 }, { 70, 0, -62 }, { 60, 0, -62 } } },
	-- Towers, switchyard, gate, conveyor.
	{
		name = "Tower 1 leg east -> centre -> leg west",
		points = { { -86, 0, -60 }, { -130, 0, -60 }, { -174, 0, -60 } },
	},
	{
		name = "Tower 1 leg north -> south",
		points = { { -130, 0, -18 }, { -130, 0, -60 }, { -130, 0, -102 } },
	},
	{ name = "Tower 2 leg east -> west", points = { { -86, 0, 70 }, { -130, 0, 70 }, { -174, 0, 70 } } },
	{ name = "Tower 2 leg north -> south", points = { { -130, 0, 112 }, { -130, 0, 70 }, { -130, 0, 28 } } },
	{ name = "Switchyard north gap -> south gap", points = { { -45, 0, -77 }, { -45, 0, -153 } } },
	{ name = "Switchyard west gap", points = { { -85, 0, -115 }, { -75, 0, -115 }, { -52, 0, -115 } } },
	{ name = "Gate road", points = { { 4, 0, -196 }, { 4, 0, -160 }, { 4, 0, -80 } } },
	{
		name = "Conveyor ramp up",
		points = {
			{ 140, 0, -56 },
			{ 140, 0, -43 },
			{ 140, 36, 35 },
			{ 140, 36, 36.8 },
			{ 130, 36, 36.8 },
			{ 24, 36, 36.8 },
		},
	},
	{
		name = "Boiler floor 3 door from the bridge",
		points = { { 24, 36, 36.8 }, { 16, 36, 36.8 }, { 0, 36, 36.8 } },
	},
	{ name = "Ash yard heap climb", points = { { 105, 0, -125 }, { 105, 12, -108 } } },
}

return CinderYard
