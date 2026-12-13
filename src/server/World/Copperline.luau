--[[
	Copperline (Minor location, Low loot)

	Corvane Power 11 kV substation and pylon yard (spec: docs/specs/map/p11-copperline.md).
	Local frame: origin = pad centre at ground level (world y 12), +X east, +Z north. R3 runs
	along z ~ -50 through the pad and R5 ends on it from the south (both stay out of the layout).

	  three 70 stud lattice pylons at (-40,-20), (5,5), (50,30) along the line; the platforms of
	  pylon 1 and 3 at 70 hold the ends of Z2 / Z3 and the vertical zips Copperline.Pylon1/3
	  switchyard x -125..-55, z -25..55 (fenced, gaps every 30): 6 transformers, 4 gantries, ducts
	  control building x 62..92, z -32..-10 (roof 12, ramp on the north face)
	  spool yard x -25..45, z 62..108: cable drums, crane truck, the beacon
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

local Copperline = {}

Copperline.Name = "Copperline"
Copperline.Radius = 140

local CORVANE = Color3.fromRGB(220, 130, 40)
local GREY = Color3.fromRGB(150, 156, 160)
local ORANGE = Color3.fromRGB(255, 120, 30)

type Ctx = {
	env: Structures.Env,
	S: Instance,
	W: Instance,
	D: Instance,
}

local PYLONS = { { -40, -20 }, { 5, 5 }, { 50, 30 } }
local DECK = 70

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

local function audio(model: Instance, cue: string)
	model:SetAttribute("Cue", cue)
	model:AddTag("DriftlineAudioSource")
end

local function bar(
	env: Structures.Env,
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	thick: number,
	color: Color3,
	collide: boolean?
)
	local pa, pb = env.pt(a.X, a.Y, a.Z), env.pt(b.X, b.Y, b.Z)
	local p = (if collide then part else detail)(
		parent,
		name,
		Vector3.new(thick, thick, (pb - pa).Magnitude),
		CFrame.lookAt((pa + pb) / 2, pb),
		color,
		Enum.Material.Metal
	)
	return p
end

-- ─── Pylons ─────────────────────────────────────────────────────────────────

local function buildPylon(ctx: Ctx, index: number)
	local env, S, W, D = ctx.env, ctx.S, ctx.W, ctx.D
	local px, pz = PYLONS[index][1], PYLONS[index][2]
	local hasDeck = index ~= 2
	local steel = Color3.fromRGB(176, 180, 184)
	-- Legs: 12 x 12 base to 8 x 8 at the top; X braces in four panels on every face.
	local corners = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }
	for _, c in corners do
		bar(
			env,
			S,
			"Leg",
			Vector3.new(px + c[1] * 6, 0, pz + c[2] * 6),
			Vector3.new(px + c[1] * 3.4, DECK, pz + c[2] * 3.4),
			0.8,
			steel,
			true
		)
	end
	local levels = { 0, 17, 35, 52, 70 }
	local function half(y: number): number
		return 6 - (y / DECK) * 2.6
	end
	for i = 1, 4 do
		local y0, y1 = levels[i], levels[i + 1]
		local w0, w1 = half(y0), half(y1)
		for f = 1, 4 do
			local c, d = corners[f], corners[f % 4 + 1]
			local a = Vector3.new(px + c[1] * w0, y0, pz + c[2] * w0)
			local b = Vector3.new(px + d[1] * w1, y1, pz + d[2] * w1)
			bar(env, W, "Brace", a, b, 0.35, steel)
		end
	end
	for _, y in levels do
		local w = half(y)
		for f = 1, 4 do
			local c, d = corners[f], corners[f % 4 + 1]
			bar(
				env,
				W,
				"Ring",
				Vector3.new(px + c[1] * w, y, pz + c[2] * w),
				Vector3.new(px + d[1] * w, y, pz + d[2] * w),
				0.35,
				steel
			)
		end
	end
	-- Cross arms (S, persistent) at 62 and 52 with insulator strings and aircraft balls.
	local arms = { { 62, 9 }, { 52, 7 } }
	for _, arm in arms do
		part(
			S,
			"CrossArm",
			Vector3.new(arm[2] * 2, 0.8, 0.8),
			env.at(px, arm[1], pz),
			steel,
			Enum.Material.Metal
		)
		for _, sx in { -arm[2], 0, arm[2] } do
			detail(
				D,
				"Insulator",
				Vector3.new(0.5, 3, 0.5),
				env.at(px + sx, arm[1] - 2, pz),
				Color3.fromRGB(190, 200, 190),
				Enum.Material.SmoothPlastic
			)
		end
	end
	-- Aircraft balls on the top arm tips.
	for _, sx in { -9, 9 } do
		decor(
			D,
			"AircraftBall",
			Vector3.new(2.6, 2.6, 2.6),
			env.at(px + sx, 64, pz),
			ORANGE,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	if hasDeck then
		-- Platform at 70: deck, railing all round (3.4), shield plate, ledge and column for the vertical zip.
		Structures.slab(
			env,
			W,
			"PylonDeck" .. index,
			{ x0 = px - 4.6, x1 = px + 4.6, z0 = pz - 4.6, z1 = pz + 4.6 },
			DECK,
			0.8,
			nil,
			C.SteelDark,
			Enum.Material.DiamondPlate
		)
		part(
			S,
			"DeckPlate",
			Vector3.new(9.4, 0.8, 9.4),
			env.at(px, DECK - 0.4, pz),
			C.SteelDark,
			Enum.Material.DiamondPlate
		)
		local r = 3.4
		for _, e in
			{
				{ px - 4.5, pz - 4.5, px - 4.5, pz + 4.5 },
				{ px + 4.5, pz - 4.5, px + 4.5, pz + 4.5 },
				{ px - 4.5, pz + 4.5, px + 4.5, pz + 4.5 },
				{ px - 4.5, pz - 4.5, px - 1.8, pz - 4.5 },
				{ px + 1.8, pz - 4.5, px + 4.5, pz - 4.5 },
			}
		do
			SciFiKit.railing(W, env.pt(e[1], DECK, e[2]), env.pt(e[3], DECK, e[4]), r)
		end
		box(
			env,
			W,
			"ShieldPlate",
			px + 1.6,
			px + 4.4,
			DECK,
			DECK + 2.6,
			pz + 1,
			pz + 1.5,
			C.Steel,
			Enum.Material.Metal
		)
		-- Ledge to the column on the south side, anchors 1.2 from the column.
		Structures.catwalk(
			env,
			W,
			{ x0 = px - 1.8, x1 = px + 1.8, z0 = pz - 8.8, z1 = pz - 4.6 },
			DECK,
			{ "W", "E" },
			C.SteelDark
		)
		part(
			W,
			"ZipColumn",
			Vector3.new(1.2, DECK + 4, 1.2),
			env.at(px, (DECK + 4) / 2, pz - 9.2),
			C.SteelDark,
			Enum.Material.Metal
		)
		Structures.zipAnchors(
			env,
			W,
			"Copperline.Pylon" .. (if index == 1 then 1 else 3),
			env.pt(px, 1.2, pz - 8),
			env.pt(px, DECK + 3.4, pz - 8)
		)
		for _, p in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
			part(
				W,
				"ColumnStay",
				Vector3.new(0.5, 0.5, 4.6),
				env.at(px + p[1] * 0.7, DECK - 0.8, pz - 6.8) * CFrame.Angles(0, 0, 0),
				C.Steel,
				Enum.Material.Metal
			).CanCollide =
				false
		end
	else
		part(S, "Cap", Vector3.new(1, 6, 1), env.at(px, DECK + 3, pz), steel, Enum.Material.Metal)
	end
	-- Fenced base with a ladder cage (cosmetic) and a danger sign.
	for _, e in
		{
			{ px - 9, pz - 11, px + 9, pz - 11 },
			{ px - 9, pz + 11, px + 9, pz + 11 },
			{ px - 9, pz - 5, px - 9, pz + 11 },
			{ px + 9, pz - 11, px + 9, pz + 11 },
		}
	do
		local a, b = env.pt(e[1], 0, e[2]), env.pt(e[3], 0, e[4])
		local p = part(
			W,
			"BaseFence",
			Vector3.new(0.3, 3.4, (b - a).Magnitude),
			CFrame.lookAt((a + b) / 2 + Vector3.new(0, 1.7, 0), b + Vector3.new(0, 1.7, 0)),
			GREY,
			Enum.Material.Metal
		)
		p.Transparency = 0.5
	end
	box(env, W, "BaseFoot", px - 6.6, px + 6.6, 0, 0.5, pz - 6.6, pz + 6.6, C.ConcreteDark)
	for i = 0, 6 do
		detail(
			D,
			"LadderRung",
			Vector3.new(1.4, 0.2, 0.2),
			env.at(px + 6.2, 2 + i * 3, pz - 1),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	WorldKit.sign(D, env.at(px - 6.2, 5, pz - 11.3, "S"), "DANGER · 11 kV", Vector2.new(5, 1.4), "hazard")
end

local function buildLines(ctx: Ctx)
	local env, D = ctx.env, ctx.D
	-- Three phases per span between the arm tips (perpendicular offset along the arms' x axis).
	for i = 1, 2 do
		local a, b = PYLONS[i], PYLONS[i + 1]
		for _, off in { { 62, -9 }, { 62, 9 }, { 52, 0 } } do
			local pa = Vector3.new(a[1] + off[2], off[1] - 4, a[2])
			local pb = Vector3.new(b[1] + off[2], off[1] - 4, b[2])
			local mid = (pa + pb) / 2 - Vector3.new(0, 1.5, 0)
			bar(env, D, "Conductor", pa, mid, 0.25, C.SteelDark)
			bar(env, D, "Conductor", mid, pb, 0.25, C.SteelDark)
			decor(
				D,
				"AircraftBall",
				Vector3.new(2.2, 2.2, 2.2),
				env.at(mid.X, mid.Y + 1.4, mid.Z),
				ORANGE,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end
end

-- ─── Switchyard ─────────────────────────────────────────────────────────────

local SY = { x0 = -125, x1 = -55, z0 = -25, z1 = 55 }

local function fenceSide(ctx: Ctx, alongX: boolean, c: number, a0: number, a1: number)
	local env = ctx.env
	local length = a1 - a0
	local pos = 0
	while pos < length do
		local to = math.min(pos + 24, length)
		if to - pos > 0.5 then
			local f
			if alongX then
				f = env.box(
					ctx.W,
					"Fence",
					a0 + pos,
					a0 + to,
					0,
					4,
					c - 0.15,
					c + 0.15,
					GREY,
					Enum.Material.Metal
				)
			else
				f = env.box(
					ctx.W,
					"Fence",
					c - 0.15,
					c + 0.15,
					0,
					4,
					a0 + pos,
					a0 + to,
					GREY,
					Enum.Material.Metal
				)
			end
			f.Transparency = 0.45
		end
		pos += 30
	end
end

local function buildSwitchyard(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	fenceSide(ctx, true, SY.z0, SY.x0, SY.x1)
	fenceSide(ctx, true, SY.z1, SY.x0, SY.x1)
	fenceSide(ctx, false, SY.x0, SY.z0, SY.z1)
	fenceSide(ctx, false, SY.x1, SY.z0, SY.z1)
	box(
		env,
		W,
		"YardPad",
		SY.x0 + 1,
		SY.x1 - 1,
		0,
		0.12,
		SY.z0 + 1,
		SY.z1 - 1,
		Color3.fromRGB(120, 116, 108),
		Enum.Material.Pebble
	).CanCollide =
		false
	-- Transformers: two rows of three, 9 high with radiator fins.
	for _, z in { 5, 40 } do
		for _, x in { -110, -86, -62 } do
			local t = WorldKit.model(W, "Transformer")
			box(env, t, "Tank", x - 3, x + 3, 0, 7, z - 3, z + 3, CORVANE, Enum.Material.Metal)
			box(env, t, "Conservator", x - 2, x + 2, 7, 9, z - 1.2, z + 1.2, GREY, Enum.Material.Metal)
			for i = -2, 2 do
				detail(
					D,
					"Fin",
					Vector3.new(0.3, 5, 1),
					env.at(x + 3.4, 3.8, z + i * 1.1),
					GREY,
					Enum.Material.Metal
				)
			end
			for i = -1, 1 do
				detail(
					D,
					"Bushing",
					Vector3.new(0.7, 2.4, 0.7),
					env.at(x + i * 1.6, 10.2, z - 2.4),
					Color3.fromRGB(190, 200, 190),
					Enum.Material.SmoothPlastic
				)
			end
			audio(t, "Generator")
		end
	end
	-- Gantries: portals across the lanes (columns 10 apart, beam at 14).
	for _, g in { { -98, 22 }, { -74, 22 }, { -98, -12 }, { -74, 50 } } do
		for _, s in { -5, 5 } do
			part(
				W,
				"GantryColumn",
				Vector3.new(1.2, 14, 1.2),
				env.at(g[1] + s, 7, g[2]),
				C.SteelDark,
				Enum.Material.Metal
			)
		end
		part(
			W,
			"GantryBeam",
			Vector3.new(12, 1.2, 1.2),
			env.at(g[1], 14, g[2]),
			C.SteelDark,
			Enum.Material.Metal
		)
		for _, s in { -3, 0, 3 } do
			detail(
				D,
				"Insulator",
				Vector3.new(0.5, 3, 0.5),
				env.at(g[1] + s, 12, g[2]),
				Color3.fromRGB(190, 200, 190),
				Enum.Material.SmoothPlastic
			)
		end
	end
	-- Cable ducts (crouch cover, 2 high) beside the lanes.
	for _, d in { { -87, -84, 12, 30 }, { -63, -60, 12, 30 }, { -113, -110, 12, 30 } } do
		box(env, W, "CableDuct", d[1], d[2], 0, 2, d[3], d[4], C.ConcreteDark)
	end
	-- Lockout tag on one breaker cabinet.
	box(env, W, "BreakerCabinet", -122, -119, 0, 6, 14, 19, C.Steel, Enum.Material.Metal)
	WorldKit.sign(
		D,
		env.at(-118.4, 4, 16.5, "E"),
		"LOCKED OUT · DO NOT RESTORE",
		Vector2.new(2.8, 1.0),
		"hazard"
	)
	WorldKit.sign(
		D,
		env.at(-98, 5, SY.z0 - 0.4, "S"),
		"CORVANE POWER · SWITCHYARD 11",
		Vector2.new(9, 1.6),
		"authority"
	)
	LightingZones.makeZone(D, "YardLight", env.at(-90, 6, 15), Vector3.new(70, 12, 80), "Interior")
end

-- ─── Control building, spool yard ───────────────────────────────────────────

local function buildControl(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	Structures.building(env, {
		parent = W,
		name = "ControlBuilding",
		x0 = 62,
		x1 = 92,
		z0 = -32,
		z1 = -10,
		floors = 1,
		floorHeight = 12,
		parapet = 3,
		parapetGaps = { N = { { 10, 6 } } },
		color = Color3.fromRGB(176, 168, 150),
		roofColor = C.ConcreteDark,
		jointSpacing = 10,
		openings = {
			{ side = "S", at = 70, width = 5, bottom = 0, top = 8 },
			{ side = "W", at = -21, width = 5, bottom = 0, top = 8 },
		},
		windows = {
			{ side = "S", floors = { 0 }, spacing = 8, width = 3, bottom = 3.5, top = 8, from = 76, to = 90 },
			{
				side = "E",
				floors = { 0 },
				spacing = 8,
				width = 3,
				bottom = 3.5,
				top = 8,
				from = -28,
				to = -14,
			},
		},
		lamps = {
			{ x = 70, z = -21, floor = 0, color = C.LampCool },
			{ x = 84, z = -21, floor = 0, color = C.LampCool },
		},
		noNosing = true,
	})
	-- Relay panels along the north wall and a desk; roof ramp on the north face.
	for i = 0, 3 do
		box(env, W, "RelayPanel", 66 + i * 6.5, 70 + i * 6.5, 0, 7, -12.6, -11, C.Steel, Enum.Material.Metal)
	end
	box(env, W, "Desk", 80, 88, 0, 2.6, -28, -25, C.SteelDark, Enum.Material.Metal)
	WorldKit.ramp(W, env.pt(88, 0, -7.5), env.pt(70, 12, -7.5), 5, { name = "RoofRamp", noNosing = true })
	box(env, W, "RoofLanding", 64, 70, 11.2, 12, -10, -5, C.ConcreteDark)
	WorldKit.sign(
		D,
		env.at(77, 9, -32.6, "S"),
		"CONTROL · 11 kV · AUTHORISED",
		Vector2.new(9, 1.6),
		"authority"
	)
	LightingZones.makeZone(D, "ControlZone", env.at(77, 6, -21), Vector3.new(30, 12, 22), "ControlRoom")
end

local function buildSpool(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	-- Cable drums (6 high, climbable with a smaller one beside), vertical axis.
	for i, p in
		{
			{ -20, 70, 6 },
			{ -8, 74, 3 },
			{ 4, 70, 6 },
			{ 16, 76, 6 },
			{ 28, 70, 3 },
			{ 36, 84, 6 },
			{ -12, 96, 6 },
		}
	do
		local d = part(
			W,
			"CableDrum",
			Vector3.new(p[3], 7, 7),
			env.at(p[1], p[3] / 2, p[2]) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(150, 112, 70),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		d.Name = "CableDrum" .. i
		detail(
			D,
			"DrumCable",
			Vector3.new(p[3] - 0.6, 5, 5),
			env.at(p[1], p[3] / 2, p[2]) * CFrame.Angles(0, 0, math.pi / 2),
			CORVANE,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
	end
	-- Parked crane truck.
	box(env, W, "TruckBed", 6, 12, 1, 3.4, 90, 106, C.SteelDark, Enum.Material.Metal)
	box(env, W, "TruckCab", 6, 12, 1, 6, 106, 110, CORVANE, Enum.Material.Metal)
	for _, z in { 92, 100, 108 } do
		part(
			W,
			"Wheel",
			Vector3.new(2.6, 2.6, 6.4),
			env.at(9, 1.3, z) * CFrame.Angles(0, 0, math.pi / 2),
			C.SteelDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		).Size =
			Vector3.new(2.6, 2.6, 6.4)
	end
	bar(env, W, "CraneBoom", Vector3.new(9, 4, 94), Vector3.new(9, 18, 84), 1.2, C.Warning)
	WorldKit.sign(D, env.at(9, 8, 111.4, "N"), "CORVANE · CABLE STORE", Vector2.new(6, 1.4), "authority")
	-- Pylon painter's harness left at the base of pylon 3.
	decor(
		D,
		"Harness",
		Vector3.new(1.6, 0.4, 1.6),
		env.at(56, 0.3, 24),
		Color3.fromRGB(230, 90, 40),
		Enum.Material.Fabric
	)
	WorldKit.floodMast(W, env.at(-20, 0, 60), 14, C.SteelDark)
	WorldKit.floodMast(W, env.at(100, 0, -40), 14, C.SteelDark)
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function Copperline.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "Copperline"),
		W = WorldKit.model(streamed or detailParent, "Copperline"),
		D = WorldKit.model(detailParent, "Copperline"),
	}
	for i = 1, 3 do
		buildPylon(ctx, i)
	end
	buildLines(ctx)
	buildSwitchyard(ctx)
	buildControl(ctx)
	buildSpool(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 4)
	Structures.slim(ctx.W)
	return 90 -- billboard height above ground (over the pylons)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

Copperline.probes = {
	{
		name = "Switchyard south gap through the lanes",
		points = {
			{ -98, 0, -40 },
			{ -98, 0, -26 },
			{ -98, 0, -20 },
			{ -98, 0, 12 },
			{ -98, 0, 30 },
			{ -98, 0, 46 },
			{ -98, 0, 60 },
		},
	},
	{ name = "Switchyard west gap", points = { { -135, 0, 32 }, { -126, 0, 32 }, { -98, 0, 32 } } },
	{
		name = "Control building south door",
		points = { { 70, 0, -42 }, { 70, 0, -33 }, { 70, 0, -22 }, { 80, 0, -22 } },
	},
	{
		name = "Control building west door",
		points = { { 52, 0, -21 }, { 62, 0, -21 }, { 68, 0, -21 }, { 74, 0, -21 } },
	},
	{
		name = "Control roof ramp",
		points = {
			{ 96, 0, -7.5 },
			{ 88, 0, -7.5 },
			{ 70, 12, -7.5 },
			{ 67, 12, -8 },
			{ 67, 12, -14 },
			{ 78, 12, -21 },
		},
	},
	{
		name = "Spool yard lane",
		points = { { -30, 0, 64 }, { 10, 0, 64 }, { 22, 0, 64 }, { 22, 0, 100 } },
	},
	{ name = "Pylon 1 vertical zip foot", points = { { -56, 0, -28 }, { -49, 0, -28 }, { -44, 0, -28 } } },
	{ name = "Pylon 3 vertical zip foot", points = { { 34, 0, 22 }, { 41, 0, 22 }, { 46, 0, 22 } } },
}

return Copperline
