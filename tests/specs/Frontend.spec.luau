-- Frontend: presentation data is complete, poses blend correctly, the hangar builds
-- inside its bounds, and match statistics count only what happened.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local Env = require("../lib/Env")
	local Legends = place.require(place.find("ReplicatedStorage.Shared.Abilities.Legends"))
	local GunplayConfig = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))
	local Brand = place.require(place.find("ReplicatedStorage.Shared.Brand.Brand"))
	local Presentation = place.require(place.find("ReplicatedStorage.Shared.Frontend.LegendPresentation"))
	local HangarLayout = place.require(place.find("ReplicatedStorage.Shared.Frontend.HangarLayout"))
	local Gate = place.require(place.find("ReplicatedStorage.Shared.Frontend.PresentationGate"))
	local Zones = place.require(place.find("ReplicatedStorage.Shared.Graphics.LightingZones"))
	local HeroPoses =
		place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Frontend.HeroPoses"))

	t.test("every legend has a presentation with a real pose and intro", function()
		for _, id in Legends.order do
			local look = Presentation.get(id)
			t.ok(look.bio ~= "", `{id} has a biography`)
			t.ok(HeroPoses.Poses[look.pose] ~= nil, `{id} pose {look.pose} exists`)
			t.ok(HeroPoses.Intros[look.intro] ~= nil, `{id} intro {look.intro} exists`)
			t.ok(look.camera.screenX > 0 and look.camera.screenX < 1, `{id} framing on screen`)
		end
	end)

	t.test("intros are short and end on the legend's pose", function()
		for _, id in Legends.order do
			local look = Presentation.get(id)
			local frames = HeroPoses.Intros[look.intro]
			local last = frames[#frames]
			t.ok(last.t <= 1.5, `{id} intro is {last.t}s (max 1.5)`)
			local pose, done = HeroPoses.sample(frames, last.t + 1)
			t.ok(done, `{id} intro finishes`)
			t.ok(pose == HeroPoses.Poses[look.pose], `{id} intro ends on {look.pose}`)
		end
	end)

	t.test("pose blending and idle", function()
		local a = { Waist = Vector3.new(10, 0, 0) }
		local b = { Neck = Vector3.new(0, 20, 0) }
		local mid = HeroPoses.blend(a, b, 0.5)
		t.ok((mid.Waist - Vector3.new(5, 0, 0)).Magnitude < 1e-6, "missing joints blend toward zero")
		t.ok((mid.Neck - Vector3.new(0, 10, 0)).Magnitude < 1e-6, "new joints blend from zero")
		t.ok(HeroPoses.idle(a, 3, 0) == a, "reduced motion: idle adds nothing")
		local events = HeroPoses.events(HeroPoses.Intros.Dash, 0, 2)
		t.eq(#events, 1, "Dash fires one event")
	end)

	t.test("every weapon has a manufacturer and every class a role mark", function()
		for id in GunplayConfig.Weapons do
			local maker = Brand.WeaponMaker[id]
			t.ok(maker ~= nil and Brand.Manufacturers[maker] ~= nil, `{id} has a maker`)
		end
		for _, id in Legends.order do
			local legend = Legends.get(id)
			t.ok(Brand.RoleSymbols[legend.class] ~= nil, `{legend.class} has a role mark`)
		end
		t.ok(#Brand.Tips >= 5, "loading tips exist")
	end)

	t.test("presentation lighting profile exists", function()
		t.ok(Zones.Profiles.Presentation ~= nil, "Presentation profile")
	end)

	t.test("presentation gate toggles and signals", function()
		local seen = {}
		Gate.Changed:Connect(function(value)
			table.insert(seen, value)
		end)
		Gate.set(true)
		Gate.set(true)
		Gate.set(false)
		t.eq(#seen, 2, "fires only on change")
		t.eq(Gate.active, false, "ends inactive")
	end)

	t.test("hangar builds inside its own bounds with a sane part count", function()
		local Hangar = place.require(place.find("ServerScriptService.Server.Frontend.Hangar"))
		local folder = Hangar.build()
		t.ok(
			folder.ModelStreamingMode == roblox.Enum.ModelStreamingMode.Persistent,
			"hangar is Persistent (it must never stream out)"
		)
		local parts, lights, screens = 0, 0, 0
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				if d:GetAttribute("Screen") then
					screens += 1
				end
			elseif d:IsA("Light") then
				lights += 1
			end
		end
		print(`    hangar: {parts} parts, {lights} lights`)
		t.ok(parts > 200 and parts < 2500, `{parts} parts`)
		t.ok(lights < 60, `{lights} lights`)
		t.eq(screens, 3, "three wall screens")
		local stage = folder:FindFirstChild("HeroStage")
		t.ok(stage and stage:FindFirstChild("PlatformRing"), "platform ring")
		for _, name in { "KeyLight", "FillLight", "RimLight", "RimLight2" } do
			t.ok(stage:FindFirstChild(name) ~= nil, `{name} present`)
		end
		local zone = folder:FindFirstChild("PresentationZone")
		t.ok(zone and zone:GetAttribute("Profile") == "Presentation", "lighting zone")
		-- The hall (not the vista) stays near the origin.
		local origin = HangarLayout.Origin.Position
		local shell = folder:FindFirstChild("Shell")
		for _, d in shell:GetDescendants() do
			if d:IsA("BasePart") then
				local offset = d.CFrame.Position - origin
				t.ok(math.abs(offset.X) < 60 and math.abs(offset.Z) < 60, `{d.Name} inside the hall`)
			end
		end
		-- Far from the playable map and the other build sites.
		t.ok((origin - Vector3.new(0, 0, 9000)).Magnitude > 5000, "away from the match map")
		t.ok((origin - Vector3.new(-1500, 40, 200)).Magnitude > 3000, "away from Coil Station")
	end)

	t.test("match stats count kills, damage and survival only for players in the match", function()
		local MatchStats = place.require(place.find("ServerScriptService.Server.Match.MatchStats"))
		local a = roblox.Instance.new("Folder")
		local b = roblox.Instance.new("Folder")
		a.Parent = place.game:GetService("Players")
		b.Parent = place.game:GetService("Players")
		Env.state.serverTime = 1000
		MatchStats.begin({ a :: any })
		t.eq(a:GetAttribute("StatKills"), 0, "kills reset")
		t.eq(a:GetAttribute("StatDamage"), 0, "damage reset")
		t.eq(b:GetAttribute("StatKills"), nil, "outsiders untouched")
		Env.state.serverTime = 1095
		MatchStats.out(a :: any)
		t.eq(a:GetAttribute("StatSurvived"), 95, "survival time frozen at elimination")
		Env.state.serverTime = 1200
		MatchStats.finish()
		t.eq(a:GetAttribute("StatSurvived"), 95, "finish keeps the elimination time")
	end)

	t.test("no two siblings share a name when one is a script or folder", function()
		-- A Script named like a sibling Folder makes script.Parent.<Name> ambiguous
		-- (this once stopped the main menu hangar from being built).
		local clashes = {}
		for _, inst in place.game:GetDescendants() do
			local seen = {}
			for _, child in inst:GetChildren() do
				local other = seen[child.Name]
				if other and (child:IsA("LuaSourceContainer") or other:IsA("LuaSourceContainer")) then
					table.insert(
						clashes,
						`{inst:GetFullName()}.{child.Name} ({child.ClassName} / {other.ClassName})`
					)
				end
				seen[child.Name] = child
			end
		end
		t.ok(#clashes == 0, table.concat(clashes, "; "))
	end)
end
