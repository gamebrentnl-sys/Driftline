-- Full map: layout data, terrain function, pads, water, roads, north convention.
return function(t, place)
	local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
	local MapHeight = place.require(place.find("ReplicatedStorage.Shared.Map.MapHeight"))
	local MapConfig = place.require(place.find("ReplicatedStorage.Shared.Map.MapConfig"))
	local MatchConfig = place.require(place.find("ReplicatedStorage.Shared.Match.MatchConfig"))
	local Random = require("../lib/FakeRandom")

	local half = MapLayout.Half

	local function randomPoint(rng, extent)
		return (rng:NextNumber() * 2 - 1) * extent, (rng:NextNumber() * 2 - 1) * extent
	end

	t.test("layout matches the match config", function()
		t.near(MapLayout.Center.z, MatchConfig.Map.Center.Z, 0.001)
		t.near(MapLayout.Center.x, MatchConfig.Map.Center.X, 0.001)
		t.near(half, MatchConfig.studs(MatchConfig.Map.SizeMeters) / 2, 0.01)
		t.eq(#MapLayout.Locations, 15)
		t.eq(#MapLayout.Camps, 12)
		t.eq(MatchConfig.Map.UseTerrain, true)
	end)

	t.test("built locations keep their old positions", function()
		local expected = {
			Tidewall = { 0.6 * half, 0.45 * half },
			Glasshouse = { 0.05 * half, -0.1 * half },
			["Old Observatory"] = { -0.05 * half, 0.65 * half },
		}
		for name, position in expected do
			local location = MapLayout.location(name)
			t.ok(location ~= nil, name)
			if location then
				t.near(location.x, position[1], 0.01)
				t.near(location.z, position[2], 0.01)
				t.eq(location.groundY, 0)
				t.eq(location.built, true)
			end
		end
	end)

	t.test("sample is deterministic and returns numbers", function()
		local rng = Random.new(11)
		for _ = 1, 1000 do
			local x, z = randomPoint(rng, half + MapConfig.SkirtStuds)
			local h1, m1, w1 = MapHeight.sample(x, z)
			local h2, m2, w2 = MapHeight.sample(x, z)
			t.eq(type(h1), "number")
			t.ok(h1 == h1, "height is not NaN")
			t.eq(h1, h2)
			t.eq(m1, m2)
			t.eq(w1, w2)
			t.eq(type(m1), "string")
		end
	end)

	t.test("flat pads are flat", function()
		local rng = Random.new(5)
		for _, location in MapLayout.Locations do
			if location.pad == "Flat" then
				for _ = 1, 40 do
					local angle = rng:NextNumber() * math.pi * 2
					local distance = math.sqrt(rng:NextNumber()) * location.radius * MapConfig.PadFlatShare
					local x = location.x + math.cos(angle) * distance
					local z = location.z + math.sin(angle) * distance
					local h, _, water = MapHeight.sample(x, z)
					local roadDistance = MapHeight.roadAt(x, z)
					-- Pumpline and Ferrous Quay are cut by the river / harbour basin on purpose;
					-- a road may smooth the ground slightly where it crosses a pad.
					if
						not water
						and roadDistance > 17
						and (location.name ~= "Pumpline" and location.name ~= "Ferrous Quay")
					then
						t.near(h, location.groundY, 0.01, location.name)
					end
				end
			end
		end
		for _, camp in MapLayout.Camps do
			local h = MapHeight.sample(camp.x, camp.z)
			-- Roads that cross a camp smooth the ground under them (C4 sits on R1).
			if MapHeight.roadAt(camp.x, camp.z) > 17 then
				t.near(h, camp.groundY, 0.01, camp.id)
			end
		end
	end)

	t.test("built locations stand on their pad height with no water", function()
		local rng = Random.new(8)
		for _, location in MapLayout.Locations do
			if location.built and not location.terrainWater then
				-- Basalt Cut's pad height is the rim (the pit centre is 60 below); Highstep's is the bottom
				-- terrace (the centre stands on the third); Relay Ridge's is the hill foot (the summit is 90 above).
				if
					location.name ~= "Basalt Cut"
					and location.name ~= "Highstep"
					and location.name ~= "Relay Ridge"
				then
					t.near((MapHeight.sample(location.x, location.z)), location.groundY, 0.001, location.name)
				end
				for _ = 1, 60 do
					local angle = rng:NextNumber() * math.pi * 2
					local distance = math.sqrt(rng:NextNumber()) * location.radius * MapConfig.PadFlatShare
					local _, _, water = MapHeight.sample(
						location.x + math.cos(angle) * distance,
						location.z + math.sin(angle) * distance
					)
					t.eq(water, nil, location.name .. " has terrain water")
				end
			end
		end
	end)

	t.test("water is never deeper than the limit", function()
		local rng = Random.new(21)
		local found = 0
		for _ = 1, 40000 do
			local x, z = randomPoint(rng, half)
			local h, _, water = MapHeight.sample(x, z)
			if water then
				found += 1
				t.ok(water - h <= MapConfig.MaxWaterDepth + 0.001, `depth {water - h} at {x}, {z}`)
			end
		end
		t.ok(found >= 500, `found water columns: {found}`)
		-- And along the channels themselves.
		for _, polyline in { MapLayout.River, MapLayout.Canal } do
			for i = 1, #polyline.points - 1 do
				local a, b = polyline.points[i], polyline.points[i + 1]
				for step = 0, 20 do
					local x, z = a.x + (b.x - a.x) * step / 20, a.z + (b.z - a.z) * step / 20
					local h, _, water = MapHeight.sample(x, z)
					t.ok(water ~= nil, `{polyline.id} has water at {x}, {z}`)
					if water then
						t.ok(water - h <= MapConfig.MaxWaterDepth + 0.001)
					end
				end
			end
		end
	end)

	t.test("locations are far apart and away from the edge", function()
		for i, a in MapLayout.Locations do
			t.ok(
				half - math.abs(a.x) >= 280 and half - math.abs(a.z) >= 280,
				`{a.name} too close to the edge`
			)
			for j = i + 1, #MapLayout.Locations do
				local b = MapLayout.Locations[j]
				local distance = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
				t.ok(distance >= 700, `{a.name} and {b.name} are {distance} apart`)
			end
		end
		for _, camp in MapLayout.Camps do
			for _, location in MapLayout.Locations do
				local distance = math.sqrt((camp.x - location.x) ^ 2 + (camp.z - location.z) ^ 2)
				t.ok(distance >= 250, `{camp.id} is {distance} from {location.name}`)
			end
		end
	end)

	t.test("roads are drivable and dry", function()
		local maxGrade = math.tan(math.rad(MapConfig.Road.MaxGradeDegrees))
		for _, road in MapLayout.Roads do
			local previous
			for i = 1, #road.points - 1 do
				local a, b = road.points[i], road.points[i + 1]
				local length = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
				local steps = math.ceil(length / 10)
				for s = 0, steps do
					local x = a.x + (b.x - a.x) * s / steps
					local z = a.z + (b.z - a.z) * s / steps
					local h, _, water = MapHeight.sample(x, z)
					local nearCrossing = false
					for _, crossing in MapLayout.Crossings do
						if math.sqrt((x - crossing.x) ^ 2 + (z - crossing.z) ^ 2) < 80 then
							nearCrossing = true
						end
					end
					if not nearCrossing then
						t.eq(water, nil, `{road.id} in water at {x}, {z}`)
					end
					if previous and not nearCrossing then
						local step = math.sqrt((x - previous.x) ^ 2 + (z - previous.z) ^ 2)
						if step > 1 then
							t.ok(
								math.abs(h - previous.h) / step <= maxGrade,
								`{road.id} too steep at {x}, {z}: {math.abs(h - previous.h) / step}`
							)
						end
					end
					previous = { x = x, z = z, h = h }
				end
				previous = nil
			end
		end
	end)

	t.test("roads stay out of flat location cores", function()
		-- A road may end in a location (R5 starts at Glasshouse's neighbour, R3 passes Observatory's rim) but
		-- nothing may cross the core of a flat pad except where the spec lists it.
		local allowed = {
			R5 = { Pumpline = true, Copperline = true },
			R3 = { Copperline = true },
			R2 = { Glasshouse = true, ["Ferrous Quay"] = true, ["Gale Row"] = true },
			R1 = { ["Ferrous Quay"] = true },
			R6 = { ["Old Observatory"] = true },
		} -- "via" in the spec
		for _, road in MapLayout.Roads do
			for i = 1, #road.points - 1 do
				local a, b = road.points[i], road.points[i + 1]
				for s = 0, 20 do
					local x = a.x + (b.x - a.x) * s / 20
					local z = a.z + (b.z - a.z) * s / 20
					for _, location in MapLayout.Locations do
						if location.pad == "Flat" and location.built then
							local distance = math.sqrt((x - location.x) ^ 2 + (z - location.z) ^ 2)
							local ok = distance > location.radius * 0.8
								or (allowed[road.id] and allowed[road.id][location.name])
							t.ok(ok, `{road.id} runs through {location.name}'s core`)
						end
					end
				end
			end
		end
	end)

	t.test("outcrops give free cover", function()
		local list = MapHeight.allOutcrops()
		t.ok(#list >= 900 and #list <= 1400, `outcrop count {#list}`)
		for _, o in list do
			t.ok(o.radius >= MapConfig.Outcrops.MinRadius and o.radius <= MapConfig.Outcrops.MaxRadius)
			t.ok(o.height >= MapConfig.Outcrops.MinHeight and o.height <= MapConfig.Outcrops.MaxHeight)
		end
	end)

	t.test("boundary ridges close the map in", function()
		local edge = half + 100
		t.ok((MapHeight.sample(-edge, 0)) > 120, "west")
		t.ok((MapHeight.sample(0, -edge)) > 100, "south")
		t.ok((MapHeight.sample(500, edge)) > 120, "north")
		t.ok((MapHeight.sample(2100, -1000)) < 2, "the east is a beach")
	end)

	t.test("the Shelf flank is walkable and the north gorge is open", function()
		-- Walk across the Shelf east to west near Low Line and check no step is steeper than the limit.
		local limit = math.tan(math.rad(MapConfig.WalkableSlope))
		local previous = MapHeight.sample(-300, -100)
		local highest = previous
		for x = -300, -1000, -4 do
			local h = MapHeight.sample(x, -100)
			highest = math.max(highest, h)
			t.ok(math.abs(h - previous) / 4 <= limit, `Shelf too steep at x={x}`)
			previous = h
		end
		t.ok(highest > 30, "the Shelf rises")
		-- The gorge: its floor near the river is low all the way up to the north edge.
		local h, _, water = MapHeight.sample(-1050, 2100)
		t.ok(h < 10 and water ~= nil, "the river gorge reaches the north edge")
	end)

	t.test("slope rules change only unfixed materials", function()
		t.eq(MapHeight.surfaceMaterial("Grass", false, 45), "Rock")
		t.eq(MapHeight.surfaceMaterial("Grass", false, 30), "Slate")
		t.eq(MapHeight.surfaceMaterial("Grass", false, 10), "Grass")
		t.eq(MapHeight.surfaceMaterial("Asphalt", true, 45), "Asphalt")
	end)
end
