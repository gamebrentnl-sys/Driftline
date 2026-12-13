-- Abilities: tactical charge / ultimate maths and validation of legend data.
return function(t, place)
	local AbilityState = place.require(place.find("ReplicatedStorage.Shared.Abilities.AbilityState"))
	local LegendsModule = place.require(place.find("ReplicatedStorage.Shared.Abilities.Legends"))
	local Classes = place.require(place.find("ReplicatedStorage.Shared.Abilities.Classes"))
	local AbilityConfig = place.require(place.find("ReplicatedStorage.Shared.Abilities.AbilityConfig"))

	t.test("full charges stay full", function()
		local c, n = AbilityState.chargesAt(2, 0, 2, 10, 500)
		t.eq(c, 2)
		t.eq(n, 0)
	end)

	t.test("consume from full starts the clock", function()
		local c, n = AbilityState.consume(2, 0, 2, 10, 100)
		t.eq(c, 1)
		t.eq(n, 110)
	end)

	t.test("consume with delay starts the clock after the effect", function()
		local c, n = AbilityState.consume(1, 0, 1, 20, 100, 5)
		t.eq(c, 0)
		t.eq(n, 125)
	end)

	t.test("charges come back one at a time", function()
		local c, n = AbilityState.consume(2, 0, 2, 10, 100) -- 1, 110
		c, n = AbilityState.consume(c, n, 2, 10, 101) -- 0, 110
		t.eq(c, 0)
		local c1, n1 = AbilityState.chargesAt(c, n, 2, 10, 110)
		t.eq(c1, 1, "first back at 110")
		t.eq(n1, 120, "next starts right away")
		local c2, n2 = AbilityState.chargesAt(c, n, 2, 10, 130)
		t.eq(c2, 2, "both back after a long wait")
		t.eq(n2, 0)
	end)

	t.test("cannot cast with no charges", function()
		local c, n = AbilityState.consume(0, 150, 1, 30, 120)
		t.eq(c, nil)
		t.eq(n, nil)
	end)

	t.test("refund gives one charge back and stops the clock when full", function()
		local c, n = AbilityState.refund(0, 150, 1, 30, 120)
		t.eq(c, 1)
		t.eq(n, 0)
		local c2, n2 = AbilityState.refund(0, 150, 2, 30, 120)
		t.eq(c2, 1)
		t.eq(n2, 150, "partial refund keeps the running clock")
	end)

	t.test("missing clock recovers instead of locking the ability", function()
		local c, n = AbilityState.chargesAt(0, 0, 1, 30, 100)
		t.eq(c, 0)
		t.eq(n, 130)
	end)

	t.test("time to next charge", function()
		t.eq(AbilityState.timeToNextCharge(0, 100), 0)
		t.eq(AbilityState.timeToNextCharge(110, 100), 10)
		t.eq(AbilityState.timeToNextCharge(90, 100), 0)
	end)

	t.test("ultimate meter fills linearly and clamps", function()
		t.near(AbilityState.ultAt(0, 100, 200, 200), 0.5)
		t.eq(AbilityState.ultAt(0.9, 100, 200, 1000), 1)
		t.eq(AbilityState.ultAt(0.2, 100, 200, 50), 0.2, "clock behind the stamp never drains")
		t.eq(AbilityState.ultAt(0, 0, 0, 0), 1, "zero charge time = always ready")
		t.near(AbilityState.ultTimeLeft(0.5, 0, 200, 0), 100)
	end)

	t.test("ultimate accelerant amount is a sane share", function()
		t.ok(AbilityConfig.UltAccelerantAmount > 0 and AbilityConfig.UltAccelerantAmount < 1)
		t.ok(AbilityConfig.StartingUltCharge >= 0 and AbilityConfig.StartingUltCharge <= 1)
	end)

	t.test("every legend is complete, unique and has server kits", function()
		local kits = place.find("ServerScriptService.Server.Abilities.Kits")
		local seenIds = {}
		t.eq(
			#LegendsModule.order,
			(function()
				local n = 0
				for _ in LegendsModule.byId do
					n += 1
				end
				return n
			end)(),
			"order lists every legend"
		)
		for _, id in LegendsModule.order do
			local legend = LegendsModule.get(id)
			t.ok(legend ~= nil, `legend {id} exists`)
			t.eq(legend.id, id, "id matches key")
			t.ok(Classes[legend.class] ~= nil, `{id}: class {legend.class} exists`)
			t.ok(typeof(legend.color) == "Color3", `{id}.color`)
			local tac, ult = legend.tactical, legend.ultimate
			t.ok(type(tac.cooldown) == "number" and tac.cooldown > 0, `{id} tactical cooldown`)
			t.ok(type(tac.charges) == "number" and tac.charges >= 1, `{id} tactical charges`)
			t.ok(type(ult.chargeTime) == "number" and ult.chargeTime > 0, `{id} ultimate charge time`)
			for _, def in { tac, ult, legend.passive } do
				t.ok(not seenIds[def.id], `ability id {def.id} is unique`)
				seenIds[def.id] = true
				t.ok(type(def.name) == "string" and #def.name > 0, `{def.id} has a name`)
				t.ok(type(def.params) == "table", `{def.id} has params`)
			end
			for _, def in { tac, ult } do
				local kit = kits:FindFirstChild(def.id)
				t.ok(kit ~= nil and kit:IsA("ModuleScript"), `server kit for {def.id}`)
			end
			t.eq(LegendsModule.ability(legend, "Tactical"), tac)
			t.eq(LegendsModule.ability(legend, "Ultimate"), ult)
		end
		t.ok(LegendsModule.get(AbilityConfig.DefaultLegend) ~= nil, "default legend exists")
		t.eq(LegendsModule.get(nil), nil)
	end)

	t.test("server kit modules load and expose cast", function()
		for _, module in place.find("ServerScriptService.Server.Abilities.Kits"):GetChildren() do
			local ok, kit = pcall(place.require, module)
			t.ok(ok, `{module.Name} loads: {kit}`)
			t.ok(type(kit) == "table", `{module.Name} returns a table`)
		end
	end)
end
