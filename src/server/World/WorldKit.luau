--[[
	WorldKit

	Exterior and architectural pieces for Driftline's named locations, on top
	of the interior SciFiKit (which owns the low-level part/detail/decor/glow/
	light helpers, pipes, ducts, consoles, crates, railings and vents). Read
	docs/WORLD.md for the art bible these pieces follow.

	Collision rule (the most important one in this file):
	  Only the big readable shapes collide: wall slabs, floor slabs, ramps,
	  stairs, machinery bodies, cover blocks. Every seam, rib, bolt, stain,
	  sign, lamp and trim is a non-colliding detail, so detail can never
	  change how movement, sliding, mantling or bullets behave. Small detail
	  is tagged "DriftlineDecor" (via SciFiKit.decor) so the Low preset can
	  hide it.

	Measurements shared by every location (same as MapSlice/Kit):
	  floor height 12, door 6 x 8 (large doors 10 x 11), window sill 3.5,
	  parapet 3, ramps <= 35 degrees, walk-in clearance >= 8 high.

	Orientation: like SciFiKit, a `base` CFrame sits at floor level; -Z is
	the side that faces the viewer, +X is to the right.
]]

local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local PropLibrary = require(script.Parent.Parent.Interior.PropLibrary)

local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local glow = SciFiKit.glow
local light = SciFiKit.light

local WorldKit = {}

WorldKit.FLOOR_HEIGHT = 12
WorldKit.DOOR_WIDTH = 6
WorldKit.DOOR_HEIGHT = 8
WorldKit.BIG_DOOR_WIDTH = 10
WorldKit.BIG_DOOR_HEIGHT = 11
WorldKit.WINDOW_SILL = 3.5
WorldKit.PARAPET = 3
WorldKit.MAX_RAMP_DEGREES = 35

-- Shared world palette (see docs/WORLD.md, "Material palette").
WorldKit.Colors = {
	Concrete = Color3.fromRGB(132, 134, 131),
	ConcreteLight = Color3.fromRGB(154, 156, 151),
	ConcreteDark = Color3.fromRGB(96, 100, 102),
	ConcreteWet = Color3.fromRGB(74, 82, 88), -- tide-darkened lower band
	Stain = Color3.fromRGB(70, 76, 80),
	Steel = Color3.fromRGB(78, 90, 104),
	SteelDark = Color3.fromRGB(46, 52, 62),
	Galvanized = Color3.fromRGB(150, 156, 162),
	Rust = Color3.fromRGB(128, 76, 50),
	Safety = Color3.fromRGB(240, 186, 34), -- safety yellow
	Signal = Color3.fromRGB(232, 92, 40), -- signal orange
	AuthorityTeal = Color3.fromRGB(38, 140, 150), -- Meridian Hydraulic Authority
	TrustBrass = Color3.fromRGB(170, 140, 86), -- Halden Astronomical Trust
	TrustStone = Color3.fromRGB(176, 164, 146),
	VerdanceWhite = Color3.fromRGB(226, 232, 230), -- Verdance Biosystems
	VerdanceGreen = Color3.fromRGB(80, 220, 150),
	Glass = Color3.fromRGB(160, 200, 210),
	Water = Color3.fromRGB(46, 78, 88),
	Asphalt = Color3.fromRGB(62, 64, 66),
	Ground = Color3.fromRGB(110, 118, 96),
	LampCool = Color3.fromRGB(210, 230, 255),
	LampWarm = Color3.fromRGB(255, 196, 140),
	Warning = Color3.fromRGB(255, 70, 40),
}
local C = WorldKit.Colors

-- Tags read by the client (src/client/World/WorldAnimation.client.luau).
WorldKit.Tags = {
	Spin = "DriftlineSpin", -- Model; attributes Axis (Vector3, in its pivot's space), Speed (rad/s)
	Beacon = "DriftlineBeacon", -- Part with a SpotLight; rotates and blinks
	Pulse = "DriftlinePulse", -- Neon part; attributes Period (s), Min/Max (0-1 transparency)
	Door = "DriftlineAutoDoor", -- Model; slides its "Leaf" parts open when someone is near
	Screen = "DriftlineScreen", -- SurfaceGui with animated bars
}

--[[
	Coordinate helpers for a location built around `origin` (local coords):
	  at(x, y, z, face?) -> CFrame   face "N"/"S"/"E"/"W" turns the piece's
	                                  front (-Z) to look that way
	  pt(x, y, z) -> Vector3
	  box(parent, name, x0, x1, y0, y1, z0, z1, color?, material?) -> Part
	                                  collidable block from two corners
]]
WorldKit.FACE = {
	S = CFrame.new(),
	N = CFrame.Angles(0, math.pi, 0),
	W = CFrame.Angles(0, math.pi / 2, 0),
	E = CFrame.Angles(0, -math.pi / 2, 0),
}

function WorldKit.helpers(origin: CFrame)
	local function at(x: number, y: number, z: number, face: string?): CFrame
		return origin * CFrame.new(x, y, z) * (if face then WorldKit.FACE[face] else CFrame.new())
	end
	local function pt(x: number, y: number, z: number): Vector3
		return (origin * CFrame.new(x, y, z)).Position
	end
	local function box(
		parent: Instance,
		name: string,
		x0: number,
		x1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number,
		color: Color3?,
		material: Enum.Material?
	): Part
		return WorldKit.block(
			parent,
			name,
			Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0)),
			at((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
			color,
			material
		)
	end
	return at, pt, box
end

function WorldKit.model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end
local model = WorldKit.model

-- Collidable block in a world material (concrete by default).
function WorldKit.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3?,
	material: Enum.Material?
): Part
	return part(parent, name, size, cframe, color or C.Concrete, material or Enum.Material.Concrete)
end

--[[
	Cast concrete wall, `length` along local X, `height` tall, `thickness`
	deep (extends into +Z from the base). Collides as one slab per solid strip.
	Openings: { center, width, bottom, top } in wall coordinates.
	Detail (non-colliding): pour lines, panel joints, a darker wet/stain band
	at the foot, a capping strip, and a few rain streaks.
]]
export type Opening = { center: number, width: number, bottom: number, top: number }

function WorldKit.wall(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	thickness: number?,
	openings: { Opening }?,
	options: { [string]: any }?
): Model
	local opts = options or {}
	local t = thickness or 1
	local color = opts.color or C.Concrete
	local material = opts.material or Enum.Material.Concrete
	local m = model(parent, opts.name or "Wall")
	local holes = table.clone(openings or {})
	table.sort(holes, function(a, b)
		return a.center < b.center
	end)

	local function solid(x0: number, x1: number, y0: number, y1: number)
		if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local p = part(
			m,
			"Slab",
			Vector3.new(x1 - x0, y1 - y0, t),
			base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, t / 2),
			color,
			material
		)
		p.CastShadow = true
	end
	local cursor = -length / 2
	for _, hole in holes do
		local left = hole.center - hole.width / 2
		local right = hole.center + hole.width / 2
		solid(cursor, left, 0, height)
		solid(left, right, 0, hole.bottom)
		solid(left, right, hole.top, height)
		cursor = right
	end
	solid(cursor, length / 2, 0, height)

	-- Openings get a dark reveal frame so they read as built, not cut.
	for _, hole in holes do
		local h = hole.top - hole.bottom
		local frameColor = opts.frameColor or C.SteelDark
		for _, side in { -1, 1 } do
			detail(
				m,
				"Jamb",
				Vector3.new(0.5, h, t + 0.3),
				base * CFrame.new(hole.center + side * (hole.width / 2 + 0.2), hole.bottom + h / 2, t / 2),
				frameColor,
				Enum.Material.Metal
			)
		end
		detail(
			m,
			"Head",
			Vector3.new(hole.width + 0.9, 0.6, t + 0.3),
			base * CFrame.new(hole.center, hole.top + 0.25, t / 2),
			frameColor,
			Enum.Material.Metal
		)
		if hole.bottom > 0.5 then
			detail(
				m,
				"Sill",
				Vector3.new(hole.width + 0.9, 0.35, t + 0.5),
				base * CFrame.new(hole.center, hole.bottom - 0.1, t / 2),
				C.ConcreteLight,
				Enum.Material.Concrete
			)
		end
	end

	if opts.plain then
		return m
	end
	-- Foot band: darker, slightly proud (tide line / splash zone / dirt).
	local foot = opts.footHeight or 2.5
	decor(
		m,
		"FootBand",
		Vector3.new(length, foot, 0.12),
		base * CFrame.new(0, foot / 2, -0.05),
		opts.footColor or C.ConcreteWet,
		Enum.Material.Concrete
	)
	-- Horizontal pour lines every 4 studs.
	local y = 4
	while y < height - 0.5 do
		decor(
			m,
			"PourLine",
			Vector3.new(length, 0.14, 0.1),
			base * CFrame.new(0, y, -0.04),
			C.ConcreteDark,
			Enum.Material.Concrete
		)
		y += 4
	end
	-- Vertical joints every `jointSpacing` studs.
	local spacing = opts.jointSpacing or 8
	local count = math.floor(length / spacing)
	for i = 1, count - 1 do
		local x = -length / 2 + i * (length / count)
		decor(
			m,
			"Joint",
			Vector3.new(0.18, height, 0.12),
			base * CFrame.new(x, height / 2, -0.05),
			C.ConcreteDark,
			Enum.Material.Concrete
		)
	end
	-- Cap.
	if not opts.noCap then
		detail(
			m,
			"Cap",
			Vector3.new(length + 0.4, 0.6, t + 0.4),
			base * CFrame.new(0, height + 0.3, t / 2),
			C.ConcreteLight,
			Enum.Material.Concrete
		)
	end
	-- Rain streaks under the cap (deterministic positions).
	local streaks = opts.streaks or math.floor(length / 14)
	for i = 1, streaks do
		local x = -length / 2 + (i - 0.5) * (length / streaks) + math.sin(i * 12.9898) * 2
		local streakLength = height * (0.25 + 0.2 * ((i * 7) % 3))
		local streak = decor(
			m,
			"Streak",
			Vector3.new(0.9 + (i % 2) * 0.6, streakLength, 0.06),
			base * CFrame.new(x, height - streakLength / 2, -0.06),
			C.Stain,
			Enum.Material.Concrete
		)
		streak.Transparency = 0.55
	end
	return m
end

-- Flat floor/roof slab: `base` = center of its top surface.
function WorldKit.slab(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	thickness: number?,
	color: Color3?,
	material: Enum.Material?
): Part
	local t = thickness or 1
	return part(
		parent,
		"Slab",
		Vector3.new(width, t, depth),
		base * CFrame.new(0, -t / 2, 0),
		color or C.ConcreteDark,
		material or Enum.Material.Concrete
	)
end

--[[
	Ramp with stair treads painted on, from `a` (bottom, on the floor) to `b`
	(top edge). The walk surface is one tilted plank (smooth for sliding).
	Errors in Studio if steeper than MAX_RAMP_DEGREES.
]]
function WorldKit.ramp(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	width: number,
	options: { [string]: any }?
): Model
	local opts = options or {}
	local m = model(parent, opts.name or "Ramp")
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
	local angle = math.deg(math.atan2(b.Y - a.Y, flat))
	if angle > WorldKit.MAX_RAMP_DEGREES + 0.5 then
		warn(string.format("[World] Ramp %s is %.1f degrees (limit %d)", m:GetFullName(), angle, 35))
	end
	m:SetAttribute("SlopeDegrees", math.floor(angle * 10 + 0.5) / 10)
	local length = (b - a).Magnitude
	local frame = CFrame.lookAt((a + b) / 2, b)
	-- Extend down past the bottom only (no bump at the top edge).
	local plank = part(
		m,
		"Walk",
		Vector3.new(width, 1, length + 0.8),
		frame * CFrame.new(0, -0.5, 0.4),
		opts.color or C.SteelDark,
		opts.material or Enum.Material.DiamondPlate
	)
	plank.CastShadow = true
	-- Tread nosings every ~1.6 studs along the slope (paint only).
	local treads = if opts.noNosing then 0 else math.floor(length / 1.6)
	for i = 1, treads - 1 do
		local z = -length / 2 + i * (length / treads)
		decor(
			m,
			"Nosing",
			Vector3.new(width - 0.4, 0.05, 0.25),
			frame * CFrame.new(0, 0.02, z),
			C.Safety,
			Enum.Material.SmoothPlastic
		)
	end
	-- Side stringers (detail, so they never snag a slide).
	for _, side in { -1, 1 } do
		detail(
			m,
			"Stringer",
			Vector3.new(0.4, 1.4, length),
			frame * CFrame.new(side * (width / 2 + 0.2), -0.3, 0),
			C.Steel,
			Enum.Material.Metal
		)
	end
	if opts.railing ~= false then
		for _, side in (opts.railSides or { -1, 1 }) do
			local offset = frame.RightVector * side * (width / 2 + 0.2)
			-- Start the rail where the drop beside the ramp is ~2 studs, so
			-- you can step off the low end sideways.
			local start = math.clamp(2 / math.max(b.Y - a.Y, 0.1), 0, 0.5)
			SciFiKit.railing(m, a:Lerp(b, start) + offset, b + offset, 3.5)
		end
	end
	return m
end

-- Steel I-beam between two points (collidable flange body, detail web lines).
function WorldKit.beam(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	depth: number?,
	color: Color3?,
	collide: boolean?
): Model
	local m = model(parent, "Beam")
	local d = depth or 1.6
	local length = (b - a).Magnitude
	local frame = CFrame.lookAt((a + b) / 2, b)
	local maker = if collide then part else detail
	maker(m, "Web", Vector3.new(d * 0.25, d, length), frame, color or C.Steel, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		detail(
			m,
			"Flange",
			Vector3.new(d * 0.8, d * 0.14, length),
			frame * CFrame.new(0, side * d * 0.46, 0),
			color or C.Steel,
			Enum.Material.Metal
		)
	end
	return m
end

-- Lattice truss between two points (two chords + diagonals). Detail only.
function WorldKit.truss(parent: Instance, a: Vector3, b: Vector3, height: number, color: Color3?): Model
	local m = model(parent, "Truss")
	local col = color or C.Steel
	local up = Vector3.new(0, height, 0)
	SciFiKit.cylinderBetween(m, "Chord", a, b, 0.45, col, Enum.Material.Metal, true)
	SciFiKit.cylinderBetween(m, "Chord", a + up, b + up, 0.45, col, Enum.Material.Metal, true)
	local panels = math.max(1, math.floor((b - a).Magnitude / height))
	for i = 0, panels - 1 do
		local p0 = a:Lerp(b, i / panels)
		local p1 = a:Lerp(b, (i + 1) / panels)
		SciFiKit.cylinderBetween(m, "Diag", p0, p1 + up, 0.25, col, Enum.Material.Metal, "decor")
		SciFiKit.cylinderBetween(m, "Post", p1, p1 + up, 0.3, col, Enum.Material.Metal, "decor")
	end
	return m
end

-- Square column with a base plinth and capital. `base` = floor point.
function WorldKit.column(
	parent: Instance,
	base: CFrame,
	height: number,
	width: number?,
	color: Color3?,
	material: Enum.Material?
): Model
	local m = model(parent, "Column")
	local w = width or 2
	part(
		m,
		"Shaft",
		Vector3.new(w, height, w),
		base * CFrame.new(0, height / 2, 0),
		color or C.Concrete,
		material or Enum.Material.Concrete
	)
	detail(
		m,
		"Plinth",
		Vector3.new(w + 0.5, 1, w + 0.5),
		base * CFrame.new(0, 0.5, 0),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	detail(
		m,
		"Capital",
		Vector3.new(w + 0.6, 0.8, w + 0.6),
		base * CFrame.new(0, height - 0.4, 0),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	return m
end

--[[
	Signage with original text on a plate. `base` = plate center, text faces -Z.
	style: "authority" (teal), "hazard" (yellow), "trust" (brass on dark),
	"verdance" (white on green), "stencil" (painted directly, no plate).
]]
function WorldKit.sign(
	parent: Instance,
	base: CFrame,
	text: string,
	size: Vector2,
	style: string?,
	sub: string?
): Part
	local s = style or "authority"
	local plateColor, textColor, font = C.AuthorityTeal, Color3.fromRGB(235, 245, 245), Enum.Font.GothamBold
	if s == "hazard" then
		plateColor, textColor = C.Safety, Color3.fromRGB(20, 20, 20)
	elseif s == "trust" then
		plateColor, textColor, font = Color3.fromRGB(36, 34, 32), C.TrustBrass, Enum.Font.Antique
	elseif s == "verdance" then
		plateColor, textColor, font = C.VerdanceWhite, Color3.fromRGB(30, 110, 80), Enum.Font.Gotham
	elseif s == "stencil" then
		plateColor, textColor, font = C.Concrete, Color3.fromRGB(40, 44, 48), Enum.Font.Arcade
	end
	local plate = detail(
		parent,
		"Sign",
		Vector3.new(size.X, size.Y, 0.15),
		base,
		plateColor,
		Enum.Material.SmoothPlastic
	)
	if s == "stencil" then
		plate.Transparency = 1
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	gui.MaxDistance = 260
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = if sub then UDim2.fromScale(0.92, 0.62) else UDim2.fromScale(0.92, 0.8)
	label.Position = if sub then UDim2.fromScale(0.04, 0.06) else UDim2.fromScale(0.04, 0.1)
	label.Font = font
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = textColor
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = gui
	if sub then
		local small = label:Clone()
		small.Size = UDim2.fromScale(0.92, 0.26)
		small.Position = UDim2.fromScale(0.04, 0.7)
		small.Font = Enum.Font.Gotham
		small.Text = sub
		small.Parent = gui
	end
	return plate
end

-- Big lettering mounted on a structure (landmark names), lit from below.
function WorldKit.letters(parent: Instance, base: CFrame, text: string, height: number, color: Color3?): Part
	local width = #text * height * 0.72
	local plate = detail(parent, "Letters", Vector3.new(width, height, 0.2), base, C.SteelDark)
	plate.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.LightInfluence = 0.4
	gui.Brightness = 1.6
	gui.MaxDistance = 2000
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = color or Color3.fromRGB(240, 244, 246)
	label.Parent = gui
	return plate
end

-- Bulkhead wall lamp (caged, warm or cool). `base` = wall point, facing -Z.
function WorldKit.wallLamp(parent: Instance, base: CFrame, color: Color3?, range: number?): Model
	local m = model(parent, "WallLamp")
	local col = color or C.LampCool
	detail(
		m,
		"Back",
		Vector3.new(1.4, 1, 0.3),
		base * CFrame.new(0, 0, -0.15),
		C.SteelDark,
		Enum.Material.Metal
	)
	local bulb = glow(m, "Bulb", Vector3.new(1, 0.6, 0.4), base * CFrame.new(0, 0, -0.45), col)
	decor(m, "Cage", Vector3.new(1.2, 0.12, 0.6), base * CFrame.new(0, 0.38, -0.45), C.SteelDark)
	decor(m, "Cage", Vector3.new(1.2, 0.12, 0.6), base * CFrame.new(0, -0.38, -0.45), C.SteelDark)
	local l = light(bulb, "SpotLight", col, range or 18, 1.4, Enum.NormalId.Front)
	l.Angle = 120
	return m
end

-- Floodlight mast: pole, cross arm, two angled heads with spot lights.
-- `base` = ground point; lights aim toward -Z and down.
function WorldKit.floodMast(parent: Instance, base: CFrame, height: number, color: Color3?): Model
	local m = model(parent, "FloodMast")
	local col = color or C.LampCool
	part(
		m,
		"Pole",
		Vector3.new(height, 1, 1),
		base * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Galvanized,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	detail(
		m,
		"Foot",
		Vector3.new(2.4, 1, 2.4),
		base * CFrame.new(0, 0.5, 0),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	detail(
		m,
		"Arm",
		Vector3.new(6, 0.4, 0.4),
		base * CFrame.new(0, height - 0.5, 0),
		C.Galvanized,
		Enum.Material.Metal
	)
	for _, side in { -1, 1 } do
		local head = base * CFrame.new(side * 2.4, height, -0.4) * CFrame.Angles(math.rad(-35), 0, 0)
		detail(m, "Head", Vector3.new(1.8, 1.2, 1), head, C.SteelDark, Enum.Material.Metal)
		local lens = glow(m, "Lens", Vector3.new(1.5, 0.9, 0.1), head * CFrame.new(0, 0, -0.52), col)
		if side == 1 then
			local l = light(lens, "SpotLight", col, 60, 2.2, Enum.NormalId.Front)
			l.Angle = 70
		end
	end
	return m
end

-- Rotating warning beacon (client spins it). `base` = mount point on top of something.
function WorldKit.beacon(parent: Instance, base: CFrame, color: Color3?): Part
	local col = color or C.Signal
	detail(
		parent,
		"BeaconBase",
		Vector3.new(1, 0.5, 1),
		base * CFrame.new(0, 0.25, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	local dome = glow(parent, "Beacon", Vector3.new(0.9, 0.8, 0.9), base * CFrame.new(0, 0.9, 0), col)
	dome.Shape = Enum.PartType.Ball
	dome.Transparency = 0.15
	local l = light(dome, "SpotLight", col, 26, 3, Enum.NormalId.Front)
	l.Angle = 50
	l.Shadows = false
	dome:AddTag(WorldKit.Tags.Beacon)
	return dome
end

-- Shipping container (ribbed, with doors and a code). `base` = ground center.
function WorldKit.container(
	parent: Instance,
	base: CFrame,
	color: Color3,
	code: string?,
	long: boolean?
): Model
	local m = model(parent, "Container")
	local length = if long then 24 else 12
	local size = Vector3.new(length, 8.6, 8)
	part(m, "Body", size, base * CFrame.new(0, size.Y / 2, 0), color, Enum.Material.Metal)
	local ribs = math.floor(length / 1.6)
	for i = 1, ribs - 1 do
		local x = -length / 2 + i * (length / ribs)
		for _, z in { -1, 1 } do
			decor(
				m,
				"Rib",
				Vector3.new(0.35, size.Y - 1.2, 0.18),
				base * CFrame.new(x, size.Y / 2, z * (size.Z / 2 + 0.05)),
				color:Lerp(Color3.new(0, 0, 0), 0.25),
				Enum.Material.Metal
			)
		end
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			detail(
				m,
				"CornerPost",
				Vector3.new(0.6, size.Y, 0.6),
				base * CFrame.new(x * (length / 2 - 0.25), size.Y / 2, z * (size.Z / 2 - 0.25)),
				color:Lerp(Color3.new(0, 0, 0), 0.4),
				Enum.Material.Metal
			)
		end
	end
	-- Door end (+X): lock bars.
	for i = -1, 2 do
		decor(
			m,
			"LockBar",
			Vector3.new(0.12, size.Y - 1, 0.2),
			base * CFrame.new(length / 2 + 0.08, size.Y / 2, i * 1.6 - 0.8) * CFrame.Angles(0, math.pi / 2, 0),
			C.Galvanized,
			Enum.Material.Metal
		)
	end
	if code then
		WorldKit.sign(
			m,
			base * CFrame.new(-length / 4, size.Y - 1.6, -size.Z / 2 - 0.12),
			code,
			Vector2.new(5, 1.2),
			"stencil"
		)
	end
	return m
end

-- Concrete jersey barrier (waist cover). `base` = ground center, long along X.
function WorldKit.barrier(parent: Instance, base: CFrame, length: number?, color: Color3?): Model
	local m = model(parent, "Barrier")
	local l = length or 8
	part(
		m,
		"Body",
		Vector3.new(l, 3.4, 1.6),
		base * CFrame.new(0, 1.7, 0),
		color or C.ConcreteLight,
		Enum.Material.Concrete
	)
	detail(
		m,
		"Foot",
		Vector3.new(l, 1, 2.6),
		base * CFrame.new(0, 0.5, 0),
		color or C.ConcreteLight,
		Enum.Material.Concrete
	)
	for _, side in { -1, 1 } do
		decor(
			m,
			"Stripe",
			Vector3.new(l * 0.25, 0.6, 1.7),
			base * CFrame.new(side * l * 0.3, 2.6, 0),
			C.Signal,
			Enum.Material.SmoothPlastic
		)
	end
	return m
end

--[[
	Horizontal pump or turbine housing: a big cylinder on a cradle with
	flanges, ribs and an inspection hatch. `base` = floor point under the
	middle; the axis runs along local X. Body collides (it is cover).
]]
function WorldKit.pumpHousing(
	parent: Instance,
	base: CFrame,
	length: number,
	diameter: number,
	color: Color3?
): Model
	local m = model(parent, "PumpHousing")
	local col = color or C.AuthorityTeal
	local axisY = diameter / 2 + 1.2
	part(
		m,
		"Body",
		Vector3.new(length, diameter, diameter),
		base * CFrame.new(0, axisY, 0),
		col,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for _, x in { -0.5, -0.17, 0.17, 0.5 } do
		detail(
			m,
			"Flange",
			Vector3.new(0.8, diameter + 0.8, diameter + 0.8),
			base * CFrame.new(x * (length - 0.8), axisY, 0),
			C.SteelDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	for i = 1, 5 do
		decor(
			m,
			"Rib",
			Vector3.new(0.3, diameter + 0.3, diameter + 0.3),
			base * CFrame.new(-length / 2 + i * length / 6, axisY, 0),
			col:Lerp(Color3.new(0, 0, 0), 0.25),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	-- Cradle saddles (collide: they sit under the body anyway).
	for _, x in { -0.32, 0.32 } do
		part(
			m,
			"Saddle",
			Vector3.new(2, axisY, diameter * 0.8),
			base * CFrame.new(x * length, axisY / 2, 0),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	-- Plinth (machinery foundation).
	part(
		m,
		"Foundation",
		Vector3.new(length + 2, 0.8, diameter + 2),
		base * CFrame.new(0, 0.4, 0),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	-- Inspection hatch and status light.
	detail(
		m,
		"Hatch",
		Vector3.new(3, 2.4, 0.3),
		base * CFrame.new(length * 0.12, axisY + 0.4, -diameter / 2 - 0.05),
		C.SteelDark,
		Enum.Material.DiamondPlate
	)
	local status = glow(
		m,
		"Status",
		Vector3.new(0.6, 0.3, 0.1),
		base * CFrame.new(length * 0.12, axisY + 2, -diameter / 2 - 0.1),
		C.VerdanceGreen
	)
	status:AddTag(WorldKit.Tags.Pulse)
	status:SetAttribute("Period", 2.2)
	-- Baked mesh (ASSET_IMPORT step F) is modelled at 28 x 8 only. Body,
	-- saddles and foundation keep colliding (invisible); the pulsing
	-- status light stays a Part so the animator still drives it.
	if math.abs(length - 28) < 0.01 and math.abs(diameter - 8) < 0.01 then
		PropLibrary.swap(m, "PumpHousing", base, nil, { accent = col, keep = { Status = true } })
	end
	return m
end

--[[
	Radial sluice gate leaf (faceted Parts, all non-colliding detail).
	`base` = bottom centre of the leaf at its crest line; the leaf bulges
	toward local +X and spans `width` along local Z, 4 x 4.2 high. Swaps to
	the baked SluiceGateWide/Narrow mesh at widths 21 / 11.
]]
function WorldKit.radialGate(parent: Instance, base: CFrame, width: number, color: Color3?): Model
	local m = model(parent, "RadialGate")
	local col = color or C.AuthorityTeal
	for k = 0, 3 do
		local y = k * 4.2
		local back = math.abs(k - 1.5) * 0.9
		detail(
			m,
			"GateLeaf",
			Vector3.new(1, 4.4, width),
			base * CFrame.new(-back, y + 2.1, 0) * CFrame.Angles(0, 0, math.rad((k - 1.5) * 9)),
			col,
			Enum.Material.Metal
		)
		decor(
			m,
			"GateRib",
			Vector3.new(1.2, 0.5, width),
			base * CFrame.new(0.2 - back, y + 4.2, 0),
			C.SteelDark,
			Enum.Material.Metal
		)
	end
	local variant = if math.abs(width - 21) < 0.01
		then "SluiceGateWide"
		elseif math.abs(width - 11) < 0.01 then "SluiceGateNarrow"
		else nil
	if variant then
		PropLibrary.swap(m, variant, base, nil, { accent = col })
	end
	return m
end

--[[
	Gantry hoist drum: `base` = drum centre, drum axis along local X
	(length 6, diameter 3.2). Non-colliding detail. The baked HoistDrum mesh
	adds bearing pedestals (down to 2.3 below the axis), gear, motor, brake.
]]
function WorldKit.hoistDrum(parent: Instance, base: CFrame, color: Color3?): Model
	local m = model(parent, "HoistDrum")
	local col = color or C.Safety
	detail(m, "Drum", Vector3.new(6, 3.2, 3.2), base, col, Enum.Material.Metal, Enum.PartType.Cylinder)
	PropLibrary.swap(m, "HoistDrum", base, nil, { accent = col })
	return m
end

--[[
	Handwheel valve: `base` = wheel centre, wheel axis along local Y. Stem
	runs down `diameter / 2` (1.2 at the default 2.4). Non-colliding detail;
	the baked ValveWheel mesh (yoke + bonnet) scales with the diameter.
]]
function WorldKit.valveWheel(parent: Instance, base: CFrame, diameter: number?, color: Color3?): Model
	local m = model(parent, "ValveWheel")
	local d = diameter or 2.4
	local col = color or C.Signal
	detail(
		m,
		"Valve",
		Vector3.new(0.3, d, d),
		base * CFrame.Angles(0, 0, math.pi / 2),
		col,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	decor(
		m,
		"ValveStem",
		Vector3.new(0.3, d / 2, 0.3),
		base * CFrame.new(0, -d / 4, 0),
		C.SteelDark,
		Enum.Material.Metal
	)
	PropLibrary.swap(m, "ValveWheel", base, Vector3.one * (d / 2.4), { accent = col })
	return m
end

--[[
	Pipe elbow at `corner` where a pipe arriving along `dirIn` turns to
	`dirOut` (directions of flow). Part version: a ball of 1.1 x diameter.
	Bends within 4 degrees of 45 swap to the baked flanged PipeElbow45 (scaled by
	diameter / 4). Non-colliding detail; the pipes keep their own collision.
]]
function WorldKit.pipeElbow(
	parent: Instance,
	corner: Vector3,
	dirIn: Vector3,
	dirOut: Vector3,
	diameter: number,
	color: Color3?
): Model
	local m = model(parent, "PipeElbow")
	local col = color or C.SteelDark
	detail(
		m,
		"Elbow",
		Vector3.one * diameter * 1.1,
		CFrame.new(corner),
		col,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	local d1, d2 = dirIn.Unit, dirOut.Unit
	local cosA = d1:Dot(d2)
	-- Within 4 degrees of 45 (Tidewall's discharge rises at ~47.7).
	if math.abs(math.deg(math.acos(math.clamp(cosA, -1, 1))) - 45) < 4 then
		local back = -d1
		local up = (d2 - d1 * cosA).Unit
		local right = up:Cross(back)
		local base = CFrame.fromMatrix(corner, right, up, back)
		PropLibrary.swap(m, "PipeElbow45", base, Vector3.one * (diameter / 4))
	end
	return m
end

--[[
	Spinning fan/rotor model for the client animator. `base` = hub center,
	axis along local Z. Blades are detail. Returns the rotor Model.
]]
function WorldKit.rotor(
	parent: Instance,
	base: CFrame,
	diameter: number,
	blades: number,
	speed: number,
	color: Color3?
): Model
	local m = model(parent, "Rotor")
	local col = color or C.Galvanized
	local hub = detail(
		m,
		"Hub",
		Vector3.new(0.8, diameter * 0.18, diameter * 0.18),
		base * CFrame.Angles(0, math.pi / 2, 0),
		C.SteelDark,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	m.PrimaryPart = hub
	for i = 0, blades - 1 do
		detail(
			m,
			"Blade",
			Vector3.new(diameter * 0.12, diameter * 0.46, 0.2),
			base
				* CFrame.Angles(0, 0, i * math.pi * 2 / blades)
				* CFrame.new(0, diameter * 0.25, 0)
				* CFrame.Angles(0, math.rad(25), 0),
			col,
			Enum.Material.Metal
		)
	end
	-- The hub (pivot) is a cylinder whose own X axis is the rotor axis.
	m:SetAttribute("Axis", Vector3.new(1, 0, 0))
	m:SetAttribute("Speed", speed)
	m:AddTag(WorldKit.Tags.Spin)
	return m
end

-- Electrical cabinet bank (cover-height row of cabinets). `base` = floor, facing -Z.
function WorldKit.cabinets(parent: Instance, base: CFrame, count: number): Model
	local m = model(parent, "Cabinets")
	local w = 2.4
	part(
		m,
		"Bank",
		Vector3.new(w * count, 7, 2),
		base * CFrame.new(0, 3.5, 0),
		Color3.fromRGB(176, 182, 186),
		Enum.Material.Metal
	)
	for i = 1, count do
		local x = -w * count / 2 + w * (i - 0.5)
		decor(
			m,
			"Door",
			Vector3.new(w - 0.2, 6.4, 0.1),
			base * CFrame.new(x, 3.6, -1.03),
			Color3.fromRGB(160, 166, 172)
		)
		decor(
			m,
			"Handle",
			Vector3.new(0.12, 1, 0.15),
			base * CFrame.new(x + w / 2 - 0.45, 3.6, -1.1),
			C.SteelDark
		)
		local led = glow(
			m,
			"Led",
			Vector3.new(0.25, 0.25, 0.1),
			base * CFrame.new(x - w / 2 + 0.5, 6.2, -1.1),
			if i % 3 == 0 then C.Warning else C.VerdanceGreen
		)
		if i % 3 == 0 then
			led:AddTag(WorldKit.Tags.Pulse)
			led:SetAttribute("Period", 0.9)
		end
		decor(m, "Label", Vector3.new(1.2, 0.5, 0.1), base * CFrame.new(x, 5.4, -1.1), C.Safety)
	end
	return m
end

--[[
	Cosmetic automatic sliding door, fitted into an opening. Always passable:
	the leaves never collide or block queries, so gameplay is the same as an
	open doorway. The client slides the leaves open when anyone is within
	`Radius` studs and closes them otherwise. `base` = floor center of the
	opening, facing -Z.
]]
function WorldKit.autoDoor(
	parent: Instance,
	base: CFrame,
	width: number,
	height: number,
	color: Color3?
): Model
	local m = model(parent, "AutoDoor")
	local col = color or C.Steel
	for _, side in { -1, 1 } do
		local leaf = detail(
			m,
			"Leaf",
			Vector3.new(width / 2, height, 0.4),
			base * CFrame.new(side * width / 4, height / 2, 0),
			col,
			Enum.Material.Metal
		)
		leaf:SetAttribute("Side", side)
		local stripe = decor(
			m,
			"LeafStripe",
			Vector3.new(width / 2 - 0.4, 0.5, 0.45),
			base * CFrame.new(side * width / 4, height * 0.55, 0),
			C.Safety
		)
		stripe:SetAttribute("Side", side)
		local window = detail(
			m,
			"LeafWindow",
			Vector3.new(width / 2 - 1.4, height * 0.25, 0.46),
			base * CFrame.new(side * width / 4, height * 0.75, 0),
			C.Glass,
			Enum.Material.Glass
		)
		window.Transparency = 0.5
		window:SetAttribute("Side", side)
	end
	local signal = glow(
		m,
		"Signal",
		Vector3.new(1.2, 0.3, 0.2),
		base * CFrame.new(0, height + 0.6, -0.3),
		C.VerdanceGreen
	)
	signal.Name = "Signal"
	m:SetAttribute("Width", width)
	m:SetAttribute("Radius", 16)
	m:AddTag(WorldKit.Tags.Door)
	return m
end

-- Wall screen with an animated status readout. `base` = screen center facing -Z.
function WorldKit.screen(parent: Instance, base: CFrame, size: Vector2, title: string, color: Color3?): Part
	local col = color or C.AuthorityTeal
	local frame = detail(
		parent,
		"ScreenFrame",
		Vector3.new(size.X + 0.4, size.Y + 0.4, 0.3),
		base * CFrame.new(0, 0, 0.1),
		C.SteelDark
	)
	frame.Material = Enum.Material.Metal
	local panel = detail(
		parent,
		"Screen",
		Vector3.new(size.X, size.Y, 0.1),
		base * CFrame.new(0, 0, -0.08),
		Color3.fromRGB(10, 16, 20)
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.MaxDistance = 120
	gui.Parent = panel
	local header = Instance.new("TextLabel")
	header.BackgroundColor3 = col
	header.BorderSizePixel = 0
	header.Size = UDim2.fromScale(1, 0.2)
	header.Font = Enum.Font.GothamBold
	header.Text = "  " .. title
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextScaled = true
	header.TextColor3 = Color3.fromRGB(10, 16, 20)
	header.Parent = gui
	for i = 1, 5 do
		local track = Instance.new("Frame")
		track.Name = "Track"
		track.BackgroundColor3 = Color3.fromRGB(28, 40, 46)
		track.BorderSizePixel = 0
		track.Position = UDim2.fromScale(0.06, 0.24 + i * 0.13)
		track.Size = UDim2.fromScale(0.88, 0.08)
		track.Parent = gui
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.BackgroundColor3 = if i == 4 then C.Signal else col:Lerp(Color3.new(1, 1, 1), 0.2)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromScale(0.3 + 0.12 * i, 1)
		bar:SetAttribute("Seed", i * 1.7)
		bar.Parent = track
	end
	gui:AddTag(WorldKit.Tags.Screen)
	local l = light(panel, "SurfaceLight", col, 8, 0.6, Enum.NormalId.Front)
	l.Shadows = false
	return panel
end

-- Steam/spray vent: a small ParticleEmitter using Roblox's built-in smoke texture.
function WorldKit.steam(parent: Instance, cframe: CFrame, rate: number?, color: Color3?): Part
	local anchor = detail(parent, "SteamVent", Vector3.new(0.4, 0.4, 0.4), cframe, C.SteelDark)
	anchor.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(color or Color3.fromRGB(230, 236, 240))
	emitter.LightEmission = 0.05
	emitter.LightInfluence = 1
	emitter.Rate = rate or 6
	emitter.Lifetime = NumberRange.new(2.5, 4)
	emitter.Speed = NumberRange.new(3, 5)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 6),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Acceleration = Vector3.new(0.6, 1, 0)
	emitter.RotSpeed = NumberRange.new(-20, 20)
	emitter.Parent = anchor
	return anchor
end

-- Water surface (visual only, never collides). `base` = surface center.
function WorldKit.water(parent: Instance, base: CFrame, size: Vector2): Part
	local water = detail(
		parent,
		"Water",
		Vector3.new(size.X, 0.2, size.Y),
		base * CFrame.new(0, -0.1, 0),
		C.Water,
		Enum.Material.Glass
	)
	water.Transparency = 0.25
	water.Reflectance = 0.12
	return water
end

--[[
	Shadow budget: shadow-casting local lights are the most expensive thing
	in a lit interior. Keep shadows on at most one light per `cell`-stud grid
	cell (the first one built there) and turn them off on the rest. Lights
	keep their brightness; only their shadows go.
]]
function WorldKit.limitShadows(root: Instance, cell: number)
	local used: { [string]: boolean } = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Light") and item.Shadows then
			local holder = item.Parent
			if holder and holder:IsA("BasePart") then
				local p = holder.CFrame.Position
				local key = string.format(
					"%d,%d,%d",
					math.floor(p.X / cell),
					math.floor(p.Y / cell),
					math.floor(p.Z / cell)
				)
				if used[key] then
					item.Shadows = false
				else
					used[key] = true
				end
			end
		end
	end
end

return WorldKit
