--[[
	Compass

	A heading tape at the top centre (spec 12, 7.3): a dark band that fades out
	at both ends, a 1 px tick every 5 degrees and a longer 2 px tick every 15,
	degree numbers every 15, cardinal letters (N in Accent), an Accent caret
	over the centre with your exact heading in a chip under it. Ping markers
	sit on the tape as icons with their distance; when you are outside the ring a
	Ring-coloured chevron shows the bearing to the nearest safe point.
	0 degrees is north (+Z), 90 east (+X), the same convention as the minimap.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local UiTheme = require(ReplicatedStorage.Shared.Ui.UiTheme)
local HudStyle = require(script.Parent.HudStyle)
local Icon = require(script.Parent.Parent.Ui.Icon)
local Plate = require(script.Parent.Parent.Ui.Plate)

local CONFIG = HudConfig.Compass
local T = UiTheme.Color
local STRIP_HEIGHT = 30
local NAMES =
	{ [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }
local MIN_PING_DISTANCE_LABEL = 50 -- metres

local Compass = {}
Compass.__index = Compass

local function makeLabel(parent: Instance, token: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.TextStrokeColor3 = T.Ink
	l.TextStrokeTransparency = 0.5
	UiTheme.applyType(l, token)
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

function Compass.new(gui: Instance)
	local self = setmetatable({}, Compass)
	local holder = HudStyle.frame(gui, {
		Name = "Compass",
		BackgroundTransparency = 1,
		Visible = CONFIG.Enabled,
	})
	self.frame = holder
	self._heading = 0
	self._width = 0
	self:resize(CONFIG.WidthPx, nil)
	return self
end

-- Rebuilds the tape for a new width (the layout can change it, e.g. Compact).
function Compass:resize(width: number, degreesVisible: number?)
	if width == self._width then
		return
	end
	self._width = width
	local visible = degreesVisible or CONFIG.DegreesVisible
	self._pxPerDegree = width / visible
	local pxPerDegree = self._pxPerDegree
	for _, child in self.frame:GetChildren() do
		child:Destroy()
	end
	self._markerPool = {}
	local holder = self.frame
	holder.Size = UDim2.fromOffset(width, STRIP_HEIGHT + 30)

	local strip = HudStyle.frame(holder, {
		Name = "Strip",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.fromOffset(width, STRIP_HEIGHT),
		ClipsDescendants = true,
	})
	self._strip = strip
	-- Track band, 55 % opaque, fading to nothing at both ends.
	local band = HudStyle.frame(strip, {
		Name = "Band",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = T.Track,
		BackgroundTransparency = 0,
	})
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.22, 0.55),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(0.78, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = band

	local tape = HudStyle.frame(strip, {
		Name = "Tape",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(720 * pxPerDegree, STRIP_HEIGHT),
	})
	self._tape = tape
	for degrees = -180, 540, 5 do
		local heading = degrees % 360
		local x = (degrees + 180) * pxPerDegree
		local name = NAMES[heading]
		local major = heading % 15 == 0
		HudStyle.frame(tape, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(x, STRIP_HEIGHT),
			Size = UDim2.fromOffset(if major then 2 else 1, if major then 16 else 12),
			BackgroundColor3 = T.TextSecondary,
			BackgroundTransparency = if major then 0.1 else 0.6,
		})
		if name or major then
			local isCardinal = name ~= nil and #name == 1
			makeLabel(tape, if name then "Label" else "Caption", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromOffset(x, -1),
				Size = UDim2.fromOffset(40, 18),
				Text = name or tostring(heading),
				TextSize = if isCardinal then 20 elseif name then 16 else 15,
				TextColor3 = if heading == 0 then T.Accent elseif name then T.TextPrimary else T.TextSecondary,
			})
		end
	end

	-- Centre caret above the tape and the heading chip under it.
	local centre = width / 2
	local caret = makeLabel(holder, "Label", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(centre, 0),
		Size = UDim2.fromOffset(20, 14),
		Text = "▼",
		TextSize = 14,
		TextColor3 = T.Accent,
		TextStrokeTransparency = 1,
	})
	caret.ZIndex = 5
	local chip = Plate.new(holder, {
		style = "Chip",
		name = "Heading",
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromOffset(centre, 14 + STRIP_HEIGHT + 2),
		size = UDim2.fromOffset(56, 24),
	})
	self._readout = makeLabel(chip, "NumeralS", {
		Size = UDim2.fromScale(1, 1),
		Text = "0",
		TextColor3 = T.TextPrimary,
		TextStrokeTransparency = 1,
	})

	-- Ring chevron (outside the ring only).
	self._ring = HudStyle.frame(strip, {
		Name = "RingMarker",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(46, STRIP_HEIGHT),
		Visible = false,
		ZIndex = 6,
	})
	local ringIcon = Icon.new(self._ring, "ring", 18, T.Ring)
	ringIcon.AnchorPoint = Vector2.new(0.5, 0)
	ringIcon.Position = UDim2.fromOffset(23, 1)
	self._ringIcon = ringIcon
	self._ringDistance = makeLabel(self._ring, "Caption", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(23, 16),
		Size = UDim2.fromOffset(46, 14),
		TextSize = 15,
		TextColor3 = T.Ring,
		Text = "",
	})
end

-- Ping markers on the tape: { { heading = degrees, color = Color3, distance = metres?, icon = id? } }.
-- Only markers inside the visible arc draw; markers beyond it clamp to the tape edge.
function Compass:setMarkers(markers: { { heading: number, color: Color3, distance: number?, icon: string? } })
	self._markerData = markers
	self:_drawMarkers()
end

function Compass:_drawMarkers()
	local markers = self._markerData or {}
	local pool = self._markerPool
	local heading = self._heading or 0
	local half = self._width / self._pxPerDegree / 2
	local used = 0
	for _, marker in markers do
		local delta = ((marker.heading - heading + 180) % 360) - 180
		local clamped = math.clamp(delta, -half, half)
		used += 1
		local entry = pool[used]
		if not entry then
			local holder = HudStyle.frame(self._strip, {
				Name = "PingMark",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(40, STRIP_HEIGHT),
				ZIndex = 5,
			})
			local icon = Icon.new(holder, "ping_location", 16, marker.color)
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.fromOffset(20, 1)
			local distance = makeLabel(holder, "Caption", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromOffset(20, 16),
				Size = UDim2.fromOffset(40, 14),
				TextSize = 15,
			})
			entry = { holder = holder, icon = icon, distance = distance, iconId = "ping_location" }
			pool[used] = entry
		end
		entry.holder.Visible = true
		entry.holder.Position = UDim2.fromOffset(self._width / 2 + clamped * self._pxPerDegree, 0)
		-- Markers that left the visible arc stick to the edge, dimmer.
		local edge = math.abs(delta) > half
		Icon.setColor(entry.icon, marker.color, if edge then 0.45 else 0)
		local meters = marker.distance
		entry.distance.Text = if meters and meters >= MIN_PING_DISTANCE_LABEL
			then string.format("%d m", meters)
			else ""
		entry.distance.TextColor3 = marker.color
	end
	for i = used + 1, #pool do
		pool[i].holder.Visible = false
	end
end

-- Chevron to the nearest safe point while you are outside the ring; nil hides it.
function Compass:setRingMarker(marker: { heading: number, distance: number }?)
	self._ringData = marker
	self:_drawRing()
end

function Compass:_drawRing()
	local marker = self._ringData
	if not marker then
		self._ring.Visible = false
		return
	end
	local half = self._width / self._pxPerDegree / 2
	local delta = ((marker.heading - (self._heading or 0) + 180) % 360) - 180
	self._ring.Visible = true
	self._ring.Position =
		UDim2.fromOffset(self._width / 2 + math.clamp(delta, -half, half) * self._pxPerDegree, 0)
	self._ringDistance.Text = string.format("%d m", marker.distance)
end

function Compass:update(heading: number)
	heading = heading % 360
	self._heading = heading
	if self._markerData then
		self:_drawMarkers()
	end
	if self._ringData then
		self:_drawRing()
	end
	self._tape.Position = UDim2.fromOffset(self._width / 2 - (heading + 180) * self._pxPerDegree, 0)
	self._readout.Text = tostring(math.floor(heading + 0.5) % 360)
end

-- Heading of a look direction, in degrees (0 = north / +Z, 90 = east / +X, 180 = south / -Z).
function Compass.headingOf(look: Vector3): number
	return math.deg(math.atan2(look.X, look.Z)) % 360
end

return Compass
