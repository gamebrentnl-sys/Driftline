-- HUD config sanity and its links to the world (minimap zones).
return function(t, place)
	local Hud = place.require(place.find("ReplicatedStorage.Shared.Hud.HudConfig"))

	t.test("scale limits and sizes are sane", function()
		t.ok(Hud.ReferenceHeight > 0)
		t.ok(Hud.MinScale > 0 and Hud.MinScale <= 1 and Hud.MaxScale >= 1, "min <= 1 <= max")
		t.ok(Hud.Minimap.SizePx > 0 and Hud.Minimap.RangeStuds > 0)
		t.ok(Hud.Minimap.MaxParts > 0, "minimap has a part cap")
		t.ok(Hud.Compass.DegreesVisible > 0 and Hud.Compass.DegreesVisible <= 360)
		t.ok(Hud.Damage.LowHealthFraction > 0 and Hud.Damage.LowHealthFraction < 1)
		t.ok(Hud.Damage.MaxIndicators >= 1)
	end)

	t.test("minimap zones name instances some server script creates", function()
		-- Zones are found by name in Workspace at runtime. A renamed POI silently
		-- breaks its minimap, so check the name is assigned somewhere in server code.
		local sources = {}
		for _, instance in place.find("ServerScriptService.Server"):GetDescendants() do
			if instance:IsA("LuaSourceContainer") then
				table.insert(sources, instance.Source)
			end
		end
		local all = table.concat(sources, "\n")
		for _, zone in Hud.Minimap.Zones do
			t.ok(string.find(all, `"{zone.name}"`, 1, true) ~= nil, `a server script names "{zone.name}"`)
			t.ok(zone.range > 0, `{zone.name} range`)
		end
	end)

	t.test("compass: 0 is north (+Z), 90 east (+X), 180 south (-Z)", function()
		local roblox = require("@lune/roblox")
		local Compass = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Hud.Compass"))
		t.near(Compass.headingOf(roblox.Vector3.new(0, 0, 1)), 0, 0.001)
		t.near(Compass.headingOf(roblox.Vector3.new(1, 0, 0)), 90, 0.001)
		t.near(Compass.headingOf(roblox.Vector3.new(0, 0, -1)), 180, 0.001)
		t.near(Compass.headingOf(roblox.Vector3.new(-1, 0, 0)), 270, 0.001)
	end)

	t.test("debug overlay is off for normal players by default", function()
		t.eq(Hud.Debug.AllowEveryone, false)
		t.eq(Hud.Debug.StartVisible, false)
	end)
end
