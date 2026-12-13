-- Icon atlas data (spec 12 section 10.1 item 4).
return function(t, place)
	local IconAtlas = place.require(place.find("ReplicatedStorage.Shared.Ui.IconAtlas"))

	t.test("atlas id is empty or an rbxassetid", function()
		t.ok(
			IconAtlas.AtlasId == "" or string.match(IconAtlas.AtlasId, "^rbxassetid://%d+$") ~= nil,
			"AtlasId format"
		)
	end)

	t.test("cells are unique and inside the atlas", function()
		local seen = {}
		local count = 0
		for id, index in IconAtlas.Cells do
			count += 1
			t.ok(index >= 0 and index < 256, `{id} cell {index} < 256`)
			t.ok(index < IconAtlas.Columns * IconAtlas.Columns)
			t.ok(seen[index] == nil, `{id} shares cell {index} with {seen[index]}`)
			seen[index] = id
		end
		t.ok(count >= 60, `at least 60 icons (found {count})`)
		t.ok(IconAtlas.Cells.ability_unknown ~= nil, "fallback icon exists")
	end)

	t.test("every icon id used in HUD code exists", function()
		-- Icon ids written as Icon.new(parent, "id", ...) or addKill weapon ids.
		local used = {}
		for _, instance in place.find("StarterPlayer.StarterPlayerScripts.Client"):GetDescendants() do
			if instance:IsA("LuaSourceContainer") then
				for id in string.gmatch(instance.Source, 'Icon%.new%([^,]+,%s*"([%w_]+)"%s*[,)]') do
					used[id] = instance.Name
				end
			end
		end
		for id, where in used do
			t.ok(IconAtlas.Cells[id] ~= nil, `icon "{id}" used in {where} exists in the atlas`)
		end
	end)

	t.test("ammo glyphs exist for every ammo type", function()
		local ItemCatalog = place.require(place.find("ReplicatedStorage.Shared.Loot.ItemCatalog"))
		for _, ammoType in ItemCatalog.AmmoTypes do
			t.ok(IconAtlas.Cells["ammo_" .. string.lower(ammoType)] ~= nil, `ammo_{string.lower(ammoType)}`)
		end
	end)

	t.test("every ability id with line art has an atlas icon", function()
		local Icons = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Hud.Icons"))
		for id in Icons.Definitions do
			if string.sub(id, 1, 4) ~= "Ping" and id ~= "Fallback" and id ~= "coil_station" then
				t.ok(IconAtlas.Cells[id] ~= nil, `ability icon {id}`)
			end
		end
	end)
end
