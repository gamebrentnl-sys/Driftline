--[[
	Marker plan for Relay Ridge (Minor, Low loot). Zones are in the pad frame (y above the pad;
	the summit plateau is at 90). Spread: 60% in the bunker and the generator shed, 25% on the
	plateau yard, 15% on the roof and the mast platform (the high point).
]]

return {
	name = "Relay Ridge",
	floorZones = {
		{ group = "indoor", x0 = -10, x1 = 28, z0 = -31, z1 = -20, y = 90 },
		{ group = "indoor", x0 = -10, x1 = 6, z0 = -14, z1 = -6, y = 90 },
		{ group = "indoor", x0 = -10, x1 = 30, z0 = -32, z1 = -6, y = 78 },
		{ group = "indoor", x0 = 48, x1 = 56, z0 = -6, z1 = 6, y = 90 },
		{ group = "yard", x0 = 18, x1 = 50, z0 = 12, z1 = 40, y = 90 },
		{ group = "yard", x0 = -36, x1 = -14, z0 = -60, z1 = -44, y = 90 },
		{ group = "high", x0 = -10, x1 = 6, z0 = -30, z1 = -8, y = 102 },
		{ group = "high", x0 = -38, x1 = -4, z0 = 16, z1 = 40, y = 102 },
	},
	bins = {
		{ -10.2, 90, -29, math.pi / 2 },
		{ 29, 90, -8, math.pi },
		{ 46.6, 90, 5, math.pi / 2 },
	},
	racks = {},
	beacon = { 30, 90.5, 26 }, -- plateau, antenna farm side
	survey = { 26, 78.5, -9 }, -- bunker lower floor
}
