-- Ziplines and storm-watch balloons (docs/specs/map/p0b-traversal.md):
-- cable geometry, config sanity against the movement monitor, server attach
-- rules, the client's grab search and the Z1 ride time.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local Instance = roblox.Instance

return function(t, place)
	local Cable = place.require(place.find("ReplicatedStorage.Shared.Traversal.Cable"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Traversal.TraversalConfig"))
	local MapLayout = place.require(place.find("ReplicatedStorage.Shared.Map.MapLayout"))
	local SecurityConfig = place.require(place.find("ServerScriptService.Server.Security.SecurityConfig"))
	local TraversalService =
		place.require(place.find("ServerScriptService.Server.Traversal.TraversalService"))
	local ZiplineRider =
		place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Traversal.ZiplineRider"))

	local ZIP = Config.Zipline
	local BALLOON = Config.Balloon

	-- Cubic Bezier the way a Roblox Beam draws it.
	local function bezier(p0, c0, c1, p1, u)
		local v = 1 - u
		return p0 * (v * v * v) + c0 * (3 * v * v * u) + c1 * (3 * v * u * u) + p1 * (u * u * u)
	end

	t.test("straight cable: closest point, t clamping, length", function()
		local c = Cable.new("s", Vector3.new(0, 10, 0), Vector3.new(100, 10, 0), 0)
		t.near(c.length, 100, 1e-4)
		local point, tt, distance = Cable.closest(c, Vector3.new(30, 5, 4))
		t.near(tt, 0.3, 1e-4)
		t.near(point.X, 30, 1e-4)
		t.near(distance, math.sqrt(25 + 16), 1e-4)
		-- Beyond either end clamps to the end.
		t.near(Cable.closestT(c, Vector3.new(-50, 10, 0)), 0, 1e-5)
		t.near(Cable.closestT(c, Vector3.new(250, 10, 0)), 1, 1e-5)
		t.near(Cable.point(c, 2).X, 100, 1e-5)
		t.near(Cable.point(c, -1).X, 0, 1e-5)
	end)

	t.test("sagged cable: middle drop, closest point matches brute force", function()
		local c = Cable.new("g", Vector3.new(0, 50, 0), Vector3.new(400, 20, 0), 12)
		t.near(Cable.point(c, 0.5).Y, 35 - 12, 1e-4)
		t.ok(c.length > 400, "sag makes it longer than the chord")
		for _, probe in { Vector3.new(80, 30, 3), Vector3.new(200, 10, -5), Vector3.new(390, 30, 0) } do
			local best, bestT = math.huge, 0
			for i = 0, 4000 do
				local d = (Cable.point(c, i / 4000) - probe).Magnitude
				if d < best then
					best, bestT = d, i / 4000
				end
			end
			local _, tt, distance = Cable.closest(c, probe)
			t.near(distance, best, 0.01, "distance")
			t.near(tt, bestT, 0.002, "t")
		end
	end)

	t.test("sag rule: 3% passes, more warns", function()
		local a, b = Vector3.new(0, 30, 0), Vector3.new(500, 30, 0)
		t.eq(#Cable.check(Cable.new("ok", a, b, 15), Config.Build), 0)
		t.eq(#Cable.check(Cable.new("bad", a, b, 16), Config.Build), 1)
		t.eq(#Cable.check(Cable.new("short", a, Vector3.new(5, 30, 0), 0), Config.Build), 1)
		t.eq(#Cable.check(Cable.new("long", a, Vector3.new(1200, 30, 0), 0), Config.Build), 1)
		-- Clearance: flat ground at 25 under a cable at 30 is too close.
		local problems = Cable.check(Cable.new("low", a, b, 0), Config.Build, function()
			return 25
		end)
		t.eq(#problems, 1)
	end)

	t.test("vertical detection at 45 degrees", function()
		t.eq(Cable.new("v", Vector3.zero, Vector3.new(0, 40, 0)).vertical, true)
		t.eq(Cable.new("v2", Vector3.zero, Vector3.new(10, 11, 0)).vertical, true)
		t.eq(Cable.new("h", Vector3.zero, Vector3.new(10, 9, 0)).vertical, false)
		t.eq(Cable.new("d", Vector3.new(0, 50, 0), Vector3.new(100, 0, 0)).vertical, false)
		-- Vertical cables always go up, whatever you look at.
		local v = Cable.new("v3", Vector3.new(0, 40, 0), Vector3.zero)
		t.eq(Cable.travelSign(v, 0.5, Vector3.new(0, 1, 0)), -1)
		local h = Cable.new("h2", Vector3.zero, Vector3.new(100, 0, 0))
		t.eq(Cable.travelSign(h, 0.5, Vector3.new(-1, 0, 0)), -1)
		t.eq(Cable.travelSign(h, 0.5, Vector3.new(1, -0.2, 0)), 1)
	end)

	t.test("beam curve reproduces the cable parabola", function()
		local c = Cable.new("b", Vector3.new(10, 80, -20), Vector3.new(600, 25, 300), 18)
		local c0, c1 = Cable.beamCurve(c)
		for _, u in { 0.1, 0.25, 0.5, 0.8 } do
			local drawn = bezier(c.a, c.a + c0, c.b + c1, c.b, u)
			t.near((drawn - Cable.point(c, u)).Magnitude, 0, 1e-4)
		end
	end)

	t.test("config: speeds stay under the movement monitor caps", function()
		local caps = SecurityConfig.Movement
		t.ok(ZIP.Speed < caps.MaxHorizontalSpeed, "zipline speed")
		t.ok(ZIP.Speed + ZIP.RoofPush < caps.MaxHorizontalSpeed, "end pop")
		t.ok(ZIP.VerticalSpeed < caps.MaxUpwardSpeed, "vertical zipline")
		t.ok(BALLOON.RiseSpeed < caps.MaxUpwardSpeed, "balloon rise")
		t.ok(ZIP.JumpOffSpeed <= ZIP.Speed and ZIP.ExitSpeedManual <= ZIP.Speed, "exits")
		-- Apex numbers converted at 0.077 studs/s per hu/s.
		t.near(ZIP.Speed, 600 * 0.077, 0.5)
		t.near(ZIP.VerticalSpeed, 480 * 0.077, 0.5)
		t.near(ZIP.Accel, 400 * 0.077, 0.5)
		t.near(BALLOON.TopHeight / BALLOON.RiseSpeed, 8.5, 0.2)
		t.ok(
			BALLOON.Timeout > BALLOON.TopHeight / BALLOON.RiseSpeed + ZIP.MountTime,
			"timeout after the rise"
		)
		t.ok(ZIP.ServerAttachRange > ZIP.AttachRange and ZIP.ServerOffCableRange > ZIP.ServerAttachRange)
	end)

	t.test("layout: six long ziplines and six balloons within the build rules", function()
		t.eq(#MapLayout.Ziplines, 6)
		t.eq(#MapLayout.Balloons, 6)
		for _, line in MapLayout.Ziplines do
			local a = Vector3.new(line.from.x, line.from.y, line.from.z)
			local b = Vector3.new(line.to.x, line.to.y, line.to.z)
			local c = Cable.new(line.id, a, b, Config.Build.LongLineSagRatio * (b - a).Magnitude)
			t.eq(#Cable.check(c, Config.Build), 0, line.id)
		end
	end)

	t.test("ride time on Z1 is about 18 s", function()
		local line = MapLayout.Ziplines[1]
		t.eq(line.id, "Z1")
		local a = Vector3.new(line.from.x, line.from.y, line.from.z)
		local b = Vector3.new(line.to.x, line.to.y, line.to.z)
		local c = Cable.new("Z1", a, b, Config.Build.LongLineSagRatio * (b - a).Magnitude)
		local dt, time, speed, tt = 1 / 60, 0, 0, 0
		while tt < 1 and time < 60 do
			speed = math.min(speed + ZIP.Accel * dt, ZIP.Speed)
			tt = Cable.advance(c, tt, speed * dt)
			time += dt
		end
		t.ok(time > 16 and time < 20, string.format("ride took %.1f s", time))
	end)

	t.test("server: attach range, bad input and blocked states", function()
		local c = Cable.new("srv", Vector3.new(0, 20, 0), Vector3.new(200, 20, 0), 0)
		local near = { rootPosition = Vector3.new(50, 16, 0), t = 0.25, attachesUsed = 0 }
		t.eq((TraversalService.checkAttach(c, near)), true)
		-- 20 studs away is refused, even at full sprint lag slack.
		local far = { rootPosition = Vector3.new(50, 0, 0), t = 0.25, observedSpeed = 80, attachesUsed = 0 }
		t.eq((TraversalService.checkAttach(c, far)), false)
		-- t far from where you are is refused.
		t.eq(
			(TraversalService.checkAttach(c, { rootPosition = near.rootPosition, t = 0.9, attachesUsed = 0 })),
			false
		)
		for _, bad in { 0 / 0, math.huge, -0.1, 1.5, "0.5", nil } do
			t.eq(
				(
					TraversalService.checkAttach(
						c,
						{ rootPosition = near.rootPosition, t = bad, attachesUsed = 0 }
					)
				),
				false
			)
		end
		t.eq(
			(
				TraversalService.checkAttach(
					c,
					{ rootPosition = near.rootPosition, t = 0.25, attachesUsed = 0, blocked = "downed" }
				)
			),
			false
		)
		t.eq(
			(
				TraversalService.checkAttach(
					c,
					{ rootPosition = near.rootPosition, t = 0.25, attachesUsed = ZIP.AttachesPerAirtime }
				)
			),
			false
		)
	end)

	t.test("server: balloon grab range and cooldown, rise check", function()
		local ring = Vector3.new(1000, 4.6, 9000)
		local standing = ring + Vector3.new(2, 2.5, 1)
		t.eq((TraversalService.checkBalloon(ring, standing, 0, math.huge, nil)), true)
		t.eq((TraversalService.checkBalloon(ring, standing, 0, 1, nil)), false, "cooldown")
		t.eq((TraversalService.checkBalloon(ring, standing, 0, math.huge, "skydiving")), false)
		-- The other side of the map.
		t.eq((TraversalService.checkBalloon(ring, Vector3.new(-1000, 10, 8000), 20, math.huge, nil)), false)
		t.eq((TraversalService.checkBalloon(ring, ring + Vector3.new(20, 2.5, 0), 0, math.huge, nil)), false)
		-- Rising at full speed passes; hanging still fails after the mount.
		t.eq(TraversalService.risingOk(4, 4 * BALLOON.RiseSpeed - 20, 1), true)
		t.eq(TraversalService.risingOk(0.5, 0, 1), true, "mount time")
		t.eq(TraversalService.risingOk(3, 5, 1), false)
		t.eq(TraversalService.risingOk(3, 200, 15), false, "drifted off the cable")
	end)

	t.test("client: grab search is by proximity, aim breaks ties, balloons at the bottom", function()
		ZiplineRider._reset()
		local function add(id, a, b, balloon)
			local config = Instance.new("Configuration")
			config:SetAttribute("Id", id)
			config:SetAttribute("A", a)
			config:SetAttribute("B", b)
			config:SetAttribute("Sag", 0)
			if balloon then
				config:SetAttribute("Balloon", balloon)
			end
			ZiplineRider.addCable(config)
		end
		add("line", Vector3.new(0, 8, 0), Vector3.new(300, 8, 0))
		add("tower", Vector3.new(500, 8, 0), Vector3.new(500, 48, 0))
		add("Balloon_U9", Vector3.new(800, 7.5, 0), Vector3.new(800, 393, 0), "U9")

		local standing = Vector3.new(100, 3, 1)
		t.eq((ZiplineRider.findCandidate(standing, Vector3.new(1, 0, 0), false)), "line")
		t.eq((ZiplineRider.findCandidate(standing, Vector3.new(-0.9, 0.3, 0.1), false)), "line", "either way")
		-- Proximity decides: looking across still grabs (Studio feedback after PR 98).
		t.eq((ZiplineRider.findCandidate(standing, Vector3.new(0, 0, 1), false)), "line", "looking across")
		-- Aim breaks near-ties: a parallel line 1 stud further wins when you aim along it.
		add("cross", Vector3.new(100, 8, -150), Vector3.new(100, 8, 150))
		local between = Vector3.new(100.5, 5.5, 1)
		t.eq((ZiplineRider.findCandidate(between, Vector3.new(0, 0, 1), false)), "cross", "aim along cross")
		t.eq((ZiplineRider.findCandidate(between, Vector3.new(1, 0, 0), false)), "line", "aim along line")
		ZiplineRider.removeCable("cross")
		t.eq(
			(ZiplineRider.findCandidate(Vector3.new(100, 3, 9), Vector3.new(1, 0, 0), false)),
			nil,
			"out of range"
		)
		-- Vertical: any aim.
		t.eq((ZiplineRider.findCandidate(Vector3.new(501, 3, 1), Vector3.new(0, 0, 1), false)), "tower")
		-- Standing next to a foot pole (3.5 studs behind the cable end): reach is from head height.
		local root = Vector3.new(504, 3, 0)
		t.eq(
			(ZiplineRider.findCandidate(root, Vector3.new(0, 0, 1), false)),
			nil,
			"from the root it is out of reach"
		)
		local reach = root + Vector3.new(0, Config.Zipline.ReachHeight, 0)
		t.eq(
			(ZiplineRider.findCandidate(reach, Vector3.new(0, 0, 1), false)),
			"tower",
			"from head height it is in reach"
		)
		-- Balloon: only at the bottom.
		t.eq((ZiplineRider.findCandidate(Vector3.new(801, 3, 0), Vector3.new(0, 0, 1), false)), "Balloon_U9")
		t.eq((ZiplineRider.findCandidate(Vector3.new(801, 200, 0), Vector3.new(0, 0, 1), true)), nil)
		ZiplineRider.removeCable("line")
		t.eq((ZiplineRider.findCandidate(standing, Vector3.new(1, 0, 0), false)), nil, "removed")
		ZiplineRider._reset()
	end)

	t.test("Studio test commands: repeat counter and spaces are dropped", function()
		local TestRig = place.require(place.find("ServerScriptService.Server.Traversal.TestRig"))
		t.eq(TestRig.parse("line #2"), "line")
		t.eq(TestRig.parse("  balloon U6 #14"), "balloon U6")
		t.eq(TestRig.parse("tower"), "tower")
	end)
end
