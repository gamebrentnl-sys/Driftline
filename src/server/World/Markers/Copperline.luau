--[[
	Marker plan for Copperline (Minor, Low loot). Zones are in the pad frame (y above the pad).
	Spread: 60% in the control building and between the transformers, 25% in the spool yard,
	15% on the control roof and the pylon 1 and 3 platforms (the high points).
]]

return {
	name = "Copperline",
	floorZones = {
		{ group = "indoor", x0 = 64, x1 = 90, z0 = -30, z1 = -14, y = 0 },
		{ group = "indoor", x0 = 64, x1 = 74, z0 = -30, z1 = -22, y = 0 },
		{ group = "indoor", x0 = -122, x1 = -104, z0 = -2, z1 = 12, y = 0 },
		{ group = "indoor", x0 = -80, x1 = -60, z0 = 14, z1 = 32, y = 0 },
		{ group = "yard", x0 = -22, x1 = -8, z0 = 78, z1 = 94, y = 0 },
		{ group = "yard", x0 = 20, x1 = 44, z0 = 90, z1 = 106, y = 0 },
		{ group = "yard", x0 = 40, x1 = 52, z0 = 62, z1 = 74, y = 0 },
		{ group = "high", x0 = 64, x1 = 90, z0 = -28, z1 = -14, y = 12 },
		{ group = "high", x0 = -43, x1 = -37, z0 = -23, z1 = -17, y = 70 },
		{ group = "high", x0 = 47, x1 = 53, z0 = 27, z1 = 33, y = 70 },
	},
	bins = {
		{ 91.2, 0, -26, -math.pi / 2 },
		{ -123.2, 0, -20, math.pi / 2 },
		{ 20, 0, 108, math.pi },
	},
	racks = {},
	beacon = { 0, 0.5, 90 }, -- spool yard
}
