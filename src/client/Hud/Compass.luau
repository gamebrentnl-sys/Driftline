--[[
	Compass

	A heading strip at the top centre of the screen: cardinal and intermediate
	directions, a tick every 5°, a number every 15°, and your exact heading in
	a small box under the centre mark. 0° is north (+Z), 90° east (+X), the
	same convention as the minimap and the world code.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local HudStyle = require(script.Parent.HudStyle)

local CONFIG = HudConfig.Compass
local COLORS = HudStyle.Colors
local WIDTH = CONFIG.WidthPx
local PX_PER_DEGREE = WIDTH / CONFIG.DegreesVisible
local STRIP_HEIGHT = 34
local NAMES =
	{ [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }

local Compass = {}
Compass.__index = Compass

function Compass.new(gui: Instance)
	local self = setmetatable({}, Compass)
	local holder = HudStyle.frame(gui, {
		Name = "Compass",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(WIDTH, STRIP_HEIGHT + 30),
		Visible = CONFIG.Enabled,
	})
	self.frame = holder

	local strip = HudStyle.frame(holder, {
		Name = "Strip",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, STRIP_HEIGHT),
		ClipsDescendants = true,
	})
	-- Base line with faded ends.
	local base = HudStyle.frame(strip, {
		Name = "Base",
		Position = UDim2.fromOffset(0, STRIP_HEIGHT - 2),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = COLORS.Line,
		BackgroundTransparency = 0.4,
	})
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0),
		NumberSequenceKeypoint.new(0.8, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = base

	local tape = HudStyle.frame(strip, {
		Name = "Tape",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(720 * PX_PER_DEGREE, STRIP_HEIGHT),
	})
	self._tape = tape
	for degrees = -180, 540, 5 do
		local heading = degrees % 360
		local x = (degrees + 180) * PX_PER_DEGREE
		local name = NAMES[heading]
		local major = heading % 15 == 0
		local tickHeight = if name then 10 elseif major then 7 else 4
		HudStyle.frame(tape, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(x, STRIP_HEIGHT - 2),
			Size = UDim2.fromOffset(if name then 2 else 1, tickHeight),
			BackgroundColor3 = COLORS.Line,
			BackgroundTransparency = if name then 0.05 elseif major then 0.3 else 0.55,
		})
		if name or major then
			HudStyle.text(tape, {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromOffset(x, STRIP_HEIGHT - 12),
				Size = UDim2.fromOffset(34, 18),
				Text = name or tostring(heading),
				TextSize = if name and #name == 1 then 20 elseif name then 15 else 12,
				FontFace = HudStyle.font(if name then Enum.FontWeight.Bold else Enum.FontWeight.SemiBold),
				TextColor3 = if heading == 0
					then COLORS.Amber
					elseif name then COLORS.Text
					else COLORS.TextDim,
				TextStrokeTransparency = 0.6,
			})
		end
	end

	-- Centre mark and heading readout.
	local centre = WIDTH / 2
	HudStyle.line(
		holder,
		Vector2.new(centre - 6, STRIP_HEIGHT + 1),
		Vector2.new(centre, STRIP_HEIGHT + 7),
		2,
		COLORS.Text
	)
	HudStyle.line(
		holder,
		Vector2.new(centre + 6, STRIP_HEIGHT + 1),
		Vector2.new(centre, STRIP_HEIGHT + 7),
		2,
		COLORS.Text
	)
	local box = HudStyle.panel(holder, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(centre, STRIP_HEIGHT + 9),
		Size = UDim2.fromOffset(46, 20),
	})
	self._readout = HudStyle.text(box, {
		Size = UDim2.fromScale(1, 1),
		TextSize = 15,
		Text = "0",
	})
	return self
end

function Compass:update(heading: number)
	heading = heading % 360
	self._tape.Position = UDim2.fromOffset(WIDTH / 2 - (heading + 180) * PX_PER_DEGREE, 0)
	self._readout.Text = tostring(math.floor(heading + 0.5) % 360)
end

-- Heading of a look direction, in degrees (0 = north / +Z, 90 = east / +X, 180 = south / -Z).
function Compass.headingOf(look: Vector3): number
	return math.deg(math.atan2(look.X, look.Z)) % 360
end

return Compass
