--[[
	Icons

	Original line-art icons for abilities and the HUD, drawn from thin Frames
	so they need no uploaded images. Each icon is a list of strokes in a 0..1
	box (x right, y down). Add an entry to DEFINITIONS to give a new ability an
	icon; unknown ids get a neutral diamond.
]]

local HudStyle = require(script.Parent.HudStyle)

local Icons = {}

type Stroke = { Vector2 }

local function v(x: number, y: number): Vector2
	return Vector2.new(x, y)
end

-- Points along an arc (angles in degrees, 0 = right, clockwise, y down).
local function arc(cx: number, cy: number, r: number, from: number, to: number, steps: number): Stroke
	local points = {}
	for i = 0, steps do
		local a = math.rad(from + (to - from) * i / steps)
		table.insert(points, v(cx + math.cos(a) * r, cy + math.sin(a) * r))
	end
	return points
end

local DEFINITIONS: { [string]: { Stroke } } = {
	-- Kestrel: forward dash. Two stacked chevrons with speed lines.
	Tailwind = {
		{ v(0.38, 0.22), v(0.62, 0.5), v(0.38, 0.78) },
		{ v(0.58, 0.22), v(0.82, 0.5), v(0.58, 0.78) },
		{ v(0.1, 0.36), v(0.3, 0.36) },
		{ v(0.04, 0.5), v(0.3, 0.5) },
		{ v(0.1, 0.64), v(0.3, 0.64) },
	},
	-- Kestrel ultimate: a gate frame with an air current passing through.
	CrosswindGate = {
		{ v(0.2, 0.85), v(0.2, 0.3), v(0.3, 0.15), v(0.7, 0.15), v(0.8, 0.3), v(0.8, 0.85) },
		arc(0.5, 0.55, 0.16, 180, 360, 8),
		{ v(0.08, 0.62), v(0.92, 0.62) },
		{ v(0.8, 0.54), v(0.92, 0.62), v(0.8, 0.7) },
	},
	-- Kestrel passive: drafting air lines.
	Slipstream = {
		{ v(0.12, 0.3), v(0.32, 0.22), v(0.52, 0.3), v(0.72, 0.22), v(0.88, 0.28) },
		{ v(0.12, 0.52), v(0.32, 0.44), v(0.52, 0.52), v(0.72, 0.44), v(0.88, 0.5) },
		{ v(0.12, 0.74), v(0.32, 0.66), v(0.52, 0.74), v(0.72, 0.66), v(0.88, 0.72) },
	},
	-- Lumen tactical: a dart with sonar rings.
	SonarDart = {
		{ v(0.12, 0.88), v(0.5, 0.5) },
		{ v(0.36, 0.5), v(0.5, 0.5), v(0.5, 0.64) },
		{ v(0.12, 0.88), v(0.12, 0.74) },
		{ v(0.12, 0.88), v(0.26, 0.88) },
		arc(0.5, 0.5, 0.2, 230, 400, 8),
		arc(0.5, 0.5, 0.36, 240, 390, 10),
	},
	-- Lumen ultimate: a wave front washing across.
	Tideline = {
		{
			v(0.08, 0.42),
			v(0.22, 0.3),
			v(0.36, 0.42),
			v(0.5, 0.3),
			v(0.64, 0.42),
			v(0.78, 0.3),
			v(0.92, 0.42),
		},
		{
			v(0.08, 0.64),
			v(0.22, 0.52),
			v(0.36, 0.64),
			v(0.5, 0.52),
			v(0.64, 0.64),
			v(0.78, 0.52),
			v(0.92, 0.64),
		},
		{ v(0.08, 0.84), v(0.92, 0.84) },
	},
	-- Lumen passive: sensing line with pressure ticks.
	LateralLine = {
		{ v(0.08, 0.5), v(0.92, 0.5) },
		{ v(0.22, 0.38), v(0.22, 0.62) },
		{ v(0.42, 0.32), v(0.42, 0.68) },
		{ v(0.62, 0.38), v(0.62, 0.62) },
		{ v(0.8, 0.44), v(0.8, 0.56) },
	},
	-- Halden tactical: an anchor post.
	AnchorPost = {
		{ v(0.5, 0.12), v(0.5, 0.82) },
		{ v(0.32, 0.28), v(0.68, 0.28) },
		arc(0.5, 0.5, 0.32, 20, 160, 10),
		{ v(0.16, 0.6), v(0.2, 0.62) },
		{ v(0.84, 0.6), v(0.8, 0.62) },
	},
	-- Halden ultimate: a wall of plates.
	Breakwall = {
		{ v(0.1, 0.82), v(0.1, 0.3), v(0.9, 0.3), v(0.9, 0.82), v(0.1, 0.82) },
		{ v(0.1, 0.56), v(0.9, 0.56) },
		{ v(0.36, 0.3), v(0.36, 0.56) },
		{ v(0.64, 0.3), v(0.64, 0.56) },
		{ v(0.5, 0.56), v(0.5, 0.82) },
		{ v(0.3, 0.16), v(0.7, 0.16) },
	},
	-- Halden passive: a heavy weight.
	Ballast = {
		{ v(0.28, 0.38), v(0.72, 0.38), v(0.86, 0.84), v(0.14, 0.84), v(0.28, 0.38) },
		arc(0.5, 0.28, 0.1, 0, 360, 10),
	},
	-- Ping markers (original line art for the ping system).
	PingGoing = {
		{ v(0.5, 0.92), v(0.5, 0.5) },
		arc(0.5, 0.34, 0.2, 0, 360, 12),
	},
	PingEnemy = {
		{ v(0.5, 0.08), v(0.9, 0.5), v(0.5, 0.92), v(0.1, 0.5), v(0.5, 0.08) },
		{ v(0.5, 0.3), v(0.5, 0.58) },
		{ v(0.5, 0.7), v(0.5, 0.74) },
	},
	PingItem = {
		{ v(0.14, 0.3), v(0.62, 0.3), v(0.86, 0.5), v(0.62, 0.7), v(0.14, 0.7), v(0.14, 0.3) },
		arc(0.64, 0.5, 0.05, 0, 360, 6),
	},
	PingDeathBox = {
		{ v(0.15, 0.4), v(0.85, 0.4), v(0.85, 0.82), v(0.15, 0.82), v(0.15, 0.4) },
		{ v(0.15, 0.4), v(0.28, 0.2), v(0.72, 0.2), v(0.85, 0.4) },
		{ v(0.5, 0.4), v(0.5, 0.82) },
	},
	PingBin = {
		{ v(0.15, 0.3), v(0.85, 0.3), v(0.85, 0.8), v(0.15, 0.8), v(0.15, 0.3) },
		{ v(0.15, 0.5), v(0.85, 0.5) },
		{ v(0.4, 0.62), v(0.6, 0.62) },
	},
	PingBanner = {
		{ v(0.3, 0.9), v(0.3, 0.12) },
		{ v(0.3, 0.14), v(0.82, 0.24), v(0.3, 0.46) },
	},
	PingBeacon = {
		{ v(0.5, 0.9), v(0.5, 0.4) },
		arc(0.5, 0.36, 0.1, 0, 360, 8),
		arc(0.5, 0.36, 0.26, 200, 340, 8),
		arc(0.5, 0.36, 0.26, 20, 160, 8),
	},
	PingDoor = {
		{ v(0.22, 0.9), v(0.22, 0.14), v(0.78, 0.14), v(0.78, 0.9) },
		{ v(0.62, 0.52), v(0.66, 0.52) },
		{ v(0.12, 0.9), v(0.88, 0.9) },
	},
	PingLooting = {
		{ v(0.22, 0.38), v(0.78, 0.38), v(0.86, 0.9), v(0.14, 0.9), v(0.22, 0.38) },
		{ v(0.34, 0.38), v(0.34, 0.24), v(0.66, 0.24), v(0.66, 0.38) },
	},
	PingAttacking = {
		{ v(0.14, 0.2), v(0.5, 0.5), v(0.14, 0.8) },
		{ v(0.5, 0.2), v(0.86, 0.5), v(0.5, 0.8) },
	},
	PingDefending = {
		{ v(0.5, 0.1), v(0.86, 0.24), v(0.82, 0.62), v(0.5, 0.9), v(0.18, 0.62), v(0.14, 0.24), v(0.5, 0.1) },
	},
	PingWatching = {
		arc(0.5, 0.5, 0.38, 200, 340, 8),
		arc(0.5, 0.5, 0.38, 20, 160, 8),
		arc(0.5, 0.5, 0.1, 0, 360, 8),
	},
	PingHeard = {
		arc(0.3, 0.5, 0.14, -50, 50, 6),
		arc(0.3, 0.5, 0.3, -50, 50, 8),
		arc(0.3, 0.5, 0.46, -50, 50, 10),
		{ v(0.14, 0.4), v(0.14, 0.6) },
	},
	PingEnemyWasHere = {
		{ v(0.3, 0.2), v(0.4, 0.5) },
		{ v(0.22, 0.56), v(0.36, 0.62) },
		{ v(0.6, 0.36), v(0.7, 0.66) },
		{ v(0.52, 0.72), v(0.66, 0.78) },
	},
	PingAvoid = {
		arc(0.5, 0.5, 0.38, 0, 360, 16),
		{ v(0.24, 0.24), v(0.76, 0.76) },
	},
	PingRegroup = {
		arc(0.5, 0.25, 0.08, 0, 360, 8),
		arc(0.22, 0.72, 0.08, 0, 360, 8),
		arc(0.78, 0.72, 0.08, 0, 360, 8),
		{ v(0.5, 0.33), v(0.26, 0.64) },
		{ v(0.5, 0.33), v(0.74, 0.64) },
	},
	PingHelp = {
		{
			v(0.38, 0.1),
			v(0.62, 0.1),
			v(0.62, 0.38),
			v(0.9, 0.38),
			v(0.9, 0.62),
			v(0.62, 0.62),
			v(0.62, 0.9),
		},
		{ v(0.38, 0.9), v(0.38, 0.62), v(0.1, 0.62), v(0.1, 0.38), v(0.38, 0.38), v(0.38, 0.1) },
	},
	PingHealing = {
		{ v(0.5, 0.16), v(0.5, 0.84) },
		{ v(0.16, 0.5), v(0.84, 0.5) },
	},
	PingNoRevive = {
		{
			v(0.38, 0.16),
			v(0.62, 0.16),
			v(0.62, 0.38),
			v(0.84, 0.38),
			v(0.84, 0.62),
			v(0.62, 0.62),
			v(0.62, 0.84),
		},
		{ v(0.38, 0.84), v(0.38, 0.62), v(0.16, 0.62), v(0.16, 0.38), v(0.38, 0.38), v(0.38, 0.16) },
		{ v(0.1, 0.9), v(0.9, 0.1) },
	},
	PingSystem = {
		{ v(0.5, 0.1), v(0.9, 0.5), v(0.5, 0.9), v(0.1, 0.5), v(0.5, 0.1) },
	},
	Fallback = {
		{ v(0.5, 0.14), v(0.86, 0.5), v(0.5, 0.86), v(0.14, 0.5), v(0.5, 0.14) },
	},
}

Icons.Definitions = DEFINITIONS

function Icons.has(id: string?): boolean
	return id ~= nil and DEFINITIONS[id] ~= nil
end

--[[
	Draws an icon into a new square Frame of `size` pixels. Returns the
	holder; recolour all strokes later with Icons.setColor(holder, color).
]]
function Icons.draw(parent: Instance, id: string?, size: number, color: Color3, thickness: number?): Frame
	local holder = HudStyle.frame(parent, {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
	})
	local strokes = (id and DEFINITIONS[id]) or DEFINITIONS.Fallback
	local width = thickness or math.max(2, math.floor(size / 16 + 0.5))
	for _, stroke in strokes do
		for i = 1, #stroke - 1 do
			HudStyle.line(holder, stroke[i] * size, stroke[i + 1] * size, width, color, holder.ZIndex)
		end
	end
	return holder
end

function Icons.setColor(holder: Frame, color: Color3, transparency: number?)
	for _, child in holder:GetChildren() do
		if child:IsA("Frame") then
			child.BackgroundColor3 = color
			if transparency then
				child.BackgroundTransparency = transparency
			end
		end
	end
end

function Icons.setZIndex(holder: Frame, zIndex: number)
	holder.ZIndex = zIndex
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child.ZIndex = zIndex
		end
	end
end

return Icons
