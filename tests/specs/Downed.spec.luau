-- Knockdowns, revives, banners: pure rules (DownedMath), config sanity, roster rules
-- and the Combat lethal interceptor.
local roblox = require("@lune/roblox")
local Instance = roblox.Instance

return function(t, place)
	local DownedMath = place.require(place.find("ReplicatedStorage.Shared.Downed.DownedMath"))
	local DownedConfig = place.require(place.find("ReplicatedStorage.Shared.Downed.DownedConfig"))
	local DownedShared = place.require(place.find("ReplicatedStorage.Shared.Downed.DownedShared"))
	local Roster = place.require(place.find("ServerScriptService.Server.Match.Roster"))
	local Combat = place.require(place.find("ServerScriptService.Server.Gunplay.Combat"))

	-- ─── DownedMath ─────────────────────────────────────────────────────────
	t.test("bleedout is 90/60/30/15 s and later knocks reuse the last", function()
		local seconds = DownedConfig.BleedoutSeconds
		t.eq(DownedMath.bleedoutSeconds(seconds, 1), 90)
		t.eq(DownedMath.bleedoutSeconds(seconds, 2), 60)
		t.eq(DownedMath.bleedoutSeconds(seconds, 3), 30)
		t.eq(DownedMath.bleedoutSeconds(seconds, 4), 15)
		t.eq(DownedMath.bleedoutSeconds(seconds, 5), 15)
		t.eq(DownedMath.bleedoutSeconds(seconds, 6), 15)
		t.eq(DownedMath.bleedoutSeconds(seconds, 0), 90) -- never below the first entry
	end)

	t.test("canDown needs another standing squadmate", function()
		t.eq(DownedMath.canDown({ "standing", "standing", "standing" }, 1), true)
		t.eq(DownedMath.canDown({ "standing", "downed", "downed" }, 1), false)
		t.eq(DownedMath.canDown({ "standing", "dead", "out" }, 1), false)
		t.eq(DownedMath.canDown({ "standing" }, 1), false)
		t.eq(DownedMath.canDown({ "standing", "standing", "downed" }, 2), true)
	end)

	t.test("wipeTargets lists downed members only when nobody stands", function()
		t.eq(#DownedMath.wipeTargets({ "standing", "downed", "downed" }), 0)
		local targets = DownedMath.wipeTargets({ "dead", "downed", "downed" })
		t.eq(#targets, 2)
		t.eq(targets[1], 2)
		t.eq(targets[2], 3)
		t.eq(#DownedMath.wipeTargets({ "out", "out", "dead" }), 0)
	end)

	t.test("a squad is out when nobody stands or is downed", function()
		t.eq(DownedMath.squadOut({ "dead", "out", "out" }), true)
		t.eq(DownedMath.squadOut({ "dead", "downed", "out" }), false)
		t.eq(DownedMath.squadOut({ "standing", "dead", "out" }), false)
	end)

	t.test("hold progress clamps and early completion is refused", function()
		t.eq(DownedMath.holdProgress(10, 10, 5), 0)
		t.near(DownedMath.holdProgress(10, 12.5, 5), 0.5, 1e-9)
		t.eq(DownedMath.holdProgress(10, 99, 5), 1)
		t.eq(DownedMath.holdProgress(10, 5, 5), 0)
		t.eq(DownedMath.holdComplete(0, 5, 5, 0.25), true)
		t.eq(DownedMath.holdComplete(0, 4.75, 5, 0.25), true)
		t.eq(DownedMath.holdComplete(0, 4.7, 5, 0.25), false)
		t.eq(DownedMath.holdComplete(0, 0, 5, 0.25), false)
	end)

	t.test("banner expiry boundary", function()
		t.eq(DownedMath.bannerExpired(100, 189.9, 90), false)
		t.eq(DownedMath.bannerExpired(100, 190, 90), true)
		t.eq(DownedMath.bannerExpired(100, 500, 90), true)
	end)

	t.test("bleedout pauses by sliding the end time", function()
		t.eq(DownedMath.extendEnd(100, 5), 105)
		t.eq(DownedMath.extendEnd(100, -5), 100)
		t.eq(DownedMath.remaining(100, 90), 10)
		t.eq(DownedMath.remaining(100, 120), 0)
	end)

	t.test("respawn limit", function()
		t.eq(DownedMath.canRespawn(0, 1), true)
		t.eq(DownedMath.canRespawn(1, 1), false)
	end)

	-- ─── Config sanity ──────────────────────────────────────────────────────
	t.test("config numbers are positive and bleedout descends", function()
		local c = DownedConfig
		t.ok(c.HealthPool > 0)
		for i = 1, #c.BleedoutSeconds do
			t.ok(c.BleedoutSeconds[i] > 0, `bleedout {i} positive`)
			if i > 1 then
				t.ok(c.BleedoutSeconds[i] < c.BleedoutSeconds[i - 1], `bleedout {i} is shorter`)
			end
		end
		t.ok(c.Revive.HoldSeconds > 0 and c.Revive.Range > 0 and c.Revive.HealthAfter > 0)
		t.ok(c.Revive.EarlyTolerance < c.Revive.HoldSeconds)
		t.ok(c.Crawl.SpeedMultiplier > 0 and c.Crawl.SpeedMultiplier < 1)
		t.ok(c.Banner.WindowSeconds > 0 and c.Banner.PickupHoldSeconds > 0)
		t.ok(c.Beacon.UseHoldSeconds > 0 and c.Beacon.CooldownSeconds >= 0 and #c.Beacon.Spots >= 1)
		t.ok(c.Pod.DropHeight > 0 and c.Pod.FallSeconds > 0)
		t.ok(c.MaxRespawnsPerPlayer >= 1 and c.RespawnHealth > 0)
	end)

	t.test("no new remotes: shared names are attributes and tags only", function()
		t.eq(DownedShared.CharacterAttributes.Downed, "DriftlineDowned")
		t.eq(DownedShared.PlayerAttributes.AwaitingRespawn, "DriftlineAwaitingRespawn")
		t.eq(DownedShared.PingableTag, "DriftlinePingable")
		t.eq(DownedShared.BeaconSiteTag, "DriftlineRespawnBeaconSite")
	end)

	-- ─── Roster rules ───────────────────────────────────────────────────────
	local function squadOf(size: number)
		local roster = Roster.new()
		local models = {}
		for i = 1, size do
			local model = Instance.new("Model")
			model.Name = `M{i}`
			table.insert(models, model)
		end
		local squad = roster:addDummySquad(models)
		return roster, squad
	end

	t.test("standingCount ignores downed, dead and the excluded member", function()
		local roster, squad = squadOf(3)
		local a, b, c = squad.members[1], squad.members[2], squad.members[3]
		t.eq(roster:standingCount(squad), 3)
		t.eq(roster:standingCount(squad, a), 2)
		roster:setDowned(b, true)
		t.eq(roster:standingCount(squad), 2)
		t.eq(b.knocks, 1)
		roster:markRecoverable(c)
		t.eq(roster:standingCount(squad), 1)
		t.eq(roster:status(a), "standing")
		t.eq(roster:status(b), "downed")
		t.eq(roster:status(c), "dead")
	end)

	t.test("wipeCheck returns the downed members once nobody stands", function()
		local roster, squad = squadOf(3)
		local a, b, c = squad.members[1], squad.members[2], squad.members[3]
		roster:setDowned(b, true)
		roster:setDowned(c, true)
		t.eq(#roster:wipeCheck(squad), 0) -- a still stands
		t.eq(#roster:wipeCheck(squad, a), 2) -- a is dying
		roster:eliminate(a)
		t.eq(#roster:wipeCheck(squad), 2)
	end)

	t.test("placement is unchanged for the old single-death case", function()
		local roster = Roster.new()
		local models = {}
		for _ = 1, 3 do
			table.insert(models, Instance.new("Model"))
		end
		local one = roster:addDummySquad(models)
		local two = roster:addDummySquad({ Instance.new("Model") })
		local _ = two
		t.eq(roster.aliveSquads, 2)
		t.eq(select(2, roster:eliminate(two.members[1])), 2) -- first squad out of two places 2nd
		t.eq(roster.aliveSquads, 1)
		t.eq(roster:eliminate(one.members[1]), nil)
		t.eq(roster:eliminate(one.members[2]), nil)
		local squad, placement = roster:eliminate(one.members[3])
		t.eq(squad, one)
		t.eq(placement, 1)
	end)

	t.test("a downed member keeps the squad in the match until they die", function()
		local roster, squad = squadOf(2)
		local a, b = squad.members[1], squad.members[2]
		roster:setDowned(b, true)
		local out = roster:eliminate(a)
		t.eq(out, nil) -- b is downed, not eliminated yet
		t.eq(squad.alive, true)
		local finished, placement = roster:eliminate(b)
		t.eq(finished, squad)
		t.eq(placement, 1)
	end)

	t.test("recoverable members do not hold a squad open; revive restores them", function()
		local roster, squad = squadOf(3)
		local a, b = squad.members[1], squad.members[2]
		roster:markRecoverable(b)
		t.eq(b.alive, false)
		t.eq(roster:revive(b), true)
		t.eq(b.alive, true)
		t.eq(b.respawns, 1)
		t.eq(roster:revive(b), false) -- not recoverable any more
		-- once the squad is out, nobody comes back
		roster:markRecoverable(a)
		roster:eliminate(b)
		roster:eliminate(squad.members[3])
		t.eq(squad.alive, false)
		t.eq(roster:revive(a), false)
		t.eq(roster:finalizeRecoverable(a), true)
		t.eq(roster:finalizeRecoverable(a), false)
	end)

	t.test("getByModel finds the combatant that owns a model", function()
		local roster, squad = squadOf(2)
		t.eq(roster:getByModel(squad.members[2].model), squad.members[2])
		t.eq(roster:getByModel(Instance.new("Model")), nil)
		t.eq(roster:getByModel(nil), nil)
	end)

	-- ─── Combat interceptor ─────────────────────────────────────────────────
	local function character(tier: number)
		local model = Instance.new("Model")
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		humanoid.Parent = model
		Combat.setupCharacter(model, tier)
		return model, humanoid
	end

	t.test("lethal damage downs instead of killing when the interceptor says so", function()
		local model, humanoid = character(2)
		local downedFired, diedFired = 0, 0
		local c1 = Combat.Downed:Connect(function(victim)
			t.eq(victim, model)
			downedFired += 1
		end)
		local c2 = Combat.Died:Connect(function()
			diedFired += 1
		end)
		Combat.setLethalInterceptor(function()
			return true
		end)
		local r = Combat.applyDamage(model, 1000, { source = "Weapon" })
		t.eq(r.downed, true)
		t.eq(r.killed, false)
		t.eq(humanoid.Health, DownedConfig.HealthPool)
		t.eq(model:GetAttribute("Shield"), 0)
		t.eq(downedFired, 1)
		t.eq(diedFired, 0)
		-- A downed character takes damage on its pool, bypassing shields; 0 is a normal death.
		model:SetAttribute(DownedShared.CharacterAttributes.Downed, true)
		model:SetAttribute("Shield", 50)
		local hit = Combat.applyDamage(model, 30, { source = "Weapon" })
		t.eq(hit.healthDamage, 30)
		t.eq(model:GetAttribute("Shield"), 50)
		t.eq(humanoid.Health, 70)
		local finish = Combat.applyDamage(model, 500, { source = "Weapon" })
		t.eq(finish.killed, true)
		t.eq(finish.downed, false)
		t.eq(humanoid.Health, 0)
		t.eq(diedFired, 1)
		t.eq(downedFired, 1)
		Combat.setLethalInterceptor(nil)
		c1:Disconnect()
		c2:Disconnect()
	end)

	t.test("without an interceptor, or when it says no, lethal damage kills", function()
		local model, humanoid = character(0)
		Combat.setLethalInterceptor(function()
			return false
		end)
		local r = Combat.applyDamage(model, 500)
		t.eq(r.killed, true)
		t.eq(humanoid.Health, 0)
		Combat.setLethalInterceptor(nil)
		local model2, humanoid2 = character(0)
		t.eq(Combat.applyDamage(model2, 500).killed, true)
		t.eq(humanoid2.Health, 0)
	end)

	t.test("non-lethal damage never asks the interceptor", function()
		local model, humanoid = character(0)
		local asked = 0
		Combat.setLethalInterceptor(function()
			asked += 1
			return true
		end)
		Combat.applyDamage(model, 40)
		t.eq(asked, 0)
		t.eq(humanoid.Health, 60)
		Combat.setLethalInterceptor(nil)
	end)

	t.test("invulnerable characters take no damage", function()
		local model, humanoid = character(0)
		model:SetAttribute(DownedShared.CharacterAttributes.Invulnerable, true)
		t.eq(Combat.applyDamage(model, 50), nil)
		t.eq(humanoid.Health, 100)
		model:SetAttribute(DownedShared.CharacterAttributes.Invulnerable, false)
		t.eq(Combat.applyDamage(model, 50).healthDamage, 50)
	end)
end
