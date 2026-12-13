-- Characters: hero visual data, the reference rig and the cosmetic pose protocol.
return function(t, place)
	local HeroVisuals = place.require(place.find("ReplicatedStorage.Shared.Characters.HeroVisuals"))
	local ReferenceRig = place.require(place.find("ReplicatedStorage.Shared.Characters.ReferenceRig"))
	local PoseNet = place.require(place.find("ReplicatedStorage.Shared.Characters.PoseNet"))
	local Presentation = place.require(place.find("ReplicatedStorage.Shared.Characters.PresentationConfig"))
	local Legends = place.require(place.find("ReplicatedStorage.Shared.Abilities.Legends"))

	t.test("playable flag matches the live legend list", function()
		for _, id in HeroVisuals.order do
			local hero = HeroVisuals.byId[id]
			t.ok(hero ~= nil, `{id} in order has data`)
			t.eq(hero.playable, Legends.byId[id] ~= nil, `{id} playable flag`)
		end
		for id in Legends.byId do
			t.ok(HeroVisuals.byId[id] ~= nil, `legend {id} has visuals`)
		end
	end)

	t.test("every hero has the looks the meshes and viewmodel use", function()
		local required =
			{ "Suit", "Armor", "Accent", "Energy", "Trim", "Rubber", "Metal", "Visor", "Glove", "Sleeve" }
		for id, hero in HeroVisuals.byId do
			for _, name in required do
				local look = hero.looks[name]
				t.ok(look ~= nil, `{id}.{name} exists`)
				t.ok(typeof(look.Color) == "Color3", `{id}.{name} has a Color3`)
				t.ok(type(look.Material) == "string", `{id}.{name} has a material name`)
			end
		end
	end)

	t.test("hex palette parses", function()
		local gold = HeroVisuals.byId.Kestrel.looks.Accent.Color
		t.near(gold.R * 255, 0xF0, 0.6)
		t.near(gold.G * 255, 0xB0, 0.6)
		t.near(gold.B * 255, 0x3C, 0.6)
	end)

	t.test("look falls back to Kestrel", function()
		t.ok(HeroVisuals.look("Nobody", "Glove") ~= nil)
	end)

	t.test("reference rig has all 15 R15 parts", function()
		local count = 0
		for _, ref in ReferenceRig do
			count += 1
			t.ok(ref.size.X > 0 and ref.size.Y > 0 and ref.size.Z > 0)
		end
		t.eq(count, 15)
	end)

	t.test("pose codes round-trip", function()
		for index, name in PoseNet.States do
			t.eq(PoseNet.Codes[name], index)
		end
	end)

	t.test("full-body stances are on together with the stance hitboxes", function()
		t.eq(Presentation.FullBodyStances, true)
	end)
end
