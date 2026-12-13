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
local HudRects = require(script.Parent.Parent.Ui.HudRects)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local PingColors = require(script.Parent.PingColors)

local CONFIG = PingConfig.Feed
local COLORS = HudStyle.Colors

local PingFeed = {}
PingFeed.__index = PingFeed

local LINE_HEIGHT = 24
local CONFIG_LINES = CONFIG.Lines -- lines that fit the CommsFeed rect (4 on Desktop, 2 Compact)

function PingFeed.new(player: Player)
	local self = setmetatable({}, PingFeed)
	self._player = player
	self._gui = HudStyle.screenGui(player, "DriftlinePingFeed", UiTheme.Layer.Prompts, true)
	-- CommsFeed rect from HudLayout: above the squad cards (or the own block when alone).
	self._holder = HudStyle.frame(self._gui, {
		Name = "Feed",
		BackgroundTransparency = 1,
	})
	self._lines = {} :: { TextLabel } -- must exist before place() runs (it calls _layout)
	local function place()
		local rect = HudRects.get("CommsFeed")
		if rect then
			HudRects.place(self._holder, rect)
			CONFIG_LINES = math.max(math.floor(rect.h / LINE_HEIGHT), 1)
			self:_layout()
		end
	end
	place()
	HudRects.Changed:Connect(place)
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
		TextSize = 18,
		RichText = true,
		FontFace = UiTheme.font("Body", Enum.FontWeight.SemiBold),
		Text = string.format(
			'<font color="%s">%s</font>: %s',
			hex(color),
			PingLines.sanitize(name, 24),
			PingLines.sanitize(text, 80)
		),
		TextStrokeTransparency = 0.35,
	})
	label.TextColor3 = COLORS.Text
	table.insert(self._lines, label)
	while #self._lines > CONFIG_LINES do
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
	if not self._lines then
		return
	end
	local count = #self._lines
	for index, label in self._lines do
		label.Position = UDim2.fromOffset(0, (CONFIG_LINES - (count - index) - 1) * LINE_HEIGHT)
	end
end

return PingFeed
