-- Design tokens (spec 12 section 4): contrast, scale, type minimums.
return function(t, place)
	local UiTheme = place.require(place.find("ReplicatedStorage.Shared.Ui.UiTheme"))
	local roblox = require("@lune/roblox")

	t.test("tokens exist and the type scale never goes under 15", function()
		for name, spec in UiTheme.Type do
			t.ok(spec.size >= UiTheme.MinReadableSize, `{name} is at least {UiTheme.MinReadableSize}`)
			t.ok(UiTheme.Faces[spec.face] ~= nil, `{name} uses a known face`)
		end
		for _, key in
			{ "Ink", "Plate", "PlateRaised", "Track", "TextPrimary", "Accent", "Warn", "Danger", "Ring" }
		do
			t.ok(UiTheme.Color[key] ~= nil, `colour {key}`)
		end
		t.ok(#UiTheme.Color.Squad == 3)
		t.ok(UiTheme.Layer.Hud < UiTheme.Layer.HudFront and UiTheme.Layer.Modal < UiTheme.Layer.Loading)
	end)

	t.test("fonts construct, with and without fallbacks", function()
		for face in UiTheme.Faces do
			t.ok(UiTheme.font(face) ~= nil, `{face} font`)
		end
		UiTheme.FallbackFonts = true
		for face in UiTheme.Faces do
			t.ok(UiTheme.font(face) ~= nil, `{face} fallback`)
		end
		UiTheme.FallbackFonts = false
	end)

	t.test("shield tiers and rarities come from their single sources", function()
		for tier = 0, 5 do
			t.ok(UiTheme.Color.ShieldTier[tier] ~= nil, `tier {tier}`)
		end
		for rarity = 1, 4 do
			t.ok(UiTheme.Color.Rarity[rarity] ~= nil, `rarity {rarity}`)
		end
	end)

	t.test("text contrast over the worst case (plate over pure white)", function()
		local plate = UiTheme.Plate.Hud
		local behindWhite =
			UiTheme.composite(UiTheme.Color[plate.color], plate.transparency, roblox.Color3.new(1, 1, 1))
		local behindBlack =
			UiTheme.composite(UiTheme.Color[plate.color], plate.transparency, roblox.Color3.new(0, 0, 0))
		for _, rule in UiTheme.TextContrast do
			local colour = UiTheme.Color[rule.key]
			local onWhite = UiTheme.contrast(colour, behindWhite)
			local onBlack = UiTheme.contrast(colour, behindBlack)
			t.ok(onWhite >= rule.min, `{rule.key} on plate over white: {onWhite} >= {rule.min}`)
			t.ok(onBlack >= rule.min, `{rule.key} on plate over black: {onBlack} >= {rule.min}`)
		end
	end)

	t.test("colour-blind tables are complete and Off restores the defaults", function()
		local before = UiTheme.Color.Squad[1]
		local dangerBefore = UiTheme.Color.Danger
		for _, mode in { "Protanopia", "Deuteranopia", "Tritanopia" } do
			local set = UiTheme.Colorblind[mode]
			t.ok(set ~= nil, `{mode} exists`)
			t.ok(#set.Squad == #UiTheme.Color.Squad, `{mode} squad colours`)
			for key in UiTheme.Color.Ammo do
				t.ok(set.Ammo[key] ~= nil, `{mode} ammo {key}`)
			end
			for _, key in { "Danger", "DangerText", "Success" } do
				t.ok(set[key] ~= nil, `{mode} {key}`)
			end
			-- squad colours must stay apart from each other
			t.ok(set.Squad[1] ~= set.Squad[2] and set.Squad[2] ~= set.Squad[3], `{mode} squad distinct`)
		end
		UiTheme.applyColorblind("Protanopia")
		t.ok(UiTheme.Color.Danger == UiTheme.Colorblind.Protanopia.Danger, "applied")
		UiTheme.applyColorblind("Off")
		t.ok(UiTheme.Color.Squad[1] == before and UiTheme.Color.Danger == dangerBefore, "restored")
		t.ok(UiTheme.colorblindMode == "Off")
	end)
end
