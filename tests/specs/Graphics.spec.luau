-- Graphics presets and quality tiers: data validation and tier logic.
local roblox = require("@lune/roblox")

return function(t, place)
	local Presets = place.require(place.find("ReplicatedStorage.Shared.Graphics.LightingPresets"))
	local Quality = place.require(place.find("ReplicatedStorage.Shared.Graphics.GraphicsQuality"))
	local Env = require("../lib/Env")

	local function range(value, lo, hi, label)
		t.ok(type(value) == "number" and value >= lo and value <= hi, `{label} = {value} within {lo}-{hi}`)
	end

	t.test("default and cycle order name real presets", function()
		t.ok(Presets.Presets[Presets.Default] ~= nil, "default exists")
		for _, name in Presets.Order do
			t.ok(Presets.Presets[name] ~= nil, `{name} exists`)
		end
		for name in Presets.Presets do
			t.ok(table.find(Presets.Order, name) ~= nil, `{name} is reachable with ]`)
		end
	end)

	t.test("every preset has values Roblox accepts", function()
		for name, p in Presets.Presets do
			range(p.ClockTime, 0, 24, `{name}.ClockTime`)
			range(p.GeographicLatitude, -90, 90, `{name}.GeographicLatitude`)
			range(p.Brightness, 0, 10, `{name}.Brightness`)
			range(p.ExposureCompensation, -3, 3, `{name}.ExposureCompensation`)
			range(p.ShadowSoftness, 0, 1, `{name}.ShadowSoftness`)
			range(p.EnvironmentDiffuseScale, 0, 1, `{name}.EnvironmentDiffuseScale`)
			range(p.EnvironmentSpecularScale, 0, 1, `{name}.EnvironmentSpecularScale`)
			for _, field in { "Ambient", "OutdoorAmbient", "ColorShiftTop", "ColorShiftBottom" } do
				t.ok(typeof(p[field]) == "Color3", `{name}.{field} is a Color3`)
			end
			local a = p.Atmosphere
			range(a.Density, 0, 1, `{name}.Atmosphere.Density`)
			range(a.Offset, 0, 1, `{name}.Atmosphere.Offset`)
			range(a.Glare, 0, 10, `{name}.Atmosphere.Glare`)
			range(a.Haze, 0, 10, `{name}.Atmosphere.Haze`)
			t.ok(typeof(a.Color) == "Color3" and typeof(a.Decay) == "Color3", `{name} atmosphere colours`)
			range(p.Sky.SunAngularSize, 0, 60, `{name}.Sky.SunAngularSize`)
			range(p.Sky.StarCount, 0, 5000, `{name}.Sky.StarCount`)
			local post = p.Post
			range(post.Bloom.Intensity, 0, 1, `{name}.Bloom.Intensity`)
			range(post.Bloom.Size, 0, 56, `{name}.Bloom.Size`)
			range(post.Bloom.Threshold, 0, 4, `{name}.Bloom.Threshold`)
			range(post.ColorCorrection.Saturation, -1, 1, `{name}.Saturation`)
			range(post.ColorCorrection.Contrast, -1, 1, `{name}.Contrast`)
			range(post.SunRays.Intensity, 0, 1, `{name}.SunRays.Intensity`)
			range(post.SunRays.Spread, 0, 1, `{name}.SunRays.Spread`)
			if p.Clouds then
				range(p.Clouds.Cover, 0, 1, `{name}.Clouds.Cover`)
				range(p.Clouds.Density, 0, 1, `{name}.Clouds.Density`)
			end
		end
	end)

	t.test("unknown preset falls back to the default with a warning", function()
		local before = #Env.state.warnings
		t.eq(Presets.get("DoesNotExist"), Presets.Presets[Presets.Default])
		t.eq(#Env.state.warnings, before + 1)
	end)

	t.test("every quality tier is defined and ordered", function()
		for _, tier in Quality.Order do
			local s = Quality.Tiers[tier]
			t.ok(s ~= nil, `{tier} exists`)
			for _, field in { "BloomScale", "SunRaysScale", "EffectScale", "ShadowLights" } do
				t.ok(type(s[field]) == "number" and s[field] >= 0, `{tier}.{field}`)
			end
		end
		-- Lower tiers never cost more than higher ones.
		local chain = { "Ultra", "High", "Medium", "Low" }
		for i = 2, #chain do
			local hi, lo = Quality.Tiers[chain[i - 1]], Quality.Tiers[chain[i]]
			t.ok(lo.EffectScale <= hi.EffectScale, `{chain[i]} effects <= {chain[i - 1]}`)
			t.ok(lo.BloomScale <= hi.BloomScale, `{chain[i]} bloom <= {chain[i - 1]}`)
			t.ok(lo.ShadowLights <= hi.ShadowLights, `{chain[i]} shadow lights <= {chain[i - 1]}`)
		end
		t.eq(Quality.Tiers.Low.Decor, false)
		for _, tier in Quality.Order do
			t.ok(Quality.Tiers[tier].ShadowLights <= 12, `{tier} shadow lights capped at 12`)
		end
	end)

	t.test("graphics slider maps 1-10 onto tiers", function()
		local expected =
			{ "Low", "Low", "Low", "Medium", "Medium", "Medium", "High", "High", "Ultra", "Ultra" }
		for level = 1, 10 do
			t.eq(Quality.tierFromLevel(level), expected[level], `level {level}`)
		end
	end)

	t.test("lower() steps down and stops at Low", function()
		t.eq(Quality.lower("Cinematic"), "Ultra")
		t.eq(Quality.lower("Ultra"), "High")
		t.eq(Quality.lower("High"), "Medium")
		t.eq(Quality.lower("Medium"), "Low")
		t.eq(Quality.lower("Low"), "Low")
	end)

	t.test("next() cycles through every tier", function()
		local seen, tier = {}, Quality.Order[1]
		for _ = 1, #Quality.Order do
			seen[tier] = true
			tier = Quality.next(tier)
		end
		t.eq(tier, Quality.Order[1], "back to the start")
		for _, name in Quality.Order do
			t.ok(seen[name], `{name} visited`)
		end
	end)

	t.test("effectScale reads the player attribute", function()
		t.eq(Quality.effectScale(nil), 1)
		local player = roblox.Instance.new("Folder") -- stands in for a Player (attributes only)
		t.eq(Quality.effectScale(player), 1)
		player:SetAttribute(Quality.Attribute, "Low")
		t.eq(Quality.effectScale(player), Quality.Tiers.Low.EffectScale)
		player:SetAttribute(Quality.Attribute, "Nonsense")
		t.eq(Quality.effectScale(player), 1)
	end)

	t.test("frame-rate fallback numbers are sane", function()
		t.ok(Quality.LowFpsThreshold > 0 and Quality.LowFpsThreshold < 60)
		t.ok(Quality.LowFpsSeconds > 0 and Quality.WarmupSeconds >= 0)
	end)
	t.test(
		"photo cameras: Coil Station, lobby, Proving Yard and benchmark shots, distinct names, valid values",
		function()
			local PhotoCams = place.require(place.find("ReplicatedStorage.Shared.Graphics.PhotoCams"))
			local list = PhotoCams.flatten()
			t.eq(#list, 18, "five Coil Station + two lobby + four Proving Yard + seven benchmark shots")
			local seen = {}
			for _, entry in list do
				t.ok(not seen[entry.cam.name], `{entry.cam.name} is unique`)
				seen[entry.cam.name] = true
				t.ok(entry.cam.eye ~= entry.cam.target, `{entry.cam.name} looks somewhere`)
			end
			t.eq(list[1].cam.name, "corridor")
			t.eq(list[5].cam.name, "control_room")
			t.eq(list[6].cam.name, "lineup")
			t.eq(list[6].set.id, "Lobby")
			t.eq(list[8].cam.name, "yard_firing_line")
			t.eq(list[11].cam.name, "yard_overview")
			t.eq(list[8].set.originFolder, "DriftlineProvingYard")
			t.eq(list[12].cam.name, "bench_hero")
			t.eq(list[12].set.originFolder, "AAA_VisualBenchmark")
			range(PhotoCams.FieldOfView, 30, 120, "FieldOfView")
		end
	)
	t.test("interior zone profiles are low-ambient, desaturated and prioritise lighting quality", function()
		local Zones = place.require(place.find("ReplicatedStorage.Shared.Graphics.LightingZones"))
		for _, name in { "Interior", "Corridor", "ReactorHall", "ControlRoom" } do
			local p = Zones.Profiles[name]
			t.ok(p ~= nil, `{name} exists`)
			t.ok(p.ExposureOffset > -3 and p.ExposureOffset < 3, `{name} exposure offset in a sane range`)
			t.ok(p.Saturation < 0, `{name} saturation is negative`)
			t.ok(p.Ambient.R < 0.3 and p.Ambient.G < 0.3 and p.Ambient.B < 0.3, `{name} ambient stays low`)
			t.ok(p.Bloom.Threshold >= 1.5, `{name} bloom only on real emitters`)
			t.eq(p.PrioritizeLightingQuality, true, `{name} prioritises lighting quality`)
		end
		t.eq(Zones.Profiles.BrightInterior.ExposureOffset, 0.1, "BrightInterior untouched")
		t.eq(Zones.Profiles.Presentation.ExposureOffset, 0.15, "Presentation untouched")
		local a = Zones.Profiles.ReactorHall.Atmosphere
		t.ok(a ~= nil and a.Density == 0.32, "hall haze present")
	end)
	t.test("interior tuning assigns every light to exactly one room", function()
		local Tuning = place.require(place.find("ServerScriptService.Server.Interior.Tuning"))
		t.eq(Tuning.roomFor("Fixture", 0, 0, 64, 96), "Hall")
		t.eq(Tuning.roomFor("CorridorLamp", 0, -60, 64, 96), "Corridor")
		t.eq(Tuning.roomFor("Fixture", -43, 5, 64, 96), "ControlRoom")
		t.eq(Tuning.roomFor("CoreLight", 0, -16, 64, 96), "Energy")
		t.eq(Tuning.roomFor("LightSource", -14, 14, 64, 96), "Energy")
	end)
end
