--[[
	Marker plan for Ferrous Quay (Major, High loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the location's local frame (y above the pad).
	Spread: 60% inside buildings, 25% in yards on or beside cover, 15% on the crane houses.
]]

return {
	name = "Ferrous Quay",
	floorZones = {
		-- Indoors: terminal office floors, bonded warehouse floors, crane houses and decks.
		{ group = "indoor", x0 = -122, x1 = -106, z0 = 124, z1 = 152, y = 0 },
		{ group = "indoor", x0 = -122, x1 = -106, z0 = 124, z1 = 152, y = 12 },
		{ group = "indoor", x0 = -122, x1 = -106, z0 = 124, z1 = 152, y = 24 },
		{ group = "indoor", x0 = -90, x1 = -30, z0 = -184, z1 = -162, y = 0 },
		{ group = "indoor", x0 = -90, x1 = -30, z0 = -186, z1 = -160, y = 12 },
		{ group = "indoor", x0 = -56, x1 = -26, z0 = -185, z1 = -170, y = 0 },
		{ group = "indoor", x0 = 96, x1 = 126, z0 = 78, z1 = 102, y = 40 },
		{ group = "indoor", x0 = 96, x1 = 126, z0 = -92, z1 = -68, y = 40 },
		-- Yards: container lanes, quay apron, sidings, gate house.
		{ group = "yard", x0 = -20, x1 = 20, z0 = -80, z1 = -40, y = 0 },
		{ group = "yard", x0 = -30, x1 = 20, z0 = 40, z1 = 82, y = 0 },
		{ group = "yard", x0 = -60, x1 = -2, z0 = -150, z1 = -126, y = 0 },
		{ group = "yard", x0 = 98, x1 = 128, z0 = -60, z1 = 70, y = 0 },
		{ group = "yard", x0 = -190, x1 = -120, z0 = 90, z1 = 118, y = 0 },
		{ group = "yard", x0 = -130, x1 = -64, z0 = 12, z1 = 44, y = 0 },
		{ group = "yard", x0 = 28, x1 = 60, z0 = -120, z1 = -60, y = 0 },
		-- High point and routes: machinery house roofs (75) and the crane decks.
		{ group = "high", x0 = 96, x1 = 106, z0 = 82, z1 = 98, y = 75 },
		{ group = "high", x0 = 96, x1 = 106, z0 = -88, z1 = -72, y = 75 },
		{ group = "high", x0 = 100, x1 = 124, z0 = 80, z1 = 100, y = 40 },
	},
	-- Bins against inner walls, facing into the room.
	bins = {
		{ -147, 0, 130, math.pi / 2 },
		{ -105, 0, 146, -math.pi / 2 },
		{ -97, 0, -170, math.pi / 2 },
		{ -23, 0, -170, -math.pi / 2 },
		{ -95, 12, -160, math.pi / 2 },
		{ -105, 0, 28, 0 },
		{ 94, 0, 74, math.pi / 2 },
		{ 122, 0, -90, -math.pi / 2 },
	},
	-- Racks: terminal office top floor and crane 1's machinery house.
	racks = {
		{ -112, 24.5, 150 },
		{ 98, 66.5, 100 },
	},
	vault = { -64, 12.5, -178 }, -- customs cage
	beacon = { -96, 0.5, 40 }, -- gate house
	console = { -130, 24.5, 148 }, -- terminal office
	survey = { -50, 24.5, -166 }, -- warehouse roof
}
