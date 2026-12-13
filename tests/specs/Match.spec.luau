-- Match loop: ring schedule maths and match config.
local roblox = require("@lune/roblox")
local Vector2 = roblox.Vector2

return function(t, place)
	local RingMath = place.require(place.find("ReplicatedStorage.Shared.Match.RingMath"))
	local MatchConfig = place.require(place.find("ReplicatedStorage.Shared.Match.MatchConfig"))
	local Random = require("../lib/FakeRandom")
	local Env = require("../lib/Env")

	local ring = MatchConfig.Ring
	local mapSize = MatchConfig.studs(MatchConfig.Map.SizeMeters)
	local mapCenter = Vector2.new(MatchConfig.Map.Center.X, MatchConfig.Map.Center.Z)

	local function schedule(seed, timeScale)
		return RingMath.buildSchedule(
			Random.new(seed),
			ring.Rounds,
			mapCenter,
			mapSize,
			ring.StartRadiusScale,
			ring.EdgeBias,
			ring.HiddenTime,
			timeScale or 1
		)
	end

	t.test("ring rounds shrink and hurt more each round", function()
		local lastDiameter, lastDamage = math.huge, 0
		for i, round in ring.Rounds do
			t.ok(round.Diameter < lastDiameter, `round {i} is smaller`)
			t.ok(round.Damage >= lastDamage, `round {i} damage does not drop`)
			t.ok(round.Wait >= 0 and round.Close > 0, `round {i} times`)
			lastDiameter, lastDamage = round.Diameter, round.Damage
		end
		t.ok(ring.TickInterval > 0)
	end)

	t.test("schedule shape: hidden, preview+closing per round, closed", function()
		local phases = schedule(1)
		t.eq(#phases, 2 * #ring.Rounds + 2)
		t.eq(phases[1].kind, "Hidden")
		t.eq(phases[#phases].kind, "Closed")
		t.eq(phases[#phases].duration, math.huge)
		for i = 1, #ring.Rounds do
			t.eq(phases[2 * i].kind, "Preview")
			t.eq(phases[2 * i + 1].kind, "Closing")
			t.eq(phases[2 * i].round, i)
		end
	end)

	t.test("every next ring lies inside the current one (100 seeds)", function()
		for seed = 1, 100 do
			for _, phase in schedule(seed) do
				if phase.kind == "Closing" then
					local gap = (phase.to.center - phase.from.center).Magnitude + phase.to.radius
					t.ok(gap <= phase.from.radius + 1e-6, `seed {seed} round {phase.round} nested`)
				end
			end
		end
	end)

	t.test("ring centres stay inside the map", function()
		local half = mapSize / 2
		for seed = 1, 100 do
			for _, phase in schedule(seed) do
				local offset = phase.to.center - mapCenter
				t.ok(math.abs(offset.X) <= half and math.abs(offset.Y) <= half, `seed {seed} centre in map`)
			end
		end
	end)

	t.test("first ring covers the map corners", function()
		local first = schedule(3)[1].from
		t.ok(first.radius >= mapSize / 2 * math.sqrt(2), "corner distance covered")
	end)

	t.test("time scale shortens waits and closes", function()
		local normal, fast = schedule(5, 1), schedule(5, 0.15)
		for i = 1, #normal - 1 do
			t.near(fast[i].duration, normal[i].duration * 0.15, 1e-9)
		end
	end)

	t.test("circleAt interpolates during closing only", function()
		local phase = schedule(8)[3] -- round 1 closing
		t.eq(phase.kind, "Closing")
		t.near(RingMath.circleAt(phase, 0).radius, phase.from.radius)
		t.near(RingMath.circleAt(phase, phase.duration).radius, phase.to.radius)
		t.near(RingMath.circleAt(phase, phase.duration * 10).radius, phase.to.radius, 1e-9, "clamped")
		local mid = RingMath.circleAt(phase, phase.duration / 2).radius
		t.near(mid, (phase.from.radius + phase.to.radius) / 2, 1e-6)
		local preview = schedule(8)[2]
		t.eq(RingMath.circleAt(preview, 10).radius, preview.from.radius)
	end)

	t.test("isOutside", function()
		local c = { center = Vector2.new(0, 0), radius = 10 }
		t.eq(RingMath.isOutside(Vector2.new(5, 5), c), false)
		t.eq(RingMath.isOutside(Vector2.new(10, 1), c), true)
	end)

	t.test("isValid can reject spots; fallback keeps the old centre", function()
		local current = { center = Vector2.new(0, 0), radius = 100 }
		local c = RingMath.pickNextCenter(Random.new(1), current, 50, Vector2.zero, 1000, 0.5, function()
			return false
		end)
		t.eq(c, current.center)
	end)

	t.test("debug mode: Workspace attribute wins, Studio default otherwise", function()
		local ws = place.game:GetService("Workspace")
		Env.state.isStudio = false
		t.eq(MatchConfig.resolve().debug, false, "live servers default off")
		Env.state.isStudio = true
		local studio = MatchConfig.resolve()
		t.eq(studio.debug, true, "Studio default on")
		t.eq(studio.minPlayersToStart, MatchConfig.Debug.MinPlayersToStart)
		ws:SetAttribute("DriftlineDebugMatch", false)
		local forced = MatchConfig.resolve()
		t.eq(forced.debug, false)
		t.eq(forced.ringTimeScale, 1)
		t.eq(forced.minPlayersToStart, MatchConfig.MinPlayersToStart)
		ws:SetAttribute("DriftlineDebugMatch", nil)
	end)

	t.test("debug controls: Studio + debug only, auto-start attribute brings the countdown back", function()
		local ws = place.game:GetService("Workspace")
		Env.state.isStudio = false
		t.eq(MatchConfig.debugControlsEnabled(), false, "live servers have no debug keys")
		t.eq(MatchConfig.manualStart(), false)
		ws:SetAttribute("DriftlineDebugMatch", true)
		t.eq(MatchConfig.debugControlsEnabled(), false, "attribute alone is not enough outside Studio")
		ws:SetAttribute("DriftlineDebugMatch", nil)
		Env.state.isStudio = true
		t.eq(MatchConfig.debugControlsEnabled(), true)
		t.eq(MatchConfig.manualStart(), true, "Studio debug waits for the start key")
		ws:SetAttribute("DriftlineDebugAutoStart", true)
		t.eq(MatchConfig.manualStart(), false, "auto-start attribute")
		ws:SetAttribute("DriftlineDebugAutoStart", nil)
		ws:SetAttribute("DriftlineDebugMatch", false)
		t.eq(MatchConfig.debugControlsEnabled(), false, "debug mode off in Studio = real rules")
		t.eq(MatchConfig.manualStart(), false)
		ws:SetAttribute("DriftlineDebugMatch", nil)
		t.ok(MatchConfig.DebugControls.StartKey ~= MatchConfig.DebugControls.AbortKey)
	end)

	t.test("debug controls hint follows the match state", function()
		t.eq(MatchConfig.debugHint(false, true, "Waiting"), nil)
		t.ok(string.find(MatchConfig.debugHint(true, true, "Waiting") :: string, "F6") ~= nil)
		t.eq(MatchConfig.debugHint(true, false, "Waiting"), nil)
		t.ok(string.find(MatchConfig.debugHint(true, true, "Playing") :: string, "F7") ~= nil)
		t.eq(MatchConfig.debugHint(true, true, "Ending"), nil)
	end)

	t.test("lobby and squad numbers fit together", function()
		t.ok(MatchConfig.MaxPlayers % MatchConfig.SquadSize == 0, "max players is whole squads")
		t.ok(MatchConfig.MinPlayersToStart <= MatchConfig.MaxPlayers)
		t.ok(MatchConfig.Debug.RingTimeScale > 0 and MatchConfig.Debug.RingTimeScale <= 1)
	end)
	t.test("roster placements: first squad out of N places Nth, last one wins", function()
		local Roster = place.require(place.find("ServerScriptService.Server.Match.Roster"))
		local roster = Roster.new()
		local squads = {}
		for i = 1, 4 do
			local models = {}
			for j = 1, 3 do
				local m = roblox.Instance.new("Model")
				m.Name = `Dummy{i}_{j}`
				table.insert(models, m)
			end
			squads[i] = roster:addDummySquad(models)
		end
		t.eq(roster.aliveSquads, 4)
		t.eq(#roster:aliveCombatants(), 12)
		-- Squad 2 loses one member: not out yet.
		local s, p = roster:eliminate(squads[2].members[1])
		t.eq(s, nil)
		t.eq(p, nil)
		-- Eliminating the same combatant twice changes nothing.
		t.eq((roster:eliminate(squads[2].members[1])), nil)
		roster:eliminate(squads[2].members[2])
		s, p = roster:eliminate(squads[2].members[3])
		t.eq(s, squads[2])
		t.eq(p, 4, "first squad out places 4th of 4")
		for _, member in squads[4].members do
			roster:eliminate(member)
		end
		t.eq(squads[4].placement, 3)
		t.eq(roster:winner(), nil, "two squads still alive")
		for _, member in squads[1].members do
			roster:eliminate(member)
		end
		t.eq(squads[1].placement, 2)
		t.eq(roster:winner(), squads[3])
		t.eq(roster.aliveSquads, 1)
	end)
end
