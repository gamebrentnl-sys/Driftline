--!strict
--[[
	UiTheme

	Driftline's design tokens: type scale, colours, spacing, plate styles,
	motion and layer order. A pure module (only Color3, Font, Enum, TweenInfo),
	so Lune can test it. All sizes are design pixels on a 1920 x 1080 canvas;
	UiScale turns them into real pixels.

	Spec: docs/specs/hud-interface.md section 4. HudStyle and Brand read from here.
	Every font is a Roblox library font; nothing is copied from another game.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)

local UiTheme = {}

-- ─── Typography ─────────────────────────────────────────────────────────────

UiTheme.FontIds = {
	Numeral = "rbxassetid://12187376174", -- Teko
	Label = "rbxassetid://12187375422", -- Rajdhani
	Body = "rbxassetid://12187372847", -- Barlow
}

-- Flip to false to use the built-in fallbacks everywhere (testing, or if a
-- marketplace family fails to load).
UiTheme.FallbackFonts = false

local FALLBACK_FAMILY = "rbxasset://fonts/families/TitilliumWeb.json"

type FaceSpec = { weight: Enum.FontWeight, fallback: Font }

UiTheme.Faces = {
	Numeral = {
		weight = Enum.FontWeight.SemiBold,
		fallback = Font.fromEnum(Enum.Font.RobotoCondensed),
	},
	Label = { weight = Enum.FontWeight.Bold, fallback = Font.new(FALLBACK_FAMILY, Enum.FontWeight.Bold) },
	Body = {
		weight = Enum.FontWeight.SemiBold,
		fallback = Font.new(FALLBACK_FAMILY, Enum.FontWeight.SemiBold),
	},
} :: { [string]: FaceSpec }

-- face: "Numeral" | "Label" | "Body". weight defaults to the face's usual one.
function UiTheme.font(face: string, weight: Enum.FontWeight?): Font
	local spec = UiTheme.Faces[face]
	assert(spec, "unknown UiTheme face " .. tostring(face))
	local used = weight or spec.weight
	if UiTheme.FallbackFonts then
		local fallback = spec.fallback
		return Font.new(fallback.Family, used)
	end
	return Font.new(UiTheme.FontIds[face], used)
end

-- size: design px, face, weight, upper: write strings uppercase in code.
UiTheme.Type = {
	Display = { size = 64, face = "Numeral", weight = Enum.FontWeight.Bold, upper = false },
	NumeralXL = { size = 56, face = "Numeral", weight = Enum.FontWeight.SemiBold, upper = false },
	NumeralL = { size = 34, face = "Numeral", weight = Enum.FontWeight.SemiBold, upper = false },
	NumeralM = { size = 26, face = "Numeral", weight = Enum.FontWeight.SemiBold, upper = false },
	NumeralS = { size = 20, face = "Numeral", weight = Enum.FontWeight.SemiBold, upper = false },
	Title = { size = 28, face = "Label", weight = Enum.FontWeight.Bold, upper = true },
	Heading = { size = 22, face = "Label", weight = Enum.FontWeight.Bold, upper = true },
	Label = { size = 18, face = "Label", weight = Enum.FontWeight.Bold, upper = true },
	Body = { size = 18, face = "Body", weight = Enum.FontWeight.SemiBold, upper = false },
	BodySmall = { size = 16, face = "Body", weight = Enum.FontWeight.Medium, upper = false },
	Caption = { size = 15, face = "Label", weight = Enum.FontWeight.SemiBold, upper = true },
	KeyCap = { size = 15, face = "Label", weight = Enum.FontWeight.Bold, upper = true },
}

-- Smallest text a player reads, in design pixels (spec 4.1 rule).
UiTheme.MinReadableSize = 15
UiTheme.NumeralGrowth = 1.15 -- cap for numerals when the text size preference is large

-- TextSize and FontFace for a type token. Pass a scale multiplier only for
-- ScreenGuis that are not under a UIScale.
function UiTheme.applyType(label: TextLabel | TextButton | TextBox, token: string, scale: number?)
	local spec = UiTheme.Type[token]
	assert(spec, "unknown UiTheme type " .. tostring(token))
	label.FontFace = UiTheme.font(spec.face, spec.weight)
	local size = math.floor(spec.size * (scale or 1) + 0.5)
	label.TextSize = size
	-- Numerals never grow past 1.15x when the player's text size preference is large (spec 9).
	if spec.face == "Numeral" then
		local cap = label:FindFirstChild("NumeralCap") :: UITextSizeConstraint?
		if not cap then
			cap = Instance.new("UITextSizeConstraint");
			(cap :: UITextSizeConstraint).Name = "NumeralCap"
			(cap :: UITextSizeConstraint).Parent = label
		end
		(cap :: UITextSizeConstraint).MaxTextSize = math.floor(size * UiTheme.NumeralGrowth + 0.5)
	end
end

-- ─── Colour ─────────────────────────────────────────────────────────────────

local C3 = Color3.fromRGB

UiTheme.Color = {
	Ink = C3(11, 14, 19),
	Plate = C3(18, 22, 29),
	PlateRaised = C3(27, 33, 43),
	Track = C3(6, 8, 11),
	Stroke = C3(255, 255, 255),
	TextPrimary = C3(242, 244, 247),
	TextSecondary = C3(188, 196, 207),
	TextDisabled = C3(124, 134, 150),
	Accent = C3(72, 221, 244),
	Warn = C3(255, 192, 74),
	Danger = C3(237, 69, 69),
	DangerText = C3(255, 96, 90),
	Success = C3(91, 224, 140),
	Ring = C3(190, 140, 255),
	HealthChip = C3(255, 120, 110),
	Squad = { C3(72, 221, 244), C3(255, 192, 74), C3(150, 230, 120) },
	Ammo = {
		Light = C3(227, 160, 74),
		Heavy = C3(63, 184, 166),
		Energy = C3(182, 216, 74),
		Shell = C3(224, 89, 75),
		Long = C3(126, 140, 240),
	},
}

-- Single sources of truth: shield tiers (Gunplay) and item rarities (Loot).
UiTheme.Color.ShieldTier = {}
for tier, info in GunplayConfig.ShieldTiers do
	UiTheme.Color.ShieldTier[tier] = info.Color
end
UiTheme.Color.Rarity = {}
for rarity, info in ItemCatalog.Rarities do
	UiTheme.Color.Rarity[rarity] = info.Color
end

-- Text/plate pairs the contrast test checks: { text colour key, minimum ratio }.
-- Ratios are measured with the plate composited over pure white (worst case).
UiTheme.TextContrast = {
	{ key = "TextPrimary", min = 7 },
	{ key = "TextSecondary", min = 4.5 },
	{ key = "Accent", min = 3 },
	{ key = "Warn", min = 3 },
	{ key = "DangerText", min = 3 },
	{ key = "Ring", min = 3 },
	{ key = "TextDisabled", min = 2 },
}

local function linear(channel: number): number
	if channel <= 0.04045 then
		return channel / 12.92
	end
	return ((channel + 0.055) / 1.055) ^ 2.4
end

function UiTheme.luminance(c: Color3): number
	return 0.2126 * linear(c.R) + 0.7152 * linear(c.G) + 0.0722 * linear(c.B)
end

-- WCAG contrast ratio between two colours.
function UiTheme.contrast(a: Color3, b: Color3): number
	local la, lb = UiTheme.luminance(a), UiTheme.luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

-- A plate of `plateColor` at `transparency` over `behind`, composited in sRGB
-- space (how Roblox's 2D UI blends; spec 4.2).
function UiTheme.composite(plateColor: Color3, transparency: number, behind: Color3): Color3
	local t = transparency
	return Color3.new(
		(1 - t) * plateColor.R + t * behind.R,
		(1 - t) * plateColor.G + t * behind.G,
		(1 - t) * plateColor.B + t * behind.B
	)
end

-- ─── Spacing and plates ─────────────────────────────────────────────────────

UiTheme.Space = { S1 = 4, S2 = 8, S3 = 12, S4 = 16, S6 = 24, S8 = 32, Edge = 32 }

UiTheme.Plate = {
	Hud = { color = "Plate", transparency = 0.20, stroke = 0.88, gradient = true },
	Solid = { color = "Ink", transparency = 0.08, stroke = 0.85, gradient = false },
	Chip = { color = "PlateRaised", transparency = 0.15, stroke = nil, gradient = false },
	Glass = { color = "Plate", transparency = 0.45, stroke = 0.90, gradient = false },
} :: { [string]: { color: string, transparency: number, stroke: number?, gradient: boolean } }

UiTheme.CutCorner = 8 -- px, one 45 degree cut on the top-right of plates
UiTheme.AccentEdge = 3 -- px, category edge on the left of a plate

-- ─── Motion ─────────────────────────────────────────────────────────────────

UiTheme.Motion = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Pulse = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
}

-- ─── Layers (ScreenGui.DisplayOrder) ────────────────────────────────────────

UiTheme.Layer = {
	World = 1,
	Hud = 3,
	HudFront = 5,
	Prompts = 6,
	Toasts = 7,
	Overlay = 20,
	Modal = 40,
	Loading = 100,
	Debug = 200,
	Photo = 1000,
}

-- Layers that HudVisibility hides with the HUD (spec 7.11).
UiTheme.HudLayers = {
	[UiTheme.Layer.Hud] = true,
	[UiTheme.Layer.HudFront] = true,
	[UiTheme.Layer.Prompts] = true,
	[UiTheme.Layer.Toasts] = true,
}

-- ─── Colour-blind sets (spec section 9) ─────────────────────────────────────
-- Each mode replaces Squad, Danger, DangerText, Success and the Ammo colours.
-- Shapes and icons already tell the same things apart; this only adds margin.

UiTheme.Colorblind = {
	Protanopia = {
		Squad = { C3(80, 150, 255), C3(255, 160, 40), C3(235, 235, 235) },
		Danger = C3(255, 110, 40),
		DangerText = C3(255, 140, 80),
		Success = C3(70, 200, 255),
		Ammo = {
			Light = C3(255, 170, 60),
			Heavy = C3(70, 200, 255),
			Energy = C3(235, 235, 120),
			Shell = C3(255, 110, 40),
			Long = C3(130, 150, 255),
		},
	},
	Deuteranopia = {
		Squad = { C3(80, 150, 255), C3(255, 160, 40), C3(235, 235, 235) },
		Danger = C3(255, 110, 40),
		DangerText = C3(255, 140, 80),
		Success = C3(70, 200, 255),
		Ammo = {
			Light = C3(255, 170, 60),
			Heavy = C3(70, 200, 255),
			Energy = C3(235, 235, 120),
			Shell = C3(255, 110, 40),
			Long = C3(130, 150, 255),
		},
	},
	Tritanopia = {
		Squad = { C3(240, 80, 80), C3(72, 221, 244), C3(235, 235, 235) },
		Danger = C3(237, 69, 69),
		DangerText = C3(255, 96, 90),
		Success = C3(91, 224, 140),
		Ammo = {
			Light = C3(227, 160, 74),
			Heavy = C3(63, 184, 166),
			Energy = C3(230, 230, 120),
			Shell = C3(224, 89, 75),
			Long = C3(126, 140, 240),
		},
	},
} :: { [string]: { [string]: any } }

UiTheme.ColorblindModes = { "Off", "Protanopia", "Deuteranopia", "Tritanopia" }

-- The default colours, kept to restore "Off".
local defaults = {
	Squad = table.clone(UiTheme.Color.Squad),
	Danger = UiTheme.Color.Danger,
	DangerText = UiTheme.Color.DangerText,
	Success = UiTheme.Color.Success,
	Ammo = table.clone(UiTheme.Color.Ammo),
}

-- Swaps the colours in place, so every module that reads UiTheme.Color when it draws
-- picks the set up (elements that copied a colour earlier refresh the next time they are built).
function UiTheme.applyColorblind(mode: string?)
	local set = if mode ~= nil then UiTheme.Colorblind[mode] else nil
	local source = set or defaults
	local color: any = UiTheme.Color
	for index, value in source.Squad do
		color.Squad[index] = value
	end
	for key, value in source.Ammo do
		color.Ammo[key] = value
	end
	color.Danger = source.Danger
	color.DangerText = source.DangerText
	color.Success = source.Success
	UiTheme.colorblindMode = if set then mode else "Off"
end

UiTheme.colorblindMode = "Off"

return UiTheme
