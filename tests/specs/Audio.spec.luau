-- Audio: voice policy, footstep maths, surfaces, feedback rules, settings, and
-- that every cue points at a sound file that exists (assets/audio/manifest.json).
local fs = require("@lune/fs")
local serde = require("@lune/serde")

return function(t, place)
	local shared = "ReplicatedStorage.Shared.Audio."
	local client = "StarterPlayer.StarterPlayerScripts.Client.Audio."
	local AudioConfig = place.require(place.find(shared .. "AudioConfig"))
	local AudioSettings = place.require(place.find(shared .. "AudioSettings"))
	local SoundLibrary = place.require(place.find(shared .. "SoundLibrary"))
	local VoicePolicy = place.require(place.find(client .. "VoicePolicy"))
	local StepMath = place.require(place.find(client .. "StepMath"))
	local Surfaces = place.require(place.find(client .. "Surfaces"))
	local FeedbackRules = place.require(place.find(client .. "FeedbackRules"))
	local GunplayConfig = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

	local manifest = serde.decode("json", fs.readFile("assets/audio/manifest.json"))
	local files = {}
	for _, entry in manifest.sounds do
		files[entry.name] = entry
	end

	-- ── voice pool ──────────────────────────────────────────────────────────
	local function voice(busy, priority, startedAt, loudness)
		return { busy = busy, priority = priority, startedAt = startedAt, loudness = loudness or 1 }
	end

	t.test("voice policy takes a free voice first", function()
		t.eq(VoicePolicy.choose({ voice(true, 10, 0), voice(false, 0, 0), voice(true, 5, 0) }, 50, 1), 2)
	end)

	t.test("voice policy steals the lowest priority, then quietest, then oldest", function()
		t.eq(VoicePolicy.choose({ voice(true, 40, 0), voice(true, 10, 5), voice(true, 30, 0) }, 50, 9), 2)
		t.eq(VoicePolicy.choose({ voice(true, 10, 0, 0.8), voice(true, 10, 0, 0.2) }, 50, 9), 2)
		t.eq(VoicePolicy.choose({ voice(true, 10, 5), voice(true, 10, 1) }, 50, 9), 2)
	end)

	t.test("voice policy drops a sound that outranks nothing", function()
		t.eq(VoicePolicy.choose({ voice(true, 90, 0), voice(true, 60, 0) }, 60, 1), nil)
	end)

	t.test("distance curves interpolate and hold the last value", function()
		local curve = { [0] = 1, [10] = 1, [110] = 0 }
		t.near(VoicePolicy.sampleCurve(curve, 5), 1, 1e-6)
		t.near(VoicePolicy.sampleCurve(curve, 60), 0.5, 1e-6)
		t.near(VoicePolicy.sampleCurve(curve, 500), 0, 1e-6)
	end)

	t.test("range profiles end silent and stay within 0..1", function()
		for name, curve in AudioConfig.Ranges do
			local maxDistance = AudioConfig.RangeMax[name]
			t.ok(maxDistance > 0, name .. " has a max distance")
			t.near(
				VoicePolicy.sampleCurve(curve, maxDistance + 1),
				0,
				1e-6,
				name .. " is silent past its end"
			)
			for distance, gain in curve do
				t.ok(gain >= 0 and gain <= 1 and distance >= 0, `{name} point {distance}`)
			end
		end
	end)

	t.test("footsteps carry about 30 m and gunfire much further", function()
		local studsPerMeter = 1 / 0.33
		t.ok(AudioConfig.RangeMax.Footsteps <= 40 * studsPerMeter, "footsteps not audible past ~40 m")
		t.ok(AudioConfig.RangeMax.Gunfire > AudioConfig.RangeMax.Footsteps * 5)
	end)

	-- ── footsteps ───────────────────────────────────────────────────────────
	t.test("stride and loudness grow with speed; crouch walking is quiet", function()
		local config = AudioConfig.Footsteps
		local lastStride, lastVolume = 0, 0
		for speed = 3, 30, 1 do
			local stride, volume = StepMath.stride(speed, config)
			t.ok(stride >= lastStride - 0.75, `stride at {speed}`)
			t.ok(volume >= lastVolume - 1e-6, `volume at {speed}`)
			lastStride, lastVolume = stride, volume
		end
		local _, crouch = StepMath.stride(6, config)
		local _, sprint = StepMath.stride(20, config)
		t.ok(crouch < sprint * 0.5, "crouch steps are less than half as loud as sprinting")
	end)

	t.test("landing cues follow fall height", function()
		t.eq(StepMath.landCue(2, 6, 18), nil)
		t.eq(StepMath.landCue(8, 6, 18), "Move.LandSoft")
		t.eq(StepMath.landCue(25, 6, 18), "Move.LandHard")
	end)

	t.test("remote movement state inference", function()
		t.eq(StepMath.inferState(false, 10, 0, 18), "Air")
		t.eq(StepMath.inferState(true, 10, 0, 18), "Ground")
		t.eq(StepMath.inferState(true, 30, 0, 18), "Slide")
		t.eq(StepMath.inferState(true, 10, 30, 18), "Air")
	end)

	t.test("surfaces map materials and honour the Surface attribute", function()
		t.eq(Surfaces.resolve(nil, "Metal"), "metal")
		t.eq(Surfaces.resolve(nil, "DiamondPlate"), "grating")
		t.eq(Surfaces.resolve(nil, "Grass"), "grass")
		t.eq(Surfaces.resolve(nil, "Water"), "water")
		t.eq(Surfaces.resolve("Grating", "SmoothPlastic"), "grating")
		t.eq(Surfaces.resolve("nonsense", "Glass"), "glass")
		t.eq(Surfaces.resolve(nil, "SomeFutureMaterial"), Surfaces.Default)
	end)

	t.test("every surface has footstep cues", function()
		for surface in SoundLibrary.Surfaces do
			t.ok(Surfaces.isValid(surface), surface)
			t.ok(SoundLibrary.get("Step." .. surface) ~= nil, "Step." .. surface)
			t.ok(SoundLibrary.get("StepLocal." .. surface) ~= nil, "StepLocal." .. surface)
		end
	end)

	-- ── combat feedback ─────────────────────────────────────────────────────
	t.test("hit feedback picks the most important sound", function()
		local body = { damage = 10, shieldDamage = 0, healthDamage = 10 }
		local shield = { damage = 10, shieldDamage = 10, healthDamage = 0 }
		local head = { damage = 20, shieldDamage = 0, healthDamage = 20, headshot = true }
		local broke = { damage = 10, shieldDamage = 10, healthDamage = 0, shieldBroken = true }
		local kill = { damage = 10, shieldDamage = 0, healthDamage = 10, killed = true }
		t.eq(FeedbackRules.hitCues({ body })[1], "Hit.Body")
		t.eq(FeedbackRules.hitCues({ shield, shield })[1], "Hit.Shield")
		t.eq(FeedbackRules.hitCues({ body, head })[1], "Hit.Head")
		t.eq(FeedbackRules.hitCues({ head, broke })[1], "Hit.ShieldBreak")
		local cues = FeedbackRules.hitCues({ broke, kill })
		t.eq(cues[1], "Hit.Kill")
		t.eq(cues[2], "Hit.ShieldBreak")
		t.eq(#FeedbackRules.hitCues({}), 0)
		for _, list in { { body }, { shield }, { head }, { broke }, { kill } } do
			for _, cue in FeedbackRules.hitCues(list) do
				t.ok(SoundLibrary.get(cue) ~= nil, cue .. " exists")
			end
		end
	end)

	t.test("low health only without shield", function()
		t.eq(FeedbackRules.isLowHealth(20, 100, 0, 0.3), true)
		t.eq(FeedbackRules.isLowHealth(20, 100, 25, 0.3), false)
		t.eq(FeedbackRules.isLowHealth(80, 100, 0, 0.3), false)
		t.eq(FeedbackRules.isLowHealth(0, 100, 0, 0.3), false)
	end)

	-- ── settings ────────────────────────────────────────────────────────────
	t.test("settings expose every category the brief asks for", function()
		local ids = {}
		for _, category in AudioSettings.Categories do
			ids[category.id] = true
			t.ok(type(category.label) == "string")
		end
		for _, id in
			{
				"Master",
				"Weapons",
				"Footsteps",
				"Combat",
				"Abilities",
				"Characters",
				"Environment",
				"Interface",
				"Music",
				"Voice",
			}
		do
			t.ok(ids[id], id)
		end
	end)

	t.test("settings clamp, export and import", function()
		local saved = AudioSettings.export()
		AudioSettings.set("Music", 2)
		t.eq(AudioSettings.get("Music"), 1)
		AudioSettings.set("Music", -1)
		t.eq(AudioSettings.get("Music"), 0)
		t.eq(AudioSettings.gain("Music"), 0)
		AudioSettings.set("Unknown", 0.5)
		t.eq(AudioSettings.get("Unknown"), 1)
		AudioSettings.import(saved)
		t.eq(AudioSettings.get("Music"), saved.Music)
	end)

	-- ── library and files ───────────────────────────────────────────────────
	t.test("every cue points at existing sound files with valid settings", function()
		local categories = {}
		for _, category in AudioConfig.Categories do
			categories[category.id] = true
		end
		local count = 0
		for name, cue in SoundLibrary.Cues do
			count += 1
			t.ok(categories[cue.category], `{name} category {cue.category}`)
			t.ok(#cue.assets > 0, `{name} has assets`)
			t.ok(cue.priority >= 0 and cue.priority <= 100, `{name} priority`)
			if cue.range then
				t.ok(AudioConfig.Ranges[cue.range] ~= nil, `{name} range {cue.range}`)
			end
			for _, asset in cue.assets do
				local file = files[asset]
				t.ok(file ~= nil, `{name}: {asset}.ogg exists`)
				if file then
					t.ok(fs.isFile(file.file), `{file.file} on disk`)
					if cue.range then
						t.eq(file.channels, 1, `{asset} is mono (3D sounds must be mono)`)
					end
					if cue.loop then
						t.ok(file.loop, `{asset} was built as a seamless loop`)
					end
					t.ok(file.peak_db <= -0.9, `{asset} peak below -1 dBFS`)
				end
			end
		end
		t.ok(count > 80, "library has the full set of cues")
	end)

	t.test("every gunplay weapon has sounds and a reload timeline", function()
		for weaponId in GunplayConfig.Weapons do
			local spec = SoundLibrary.Weapons[weaponId]
			t.ok(spec ~= nil, weaponId .. " has a sound spec")
			if spec then
				t.ok(SoundLibrary.get(weaponId .. ".Fire") ~= nil)
				t.ok(SoundLibrary.get(weaponId .. ".FireLocal") ~= nil)
				t.ok(SoundLibrary.get(weaponId .. ".Far") ~= nil)
				for _, stepInfo in spec.reload do
					t.ok(stepInfo.at > 0 and stepInfo.at < 1, `{weaponId} reload step timing`)
					t.ok(SoundLibrary.get(stepInfo.cue) ~= nil, stepInfo.cue)
				end
			end
		end
	end)

	t.test("every soundscape and machine cue exists", function()
		for name, scape in AudioConfig.Soundscapes do
			t.ok(SoundLibrary.get(scape.bed) ~= nil, name .. " bed")
			for _, cue in scape.sweeteners do
				t.ok(SoundLibrary.get(cue) ~= nil, cue)
			end
		end
		for _, poiName in AudioConfig.PoiNames do
			t.ok(AudioConfig.Soundscapes[poiName] ~= nil, poiName)
		end
		for _, machine in { "Pump", "Turbine", "Vent", "WaterFlow", "ClimateUnit", "Generator" } do
			t.ok(SoundLibrary.get("Machine." .. machine) ~= nil, machine)
		end
	end)

	t.test("menu sound names used in code exist", function()
		local names = {}
		for _, instance in place.game:GetDescendants() do
			if instance:IsA("LuaSourceContainer") then
				for name in string.gmatch(instance.Source, 'MenuKit%.sound%("(%w+)"%)') do
					names[name] = true
				end
				for name in string.gmatch(instance.Source, 'UiSounds%.play%("(%w+)"%)') do
					names[name] = true
				end
			end
		end
		for name in names do
			t.ok(SoundLibrary.get("Ui." .. name) ~= nil, "Ui." .. name)
		end
	end)

	t.test("upload list fits an unverified account's monthly limit", function()
		-- Everything to upload: the sound sheets plus the loops (assets/audio/upload).
		local sheets = serde.decode("json", fs.readFile("assets/audio/sheets.json"))
		local uploads = #sheets
		for _, entry in manifest.sounds do
			if entry.loop then
				uploads += 1
			else
				t.ok(entry.sheet ~= nil, `{entry.name} is in a sheet`)
			end
		end
		t.ok(uploads <= 50, `{uploads} files to upload (limit 100 per 30 days without ID verification)`)
		t.eq(#fs.readDir("assets/audio/upload"), uploads, "assets/audio/upload holds exactly the upload list")
	end)

	t.test("sheet regions fit inside their sheets and don't overlap", function()
		local AudioSheets = place.require(place.find(shared .. "AudioSheets"))
		local sheets = serde.decode("json", fs.readFile("assets/audio/sheets.json"))
		local lengths = {}
		for _, sheet in sheets do
			lengths[sheet.name] = sheet.seconds
		end
		local bySheet = {}
		for name, region in AudioSheets do
			local sheet, start, length = region[1], region[2], region[3]
			t.ok(lengths[sheet] ~= nil, `{name}: sheet {sheet} exists`)
			t.ok(start > 0 and start + length <= (lengths[sheet] or 0), `{name} inside {sheet}`)
			bySheet[sheet] = bySheet[sheet] or {}
			table.insert(bySheet[sheet], { start, start + length })
		end
		for sheet, list in bySheet do
			table.sort(list, function(a, b)
				return a[1] < b[1]
			end)
			for i = 2, #list do
				t.ok(list[i][1] - list[i - 1][2] >= 0.25, `{sheet}: gap before sound {i}`)
			end
		end
	end)
end
