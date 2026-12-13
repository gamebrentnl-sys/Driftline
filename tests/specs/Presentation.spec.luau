-- Presentation systems run on real (data-only) instances: lighting presets on
-- the Lighting service, materials on parts, the view-kick spring, and the
-- movement handoff flag. Includes a repeat-apply leak check.
local roblox = require("@lune/roblox")
local Instance, Vector3, Enum = roblox.Instance, roblox.Vector3, roblox.Enum

return function(t, place)
	local Applier = place.require(place.find("ReplicatedStorage.Shared.Graphics.LightingApplier"))
	local Presets = place.require(place.find("ReplicatedStorage.Shared.Graphics.LightingPresets"))
	local Quality = place.require(place.find("ReplicatedStorage.Shared.Graphics.GraphicsQuality"))
	local Materials = place.require(place.find("ReplicatedStorage.Shared.Graphics.MaterialLibrary"))
	local Spring = place.require(place.find("ReplicatedStorage.Shared.Gunplay.Spring"))
	local Handoff = place.require(place.find("ReplicatedStorage.Shared.Match.MovementHandoff"))
	local Env = require("../lib/Env")

	local lighting = place.game:GetService("Lighting")

	local function countChildren(parent)
		local counts = {}
		for _, child in parent:GetChildren() do
			counts[child.ClassName] = (counts[child.ClassName] or 0) + 1
		end
		return counts
	end

	t.test("every preset applies on every tier without errors", function()
		for _, name in Presets.Order do
			for _, tier in Quality.Order do
				Applier.apply(name, tier)
				t.near(lighting.ClockTime, Presets.Presets[name].ClockTime, 1e-4, `{name}/{tier} ClockTime`)
				t.near(
					lighting.Brightness,
					Presets.Presets[name].Brightness,
					1e-4,
					`{name}/{tier} Brightness`
				)
			end
		end
	end)

	t.test("foreign skies and post effects are replaced, ours are reused", function()
		local foreign = Instance.new("Sky")
		foreign.Name = "OldSky"
		foreign.Parent = lighting
		Applier.apply(Presets.Default, "High")
		t.eq(lighting:FindFirstChild("OldSky"), nil, "foreign Sky removed")
		t.eq(countChildren(lighting).Sky, 1, "exactly one Sky")
		t.eq(countChildren(lighting).Atmosphere, 1, "exactly one Atmosphere")
	end)

	t.test("re-applying 50 times never adds instances (no leak)", function()
		Applier.apply(Presets.Default, "High")
		local before = #lighting:GetDescendants()
		for i = 1, 50 do
			Applier.apply(Presets.Order[(i % #Presets.Order) + 1], Quality.Order[(i % #Quality.Order) + 1])
		end
		Applier.apply(Presets.Default, "High")
		t.eq(#lighting:GetDescendants(), before)
	end)

	t.test("Low tier turns bloom and sun rays off; High turns them on", function()
		Applier.apply(Presets.Default, "Low")
		t.eq(lighting:FindFirstChild("DriftlineBloomEffect").Enabled, false)
		t.eq(lighting:FindFirstChild("DriftlineSunRaysEffect").Enabled, false)
		Applier.apply(Presets.Default, "High")
		t.eq(lighting:FindFirstChild("DriftlineBloomEffect").Enabled, true)
	end)

	t.test("material library: valid bases, fallback without imported variants", function()
		for name, entry in Materials.Materials do
			t.ok(typeof(entry.Base) == "EnumItem", `{name}.Base is an Enum.Material`)
		end
		local part = Instance.new("Part")
		local applied = Materials.apply(part, "Concrete")
		t.eq(applied, false, "no MaterialVariant in the test place")
		t.eq(part.Material, Enum.Material.Concrete)
		local before = #Env.state.warnings
		t.eq(Materials.apply(part, "NoSuchMaterial"), false)
		t.eq(#Env.state.warnings, before + 1, "unknown material warns")
	end)

	t.test("spring returns to rest and stays stable at low frame rates", function()
		local s = Spring.new(16, 0.65)
		s:impulse(Vector3.new(0, 10, 0))
		local peak = 0
		for _ = 1, 120 do
			peak = math.max(peak, s:step(1 / 60).Magnitude)
		end
		t.ok(peak > 0, "impulse moves it")
		t.ok(s.value.Magnitude < 1e-3, "settles within 2 s")
		local slow = Spring.new(16, 0.65)
		slow:impulse(Vector3.new(0, 10, 0))
		for _ = 1, 20 do
			local v = slow:step(0.25) -- 4 fps hitch
			t.ok(v.Magnitude == v.Magnitude and v.Magnitude < 10, "no explosion or NaN")
		end
	end)

	t.test("movement handoff flag round-trips", function()
		local character = Instance.new("Model")
		t.eq(Handoff.isSuspended(character), false)
		t.eq(Handoff.isSuspended(nil), false)
		Handoff.set(character, "Skydive")
		t.eq(Handoff.isSuspended(character), true)
		t.eq(Handoff.reason(character), "Skydive")
		Handoff.set(character, nil)
		t.eq(Handoff.isSuspended(character), false)
		t.eq(Handoff.reason(character), nil)
	end)
end
