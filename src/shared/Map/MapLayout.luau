--[[
	MapLayout

	Every fact about WHERE things are on the full battle royale map (the
	"Sallow Coast"): locations, spill-off camps, river, canal, inlet, roads,
	rail, crossings, landforms, ziplines and balloons.

	This module is plain data with no Roblox objects, so the terrain, the ring,
	the minimap, the loot system and the Lune tests all read the same numbers.
	Units: studs, LOCAL to the arena centre (MapLayout.Center). x = east,
	z = NORTH (+Z is north everywhere in Driftline), y = world height.

	The three built locations (Tidewall, Glasshouse, Old Observatory) keep the
	exact positions they always had. Spec: docs/specs/map/p0a-foundation.md.
]]

export type Point = { x: number, z: number }
export type Location = {
	name: string,
	x: number,
	z: number,
	groundY: number,
	radius: number,
	class: "Major" | "Medium" | "Minor",
	tier: "Low" | "Mid" | "High",
	pad: "Flat" | "Custom",
	padMaterial: string,
	color: { number },
	built: boolean, -- has an authored module in src/server/World
	terrainWater: boolean?, -- built, but its pad core keeps terrain water (Ferrous Quay's harbour basin)
}
export type Camp = { id: string, x: number, z: number, groundY: number, radius: number }
export type Polyline = { id: string, points: { Point }, width: number }
export type Crossing = { id: string, x: number, z: number, kind: string, width: number, deckY: number? }
export type EndZone = { x: number, z: number, kind: string, weight: number }
export type Box = { minX: number, maxX: number, minZ: number, maxZ: number, minY: number?, maxY: number? }
export type Void = { cx: number, cy: number, cz: number, sx: number, sy: number, sz: number, yaw: number }

local MapLayout = {}

-- World position of the arena centre. Must equal MatchConfig.Map.Center (a test checks it).
MapLayout.Center = { x = 0, y = 0, z = 9000 }
-- Half the playable square: MatchConfig.studs(1200) / 2.
MapLayout.Half = 1200 / 0.28 / 2

local function p(x: number, z: number): Point
	return { x = x, z = z }
end

local function line(id: string, width: number, ...: number): Polyline
	local values = { ... }
	local points = {}
	for i = 1, #values, 2 do
		table.insert(points, p(values[i], values[i + 1]))
	end
	return { id = id, points = points, width = width }
end

-- ─── Named locations (full-map section 3.2) ─────────────────────────────────
local function loc(
	name: string,
	x: number,
	z: number,
	groundY: number,
	radius: number,
	class: "Major" | "Medium" | "Minor",
	tier: "Low" | "Mid" | "High",
	pad: "Flat" | "Custom",
	padMaterial: string,
	color: { number },
	built: boolean,
	terrainWater: boolean?
): Location
	return {
		name = name,
		x = x,
		z = z,
		groundY = groundY,
		radius = radius,
		class = class,
		tier = tier,
		pad = pad,
		padMaterial = padMaterial,
		color = color,
		built = built,
		terrainWater = terrainWater,
	}
end

MapLayout.Locations = {
	loc("Tidewall", 1285.714, 964.286, 0, 200, "Major", "High", "Flat", "Concrete", { 110, 150, 120 }, true),
	loc(
		"Glasshouse",
		107.143,
		-214.286,
		0,
		190,
		"Medium",
		"Mid",
		"Flat",
		"Concrete",
		{ 150, 190, 180 },
		true
	),
	loc(
		"Old Observatory",
		-107.143,
		1392.857,
		0,
		200,
		"Medium",
		"Mid",
		"Flat",
		"Ground",
		{ 170, 150, 185 },
		true
	),
	loc("Cinder Yard", -1290, 750, 8, 220, "Major", "High", "Flat", "Asphalt", { 150, 110, 95 }, true),
	loc("Pumpline", 430, 430, 0, 170, "Medium", "Mid", "Flat", "Concrete", { 180, 160, 110 }, true, true),
	loc(
		"Ferrous Quay",
		1750,
		-650,
		2,
		220,
		"Major",
		"High",
		"Flat",
		"Concrete",
		{ 120, 130, 140 },
		true,
		true
	),
	loc(
		"Low Line Station",
		-650,
		150,
		44,
		180,
		"Medium",
		"Mid",
		"Custom",
		"Concrete",
		{ 130, 130, 150 },
		true
	),
	loc("Saltworks", -1180, -1070, 4, 200, "Medium", "Mid", "Flat", "Sand", { 196, 186, 160 }, true),
	loc("Basalt Cut", -300, -1450, 30, 220, "Major", "High", "Custom", "Basalt", { 90, 90, 96 }, true),
	loc("Relay Ridge", 1070, -1290, 20, 160, "Minor", "Low", "Custom", "Rock", { 120, 140, 170 }, true),
	loc("Highstep", -1650, -250, 20, 200, "Medium", "Mid", "Custom", "Concrete", { 190, 170, 150 }, true),
	loc("Gannet Point", 1500, 1850, 30, 170, "Medium", "Mid", "Flat", "Rock", { 160, 170, 180 }, true),
	loc("Headwater", -1150, 1750, 6, 160, "Minor", "Low", "Custom", "Concrete", { 140, 160, 150 }, false),
	loc("Copperline", 600, 1350, 12, 140, "Minor", "Low", "Flat", "Ground", { 170, 140, 110 }, false),
	loc("Gale Row", 1000, -250, 24, 150, "Minor", "Low", "Flat", "Ground", { 150, 160, 130 }, false),
}

-- ─── Spill-off camps (full-map section 3.3) ─────────────────────────────────
local function camp(id: string, x: number, z: number, groundY: number): Camp
	return { id = id, x = x, z = z, groundY = groundY, radius = 60 }
end

MapLayout.Camps = {
	camp("C1", -1550, 1150, 30),
	camp("C2", -1000, 220, 20),
	camp("C3", 1600, 1300, 6),
	camp("C4", 1700, 300, 4),
	camp("C5", 1450, -1000, 10),
	camp("C6", 450, -1650, 18),
	camp("C7", -1650, -1500, 6),
	camp("C8", -250, -650, 14),
	camp("C9", 200, 700, 6),
	camp("C10", -650, 1650, 34),
	camp("C11", 600, -700, 16),
	camp("C12", -1900, -800, 40),
}

-- ─── Water ──────────────────────────────────────────────────────────────────
-- Full-map section 4. The river enters at the north edge and runs south-east
-- into Pumpline, where it becomes the canal that ends at Tidewall's culvert.
MapLayout.River = line("River", 50, -1050, 2143, -1100, 1750, -850, 1150, -450, 800, 100, 650, 430, 430)
MapLayout.Canal = line("Canal", 36, 430, 430, 800, 700, 1080, 1180)
-- Inlet: tidal water cut into the east coast just east of Tidewall's breakwater.
MapLayout.Inlet = { minX = 1462, maxX = 2143, minZ = 760, maxZ = 1170 } :: Box
-- Ferrous Quay basin: shallow harbour water (quay walls come with the Ferrous Quay package).
MapLayout.Basin = { minX = 1880, maxX = 2143, minZ = -880, maxZ = -420 } :: Box
-- River channel width by north-south position (linear between entries, z falling):
-- 40 in the gorge below the dam, 50 in the middle, 60 below the road bridge B2.
MapLayout.RiverWidth = {
	{ z = 1600, width = 40 },
	{ z = 1400, width = 50 },
	{ z = 1150, width = 50 },
	{ z = 1000, width = 60 },
}
-- Canal access ramps (12 wide, 30 degrees): anchor on the centre line, side +1 / -1 (left / right of
-- the flow direction). Placed beside the footbridge B5 and the road bridge B6.
MapLayout.CanalRamps = {
	{ id = "RampB5", x = 560, z = 523, side = 1 },
	{ id = "RampB6", x = 960, z = 975, side = -1 },
}

-- ─── Roads (full-map section 5.1; checked on 2026-12-13 by the spec writer) ─
MapLayout.Roads = {
	-- R1 differs from the spec in one place: the spec's waypoint (1010, 1060) put the road within 11
	-- studs of the canal end for 150 studs. It now loops around the canal's north end and crosses on B6.
	line(
		"R1",
		20,
		1500,
		1700,
		1400,
		1350,
		1150,
		1260,
		1080,
		1230,
		1000,
		1160,
		1000,
		1043,
		980,
		800,
		1050,
		600,
		1400,
		450,
		1700,
		300,
		1680,
		-350,
		1650,
		-900,
		1300,
		-1150
	),
	line(
		"R2",
		20,
		-1600,
		-100,
		-1150,
		60,
		-850,
		120,
		-650,
		220,
		-420,
		120,
		-120,
		-80,
		300,
		-180,
		800,
		-260,
		1100,
		-380,
		1450,
		-560,
		1650,
		-620
	),
	line(
		"R3",
		20,
		-1180,
		900,
		-760,
		1071,
		-400,
		1250,
		-140,
		1180,
		300,
		1300,
		600,
		1300,
		900,
		1250,
		1150,
		1260
	),
	-- R4 starts at (-1010, -1230), not the spec's (-1100, -1200), which lies inside Saltworks's flat core.
	-- R4's last leg is the Relay Ridge service road (P7, the spec's R4b): instead of ending at the hill
	-- foot (1000, -1330), which lies half way up the hill, it spirals clockwise up to the summit
	-- plateau, ending on the plateau at (1045, -1335). A separate polyline could not share a height profile with R4.
	line(
		"R4",
		20,
		-1010,
		-1230,
		-650,
		-1300,
		-150,
		-1250,
		450,
		-1550,
		850,
		-1400,
		840,
		-1285,
		884,
		-1186,
		963,
		-1125,
		1054,
		-1110,
		1134,
		-1139,
		1184,
		-1196,
		1199,
		-1264,
		1180,
		-1322,
		1141,
		-1359,
		1095,
		-1368,
		1059,
		-1355,
		1045,
		-1335
	),
	-- R5 gets one extra vertex (410, 368) so its last leg before Pumpline's bridge B4 runs nearly
	-- straight at the crossing instead of bending 30 degrees on the deck.
	line("R5", 20, 150, 0, 330, 280, 410, 368, 430, 430, 450, 650, 500, 1000, 600, 1250),
	-- R6 starts at (-1020, 1700), not the spec's (-1060, 1700), which lies inside the river channel.
	line("R6", 20, -1020, 1700, -900, 1550, -650, 1650, -350, 1450, -250, 1400),
}

-- Freight rail line (full-map section 5.3). The rail package (P0-E) builds it.
MapLayout.Rail = line(
	"Rail",
	14,
	-2143,
	300,
	-1500,
	100,
	-1000,
	160,
	-650,
	150,
	100,
	250,
	430,
	430,
	1000,
	-250,
	-- Ends where the deck comes down to grade inside Ferrous Quay's yard (local (-200, 107)); the
	-- quay's own sidings and buffer stops continue from there (World/FerrousQuay.luau).
	1550,
	-543
)

-- ─── Crossings (full-map section 5.2) ───────────────────────────────────────
local function cross(id: string, x: number, z: number, kind: string, width: number, deckY: number?): Crossing
	return { id = id, x = x, z = z, kind = kind, width = width, deckY = deckY }
end

MapLayout.Crossings = {
	cross("B1", -1100, 1760, "River", 16),
	cross("B2", -760, 1071, "River", 24),
	cross("B3", -320, 765, "River", 10, 14),
	cross("B4", 430, 430, "RiverCanal", 24),
	cross("B5", 640, 583, "Canal", 8),
	cross("B6", 1000, 1043, "Canal", 24),
	cross("T1", -650, 150, "ShelfTunnel", 40),
	cross("X1", -490, -354, "ShelfCut", 24),
	cross("X2", -860, 500, "ShelfPath", 12),
}

-- ─── Landforms (spec section 5.2; MapHeight turns these into height) ────────
MapLayout.Landforms = {
	-- Boundary ridges: `start` is the local coordinate where the rise begins.
	WestUplands = { side = "W", start = -1850 },
	NorthRidge = {
		side = "N",
		start = 1950,
		gapMinX = -1240,
		gapMaxX = -960,
		gorgeFloor = 6,
		gorgeFloorHalf = 25,
	},
	SouthHills = { side = "S", start = -1900, topY = 120, topNoise = 8 },
	-- East beach: height ramps from beachStart to the edge.
	EastBeach = { start = 1850, startY = 4, edgeX = 2143, edgeY = -2, duneAmp = 6, duneEnd = 2050 },
	-- The Shelf: a ridge between points A and B.
	Shelf = {
		ax = -400,
		az = -560,
		bx = -950,
		bz = 700,
		crest = 60,
		halfWidth = 60,
		flank = 34,
		taper = 200,
		saddleX = -650,
		saddleZ = 150,
		saddleRadius = 150,
		saddleCrest = 44,
	},
	RelayHill = { x = 1070, z = -1290, plateauR = 70, plateauY = 110, slope = 30, bands = { 50, 85 } },
	Terraces = { x = -1650, z = -250, levels = { 20, 38, 56, 74, 92 }, face = 18, depth = 70, length = 360 },
	BasaltPit = {
		x = -300,
		z = -1450,
		rimY = 30,
		rimR = 260,
		floorY = -30,
		floorR = 110,
		benchHeight = 15,
		benchWidth = 25,
		-- Haul road: a spiral cut from the rim bench (south-east) down to the pit floor, clockwise.
		road = { startAngle = -math.pi / 4, span = 2.6, startR = 246, endR = 108, width = 16 },
	},
	GalePlateau = { x = 1000, z = -250, topR = 300, minY = 24, maxY = 34, slope = 20 },
	GannetHead = { x = 1500, z = 1850, plateauR = 220, plateauY = 30, seaX = 1650, cliff = 55 },
	CinderBench = { x = -1290, z = 750, r = 260, y = 8 },
	-- Low Line Station: a flat saddle over the hall (plateau y 44 inside the rectangle), 30 degree skirts.
	StationMound = { x0 = -785, x1 = -535, z0 = 75, z1 = 225, y = 44, blend = 40, skirt = 30 },
}

-- Walls and tunnels cut out of the terrain later (P4, P6, P7, P9). Oriented boxes.
MapLayout.TerrainVoids = {} :: { Void }

-- Low Line Station (P4): boxes in the station's local frame (x east, z north, y above the saddle at
-- 44), cut out of the terrain; src/server/World/LowLineStation.luau builds the rooms inside them.
do
	local function void(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number)
		table.insert(MapLayout.TerrainVoids, {
			cx = -650 + (x0 + x1) / 2,
			cy = 44 + (y0 + y1) / 2,
			cz = 150 + (z0 + z1) / 2,
			sx = x1 - x0,
			sy = y1 - y0,
			sz = z1 - z0,
			yaw = 0,
		})
	end
	void(-94.5, 94.5, -44, -13, -24, 24) -- platform hall and concourse
	void(90, 152, -44, -17, -24, 24) -- east bore
	void(-152, -90, -44, -17, -24, 24) -- west bore
	void(150, 192, -44, 40, -25, 25) -- east portal trench
	void(-226, -150, -44, 40, -25, 25) -- west portal trench
	void(-31, -15, -45, 6, 21, 47) -- stair shaft west
	void(15, 31, -45, 6, 21, 47) -- stair shaft east
	void(96, 104, -23, 6, -18, -10) -- vent shaft
end

-- Basalt Cut blasting magazine (P6): a bunker dug into the rim bench at 160 degrees.
do
	local a = math.rad(160)
	local yaw = math.pi / 2 - a
	local fz = -0.25 -- centre of the box along the frame's z axis (radial)
	local cx = 244 * math.cos(a) + fz * math.sin(yaw)
	local cz = 244 * math.sin(a) + fz * math.cos(yaw)
	table.insert(MapLayout.TerrainVoids, {
		cx = -300 + cx,
		cy = 27,
		cz = -1450 + cz,
		sx = 16,
		sy = 14,
		sz = 29.5,
		yaw = yaw,
	})
end
-- Gannet Point command bunker (P9): half buried, pad centre (1500,1850) at y 30, floor -6.
do
	local function bunkerVoid(x0: number, x1: number, z0: number, z1: number)
		table.insert(MapLayout.TerrainVoids, {
			cx = 1500 + (x0 + x1) / 2,
			cy = 30 + (-6.8 + 1.5) / 2,
			cz = 1850 + (z0 + z1) / 2,
			sx = x1 - x0,
			sy = 8.3,
			sz = z1 - z0,
			yaw = 0,
		})
	end
	bunkerVoid(28, 64, 0, 20) -- rooms
	bunkerVoid(10.5, 28, 6.7, 13.3) -- west ramp
	bunkerVoid(64, 81.5, 6.7, 13.3) -- east ramp
end
-- Relay Ridge operations bunker (P7): lower floor dug into the summit plateau (pad y 20, summit 110).
table.insert(MapLayout.TerrainVoids, {
	cx = 1070 + 10,
	cy = 20 + 84.7,
	cz = -1290 - 19,
	sx = 44,
	sy = 14.5,
	sz = 30,
	yaw = 0,
})
-- Filled by the ring package (P0-C).
-- Final-circle candidates (docs/specs/map/p0c-ring-endzones.md section 4), numbered 1-36 in this order.
MapLayout.EndZones = {
	{ x = -560, z = -260, kind = "Ridge", weight = 1 },
	{ x = -790, z = 330, kind = "Ridge", weight = 1 },
	{ x = -910, z = 600, kind = "Ridge", weight = 1 },
	{ x = 1160, z = -1210, kind = "Ridge", weight = 1 },
	{ x = 1120, z = -90, kind = "Ridge", weight = 1 },
	{ x = 850, z = -440, kind = "Ridge", weight = 1 },
	{ x = 1330, z = 1690, kind = "Ridge", weight = 1 },
	{ x = -900, z = -700, kind = "Field", weight = 1 },
	{ x = -1400, z = 300, kind = "Field", weight = 1 },
	{ x = -480, z = 1320, kind = "Field", weight = 1 },
	{ x = 320, z = -700, kind = "Field", weight = 1 },
	{ x = 700, z = -1000, kind = "Field", weight = 1 },
	{ x = 0, z = -1000, kind = "Field", weight = 1 },
	{ x = -1650, z = 1100, kind = "Field", weight = 1 },
	{ x = 200, z = 1700, kind = "Field", weight = 1 },
	{ x = 900, z = 1700, kind = "Field", weight = 1 },
	{ x = 1300, z = 250, kind = "Field", weight = 1 },
	{ x = 1450, z = -1500, kind = "Field", weight = 1 },
	{ x = -1700, z = -1550, kind = "Field", weight = 1 },
	{ x = -1000, z = -450, kind = "Field", weight = 1 },
	{ x = -300, z = 550, kind = "Field", weight = 1 },
	{ x = 650, z = -1650, kind = "Field", weight = 1 },
	{ x = 600, z = 820, kind = "Canal", weight = 1 },
	{ x = 920, z = 560, kind = "Canal", weight = 1 },
	{ x = 150, z = 820, kind = "Canal", weight = 1 },
	{ x = -230, z = -1500, kind = "Quarry", weight = 0.5 },
	{ x = 1930, z = -100, kind = "Coast", weight = 1 },
	{ x = 1950, z = 1450, kind = "Coast", weight = 1 },
	{ x = 1880, z = -1250, kind = "Coast", weight = 1 },
	{ x = -1200, z = 640, kind = "Compound", weight = 0.7 },
	{ x = -1050, z = -1160, kind = "Compound", weight = 0.7 },
	{ x = 1640, z = -760, kind = "Compound", weight = 0.7 },
	{ x = 1250, z = 830, kind = "Compound", weight = 0.7 },
	{ x = -1760, z = -250, kind = "Compound", weight = 0.7 },
	{ x = -600, z = 260, kind = "Compound", weight = 0.7 },
	{ x = 760, z = 1480, kind = "Compound", weight = 0.7 },
} :: { EndZone }
-- Out-of-bounds volumes (local studs; minY / maxY in local height). Standing in one starts a 15 s countdown.
MapLayout.OutOfBounds = {
	{ minX = -3500, maxX = -1950, minZ = -3500, maxZ = 3500, minY = 120, maxY = 2000 }, -- west uplands above the cliff line
	{ minX = -3500, maxX = -1240, minZ = 2000, maxZ = 3500, minY = 120, maxY = 2000 }, -- north ridge, west of the gorge
	{ minX = -960, maxX = 3500, minZ = 2000, maxZ = 3500, minY = 120, maxY = 2000 }, -- north ridge, east of the gorge
	{ minX = 2143, maxX = 3500, minZ = -3500, maxZ = 3500 }, -- the sea and everything east of the beach
	{ minX = -3500, maxX = 3500, minZ = -3500, maxZ = -2143 }, -- south of the square
	{ minX = -3500, maxX = 3500, minZ = 2143, maxZ = 3500 }, -- north of the square
	{ minX = -3500, maxX = -2143, minZ = -3500, maxZ = 3500 }, -- west of the square
	{ minX = -3500, maxX = 3500, minZ = -3500, maxZ = 3500, minY = 260, maxY = 5000 }, -- above the ceiling
} :: { Box }
-- Boxes are tested with `MapLayout.insideBox`.
function MapLayout.insideBox(box: Box, x: number, y: number, z: number): boolean
	return x >= box.minX
		and x <= box.maxX
		and z >= box.minZ
		and z <= box.maxZ
		and (box.minY == nil or y >= box.minY)
		and (box.maxY == nil or y <= box.maxY)
end

-- ─── Ziplines and balloons (full-map sections 5.4 and 5.5; P0-B builds them) ─
MapLayout.Ziplines = {
	{ id = "Z1", from = { x = 1040, y = 122, z = -1260 }, to = { x = 980, y = 30, z = -430 } },
	{ id = "Z2", from = { x = -90, y = 50, z = 1420 }, to = { x = 560, y = 82, z = 1330 } },
	{ id = "Z3", from = { x = 650, y = 82, z = 1380 }, to = { x = 1180, y = 20, z = 1110 } },
	{ id = "Z4", from = { x = -1760, y = 120, z = -200 }, to = { x = -1290, y = 16, z = 560 } },
	{ id = "Z5", from = { x = -280, y = 70, z = -1400 }, to = { x = -250, y = 22, z = -650 } },
	{ id = "Z6", from = { x = 1840, y = 95, z = -560 }, to = { x = 1690, y = 14, z = 300 } },
}
MapLayout.Balloons = {
	{ id = "U1", x = -1400, z = 1350, groundY = 30 },
	{ id = "U2", x = -540, z = -200, groundY = 58 },
	{ id = "U3", x = 800, z = 1000, groundY = 12 },
	{ id = "U4", x = 1300, z = -800, groundY = 20 },
	{ id = "U5", x = -900, z = -1300, groundY = 10 },
	{ id = "U6", x = 250, z = 300, groundY = 4 },
}

-- ─── Helpers ────────────────────────────────────────────────────────────────

function MapLayout.location(name: string): Location?
	for _, location in MapLayout.Locations do
		if location.name == name then
			return location
		end
	end
	return nil
end

function MapLayout.crossing(id: string): Crossing?
	for _, crossing in MapLayout.Crossings do
		if crossing.id == id then
			return crossing
		end
	end
	return nil
end

-- Local studs to a world Vector3. The only function here that touches a Roblox
-- datatype; under Lune (no global Vector3) it returns nil instead of erroring.
function MapLayout.toWorld(x: number, y: number, z: number): Vector3?
	local ok, result = pcall(function()
		return (Vector3 :: any).new(x + MapLayout.Center.x, y + MapLayout.Center.y, z + MapLayout.Center.z)
	end)
	if ok then
		return result
	end
	return nil
end

-- True when (x, z) lies in a terrain void that opens through the ground at height `ground`
-- (portal trenches, shafts): nothing may stand on the terrain there.
function MapLayout.inOpenVoid(x: number, z: number, ground: number, margin: number?): boolean
	local m = margin or 0
	for _, void in MapLayout.TerrainVoids do
		if
			void.cy + void.sy / 2 >= ground
			and math.abs(x - void.cx) <= void.sx / 2 + m
			and math.abs(z - void.cz) <= void.sz / 2 + m
		then
			return true
		end
	end
	return false
end

return MapLayout
