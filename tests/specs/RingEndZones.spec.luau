-- Ring end zones (P0-C): candidates, playable mask, backward schedule, out of bounds.
local roblox = require("@lune/roblox")
local Vector2 = roblox.Vector2

return function(t, place)
	local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
	local MapHeight = place.require(place.find("ReplicatedStorage.Shared.Map.MapHeight"))
	local RingMath = place.require(place.find("ReplicatedStorage.Shared.Match.RingMath"))
	local MatchConfig = place.require(place.find("ReplicatedStorage.Shared.Match.MatchConfig"))
	local MapConfig = place.require(place.find("ReplicatedStorage.Shared.Map.MapConfig"))
	local Random = require("../lib/FakeRandom")

	local ring = MatchConfig.Ring
	local map = MatchConfig.Map
	local mapSize = MatchConfig.studs(map.SizeMeters)
	local mapCenter = Vector2.new(map.Center.X, map.Center.Z)
	local r5 = ring.Rounds[5].Diameter * mapSize / 2

	local function schedule(seed, endLocal)
		local rng = Random.new(seed)
		local endPoint = Vector2.new(map.Center.X + endLocal.x, map.Center.Z + endLocal.z)
		return RingMath.buildScheduleBackward(
			rng,
			ring.Rounds,
			mapCenter,
			mapSize,
			ring.StartRadiusScale,
			ring.EdgeBias,
			ring.HiddenTime,
			1,
			endPoint,
			function(center, radius)
				return MapHeight.playableShare(center.X - map.Center.X, center.Y - map.Center.Z, radius, 64)
					>= MapConfig.EndZoneMinPlayableShare
			end
		)
	end

	t.test("there are 36 end zones and each ring-5 circle is mostly playable", function()
		t.eq(#MapLayout.EndZones, 36)
		for index, zone in MapLayout.EndZones do
			t.ok(
				MapHeight.isPlayable(zone.x, zone.z) or zone.kind == "Quarry",
				`zone {index} ({zone.kind}) is not playable`
			)
			local share = MapHeight.playableShare(zone.x, zone.z, r5, 64)
			t.ok(
				share >= MapConfig.EndZoneMinPlayableShare,
				`zone {index} ({zone.kind}) playable share {share}`
			)
		end
	end)

	t.test("playable mask: water in the inlet, ridges and outside are not playable", function()
		t.eq(MapHeight.isPlayable(1800, 950), false) -- inlet
		t.eq(MapHeight.isPlayable(-2100, 0), false) -- boundary ridge
		t.eq(MapHeight.isPlayable(3000, 0), false) -- outside the square
		t.eq(MapHeight.isPlayable(0, -1000), true)
		t.eq(MapHeight.isPlayable(-1050, 1500), true) -- river is shallow, so it counts as playable
	end)

	t.test("backward schedule: every ring contains the next and is valid", function()
		local fallbacks = 0
		for seed = 1, 300 do
			local zone = MapLayout.EndZones[(seed - 1) % #MapLayout.EndZones + 1]
			local phases = schedule(seed, zone)
			if phases then
				local circles = {}
				for _, phase in phases do
					if phase.kind == "Closing" then
						table.insert(circles, phase.to)
					end
				end
				t.eq(#circles, #ring.Rounds)
				for k = 1, #circles - 1 do
					local distance = (circles[k].center - circles[k + 1].center).Magnitude
					t.ok(
						distance + circles[k + 1].radius <= circles[k].radius + 0.01,
						`ring {k} does not contain ring {k + 1} (seed {seed})`
					)
				end
				for k, circle in circles do
					local share = MapHeight.playableShare(
						circle.center.X - map.Center.X,
						circle.center.Y - map.Center.Z,
						circle.radius,
						64
					)
					t.ok(
						share >= MapConfig.EndZoneMinPlayableShare - 1e-9,
						`ring {k} only {share} playable (seed {seed})`
					)
				end
				local last = circles[#circles]
				t.near(last.center.X, map.Center.X + zone.x, 0.01)
				t.near(last.center.Y, map.Center.Z + zone.z, 0.01)
				-- Timings and damage stay as configured.
				local damage = {}
				for _, phase in phases do
					if phase.kind == "Closing" then
						table.insert(damage, phase.damage)
					end
				end
				for k, round in ring.Rounds do
					t.eq(damage[k], round.Damage)
				end
			else
				fallbacks += 1
			end
		end
		t.ok(fallbacks <= 6, `too many fallbacks: {fallbacks}`)
	end)

	t.test("different seeds give different ring chains for the same zone", function()
		local zone = MapLayout.EndZones[13]
		local a, b = schedule(1, zone), schedule(2, zone)
		t.ok(a ~= nil and b ~= nil)
		if a and b then
			t.ok((a[2].to.center - b[2].to.center).Magnitude > 1, "ring 1 differs")
		end
	end)

	t.test("out of bounds boxes", function()
		local function out(x, y, z)
			for _, box in MapLayout.OutOfBounds do
				if MapLayout.insideBox(box, x, y, z) then
					return true
				end
			end
			return false
		end
		t.eq(out(-2050, 150, 0), true) -- west uplands above the cliff line
		t.eq(out(-2050, 20, 0), false) -- the foot of the uplands is fine
		t.eq(out(-1100, 150, 2050), false) -- the river gorge stays open
		t.eq(out(-1500, 150, 2050), true) -- north ridge west of the gorge
		t.eq(out(2200, 0, 0), true) -- sea
		t.eq(out(0, 300, 0), true) -- above the ceiling
		t.eq(out(0, 20, 0), false)
		t.eq(out(1000, 50, 1000), false)
	end)
end
