--[[
	RangeStatsStrip

	The dynamic stats row (docs/specs/firing-range.md 7.5), top right under the
	match counters:

	  SHOTS 120 · HITS 84 · ACC 70% · HS 12% · DMG 1,260 · TTK 1.12 s

	Only inside the range, only outside a running match and only with the
	personal setting "Dynamic stats" on. It fades to 40 % after 3 s without a
	shot and resets when you equip a different weapon. Hits are server-confirmed
	hits only (plates and carriages are cosmetic and count as shots, not hits).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local RangeStats = require(ReplicatedStorage.Shared.Range.RangeStats)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local WeaponEvents = require(script.Parent.Parent.Gunplay.WeaponEvents)

local COLORS = HudStyle.Colors

local RangeStatsStrip = {}
RangeStatsStrip.__index = RangeStatsStrip

-- `isActive()` tells whether the player is in the range and out of a match.
function RangeStatsStrip.new(isActive: () -> boolean)
	local self = setmetatable({}, RangeStatsStrip)
	self._player = Players.LocalPlayer
	self._isActive = isActive
	self.stats = RangeStats.new()

	local gui = HudStyle.screenGui(self._player, "DriftlineRangeStats", 9, true)
	self._gui = gui
	HudStyle.hideDuringPresentation(gui) -- no strip over the lobby menu, loading or photo mode
	local panel = HudStyle.panel(gui, {
		Name = "Strip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -HudStyle.Margin, 0, HudStyle.Margin + 46),
		Size = UDim2.new(0.42, 0, 0, 38),
		Visible = false,
	})
	self._panel = panel
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(565, 38)
	limit.Parent = panel
	HudStyle.frame(panel, { Name = "Rule", Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = COLORS.Amber })
	self._label = HudStyle.text(panel, {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, 0),
		TextScaled = true,
		TextSize = 18,
		FontFace = HudStyle.MonoFont,
		TextColor3 = COLORS.Text,
	})
	local size = Instance.new("UITextSizeConstraint")
	size.MaxTextSize = 17
	size.Parent = self._label
	self._lastText = ""
	return self
end

function RangeStatsStrip:reset()
	RangeStats.reset(self.stats)
end

function RangeStatsStrip:setTtk(seconds: number)
	RangeStats.setTtk(self.stats, seconds)
end

function RangeStatsStrip:start()
	local stats = self.stats
	WeaponEvents.connect("Fire", function(data)
		if not self._isActive() then
			return
		end
		local weapon = GunplayConfig.Weapons[data.weaponId]
		RangeStats.addShots(stats, if weapon then weapon.Pellets else 1, Workspace:GetServerTimeNow())
	end)
	WeaponEvents.connect("Equip", function(data)
		if self._isActive() and data.weaponId then
			RangeStats.onEquip(stats, data.weaponId, RangeConfig.Stats.ResetOnWeaponChange)
		end
	end)
	WeaponEvents.connect("HitConfirmed", function(data)
		if not self._isActive() then
			return
		end
		for _, confirm in data.confirms do
			if not confirm.deployable then
				RangeStats.addHit(stats, confirm.damage or 0, confirm.headshot == true)
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		local enabled = self._player:GetAttribute(RangeSettings.personalAttribute("DynamicStats")) ~= "Off"
		local active = self._isActive()
		if not active and self._wasActive then
			self:reset()
		end
		self._wasActive = active
		local visible = enabled
			and active
			and self._player:GetAttribute("DL_MenuOpen") ~= true
			and not HudStyle.presentationActive()
		self._panel.Visible = visible
		if not visible then
			return
		end
		local text = if self._panel.AbsoluteSize.X < 345
			then string.format(
				"%d HITS   %d%%   %d DMG",
				stats.hits,
				math.floor(RangeStats.accuracy(stats) * 100 + 0.5),
				math.floor(stats.damage + 0.5)
			)
			else RangeStats.format(stats)
		if text ~= self._lastText then
			self._lastText = text
			self._label.Text = text
		end
		local opacity = RangeStats.opacity(
			stats,
			Workspace:GetServerTimeNow(),
			RangeConfig.Stats.FadeAfter,
			math.max(0.78, RangeConfig.Stats.FadeTo)
		)
		self._panel.BackgroundTransparency = HudStyle.PanelTransparency
			+ (1 - opacity) * (1 - HudStyle.PanelTransparency)
		self._label.TextTransparency = 1 - opacity
		self._label.TextStrokeTransparency = 0.75 + (1 - opacity) * 0.25
	end)
end

return RangeStatsStrip
