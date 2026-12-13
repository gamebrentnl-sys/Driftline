--[[
	RangeKit

	Directorate pieces for the Proving Yard (docs/specs/firing-range.md,
	sections 6.2-6.5), built on WorldKit, SciFiKit and MaterialLibrary
	without changing their signatures. Every piece takes a `parent` and a
	`base` CFrame at floor level; -Z is the side that faces the viewer, like
	the other kits.

	Collision rule (same as WorldKit): only big readable shapes collide
	(walls, slabs, mantlets, towers' legs and decks, sandbags). Signs, ribs,
	stains and trim are non-colliding detail, and small detail is tagged
	DriftlineDecor so the Low preset can hide it.
]]

local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local WorldKit = require(script.Parent.Parent.World.WorldKit)

local part = SciFiKit.part
local detail = SciFiKit.detail
local decor = SciFiKit.decor
local glow = SciFiKit.glow

local RangeKit = {}

local C = WorldKit.Colors

RangeKit.Colors = {
	Slab = Color3.fromRGB(119, 108, 91),
	Wear = Color3.fromRGB(92, 92, 88),
	Floor = Color3.fromRGB(110, 106, 98),
	Number = Color3.fromRGB(150, 146, 138),
	Apron = Color3.fromRGB(130, 105, 78),
	Rock = Color3.fromRGB(140, 101, 75),
	RockDark = Color3.fromRGB(70, 68, 64),
	Galv = Color3.fromRGB(150, 156, 162),
	SteelDark = Color3.fromRGB(50, 54, 60),
	Sandbag = Color3.fromRGB(132, 126, 108),
	Olive = Color3.fromRGB(84, 90, 74),
	Stencil = Color3.fromRGB(24, 26, 24),
	Hazard = Color3.fromRGB(172, 118, 82),
	Rust = Color3.fromRGB(118, 82, 62),
	Contact = Color3.fromRGB(40, 40, 40),
	Amber = Color3.fromRGB(196, 160, 92),
}
local K = RangeKit.Colors

-- Warm sodium practical (2900 K) and cool flood (5600 K) for the shed.
RangeKit.Light = {
	Sodium = Color3.fromRGB(255, 216, 167),
	Flood = Color3.fromRGB(226, 236, 255),
}

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Deterministic pseudo-random in [0, 1) from an integer seed (no Random objects).
local function hash(seed: number): number
	local x = math.sin(seed * 127.1 + 311.7) * 43758.5453
	return x - math.floor(x)
end
RangeKit.hash = hash

-- A flat plate with a SurfaceGui on both faces (physical sign, lit by the world).
function RangeKit.signPlate(
	parent: Instance,
	base: CFrame,
	size: Vector2,
	text: string,
	background: Color3?,
	foreground: Color3?,
	doubleSided: boolean?
): Part
	local plate = detail(parent, "Sign", Vector3.new(size.X, size.Y, 0.2), base, background or K.Olive)
	plate.Material = Enum.Material.Metal
	for _, face in
		if doubleSided then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front }
	do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 36
		gui.LightInfluence = 0.25 -- mostly self-lit so signs stay readable in the shed
		gui.Brightness = 1.6
		gui.MaxDistance = 400
		gui.Parent = plate
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.9, 0.7)
		label.Position = UDim2.fromScale(0.05, 0.15)
		label.Font = Enum.Font.RobotoCondensed
		label.Text = text
		label.TextScaled = true
		label.TextColor3 = foreground or K.Stencil
		label.Parent = gui
	end
	return plate
end

-- Text lying flat on the floor, reading correctly for someone standing at the
-- firing line and looking downrange (-Z). `position` = point on the floor.
function RangeKit.floorLetters(
	parent: Instance,
	position: Vector3,
	text: string,
	height: number,
	color: Color3?
)
	local frame =
		CFrame.fromMatrix(position + Vector3.new(0, 0.05, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, -1))
	local letters = WorldKit.letters(parent, frame, text, height, color or K.Number)
	letters.Name = "FloorLetters"
	local gui = letters:FindFirstChildOfClass("SurfaceGui")
	if gui then
		gui.LightInfluence = 1
		gui.Brightness = 1
		gui.MaxDistance = 600
	end
	return letters
end

-- Thin non-colliding wear strip (contact shadow, scuff, painted line).
function RangeKit.strip(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number
)
	local p = decor(parent, name, size, cframe, color, Enum.Material.SmoothPlastic)
	p.Transparency = transparency
	return p
end

--[[
	Steel mantlet behind a lane dummy: a wide plate angled back 15 degrees on
	two legs, rust streaks, hazard-orange top bar. `base` = floor point.
]]
function RangeKit.mantlet(parent: Instance, base: CFrame, width: number?, height: number?): Model
	local m = model(parent, "Mantlet")
	local w = width or 10
	local h = height or 9
	-- Kit frame: the shooter is at local -Z, so the plate leans toward +Z (away from them).
	local tilt = CFrame.Angles(math.rad(15), 0, 0)
	local plate = part(
		m,
		"Plate",
		Vector3.new(w, h, 0.8),
		base * CFrame.new(0, h / 2, 0) * tilt,
		C.Steel,
		Enum.Material.Metal
	)
	plate.Color = K.SteelDark
	for _, side in { -1, 1 } do
		part(
			m,
			"Leg",
			Vector3.new(0.8, h * 0.8, 1.6),
			base * CFrame.new(side * (w / 2 - 0.8), h * 0.4, 1.4),
			K.SteelDark,
			Enum.Material.Metal
		)
	end
	decor(
		m,
		"TopBar",
		Vector3.new(w, 0.5, 0.9),
		base * CFrame.new(0, h - 0.1, 1.2) * tilt,
		K.Hazard,
		Enum.Material.SmoothPlastic
	)
	for i = 1, 4 do
		local x = (hash(i * 3.1 + w) - 0.5) * (w - 2)
		local streak = decor(
			m,
			"RustStreak",
			Vector3.new(0.3 + hash(i) * 0.5, h * (0.3 + hash(i + 9) * 0.4), 0.05),
			base * CFrame.new(x, h * 0.62, -0.5) * tilt,
			K.Rust,
			Enum.Material.SmoothPlastic
		)
		streak.Transparency = 0.45
	end
	return m
end

-- Two courses of sandbags, `length` along local X. Collides (waist/knee cover).
function RangeKit.sandbagWall(parent: Instance, base: CFrame, length: number, courses: number?): Model
	local m = model(parent, "SandbagWall")
	local n = math.max(1, math.floor(length / 2.2))
	for row = 0, (courses or 2) - 1 do
		for i = 0, n - 1 do
			local seed = row * 31 + i
			local x = -length / 2 + (i + 0.5 + (row % 2) * 0.5) * (length / n)
			local bag = part(
				m,
				"Sandbag",
				Vector3.new(length / n * 0.96, 1, 1.5),
				base * CFrame.new(x, 0.5 + row * 0.95, 0) * CFrame.Angles(0, (hash(seed) - 0.5) * 0.12, 0),
				K.Sandbag:Lerp(Color3.new(0, 0, 0), hash(seed + 5) * 0.12),
				Enum.Material.Fabric
			)
			bag.Color = K.Sandbag:Lerp(Color3.new(0, 0, 0), hash(seed + 5) * 0.12)
		end
	end
	return m
end

--[[
	Distance gantry across the lanes: two steel columns, a box beam, and a
	double-sided sign plate with the distance. `base` = floor point at x = 0
	of the lane; the columns stand at +-halfSpan.
]]
function RangeKit.gantry(
	parent: Instance,
	base: CFrame,
	halfSpan: number,
	height: number,
	meters: number
): Model
	local m = model(parent, string.format("Gantry%dm", meters))
	for _, side in { -1, 1 } do
		local x = side * halfSpan
		part(
			m,
			"Column",
			Vector3.new(1.6, height, 1.6),
			base * CFrame.new(x, height / 2, 0),
			K.SteelDark,
			Enum.Material.Metal
		)
		detail(
			m,
			"Foot",
			Vector3.new(3, 0.8, 3),
			base * CFrame.new(x, 0.4, 0),
			C.ConcreteDark,
			Enum.Material.Concrete
		)
		for y = 4, height - 2, 4 do
			decor(
				m,
				"Brace",
				Vector3.new(2, 0.3, 0.3),
				base * CFrame.new(x, y, 0),
				K.Galv,
				Enum.Material.Metal
			)
		end
	end
	WorldKit.beam(
		m,
		(base * CFrame.new(-halfSpan, height - 1, 0)).Position,
		(base * CFrame.new(halfSpan, height - 1, 0)).Position,
		3,
		K.SteelDark,
		false
	)
	local face = base * CFrame.new(0, height - 4.2, 0)
	local sign = RangeKit.signPlate(
		m,
		face,
		Vector2.new(10, 4),
		string.format("%d m", meters),
		K.Number,
		K.Stencil,
		true
	)
	sign.Name = "DistanceSign"
	decor(
		m,
		"TickBar",
		Vector3.new(10, 0.4, 0.25),
		face * CFrame.new(0, -2.2, 0),
		K.Hazard,
		Enum.Material.SmoothPlastic
	)
	return m
end

-- Steel rail pair with sleepers across the lane (carriage track). base = centre on the floor.
function RangeKit.rail(parent: Instance, base: CFrame, halfWidth: number): Model
	local m = model(parent, "Rail")
	for _, dz in { -0.7, 0.7 } do
		detail(
			m,
			"Rail",
			Vector3.new(halfWidth * 2, 0.35, 0.3),
			base * CFrame.new(0, 0.28, dz),
			K.Galv,
			Enum.Material.Metal
		)
	end
	local n = math.floor(halfWidth * 2 / 8)
	for i = 0, n do
		local x = -halfWidth + i * (halfWidth * 2 / n)
		detail(
			m,
			"Sleeper",
			Vector3.new(0.9, 0.2, 2.6),
			base * CFrame.new(x, 0.1, 0),
			C.ConcreteDark,
			Enum.Material.Concrete
		)
	end
	for _, side in { -1, 1 } do
		detail(
			m,
			"Stop",
			Vector3.new(0.8, 1.2, 2),
			base * CFrame.new(side * (halfWidth + 0.4), 0.6, 0),
			K.Hazard,
			Enum.Material.Metal
		)
	end
	return m
end

-- Empty stand for steel plates: foot, post, backing frame. FR-E hangs the targets on it.
function RangeKit.plateStand(parent: Instance, base: CFrame): Model
	local m = model(parent, "PlateStand")
	detail(
		m,
		"Foot",
		Vector3.new(4, 0.5, 3),
		base * CFrame.new(0, 0.25, 0),
		C.ConcreteDark,
		Enum.Material.Concrete
	)
	detail(
		m,
		"Post",
		Vector3.new(0.5, 6, 0.5),
		base * CFrame.new(0, 3.5, 0.6),
		K.SteelDark,
		Enum.Material.Metal
	)
	detail(
		m,
		"Back",
		Vector3.new(3.2, 6.4, 0.2),
		base * CFrame.new(0, 3.7, 0.9),
		K.SteelDark,
		Enum.Material.Metal
	)
	decor(
		m,
		"MarkBar",
		Vector3.new(3.2, 0.3, 0.22),
		base * CFrame.new(0, 0.9, 0.9),
		K.Hazard,
		Enum.Material.SmoothPlastic
	)
	return m
end

-- A shootable target part: anchored, queryable, tagged; feedback is client-only.
local function targetPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	zone: string,
	meters: number,
	shape: Enum.PartType?
): Part
	local p = SciFiKit.part(parent, name, size, cframe, color, Enum.Material.Metal, shape)
	p.Color = color
	p.CanCollide = true
	p.CanQuery = true
	p.CastShadow = false
	p:SetAttribute("TargetZone", zone)
	p:SetAttribute("TargetDistance", meters)
	p:SetAttribute("BaseColor", color)
	p:AddTag("DriftlineRangeTarget")
	return p
end

-- Torso plate (2.2 x 3.2) and head disc (diameter 1.2) hung on a plate stand.
-- `base` is the stand's base (same frame as plateStand).
function RangeKit.plates(parent: Instance, base: CFrame, meters: number): Model
	local m = model(parent, "Plates")
	targetPart(
		m,
		"TorsoPlate",
		Vector3.new(2.2, 3.2, 0.2),
		base * CFrame.new(0, 3, 0.6),
		K.Galv,
		"Body",
		meters
	)
	targetPart(
		m,
		"HeadPlate",
		Vector3.new(0.2, 1.2, 1.2),
		base * CFrame.new(0, 5.4, 0.6) * CFrame.Angles(0, math.pi / 2, 0),
		K.Galv,
		"Head",
		meters,
		Enum.PartType.Cylinder
	)
	return m
end

--[[
	A silhouette board (width x height) with a round head on top. `base` at
	floor level (front = -Z). Used by carriages and the long-field targets.
]]
function RangeKit.silhouette(
	parent: Instance,
	base: CFrame,
	meters: number,
	width: number,
	height: number,
	lift: number
): Model
	local m = model(parent, "Silhouette")
	local headSize = width * 0.55
	local bodyHeight = height - headSize
	targetPart(
		m,
		"Body",
		Vector3.new(width, bodyHeight, 0.25),
		base * CFrame.new(0, lift + bodyHeight / 2, 0),
		K.Olive,
		"Body",
		meters
	)
	targetPart(
		m,
		"Head",
		Vector3.new(0.25, headSize, headSize),
		base * CFrame.new(0, lift + bodyHeight + headSize / 2, 0) * CFrame.Angles(0, math.pi / 2, 0),
		K.Olive,
		"Head",
		meters,
		Enum.PartType.Cylinder
	)
	return m
end

-- Sled with a 2 x 5.5 silhouette that RangeTargets slides along the rail.
-- The model's pivot is the rail point it starts at; attributes carry the motion seed.
function RangeKit.carriage(parent: Instance, base: CFrame, meters: number, seed: number): Model
	local m = model(parent, "Carriage")
	local sled = SciFiKit.part(
		m,
		"Sled",
		Vector3.new(3.4, 0.5, 2.4),
		base * CFrame.new(0, 0.85, 0),
		K.SteelDark,
		Enum.Material.Metal
	)
	sled.CanCollide = false
	sled.CanQuery = false
	sled.CastShadow = false
	RangeKit.silhouette(m, base, meters, 2, 5.5, 1.1)
	m.PrimaryPart = sled
	m:SetAttribute("CarriageSeed", seed)
	m:SetAttribute("TargetDistance", meters)
	m:AddTag("DriftlineRangeCarriage")
	return m
end

--[[
	Scaffold tower: four steel legs, cross braces, a grated 6 x 6 deck at
	`top` with a railing on three sides. `base` = floor point under the
	middle. Legs and deck collide; braces are detail.
]]
function RangeKit.scaffoldTower(parent: Instance, base: CFrame, top: number, size: number?): Model
	local m = model(parent, "Tower")
	local s = size or 6
	local h = s / 2 - 0.4
	for _, x in { -h, h } do
		for _, z in { -h, h } do
			part(
				m,
				"Leg",
				Vector3.new(0.7, top, 0.7),
				base * CFrame.new(x, top / 2, z),
				K.SteelDark,
				Enum.Material.Metal
			)
		end
	end
	local levels = math.max(1, math.floor(top / 6))
	for lv = 0, levels - 1 do
		local y0 = lv * (top / levels)
		local y1 = (lv + 1) * (top / levels)
		for _, side in { -1, 1 } do
			SciFiKit.cylinderBetween(
				m,
				"Brace",
				(base * CFrame.new(-h, y0, side * h)).Position,
				(base * CFrame.new(h, y1, side * h)).Position,
				0.3,
				K.Galv,
				Enum.Material.Metal,
				"decor"
			)
			SciFiKit.cylinderBetween(
				m,
				"Brace",
				(base * CFrame.new(side * h, y0, -h)).Position,
				(base * CFrame.new(side * h, y1, h)).Position,
				0.3,
				K.Galv,
				Enum.Material.Metal,
				"decor"
			)
		end
		decor(
			m,
			"Ring",
			Vector3.new(s - 0.6, 0.3, s - 0.6),
			base * CFrame.new(0, y1 - 0.15, 0),
			K.Galv,
			Enum.Material.Metal
		).Transparency =
			0.9
	end
	part(
		m,
		"Deck",
		Vector3.new(s, 0.5, s),
		base * CFrame.new(0, top - 0.25, 0),
		K.SteelDark,
		Enum.Material.DiamondPlate
	)
	local edge = s / 2
	local function rail(a: Vector3, b: Vector3)
		SciFiKit.railing(m, (base * CFrame.new(a)).Position, (base * CFrame.new(b)).Position, 3.4)
	end
	rail(Vector3.new(-edge, top, edge), Vector3.new(-edge, top, -edge))
	rail(Vector3.new(edge, top, edge), Vector3.new(edge, top, -edge))
	rail(Vector3.new(-edge, top, -edge), Vector3.new(edge, top, -edge))
	-- No rail on the +Z side: the dummy stands in the line of fire, and the player tower has its ramp there.
	return m
end

-- Low galvanised fence on a line (cosmetic: no collision, no queries).
function RangeKit.fence(parent: Instance, a: Vector3, b: Vector3, height: number?): Model
	local m = model(parent, "Fence")
	local h = height or 1.4
	local length = (b - a).Magnitude
	local posts = math.max(1, math.floor(length / 5))
	for i = 0, posts do
		local p = a:Lerp(b, i / posts)
		local post = detail(
			m,
			"Post",
			Vector3.new(0.2, h, 0.2),
			CFrame.new(p + Vector3.new(0, h / 2, 0)),
			K.Galv,
			Enum.Material.Metal
		)
		post.CanQuery = false
	end
	for _, y in { 0.35, h } do
		local rail = SciFiKit.cylinderBetween(
			m,
			"Rail",
			a + Vector3.new(0, y, 0),
			b + Vector3.new(0, y, 0),
			0.12,
			K.Galv,
			Enum.Material.Metal,
			true
		)
		rail.CanQuery = false
	end
	return m
end

-- Weapon rack: pegboard back, one shelf at chest height, stencilled class label.
function RangeKit.rack(parent: Instance, base: CFrame, width: number, label: string, shelfTopY: number): Model
	local m = model(parent, "Rack" .. label)
	part(
		m,
		"Board",
		Vector3.new(width, 7, 0.4),
		base * CFrame.new(0, 3.5 + 0.6, 0),
		K.SteelDark,
		Enum.Material.Metal
	)
	for i = 1, math.max(1, math.floor(width / 2)) do
		decor(
			m,
			"Pegs",
			Vector3.new(0.12, 5.2, 0.1),
			base * CFrame.new(-width / 2 + i * (width / (math.floor(width / 2) + 1)), 4.2, -0.25),
			K.Galv,
			Enum.Material.Metal
		)
	end
	part(
		m,
		"Shelf",
		Vector3.new(width, 0.3, 1.8),
		base * CFrame.new(0, shelfTopY - 0.15, -1),
		K.SteelDark,
		Enum.Material.Metal
	)
	for _, side in { -1, 1 } do
		detail(
			m,
			"Bracket",
			Vector3.new(0.3, shelfTopY, 0.3),
			base * CFrame.new(side * (width / 2 - 0.2), shelfTopY / 2, -1.6),
			K.SteelDark,
			Enum.Material.Metal
		)
	end
	decor(
		m,
		"Lip",
		Vector3.new(width, 0.3, 0.2),
		base * CFrame.new(0, shelfTopY + 0.05, -1.85),
		K.Amber,
		Enum.Material.SmoothPlastic
	)
	RangeKit.signPlate(
		m,
		base * CFrame.new(0, 8.6, -0.4),
		Vector2.new(math.max(width, 3.5), 1.4),
		label,
		K.SteelDark,
		Color3.fromRGB(245, 232, 186)
	)
	return m
end

-- Gear shelf (heals, shield items): two steel uprights and one shelf at chest height.
function RangeKit.shelf(parent: Instance, base: CFrame, width: number, shelfTopY: number): Model
	local m = model(parent, "GearShelf")
	for _, side in { -1, 1 } do
		part(
			m,
			"Upright",
			Vector3.new(0.4, 7, 1.6),
			base * CFrame.new(side * (width / 2 - 0.2), 3.5, -0.8),
			K.SteelDark,
			Enum.Material.Metal
		)
	end
	part(
		m,
		"Shelf",
		Vector3.new(width, 0.3, 1.8),
		base * CFrame.new(0, shelfTopY - 0.15, -0.9),
		K.SteelDark,
		Enum.Material.Metal
	)
	part(
		m,
		"Top",
		Vector3.new(width, 0.3, 1.8),
		base * CFrame.new(0, 6.9, -0.9),
		K.SteelDark,
		Enum.Material.Metal
	)
	part(
		m,
		"Back",
		Vector3.new(width, 6.8, 0.2),
		base * CFrame.new(0, 3.5, -0.05),
		K.Floor,
		Enum.Material.Metal
	)
	return m
end

-- Armor stand: weighted base, post, shoulder bar and a chest form. `base` = floor point.
function RangeKit.armorStand(parent: Instance, base: CFrame): Model
	local m = model(parent, "ArmorStand")
	part(
		m,
		"Base",
		Vector3.new(2.6, 0.4, 2.6),
		base * CFrame.new(0, 0.2, 0),
		K.SteelDark,
		Enum.Material.Metal
	)
	part(m, "Post", Vector3.new(0.4, 4, 0.4), base * CFrame.new(0, 2.2, 0), K.SteelDark, Enum.Material.Metal)
	detail(
		m,
		"Shoulders",
		Vector3.new(3, 0.5, 0.6),
		base * CFrame.new(0, 4.2, 0),
		K.Galv,
		Enum.Material.Metal
	)
	detail(m, "Chest", Vector3.new(2.2, 1.8, 1), base * CFrame.new(0, 3.2, 0), K.Floor, Enum.Material.Metal)
	return m
end

-- Wall hook bar for backpacks.
function RangeKit.hookBar(parent: Instance, base: CFrame, width: number): Model
	local m = model(parent, "HookBar")
	detail(m, "Bar", Vector3.new(width, 0.4, 0.4), base, K.SteelDark, Enum.Material.Metal)
	for i = 0, 2 do
		detail(
			m,
			"Hook",
			Vector3.new(0.2, 0.2, 1),
			base * CFrame.new(-width / 2 + (i + 0.5) * width / 3, -0.2, -0.6),
			K.Galv,
			Enum.Material.Metal
		)
	end
	return m
end

-- Console shell with a "RANGE CONTROL"-style screen above it. `base` = floor point, facing -Z.
function RangeKit.consoleWithScreen(parent: Instance, base: CFrame, title: string, color: Color3?): Model
	local m = model(parent, "Console_" .. title)
	SciFiKit.console(m, base, 5)
	WorldKit.screen(m, base * CFrame.new(0, 8, 1.8), Vector2.new(6, 3), title, color or C.AuthorityTeal)
	return m
end

-- Hanging lamp: chain, shade, tube glow and one spot light (shadows off; the builder limits them).
function RangeKit.hangingLamp(
	parent: Instance,
	position: Vector3,
	color: Color3,
	range: number,
	brightness: number,
	drop: number
): Model
	local m = model(parent, "HangingLamp")
	detail(
		m,
		"Chain",
		Vector3.new(0.12, drop, 0.12),
		CFrame.new(position + Vector3.new(0, drop / 2, 0)),
		K.SteelDark,
		Enum.Material.Metal
	)
	detail(m, "Shade", Vector3.new(3.2, 0.5, 3.2), CFrame.new(position), K.SteelDark, Enum.Material.Metal)
	local tube = glow(
		m,
		"Tube",
		Vector3.new(1.8, 0.15, 1.8),
		CFrame.new(position - Vector3.new(0, 0.3, 0)),
		color:Lerp(Color3.fromRGB(120, 110, 100), 0.45)
	)
	local lamp = Instance.new("SpotLight")
	lamp.Color = color
	lamp.Range = range
	lamp.Brightness = brightness
	lamp.Angle = 110
	lamp.Face = Enum.NormalId.Bottom
	lamp.Shadows = true
	lamp.Parent = tube
	return m
end

return RangeKit
