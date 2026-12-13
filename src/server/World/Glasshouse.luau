--[[
	Glasshouse

	Verdance Biosystems' climate-crop research station near the middle of the
	arena. Landmark: the greenhouse chamber, a single-skin glass barrel vault
	80 long and 36 high with white ribs, a glowing climate column inside and
	planting beds. South of it the two-floor lab wing (labs below, control
	room above) joined by a glass corridor; north of it the climate plant
	(water tanks, chillers, a water tower) and the half-buried seed vault;
	east, an observation deck at mezzanine height.
	Story and room-by-room table: docs/WORLD.md.

	Local frame (origin = area centre at ground level): +X east, +Z north.

	          N
	   water tower   tanks  tanks  tanks    chillers      seed vault
	        ┌────────────── chamber (x -40..40, z -24..24) ─────┐ ┌deck┐
	   door │ beds  beds   (column)   beds  beds  mezzanines    │ │    │
	        └─────────────────┬──────┬───────────────────────────┘ └ramp┘
	                          │corr. │
	              ┌──────── lab wing (x -30..30, z -58..-32) ──┐
	              └────────────────────────────────────────────┘
	          S

	Gameplay notes: glass collides (you can stand on the roof if you land
	there, and you can't shoot through it); plants never collide and never
	block bullets, and are kept low (beds 2.6, plants to ~3.5) so sightlines
	across the chamber stay readable. Only a few small trees are taller.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic
local GLASS = Enum.Material.Glass

local Glasshouse = {}

Glasshouse.Name = "Glasshouse"
Glasshouse.Radius = 190

local WHITE = C.VerdanceWhite
local GREEN = C.VerdanceGreen
local CYAN = Color3.fromRGB(90, 220, 230)
local DARK = C.SteelDark
local LEAF = {
	Color3.fromRGB(62, 120, 64),
	Color3.fromRGB(84, 142, 70),
	Color3.fromRGB(46, 100, 72),
	Color3.fromRGB(110, 150, 74),
}

type Ctx = { origin: CFrame, structure: Instance, detail: Instance }

local function op(center: number, width: number, bottom: number, top: number): WorldKit.Opening
	return { center = center, width = width, bottom = bottom, top = top }
end

-- Glass wall: WorldKit.wall in glass, then made see-through and shadowless.
local function glassWall(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	openings: { WorldKit.Opening }?,
	mullionEvery: number?
): Model
	local m = WorldKit.wall(parent, base, length, height, 0.4, openings, {
		name = "GlassWall",
		color = C.Glass,
		material = GLASS,
		plain = true,
		frameColor = WHITE,
	})
	for _, child in m:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Slab" then
			child.Transparency = 0.55
			child.Reflectance = 0.08
			child.CastShadow = false
		end
	end
	-- White mullions and a base plinth (detail).
	local every = mullionEvery or 4
	local count = math.floor(length / every)
	for i = 0, count do
		local x = -length / 2 + i * (length / count)
		SciFiKit.detail(
			m,
			"Mullion",
			Vector3.new(0.35, height, 0.6),
			base * CFrame.new(x, height / 2, 0.2),
			WHITE,
			PLASTIC
		)
	end
	SciFiKit.detail(m, "Plinth", Vector3.new(length, 1.2, 0.8), base * CFrame.new(0, 0.6, 0.2), DARK, METAL)
	SciFiKit.detail(
		m,
		"Head",
		Vector3.new(length, 0.5, 0.8),
		base * CFrame.new(0, height - 0.25, 0.2),
		WHITE,
		PLASTIC
	)
	return m
end

-- A low shrub of 2-3 leaf balls (detail; never collides or blocks bullets).
local function shrub(parent: Instance, cframe: CFrame, scale: number, seed: number)
	for k = 0, 2 do
		local size = scale * (1 - k * 0.2)
		local leaf = SciFiKit.detail(
			parent,
			"Leaf",
			Vector3.one * size,
			cframe
				* CFrame.new(
					math.sin(seed + k * 2.1) * scale * 0.4,
					size * 0.45,
					math.cos(seed + k * 1.7) * scale * 0.4
				),
			LEAF[(math.floor(seed) + k) % #LEAF + 1],
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		if k > 0 then
			leaf:AddTag("DriftlineDecor")
		end
	end
end

-- Small tree: trunk + canopy (detail).
local function tree(parent: Instance, cframe: CFrame, height: number, seed: number)
	SciFiKit.cylinderBetween(
		parent,
		"Trunk",
		cframe.Position,
		(cframe * CFrame.new(0, height * 0.7, 0)).Position,
		0.6,
		Color3.fromRGB(96, 76, 58),
		Enum.Material.Wood,
		true
	)
	for k = 0, 2 do
		SciFiKit.detail(
			parent,
			"Canopy",
			Vector3.one * (height * 0.42 - k * 0.6),
			cframe
				* CFrame.new(
					math.sin(seed + k) * 1.2,
					height * (0.7 + k * 0.08),
					math.cos(seed + k * 2) * 1.2
				),
			LEAF[(k + math.floor(seed)) % #LEAF + 1],
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end
end

-- ─── Chamber (landmark) ─────────────────────────────────────────────────────

local CH_X = 40 -- half length
local CH_Z = 24 -- half width (= arch radius)
local SPRING = 12 -- where the vault starts
local ARCH_SEGMENTS = 8

local function buildChamber(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local shell = WorldKit.model(S, "ChamberShell")
	local inside = WorldKit.model(D, "Chamber")

	-- Barrel vault: one glass strip per arch segment (collides).
	for k = 1, ARCH_SEGMENTS do
		local a0 = (k - 1) * math.pi / ARCH_SEGMENTS
		local a1 = k * math.pi / ARCH_SEGMENTS
		local p0 = pt(0, SPRING + CH_Z * math.sin(a0), CH_Z * math.cos(a0))
		local p1 = pt(0, SPRING + CH_Z * math.sin(a1), CH_Z * math.cos(a1))
		local mid = (p0 + p1) / 2
		local chord = (p1 - p0).Magnitude
		local pane = SciFiKit.part(
			shell,
			"Vault",
			Vector3.new(CH_X * 2, 0.5, chord + 0.3),
			CFrame.lookAt(mid, p1) * CFrame.new(0, 0, 0),
			C.Glass,
			GLASS
		)
		pane.Transparency = 0.6
		pane.Reflectance = 0.1
		pane.CastShadow = false
		-- Ribs every 8 studs along the vault (white, detail) and a purlin line.
		for x = -CH_X, CH_X, 8 do
			local a = pt(x, SPRING + CH_Z * math.sin(a0), CH_Z * math.cos(a0))
			local b = pt(x, SPRING + CH_Z * math.sin(a1), CH_Z * math.cos(a1))
			local rib = SciFiKit.detail(
				shell,
				"Rib",
				Vector3.new(0.6, 1, (b - a).Magnitude + 0.4),
				CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.4, 0),
				WHITE,
				PLASTIC
			)
			rib.CastShadow = true
		end
		SciFiKit.decor(
			shell,
			"Purlin",
			Vector3.new(CH_X * 2, 0.35, 0.35),
			CFrame.new(p1) * CFrame.new(0, -0.5, 0),
			WHITE,
			PLASTIC
		)
	end
	-- Ridge vent (spine along the top) with a green running light.
	box(D, "RidgeVent", -CH_X, CH_X, SPRING + CH_Z, SPRING + CH_Z + 1.4, -1.6, 1.6, WHITE, PLASTIC)
	SciFiKit.glow(D, "RidgeLight", Vector3.new(CH_X * 2 - 4, 0.2, 0.3), at(0, SPRING + CH_Z + 1.5, 0), GREEN)

	-- Long side glass walls (y 0..12) with doors.
	glassWall(shell, at(0, 0, -CH_Z, "S"), CH_X * 2, SPRING, {
		op(0, 8, 0, 10), -- glass corridor to the lab wing
		op(24, 6, 0, 8),
		op(-24, 6, 0, 8),
	})
	glassWall(shell, at(0, 0, CH_Z, "N"), CH_X * 2, SPRING, {
		op(20, 6, 0, 8), -- to the plant yard (local x = -world x)
		op(-20, 6, 0, 8),
	})
	-- End walls: white base (0..12) with a big door, glass fan above.
	for _, sign in { -1, 1 } do
		local face = if sign == 1 then "E" else "W"
		local openings = { op(0, 10, 0, 11) }
		WorldKit.wall(shell, at(sign * CH_X, 0, 0, face), CH_Z * 2, SPRING, 1.2, openings, {
			name = "EndWall",
			color = WHITE,
			material = PLASTIC,
			footColor = DARK,
			footHeight = 1.2,
			streaks = 0,
			jointSpacing = 6,
			frameColor = DARK,
			noCap = true,
		})
		-- Fan glazing above the spring line, in vertical strips.
		for z = -CH_Z + 2, CH_Z - 2, 4 do
			local h = math.sqrt(math.max(0, CH_Z * CH_Z - z * z)) - 0.6
			-- East end: leave a door (y 12..20) onto the deck at the north mezzanine.
			local bottom = if sign == 1 and z >= 16 then SPRING + 8 else SPRING
			if SPRING + h - bottom > 1 then
				local strip = box(
					shell,
					"FanGlass",
					sign * CH_X - 0.2,
					sign * CH_X + 0.2,
					bottom,
					SPRING + h,
					z - 2,
					z + 2,
					C.Glass,
					GLASS
				)
				strip.Transparency = 0.6
				strip.CastShadow = false
				SciFiKit.decor(
					D,
					"FanMullion",
					Vector3.new(0.6, h, 0.3),
					at(sign * CH_X, SPRING + h / 2, z - 2),
					WHITE,
					PLASTIC
				)
			end
		end
		WorldKit.sign(
			D,
			at(sign * (CH_X + 0.7), 13.2, -8, face),
			"VERDANCE BIOSYSTEMS",
			Vector2.new(14, 1.6),
			"verdance",
			"GLASSHOUSE · CLIMATE CROP STATION 3"
		)
	end
	WorldKit.letters(D, at(-CH_X - 0.8, 27, 0, "W"), "GLASSHOUSE", 3.2, GREEN)

	-- Floor: dark resin with a light walkway.
	box(
		inside,
		"Floor",
		-CH_X + 0.5,
		CH_X - 0.5,
		-0.4,
		0.05,
		-CH_Z + 0.5,
		CH_Z - 0.5,
		DARK,
		Enum.Material.Slate
	).CastShadow =
		false
	box(inside, "Walkway", -CH_X + 0.5, CH_X - 0.5, 0.05, 0.1, -5, 5, Color3.fromRGB(196, 202, 200), PLASTIC).CanCollide =
		false

	-- Planting beds (collide, 2.6 high = crouch cover) with soil and plants.
	local seed = 1
	for _, z in { -8, 8 } do
		for _, span in { { -34, -4 }, { 4, 34 } } do
			box(inside, "Bed", span[1], span[2], 0, 2.6, z - 1.6, z + 1.6, WHITE, PLASTIC)
			box(D, "BedTrim", span[1] - 0.2, span[2] + 0.2, 2.6, 2.8, z - 1.8, z + 1.8, DARK, METAL).CanCollide =
				false
			SciFiKit.detail(
				inside,
				"Soil",
				Vector3.new(span[2] - span[1] - 0.6, 0.1, 2.6),
				at((span[1] + span[2]) / 2, 2.62, z),
				Color3.fromRGB(64, 50, 40),
				Enum.Material.Ground
			)
			for x = span[1] + 2, span[2] - 2, 3 do
				seed += 1
				shrub(inside, at(x, 2.6, z + math.sin(seed) * 0.6), 1.2 + (seed % 3) * 0.25, seed)
			end
			-- Irrigation line and grow light bar above each bed.
			SciFiKit.pipe(inside, { pt(span[1], 3, z - 1.6), pt(span[2], 3, z - 1.6) }, 0.25, CYAN)
			local bar = SciFiKit.glow(
				inside,
				"GrowLight",
				Vector3.new(span[2] - span[1] - 2, 0.25, 0.8),
				at((span[1] + span[2]) / 2, 9, z),
				Color3.fromRGB(240, 170, 255)
			)
			SciFiKit.decor(
				inside,
				"GrowHanger",
				Vector3.new(0.12, 6, 0.12),
				at((span[1] + span[2]) / 2, 12, z),
				DARK
			)
			local l = SciFiKit.light(
				bar,
				"SurfaceLight",
				Color3.fromRGB(230, 180, 255),
				10,
				0.8,
				Enum.NormalId.Bottom
			)
			l.Shadows = false
		end
	end
	-- A few small trees in planters at the walkway ends (cover: the planter).
	for _, x in { -30, 30 } do
		for _, z in { -16, 16 } do
			box(inside, "Planter", x - 2, x + 2, 0, 2.2, z - 2, z + 2, WHITE, PLASTIC)
			tree(inside, at(x, 2.2, z), 9, x + z)
		end
	end

	-- Climate column at the centre: the interior landmark.
	local column = WorldKit.model(inside, "ClimateColumn")
	SciFiKit.part(
		column,
		"Core",
		Vector3.new(32, 6, 6),
		at(0, 16, 0) * CFrame.Angles(0, 0, math.pi / 2),
		WHITE,
		PLASTIC,
		Enum.PartType.Cylinder
	)
	box(column, "Base", -4.5, 4.5, 0, 0.3, -4.5, 4.5, DARK, METAL)
	for y = 3, 30, 5 do
		local ring = SciFiKit.glow(
			column,
			"Ring",
			Vector3.new(0.5, 6.3, 6.3),
			at(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2),
			GREEN
		)
		ring.Shape = Enum.PartType.Cylinder
		if y == 18 then
			local l = SciFiKit.light(ring, "PointLight", GREEN, 22, 1.2)
			l.Shadows = false
		end
		ring:AddTag(WorldKit.Tags.Pulse)
		ring:SetAttribute("Period", 4 + y * 0.05)
	end
	for k = 0, 3 do
		local yaw = k * math.pi / 2
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		SciFiKit.duct(column, {
			pt(dir.X * 3, 30, dir.Z * 3),
			pt(dir.X * 10, 31.5, dir.Z * 10),
			pt(dir.X * 18, 32, dir.Z * 18),
		}, 1.4)
	end
	column:SetAttribute("Cue", "ClimateUnit")
	column:AddTag("DriftlineAudioSource")
	WorldKit.screen(inside, at(0, 4.6, -3.2, "S"), Vector2.new(3.6, 2.2), "CLIMATE · RH 82% · 24 C", GREEN)

	-- Mezzanines along both long sides (y 12) with ramps and a bridge.
	for _, sign in { -1, 1 } do
		local z0, z1 = sign * (CH_Z - 0.6), sign * 17
		box(
			shell,
			"Mezzanine",
			-CH_X + 1.2,
			CH_X - 1.2,
			11.4,
			12,
			math.min(z0, z1),
			math.max(z0, z1),
			DARK,
			Enum.Material.DiamondPlate
		)
		for _, x in { -32, -12, 12, 32 } do
			box(
				inside,
				"MezzColumn",
				x - 0.5,
				x + 0.5,
				0,
				11.4,
				sign * 18 - 0.5,
				sign * 18 + 0.5,
				WHITE,
				PLASTIC
			)
		end
		-- Railing on the inner edge, with gaps at the ramp landings and bridge.
		local railZ = sign * 17
		local gaps = if sign == 1 then { { -14, -10 }, { 18, 22 } } else { { -28, -24 }, { 18, 22 } }
		local cursor = -CH_X + 1.2
		for _, gap in gaps do
			SciFiKit.railing(inside, pt(cursor, 12, railZ), pt(gap[1], 12, railZ))
			cursor = gap[2]
		end
		SciFiKit.railing(inside, pt(cursor, 12, railZ), pt(CH_X - 1.2, 12, railZ))
	end
	-- North ramp rises west, south ramp rises east; landings join the mezzanine.
	WorldKit.ramp(inside, pt(8, 0, 14), pt(-10, 12, 14), 5, { railSides = { -1 } })
	box(shell, "Landing", -14, -10, 11.4, 12, 11.5, 17, DARK, Enum.Material.DiamondPlate)
	WorldKit.ramp(inside, pt(-6, 0, -14), pt(-24, 12, -14), 5, { railSides = { -1 } })
	box(shell, "Landing", -28, -24, 11.4, 12, -17, -11.5, DARK, Enum.Material.DiamondPlate)
	for _, info in { { -14, 11.5, -10, 11.5 }, { -28, -11.5, -24, -11.5 } } do
		SciFiKit.railing(inside, pt(info[1], 12, info[2]), pt(info[3], 12, info[4]))
	end
	-- Bridge across the chamber at x = 20 (over the beds and walkway).
	box(shell, "Bridge", 18, 22, 11.4, 12, -17, 17, DARK, Enum.Material.DiamondPlate)
	SciFiKit.railing(inside, pt(18, 12, -17), pt(18, 12, 17))
	SciFiKit.railing(inside, pt(22, 12, -17), pt(22, 12, 17))

	-- Misting nozzles along the mezzanine edges (soft particles).
	for _, x in { -24, 0, 24 } do
		for _, sign in { -1, 1 } do
			WorldKit.steam(
				inside,
				at(x, 11, sign * 16.5) * CFrame.Angles(math.pi, 0, 0),
				2,
				Color3.fromRGB(230, 245, 245)
			)
		end
	end
	-- Fans in the end walls high up (turn slowly).
	for _, sign in { -1, 1 } do
		local fan = WorldKit.rotor(
			D,
			at(sign * (CH_X - 0.8), 26, 0, if sign == 1 then "W" else "E"),
			5,
			5,
			1.5,
			WHITE
		)
		fan:SetAttribute("Cue", "Vent")
		fan:AddTag("DriftlineAudioSource")
	end
	-- Lab trolleys and sample crates as small cover on the walkway sides.
	SciFiKit.crate(inside, at(-16, 0, 3.5), Vector3.new(3, 2.6, 2.4), GREEN)
	SciFiKit.crate(inside, at(14, 0, -3.5), Vector3.new(3, 2.6, 2.4), CYAN)
	WorldKit.sign(
		inside,
		at(-CH_X + 1.4, 6, -14, "E"),
		"BAY A · DROUGHT-LINE BARLEY",
		Vector2.new(7, 1),
		"verdance"
	)
	WorldKit.sign(
		inside,
		at(CH_X - 1.4, 6, 14, "W"),
		"BAY C · SALT-TOLERANT LEGUMES",
		Vector2.new(7, 1),
		"verdance"
	)

	LightingZones.makeZone(
		inside,
		"ChamberZone",
		at(0, 18, 0),
		Vector3.new(CH_X * 2, 36, CH_Z * 2),
		"BrightInterior"
	)
end

-- ─── Glass corridor and lab wing ────────────────────────────────────────────

local LAB_X = 30
local LAB_Z0, LAB_Z1 = -58, -32
local LAB_WALL = 1.5

local function buildLabWing(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local shell = WorldKit.model(S, "LabShell")
	local lab = WorldKit.model(D, "LabWing")
	local zMid = (LAB_Z0 + LAB_Z1) / 2 -- -45
	local wallOpts = {
		color = WHITE,
		material = PLASTIC,
		footColor = DARK,
		footHeight = 1.4,
		streaks = 0,
		jointSpacing = 5,
		frameColor = DARK,
	}

	-- Glass corridor (x -4..4, z -32..-24).
	local corridor = WorldKit.model(D, "GlassCorridor")
	for _, sign in { -1, 1 } do
		glassWall(shell, at(sign * 4, 0, -28, if sign == 1 then "E" else "W"), 8, 10, nil, 4)
	end
	local roof = box(shell, "CorridorRoof", -4.4, 4.4, 10, 10.4, LAB_Z1, -CH_Z, C.Glass, GLASS)
	roof.Transparency = 0.55
	roof.CastShadow = false
	for z = LAB_Z1, -CH_Z, 4 do
		box(corridor, "Frame", -4.6, 4.6, 10.4, 10.9, z - 0.25, z + 0.25, WHITE, PLASTIC).CanCollide = false
	end
	box(corridor, "CorridorFloor", -3.6, 3.6, 0, 0.1, LAB_Z1, -CH_Z, Color3.fromRGB(196, 202, 200), PLASTIC).CanCollide =
		false
	SciFiKit.floorLine(corridor, pt(0, 0.1, LAB_Z1), pt(0, 0.1, -CH_Z), 0.3, GREEN)
	local strip = SciFiKit.glow(corridor, "CorridorLight", Vector3.new(0.4, 0.2, 7.6), at(0, 9.9, -28), CYAN)
	SciFiKit.light(strip, "SurfaceLight", CYAN, 10, 0.7, Enum.NormalId.Bottom).Shadows = false
	WorldKit.autoDoor(corridor, at(0, 0, LAB_Z1 - 0.2, "N"), 8, 10, WHITE)

	-- Facades (27 = two floors + parapet). North faces the chamber.
	-- North (face N): local x = -world x.
	WorldKit.wall(shell, at(0, 0, LAB_Z1, "N"), LAB_X * 2, 27, LAB_WALL, {
		op(0, 8, 0, 10),
		op(-24, 5, 3.5, 8),
		op(24, 5, 3.5, 8),
		op(-13, 14, 15.5, 21), -- control room window bands (sill 3.5 above floor 12)
		op(13, 14, 15.5, 21),
	}, wallOpts)
	-- South (face S): local x = world x.
	WorldKit.wall(shell, at(0, 0, LAB_Z0, "S"), LAB_X * 2, 27, LAB_WALL, {
		op(-16, 6, 0, 8),
		op(16, 6, 0, 8),
		op(0, 8, 3.5, 8),
		op(-24, 5, 15.5, 20),
		op(-8, 5, 15.5, 20),
		op(8, 5, 15.5, 20),
		op(24, 5, 15.5, 20),
	}, wallOpts)
	-- West (face W): local x = -world z. East (face E): local x = world z.
	WorldKit.wall(shell, at(-LAB_X, 0, zMid, "W"), LAB_Z1 - LAB_Z0, 27, LAB_WALL, {
		op(-(-48 - zMid), 6, 0, 8),
		op(-6, 6, 15.5, 20),
	}, wallOpts)
	WorldKit.wall(shell, at(LAB_X, 0, zMid, "E"), LAB_Z1 - LAB_Z0, 27, LAB_WALL, {
		op(-6, 6, 3.5, 8),
		op(6, 6, 3.5, 8),
		op(0, 6, 15.5, 20),
	}, wallOpts)
	-- Dark window band and green accent strip on the north facade.
	SciFiKit.decor(D, "Band", Vector3.new(LAB_X * 2, 0.4, 0.2), at(0, 12.2, LAB_Z1 + 0.1), GREEN)

	-- Floors and roof. Ramp along the west wall rises south (bottom at z -35).
	local xi0, xi1 = -LAB_X + LAB_WALL, LAB_X - LAB_WALL
	local zi0, zi1 = LAB_Z0 + LAB_WALL, LAB_Z1 - LAB_WALL
	box(shell, "UpperFloor", xi0 + 5, xi1, 11, 12, zi0, zi1, Color3.fromRGB(180, 186, 186), PLASTIC)
	box(shell, "UpperFloor", xi0, xi0 + 5, 11, 12, zi1 - 2.5, zi1, Color3.fromRGB(180, 186, 186), PLASTIC)
	box(shell, "UpperFloor", xi0, xi0 + 5, 11, 12, zi0, -53, Color3.fromRGB(180, 186, 186), PLASTIC)
	WorldKit.ramp(lab, pt(xi0 + 2.5, 0, -35), pt(xi0 + 2.5, 12, -53), 5, { railSides = { 1 } })
	SciFiKit.railing(lab, pt(xi0 + 5.2, 12, -53), pt(xi0 + 5.2, 12, zi1 - 2.5))
	SciFiKit.railing(lab, pt(xi0, 12, zi1 - 2.7), pt(xi0 + 5.2, 12, zi1 - 2.7))
	box(shell, "Roof", xi0, xi1, 23, 24, zi0, zi1, Color3.fromRGB(150, 156, 156), Enum.Material.Concrete)

	-- Ground floor: open lab with island benches (cover), freezers, fume hood.
	SciFiKit.floor(lab, at(0, 0.05, zMid), xi1 - xi0, zi1 - zi0, 6)
	for _, x in { -12, 2, 16 } do
		for _, z in { -40, -50 } do
			local bench = WorldKit.model(lab, "Bench")
			box(bench, "Body", x - 4, x + 4, 0, 3, z - 1.3, z + 1.3, WHITE, PLASTIC)
			box(bench, "Top", x - 4.2, x + 4.2, 3, 3.2, z - 1.5, z + 1.5, DARK, Enum.Material.Slate).CanCollide =
				false
			SciFiKit.detail(bench, "Microscope", Vector3.new(0.8, 1.4, 0.8), at(x - 2, 3.9, z), DARK, METAL)
			SciFiKit.detail(
				bench,
				"Rack",
				Vector3.new(1.6, 0.6, 0.8),
				at(x + 1.5, 3.5, z + 0.3),
				CYAN,
				PLASTIC
			)
			SciFiKit.glow(bench, "Sample", Vector3.new(0.3, 0.6, 0.3), at(x + 1, 3.6, z + 0.3), GREEN)
			SciFiKit.decor(bench, "Shelf", Vector3.new(7.6, 0.2, 0.8), at(x, 6.2, z), WHITE, PLASTIC)
		end
	end
	WorldKit.cabinets(lab, at(xi1 - 1, 0, -45, "W"), 4)
	-- (fume hood removed: it blocked the route to the south door)

	for _, x in { -10, 10 } do
		local lamp = SciFiKit.glow(
			lab,
			"Panel",
			Vector3.new(10, 0.2, 2),
			at(x, 10.8, zMid),
			Color3.fromRGB(235, 250, 245)
		)
		SciFiKit.light(lamp, "SurfaceLight", Color3.fromRGB(235, 250, 245), 16, 1.2, Enum.NormalId.Bottom)
	end
	WorldKit.sign(lab, at(0, 9, zi1 - 0.1, "S"), "LAB 3 · GERMPLASM", Vector2.new(6, 1.1), "verdance")
	-- Story: a sealed sample case left on a bench, a quarantine notice.
	WorldKit.sign(
		lab,
		at(xi0 + 0.2, 6, -44, "E"),
		"QUARANTINE · LINE 7 SAMPLES ON HOLD",
		Vector2.new(6, 1.2),
		"hazard",
		"BY ORDER OF THE SITE BIOSAFETY OFFICER"
	)
	SciFiKit.crate(lab, at(16, 3.2, -50), Vector3.new(2, 1, 1.4), C.Warning)

	-- Upper floor: control room with consoles at the window band.
	SciFiKit.ceiling(lab, at(0, 21, zMid), xi1 - xi0, zi1 - zi0, 8)
	for _, x in { -12, 0, 12 } do
		SciFiKit.console(lab, at(x, 12, zi1 - 3, "N"), 6)
	end
	WorldKit.screen(lab, at(0, 17, zi0 + 0.2, "N"), Vector2.new(14, 5), "CHAMBER CLIMATE · ALL BAYS", GREEN)
	WorldKit.cabinets(lab, at(16, 12, zi0 + 1.2, "N"), 3)
	SciFiKit.crate(lab, at(-8, 12, -52), Vector3.new(3, 2.4, 3), WHITE)

	-- Roof: chillers and an uplink dish.
	for _, x in { -14, 10 } do
		box(D, "RoofChiller", x - 4, x + 4, 24, 27.5, -50, -42, Color3.fromRGB(190, 196, 196), METAL)
		local fan = WorldKit.rotor(D, at(x, 27.8, -46) * CFrame.Angles(math.pi / 2, 0, 0), 4.6, 4, 3.5, DARK)
		fan:SetAttribute("Cue", "ClimateUnit")
		fan:AddTag("DriftlineAudioSource")
	end
	SciFiKit.detail(D, "DishMast", Vector3.new(0.6, 6, 0.6), at(24, 27, -36), DARK, METAL)
	SciFiKit.detail(
		D,
		"Dish",
		Vector3.new(0.6, 5, 5),
		at(24, 30.5, -36) * CFrame.Angles(0, math.rad(40), math.rad(35)),
		WHITE,
		PLASTIC,
		Enum.PartType.Cylinder
	)
	WorldKit.beacon(D, at(-LAB_X + 1, 27, LAB_Z0 + 1), GREEN)
	WorldKit.wallLamp(D, at(-16, 9, LAB_Z0 - 0.1, "S"), C.LampCool, 16)
	WorldKit.wallLamp(D, at(16, 9, LAB_Z0 - 0.1, "S"), C.LampCool, 16)

	LightingZones.makeZone(
		lab,
		"LabZone",
		at(0, 6, zMid),
		Vector3.new(LAB_X * 2, 12, LAB_Z1 - LAB_Z0),
		"Interior"
	)
	LightingZones.makeZone(
		lab,
		"LabControlZone",
		at(0, 18, zMid),
		Vector3.new(LAB_X * 2, 12, LAB_Z1 - LAB_Z0),
		"ControlRoom"
	)
end

-- ─── Climate plant, water tower, seed vault ─────────────────────────────────

local function buildPlant(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local plant = WorldKit.model(D, "ClimatePlant")

	-- Plant yard paving (paint only).
	box(plant, "Yard", -70, 70, 0, 0.06, 26, 110, Color3.fromRGB(120, 124, 122), Enum.Material.Concrete).CanCollide =
		false

	-- Water tanks (14 high, under the climb cap), with ladders and bands.
	for i, x in { -44, -26, -8 } do
		local tank = WorldKit.model(S, "WaterTank")
		box(tank, "Pad", x - 6, x + 6, 0, 0.5, 46, 58, C.ConcreteDark)
		SciFiKit.part(
			tank,
			"Tank",
			Vector3.new(14, 10, 10),
			at(x, 7.5, 52) * CFrame.Angles(0, 0, math.pi / 2),
			WHITE,
			PLASTIC,
			Enum.PartType.Cylinder
		)
		for _, y in { 3, 8, 13 } do
			SciFiKit.decor(
				D,
				"Band",
				Vector3.new(0.4, 10.3, 10.3),
				at(x, y, 52) * CFrame.Angles(0, 0, math.pi / 2),
				DARK,
				METAL,
				Enum.PartType.Cylinder
			)
		end
		SciFiKit.detail(D, "Ladder", Vector3.new(1.4, 14, 0.3), at(x, 7.5, 46.8), DARK, METAL)
		WorldKit.sign(D, at(x, 9.5, 46.9), "W-" .. i .. " · GREYWATER", Vector2.new(4, 0.9), "verdance")
		SciFiKit.pipe(
			plant,
			{ pt(x, 2, 46.5), pt(x, 2, 40), pt(x, 10, 40), pt(x, 10, CH_Z + 0.5) },
			0.9,
			CYAN
		)
	end
	-- Chillers (cover) with turning fans.
	for _, x in { 16, 30, 44 } do
		box(S, "Chiller", x - 5, x + 5, 0, 5, 44, 52, Color3.fromRGB(190, 196, 196), METAL)
		local fan = WorldKit.rotor(D, at(x, 5.3, 48) * CFrame.Angles(math.pi / 2, 0, 0), 5, 5, 4, DARK)
		fan:SetAttribute("Cue", "ClimateUnit")
		fan:AddTag("DriftlineAudioSource")
		SciFiKit.decor(D, "Grille", Vector3.new(6, 0.2, 6), at(x, 5.6, 48), DARK, METAL).Transparency = 0.4
		SciFiKit.pipe(plant, { pt(x, 3, 43.5), pt(x, 3, 36), pt(x, 9, 36), pt(x, 9, CH_Z + 0.5) }, 0.8, GREEN)
	end
	WorldKit.steam(D, at(30, 6, 52), 4)
	WorldKit.floodMast(plant, at(0, 0, 66, "S"), 16)
	WorldKit.floodMast(plant, at(60, 0, 30, "W"), 16)

	-- Water tower (secondary landmark): four legs (collide) and a tank.
	local tx, tz = -70, 90
	for _, dx in { -5, 5 } do
		for _, dz in { -5, 5 } do
			box(S, "TowerLeg", tx + dx - 0.6, tx + dx + 0.6, 0, 30, tz + dz - 0.6, tz + dz + 0.6, DARK, METAL)
		end
	end
	SciFiKit.part(
		S,
		"TowerTank",
		Vector3.new(10, 14, 14),
		at(tx, 35, tz) * CFrame.Angles(0, 0, math.pi / 2),
		WHITE,
		PLASTIC,
		Enum.PartType.Cylinder
	)
	SciFiKit.detail(D, "TowerCap", Vector3.new(15, 1, 15), at(tx, 40.5, tz), DARK, METAL)
	WorldKit.truss(D, pt(tx - 5, 10, tz - 5), pt(tx + 5, 10, tz - 5), 10, DARK)
	WorldKit.truss(D, pt(tx - 5, 10, tz + 5), pt(tx + 5, 10, tz + 5), 10, DARK)
	WorldKit.beacon(D, at(tx, 41, tz), C.Warning)
	WorldKit.letters(D, at(tx, 35, tz - 7.2), "VERDANCE", 2.2, GREEN)

	-- Seed vault: concrete bunker with a round door, racks inside.
	local vx, vz = 44, 86
	local vault = WorldKit.model(S, "SeedVault")
	WorldKit.wall(vault, at(vx, 0, vz - 10, "S"), 24, 10, 2, { op(0, 6, 0, 8) }, { name = "VaultFront" })
	box(vault, "VaultBack", vx - 12, vx + 12, 0, 10, vz + 8, vz + 10, C.Concrete)
	box(vault, "VaultSide", vx - 12, vx - 10, 0, 10, vz - 8, vz + 8, C.Concrete)
	box(vault, "VaultSide", vx + 10, vx + 12, 0, 10, vz - 8, vz + 8, C.Concrete)
	box(vault, "VaultRoof", vx - 12, vx + 12, 10, 11.5, vz - 10, vz + 10, C.ConcreteDark)
	-- Earth berm against the back and sides (wedge slopes, walkable ~30 deg).
	for _, info in
		{ { "N", vx, vz + 10 + 10, 24 }, { "W", vx - 12 - 10, vz, 20 }, { "E", vx + 12 + 10, vz, 20 } }
	do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Berm"
		wedge.Anchored = true
		wedge.Size = Vector3.new(info[4], 11.5, 20)
		wedge.CFrame = at(info[2], 5.75, info[3], info[1])
		wedge.Color = Color3.fromRGB(96, 110, 80)
		wedge.Material = Enum.Material.Grass
		wedge.Parent = vault
	end
	SciFiKit.detail(
		D,
		"VaultDoor",
		Vector3.new(0.8, 9, 9),
		at(vx + 5.5, 4.6, vz - 11.2) * CFrame.Angles(0, math.rad(80), 0),
		Color3.fromRGB(170, 176, 180),
		METAL,
		Enum.PartType.Cylinder
	)
	for x = vx - 8, vx + 8, 4 do
		box(D, "SeedRack", x - 1, x + 1, 0, 7, vz + 2, vz + 7.5, DARK, METAL)
		for y = 1.5, 6.5, 1.6 do
			SciFiKit.decor(D, "Tray", Vector3.new(1.8, 0.2, 5.2), at(x, y, vz + 4.7), WHITE, PLASTIC)
		end
	end
	local vaultLight = SciFiKit.glow(D, "VaultLight", Vector3.new(16, 0.2, 0.6), at(vx, 9.8, vz), CYAN)
	SciFiKit.light(vaultLight, "SurfaceLight", CYAN, 14, 1, Enum.NormalId.Bottom)
	WorldKit.sign(
		D,
		at(vx, 9, vz - 11.1, "S"),
		"SEED VAULT 3",
		Vector2.new(6, 1.2),
		"verdance",
		"CONTROLLED ACCESS · -18 C"
	)
	LightingZones.makeZone(D, "VaultZone", at(vx, 5, vz), Vector3.new(20, 10, 16), "Interior")
end

-- ─── Observation deck (east, mezzanine height) ──────────────────────────────

local function buildDeck(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local deck = WorldKit.model(ctx.detail, "ObservationDeck")
	local x0, x1 = CH_X, CH_X + 15
	box(ctx.structure, "Deck", x0, x1, 11.4, 12, -12, 24, DARK, Enum.Material.DiamondPlate)
	for _, z in { -10, 6, 22 } do
		box(deck, "DeckColumn", x1 - 1.5, x1 - 0.5, 0, 11.4, z - 0.5, z + 0.5, WHITE, PLASTIC)
	end
	-- Ramp from the ground (south) up to the deck.
	WorldKit.ramp(deck, pt(48, 0, -32), pt(48, 12, -14), 6, { railSides = { -1, 1 } })
	box(ctx.structure, "DeckLanding", 45, 51, 11.4, 12, -14, -12, DARK, Enum.Material.DiamondPlate)
	SciFiKit.railing(deck, pt(x1, 12, -12), pt(x1, 12, 24))
	SciFiKit.railing(deck, pt(x0, 12, 24), pt(x1, 12, 24))
	SciFiKit.railing(deck, pt(x0, 12, -12), pt(45, 12, -12))
	SciFiKit.railing(deck, pt(51, 12, -12), pt(x1, 12, -12))
	-- Glass windbreak panels on the deck edge (detail, see-through).
	for z = -8, 20, 7 do
		local pane =
			SciFiKit.detail(deck, "Windbreak", Vector3.new(0.2, 3, 6), at(x1 - 0.3, 13.5, z), C.Glass, GLASS)
		pane.Transparency = 0.6
	end
	WorldKit.sign(
		deck,
		at(x0 + 0.2, 16, 4, "E"),
		"OBSERVATION · BAY CLIMATE VIEW",
		Vector2.new(7, 1),
		"verdance"
	)
	WorldKit.floodMast(deck, at(x1 - 1, 12, 23, "W"), 8, C.LampCool)
end

-- Outside: hedges and shrubs along the approaches (detail only).
local function buildGrounds(ctx: Ctx)
	local at = WorldKit.helpers(ctx.origin)
	local grounds = WorldKit.model(ctx.detail, "Grounds")
	local seed = 40
	for _, p in { { -56, -10 }, { -56, 10 }, { -48, -34 }, { 36, -40 }, { 62, -36 }, { -60, 40 }, { 70, 12 } } do
		seed += 3
		shrub(grounds, at(p[1], 0, p[2]), 2.2, seed)
	end
end

function Glasshouse.build(structure: Instance, detail: Instance, origin: CFrame, _streamed: Instance?)
	local s = WorldKit.model(structure, "Glasshouse")
	local d = WorldKit.model(detail, "Glasshouse")
	local ctx: Ctx = { origin = origin, structure = s, detail = d }
	buildChamber(ctx)
	buildLabWing(ctx)
	buildPlant(ctx)
	buildDeck(ctx)
	buildGrounds(ctx)
	WorldKit.limitShadows(d, 36)
	WorldKit.limitShadows(s, 36)
end

Glasshouse.probes = {
	{
		name = "West door -> chamber walkway -> east door",
		points = { { -56, 0, 0 }, { -36, 0, 0 }, { -6, 0, 0 } },
	},
	{
		name = "Around the climate column",
		points = { { -6, 0, 0 }, { -4, 0, 4.2 }, { 4, 0, 4.2 }, { 6, 0, 0 }, { 50, 0, 0 } },
	},
	{ name = "Chamber -> glass corridor -> lab", points = { { 0, 0, -10 }, { 0, 0, -20 }, { 0, 0, -36 } } },
	{
		name = "South side door -> around the east end -> north door",
		points = {
			{ 24, 0, -28 },
			{ 24, 0, -12 },
			{ 37, 0, -12 },
			{ 37, 0, 21 },
			{ 20, 0, 21 },
			{ 20, 0, 30 },
		},
	},
	{
		name = "West end -> north door",
		points = { { -37, 0, -2 }, { -37, 0, 21 }, { -20, 0, 21 }, { -20, 0, 30 } },
	},
	{
		name = "North ramp -> mezzanine",
		points = {
			{ 10, 0, 14 },
			{ 8, 0, 14 },
			{ -10, 12, 14 },
			{ -12, 12, 14 },
			{ -12, 12, 20 },
			{ 30, 12, 20 },
		},
	},
	{
		name = "South ramp -> mezzanine",
		points = {
			{ -4, 0, -14 },
			{ -6, 0, -14 },
			{ -24, 12, -14 },
			{ -26, 12, -14 },
			{ -26, 12, -20 },
			{ 30, 12, -20 },
		},
	},
	{ name = "Bridge across", points = { { 20, 12, -20 }, { 20, 12, 20 } } },
	{
		name = "Mezzanine -> deck -> ramp down",
		points = {
			{ 34, 12, 20 },
			{ 50, 12, 20 },
			{ 48, 12, -10 },
			{ 48, 12, -14 },
			{ 48, 0, -32 },
			{ 48, 0, -36 },
		},
	},
	{
		name = "Lab ground floor",
		points = {
			{ 0, 0, -34 },
			{ -4.5, 0, -36 },
			{ -4.5, 0, -45 },
			{ 10, 0, -45 },
			{ 10, 0, -54 },
			{ 16, 0, -54 },
			{ 16, 0, -62 },
		},
	},
	{
		name = "Lab ramp -> control room",
		points = {
			{ -26, 0, -34.6 },
			{ -26, 12, -53 },
			{ -26, 12, -55.3 },
			{ -20, 12, -55 },
			{ -20, 12, -40 },
			{ 20, 12, -40 },
		},
	},
	{ name = "Plant yard", points = { { -60, 0, 36 }, { 60, 0, 36 }, { 60, 0, 70 }, { -60, 0, 70 } } },
	{ name = "Seed vault", points = { { 44, 0, 66 }, { 44, 0, 80 }, { 36, 0, 82 } } },
}

return Glasshouse
