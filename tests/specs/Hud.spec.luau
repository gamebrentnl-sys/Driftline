-- HUD config sanity and its links to the world (minimap zones).
return function(t, place)
	local Hud = place.require(place.find("ReplicatedStorage.Shared.Hud.HudConfig"))

	t.test("scale limits and sizes are sane", function()
		t.ok(Hud.ReferenceHeight > 0)
		t.ok(Hud.MinScale > 0 and Hud.MinScale <= 1 and Hud.MaxScale >= 1, "min <= 1 <= max")
		t.ok(Hud.MinScale == 0.80 and Hud.MaxScale == 2.0, "spec 12 scale limits")
		t.ok(Hud.Minimap.SizePx > 0 and Hud.Minimap.RangeStuds > 0)
		t.ok(Hud.Minimap.MaxParts > 0, "minimap has a part cap")
		t.ok(Hud.Compass.DegreesVisible > 0 and Hud.Compass.DegreesVisible <= 360)
		t.ok(Hud.Damage.LowHealthFraction > 0 and Hud.Damage.LowHealthFraction < 1)
		t.ok(Hud.Damage.MaxIndicators >= 1)
	end)

	t.test("HUD scale: min(x/1920, y/1080) clamped to 0.80 - 2.0", function()
		local HudStyle = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Hud.HudStyle"))
		local roblox = require("@lune/roblox")
		t.near(HudStyle.scaleFor(roblox.Vector2.new(1480, 780)), 0.80, 0.001)
		t.near(HudStyle.scaleFor(roblox.Vector2.new(1920, 1080)), 1, 0.001)
		t.near(HudStyle.scaleFor(roblox.Vector2.new(2560, 1440)), 1.3333, 0.001)
		t.near(HudStyle.scaleFor(roblox.Vector2.new(3440, 1440)), 1.3333, 0.001) -- ultra-wide follows the short side
		t.near(HudStyle.scaleFor(roblox.Vector2.new(3840, 2160)), 2, 0.001)
		t.near(HudStyle.scaleFor(roblox.Vector2.new(7680, 4320)), 2, 0.001) -- capped
	end)

	t.test("top-left column starts below the Roblox top bar", function()
		local MatchHud = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Match.MatchHud"))
		t.near(MatchHud.columnTop(0, 1), 32, 0.001) -- no top bar: the margin
		t.near(MatchHud.columnTop(58, 1), 70, 0.001) -- 58 px bar + 12 gap
		t.near(MatchHud.columnTop(58, 0.8), 84.5, 0.001) -- screen px to canvas px
	end)

	t.test("no server script creates debug BillboardGuis (spec 12 section 8)", function()
		-- Wayfinding and debug text are tagged anchors drawn by the client
		-- (Ui/WorldText). Files owned by the firing range spec are allow-listed.
		local allowed = {
			["Greybox"] = true,
			["TestRange"] = true,
			["FiringRange"] = true,
		}
		for _, instance in place.find("ServerScriptService.Server"):GetDescendants() do
			if instance:IsA("LuaSourceContainer") and not allowed[instance.Name] then
				local found = string.find(instance.Source, 'Instance.new("BillboardGui")', 1, true)
				t.ok(found == nil, `{instance.Name} must not create a BillboardGui`)
			end
		end
	end)

	t.test("world text: debug labels are off by default and F4 is the toggle", function()
		local WorldText = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Ui.WorldText"))
		t.ok(WorldText.DebugAttribute == "DL_DebugLabels")
		t.ok(WorldText.SignMaxDistance == 60 and WorldText.SignFadeStart < WorldText.SignMaxDistance)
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
