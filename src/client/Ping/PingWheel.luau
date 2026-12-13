--[[
	PingWheel

	The hold-to-open wheel: 8 sectors (ground), 4 (skydive, downed), clockwise
	from the top. The caller feeds it a cursor offset (pixels from the centre);
	it highlights the sector under it (PingMath.wheelSector) and shows its
	label in the middle.

	  local wheel = PingWheel.new(player)
	  wheel:open(kindIds, scale)
	  wheel:setOffset(Vector2)            -> sector index (0-based) or nil
	  wheel:close()
	  wheel.selected                       current sector index or nil
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local PingMath = require(ReplicatedStorage.Shared.Ping.PingMath)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Icons = require(script.Parent.Parent.Hud.Icons)
local PingColors = require(script.Parent.PingColors)

local COLORS = HudStyle.Colors
local CONFIG = PingConfig.Wheel

local PingWheel = {}
PingWheel.__index = PingWheel

function PingWheel.new(player: Player)
	local self = setmetatable({}, PingWheel)
	self._player = player
	self._gui = HudStyle.screenGui(player, "DriftlinePingWheel", UiTheme.Layer.Toasts, false)
	self._gui.Enabled = false
	self._dim = HudStyle.frame(self._gui, {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.9,
	})
	self._root = HudStyle.frame(self._gui, {
		Name = "Wheel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CONFIG.RadiusPx * 2 + 120, CONFIG.RadiusPx * 2 + 120),
		BackgroundTransparency = 1,
	})
	self._centerLabel = HudStyle.text(self._root, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(160, 40),
		TextSize = 24,
		FontFace = HudStyle.font(Enum.FontWeight.Bold),
		Text = "",
	})
	self._tiles = {} :: { { frame: Frame, stroke: UIStroke, kind: string, label: TextLabel } }
	self._kinds = {} :: { string }
	self._scale = 1
	self.selected = nil :: number?
	return self
end

function PingWheel:open(kinds: { string }, scale: number)
	self._kinds = kinds
	self._scale = scale
	for _, tile in self._tiles do
		tile.frame:Destroy()
	end
	table.clear(self._tiles)
	self._root.Size =
		UDim2.fromOffset((CONFIG.RadiusPx * 2 + 120) * scale, (CONFIG.RadiusPx * 2 + 120) * scale)
	local count = #kinds
	local ring = CONFIG.RadiusPx * 0.72 * scale
	local centre = self._root.AbsoluteSize / 2
	for index, kindId in kinds do
		local kind = PingKinds.List[kindId]
		local angle = math.rad(PingMath.sectorAngle(index - 1, count))
		local position = Vector2.new(centre.X + math.sin(angle) * ring, centre.Y - math.cos(angle) * ring)
		local tile = HudStyle.panel(self._root, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(position.X, position.Y),
			Size = UDim2.fromOffset(104 * scale, 64 * scale),
			BackgroundColor3 = COLORS.PanelLight,
			BackgroundTransparency = 0.25,
		})
		local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
		local color = if kind.color then kind.color else PingColors.squad(self._player.UserId)
		local icon = Icons.draw(tile, kind.icon, math.floor(26 * scale), color)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 6 * scale)
		local label = HudStyle.text(tile, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4 * scale),
			Size = UDim2.new(1, -6, 0, 16 * scale),
			TextSize = math.floor(12 * scale),
			FontFace = HudStyle.font(Enum.FontWeight.Bold),
			Text = kind.label,
			TextColor3 = COLORS.Text,
		})
		table.insert(self._tiles, { frame = tile, stroke = stroke, kind = kindId, label = label })
	end
	self.selected = nil
	self._centerLabel.Text = ""
	self._dim.BackgroundTransparency = if self._player:GetAttribute("DL_ReducedFlashes") == true
		then 1
		else 0.9
	self._gui.Enabled = true
end

-- Returns the selected sector (0-based) or nil inside the deadzone.
function PingWheel:setOffset(offset: Vector2, deadzone: number?): number?
	local sector = PingMath.wheelSector(offset, #self._kinds, deadzone or CONFIG.DeadzonePx)
	self.selected = sector
	for index, tile in self._tiles do
		local active = sector ~= nil and index - 1 == sector
		tile.stroke.Color = if active then COLORS.Accent else COLORS.Line
		tile.stroke.Transparency = if active then 0 else 0.86
		tile.stroke.Thickness = if active then 2 else 1
		tile.frame.BackgroundColor3 = if active then COLORS.Electric else COLORS.PanelLight
		tile.frame.BackgroundTransparency = if active then 0.45 else 0.25
	end
	if sector ~= nil then
		local tile = self._tiles[sector + 1]
		local kind = PingKinds.List[tile.kind]
		self._centerLabel.Text = kind.label
	else
		self._centerLabel.Text = ""
	end
	return sector
end

function PingWheel:kindAt(sector: number?): string?
	if sector == nil then
		return nil
	end
	return self._kinds[sector + 1]
end

function PingWheel:close()
	self._gui.Enabled = false
	self.selected = nil
end

function PingWheel:isOpen(): boolean
	return self._gui.Enabled
end

return PingWheel
