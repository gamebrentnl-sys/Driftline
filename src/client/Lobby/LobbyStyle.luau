--[[
	LobbyStyle

	The lobby's design tokens, named exactly like the shared UI design system's UiTheme
	(docs/specs/hud-interface.md section 3.1) and mapped onto Brand until UiTheme is on main.
	When it is, this file becomes a one-line re-export and nothing else changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)

local C = Brand.Colors

local LobbyStyle = {}

LobbyStyle.Color = {
	Ink = C.Ink,
	Plate = C.Panel,
	PlateRaised = C.PanelRaised,
	Stroke = C.Line,
	TextPrimary = C.Text,
	TextSecondary = C.Muted,
	TextDisabled = C.Muted:Lerp(C.Ink, 0.45),
	Accent = C.Cyan,
	Warn = C.Amber,
	Danger = C.Red,
	Success = C.Green,
	White = C.White,
	Squad = { C.Cyan, C.Amber, Color3.fromRGB(190, 140, 255) },
}

LobbyStyle.Font = {
	Numeral = Brand.Fonts.Title,
	Label = Brand.Fonts.Title,
	Heading = Brand.Fonts.Heading,
	Body = Brand.Fonts.Body,
}

LobbyStyle.Type = {
	Display = 64,
	Title = 28,
	Heading = 22,
	Label = 18,
	Body = 18,
	BodySmall = 16,
	Caption = 15,
}

LobbyStyle.Space = { S1 = 4, S2 = 8, S3 = 12, S4 = 16, S6 = 24, S8 = 32, Edge = 32 }

LobbyStyle.Motion = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
}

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
