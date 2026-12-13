--[[
	Tidewall (benchmark location)

	A Meridian Hydraulic Authority flood barrier on the east coast of the
	arena: a 300-stud cast-concrete seawall with a maintenance gallery inside
	it, a pump station against its landward face, the twin gate towers of
	Sluice 2 as the landmark, a flooded intake basin on the sea side, a cargo
	apron to the south and the authority's tide office to the north.
	Story, materials and a room-by-room breakdown: docs/WORLD.md.

	Local frame (origin = area centre at ground level):
	  +X = seaward (east), -X = inland. +Z = north.

	        N  (z +150)
	   tide office      transformer yard    |obs. platform|
	                                        |  ramp       |
	   pipe rack ───────────────┐           | wall | basin|
	   ┌─────────────── pump station ───────┤ gal. | ~~~~ |  breakwater
	   │ elec / ctrl │   pump hall          │ lery |gate  |
	   └─────────────────────────────────────┤ G    |towers|
	   containers   gantry crane            |  ramp | ~~~~ |
	   cargo apron                          |      |      |
	        S  (z -150)       x: -150 ... 6 ... 70 76 86 92 ... 170

	Heights: ground 0, catwalks/control floor 12, seawall crown and pump
	station roof 24 (above the 21-stud climb cap, so the crown is reached by
	the two ramps, the gallery is reached by its doors, and the roof joins the
	crown). Gate towers 64, gantry 52-60.

	Gameplay notes:
	  - Every doorway is at least 6 x 8 (big doors 10 x 11), every ramp
	    <= 34 degrees, every ceiling a character walks under is >= 8 high.
	  - Waist-high cover: pump housings, cabinets, barriers, containers,
	    crown parapets (3), breakwater (6, climbable).
	  - Detail never collides (WorldKit rule). Glass in the roof collides so
	    you can walk on it; it does not cast shadows so the hall gets sun.
	  - Probes (routes the validator walks with a character-sized box) are
	    listed at the bottom in Tidewall.probes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local MapKit = require(script.Parent.Parent.MapSlice.Kit)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local CONCRETE = Enum.Material.Concrete
local METAL = Enum.Material.Metal

local Tidewall = {}

Tidewall.Name = "Tidewall"
Tidewall.Radius = 200 -- clear random greybox hills/rocks within this distance

local function op(center: number, width: number, bottom: number, top: number): WorldKit.Opening
	return { center = center, width = width, bottom = bottom, top = top }
end

type Ctx = {
	origin: CFrame,
	structure: Instance, -- persistent: big silhouette shapes
	detail: Instance, -- streamed: everything else
}

local function makeHelpers(ctx: Ctx)
	return WorldKit.helpers(ctx.origin)
end

-- ─── Seawall, gallery and crown ─────────────────────────────────────────────

local WALL_LAND = 70 -- landward face
local WALL_SEA = 92 -- seaward face
local GALLERY_X0, GALLERY_X1 = 76, 86
local GALLERY_TOP = 10
local CROWN = 24
local HALF_LENGTH = 150

local function buildSeawall(ctx: Ctx)
	local at, pt, box = makeHelpers(ctx)
	local S, D = ctx.structure, ctx.detail
	local seawall = WorldKit.model(S, "Seawall")

	-- Landward face: doors into the gallery at z = -40 and +40, and from the
	-- pump hall at z = 0. Facing west, local x = -world z.
	WorldKit.wall(seawall, at(WALL_LAND, 0, 0, "W"), HALF_LENGTH * 2, CROWN, GALLERY_X0 - WALL_LAND, {
		op(-40, 6, 0, 8),
		op(40, 6, 0, 8),
		op(0, 6, 0, 8),
	}, { name = "LandFace", noCap = true, jointSpacing = 10, footHeight = 1.6 })

	-- Seaward face: tide-darkened lower half.
	WorldKit.wall(seawall, at(WALL_SEA, 0, 0, "E"), HALF_LENGTH * 2, CROWN, WALL_SEA - GALLERY_X1, nil, {
		name = "SeaFace",
		noCap = true,
		jointSpacing = 12,
		footHeight = 9,
		footColor = C.ConcreteWet,
		streaks = 26,
	})
	-- Mass above the gallery (the crown sits on it).
	box(
		seawall,
		"CrownFill",
		GALLERY_X0,
		GALLERY_X1,
		GALLERY_TOP,
		CROWN,
		-HALF_LENGTH,
		HALF_LENGTH,
		C.Concrete
	)

	-- Gallery end walls with doors (facing north / south).
	for _, sign in { 1, -1 } do
		local face = if sign == 1 then "N" else "S"
		WorldKit.wall(
			seawall,
			at((GALLERY_X0 + GALLERY_X1) / 2, 0, sign * HALF_LENGTH, face),
			GALLERY_X1 - GALLERY_X0,
			GALLERY_TOP,
			1,
			{ op(0, 6, 0, 8) },
			{ name = "GalleryEnd", noCap = true, streaks = 0 }
		)
		WorldKit.sign(
			D,
			at((GALLERY_X0 + GALLERY_X1) / 2, 9, sign * (HALF_LENGTH + 0.2), face),
			"GALLERY  G-" .. (if sign == 1 then "N" else "S"),
			Vector2.new(6, 1.2),
			"authority",
			"MAINTENANCE ACCESS · AUTHORISED CREW"
		)
		WorldKit.wallLamp(
			D,
			at((GALLERY_X0 + GALLERY_X1) / 2 + 4.2, 7, sign * (HALF_LENGTH + 0.1), face),
			C.LampWarm,
			16
		)
	end

	-- Crown: paving lines, crane rails, edge stripes, parapets.
	local crown = WorldKit.model(D, "Crown")
	for _, x in { 72.5, 89.5 } do
		SciFiKit.decor(
			crown,
			"CraneRail",
			Vector3.new(0.5, 0.2, HALF_LENGTH * 2),
			at(x, CROWN + 0.1, 0),
			C.SteelDark,
			METAL
		)
	end
	for i = -HALF_LENGTH + 10, HALF_LENGTH - 10, 10 do
		SciFiKit.decor(
			crown,
			"Joint",
			Vector3.new(22, 0.04, 0.2),
			at(81, CROWN + 0.02, i),
			C.ConcreteDark,
			CONCRETE
		)
	end
	SciFiKit.decor(
		crown,
		"EdgeStripe",
		Vector3.new(0.6, 0.04, HALF_LENGTH * 2),
		at(WALL_LAND + 1.6, CROWN + 0.02, 0),
		C.Safety
	)

	-- Land-side parapet with gaps at the two ramp landings and the pump roof.
	local landGaps = { { -124, -116 }, { -30, 30 }, { 116, 124 } }
	local cursor = -HALF_LENGTH
	for _, gap in landGaps do
		box(
			seawall,
			"LandParapet",
			WALL_LAND,
			WALL_LAND + 1,
			CROWN,
			CROWN + 3,
			cursor,
			gap[1],
			C.ConcreteLight
		)
		cursor = gap[2]
	end
	box(
		seawall,
		"LandParapet",
		WALL_LAND,
		WALL_LAND + 1,
		CROWN,
		CROWN + 3,
		cursor,
		HALF_LENGTH,
		C.ConcreteLight
	)
	-- Sea-side parapet: gaps at the gate towers (they stand there) and the
	-- observation platform.
	local seaGaps = { { -76, -64 }, { -21, 21 }, { 64, 76 }, { 124, 148 } }
	cursor = -HALF_LENGTH
	for _, gap in seaGaps do
		box(
			seawall,
			"SeaParapet",
			WALL_SEA - 1,
			WALL_SEA,
			CROWN,
			CROWN + 3.5,
			cursor,
			gap[1],
			C.ConcreteLight
		)
		cursor = gap[2]
	end
	box(
		seawall,
		"SeaParapet",
		WALL_SEA - 1,
		WALL_SEA,
		CROWN,
		CROWN + 3.5,
		cursor,
		HALF_LENGTH,
		C.ConcreteLight
	)

	-- Crown lamps (short masts on the sea side, lights aim inland).
	for z = -135, 135, 45 do
		if math.abs(z) > 25 then
			WorldKit.floodMast(crown, at(WALL_SEA - 2.5, CROWN, z, "W"), 9)
		end
	end
	-- Bollards and a few crates (low cover on the crown).
	for _, z in { -100, -52, 52, 100 } do
		WorldKit.barrier(crown, at(87.5, CROWN, z) * CFrame.Angles(0, math.pi / 2, 0), 8)
	end
	SciFiKit.crate(crown, at(74, CROWN, -88), Vector3.new(5, 4, 5), C.Safety)
	-- Crown gantry crane on the rails (legs are cover, the rest is detail).
	for _, cz in { -100, 100 } do
		for _, lx in { 72.5, 89.5 } do
			for _, dz in { -3, 3 } do
				box(
					crown,
					"CraneLeg",
					lx - 0.6,
					lx + 0.6,
					CROWN,
					CROWN + 14,
					cz + dz - 0.6,
					cz + dz + 0.6,
					C.Safety,
					METAL
				)
			end
			SciFiKit.detail(
				crown,
				"Bogie",
				Vector3.new(1.6, 1.4, 8),
				at(lx, CROWN + 0.7, cz),
				C.SteelDark,
				METAL
			)
		end
		box(crown, "CraneBeam", 71, 91, CROWN + 14, CROWN + 16.5, cz - 3.6, cz + 3.6, C.Safety, METAL).CanCollide =
			false
		SciFiKit.detail(
			crown,
			"CraneCab",
			Vector3.new(4, 3, 3.6),
			at(76, CROWN + 12.4, cz),
			C.SteelDark,
			METAL
		)
		SciFiKit.glow(crown, "CabGlass", Vector3.new(0.1, 1.2, 3), at(73.95, CROWN + 12.8, cz), C.LampWarm)
		SciFiKit.cylinderBetween(
			crown,
			"Hoist",
			pt(84, CROWN + 14, cz),
			pt(84, CROWN + 6, cz),
			0.25,
			C.SteelDark,
			METAL,
			true
		)
		SciFiKit.detail(crown, "Hook", Vector3.new(1.4, 1.6, 0.6), at(84, CROWN + 5.4, cz), C.Safety, METAL)
		WorldKit.beacon(crown, at(81, CROWN + 16.5, cz))
	end
	SciFiKit.crate(crown, at(88, CROWN, 92), Vector3.new(5, 4, 5), C.AuthorityTeal)

	-- Storytelling on the sea face: the painted surge line of the 2071 storm,
	-- with a later, higher line painted above it.
	for _, info in
		{
			{ 13.2, "DRIFTLINE  ·  SURGE OF '71  ·  +3.7 m" },
			{ 17.6, "DRIFTLINE  ·  SURGE OF '84  ·  +5.0 m" },
		}
	do
		SciFiKit.decor(
			D,
			"SurgeLine",
			Vector3.new(0.12, 0.35, HALF_LENGTH * 2 - 10),
			at(WALL_SEA + 0.12, info[1], 0),
			C.Signal
		)
		for _, z in { -110, 110 } do
			WorldKit.sign(
				D,
				at(WALL_SEA + 0.15, info[1] + 0.9, z, "E"),
				info[2],
				Vector2.new(18, 1.3),
				"stencil"
			)
		end
	end
	-- Algae band at the foot of the sea face.
	SciFiKit.decor(
		D,
		"Algae",
		Vector3.new(0.14, 3, HALF_LENGTH * 2),
		at(WALL_SEA + 0.1, 1.5, 0),
		Color3.fromRGB(52, 74, 58),
		Enum.Material.Slate
	)
	-- Repair patches (fresher concrete) on the land face.
	for _, z in { -96, -12, 63 } do
		local patch = SciFiKit.decor(
			D,
			"RepairPatch",
			Vector3.new(0.12, 6, 9),
			at(WALL_LAND - 0.1, 15, z),
			C.ConcreteLight,
			CONCRETE
		)
		patch.Transparency = 0.1
	end
	WorldKit.sign(
		D,
		at(WALL_LAND - 0.15, 18.5, 46, "W"),
		"MERIDIAN HYDRAULIC AUTHORITY",
		Vector2.new(22, 2.2),
		"authority",
		"TIDEWALL FLOOD BARRIER · SECTOR 4 · COMMISSIONED 2052"
	)
	WorldKit.sign(D, at(WALL_LAND - 0.15, 9.5, -40, "W"), "G-2", Vector2.new(3, 1.4), "authority")
	WorldKit.sign(D, at(WALL_LAND - 0.15, 9.5, 40, "W"), "G-3", Vector2.new(3, 1.4), "authority")
	WorldKit.wallLamp(D, at(WALL_LAND - 0.05, 9, -36, "W"), C.LampWarm, 16)
	WorldKit.wallLamp(D, at(WALL_LAND - 0.05, 9, 44, "W"), C.LampWarm, 16)
	WorldKit.autoDoor(D, at(WALL_LAND - 0.3, 0, -40, "W"), 6, 8)
	WorldKit.autoDoor(D, at(WALL_LAND - 0.3, 0, 40, "W"), 6, 8)

	-- Ramps up the land face (two, north and south), with landings at the crown.
	for _, sign in { 1, -1 } do
		WorldKit.ramp(
			D,
			pt(67, 0, sign * 80),
			pt(67, CROWN, sign * 116),
			6,
			{ railSides = { if sign == 1 then 1 else -1 } }
		)
		box(seawall, "RampLanding", 64, WALL_LAND, CROWN - 1, CROWN, sign * 116, sign * 124, C.ConcreteDark)
		-- Support piers under the landing and ramp (behind the walk line, so no snag).
		box(D, "RampPier", 64.5, 66, 0, CROWN - 1, sign * 118.5, sign * 120, C.ConcreteDark)
		WorldKit.sign(
			D,
			at(64, 3.5, sign * 78, if sign == 1 then "S" else "N"),
			"CROWN ACCESS",
			Vector2.new(5, 1),
			"hazard"
		)
	end
end

-- The maintenance gallery inside the wall: panelled, lit, cable trays, pipes.
local function buildGallery(ctx: Ctx)
	local at, pt = makeHelpers(ctx)
	local D = ctx.detail
	local gallery = WorldKit.model(D, "Gallery")
	local length = HALF_LENGTH * 2
	SciFiKit.floor(gallery, at(81, 0.05, 0), GALLERY_X1 - GALLERY_X0 - 2, length - 2, 8)
	-- Panel walls on both sides (1 stud in front of the concrete). Gaps at doors.
	local doorZ = { -40, 0, 40 }
	local function panelRun(face: string, x: number)
		local cursor = -HALF_LENGTH + 1
		local function run(z0: number, z1: number)
			if z1 - z0 < 2 then
				return
			end
			SciFiKit.wall(
				gallery,
				at(x, 0, (z0 + z1) / 2, face),
				z1 - z0,
				GALLERY_TOP,
				12,
				{ lightEvery = 4 }
			)
		end
		if face == "E" then
			for _, z in doorZ do
				run(cursor, z - 4)
				cursor = z + 4
			end
		end
		run(cursor, HALF_LENGTH - 1)
	end
	panelRun("E", GALLERY_X0 + 1) -- land side, faces east into the gallery
	panelRun("W", GALLERY_X1 - 1) -- sea side
	-- Ceiling with fixtures (roof part stays inside the crown fill).
	SciFiKit.ceiling(gallery, at(81, GALLERY_TOP - 1.6, 0), GALLERY_X1 - GALLERY_X0 - 2, length - 2, 12)
	-- Cable trays and a water main along the sea side.
	SciFiKit.cables(gallery, pt(83.6, 7.2, -HALF_LENGTH + 2), pt(83.6, 7.2, HALF_LENGTH - 2), 0.3, 3)
	SciFiKit.pipe(
		gallery,
		{ pt(83.8, 1.6, -HALF_LENGTH + 2), pt(83.8, 1.6, HALF_LENGTH - 2) },
		1.2,
		C.AuthorityTeal
	)
	-- Sluice control niches: console + screen at each of the three sluices.
	for i, z in { -70, 0, 70 } do
		SciFiKit.console(gallery, at(83.4, 0, z + 3, "W") * CFrame.new(0, 0, 0), 3.5)
		WorldKit.screen(
			gallery,
			at(84.3, 5.2, z - 2.5, "W"),
			Vector2.new(3.2, 2),
			"SLUICE " .. i .. " · HEAD"
		)
		SciFiKit.hazardPlate(gallery, at(84.6, 0, z - 6, "W"), 3, 1.2)
	end
	-- Lighting zone (interior grade) and an audio hint.
	LightingZones.makeZone(
		gallery,
		"GalleryZone",
		at(81, GALLERY_TOP / 2, 0),
		Vector3.new(GALLERY_X1 - GALLERY_X0, GALLERY_TOP, length),
		"Corridor"
	)
end

-- ─── Gate towers (landmark) ─────────────────────────────────────────────────

local function buildGateTowers(ctx: Ctx)
	local at, pt, box = makeHelpers(ctx)
	local S, D = ctx.structure, ctx.detail
	local landmark = WorldKit.model(S, "GateTowers")

	-- Sluice 2 (centre): the big pair.
	local function towerPair(zc: number, gap: number, height: number, gantryY: number, big: boolean)
		for _, sign in { -1, 1 } do
			local z0 = zc + sign * gap / 2
			local z1 = z0 + sign * 10
			local zl, zh = math.min(z0, z1), math.max(z0, z1)
			box(landmark, "Tower", 86, 100, 0, height, zl, zh, C.Concrete)
			-- Battered foot (wider base) and recessed vertical slots.
			box(D, "TowerFoot", 84, 102, 0, 6, zl - 1, zh + 1, C.ConcreteWet)
			for _, xs in { 89, 97 } do
				SciFiKit.decor(
					D,
					"Slot",
					Vector3.new(1, height - 12, 0.2),
					at(xs, height / 2 + 4, if sign == 1 then zh + 0.05 else zl - 0.05),
					C.ConcreteDark,
					CONCRETE
				)
			end
			-- Gate guide rail on the inner face (where the gate slides).
			SciFiKit.detail(
				D,
				"GuideRail",
				Vector3.new(2, gantryY - 2, 0.8),
				at(95, (gantryY - 2) / 2, if sign == 1 then zl - 0.3 else zh + 0.3),
				C.SteelDark,
				METAL
			)
			-- Articulation: pour bands that wrap the tower, buttress fins on
			-- the sea face, a teal steel machinery level at the top with a
			-- window strip, louvres, and a dark steel cap house.
			for y = 10, height - 14, 10 do
				SciFiKit.decor(
					D,
					"PourBand",
					Vector3.new(14.3, 0.7, (zh - zl) + 0.3),
					at(93, y, (zl + zh) / 2),
					C.ConcreteDark,
					CONCRETE
				)
			end
			for _, fz in { zl + 2, zh - 2 } do
				box(D, "Fin", 100, 101.6, 0, height * 0.7, fz - 0.8, fz + 0.8, C.Concrete)
				SciFiKit.detail(
					D,
					"FinCap",
					Vector3.new(1.6, 4, 1.6),
					at(100.8, height * 0.7 - 1, fz) * CFrame.Angles(0, 0, math.rad(35)),
					C.Concrete,
					CONCRETE
				)
			end
			local cladY = height - 12
			box(D, "Cladding", 85.8, 100.2, cladY, height, zl - 0.2, zh + 0.2, C.AuthorityTeal, METAL).CanCollide =
				false
			for rz = zl + 1, zh - 1, 1.6 do
				for _, rx in { 85.6, 100.4 } do
					SciFiKit.decor(
						D,
						"CladRib",
						Vector3.new(0.3, 12, 0.3),
						at(rx, cladY + 6, rz),
						C.SteelDark,
						METAL
					)
				end
			end
			local strip = SciFiKit.glow(
				D,
				"WindowStrip",
				Vector3.new(0.2, 1.6, (zh - zl) - 2),
				at(85.6, cladY + 7, (zl + zh) / 2),
				C.LampWarm
			)
			strip.Transparency = 0.25
			SciFiKit.detail(
				D,
				"Louvre",
				Vector3.new(0.3, 3, (zh - zl) - 3),
				at(100.45, cladY + 4, (zl + zh) / 2),
				C.SteelDark,
				METAL
			)
			box(D, "CapHouse", 87, 99, height, height + 5, zl + 1, zh - 1, C.SteelDark, METAL)
			SciFiKit.decor(
				D,
				"CapTrim",
				Vector3.new(12.6, 0.5, (zh - zl) - 1.4),
				at(93, height + 5.25, (zl + zh) / 2),
				C.Safety
			)
			WorldKit.beacon(D, at(93, height + 5, (zl + zh) / 2))
		end
		-- Gantry: two deep trusses + deck spanning between the towers.
		local zA, zB = zc - gap / 2 - 10, zc + gap / 2 + 10
		box(landmark, "GantryDeck", 87, 99, gantryY, gantryY + 1.2, zA, zB, C.SteelDark, METAL)
		for _, x in { 87.5, 98.5 } do
			WorldKit.truss(D, pt(x, gantryY + 1.2, zA), pt(x, gantryY + 1.2, zB), 6, C.AuthorityTeal)
		end
		box(landmark, "GantryTop", 87, 99, gantryY + 7.2, gantryY + 8, zA, zB, C.AuthorityTeal, METAL)
		-- Hoist drums and counterweights.
		for _, sign in { -1, 1 } do
			local hoist = at(93, gantryY + 3.5, zc + sign * gap * 0.3)
			SciFiKit.detail(
				D,
				"HoistDrum",
				Vector3.new(6, 3.2, 3.2),
				hoist * CFrame.Angles(0, 0, 0),
				C.Safety,
				METAL,
				Enum.PartType.Cylinder
			)
			SciFiKit.cylinderBetween(
				D,
				"HoistCable",
				pt(93, gantryY, zc + sign * gap * 0.3),
				pt(93, 22, zc + sign * gap * 0.3),
				0.25,
				C.SteelDark,
				METAL,
				true
			)
		end
		-- The gate leaf itself: a curved (faceted) radial gate, raised.
		local gateBottom = if big then 18 else 12
		for k = 0, 3 do
			local y = gateBottom + k * 4.2
			SciFiKit.detail(
				D,
				"GateLeaf",
				Vector3.new(1, 4.4, gap - 1),
				at(100.5 - math.abs(k - 1.5) * 0.9, y + 2.1, zc)
					* CFrame.Angles(0, 0, math.rad((k - 1.5) * 9)),
				C.AuthorityTeal,
				METAL
			)
			SciFiKit.decor(
				D,
				"GateRib",
				Vector3.new(1.2, 0.5, gap - 1),
				at(100.7 - math.abs(k - 1.5) * 0.9, y + 4.2, zc),
				C.SteelDark,
				METAL
			)
		end
		-- Water spilling under the raised gate (spray + rotor in the culvert).
		WorldKit.steam(
			D,
			at(101, 2, zc) * CFrame.Angles(0, 0, math.rad(-70)),
			if big then 14 else 8,
			Color3.fromRGB(220, 235, 240)
		)
		local rotor =
			WorldKit.rotor(D, at(93, 5, zc + 0.01, "E") * CFrame.new(0, 0, -7.3), 8, 5, 1.2, C.Galvanized)
		rotor:SetAttribute("Cue", "Turbine")
		rotor:AddTag("DriftlineAudioSource")
		-- Culvert mouth frame around the rotor.
		box(D, "CulvertFrame", 99.6, 100.6, 0, 1, zc - gap / 2 + 1, zc + gap / 2 - 1, C.SteelDark, METAL)
		-- Lettering on the gantry (both sides).
		if big then
			WorldKit.letters(D, at(86.8, gantryY + 4.6, zc, "W"), "TIDEWALL", 5.2)
			WorldKit.letters(D, at(99.2, gantryY + 4.6, zc, "E"), "TIDEWALL", 5.2)
			WorldKit.sign(
				D,
				at(86.7, gantryY - 1.8, zc, "W"),
				"SLUICE 2 · KEEP CLEAR WHEN THE SIREN SOUNDS",
				Vector2.new(18, 1.2),
				"hazard"
			)
		end
	end
	towerPair(0, 22, 64, 52, true)
	towerPair(-70, 12, 38, 30, false)
	towerPair(70, 12, 38, 30, false)
end

-- ─── Sea side: intake basin and breakwater ─────────────────────────────────

local BASIN_X1 = 170

local function buildBasin(ctx: Ctx)
	local at, _, box = makeHelpers(ctx)
	local D = ctx.detail
	local basin = WorldKit.model(D, "Basin")
	local width = BASIN_X1 - WALL_SEA
	local cx = (WALL_SEA + BASIN_X1) / 2
	-- Basin bed (slate, collides) and the shallow water surface (visual only).
	box(
		basin,
		"Bed",
		WALL_SEA,
		BASIN_X1,
		-0.4,
		0.15,
		-HALF_LENGTH,
		HALF_LENGTH,
		Color3.fromRGB(58, 64, 62),
		Enum.Material.Slate
	)
	WorldKit.water(basin, at(cx, 2.6, 0), Vector2.new(width, HALF_LENGTH * 2))
	-- Breakwater (6 high, climbable) with two openings for the ground route.
	local gaps = { { -104, -96 }, { 96, 104 } }
	local cursor = -HALF_LENGTH - 4
	for _, gap in gaps do
		box(ctx.structure, "Breakwater", BASIN_X1, BASIN_X1 + 4, 0, 6, cursor, gap[1], C.ConcreteWet)
		cursor = gap[2]
	end
	box(ctx.structure, "Breakwater", BASIN_X1, BASIN_X1 + 4, 0, 6, cursor, HALF_LENGTH + 4, C.ConcreteWet)
	SciFiKit.decor(
		basin,
		"BreakwaterCap",
		Vector3.new(4.4, 0.3, HALF_LENGTH * 2 + 8),
		at(BASIN_X1 + 2, 6.1, 0),
		C.ConcreteLight,
		CONCRETE
	)
	-- North / south basin edges (low walls, 4 high, gap in the middle).
	for _, sign in { -1, 1 } do
		local z = sign * (HALF_LENGTH + 2)
		box(basin, "BasinEdge", WALL_SEA, cx - 5, 0, 4, z - 2, z + 2, C.ConcreteWet)
		box(basin, "BasinEdge", cx + 5, BASIN_X1, 0, 4, z - 2, z + 2, C.ConcreteWet)
	end
	-- Concrete armour units in the basin: cover clusters (collide).
	local rng = Random.new(4711)
	for _, cluster in { { 130, -112 }, { 118, -36 }, { 145, 24 }, { 124, 108 }, { 156, -70 }, { 152, 70 } } do
		for k = 1, 4 do
			local size = rng:NextNumber(3.2, 4.4)
			local offset = Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5))
			local p = WorldKit.block(
				basin,
				"ArmourUnit",
				Vector3.new(size, size, size),
				at(cluster[1] + offset.X, size * 0.42, cluster[2] + offset.Z)
					* CFrame.Angles(
						rng:NextNumber(0, 0.6),
						rng:NextNumber(0, math.pi),
						rng:NextNumber(0, 0.6)
					),
				if k % 2 == 0 then C.ConcreteWet else C.Concrete
			)
			p.CastShadow = true
		end
	end
	-- Mooring bollards along the breakwater and spray where waves hit it.
	for z = -130, 130, 26 do
		SciFiKit.detail(
			basin,
			"Bollard",
			Vector3.new(1.4, 1.2, 1.2),
			at(BASIN_X1 + 2, 6.7, z) * CFrame.Angles(0, 0, math.pi / 2),
			C.SteelDark,
			METAL,
			Enum.PartType.Cylinder
		)
	end
	for _, z in { -60, 20, 110 } do
		WorldKit.steam(
			basin,
			at(BASIN_X1 + 5, 4, z) * CFrame.Angles(0, 0, math.rad(60)),
			5,
			Color3.fromRGB(235, 242, 245)
		)
	end
	-- Navigation light posts at the breakwater openings.
	for _, z in { -100, 100 } do
		for _, s in { -1, 1 } do
			local zz = z + s * 5
			SciFiKit.detail(
				basin,
				"NavPost",
				Vector3.new(0.8, 5, 0.8),
				at(BASIN_X1 + 2, 8.5, zz),
				C.Safety,
				METAL
			)
			local lamp = SciFiKit.glow(
				basin,
				"NavLight",
				Vector3.new(0.9, 0.9, 0.9),
				at(BASIN_X1 + 2, 11.4, zz),
				if s == 1 then Color3.fromRGB(60, 255, 120) else C.Warning
			)
			lamp:AddTag(WorldKit.Tags.Pulse)
			lamp:SetAttribute("Period", 3)
		end
	end
end

-- ─── Pump station (benchmark interior) ──────────────────────────────────────

local PS_X0, PS_X1 = 6, WALL_LAND
local PS_Z = 30
local FACADE = 1.5
local PARTITION_X = 22

local function buildPumpStation(ctx: Ctx)
	local at, pt, box = makeHelpers(ctx)
	local S, D = ctx.structure, ctx.detail
	local shell = WorldKit.model(S, "PumpStationShell")
	local inside = WorldKit.model(D, "PumpStation")
	local midX = (PS_X0 + PS_X1) / 2 -- 38

	-- Facades (27 tall: 24 roof + 3 parapet).
	WorldKit.wall(shell, at(PS_X0, 0, 0, "W"), PS_Z * 2, 27, FACADE, {
		op(0, 10, 0, 11), -- main door
		op(-20, 4, 15, 20),
		op(-8, 4, 15, 20),
		op(8, 4, 15, 20),
		op(20, 4, 15, 20),
	}, { name = "WestFacade", jointSpacing = 6 })
	-- North: local x = -(world x - midX).
	WorldKit.wall(shell, at(midX, 0, PS_Z, "N"), PS_X1 - PS_X0, 27, FACADE, {
		op(-(46 - midX), 10, 0, 11), -- roller door into the hall
		op(-(14 - midX), 4, 3.5, 7.5), -- electrical room window
		op(-(30 - midX), 4, 15, 20),
		op(-(40 - midX), 4, 15, 20),
		op(-(50 - midX), 4, 15, 20),
		op(-(60 - midX), 4, 15, 20),
	}, { name = "NorthFacade", jointSpacing = 8 })
	-- South: local x = world x - midX.
	WorldKit.wall(shell, at(midX, 0, -PS_Z, "S"), PS_X1 - PS_X0, 27, FACADE, {
		op(46 - midX, 6, 0, 8),
		op(15 - midX, 6, 0, 8),
		op(30 - midX, 4, 15, 20),
		op(40 - midX, 4, 15, 20),
		op(50 - midX, 4, 15, 20),
		op(60 - midX, 4, 15, 20),
	}, { name = "SouthFacade", jointSpacing = 8 })

	-- Roof (top at 24) with two glazed bands that let sun into the hall.
	local zi = PS_Z - FACADE
	local bands =
		{ { -zi, -16, false }, { -16, -12, true }, { -12, 12, false }, { 12, 16, true }, { 16, zi, false } }
	for _, band in bands do
		local glass = band[3]
		local p = box(
			shell,
			if glass then "Skylight" else "Roof",
			PS_X0 + FACADE,
			WALL_LAND,
			23,
			24,
			band[1],
			band[2],
			if glass then C.Glass else C.ConcreteDark,
			if glass then Enum.Material.Glass else CONCRETE
		)
		if glass then
			p.Transparency = 0.45
			p.CastShadow = false
			-- The western end of the glazing is over the control room ceiling;
			-- the ceiling hides it from below, which is fine.
		end
	end
	-- Skylight mullions.
	for x = PS_X0 + 6, WALL_LAND - 2, 6 do
		for _, z in { -14, 14 } do
			SciFiKit.decor(D, "Mullion", Vector3.new(0.3, 0.3, 4), at(x, 24.1, z), C.SteelDark, METAL)
		end
	end

	-- Partition between the west block (electrical / control) and the hall.
	-- Facing east: local x = world z.
	WorldKit.wall(shell, at(PARTITION_X, 0, 0, "E"), zi * 2, 23, 1, {
		op(-21, 6, 0, 8),
		op(21, 6, 0, 8),
		op(0, 34, 15.5, 22), -- viewing opening with a 3.5 parapet (vaultable)
		op(-26.25, 4.5, 12, 20), -- onto the south catwalk
		op(26.25, 4.5, 12, 20), -- onto the north catwalk
	}, { name = "Partition", plain = true })

	-- Control floor at 12 over the west block, with a hole over the ramp.
	box(shell, "ControlFloor", 12.5, PARTITION_X - 1, 11, 12, -zi, zi, C.ConcreteDark)
	box(shell, "ControlFloor", PS_X0 + FACADE, 12.5, 11, 12, -8, zi, C.ConcreteDark)
	WorldKit.ramp(inside, pt(10, 0, -26), pt(10, 12, -8), 5, { railSides = { -1 } })
	SciFiKit.railing(inside, pt(12.7, 12, -zi), pt(12.7, 12, -8))

	-- Catwalks at 12 along the north and south walls of the hall, with a
	-- cross bridge and a ramp up from the hall floor.
	for _, sign in { -1, 1 } do
		local z0, z1 = sign * zi, sign * (zi - 5)
		local walk = box(
			shell,
			"Catwalk",
			PARTITION_X,
			WALL_LAND,
			11.4,
			12,
			math.min(z0, z1),
			math.max(z0, z1),
			C.SteelDark,
			Enum.Material.DiamondPlate
		)
		walk.CastShadow = true
		local edgeZ = z1
		if sign == -1 then
			SciFiKit.railing(inside, pt(PARTITION_X, 12, edgeZ), pt(42, 12, edgeZ))
			SciFiKit.railing(inside, pt(46, 12, edgeZ), pt(58, 12, edgeZ))
			SciFiKit.railing(inside, pt(62, 12, edgeZ), pt(WALL_LAND, 12, edgeZ))
		else
			SciFiKit.railing(inside, pt(PARTITION_X, 12, edgeZ), pt(58, 12, edgeZ))
			SciFiKit.railing(inside, pt(62, 12, edgeZ), pt(WALL_LAND, 12, edgeZ))
		end
		-- Hangers from the roof trusses.
		for x = 28, 66, 10 do
			SciFiKit.decor(
				inside,
				"Hanger",
				Vector3.new(0.25, 11, 0.25),
				at(x, 17.5, (z0 + z1) / 2 + sign * 2),
				C.SteelDark,
				METAL
			)
		end
	end
	-- Ramp hall floor -> south catwalk (landing at x 42..46).
	WorldKit.ramp(inside, pt(64, 0, -21), pt(46, 12, -21), 5, { railSides = { -1 } })
	box(shell, "Landing", 42, 46, 11.4, 12, -23.5, -18.5, C.SteelDark, Enum.Material.DiamondPlate)
	SciFiKit.railing(inside, pt(42, 12, -18.5), pt(46, 12, -18.5))
	SciFiKit.railing(inside, pt(42, 12, -23.5), pt(42, 12, -18.5))
	-- Cross bridge between the catwalks.
	box(shell, "Bridge", 58, 62, 11.4, 12, -(zi - 5), zi - 5, C.SteelDark, Enum.Material.DiamondPlate)
	SciFiKit.railing(inside, pt(58, 12, -(zi - 5)), pt(58, 12, zi - 5))
	SciFiKit.railing(inside, pt(62, 12, -(zi - 5)), pt(62, 12, zi - 5))
	for _, z in { -10, 10 } do
		WorldKit.beam(inside, pt(58, 11.2, z), pt(62, 11.2, z), 0.8)
	end

	-- Hall floor (concrete with painted lanes) and machinery.
	box(
		inside,
		"HallFloor",
		PARTITION_X,
		WALL_LAND,
		-0.5,
		0.05,
		-zi,
		zi,
		C.ConcreteDark,
		Enum.Material.Pavement
	).CastShadow =
		false
	SciFiKit.floorLine(inside, pt(PARTITION_X + 1, 0.05, -6.5), pt(WALL_LAND - 1, 0.05, -6.5), 0.4, C.Safety)
	SciFiKit.floorLine(inside, pt(PARTITION_X + 1, 0.05, 6.5), pt(WALL_LAND - 1, 0.05, 6.5), 0.4, C.Safety)
	for i, z in { -12.5, 12.5 } do
		local pump = WorldKit.pumpHousing(
			inside,
			at(40, 0, z),
			28,
			8,
			if i == 1 then C.AuthorityTeal else C.Galvanized
		)
		pump:SetAttribute("Cue", "Pump")
		pump:AddTag("DriftlineAudioSource")
		-- Discharge pipe: rises off the pump end, then runs high (bottom at
		-- 7.6) into the seawall so the east end of the hall stays walkable.
		SciFiKit.cylinderBetween(inside, "Discharge", pt(53, 5.2, z), pt(57, 9.6, z), 4, C.SteelDark, METAL)
		SciFiKit.cylinderBetween(
			inside,
			"Discharge",
			pt(57, 9.6, z),
			pt(WALL_LAND, 9.6, z),
			4,
			C.SteelDark,
			METAL
		)
		SciFiKit.detail(
			inside,
			"Elbow",
			Vector3.one * 4.4,
			at(57, 9.6, z),
			C.SteelDark,
			METAL,
			Enum.PartType.Ball
		)
		SciFiKit.cylinderBetween(
			inside,
			"DischargeFlange",
			pt(60, 9.6, z),
			pt(60.8, 9.6, z),
			5.2,
			C.Safety,
			METAL,
			"decor"
		)
		-- Motor block at the west end (cover).
		box(inside, "Motor", 20.5 + 3, 26, 1.2, 7.2, z - 3, z + 3, Color3.fromRGB(60, 66, 74), METAL)
		SciFiKit.vent(inside, at(25, 4.2, z - 3.05), 2.4)
	end
	-- Pump 2 is out of service: open hatch, red tag, tools on the floor.
	SciFiKit.detail(
		inside,
		"OpenHatch",
		Vector3.new(3, 0.3, 2.4),
		at(43.4, 10.4, 15.5) * CFrame.Angles(math.rad(70), 0, 0),
		C.SteelDark,
		Enum.Material.DiamondPlate
	)
	WorldKit.sign(
		inside,
		at(43.4, 6.4, 8.4),
		"OUT OF SERVICE · SEAL FAILURE · DO NOT START",
		Vector2.new(6, 0.9),
		"hazard"
	)
	SciFiKit.crate(inside, at(46, 0, 4.5), Vector3.new(3, 2, 2.4), C.Signal)

	-- Overhead travelling crane on rails along the long walls.
	for _, z in { -(zi - 0.6), zi - 0.6 } do
		WorldKit.beam(inside, pt(PARTITION_X, 19, z), pt(WALL_LAND, 19, z), 1.4, C.Safety)
	end
	WorldKit.beam(inside, pt(36, 19.8, -(zi - 0.6)), pt(36, 19.8, zi - 0.6), 2, C.Safety)
	SciFiKit.detail(inside, "Trolley", Vector3.new(3, 2, 4), at(36, 18, 12.5), C.SteelDark, METAL)
	SciFiKit.cylinderBetween(
		inside,
		"HoistRope",
		pt(36, 17, 12.5),
		pt(36, 12.5, 12.5),
		0.2,
		C.SteelDark,
		METAL,
		true
	)
	SciFiKit.detail(inside, "Hook", Vector3.new(1.2, 1.6, 0.5), at(36, 11.8, 12.5), C.Safety, METAL)
	WorldKit.sign(inside, at(36, 20.2, -(zi - 1.5)), "SWL 40 t", Vector2.new(3, 1), "hazard")

	-- Roof trusses and high-bay lamps.
	for x = PARTITION_X + 6, WALL_LAND - 4, 8 do
		WorldKit.truss(inside, pt(x, 20.6, -zi), pt(x, 20.6, zi), 2.2, C.SteelDark)
	end
	for _, x in { 32, 48, 64 } do
		for _, z in { -6, 6 } do
			SciFiKit.decor(inside, "LampDrop", Vector3.new(0.15, 3, 0.15), at(x, 20, z), C.SteelDark)
			SciFiKit.detail(inside, "HighBay", Vector3.new(2.4, 0.8, 2.4), at(x, 18.2, z), C.SteelDark, METAL)
			local bulb =
				SciFiKit.glow(inside, "HighBayLamp", Vector3.new(1.8, 0.15, 1.8), at(x, 17.75, z), C.LampCool)
			local l = SciFiKit.light(bulb, "SpotLight", C.LampCool, 30, 1.6, Enum.NormalId.Bottom)
			l.Angle = 110
			l.Shadows = (x == 48)
		end
	end

	-- Pipework and ducts along the north wall; intake manifold.
	SciFiKit.pipe(
		inside,
		{ pt(PARTITION_X + 1, 8, zi - 6.5), pt(66, 8, zi - 6.5), pt(66, 8, 20), pt(68.5, 8, 20) },
		1.2,
		C.AuthorityTeal
	)
	SciFiKit.pipe(
		inside,
		{ pt(PARTITION_X + 1, 9.6, -(zi - 6.5)), pt(68.5, 9.6, -(zi - 6.5)) },
		0.8,
		C.Signal
	)
	SciFiKit.duct(inside, { pt(PARTITION_X + 2, 21.5, 0), pt(66, 21.5, 0) }, 2)
	-- Valve wheels on the discharge lines.
	for _, z in { -12.5, 12.5 } do
		SciFiKit.detail(
			inside,
			"Valve",
			Vector3.new(0.3, 2.4, 2.4),
			at(64, 12.4, z) * CFrame.Angles(0, 0, math.pi / 2),
			C.Signal,
			METAL,
			Enum.PartType.Cylinder
		)
		SciFiKit.decor(inside, "ValveStem", Vector3.new(0.3, 1.2, 0.3), at(64, 11.8, z), C.SteelDark, METAL)
	end
	-- Ground-level cover in the aisles.
	SciFiKit.crate(inside, at(30, 0, -5), Vector3.new(4, 3.6, 4), C.AuthorityTeal)
	SciFiKit.crate(inside, at(66, 0, 4), Vector3.new(4, 3.6, 4), C.Safety)
	SciFiKit.crate(inside, at(66, 0, 22), Vector3.new(5, 4, 5), C.AuthorityTeal)
	WorldKit.cabinets(inside, at(52, 0, 26.5, "S"), 3)

	-- Wall dressing in the hall.
	WorldKit.screen(
		inside,
		at(WALL_LAND - 0.2, 14.5, 0, "W"),
		Vector2.new(10, 5),
		"PUMP STATION 2 · DISCHARGE"
	)
	WorldKit.sign(inside, at(WALL_LAND - 0.2, 10, 0, "W"), "GALLERY  G-1", Vector2.new(5, 1.2), "authority")
	WorldKit.autoDoor(inside, at(WALL_LAND - 0.3, 0, 0, "W"), 6, 8)
	for _, z in { -20, 20 } do
		WorldKit.wallLamp(inside, at(WALL_LAND - 0.1, 9, z, "W"), C.LampCool, 22)
	end
	SciFiKit.warningSign(inside, at(PARTITION_X + 0.25, 5, -19, "E"))
	SciFiKit.warningSign(inside, at(PARTITION_X + 0.25, 5, 19, "E"))

	-- Electrical distribution room (ground floor, west block).
	SciFiKit.floor(
		inside,
		at((PS_X0 + FACADE + PARTITION_X - 1) / 2, 0.05, 0),
		PARTITION_X - 1 - PS_X0 - FACADE,
		zi * 2,
		6
	)
	WorldKit.cabinets(inside, at(17, 0, 26, "S"), 3)
	WorldKit.cabinets(inside, at(PS_X0 + FACADE + 1, 0, 12, "E"), 3)
	WorldKit.cabinets(inside, at(PARTITION_X - 2.2, 0, 0, "W") * CFrame.new(0, 0, 0), 2)
	SciFiKit.cables(inside, pt(PS_X0 + 2, 10.2, 26), pt(PARTITION_X - 2, 10.2, 26), 0.4, 4)
	SciFiKit.cables(inside, pt(PS_X0 + 2.5, 10.2, 6), pt(PS_X0 + 2.5, 10.2, 18), 0.4, 4)
	WorldKit.sign(
		inside,
		at(PS_X0 + FACADE + 0.2, 8.6, 14, "E"),
		"11 kV DISTRIBUTION · AUTHORISED PERSONNEL",
		Vector2.new(7, 1),
		"hazard"
	)
	for _, z in { -6, 10 } do
		local lamp = SciFiKit.glow(inside, "Batten", Vector3.new(6, 0.2, 0.4), at(15, 10.8, z), C.LampCool)
		SciFiKit.light(lamp, "SurfaceLight", C.LampCool, 14, 1.1, Enum.NormalId.Bottom)
	end
	WorldKit.sign(
		inside,
		at(PS_X0 - 0.2, 12.5, 0, "W"),
		"PUMP STATION 2",
		Vector2.new(10, 1.6),
		"authority",
		"MERIDIAN HYDRAULIC AUTHORITY · TIDEWALL"
	)
	WorldKit.wallLamp(inside, at(PS_X0 - 0.1, 11.8, -7, "W"), C.LampWarm, 18)
	WorldKit.wallLamp(inside, at(PS_X0 - 0.1, 11.8, 7, "W"), C.LampWarm, 18)

	-- Control room (upper floor, west block): consoles facing the hall,
	-- panelled walls, a coffered ceiling, and an abandoned shift log.
	SciFiKit.ceiling(
		inside,
		at((PS_X0 + FACADE + PARTITION_X - 1) / 2, 21, 0),
		PARTITION_X - 1 - PS_X0 - FACADE,
		zi * 2,
		7
	)
	for _, z in { -12, 0, 12 } do
		SciFiKit.console(inside, at(17.5, 12, z, "E"), 6)
	end
	WorldKit.screen(
		inside,
		at(PS_X0 + FACADE + 0.2, 17.5, 0, "E"),
		Vector2.new(12, 4.5),
		"TIDE · SURGE FORECAST"
	)
	WorldKit.screen(
		inside,
		at(PS_X0 + FACADE + 0.2, 17.5, 16, "E"),
		Vector2.new(6, 3.5),
		"GRID LOAD",
		C.Signal
	)
	SciFiKit.detail(
		inside,
		"ShiftLog",
		Vector3.new(1.4, 0.1, 1),
		at(15.4, 15.2, 12.6) * CFrame.Angles(0, 0.3, 0),
		C.VerdanceWhite
	)
	SciFiKit.crate(inside, at(10, 12, 22), Vector3.new(3, 2.4, 3), C.Safety)

	-- Exterior: roof units (cover on the roof), vents, lights, beacons.
	for _, x in { 30, 54 } do
		box(D, "RoofUnit", x - 4, x + 4, 24, 28, -6, 6, Color3.fromRGB(168, 174, 178), METAL)
		local fan = WorldKit.rotor(D, at(x, 28.3, 0) * CFrame.Angles(math.pi / 2, 0, 0), 5, 4, 3)
		fan:SetAttribute("Cue", "Vent")
		fan:AddTag("DriftlineAudioSource")
		SciFiKit.decor(D, "FanGrille", Vector3.new(6, 0.2, 6), at(x, 28.6, 0), C.SteelDark, METAL).Transparency =
			0.4
	end
	WorldKit.steam(D, at(14, 27.5, -20), 4)
	WorldKit.beacon(D, at(PS_X0 + 1, 27, PS_Z - 1))
	WorldKit.floodMast(D, at(PS_X0 - 18, 0, -40, "N"), 16)
	WorldKit.floodMast(D, at(PS_X0 - 18, 0, 40, "S"), 16)
	-- Big roller door frame and canopy over the north entrance.
	box(D, "Canopy", 40, 52, 12, 12.6, PS_Z, PS_Z + 5, C.SteelDark, METAL)
	WorldKit.sign(D, at(46, 12.8, PS_Z + 0.2, "N"), "BAY 1 · LOADING", Vector2.new(6, 1), "hazard")
	SciFiKit.hazardPlate(D, at(46, 0, PS_Z + 0.2, "N") * CFrame.new(0, 11.2, 0), 10, 0.6)

	-- Lighting zones: the hall gets daylight from the skylights (bright
	-- interior), the west block is a normal interior.
	LightingZones.makeZone(
		inside,
		"PumpHallZone",
		at(46, 12, 0),
		Vector3.new(48, 24, zi * 2),
		"BrightInterior"
	)
	LightingZones.makeZone(inside, "ElectricalZone", at(14.5, 6, 0), Vector3.new(15, 12, zi * 2), "Interior")
	LightingZones.makeZone(inside, "ControlZone", at(14.5, 18, 0), Vector3.new(15, 12, zi * 2), "ControlRoom")
end

-- ─── Inland: cargo apron, tide office, transformer yard, pipe rack ─────────

local function buildInland(ctx: Ctx)
	local at, pt, box = makeHelpers(ctx)
	local D = ctx.detail
	local yard = WorldKit.model(D, "Yard")

	-- Paved apron (paint only, no collision change) south of the pump station.
	box(yard, "Apron", -130, 64, 0, 0.06, -150, -36, C.Asphalt, Enum.Material.Asphalt).CanCollide = false
	box(yard, "Apron", -60, 64, 0, 0.06, 36, 150, C.Asphalt, Enum.Material.Asphalt).CanCollide = false
	for x = -120, 50, 14 do
		SciFiKit.floorLine(yard, pt(x, 0.06, -140), pt(x, 0.06, -120), 0.35, C.Safety)
	end

	-- Container stacks (8.6 or 17.2 high: both under the climb cap).
	local colors =
		{ C.AuthorityTeal, C.Signal, Color3.fromRGB(70, 82, 110), Color3.fromRGB(150, 60, 50), C.Galvanized }
	local stacks = {
		{ -110, -60, 0, 1, false },
		{ -110, -70, 0, 2, true },
		{ -96, -96, 90, 1, true },
		{ -70, -130, 0, 1, true },
		{ -70, -120, 0, 1, false },
		{ -40, -78, 90, 2, false },
		{ -20, -128, 0, 1, true },
		{ 10, -100, 90, 1, false },
		{ 30, -132, 0, 1, true },
		{ 34, -66, 90, 1, false },
	}
	for i, s in stacks do
		for level = 1, s[4] do
			local codeNum = 4100 + i * 37 + level
			WorldKit.container(
				yard,
				at(s[1], (level - 1) * 8.6, s[2]) * CFrame.Angles(0, math.rad(s[3]), 0),
				colors[(i + level) % #colors + 1],
				"MHA " .. codeNum,
				s[5]
			)
		end
	end
	-- Portal gantry crane over the container lane (legs collide, beam doesn't).
	for _, x in { -84, -52 } do
		for _, z in { -150, -104 } do
			box(yard, "CraneLeg", x - 1, x + 1, 0, 30, z - 1, z + 1, C.Safety, METAL)
		end
		WorldKit.beam(yard, pt(x, 30, -151), pt(x, 30, -103), 2.4, C.Safety)
	end
	WorldKit.beam(yard, pt(-85, 31.5, -127), pt(-51, 31.5, -127), 2.4, C.Safety)
	SciFiKit.detail(yard, "CraneCab", Vector3.new(4, 3, 4), at(-60, 28, -127), C.SteelDark, METAL)
	SciFiKit.glow(yard, "CabWindow", Vector3.new(3, 1, 0.1), at(-60, 28.4, -129.05), C.LampWarm)
	WorldKit.beacon(yard, at(-68, 32.7, -127))
	WorldKit.sign(yard, at(-68, 26.5, -150.2, "S"), "GANTRY 4 · CARGO APRON", Vector2.new(9, 1.4), "hazard")

	-- Relief cargo: sandbag pallets and manifests (story: the station also
	-- stages flood relief).
	for _, p in { { -10, -60 }, { -4, -60 }, { 2, -60 } } do
		SciFiKit.crate(yard, at(p[1], 0, p[2]), Vector3.new(4.6, 3.2, 4.6), C.Safety)
	end
	WorldKit.sign(
		yard,
		at(-4, 4.8, -62.4),
		"RELIEF CARGO · SANDBAG FILL · SECTOR 4",
		Vector2.new(9, 1),
		"stencil"
	)
	for _, p in { { -30, -46 }, { 20, -46 }, { -100, -40 }, { 50, -112 } } do
		WorldKit.barrier(yard, at(p[1], 0, p[2]), 8)
	end
	WorldKit.floodMast(yard, at(-30, 0, -100, "N"), 18)
	WorldKit.floodMast(yard, at(40, 0, -88, "W"), 18)

	-- Tide office: two floors with the standard interior ramp (MapSlice kit).
	MapKit.building(yard, at(-40, 0, 96), {
		name = "TideOffice",
		width = 30,
		depth = 26,
		floors = 2,
		wallColor = C.ConcreteLight,
		trimColor = C.AuthorityTeal,
		roofColor = C.ConcreteDark,
		doors = { "front", "back", "right" },
	})
	WorldKit.sign(
		yard,
		at(-40, 9.2, 82.8),
		"TIDE OFFICE",
		Vector2.new(7, 1.4),
		"authority",
		"MERIDIAN HYDRAULIC AUTHORITY"
	)
	WorldKit.beacon(yard, at(-26, 27, 108))
	SciFiKit.duct(yard, { pt(-52, 25, 100), pt(-52, 27, 100), pt(-44, 27, 100) }, 1.6)

	-- Transformer yard (cover blocks with fins and insulators).
	for i, p in { { -2, 74 }, { 14, 74 }, { -2, 96 }, { 14, 96 } } do
		local tf = WorldKit.model(yard, "Transformer")
		box(tf, "Pad", p[1] - 5, p[1] + 5, 0, 0.5, p[2] - 4, p[2] + 4, C.ConcreteDark)
		box(
			tf,
			"Body",
			p[1] - 3.5,
			p[1] + 3.5,
			0.5,
			7.5,
			p[2] - 2.5,
			p[2] + 2.5,
			Color3.fromRGB(112, 124, 116),
			METAL
		)
		for f = -3, 3 do
			SciFiKit.decor(
				tf,
				"Fin",
				Vector3.new(0.2, 5, 1.4),
				at(p[1] + f, 4, p[2] - 3.1),
				Color3.fromRGB(96, 108, 100),
				METAL
			)
		end
		for _, x in { -2, 0, 2 } do
			SciFiKit.detail(
				tf,
				"Insulator",
				Vector3.new(0.7, 2.2, 0.7),
				at(p[1] + x, 8.6, p[2]),
				Color3.fromRGB(150, 90, 60),
				Enum.Material.SmoothPlastic
			)
		end
		WorldKit.sign(tf, at(p[1], 5, p[2] - 2.6), "T" .. i .. " · 11 kV", Vector2.new(2.6, 0.8), "hazard")
	end
	SciFiKit.cables(yard, pt(6, 9.6, 74), pt(PS_X0 + 2, 20, 29), 2.2, 3)

	-- Pipe rack from the pump station north to the tide office (overhead,
	-- detail; legs collide as thin posts).
	local rack = { pt(35, 16, 31), pt(35, 16, 120), pt(-24, 16, 120) }
	SciFiKit.pipe(yard, rack, 1.8, C.AuthorityTeal)
	SciFiKit.pipe(yard, {
		rack[1] + Vector3.new(2.4, 0, 0),
		rack[2] + Vector3.new(2.4, 0, 2.4),
		rack[3] + Vector3.new(0, 0, 2.4),
	}, 1.2, C.Galvanized)
	for z = 40, 116, 19 do
		box(yard, "RackLeg", 33.8, 35, 0, 15, z - 0.6, z + 0.6, C.SteelDark, METAL)
		box(yard, "RackLeg", 37.6, 38.8, 0, 15, z - 0.6, z + 0.6, C.SteelDark, METAL)
		WorldKit.beam(yard, pt(33, 15, z), pt(39.6, 15, z), 0.8)
	end
	for x = -16, 20, 18 do
		box(yard, "RackLeg", x - 0.6, x + 0.6, 0, 15, 119.4, 120.6, C.SteelDark, METAL)
	end
end

-- ─── Coastal observation platform (north end of the crown) ─────────────────

local function buildObservation(ctx: Ctx)
	local at, pt, box = makeHelpers(ctx)
	local obs = WorldKit.model(ctx.detail, "ObservationPlatform")
	box(ctx.structure, "ObsDeck", WALL_SEA, 116, CROWN - 1, CROWN, 124, 148, C.ConcreteDark)
	-- Struts from the sea face to the deck edge.
	for _, z in { 126, 136, 146 } do
		SciFiKit.cylinderBetween(
			obs,
			"Strut",
			pt(WALL_SEA, 10, z),
			pt(114, CROWN - 1, z),
			1.2,
			C.SteelDark,
			METAL,
			true
		)
	end
	SciFiKit.railing(obs, pt(116, CROWN, 124), pt(116, CROWN, 148))
	SciFiKit.railing(obs, pt(WALL_SEA, CROWN, 124), pt(116, CROWN, 124))
	SciFiKit.railing(obs, pt(WALL_SEA, CROWN, 148), pt(116, CROWN, 148))
	-- Viewing binoculars.
	for _, z in { 130, 142 } do
		SciFiKit.detail(
			obs,
			"ViewerPost",
			Vector3.new(0.5, 3.6, 0.5),
			at(113.5, CROWN + 1.8, z),
			C.SteelDark,
			METAL
		)
		SciFiKit.detail(
			obs,
			"Viewer",
			Vector3.new(1.6, 1, 1.2),
			at(113.5, CROWN + 3.9, z),
			C.AuthorityTeal,
			METAL
		)
	end
	-- Glass weather booth (collides; door gap faces the wall).
	local bx0, bx1, bz0, bz1 = 100, 108, 138, 146
	for _, seg in { { bx0, bx1, bz1 - 0.3, bz1 }, { bx1 - 0.3, bx1, bz0, bz1 }, { bx0, bx0 + 0.3, bz0, bz1 } } do
		local pane = box(
			obs,
			"BoothGlass",
			seg[1],
			seg[2],
			CROWN,
			CROWN + 8,
			seg[3],
			seg[4],
			C.Glass,
			Enum.Material.Glass
		)
		pane.Transparency = 0.55
		pane.CastShadow = false
	end
	box(
		obs,
		"BoothRoof",
		bx0 - 0.5,
		bx1 + 0.5,
		CROWN + 8,
		CROWN + 8.6,
		bz0 - 0.5,
		bz1 + 0.5,
		C.SteelDark,
		METAL
	)
	SciFiKit.console(obs, at(104, CROWN, 144.5, "S"), 4)
	WorldKit.sign(obs, at(104, CROWN + 9.4, bz0 - 0.6), "SURGE WATCH", Vector2.new(5, 1), "authority")
	-- Anemometer mast (spins).
	SciFiKit.detail(obs, "Mast", Vector3.new(0.4, 6, 0.4), at(107, CROWN + 11.6, 142), C.Galvanized, METAL)
	local cups = WorldKit.rotor(
		obs,
		at(107, CROWN + 14.8, 142) * CFrame.Angles(math.pi / 2, 0, 0),
		3,
		3,
		4,
		C.Galvanized
	)
	cups.Name = "Anemometer"
end

-- ─── Public ─────────────────────────────────────────────────────────────────

--[[
	Builds Tidewall. `structure` should be a persistent model (big shapes
	the drop ship must see), `detail` a streamed one.
]]
function Tidewall.build(structure: Instance, detail: Instance, origin: CFrame): number
	local s = WorldKit.model(structure, "Tidewall")
	local d = WorldKit.model(detail, "Tidewall")
	-- The area folder (Arena) carries DriftlinePoi for the HUD and ambience.
	local ctx: Ctx = { origin = origin, structure = s, detail = d }
	buildSeawall(ctx)
	buildGallery(ctx)
	buildGateTowers(ctx)
	buildBasin(ctx)
	buildPumpStation(ctx)
	buildInland(ctx)
	buildObservation(ctx)
	WorldKit.limitShadows(d, 36)
	WorldKit.limitShadows(s, 36)
	return 78 -- billboard height above ground (over the gate towers)
end

--[[
	Validation probes (local coords, foot level). Each route is walked with a
	character-sized box; "crouch" routes use a slide-height box. See
	World/Validator.luau. Keep these in sync with the layout above.
]]
Tidewall.probes = {
	{
		name = "Main door -> electrical room -> hall door S",
		points = { { -6, 0, 0 }, { 14, 0, 0 }, { 14, 0, -21 }, { 26, 0, -21 } },
	},
	{ name = "Hall centre aisle -> gallery door G-1", points = { { 26, 0, 0 }, { 66, 0, 0 }, { 79, 0, 0 } } },
	{ name = "Gallery full length", points = { { 80, 0, -148 }, { 80, 0, 148 } } },
	{ name = "Gallery G-2 -> yard", points = { { 80, 0, -40 }, { 62, 0, -40 } } },
	{
		name = "North roller door -> hall",
		points = { { 46, 0, 40 }, { 46, 0, 21 }, { 60, 0, 21 }, { 60, 0, 0 } },
	},
	{
		name = "South door -> hall",
		points = { { 46, 0, -40 }, { 46, 0, -26 }, { 67, 0, -26 }, { 67, 0, -6 } },
	},
	{
		name = "Ramp hall -> south catwalk",
		points = {
			{ 66, 0, -21 },
			{ 64, 0, -21 },
			{ 46, 12, -21 },
			{ 44, 12, -21 },
			{ 44, 12, -26 },
			{ 30, 12, -26 },
		},
	},
	{
		name = "Catwalk -> control room -> ramp down",
		points = {
			{ 28, 12, -26 },
			{ 18, 12, -26 },
			{ 14.5, 12, -20 },
			{ 14.5, 12, 0 },
			{ 10, 12, -4 },
			{ 10, 12, -8 },
			{ 10, 0, -26 },
			{ 10, 0, -27 },
			{ 15, 0, -27 },
			{ 15, 0, -36 },
		},
	},
	{ name = "Cross bridge", points = { { 60, 12, -25 }, { 60, 12, 25 } } },
	{
		name = "North crown ramp -> crown -> gate towers",
		points = {
			{ 67, 0, 76 },
			{ 67, 0, 80 },
			{ 67, 24, 116 },
			{ 67, 24, 120 },
			{ 80, 24, 120 },
			{ 80, 24, 0 },
			{ 80, 24, -120 },
		},
	},
	{ name = "Crown -> pump roof", points = { { 80, 24, 10 }, { 60, 24, 10 }, { 20, 24, 20 } } },
	{ name = "Crown -> observation platform", points = { { 80, 24, 130 }, { 110, 24, 130 } } },
	{
		name = "Basin along the wall (wading)",
		points = { { 104, 0.15, -145 }, { 104, 0.15, -30 }, { 104, 0.15, 30 }, { 104, 0.15, 145 } },
	},
	{ name = "Breakwater openings", points = { { 160, 0.15, -100 }, { 185, 0, -100 } } },
	{ name = "Slide under cross bridge (crouch)", crouch = true, points = { { 68, 0, -8 }, { 57, 0, -8 } } },
}

return Tidewall
