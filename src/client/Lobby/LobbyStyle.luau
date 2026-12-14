--[[
	LobbyStyle

	The lobby's design tokens: the shared UI design system's UiTheme (docs/specs/hud-interface.md)
	under the names the lobby components use. Swapping the look is a change in this one file.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)

local T = UiTheme.Color

local LobbyStyle = {}

LobbyStyle.Color = {
	Ink = Color3.fromRGB(9, 17, 34),
	Plate = Color3.fromRGB(13, 25, 46),
	PlateRaised = Color3.fromRGB(29, 48, 74),
	-- UiTheme's Stroke is white (used at high transparency); the lobby draws thin lines at low
	-- transparency, so tint it down.
	Stroke = T.Stroke:Lerp(T.Ink, 0.82),
	TextPrimary = T.TextPrimary,
	TextSecondary = Color3.fromRGB(208, 224, 242),
	TextDisabled = T.TextDisabled,
	Accent = Color3.fromRGB(91, 242, 217),
	Warn = Color3.fromRGB(255, 182, 65),
	Danger = T.Danger,
	Success = T.Success,
	White = Color3.new(1, 1, 1),
	Squad = T.Squad,
}

if require(ReplicatedStorage.Shared.Characters.KestrelStudy).enabled() then
	LobbyStyle.Color.Accent = Color3.fromRGB(221, 182, 101)
	LobbyStyle.Color.Warn = Color3.fromRGB(233, 187, 94)
	LobbyStyle.Color.Plate = Color3.fromRGB(24, 30, 38)
	LobbyStyle.Color.PlateRaised = Color3.fromRGB(45, 53, 63)
end
LobbyStyle.Font = {
	Numeral = UiTheme.font("Numeral"),
	Label = UiTheme.font("Label"),
	Heading = UiTheme.font("Label"),
	Body = UiTheme.font("Body"),
}

LobbyStyle.Type = {
	Display = UiTheme.Type.Display.size,
	Title = UiTheme.Type.Title.size,
	Heading = UiTheme.Type.Heading.size,
	Label = UiTheme.Type.Label.size,
	Body = UiTheme.Type.Body.size,
	BodySmall = UiTheme.Type.BodySmall.size,
	Caption = UiTheme.Type.Caption.size,
}

LobbyStyle.Space = UiTheme.Space

LobbyStyle.Motion = UiTheme.Motion

-- A solid plate: dark fill, thin stroke.
function LobbyStyle.plate(parent: Instance, name: string, transparency: number?): Frame
	local frame = Brand.frame(parent, name, {
		BackgroundColor3 = LobbyStyle.Color.Plate,
		BackgroundTransparency = transparency or 0.12,
	})
	Brand.stroke(frame, LobbyStyle.Color.Stroke, 0.25, 1)
	return frame
end

-- Positions a GuiObject from a layout rect (design px, top-left anchored).
function LobbyStyle.place(object: GuiObject, rect: { x: number, y: number, w: number, h: number })
	object.AnchorPoint = Vector2.zero
	object.Position = UDim2.fromOffset(rect.x, rect.y)
	object.Size = UDim2.fromOffset(rect.w, rect.h)
end

return LobbyStyle
