--[[
	Marker plan for Gale Row (Minor, Low loot). Zones are in the pad frame (y above the pad).
	Spread: 60% in the service building and turbine rooms, 25% in the blade yard and on the halt
	platform, 15% on the service roof (the high point).
]]

return {
	name = "Gale Row",
	floorZones = {
		{ group = "indoor", x0 = 32, x1 = 60, z0 = 18, z1 = 38, y = 0 },
		{ group = "indoor", x0 = 54, x1 = 60, z0 = 18, z1 = 38, y = 12 },
		{ group = "indoor", x0 = -104, x1 = -96, z0 = 54, z1 = 62, y = 0 },
		{ group = "indoor", x0 = 91, x1 = 99, z0 = 64, z1 = 72, y = 0 },
		{ group = "indoor", x0 = -114, x1 = -106, z0 = -11, z1 = -3, y = 0 },
		{ group = "yard", x0 = -10, x1 = 40, z0 = 66, z1 = 76, y = 0 },
		{ group = "yard", x0 = 60, x1 = 78, z0 = 74, z1 = 86, y = 0 },
		{ group = "yard", x0 = 30, x1 = 36, z0 = -9, z1 = -3, y = 1 },
		{ group = "high", x0 = 33, x1 = 60, z0 = 18, z1 = 28, y = 24 },
	},
	bins = {
		{ 61.2, 0, 20, math.pi / 2 },
		{ 31.2, 0, 36, -math.pi / 2 },
		{ 20, 0, 60, math.pi },
	},
	racks = {},
	beacon = { 36.5, 1.5, -8.1 }, -- rail halt platform
	survey = { 40, 24.5, 22 }, -- service roof
}
