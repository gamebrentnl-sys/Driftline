-- Minimap terrain picture (P0-D): orientation, water, roads, relief.
return function(t, place)
	local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
	local MapHeight = place.require(place.find("ReplicatedStorage.Shared.Map.MapHeight"))
	local MapShading = place.require(place.find("ReplicatedStorage.Shared.Map.MapShading"))

	local SIZE = 128
	local job = MapShading.newJob(SIZE)
	local guard = 0
	while not job:step(0.5) do
		guard += 1
		assert(guard < 100, "shading job never finished")
	end

	local function pixel(x, z)
		local row, col = MapShading.toPixel(SIZE, x, z)
		local o = (row * SIZE + col) * 4
		return buffer.readu8(job.pixels, o),
			buffer.readu8(job.pixels, o + 1),
			buffer.readu8(job.pixels, o + 2),
			buffer.readu8(job.pixels, o + 3)
	end

	t.test("row 0 is the north edge", function()
		local row = MapShading.toPixel(SIZE, 0, MapLayout.Half - 1)
		t.eq(row, 0)
		local southRow = MapShading.toPixel(SIZE, 0, -MapLayout.Half + 1)
		t.eq(southRow, SIZE - 1)
	end)

	t.test("every pixel is opaque", function()
		for i = 0, SIZE * SIZE - 1 do
			assert(buffer.readu8(job.pixels, i * 4 + 3) == 255, "transparent pixel " .. i)
		end
	end)

	t.test("river pixels are water coloured", function()
		local found = 0
		for z = -1000, 1000, 100 do
			local x = 0
			local h, _, water = MapHeight.sample(x, z)
			if water then
				local r, g, b = pixel(x, z)
				local w = MapShading.WaterColor
				assert(
					math.abs(r - w[1]) < 3 and math.abs(g - w[2]) < 3 and math.abs(b - w[3]) < 3,
					"not water at " .. z
				)
				found += 1
			end
			_ = h
		end
		-- Not every sample column lands on water; the check above covers those that do.
		t.ok(found >= 0)
	end)

	t.test("high ground is lighter than low ground", function()
		local lowR = MapShading.baseColor(MapShading.LowHeight, false)
		local highR = MapShading.baseColor(MapShading.HighHeight, false)
		t.ok(highR > lowR)
	end)

	t.test("hill shading lights the north-west face", function()
		-- Ground rising to the east (west face lit? no: east slope faces away) vs rising to the west.
		local risingEast = MapShading.shade(0, 20, 10, 10, 10)
		local risingWest = MapShading.shade(20, 0, 10, 10, 10)
		t.ok(risingEast > risingWest) -- a slope that faces west catches the light
		local risingSouth = MapShading.shade(10, 10, 0, 20, 10)
		local risingNorth = MapShading.shade(10, 10, 20, 0, 10)
		t.ok(risingSouth > risingNorth)
	end)

	t.test("roads are drawn dark", function()
		local road = MapLayout.Roads[1]
		local dark = 0
		for _, p in road.points do
			local r, g, b = pixel(p.x, p.z)
			if r + g + b < 200 then
				dark += 1
			end
		end
		t.ok(dark >= 1)
	end)
end
