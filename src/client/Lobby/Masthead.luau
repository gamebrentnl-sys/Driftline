-- The location and screen identity for the PLAY page. Kept off short viewports
-- so the mode card and primary action retain their touch targets.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Masthead = {}
Masthead.__index = Masthead

function Masthead.new(parent: Instance)
	local self = setmetatable({}, Masthead)
	local frame = Brand.frame(parent, "OperationsTerminal", {
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.18,
		ClipsDescendants = true,
	})
	self.frame = frame
	Brand.frame(frame, "AccentRail", {
		BackgroundColor3 = Color.Accent,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.fromOffset(30, 2),
	})
	Brand.text(frame, "Location", "SALLOW COAST", LobbyStyle.Font.Label, 15, Color.Accent, {
		Position = UDim2.fromOffset(39, 8),
		Size = UDim2.new(1, -48, 0, 22),
	})
	Brand.text(frame, "Title", "OPERATIONS\nTERMINAL", LobbyStyle.Font.Label, 48, Color.TextPrimary, {
		Position = UDim2.fromOffset(28, 29),
		Size = UDim2.new(1, -36, 0, 92),
		TextYAlignment = Enum.TextYAlignment.Top,
		LineHeight = 0.88,
	})
	Brand.text(
		frame,
		"Caption",
		"DRIFTLINE HQ  //  SALLOW COAST",
		LobbyStyle.Font.Body,
		14,
		Color.TextSecondary,
		{
			Position = UDim2.fromOffset(29, 122),
			Size = UDim2.new(1, -36, 0, 22),
		}
	)
	Brand.frame(frame, "Cut", {
		BackgroundColor3 = Color.Accent,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -8),
		Size = UDim2.fromOffset(5, 23),
		Rotation = 23,
	})
	return self
end

function Masthead:layout(layout: any)
	local bar = layout.tabBar
	local card = layout.card
	local available = card.y - (bar.y + bar.h) - 24
	self.frame.Visible = layout.mode ~= "compact" and available >= 160
	if self.frame.Visible then
		self.frame.Position = UDim2.fromOffset(layout.play.x, bar.y + bar.h + 24)
		self.frame.Size = UDim2.fromOffset(math.min(390, layout.play.w + 20), 152)
	end
end

return Masthead
