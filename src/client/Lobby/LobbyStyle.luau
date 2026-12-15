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
	Ink = Color3.fromRGB(14, 17, 21),
	Plate = Color3.fromRGB(18, 22, 27),
	PlateRaised = Color3.fromRGB(37, 43, 49),
	-- UiTheme's Stroke is white (used at high transparency); the lobby draws thin lines at low
	-- transparency, so tint it down.
	Stroke = Color3.fromRGB(116, 128, 138),
	TextPrimary = Color3.fromRGB(247, 247, 241),
	TextSecondary = Color3.fromRGB(189, 199, 205),
	TextDisabled = Color3.fromRGB(135, 145, 151),
	Accent = Color3.fromRGB(246, 190, 64),
	Warn = Color3.fromRGB(246, 190, 64),
	Signal = Color3.fromRGB(86, 207, 220),
	Danger = T.Danger,
	Success = T.Success,
	White = Color3.new(1, 1, 1),
	Squad = T.Squad,
}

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
