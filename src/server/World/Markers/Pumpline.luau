--[[
	Marker plan for Pumpline (Medium, Mid loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the location's local frame (y above the pad).
	Spread: 60% inside buildings, 25% in yards on or beside cover, 15% at the high point and
	its routes. Gantry zones are 4-6 stud squares inside the rotated houses and deck (canal
	frame -> pad frame: X = x cos + z sin, Z = -x sin + z cos, yaw 53.9 degrees).
]]

return {
	name = "Pumpline",
	floorZones = {
		-- Indoors: pump house (ground lanes and the control gallery), both offices, screen house,
		-- valve shed and the two winch house floors.
		{ group = "indoor", x0 = 74, x1 = 134, z0 = -21, z1 = -14, y = 0 },
		{ group = "indoor", x0 = 94, x1 = 132, z0 = -41, z1 = -35, y = 0 },
		{ group = "indoor", x0 = 74, x1 = 118, z0 = -11.5, z1 = -9, y = 12 },
		{ group = "indoor", x0 = -48, x1 = -31, z0 = 106, z1 = 110.2, y = 0 },
		{ group = "indoor", x0 = 38, x1 = 56, z0 = 106, z1 = 110.2, y = 0 },
		{ group = "indoor", x0 = -136.8, x1 = -131.8, z0 = 8.8, z1 = 13.8, y = 0 },
		{ group = "indoor", x0 = -90, x1 = -79, z0 = -20, z1 = -10, y = 0 },
		{ group = "indoor", x0 = 98.6, x1 = 102.6, z0 = 46.7, z1 = 50.7, y = 30 },
		{ group = "indoor", x0 = 75.1, x1 = 79.1, z0 = 79, z1 = 83, y = 30 },
		-- Yards: pump yard, pipe yard, the canal's right bank and the north road verge.
		{ group = "yard", x0 = 96, x1 = 104, z0 = -58, z1 = -50, y = 0 },
		{ group = "yard", x0 = 118, x1 = 130, z0 = -52, z1 = -47.5, y = 0 },
		{ group = "yard", x0 = 74, x1 = 86, z0 = 14, z1 = 24, y = 0 },
		{ group = "yard", x0 = -20, x1 = -6, z0 = 130, z1 = 148, y = 0 },
		-- High point and routes: gantry deck (30) and house roofs (42), pump house roof (24),
		-- office roofs (12).
		{ group = "high", x0 = 84.9, x1 = 92.9, z0 = 60.8, z1 = 68.8, y = 30 },
		{ group = "high", x0 = 98.1, x1 = 102.1, z0 = 38.9, z1 = 42.9, y = 42 },
		{ group = "high", x0 = 67.5, x1 = 71.5, z0 = 80.9, z1 = 84.9, y = 42 },
		{ group = "high", x0 = 104, x1 = 124, z0 = -40, z1 = -34, y = 24 },
		{ group = "high", x0 = -46, x1 = -34, z0 = 104, z1 = 112, y = 12 },
	},
	-- Bins against inner walls, facing into the room.
	bins = {
		{ 140, 0, -18, -math.pi / 2 },
		{ -30.5, 0, 106, -math.pi / 2 },
		{ 36, 0, 106, math.pi / 2 },
		{ -137.6, 0, 2.8, math.pi / 2 },
		{ -78, 0, -18, -math.pi / 2 },
		{ 130, 0, -43, 0 },
	},
	-- Rack: the south winch house, on the landing at the head of the stair tower.
	racks = {
		{ 108.3, 30.5, 54.3 },
	},
	beacon = { 52, 0.5, 108 }, -- east lock-keeper office
	survey = { 110, 12.5, -9.5 }, -- pump house control gallery
}
