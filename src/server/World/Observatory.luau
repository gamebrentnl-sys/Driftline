--[[
	Old Observatory

	The Halden Astronomical Trust's survey-era observatory (2030s) on a rock
	plateau in the north of the arena, later taken over twice: the Meridian
	Hydraulic Authority added a concrete data annex and cut a service tunnel
	through the plateau (2050s), and a corporate uplink company bolted an
	antenna farm and a lattice mast onto the plateau (2070s). The three
	periods sit side by side: stone and copper, board-marked concrete, white
	composite. See docs/WORLD.md for the room-by-room table.

	Landmark: the copper-green dome (44 across, top ~48 above the plateau)
	with its open slit and the original brass telescope pointing out of it;
	the 50-stud lattice mast with red beacons is visible from far away.

	Local frame (origin = area centre at ground level): +X east, +Z north.
	The plateau (x -70..70, z -60..60) is 12 high: climbable from any side
	(12 < 21 climb cap), with three walkable rock ramps (west, south road,
	north) and a service tunnel straight through it at ground level
	(z -6..6) with a ramp trench up to the top (x 8..30, z 6..11).

	                      N  (north ramp)
	        mast  dishes   uplink cabin
	   west ┌────────────────────────────────────┐
	   ramp │  balcony   ( dome )   trench  annex │  cliffs
	        │══════════ service tunnel ══════════│ ──► portals at both ends
	        │  shed                               │
	        └─────────── south road ramp ────────┘
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local MapKit = require(script.Parent.Parent.MapSlice.Kit)
local WorldKit = require(script.Parent.WorldKit)

local C = WorldKit.Colors
local METAL = Enum.Material.Metal
local ROCK = Enum.Material.Basalt
local STONE = Enum.Material.Limestone
local PLASTIC = Enum.Material.SmoothPlastic

local Observatory = {}

Observatory.Name = "Old Observatory"
Observatory.Radius = 200

local TOP = 12 -- plateau height
local PX, PZ = 70, 60 -- plateau half sizes
local ROCK_COLOR = Color3.fromRGB(92, 92, 96)
local ROCK_DARK = Color3.fromRGB(72, 72, 78)
local GRASS = Color3.fromRGB(96, 112, 78)
local COPPER = Color3.fromRGB(92, 140, 120) -- weathered copper
local BRASS = C.TrustBrass
local STONE_COLOR = C.TrustStone

-- Dome (survey era).
local DX = -15 -- dome centre x
local R = 22 -- drum radius
local DRUM_H = 14
local SEGMENTS = 16

type Ctx = { origin: CFrame, structure: Instance, detail: Instance }

local function op(center: number, width: number, bottom: number, top: number): WorldKit.Opening
	return { center = center, width = width, bottom = bottom, top = top }
end

-- ─── Plateau, ramps, tunnel ─────────────────────────────────────────────────

local function buildPlateau(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local plateau = WorldKit.model(S, "Plateau")

	-- Rock mass in pieces, leaving the tunnel (z -6..6, y 0..9) and the
	-- ramp trench (x 8..30, z 6..11) open.
	box(plateau, "Rock", -PX, PX, 0, TOP, -PZ, -6, ROCK_COLOR, ROCK)
	box(plateau, "Rock", -PX, 8, 0, TOP, 6, PZ, ROCK_COLOR, ROCK)
	box(plateau, "Rock", 30, PX, 0, TOP, 6, PZ, ROCK_COLOR, ROCK)
	box(plateau, "Rock", 8, 30, 0, TOP, 11, PZ, ROCK_COLOR, ROCK)
	box(plateau, "TunnelRoof", -PX, PX, 9, TOP, -6, 6, ROCK_COLOR, ROCK)

	-- Grass on top (paint only) and a gravel path from the road to the dome.
	box(D, "Turf", -PX + 1, PX - 1, TOP, TOP + 0.05, -PZ + 1, PZ - 1, GRASS, Enum.Material.Grass).CanCollide =
		false
	box(
		D,
		"Path",
		-30,
		-20,
		TOP + 0.05,
		TOP + 0.08,
		-PZ + 1,
		-21,
		Color3.fromRGB(150, 140, 120),
		Enum.Material.Pebble
	).CanCollide =
		false
	-- Cliff texture: darker strata and fallen boulders (detail).
	for _, info in { { "S", 0, -PZ }, { "N", 0, PZ } } do
		for y = 3, TOP - 2, 4 do
			SciFiKit.decor(
				D,
				"Strata",
				Vector3.new(PX * 2, 0.8, 0.3),
				at(info[2], y, info[3] + (if info[1] == "S" then -0.1 else 0.1)),
				ROCK_DARK,
				ROCK
			)
		end
	end
	local rng = Random.new(2031)
	for _ = 1, 26 do
		local side = rng:NextInteger(1, 4)
		local along = rng:NextNumber(-1, 1)
		local x, z
		if side == 1 then
			x, z = PX + rng:NextNumber(2, 8), along * PZ
		elseif side == 2 then
			x, z = -PX - rng:NextNumber(2, 8), along * PZ
		elseif side == 3 then
			x, z = along * PX, PZ + rng:NextNumber(2, 8)
		else
			x, z = along * PX, -PZ - rng:NextNumber(2, 8)
		end
		local size = rng:NextNumber(3, 7)
		-- Keep the ramps, road and tunnel portals clear.
		local blocked = (math.abs(z) < 10 and math.abs(x) > PX)
			or (x < -PX and z > 16 and z < 60)
			or (z < -PZ and x > -44 and x < -6)
			or (z > PZ and x > 6 and x < 64)
		if not blocked then
			WorldKit.block(
				D,
				"Boulder",
				Vector3.new(size, size * 0.7, size * 0.9),
				at(x, size * 0.3, z) * CFrame.Angles(rng:NextNumber(0, 0.5), rng:NextNumber(0, math.pi), 0),
				ROCK_DARK,
				ROCK
			)
		end
	end

	-- Walkable rock ramps (wedges, 26.6 degrees): west, south road, north.
	-- A wedge's tall end is at its local +Z; its slope faces local -Z.
	for _, info in
		{
			{ "W", -PX - 12, 38, 36, "WestRamp" },
			{ "S", -25, -PZ - 12, 32, "RoadRamp" },
			{ "N", 35, PZ + 12, 50, "NorthRamp" },
		}
	do
		local wedge = Instance.new("WedgePart")
		wedge.Name = info[5]
		wedge.Anchored = true
		wedge.Size = Vector3.new(info[4], TOP, 24)
		wedge.CFrame = at(info[2], TOP / 2, info[3], info[1])
		wedge.Color = ROCK_COLOR
		wedge.Material = ROCK
		wedge.Parent = plateau
		wedge:SetAttribute("SlopeDegrees", 26.6)
	end
	-- The south ramp is the old road: paving and kerbs on it (detail).
	local roadTop = pt(-25, TOP, -PZ)
	local roadBottom = pt(-25, 0, -PZ - 24)
	local roadFrame = CFrame.lookAt((roadTop + roadBottom) / 2, roadTop)
	SciFiKit.detail(
		D,
		"Road",
		Vector3.new(14, 0.1, 26.8),
		roadFrame * CFrame.new(0, 0.06, 0),
		C.Asphalt,
		Enum.Material.Asphalt
	)
	for _, sx in { -7.5, 7.5 } do
		SciFiKit.detail(
			D,
			"Kerb",
			Vector3.new(0.8, 0.6, 26.8),
			roadFrame * CFrame.new(sx, 0.3, 0),
			STONE_COLOR,
			STONE
		)
	end
	WorldKit.sign(
		D,
		at(-35, 4, -PZ - 25, "S"),
		"HALDEN SURVEY STATION 1",
		Vector2.new(8, 1.4),
		"trust",
		"OBSERVATORY ROAD · EST. 2031"
	)

	-- Service tunnel: concrete lining, lights, cabinets, generator.
	local tunnel = WorldKit.model(D, "ServiceTunnel")
	for _, sign in { -1, 1 } do
		WorldKit.wall(
			tunnel,
			at(sign * PX, 0, 0, if sign == 1 then "E" else "W"),
			24,
			TOP,
			1.5,
			{ op(0, 12, 0, 9) },
			{ name = "Portal", jointSpacing = 4, streaks = 3 }
		)
		WorldKit.sign(
			tunnel,
			at(sign * (PX + 0.2), 10.4, 0, if sign == 1 then "E" else "W"),
			"SERVICE TUNNEL T-1",
			Vector2.new(9, 1.2),
			"authority",
			"MERIDIAN HYDRAULIC AUTHORITY · DATA RELAY"
		)
		WorldKit.wallLamp(
			tunnel,
			at(sign * (PX + 0.1), 7.5, -7.5, if sign == 1 then "E" else "W"),
			C.LampWarm,
			18
		)
	end
	box(tunnel, "TunnelFloor", -PX, PX, -0.4, 0.05, -6, 6, C.ConcreteDark, Enum.Material.Concrete).CastShadow =
		false
	for x = -PX + 8, PX - 8, 14 do
		SciFiKit.decor(
			tunnel,
			"Rib",
			Vector3.new(0.8, 9, 0.6),
			at(x, 4.5, 5.7),
			C.ConcreteLight,
			Enum.Material.Concrete
		)
		SciFiKit.decor(
			tunnel,
			"Rib",
			Vector3.new(0.8, 9, 0.6),
			at(x, 4.5, -5.7),
			C.ConcreteLight,
			Enum.Material.Concrete
		)
		SciFiKit.decor(
			tunnel,
			"RibTop",
			Vector3.new(0.8, 0.6, 12),
			at(x, 8.7, 0),
			C.ConcreteLight,
			Enum.Material.Concrete
		)
		local lamp =
			SciFiKit.glow(tunnel, "TunnelLamp", Vector3.new(0.4, 0.2, 3), at(x + 7, 8.8, 0), C.LampWarm)
		local l = SciFiKit.light(lamp, "SurfaceLight", C.LampWarm, 14, 1.1, Enum.NormalId.Bottom)
		l.Shadows = (x % 28 == 0)
	end
	SciFiKit.cables(tunnel, pt(-PX + 1, 8, -5.2), pt(PX - 1, 8, -5.2), 0.3, 3)
	SciFiKit.pipe(tunnel, { pt(-PX + 1, 1.2, -5.2), pt(PX - 1, 1.2, -5.2) }, 0.9, C.AuthorityTeal)
	WorldKit.cabinets(tunnel, at(-40, 0, 5, "S"), 3)
	WorldKit.cabinets(tunnel, at(46, 0, 5, "S"), 2)
	box(tunnel, "Generator", -14, -6, 0, 4, -5.8, -2.6, Color3.fromRGB(150, 118, 52), METAL)
	SciFiKit.vent(tunnel, at(-10, 2.2, -2.5), 1.8)
	WorldKit.screen(tunnel, at(-40, 5, 3.9), Vector2.new(4, 2.2), "RELAY · UPLINK QUEUE")
	SciFiKit.floorLine(tunnel, pt(-PX, 0.06, 0), pt(PX, 0.06, 0), 0.25, C.Safety)
	LightingZones.makeZone(tunnel, "TunnelZone", at(0, 4.5, 0), Vector3.new(PX * 2, 9, 12), "Corridor")

	-- Ramp trench from the tunnel up to the plateau top (rises east).
	WorldKit.ramp(tunnel, pt(12, 0, 8.5), pt(30, TOP, 8.5), 5, { railSides = { -1 } })
	SciFiKit.railing(tunnel, pt(8, TOP, 11.2), pt(30, TOP, 11.2))
	SciFiKit.railing(tunnel, pt(8, TOP, 5.8), pt(30, TOP, 5.8))
	SciFiKit.railing(tunnel, pt(7.8, TOP, 5.8), pt(7.8, TOP, 11.2))
	WorldKit.sign(tunnel, at(10, 9.6, 6.2, "S"), "T-1 · UP", Vector2.new(3, 0.9), "authority")
end

-- ─── Dome (survey era) ──────────────────────────────────────────────────────

local function buildDome(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local shell = WorldKit.model(S, "Dome")
	local inside = WorldKit.model(D, "DomeInterior")
	local chord = 2 * R * math.sin(math.pi / SEGMENTS)
	local function segmentFrame(k: number, radius: number, y: number): CFrame
		local theta = k * 2 * math.pi / SEGMENTS
		local p = pt(DX + radius * math.cos(theta), y, radius * math.sin(theta))
		local outward = Vector3.new(math.cos(theta), 0, math.sin(theta))
		return CFrame.lookAt(p, p + (ctx.origin.Rotation * outward))
	end

	-- Drum: 16 stone panels. Doors at k = 0 (east) and 12 (south); tall
	-- windows at 2, 6, 10, 14.
	for k = 0, SEGMENTS - 1 do
		local frame = segmentFrame(k, R - 0.75, TOP)
		local w = chord + 0.35
		local function piece(x0: number, x1: number, y0: number, y1: number)
			local p = SciFiKit.part(
				shell,
				"Drum",
				Vector3.new(x1 - x0, y1 - y0, 1.5),
				frame * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0),
				STONE_COLOR,
				STONE
			)
			p.CastShadow = true
		end
		if k == 0 or k == 12 then
			piece(-w / 2, w / 2, 10, DRUM_H)
			SciFiKit.detail(
				shell,
				"Arch",
				Vector3.new(w - 1, 0.8, 1.9),
				frame * CFrame.new(0, 9.8, 0),
				BRASS,
				METAL
			)
		elseif k % 4 == 2 then
			piece(-w / 2, w / 2, 0, 4)
			piece(-w / 2, w / 2, 11, DRUM_H)
			piece(-w / 2, -1.5, 4, 11)
			piece(1.5, w / 2, 4, 11)
			local glass = SciFiKit.detail(
				shell,
				"Window",
				Vector3.new(3, 7, 0.2),
				frame * CFrame.new(0, 7.5, 0),
				C.Glass,
				Enum.Material.Glass
			)
			glass.Transparency = 0.6
			glass.CanQuery = true
			glass.CanCollide = true
		else
			piece(-w / 2, w / 2, 0, DRUM_H)
		end
		-- Pilaster between panels, base plinth.
		SciFiKit.detail(
			shell,
			"Pilaster",
			Vector3.new(1.2, DRUM_H, 2.2),
			segmentFrame(k + 0.5, R - 0.3, TOP) * CFrame.new(0, DRUM_H / 2, 0),
			Color3.fromRGB(196, 186, 168),
			STONE
		)
		SciFiKit.decor(
			D,
			"Plinth",
			Vector3.new(w, 1.4, 0.6),
			segmentFrame(k, R + 0.3, TOP) * CFrame.new(0, 0.7, 0),
			Color3.fromRGB(140, 130, 116),
			STONE
		)
		SciFiKit.detail(
			shell,
			"Cornice",
			Vector3.new(w + 0.4, 1, 2.6),
			segmentFrame(k, R - 0.3, TOP) * CFrame.new(0, DRUM_H + 0.5, 0),
			Color3.fromRGB(196, 186, 168),
			STONE
		)
	end

	-- Dome: five rings of copper panels from the cornice to near the top.
	-- Sector k = 0 (east) is the open slit.
	local base = TOP + DRUM_H + 1
	local rings = 5
	local topAngle = math.rad(78)
	for ring = 1, rings do
		local phi0 = (ring - 1) * topAngle / rings
		local phi1 = ring * topAngle / rings
		local phi = (phi0 + phi1) / 2
		local radius = R * math.cos(phi)
		local y = base + R * math.sin(phi)
		local width = 2 * radius * math.sin(math.pi / SEGMENTS) + 0.5
		local arc = R * (phi1 - phi0) + 0.4
		for k = 0, SEGMENTS - 1 do
			if k ~= 0 then
				local theta = k * 2 * math.pi / SEGMENTS
				local normal = Vector3.new(
					math.cos(phi) * math.cos(theta),
					math.sin(phi),
					math.cos(phi) * math.sin(theta)
				)
				local p = pt(DX + radius * math.cos(theta), y, radius * math.sin(theta))
				local frame = CFrame.lookAt(p, p + ctx.origin.Rotation * normal)
				local panel =
					SciFiKit.part(shell, "DomePanel", Vector3.new(width, arc, 0.8), frame, COPPER, METAL)
				panel.CastShadow = true
				SciFiKit.decor(
					D,
					"Seam",
					Vector3.new(0.3, arc, 0.9),
					frame * CFrame.new(width / 2, 0, 0),
					Color3.fromRGB(70, 110, 96),
					METAL
				)
			end
		end
	end
	-- Cap and the slit shutter rails.
	SciFiKit.part(
		shell,
		"DomeCap",
		Vector3.new(1.2, 2 * R * math.cos(topAngle) + 1.5, 2 * R * math.cos(topAngle) + 1.5),
		at(DX, base + R * math.sin(topAngle), 0) * CFrame.Angles(0, 0, math.pi / 2),
		COPPER,
		METAL,
		Enum.PartType.Cylinder
	)
	for _, side in { -1, 1 } do
		for ring = 0, rings - 1 do
			local phi0 = ring * topAngle / rings
			local phi1 = (ring + 1) * topAngle / rings
			local function railPoint(phi: number): Vector3
				local theta = side * math.pi / SEGMENTS
				return pt(
					DX + R * math.cos(phi) * math.cos(theta),
					base + R * math.sin(phi),
					R * math.cos(phi) * math.sin(theta)
				)
			end
			SciFiKit.cylinderBetween(D, "SlitRail", railPoint(phi0), railPoint(phi1), 0.8, BRASS, METAL, true)
		end
	end
	-- Weather vane and a small beacon on the cap (added in the 2050s).
	WorldKit.beacon(D, at(DX, base + R * math.sin(topAngle) + 0.6, 0), C.Warning)

	-- Interior: floor, telescope pier and the telescope.
	box(
		inside,
		"Floor",
		DX - R + 1,
		DX + R - 1,
		TOP - 0.4,
		TOP + 0.08,
		-R + 1,
		R - 1,
		Color3.fromRGB(122, 96, 72),
		Enum.Material.WoodPlanks
	).CastShadow =
		false
	box(inside, "Pier", DX - 3, DX + 3, TOP, TOP + 7, -3, 3, STONE_COLOR, STONE)
	SciFiKit.detail(inside, "PierCap", Vector3.new(7, 0.6, 7), at(DX, TOP + 7.3, 0), BRASS, METAL)
	local mount = at(DX, TOP + 9.5, 0)
	for _, side in { -1, 1 } do
		SciFiKit.detail(
			inside,
			"Fork",
			Vector3.new(1.2, 5, 1.2),
			mount * CFrame.new(0, 0, side * 2.6),
			Color3.fromRGB(60, 64, 70),
			METAL
		)
	end
	local tubeDir = Vector3.new(math.cos(math.rad(38)), math.sin(math.rad(38)), 0)
	local tubeA = (mount * CFrame.new(-tubeDir * 9)).Position
	local tubeB = (mount * CFrame.new(tubeDir * 22)).Position
	SciFiKit.cylinderBetween(inside, "Tube", tubeA, tubeB, 4.4, Color3.fromRGB(210, 206, 196), METAL, true)
	for _, t in { 0.05, 0.35, 0.7, 0.98 } do
		local p = tubeA:Lerp(tubeB, t)
		SciFiKit.cylinderBetween(
			inside,
			"TubeBand",
			p - (tubeB - tubeA).Unit * 0.3,
			p + (tubeB - tubeA).Unit * 0.3,
			4.9,
			BRASS,
			METAL,
			"decor"
		)
	end
	SciFiKit.detail(
		inside,
		"Counterweight",
		Vector3.new(2.4, 2.4, 2.4),
		CFrame.new(tubeA) * CFrame.new(0, -1.6, 0),
		Color3.fromRGB(50, 52, 56),
		METAL
	)
	-- A tarp over the eyepiece end (abandoned), and the dome-drive fault tag.
	SciFiKit.detail(
		inside,
		"Tarp",
		Vector3.new(5, 0.2, 5),
		CFrame.new(tubeA) * CFrame.Angles(0, 0, math.rad(30)),
		Color3.fromRGB(110, 120, 90),
		Enum.Material.Fabric
	)
	WorldKit.sign(
		inside,
		at(DX + 3.2, TOP + 4, 0, "E"),
		"DOME DRIVE FAULT · DO NOT ROTATE",
		Vector2.new(4.6, 0.9),
		"hazard"
	)
	-- Brass dedication plaque by the south door.
	WorldKit.sign(
		D,
		at(DX + 6, TOP + 4.5, -R - 0.3, "S"),
		"HALDEN ASTRONOMICAL TRUST",
		Vector2.new(6, 1.2),
		"trust",
		"SURVEY STATION 1 · FIRST LIGHT 2031"
	)

	-- Gallery ring at y 20 with a ramp up on the north side.
	local galleryY = TOP + 8
	for k = 0, SEGMENTS - 1 do
		local f = segmentFrame(k, R - 3.4, galleryY)
		local w = 2 * (R - 3.4) * math.sin(math.pi / SEGMENTS) + 0.8
		local walk = SciFiKit.part(
			shell,
			"Gallery",
			Vector3.new(w, 0.6, 3.8),
			f * CFrame.new(0, -0.3, 0),
			Color3.fromRGB(110, 86, 64),
			Enum.Material.WoodPlanks
		)
		walk.CastShadow = true
		if k ~= 2 and k ~= 3 then
			local a = segmentFrame(k - 0.5, R - 5.3, galleryY).Position
			local b = segmentFrame(k + 0.5, R - 5.3, galleryY).Position
			SciFiKit.railing(inside, a, b, 3.2)
		end
		if k % 4 == 1 then
			SciFiKit.decor(inside, "Bracket", Vector3.new(0.6, 3, 3), f * CFrame.new(0, -2, 1), BRASS, METAL)
		end
	end
	WorldKit.ramp(inside, pt(DX - 6, TOP, 11), pt(DX + 6, galleryY, 11), 5, { railSides = { -1 } })
	box(
		shell,
		"GalleryLanding",
		DX + 6,
		DX + 10,
		galleryY - 0.6,
		galleryY,
		8,
		14,
		Color3.fromRGB(110, 86, 64),
		Enum.Material.WoodPlanks
	)

	-- Abandoned equipment: chart table, plate cabinets, a spectrograph crate.
	box(
		inside,
		"ChartTable",
		DX - 14,
		DX - 8,
		TOP,
		TOP + 3.2,
		-10,
		-6,
		Color3.fromRGB(96, 70, 50),
		Enum.Material.Wood
	)
	WorldKit.screen(
		inside,
		at(DX - 11, TOP + 3.4, -8) * CFrame.Angles(math.rad(-80), 0, 0),
		Vector2.new(5, 3),
		"STAR CATALOGUE · PLATE 114",
		BRASS
	)
	WorldKit.cabinets(inside, at(DX + 12, TOP, -12, "W") * CFrame.Angles(0, math.rad(-35), 0), 2)
	SciFiKit.crate(inside, at(DX + 10, TOP, -6), Vector3.new(4, 3, 3), BRASS)
	-- Warm lamps around the drum (brass sconces).
	for k = 1, SEGMENTS - 1, 4 do
		WorldKit.wallLamp(
			inside,
			segmentFrame(k, R - 1.6, TOP + 6) * CFrame.Angles(0, math.pi, 0),
			C.LampWarm,
			20
		)
	end
	LightingZones.makeZone(inside, "DomeZone", at(DX, TOP + 12, 0), Vector3.new(R * 2, 24, R * 2), "Interior")
end

-- ─── Annex, outbuilding, antenna farm, balcony ─────────────────────────────

local function buildAdditions(ctx: Ctx)
	local at, pt, box = WorldKit.helpers(ctx.origin)
	local S, D = ctx.structure, ctx.detail
	local additions = WorldKit.model(D, "Additions")

	-- Authority-era concrete data annex (two floors, standard kit ramp).
	MapKit.building(S, at(48, TOP, -4), {
		name = "DataAnnex",
		width = 28,
		depth = 26,
		floors = 2,
		wallColor = C.Concrete,
		trimColor = C.AuthorityTeal,
		roofColor = C.ConcreteDark,
		doors = { "front", "left", "back" },
	})
	WorldKit.cabinets(additions, at(54, TOP, -7, "S"), 3)
	WorldKit.cabinets(additions, at(54, TOP, 1, "N"), 3)
	WorldKit.screen(
		additions,
		at(61.3, TOP + 6, -4, "W"),
		Vector2.new(5, 3),
		"TIDE GAUGE NETWORK · 41 STATIONS"
	)
	SciFiKit.cables(additions, pt(36, TOP + 10, -6), pt(60, TOP + 10, -6), 0.5, 4)
	WorldKit.sign(
		additions,
		at(48, TOP + 9.4, -17.2, "S"),
		"MHA DATA ANNEX",
		Vector2.new(7, 1.3),
		"authority",
		"SEISMIC AND TIDE RELAY"
	)
	-- Concrete sleeve where the annex meets the old stone (repair story).
	SciFiKit.decor(
		additions,
		"Patch",
		Vector3.new(0.2, 5, 6),
		at(33.8, TOP + 6, 4),
		C.ConcreteLight,
		Enum.Material.Concrete
	)

	-- Survey-era stone storehouse (one floor, roof access).
	MapKit.building(S, at(-50, TOP, -40), {
		name = "Storehouse",
		width = 16,
		depth = 22,
		floors = 1,
		wallColor = STONE_COLOR,
		wallMaterial = Enum.Material.Cobblestone,
		trimColor = BRASS,
		roofColor = Color3.fromRGB(80, 70, 64),
		doors = { "front", "right" },
	})
	SciFiKit.crate(additions, at(-46, TOP, -44), Vector3.new(3, 2.4, 3), BRASS)
	SciFiKit.crate(additions, at(-46, TOP, -36), Vector3.new(3, 2.4, 3), STONE_COLOR)

	-- Corporate antenna farm: lattice mast, dishes, a white uplink cabin.
	local mx, mz = 58, 44
	for _, dx in { -2.5, 2.5 } do
		for _, dz in { -2.5, 2.5 } do
			box(
				S,
				"MastLeg",
				mx + dx - 0.4,
				mx + dx + 0.4,
				TOP,
				TOP + 50,
				mz + dz - 0.4,
				mz + dz + 0.4,
				Color3.fromRGB(200, 60, 50),
				METAL
			)
		end
	end
	for y = TOP + 5, TOP + 45, 10 do
		for _, info in
			{
				{ -2.5, -2.5, 2.5, -2.5 },
				{ 2.5, -2.5, 2.5, 2.5 },
				{ 2.5, 2.5, -2.5, 2.5 },
				{ -2.5, 2.5, -2.5, -2.5 },
			}
		do
			SciFiKit.cylinderBetween(
				D,
				"Brace",
				pt(mx + info[1], y, mz + info[2]),
				pt(mx + info[3], y + 10, mz + info[4]),
				0.25,
				Color3.fromRGB(220, 220, 220),
				METAL,
				"decor"
			)
		end
	end
	WorldKit.beacon(D, at(mx, TOP + 50, mz), C.Warning)
	WorldKit.beacon(D, at(mx + 2.5, TOP + 30, mz + 2.5), C.Warning)
	for _, info in { { 28, 40, 30 }, { 42, 28, 70 }, { 22, 26, -20 } } do
		local x, z = info[1], info[2]
		box(
			S,
			"DishPlinth",
			x - 2.5,
			x + 2.5,
			TOP,
			TOP + 2,
			z - 2.5,
			z + 2.5,
			C.ConcreteLight,
			Enum.Material.Concrete
		)
		SciFiKit.detail(D, "DishPost", Vector3.new(0.8, 4, 0.8), at(x, TOP + 4, z), C.Galvanized, METAL)
		SciFiKit.detail(
			D,
			"Dish",
			Vector3.new(0.8, 7, 7),
			at(x, TOP + 7, z) * CFrame.Angles(0, math.rad(info[3]), math.rad(40)),
			C.VerdanceWhite,
			PLASTIC,
			Enum.PartType.Cylinder
		)
		SciFiKit.cables(D, pt(x, TOP + 0.3, z - 2.5), pt(20, TOP + 0.3, 34), 0.1, 2)
	end
	WorldKit.container(additions, at(18, TOP, 40), C.VerdanceWhite, "UPLINK 07", false)
	WorldKit.sign(additions, at(12, TOP + 6, 35.9), "LEASED · CORVANE UPLINK", Vector2.new(6, 1), "verdance")

	-- West panoramic balcony: stone balustrade along the edge (cover).
	for _, span in { { -PZ, 18 }, { 58, PZ } } do
		box(S, "Balustrade", -PX, -PX + 1.2, TOP, TOP + 3, span[1], span[2], STONE_COLOR, STONE)
	end
	for z = -PZ + 4, 16, 8 do
		SciFiKit.decor(
			D,
			"Baluster",
			Vector3.new(1.6, 0.5, 1.6),
			at(-PX + 0.6, TOP + 3.2, z),
			Color3.fromRGB(196, 186, 168),
			STONE
		)
	end
	SciFiKit.detail(D, "ViewerPost", Vector3.new(0.5, 3.6, 0.5), at(-PX + 3, TOP + 1.8, -20), BRASS, METAL)
	SciFiKit.detail(D, "Viewer", Vector3.new(1.6, 1, 1.2), at(-PX + 3, TOP + 3.9, -20), BRASS, METAL)
	WorldKit.floodMast(additions, at(-PX + 4, TOP, 0, "E"), 10, C.LampWarm)
	WorldKit.floodMast(additions, at(PX - 4, TOP, -40, "W"), 12)
	local vane =
		WorldKit.rotor(D, at(-PX + 4, TOP + 12.5, 10) * CFrame.Angles(math.pi / 2, 0, 0), 2.6, 3, 2.2, BRASS)
	vane.Name = "Anemometer"
end

function Observatory.build(structure: Instance, detail: Instance, origin: CFrame, _streamed: Instance?)
	local s = WorldKit.model(structure, "Old Observatory")
	local d = WorldKit.model(detail, "Old Observatory")
	local ctx: Ctx = { origin = origin, structure = s, detail = d }
	buildPlateau(ctx)
	buildDome(ctx)
	buildAdditions(ctx)
	WorldKit.limitShadows(d, 36)
	WorldKit.limitShadows(s, 36)
end

Observatory.probes = {
	{ name = "Service tunnel end to end", points = { { -80, 0, 0 }, { 80, 0, 0 } } },
	{
		name = "Tunnel -> trench ramp -> plateau top",
		points = {
			{ 10, 0, 0 },
			{ 10, 0, 8.5 },
			{ 11.5, 0, 8.5 },
			{ 30, 12, 8.5 },
			{ 31.5, 12, 8.5 },
			{ 31.5, 12, 16 },
			{ 10, 12, 20 },
		},
	},
	{
		name = "South road ramp -> dome south door",
		points = {
			{ -25, 0, -90 },
			{ -25, 0, -85 },
			{ -25, 12, -60 },
			{ -25, 12, -32 },
			{ -15, 12, -28 },
			{ -15, 12, -10 },
		},
	},
	{
		name = "Dome floor around the pier",
		points = { { -15, 12, -10 }, { -21, 12, -4 }, { -21, 12, 4.5 }, { -8, 12, 4.5 }, { 12, 12, 0 } },
	},
	{
		name = "Dome east door -> annex",
		points = { { 12, 12, 0 }, { 14, 12, -8 }, { 34, 12, -24 }, { 48, 12, -24 }, { 48, 12, -12 } },
	},
	{
		name = "Dome ramp -> gallery",
		points = { { -23, 12, 11 }, { -21, 12, 11 }, { -9, 20, 11 }, { -7, 20, 11 }, { -5, 20, 13 } },
	},
	{
		name = "West ramp -> balcony",
		points = { { -98, 0, 38 }, { -94, 0, 38 }, { -70, 12, 38 }, { -64, 12, 38 }, { -64, 12, -50 } },
	},
	{
		name = "North ramp -> antenna farm",
		points = { { 35, 0, 88 }, { 35, 0, 84 }, { 35, 12, 60 }, { 35, 12, 50 }, { 0, 12, 50 } },
	},
}

return Observatory
