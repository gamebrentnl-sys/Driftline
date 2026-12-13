--[[
	Marker plan for Low Line Station (Medium, Mid loot). Counts come from MarkerPlan (full-map 7.1);
	positions are hand-picked walkable zones in the station's local frame (y above the saddle).
	The marker contract splits floor loot 60 / 25 / 15: "indoor" is everything underground (hall,
	platform, concourse, shafts, bores, tower interior), "yard" the saddle and the vent shaft head,
	"high" the vent tower balcony and canopy roof.
]]

return {
	name = "Low Line Station",
	floorZones = {
		-- Underground: platform, tracks, concourse strips, shaft landings, bores, tower floors.
		{ group = "indoor", x0 = 60, x1 = 82, z0 = -4, z1 = 4, y = -39 },
		{ group = "indoor", x0 = -82, x1 = -60, z0 = -4, z1 = 4, y = -39 },
		{ group = "indoor", x0 = -30, x1 = 30, z0 = -4.5, z1 = 4.5, y = -39 },
		{ group = "indoor", x0 = 60, x1 = 86, z0 = -17, z1 = -5, y = -40 },
		{ group = "indoor", x0 = -86, x1 = -60, z0 = -17, z1 = -5, y = -40 },
		{ group = "indoor", x0 = -60, x1 = -4, z0 = -17, z1 = -9, y = -40 },
		{ group = "indoor", x0 = -2, x1 = 14, z0 = 8, z1 = 17, y = -28 },
		{ group = "indoor", x0 = -36, x1 = -20, z0 = 8, z1 = 18, y = -28 },
		{ group = "indoor", x0 = 20, x1 = 36, z0 = 8, z1 = 18, y = -28 },
		{ group = "indoor", x0 = -32, x1 = 32, z0 = -18, z1 = -8, y = -28 },
		{ group = "indoor", x0 = 108, x1 = 148, z0 = -17, z1 = -5, y = -40 },
		{ group = "indoor", x0 = -148, x1 = -108, z0 = 5, z1 = 17, y = -40 },
		{ group = "indoor", x0 = 100, x1 = 140, z0 = 5, z1 = 9, y = -40 },
		{ group = "indoor", x0 = 24, x1 = 29, z0 = 27, z1 = 40, y = -18.6 },
		{ group = "indoor", x0 = -29, x1 = -24, z0 = 27, z1 = 40, y = -18.6 },
		{ group = "indoor", x0 = -62, x1 = -55, z0 = -54, z1 = -37, y = 10 },
		-- Saddle: under the canopy, by the kiosk and around the vent shaft head.
		{ group = "yard", x0 = -12, x1 = 12, z0 = 40, z1 = 46, y = 0 },
		{ group = "yard", x0 = -12, x1 = 12, z0 = 14, z1 = 26, y = 0 },
		{ group = "yard", x0 = 92, x1 = 108, z0 = -33, z1 = -26, y = 0 },
		{ group = "yard", x0 = -34, x1 = -26, z0 = 50, z1 = 58, y = 0 },
		-- High point: the vent tower balcony, the canopy roof.
		{ group = "high", x0 = -62, x1 = -55, z0 = -34, z1 = -32, y = 30 },
		{ group = "high", x0 = -44, x1 = -41, z0 = -52, z1 = -34, y = 30 },
		{ group = "high", x0 = -20, x1 = 20, z0 = 28, z1 = 46, y = 10 },
	},
	-- Bins against inner walls, facing into the room.
	bins = {
		{ 70, -39, 6.2, math.pi },
		{ -40, -28, 19, math.pi },
		{ 126, -40, 19, math.pi },
		{ -126, -40, 19, math.pi },
		{ -41.8, 0, -44, math.pi / 2 },
	},
	-- Rack: the concourse ticket office.
	racks = {
		{ -8, -28, 18 },
	},
	beacon = { 12, 0.5, 44 }, -- saddle, by the kiosk
	console = { 0, -39, 3 }, -- platform, mid hall
	survey = { 30, -28, 11 }, -- concourse
}
