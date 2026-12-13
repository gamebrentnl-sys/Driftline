--[[
	PingFeed

	The squad comms feed: up to 4 lines bottom-left above Vitals, each
	"<Name>: <line>" with the name in the owner's squad colour, fading after
	6 seconds. Turn off with the DL_PingFeed setting.

	  feed:add(userId, name, text)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingLines = require(ReplicatedStorage.Shared.Ping.PingLines)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local PingColors = require(script.Parent.PingColors)

local CONFIG = PingConfig.Feed
local COLORS = HudStyle.Colors

local PingFeed = {}
PingFeed.__index = PingFeed

local LINE_HEIGHT = 20

function PingFeed.new(player: Player)
	local self = setmetatable({}, PingFeed)
	self._player = player
	self._gui = HudStyle.screenGui(player, "DriftlinePingFeed", UiTheme.Layer.Prompts, true)
	-- Above Vitals: the bottom edge sits clear of the health bar and squad cards.
	self._holder = HudStyle.frame(self._gui, {
		Name = "Feed",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, HudStyle.Margin, 1, -(HudStyle.Layout.VitalsBottom + 190)),
		Size = UDim2.fromOffset(HudStyle.Layout.VitalsWidth + 60, CONFIG.Lines * LINE_HEIGHT),
		BackgroundTransparency = 1,
	})
	self._lines = {} :: { TextLabel }
	return self
end

function PingFeed:add(userId: number, name: string, text: string)
	if self._player:GetAttribute(PingConfig.Settings.Feed) == false then
		return
	end
	local color = PingColors.squad(userId)
	local function hex(c: Color3): string
		return string.format("#%02X%02X%02X", c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5)
	end
	local label = HudStyle.text(self._holder, {
		Size = UDim2.new(1, 0, 0, LINE_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 15,
		RichText = true,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		Text = string.format(
			'<font color="%s">%s</font>: %s',
			hex(color),
			PingLines.sanitize(name, 24),
			PingLines.sanitize(text, 80)
		),
		TextStrokeTransparency = 0.5,
	})
	label.TextColor3 = COLORS.Text
	table.insert(self._lines, label)
	while #self._lines > CONFIG.Lines do
		table.remove(self._lines, 1):Destroy()
	end
	self:_layout()
	task.delay(CONFIG.LineTime, function()
		if label.Parent then
			local tween = TweenService:Create(
				label,
				TweenInfo.new(0.4),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			)
			tween:Play()
			tween.Completed:Wait()
			local index = table.find(self._lines, label)
			if index then
				table.remove(self._lines, index)
			end
			label:Destroy()
			self:_layout()
		end
	end)
end

-- Newest at the bottom.
function PingFeed:_layout()
	local count = #self._lines
	for index, label in self._lines do
		label.Position = UDim2.fromOffset(0, (CONFIG.Lines - (count - index) - 1) * LINE_HEIGHT)
	end
end

return PingFeed
