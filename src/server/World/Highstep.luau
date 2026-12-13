--[[
	Highstep (Medium location, Mid loot)

	A residential district of terraced houses climbing five terraces toward the western uplands
	(spec: docs/specs/map/p8-highstep.md). Local frame: origin = pad centre at the bottom terrace
	level (world y 20), +X east, +Z north. The terraces are terrain (landform Terraces): flat parts
	T1 x 119..175 (y 0), T2 49..105 (18), T3 -21..35 (36), T4 -91..-35 (54), T5 -161..-105 (72), each
	followed by a 14 stud face at 52 degrees. Retaining walls lie on the faces, public stairways (8
	wide, 35 degrees) climb them at z -150, 0 and 150.

	Landmark (persistent): the water tower on T5, a teal-banded tank on four legs (top 132) over a
	gallery at 100. The gallery, the T5 roofs and the tower top are the high point.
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

local Highstep = {}

Highstep.Name = "Highstep"
Highstep.Radius = 200

local TEAL = C.AuthorityTeal
local STUCCO = {
	Color3.fromRGB(214, 196, 170),
	Color3.fromRGB(196, 168, 146),
	Color3.fromRGB(182, 190, 172),
	Color3.fromRGB(210, 182, 140),
}

-- Terraces: flat west and east edge, level (local y).
local TERRACES = {
	{ west = 119, east = 175, y = 0 },
	{ west = 49, east = 105, y = 18 },
	{ west = -21, east = 35, y = 36 },
	{ west = -91, east = -35, y = 54 },
	{ west = -161, east = -105, y = 72 },
}
Highstep.Terraces = TERRACES

-- House rows (2 units of 14, 25 deep): terrace index and z start.
Highstep.Rows = {
	{ t = 1, z0 = -120 },
	{ t = 2, z0 = -100, boarded = true },
	{ t = 2, z0 = 20 },
	{ t = 3, z0 = 90 },
	{ t = 4, z0 = -120 },
	{ t = 4, z0 = 30 },
	{ t = 5, z0 = -100 },
	{ t = 5, z0 = 100 },
}
local ROW_DEPTH, ROW_LENGTH = 25, 28
local FH = 12

local TOWER_X, TOWER_Z = -110, 72
local GALLERY = 100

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

-- ─── Retaining walls and stairways ──────────────────────────────────────────

local function buildFaces(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	for k = 1, 4 do
		local lower, upper = TERRACES[k], TERRACES[k + 1]
		-- The wall panel lies on the 52 degree face (foot at lower.west, top at upper.east).
		local run = lower.west - upper.east
		local rise = upper.y - lower.y
		local length = math.sqrt(run * run + rise * rise)
		local angle = math.atan2(-rise, run)
		local cx, cy = (lower.west + upper.east) / 2, lower.y + rise / 2
		local panel = decor(
			D,
			"RetainingWall",
			Vector3.new(length, 0.5, 360),
			at(cx, cy + 0.3, 0) * CFrame.Angles(0, 0, angle) * CFrame.new(0, 0.25, 0),
			C.ConcreteLight,
			Enum.Material.Concrete
		)
		panel.Name = "RetainingWall"
		-- Joint lines.
		for z = -170, 170, 20 do
			decor(
				D,
				"WallJoint",
				Vector3.new(length, 0.2, 0.3),
				at(cx, cy + 0.65, z) * CFrame.Angles(0, 0, angle),
				C.ConcreteDark
			)
		end
		box(
			env,
			W,
			"WallFoot",
			lower.west - 1.2,
			lower.west,
			lower.y,
			lower.y + 1.5,
			-180,
			180,
			C.ConcreteDark
		)
		-- Public stairways at z -150, 0 and 150: 35 degrees, 8 wide.
		for _, z in { -150, 0, 150 } do
			local topX = upper.east
			local bottomX = topX + rise / math.tan(math.rad(34.5))
			WorldKit.ramp(
				W,
				env.pt(bottomX, lower.y, z),
				env.pt(topX, upper.y, z),
				8,
				{ name = "Stairway", railing = false, noNosing = true }
			)
			-- A fill wedge under the stair so it reads as masonry.
			local wedge = decor(
				D,
				"StairFill",
				Vector3.new((bottomX - topX), 0.4, 7.6),
				at((bottomX + topX) / 2, (lower.y + upper.y) / 2 - 0.6, z)
					* CFrame.Angles(0, 0, math.atan2(-rise, bottomX - topX)),
				C.ConcreteDark
			)
			wedge.Name = "StairFill"
		end
	end
end

-- ─── House rows ─────────────────────────────────────────────────────────────

local function buildRow(ctx: Ctx, index: number, row: { t: number, z0: number, boarded: boolean? })
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local ter = TERRACES[row.t]
	local x0 = ter.west + 3
	local x1 = x0 + ROW_DEPTH
	local z0, z1 = row.z0, row.z0 + ROW_LENGTH
	local zc1, zc2 = z0 + 7, z0 + 21
	local color = STUCCO[(index % #STUCCO) + 1]
	local ramps = Structures.switchback(x0 + 4, 17, zc1 - 3, zc1 + 3, 2)
	local openings = {
		{ side = "E", at = zc1, width = 4.5, bottom = 0, top = 8 },
		{ side = "E", at = zc2, width = 4.5, bottom = 0, top = 8 },
		{ side = "W", at = zc2, width = 4.5, bottom = 0, top = 8 },
	}
	local windows = {
		{
			side = "E",
			floors = { 1 },
			spacing = 14,
			width = 3,
			bottom = 3.5,
			top = 8,
			from = zc1 + 2.5,
			to = zc2 + 2.5,
		},
		{
			side = "W",
			floors = { 1 },
			spacing = 14,
			width = 3,
			bottom = 3.5,
			top = 8,
			from = zc1 + 2.5,
			to = zc2 + 2.5,
		},
	}
	Structures.building(env, {
		parent = W,
		name = "Row" .. index,
		x0 = x0,
		x1 = x1,
		z0 = z0,
		z1 = z1,
		floors = 2,
		floorHeight = FH,
		baseY = ter.y,
		parapet = 3,
		color = color,
		roofColor = C.ConcreteDark,
		jointSpacing = 14,
		openings = openings,
		windows = windows,
		ramps = ramps,
		noNosing = true,
		lamps = { { x = x0 + 12, z = zc2, floor = 0, color = C.LampWarm } },
	})
	-- Washing line from the row to a post on the street.
	decor(D, "WashingLine", Vector3.new(0.05, 0.05, 12), at(x1 + 6, ter.y + 7.5, z0 + 14), C.Stain)
	part(
		D,
		"LinePost",
		Vector3.new(0.4, 8, 0.4),
		at(x1 + 12, ter.y + 4, z0 + 14),
		C.SteelDark,
		Enum.Material.Metal
	).CanCollide =
		false
	for i = 0, 2 do
		decor(
			D,
			"Laundry",
			Vector3.new(0.05, 1.6, 1.4),
			at(x1 + 6, ter.y + 6.6, z0 + 9 + i * 3),
			STUCCO[((index + i) % #STUCCO) + 1]
		)
	end
	if row.boarded then
		for i = 0, 3 do
			decor(
				D,
				"Boards",
				Vector3.new(0.2, 3.2, 3.4),
				at(x1 + 0.2, ter.y + 5.5, z0 + 3 + i * 7),
				Color3.fromRGB(110, 84, 58),
				Enum.Material.Wood
			)
		end
		WorldKit.sign(
			D,
			at(x1 + 0.5, ter.y + 4.5, z0 + 14, "E"),
			"NOTICE OF EVICTION",
			Vector2.new(5, 1.4),
			"hazard",
			"Verdance Estates · Vacant"
		)
	end
	WorldKit.sign(
		D,
		at(x1 + 0.4, ter.y + 9, zc1 - 2.2, "E"),
		"TERRACE " .. row.t,
		Vector2.new(3.2, 0.9),
		"authority"
	)
	zone(
		ctx,
		"RowZone" .. index,
		(x0 + x1) / 2,
		ter.y + 12,
		(z0 + z1) / 2,
		ROW_DEPTH,
		24,
		ROW_LENGTH,
		"BrightInterior"
	)
end

-- Corner shop and clinic on T3: two bigger 2-floor buildings with internal ramps.
local function buildCivic(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local ter = TERRACES[3]
	for i, spec in
		{
			{
				name = "CornerShop",
				z0 = -34,
				z1 = -6,
				sign = "CORNER SHOP",
				color = Color3.fromRGB(214, 170, 120),
			},
			{
				name = "Clinic",
				z0 = 6,
				z1 = 34,
				sign = "CLINIC · MHA",
				color = Color3.fromRGB(226, 232, 230),
			},
		}
	do
		local x0, x1 = -18, 9
		local zc = (spec.z0 + spec.z1) / 2
		Structures.building(env, {
			parent = W,
			name = spec.name,
			x0 = x0,
			x1 = x1,
			z0 = spec.z0,
			z1 = spec.z1,
			floors = 2,
			floorHeight = FH,
			baseY = ter.y,
			parapet = 3,
			color = spec.color,
			roofColor = C.ConcreteDark,
			openings = {
				{ side = "E", at = zc, width = 6, bottom = 0, top = 9 },
				{ side = "W", at = zc + 6, width = 4.5, bottom = 0, top = 8 },
			},
			windows = {
				{
					side = "E",
					floors = { 0, 1 },
					spacing = 8,
					width = 3,
					bottom = 3.5,
					top = 8,
					from = spec.z0 + 4,
					to = spec.z1 - 4,
				},
			},
			ramps = Structures.switchback(x0 + 4, 17, zc - 3, zc + 3, 2),
			noNosing = true,
			lamps = {
				{ x = 0, z = zc, floor = 0, color = C.LampWarm },
				{ x = 0, z = zc, floor = 1, color = C.LampWarm },
			},
		})
		WorldKit.sign(
			D,
			at(x1 + 0.4, ter.y + 9.5, zc, "E"),
			spec.sign,
			Vector2.new(8, 1.8),
			"authority",
			if i == 1 then "Open late" else "Surge relief · first aid"
		)
		zone(ctx, spec.name .. "Zone", (x0 + x1) / 2, ter.y + 12, zc, 27, 24, 28, "BrightInterior")
	end
	WorldKit.cabinets(W, at(-12, ter.y, -33, "N"), 2)
end

-- ─── Water tower, plaza, funicular ──────────────────────────────────────────

local function buildTower(ctx: Ctx)
	local env, W, D, S = ctx.env, ctx.W, ctx.D, ctx.S
	local at = env.at
	local base = TERRACES[5].y
	-- Gallery deck at 100 (the long zipline Z4 starts on its south edge).
	Structures.catwalk(
		env,
		W,
		{ x0 = -126, x1 = -94, z0 = 48, z1 = 96 },
		GALLERY,
		{ "S", "N", "E", "W" },
		TEAL
	)
	for _, x in { -118, -102 } do
		for _, z in { 64, 80 } do
			part(
				W,
				"TowerLeg",
				Vector3.new(2, GALLERY - base, 2),
				at(x, base + (GALLERY - base) / 2, z),
				TEAL,
				Enum.Material.Metal
			)
			part(W, "LegUp", Vector3.new(1.4, 32, 1.4), at(x, GALLERY + 16, z), TEAL, Enum.Material.Metal)
		end
	end
	for _, y in { 85, 95 } do
		detail(D, "Brace", Vector3.new(16, 0.6, 0.6), at(TOWER_X, y, 64), TEAL, Enum.Material.Metal)
		detail(D, "Brace", Vector3.new(16, 0.6, 0.6), at(TOWER_X, y, 80), TEAL, Enum.Material.Metal)
	end
	Structures.tank(env, W, TOWER_X, TOWER_Z, 18, 24, C.VerdanceWhite, GALLERY + 8)
	-- The tank's teal MHA band and lettering; the silhouette repeats the tank and legs.
	decor(
		D,
		"TealBand",
		Vector3.new(1.2, 18.4, 18.4),
		at(TOWER_X, GALLERY + 22, TOWER_Z) * CFrame.Angles(0, 0, math.pi / 2),
		TEAL,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	WorldKit.letters(D, at(TOWER_X, GALLERY + 16, TOWER_Z - 9.4, "S"), "HIGHSTEP", 3, C.SteelDark)
	WorldKit.beacon(D, at(TOWER_X, GALLERY + 33, TOWER_Z), Color3.fromRGB(255, 52, 40))
	local sil = WorldKit.model(S, "WaterTower")
	for _, x in { -118, -102 } do
		for _, z in { 64, 80 } do
			detail(sil, "LegShell", Vector3.new(2.4, 60, 2.4), at(x, base + 30, z), TEAL, Enum.Material.Metal)
		end
	end
	detail(
		sil,
		"TankShell",
		Vector3.new(18.6, 24, 18.6),
		at(TOWER_X, GALLERY + 20, TOWER_Z),
		C.VerdanceWhite,
		Enum.Material.Metal
	)
	-- Vertical zipline Highstep.Tower: mast west of the gallery, plank onto the deck.
	local mast = WorldKit.model(W, "TowerMast")
	part(
		mast,
		"Column",
		Vector3.new(1.2, 34, 1.2),
		at(-128.6, base + 17, TOWER_Z),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.catwalk(
		env,
		mast,
		{ x0 = -128.6, x1 = -126, z0 = TOWER_Z - 3, z1 = TOWER_Z + 3 },
		GALLERY,
		{ "S", "N" },
		TEAL
	)
	Structures.zipAnchors(
		env,
		mast,
		"Highstep.Tower",
		env.pt(-127.4, base + 1.2, TOWER_Z),
		env.pt(-127.4, GALLERY + 3.4, TOWER_Z)
	)
	-- Plaza: kiosk, benches, bus shelter. Everything stays 40 studs clear of the end zone (-110, 0).
	Structures.building(env, {
		parent = W,
		name = "Kiosk",
		x0 = -128,
		x1 = -120,
		z0 = 42,
		z1 = 48,
		floors = 1,
		floorHeight = 8,
		baseY = base,
		parapet = 0,
		color = TEAL,
		material = Enum.Material.Metal,
		openings = { { side = "E", at = 45, width = 3.5 } },
		lamps = { { x = -124, z = 45, floor = 0, color = C.LampWarm } },
	})
	for _, p in { { -112, 30 }, { -112, 38 }, { -100, -44 } } do
		box(
			env,
			W,
			"Bench",
			p[1] - 0.6,
			p[1] + 0.6,
			base,
			base + 1.4,
			p[2] - 2,
			p[2] + 2,
			Color3.fromRGB(110, 84, 58),
			Enum.Material.Wood
		)
	end
	local shelter = WorldKit.model(W, "BusShelter")
	for _, x in { -122, -110 } do
		part(
			shelter,
			"Post",
			Vector3.new(0.5, 9, 0.5),
			at(x, base + 4.5, -52),
			C.SteelDark,
			Enum.Material.Metal
		)
		part(
			shelter,
			"Post",
			Vector3.new(0.5, 9, 0.5),
			at(x, base + 4.5, -46),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	box(env, shelter, "ShelterRoof", -123, -109, base + 9, base + 9.6, -53, -45, TEAL, Enum.Material.Metal)
	WorldKit.sign(
		D,
		at(-116, base + 6, -53.4, "S"),
		"BUS 14 · LOWER TERRACES",
		Vector2.new(7, 1.4),
		"authority"
	)
	zone(ctx, "TowerZone", TOWER_X, GALLERY, TOWER_Z, 34, 6, 50, "BrightInterior")
end

local function buildFunicular(ctx: Ctx)
	local env, W, D = ctx.env, ctx.W, ctx.D
	local at = env.at
	local mast = WorldKit.model(W, "FunicularMasts")
	part(mast, "LowMast", Vector3.new(1.2, 26, 1.2), at(161.6, 13, -40), C.SteelDark, Enum.Material.Metal)
	part(
		mast,
		"HighMast",
		Vector3.new(1.2, 102, 1.2),
		at(-151.6, TERRACES[5].y + 15, -40),
		C.SteelDark,
		Enum.Material.Metal
	)
	part(
		mast,
		"HighMastLower",
		Vector3.new(1.2, 1, 1.2),
		at(-151.6, 2, -40),
		C.SteelDark,
		Enum.Material.Metal
	)
	Structures.zipAnchors(env, mast, "Highstep.Funicular", env.pt(160.4, 24, -40), env.pt(-150.4, 100, -40))
	WorldKit.sign(
		D,
		at(158, 7, -43.4, "S"),
		"FUNICULAR · LOWER STATION",
		Vector2.new(8, 1.6),
		"authority",
		"Staff only · cable in service"
	)
end

local function buildStory(ctx: Ctx)
	local env, D = ctx.env, ctx.D
	local at = env.at
	-- Kids' chalk drawings of the water tower on T2's street, surge-relief posters on T1 walls.
	for i = 0, 4 do
		decor(
			D,
			"Chalk",
			Vector3.new(2.4, 0.04, 2.4),
			at(80 + (i % 3) * 5, 18.05, -20 + i * 4) * CFrame.Angles(0, i, 0),
			Color3.fromRGB(250, 246, 220)
		)
	end
	-- Street lamps on each terrace.
	for _, ter in TERRACES do
		for _, z in { -60, 60 } do
			local x = ter.east - 10
			part(
				D,
				"LampPost",
				Vector3.new(0.5, 8, 0.5),
				at(x, ter.y + 4, z),
				C.SteelDark,
				Enum.Material.Metal
			).CanCollide =
				false
			Structures.lamp(env, D, x, ter.y + 8.4, z, C.LampWarm, 36, false)
		end
	end
end

-- ─── Entry ──────────────────────────────────────────────────────────────────

function Highstep.build(
	structure: Instance,
	detailParent: Instance,
	origin: CFrame,
	streamed: Instance?
): number
	local ctx: Ctx = {
		env = Structures.env(origin),
		S = WorldKit.model(structure, "Highstep"),
		W = WorldKit.model(streamed or detailParent, "Highstep"),
		D = WorldKit.model(detailParent, "Highstep"),
	}
	buildFaces(ctx)
	for i, row in Highstep.Rows do
		buildRow(ctx, i, row)
	end
	buildCivic(ctx)
	buildTower(ctx)
	buildFunicular(ctx)
	buildStory(ctx)
	Structures.softenRails(ctx.W)
	Structures.capShadows({ ctx.S, ctx.W, ctx.D }, 8)
	Structures.slim(ctx.W)
	return 150 -- billboard height above ground (over the water tower)
end

-- ─── Routes ─────────────────────────────────────────────────────────────────

local function stairProbe(name: string, x0: number, x1: number, y: number, zc: number)
	return {
		name = name,
		points = {
			{ x1 + 4, y, zc },
			{ x1 - 2.5, y, zc },
			{ x1 - 2.5, y, zc + 3 },
			{ x0 + 3, y, zc + 3 },
			{ x0 + 3, y, zc - 3 },
			{ x0 + 4, y, zc - 3 },
			{ x0 + 21, y + FH, zc - 3 },
			{ x0 + 22.6, y + FH, zc - 3 },
			{ x0 + 22.6, y + FH, zc + 3 },
			{ x0 + 21, y + FH, zc + 3 },
			{ x0 + 4, y + 2 * FH, zc + 3 },
			{ x0 + 2.4, y + 2 * FH, zc + 3 },
		},
	}
end

local function rowProbe(index: number)
	local row = Highstep.Rows[index]
	local ter = TERRACES[row.t]
	local x0 = ter.west + 3
	return stairProbe(`Row {index}: door, stair to the roof`, x0, x0 + ROW_DEPTH, ter.y, row.z0 + 7)
end

local function stairChain(): { { number } }
	local points = {}
	for k = 1, 4 do
		local lower, upper = TERRACES[k], TERRACES[k + 1]
		local rise = upper.y - lower.y
		local bottomX = upper.east + rise / math.tan(math.rad(34.5))
		table.insert(points, { bottomX + 3, lower.y, 0 })
		table.insert(points, { bottomX, lower.y, 0 })
		table.insert(points, { upper.east, upper.y, 0 })
		table.insert(points, { upper.east - 3, upper.y, 0 })
	end
	return points
end

Highstep.probes = {
	{ name = "Stairway chain at z 0, T1 to T5", points = stairChain() },
	rowProbe(1),
	rowProbe(4),
	rowProbe(7),
	stairProbe("Corner shop: door, stair to the roof", -18, 9, 36, -20),
	stairProbe("Clinic: door, stair to the roof", -18, 9, 36, 20),
	{
		name = "Plaza to the tower foot",
		points = { { -118, 72, 20 }, { -118, 72, 56 }, { -124, 72, 60 }, { -124, 72, 72 } },
	},
	{
		name = "Gallery deck, south edge to the north edge",
		points = { { -110, 100, 52 }, { -122, 100, 52 }, { -122, 100, 92 }, { -98, 100, 92 } },
	},
	{
		name = "Funicular masts approach",
		points = { { 150, 0, -40 }, { 160, 0, -43 }, { -148, 72, -43 }, { -148, 72, -40 } },
	},
	{ name = "Kiosk door", points = { { -116, 72, 45 }, { -121, 72, 45 }, { -124, 72, 45 } } },
	{ name = "Bus shelter", points = { { -116, 72, -49 }, { -118, 72, -49 } } },
}

return Highstep
