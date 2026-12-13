-- Combat.applyDamage on a real (data-only) character Model: shields, health,
-- ring damage, damage-taken passives and the Died event.
local roblox = require("@lune/roblox")
local Instance = roblox.Instance

return function(t, place)
	local Combat = place.require(place.find("ServerScriptService.Server.Gunplay.Combat"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

	local function character(tier: number)
		local model = Instance.new("Model")
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		humanoid.Parent = model
		Combat.setupCharacter(model, tier)
		return model, humanoid
	end

	t.test("setupCharacter fills health and the shield tier", function()
		local model, humanoid = character(3)
		t.eq(humanoid.Health, Config.MaxHealth)
		local shield, max, tier = Combat.getShield(model)
		t.eq(shield, Config.ShieldTiers[3].Capacity)
		t.eq(max, Config.ShieldTiers[3].Capacity)
		t.eq(tier, 3)
	end)

	t.test("weapon damage hits the shield, then health", function()
		local model, humanoid = character(1) -- 50 shield
		local r = Combat.applyDamage(model, 60, { source = "Weapon" })
		t.ok(r ~= nil)
		t.eq(r.shieldDamage, 50)
		t.eq(r.healthDamage, 10)
		t.eq(r.shieldBroken, true)
		t.eq(r.tierBefore, 1)
		t.eq(model:GetAttribute("Shield"), 0)
		t.eq(humanoid.Health, 90)
	end)

	t.test("ring damage bypasses shields and the damage-taken multiplier", function()
		local model, humanoid = character(3)
		model:SetAttribute("DamageTakenMultiplier", 0.5)
		local r = Combat.applyDamage(model, 10, { source = "Ring", bypassShield = true })
		t.eq(r.healthDamage, 10)
		t.eq(model:GetAttribute("Shield"), Config.ShieldTiers[3].Capacity)
		t.eq(humanoid.Health, 90)
	end)

	t.test("DamageTakenMultiplier (Fortified) scales weapon damage", function()
		local model = character(0)
		model:SetAttribute("DamageTakenMultiplier", 0.85)
		local r = Combat.applyDamage(model, 20, { source = "Weapon" })
		t.eq(r.damage, 17)
	end)

	t.test("lethal damage kills once and fires Died", function()
		local model, humanoid = character(0)
		local fired = 0
		local conn = Combat.Died:Connect(function(victim)
			t.eq(victim, model)
			fired += 1
		end)
		local r = Combat.applyDamage(model, 150)
		t.eq(r.killed, true)
		t.eq(humanoid.Health, 0)
		t.eq(fired, 1)
		-- A dead character takes no more damage and does not die twice.
		t.eq(Combat.applyDamage(model, 10), nil)
		t.eq(fired, 1)
		conn:Disconnect()
	end)

	t.test("zero or negative damage is ignored", function()
		local model = character(2)
		t.eq(Combat.applyDamage(model, 0), nil)
		t.eq(Combat.applyDamage(model, -5), nil)
	end)

	t.test("setShield clamps current shield to the new capacity", function()
		local model = character(5) -- 125
		Combat.setShield(model, 1) -- 50, no fill
		t.eq(model:GetAttribute("Shield"), 50)
		Combat.setShield(model, 99) -- unknown tier falls back to tier 0 capacity
		t.eq(model:GetAttribute("MaxShield"), 0)
	end)

	t.test("heal and addShield stop at the maximum and report what was added", function()
		local model, humanoid = character(2) -- 75 shield
		Combat.applyDamage(model, 100, { source = "Weapon" }) -- 75 shield + 25 health
		t.eq(humanoid.Health, 75)
		t.eq(Combat.heal(model, 10), 10)
		t.eq(Combat.heal(model, 100), 15)
		t.eq(humanoid.Health, 100)
		t.eq(Combat.addShield(model, 30), 30)
		t.eq(Combat.addShield(model, 100), 45)
		t.eq(model:GetAttribute("Shield"), 75)
		t.eq(Combat.getArmorTier(model), 2)
	end)
	t.test("addShield does nothing without armor; heal and shield refuse the dead", function()
		local model, humanoid = character(0)
		t.eq(Combat.addShield(model, 25), 0)
		humanoid.Health = 0
		t.eq(Combat.heal(model, 25), 0)
	end)
end
