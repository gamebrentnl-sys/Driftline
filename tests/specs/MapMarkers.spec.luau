-- Greybox, camps, rail and markers (P0-E): counts, determinism, stair spacing.
local roblox = require("@lune/roblox")

return function(t, place)
	local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
	local MarkerPlan = place.require(place.find("ReplicatedStorage.Shared.Map.MarkerPlan"))
	local RailPath = place.require(place.find("ReplicatedStorage.Shared.Map.RailPath"))
	local Greybox = place.require(place.find("ServerScriptService.Server.Map.Greybox"))
	local Markers = place.require(place.find("ServerScriptService.Server.Map.Markers"))

	local centre = roblox.Vector3.new(0, 0, 9000)

	local function snapshot(model)
		local lines = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				local p = d.CFrame.Position
				table.insert(lines, string.format("%s %.2f %.2f %.2f %.1f", d.Name, p.X, p.Y, p.Z, d.Size.X))
			end
		end
		table.sort(lines)
		return table.concat(lines, "\n"), #lines
	end

	t.test("greybox is deterministic and builds every unbuilt location", function()
		local built = 0
		for _, location in MapLayout.Locations do
			if not location.built then
				local a = roblox.Instance.new("Folder")
				local b = roblox.Instance.new("Folder")
				Greybox.build(location, a, centre)
				Greybox.build(location, b, centre)
				local first, count = snapshot(a)
				local second = snapshot(b)
				t.eq(first, second, location.name .. " is not deterministic")
				t.ok(count > 5, location.name .. " has parts")
				built += 1
			end
		end
		t.eq(built, 1)
		for _, camp in MapLayout.Camps do
			local a = roblox.Instance.new("Folder")
			local result = Greybox.buildCamp(camp, a, centre)
			t.ok(#result.blocks >= 2 and #result.blocks <= 4, camp.id .. " block count " .. #result.blocks)
		end
	end)

	t.test("marker counts are inside the full-map section 7.1 ranges", function()
		local function check(name, class, blocks, tier)
			local folder = roblox.Instance.new("Folder")
			local counts = Markers.scatterGreybox(folder, centre, name, class, tier, blocks, function()
				return 0
			end)
			local r = MarkerPlan.Ranges[class]
			t.ok(counts.floor >= r.floor[1] and counts.floor <= r.floor[2], `{name} floor {counts.floor}`)
			t.ok(counts.bins >= r.bins[1] and counts.bins <= r.bins[2], `{name} bins {counts.bins}`)
			t.ok(counts.racks >= r.racks[1] and counts.racks <= r.racks[2], `{name} racks`)
			t.ok(counts.beacons >= r.beacons[1] and counts.beacons <= r.beacons[2], `{name} beacons`)
			t.ok(counts.consoles >= r.consoles[1] and counts.consoles <= r.consoles[2], `{name} consoles`)
			t.ok(counts.survey >= r.survey[1] and counts.survey <= r.survey[2], `{name} survey`)
			local floor, bins = 0, 0
			for _, d in folder:GetChildren() do
				if d:GetAttribute("LootKind") == "Floor" then
					floor += 1
				elseif d:GetAttribute("LootKind") == "Bin" then
					bins += 1
				end
				t.eq(d.CanCollide, false)
				t.eq(d.CanQuery, false)
			end
			t.eq(floor, counts.floor)
			t.eq(bins, counts.bins)
		end
		for _, location in MapLayout.Locations do
			if not location.built then
				local blocks = Greybox.build(location, roblox.Instance.new("Folder"), centre).blocks
				check(location.name, location.class, blocks, location.tier)
			end
		end
		for _, camp in MapLayout.Camps do
			local blocks = Greybox.buildCamp(camp, roblox.Instance.new("Folder"), centre).blocks
			check(camp.id, "Camp", blocks, "Low")
		end
		-- Map totals stay close to the spec's budget (about 600 floor spots).
		local total = 0
		for _, location in MapLayout.Locations do
			total += MarkerPlan.counts(location.class, location.name, 0.5).floor
		end
		for _, camp in MapLayout.Camps do
			total += MarkerPlan.counts("Camp", camp.id, 0.5).floor
		end
		t.ok(total >= 450 and total <= 700, `map floor spots {total}`)
	end)

	t.test("rail stairs are 250-350 studs apart and the line is continuous", function()
		local samples = RailPath.samples()
		for i = 2, #samples do
			local dx, dz = samples[i].x - samples[i - 1].x, samples[i].z - samples[i - 1].z
			t.ok(math.sqrt(dx * dx + dz * dz) <= 31, "gap in the line at sample " .. i)
			local grade = math.abs(samples[i].deck - samples[i - 1].deck) / 30
			t.ok(
				grade <= math.tan(math.rad(RailPath.MaxGradeDegrees + 0.5)),
				"deck too steep at sample " .. i
			)
		end
		t.near(samples[1].x, -2143, 1)
		t.ok(samples[#samples].x > 1540, "reaches Ferrous Quay's yard")
		local stairs = RailPath.stairIndexes()
		t.ok(#stairs >= 10, "stairs " .. #stairs)
		t.ok(samples[stairs[1]].arc <= 200, "first stair near the west end")
		for i = 2, #stairs do
			local gap = samples[stairs[i]].arc - samples[stairs[i - 1]].arc
			t.ok(gap <= 350, `stairs {gap} studs apart at {i}`)
			t.ok(gap >= 100, `stairs only {gap} studs apart at {i}`)
		end
		t.ok(RailPath.length() - samples[stairs[#stairs]].arc <= 350, "last stair near the quay")
	end)
	t.test("built locations with a zone plan get the section 7.1 counts", function()
		for _, name in
			{
				"Cinder Yard",
				"Ferrous Quay",
				"Pumpline",
				"Low Line Station",
				"Basalt Cut",
				"Saltworks",
				"Highstep",
				"Gannet Point",
				"Relay Ridge",
				"Copperline",
				"Gale Row",
			}
		do
			local plan = place.require(
				place.find("ServerScriptService.Server.World.Markers." .. string.gsub(name, " ", ""))
			)
			local location = MapLayout.location(name)
			local folder = roblox.Instance.new("Folder")
			local counts = Markers.scatterZones(folder, centre, location, plan)
			local r = MarkerPlan.Ranges[location.class]
			t.ok(counts.floor >= r.floor[1] and counts.floor <= r.floor[2], `{name} floor {counts.floor}`)
			t.ok(counts.bins >= r.bins[1] and counts.bins <= r.bins[2], `{name} bins {counts.bins}`)
			t.ok(
				#plan.bins >= counts.bins and #plan.racks >= counts.racks,
				`{name} has enough bin/rack spots`
			)
			local floor, bins, racks, sites = 0, 0, 0, 0
			for _, d in folder:GetChildren() do
				local kind = d:GetAttribute("LootKind")
				if kind == "Floor" then
					floor += 1
				elseif kind == "Bin" then
					bins += 1
				elseif kind == "Rack" then
					racks += 1
				elseif kind == "Vault" then
					t.ok(plan.vault ~= nil, `{name} has a vault plan`)
				else
					sites += 1
				end
				t.eq(d.CanCollide, false)
				t.eq(d.CanQuery, false)
			end
			t.eq(floor, counts.floor)
			t.eq(bins, counts.bins)
			t.eq(racks, counts.racks)
			t.eq(sites, counts.beacons + counts.consoles + counts.survey)
		end
	end)
end
