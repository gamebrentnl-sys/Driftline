--[[
	Marker plan for Gannet Point (Medium, Mid loot). Zones are in the pad frame (y above the pad).
	Spread: 60% indoors (barracks, bunker, garage, tower floors), 25% in the yard and helipad,
	15% on roofs and the lantern deck. Beacon at the helipad edge, console and rack in the bunker.
]]

local zones = {
	-- Indoor: barracks, bunker rooms, garage, tower floors 0-2.
	{ group = "indoor", x0 = -62, x1 = -30, z0 = 32, z1 = 46, y = 0 },
	{ group = "indoor", x0 = -62, x1 = -30, z0 = -32, z1 = -18, y = 0 },
	{ group = "indoor", x0 = 31, x1 = 38, z0 = 3, z1 = 17, y = -6 },
	{ group = "indoor", x0 = 54, x1 = 62, z0 = 3, z1 = 17, y = -6 },
	{ group = "indoor", x0 = 62, x1 = 94, z0 = 42, z1 = 52, y = 0 },
	{ group = "indoor", x0 = 62, x1 = 78, z0 = 56, z1 = 78, y = 0 },
	{ group = "indoor", x0 = 82, x1 = 94, z0 = 56, z1 = 78, y = 7 },
	{ group = "indoor", x0 = 32, x1 = 48, z0 = 32, z1 = 54, y = 12 },
	{ group = "indoor", x0 = 32, x1 = 48, z0 = 32, z1 = 54, y = 24 },
	-- Yard: gates, helipad, compound lanes.
	{ group = "yard", x0 = -76, x1 = -34, z0 = -86, z1 = -54, y = 0 },
	{ group = "yard", x0 = -20, x1 = 20, z0 = -90, z1 = -64, y = 0 },
	{ group = "yard", x0 = -90, x1 = -70, z0 = -10, z1 = 10, y = 0 },
	{ group = "yard", x0 = 66, x1 = 94, z0 = -30, z1 = -10, y = 0 },
	-- High: bunker roof, barracks roofs, tower roof ring.
	{ group = "high", x0 = 30, x1 = 62, z0 = 3, z1 = 17, y = 6 },
	{ group = "high", x0 = -62, x1 = -30, z0 = 32, z1 = 46, y = 12 },
	{ group = "high", x0 = -62, x1 = -30, z0 = -32, z1 = -18, y = 12 },
	{ group = "high", x0 = 32, x1 = 48, z0 = 36, z1 = 52, y = 60 },
}

local bins = {
	{ -60, 0, 33.5, 0 },
	{ -60, 0, -19.5, math.pi },
	{ 33, -6, 4.5, 0 },
	{ 64, 0, 41.5, 0 },
	{ -80, 0, -1.2, math.pi / 2 },
}

return {
	name = "Gannet Point",
	floorZones = zones,
	bins = bins,
	racks = { { 46, -6, 3 } }, -- bunker ops room
	beacon = { -26, 0.5, -70 }, -- helipad edge
	console = { 58, -6, 5 }, -- bunker, east room
	survey = { 36, 24, 36 }, -- tower floor 3
}
