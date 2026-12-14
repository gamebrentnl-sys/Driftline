-- Layout engine (spec 12 sections 7.1, 10.1): safe area, overlaps, top bar, text size.
return function(t, place)
	local HudLayout = place.require(place.find("ReplicatedStorage.Shared.Ui.HudLayout"))
	local roblox = require("@lune/roblox")

	local function safe(topbarMinX: number, topbarBottom: number)
		return {
			left = 32,
			top = 32,
			right = 32,
			bottom = 32,
			topbar = { minX = topbarMinX, maxX = 100000, bottom = topbarBottom },
		}
	end

	local states = {
		{ name = "lobby", state = {} },
		{
			name = "match",
			state = {
				inMatch = true,
				mapShown = true,
				squadCount = 2,
				hasConsumables = true,
				hasOrdnance = true,
			},
		},
		{
			name = "trio+3",
			state = {
				inMatch = true,
				mapShown = true,
				squadCount = 3,
				hasConsumables = true,
				hasOrdnance = true,
				skydiving = true,
			},
		},
		{ name = "range", state = { mapShown = true, hasConsumables = true } },
		{
			name = "in ship, trio, debug hint",
			state = {
				inMatch = true,
				mapShown = true,
				squadCount = 2,
				hasConsumables = true,
				hasOrdnance = true,
				dropRows = 2,
				debugHint = true,
			},
		},
		{
			name = "skydiving solo",
			state = { inMatch = true, mapShown = true, hasConsumables = true, dropRows = 0, skydiving = true },
		},
		{
			name = "downed",
			state = { inMatch = true, mapShown = true, squadCount = 2, hasConsumables = true, downed = true },
		},
		{ name = "lobby debug hint", state = { debugHint = true } },
	}

	-- viewport, preset, scale (spec 5.1 / 10.1 item 2)
	local setups = {
		{ "1600x900", 1600, 900, "Desktop", 1 },
		{ "1920x1080", 1920, 1080, "Desktop", 1 },
		{ "2560x1440", 2560, 1440, "Desktop", 2560 / 1920 },
		{ "3440x1440", 3440, 1440, "Desktop", 1440 / 1080 },
		{ "844x390 compact", 844, 390, "Compact", 0.55 },
		{ "1920x1080 tenfoot", 1920, 1080, "TenFoot", 1 },
	}

	t.test("every element is inside the safe area and nothing overlaps", function()
		for _, setup in setups do
			local canvas = roblox.Vector2.new(setup[2] / setup[5], setup[3] / setup[5])
			for _, bar in { safe(0, 0), safe(170, 58) } do
				for _, case in states do
					local rects = HudLayout.compute(canvas, bar, setup[4], case.state)
					local problems = HudLayout.validate(rects, canvas, bar)
					t.ok(
						#problems == 0,
						`{setup[1]} {case.name} topbar={bar.topbar.bottom}: {table.concat(problems, "; ")}`
					)
				end
			end
		end
	end)

	-- Any window, not only the 16:9 presets: the scale rule (UiScale.compute) must hand the
	-- layout a canvas on which nothing collides. 1473x785 is the Studio window from the bug
	-- report (JUMPMASTER panel over the ultimate, debug hint under the vitals).
	t.test("nothing overlaps at any desktop window size", function()
		local UiScale = place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Ui.UiScale"))
		local sizes = {
			{ 1473, 785 },
			{ 1280, 720 },
			{ 1366, 768 },
			{ 1024, 768 },
			{ 1114, 623 },
			{ 960, 540 },
			{ 1600, 1200 },
			{ 1920, 1200 },
			{ 1280, 1024 },
			{ 2560, 1080 },
			{ 3840, 2160 },
			{ 5120, 1440 },
		}
		for _, size in sizes do
			local viewport = roblox.Vector2.new(size[1], size[2])
			for _, user in { 0.8, 1, 1.25 } do
				local scale = UiScale.compute(viewport, "Desktop", user)
				local canvas = viewport / scale
				for _, bar in { safe(0, 0), safe(170 / scale, 58 / scale) } do
					for _, case in states do
						local rects = HudLayout.compute(canvas, bar, "Desktop", case.state)
						local problems = HudLayout.validate(rects, canvas, bar)
						t.ok(
							#problems == 0,
							`{size[1]}x{size[2]} user={user} {case.name}: {table.concat(problems, "; ")}`
						)
					end
				end
			end
		end
	end)

	t.test("the bottom-centre stack is ordered and keeps the ring clear", function()
		local canvas = roblox.Vector2.new(1841, 981)
		local rects = HudLayout.compute(canvas, safe(0, 0), "Desktop", {
			inMatch = true,
			dropRows = 2,
			skydiving = true,
		})
		local order = { "UltimateLabel", "Ultimate", "Toast", "DropPanel", "ContextHint", "SkydiveReadout" }
		for i = 2, #order do
			local below, above = rects[order[i - 1]], rects[order[i]]
			t.ok(above.y + above.h <= below.y, `{order[i]} sits above {order[i - 1]}`)
		end
		local ring = HudLayout.Bleed.Ultimate
		t.ok(HudLayout.UltimateRingGap + 2 <= ring, "the ring fits in the space kept around the plate")
		t.ok(rects.Toast.y + rects.Toast.h <= rects.Ultimate.y - ring, "toast clear of the ring")
		t.ok(rects.UltimateLabel.y >= rects.Ultimate.y + rects.Ultimate.h + ring, "label clear of the ring")
		-- No drop state: no drop elements.
		local plain = HudLayout.compute(canvas, safe(0, 0), "Desktop", { inMatch = true })
		t.ok(plain.DropPanel == nil and plain.ContextHint == nil and plain.Bleedout == nil)
	end)

	t.test("the consumable bar fits its cells exactly", function()
		local rects = HudLayout.compute(
			roblox.Vector2.new(1920, 1080),
			safe(0, 0),
			"Desktop",
			{ inMatch = true, hasConsumables = true }
		)
		t.eq(rects.Consumables.w, 4 * HudLayout.ConsumableCell + 3 * 4)
		t.eq(rects.Consumables.h, HudLayout.ConsumableCell)
	end)

	t.test("the left column starts below the top bar", function()
		local canvas = roblox.Vector2.new(1850, 975)
		local rects = HudLayout.compute(canvas, safe(170, 58), "Desktop", {})
		t.ok(rects.LobbyStatus.y >= 58 + 12, "lobby status below the bar")
		local free = HudLayout.compute(canvas, safe(0, 0), "Desktop", {})
		t.ok(free.LobbyStatus.y == 32, "no top bar: normal margin")
		-- The compass stays at the edge: it is right of the Roblox controls.
		t.ok(rects.Compass.y == 32 and rects.Compass.x > 170)
	end)

	t.test("minimum physical text size", function()
		for _, setup in setups do
			local scale = setup[5]
			local need = HudLayout.MinPhysicalText[setup[4]]
			local boost = if setup[4] == "Compact" then HudLayout.CompactTextBoost else 1
			for name, size in HudLayout.MinTextSize do
				t.ok(
					size * scale * boost >= need - 0.001,
					`{name} at {setup[1]}: {size * scale * boost} >= {need}`
				)
			end
		end
	end)

	t.test("preset detection", function()
		t.ok(HudLayout.presetFor("Small", false) == "Compact")
		t.ok(HudLayout.presetFor("Large", false) == "TenFoot")
		t.ok(HudLayout.presetFor("Medium", false) == "Desktop")
		t.ok(HudLayout.presetFor(nil, true) == "Compact")
	end)
end
