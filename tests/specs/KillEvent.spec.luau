-- KillEvent: the structured kill-feed line (killer, weapon, kind, headshot) built
-- from the server's damage record, and the client-side validation of it.
local roblox = require("@lune/roblox")
local Instance = roblox.Instance

return function(t, place)
	local KillEvent = place.require(place.find("ReplicatedStorage.Shared.Match.KillEvent"))
	local Combat = place.require(place.find("ServerScriptService.Server.Gunplay.Combat"))

	local NOW = 1000
	local function credit(over)
		local c = {
			attackerName = "Alex",
			attackerUserId = 11,
			weaponId = "Kestrel",
			headshot = false,
			source = "Weapon",
			wasDowned = false,
			at = NOW - 0.2,
		}
		for k, v in over or {} do
			c[k] = v
		end
		return c
	end

	t.test("a shot elimination names the killer, weapon and headshot", function()
		local e = KillEvent.build("Sam", 22, credit({ headshot = true }), false, false, NOW)
		t.eq(e.kind, "kill")
		t.eq(e.killer, "Alex")
		t.eq(e.killerUserId, 11)
		t.eq(e.weaponId, "Kestrel")
		t.eq(e.headshot, true)
		t.eq(e.victim, "Sam")
		t.eq(e.victimUserId, 22)
		t.eq(e.knock, false)
	end)

	t.test("a knockdown is kind knock and flagged", function()
		local e = KillEvent.build("Sam", 22, credit(), true, false, NOW)
		t.eq(e.kind, "knock")
		t.eq(e.knock, true)
		t.eq(e.killer, "Alex")
		t.eq(e.weaponId, "Kestrel")
	end)

	t.test("finishing a downed player is kind finish", function()
		local e = KillEvent.build("Sam", 22, credit({ wasDowned = true }), false, false, NOW)
		t.eq(e.kind, "finish")
		t.eq(e.killer, "Alex")
	end)

	t.test("the ring has no killer and no weapon, even with old credit", function()
		local e = KillEvent.build("Sam", 22, credit(), false, true, NOW)
		t.eq(e.kind, "ring")
		t.eq(e.killer, nil)
		t.eq(e.weaponId, nil)
		t.eq(e.headshot, false)
		local viaSource =
			KillEvent.build("Sam", 22, credit({ source = "Ring", attackerName = nil }), false, false, NOW)
		t.eq(viaSource.kind, "ring")
	end)

	t.test("bleedout and resets credit nobody", function()
		local bleed = KillEvent.build(
			"Sam",
			22,
			credit({ source = "Bleedout", attackerName = nil, wasDowned = true }),
			false,
			false,
			NOW
		)
		t.eq(bleed.kind, "kill")
		t.eq(bleed.killer, nil)
		local none = KillEvent.build("Sam", 22, nil, false, false, NOW)
		t.eq(none.kind, "kill")
		t.eq(none.killer, nil)
	end)

	t.test("stale credit is ignored", function()
		local old =
			KillEvent.build("Sam", 22, credit({ at = NOW - KillEvent.CreditWindow - 1 }), false, false, NOW)
		t.eq(old.killer, nil)
		t.eq(old.weaponId, nil)
		local fresh =
			KillEvent.build("Sam", 22, credit({ at = NOW - KillEvent.CreditWindow + 1 }), false, false, NOW)
		t.eq(fresh.killer, "Alex")
	end)

	t.test("you can't be your own killer", function()
		local e = KillEvent.build("Alex", 11, credit(), false, false, NOW)
		t.eq(e.killer, nil)
		t.eq(e.headshot, false)
	end)

	t.test("a dummy victim has no user id", function()
		local e = KillEvent.build("Dummy", nil, credit(), false, false, NOW)
		t.eq(e.victimUserId, nil)
		t.eq(e.killer, "Alex")
	end)

	t.test("names are trimmed and bad ids dropped", function()
		local e =
			KillEvent.build(string.rep("x", 100), -5, credit({ attackerUserId = 0.5 }), false, false, NOW)
		t.eq(#e.victim, 40)
		t.eq(e.victimUserId, nil)
		t.eq(e.killerUserId, nil)
	end)

	t.test("sanitize accepts a good payload and drops junk", function()
		local good = KillEvent.build("Sam", 22, credit({ headshot = true }), false, false, NOW)
		local clean = KillEvent.sanitize(good)
		t.ok(clean ~= nil, "good payload")
		t.eq(clean.killer, "Alex")
		t.eq(clean.headshot, true)
		t.eq(KillEvent.sanitize(nil), nil)
		t.eq(KillEvent.sanitize("hello"), nil)
		t.eq(KillEvent.sanitize({ victim = "Sam", kind = "explode" }), nil, "unknown kind")
		t.eq(KillEvent.sanitize({ kind = "kill" }), nil, "no victim")
		t.eq(KillEvent.sanitize({ victim = 5, kind = "kill" }), nil, "victim not a string")
	end)

	t.test("sanitize keeps a weapon only when there is a killer", function()
		local noKiller = KillEvent.sanitize({ victim = "Sam", kind = "ring", weaponId = "Kestrel" })
		t.eq(noKiller.weaponId, nil)
		local tooLong = KillEvent.sanitize({
			victim = "Sam",
			killer = "A",
			kind = "kill",
			weaponId = string.rep("w", 99),
		})
		t.eq(tooLong.weaponId, nil)
		local ok = KillEvent.sanitize({ victim = "Sam", killer = "A", kind = "knock", weaponId = "Wisp" })
		t.eq(ok.weaponId, "Wisp")
		t.eq(ok.knock, true)
	end)

	-- ─── Combat's damage record (what MatchService reads for the feed) ──────
	local function character()
		local model = Instance.new("Model")
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		humanoid.Parent = model
		Combat.setupCharacter(model, 0)
		return model
	end

	t.test("Combat records weapon and headshot with every lethal hit", function()
		local model = character()
		local seen = nil
		local connection = Combat.Died:Connect(function(victim)
			seen = Combat.creditFor(victim)
		end)
		Combat.applyDamage(model, 500, { weaponId = "Kestrel", headshot = true, source = "Weapon" })
		t.ok(seen ~= nil, "credit exists when Combat.Died fires")
		t.eq(seen.weaponId, "Kestrel")
		t.eq(seen.headshot, true)
		t.eq(seen.source, "Weapon")
		t.eq(seen.wasDowned, false)
		connection:Disconnect()
	end)

	t.test("Combat.Died and Combat.Downed carry the damage info", function()
		local model = character()
		local downedInfo, diedInfo = nil, nil
		local c1 = Combat.Downed:Connect(function(_, _, _, info)
			downedInfo = info
		end)
		local c2 = Combat.Died:Connect(function(_, _, _, info)
			diedInfo = info
		end)
		Combat.setLethalInterceptor(function()
			return true
		end)
		Combat.applyDamage(model, 500, { weaponId = "Wisp", headshot = true, source = "Weapon" })
		t.ok(downedInfo ~= nil, "knock info")
		t.eq(downedInfo.weaponId, "Wisp")
		t.eq(downedInfo.headshot, true)
		local credit = Combat.creditFor(model)
		t.eq(credit.weaponId, "Wisp")
		-- Now downed: the finishing shot is recorded as a finish on a downed victim.
		model:SetAttribute("DriftlineDowned", true)
		Combat.applyDamage(model, 500, { weaponId = "Breaker", source = "Weapon" })
		t.ok(diedInfo ~= nil, "death info")
		t.eq(diedInfo.weaponId, "Breaker")
		t.eq(Combat.creditFor(model).wasDowned, true)
		Combat.setLethalInterceptor(nil)
		c1:Disconnect()
		c2:Disconnect()
	end)

	t.test("a ring or bleedout death records no weapon", function()
		local model = character()
		Combat.applyDamage(model, 500, { source = "Ring", bypassShield = true })
		local credit = Combat.creditFor(model)
		t.eq(credit.source, "Ring")
		t.eq(credit.weaponId, nil)
		t.eq(credit.attacker, nil)
	end)
end
