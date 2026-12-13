--[[
	Marker plan for Saltworks (Medium, Mid loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the pad frame (y above the pad). Spread: 60% inside
	the hall, office and warehouse, 25% around the pools, tanks and silo feet, 15% at the high point
	(silo 2 top and the catwalk bridge) and the roofs.
]]

return {
	name = "Saltworks",
	floorZones = {
		-- Hall: both floors; office; warehouse floor, mezzanine.
		{ group = "indoor", x0 = -35, x1 = 15, z0 = -28, z1 = -12, y = 0 },
		{ group = "indoor", x0 = -28, x1 = -16, z0 = 4, z1 = 14, y = 0 },
		{ group = "indoor", x0 = -68, x1 = -24, z0 = -14, z1 = 12, y = 12 },
		{ group = "indoor", x0 = -140, x1 = -130, z0 = -46, z1 = -36, y = 0 },
		{ group = "indoor", x0 = -108, x1 = -96, z0 = -104, z1 = -93, y = 0 },
		{ group = "indoor", x0 = -148, x1 = -127, z0 = -118, z1 = -94, y = 8 },
		{ group = "indoor", x0 = -148, x1 = -138, z0 = -92, z1 = -84, y = 0 },
		-- Pools, brine tanks and the silo feet.
		{ group = "yard", x0 = 82, x1 = 100, z0 = -96, z1 = -72, y = 0 },
		{ group = "yard", x0 = 148, x1 = 166, z0 = -62, z1 = -40, y = 0 },
		{ group = "yard", x0 = 106.5, x1 = 109.5, z0 = -98, z1 = -38, y = 0 },
		{ group = "yard", x0 = 50, x1 = 58, z0 = -60, z1 = -50, y = 0 },
		{ group = "yard", x0 = -50, x1 = -40, z0 = 30, z1 = 42, y = 0 },
		{ group = "yard", x0 = -12, x1 = -4, z0 = 30, z1 = 42, y = 0 },
		-- High point and routes: silo 2 top (30), the catwalk bridge (18), hall roof (24), office roof (10).
		{ group = "high", x0 = -20, x1 = -10, z0 = 54, z1 = 66, y = 30 },
		{ group = "high", x0 = -33, x1 = -27, z0 = 58.6, z1 = 61.4, y = 18 },
		{ group = "high", x0 = -66, x1 = -30, z0 = -25, z1 = 8, y = 24 },
		{ group = "high", x0 = -148, x1 = -134, z0 = -46, z1 = -34, y = 10 },
	},
	bins = {
		{ -24, 0, 13.6, math.pi },
		{ 18.6, 0, -14, -math.pi / 2 },
		{ -148.6, 0, -40, math.pi / 2 },
		{ -148.6, 0, -88, math.pi / 2 },
		{ -100, 0, -118.6, 0 },
	},
	racks = { { -64, 12, 8 } }, -- hall upper floor
	beacon = { -134, 0.5, -36 }, -- office
	console = { -132, 0.5, -44 }, -- office
	survey = { -45, 18.5, 69.5 }, -- silo 1 catwalk
}
