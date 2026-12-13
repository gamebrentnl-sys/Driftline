--[[
	Marker plan for Cinder Yard (Major, High loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the location's local frame (y above the pad).
	Spread: 60% inside buildings, 25% in yards, 15% on the high point and its routes.
]]

return {
	name = "Cinder Yard",
	floorZones = {
		-- Indoors: turbine hall aisles and catwalks, boiler house floors, control block.
		{ group = "indoor", x0 = -30, x1 = 58, z0 = 8, z1 = 16, y = 0 },
		{ group = "indoor", x0 = 30, x1 = 58, z0 = -16, z1 = -8, y = 0 },
		{ group = "indoor", x0 = 0, x1 = 80, z0 = -23, z1 = -19, y = 12 },
		{ group = "indoor", x0 = -35, x1 = 55, z0 = 19, z1 = 23, y = 12 },
		{ group = "indoor", x0 = 6, x1 = 50, z0 = -23, z1 = -19, y = 24 },
		{ group = "indoor", x0 = -35, x1 = 30, z0 = 19, z1 = 23, y = 24 },
		{ group = "indoor", x0 = -22, x1 = 15, z0 = 29, z1 = 36, y = 0 },
		{ group = "indoor", x0 = -22, x1 = 15, z0 = 29, z1 = 50, y = 12 },
		{ group = "indoor", x0 = -22, x1 = 15, z0 = 29, z1 = 50, y = 24 },
		{ group = "indoor", x0 = -22, x1 = 15, z0 = 29, z1 = 50, y = 36 },
		{ group = "indoor", x0 = 24, x1 = 76, z0 = -68, z1 = -38, y = 0 },
		{ group = "indoor", x0 = 48, x1 = 76, z0 = -68, z1 = -62, y = 12 },
		-- Yards: ash yard, switchyard, courtyards, between the buildings.
		{ group = "yard", x0 = 62, x1 = 178, z0 = -158, z1 = -45, y = 0 },
		{ group = "yard", x0 = -76, x1 = -14, z0 = -146, z1 = -84, y = 0 },
		{ group = "yard", x0 = 22, x1 = 78, z0 = -100, z1 = -78, y = 0 },
		{ group = "yard", x0 = -45, x1 = 15, z0 = -22, z1 = 22, y = 0 },
		{ group = "yard", x0 = 24, x1 = 100, z0 = 30, z1 = 80, y = 0 },
		{ group = "yard", x0 = -170, x1 = -92, z0 = -20, z1 = 20, y = 0 },
		-- High point and routes: boiler roof, hall roof, conveyor bridge.
		{ group = "high", x0 = -42, x1 = 12, z0 = 30, z1 = 36, y = 48 },
		{ group = "high", x0 = -42, x1 = -32, z0 = 44, z1 = 70, y = 48 },
		{ group = "high", x0 = -40, x1 = 40, z0 = -2, z1 = 3, y = 36 },
		{ group = "high", x0 = 30, x1 = 120, z0 = 34, z1 = 36, y = 36 },
	},
	-- Bins stand against inner walls, facing into the room (yaw 0 faces +Z).
	bins = {
		{ -47, 0, -8, math.pi / 2 },
		{ 87, 0, 10, -math.pi / 2 },
		{ 4, 0, 23, math.pi },
		{ -47, 0, 60, math.pi / 2 },
		{ 18, 0, 70, -math.pi / 2 },
		{ 76, 0, -66, math.pi },
		{ 86, 0, -126, 0 },
		{ -76, 0, -110, math.pi / 2 },
	},
	-- Racks: turbine hall control gallery (north catwalk 24) and the boiler house top floor.
	racks = {
		{ -30, 24.5, 21 },
		{ -42, 36.5, 56 },
	},
	beacon = { 50, 0.5, -84 }, -- control block courtyard
	console = { 52, 12.5, -66 }, -- control room, floor 2
	survey = { -45, 0.5, -90 }, -- switchyard
}
