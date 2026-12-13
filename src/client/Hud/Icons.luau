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
