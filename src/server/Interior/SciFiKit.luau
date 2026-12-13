--[[
	SciFiKit

	Modular pieces for clean sci-fi industrial interiors: wall panels with a
	colored base band and light strips, floor tiles, coffered ceilings with
	light fixtures, ducts, pipes with flanges, cable runs, glowing energy coils,
	doors, consoles, hazard plates, crates and railings.

	Look rules (the reference style, with our own content):
	  - Chunky shapes with a lot of medium detail: every flat area is broken
	    up by insets, trims, bolts or strips.
	  - Cool palette: white/grey panels, steel blue, dark navy, lit mostly by
	    blue-white light. Warm accents (orange/red bands, door trims, hazard
	    plates) are used sparingly so they pop.
	  - Light sources are visible: neon strips and coils are the lamps, and a
	    real light sits next to each one so bloom and lighting agree.

	All pieces take a CFrame in world space. Unless noted, the CFrame is the
	piece's base: +Y up, -Z is the side that faces the player (the room).
	Every builder returns the Model it made.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MaterialLibrary = require(ReplicatedStorage.Shared.Graphics.MaterialLibrary)
local PropLibrary = require(script.Parent.PropLibrary)

local SciFiKit = {}

-- Palette (docs/specs/visual-art-pass.md section 5): painted steel and concrete,
-- near-neutral. About 85 % of surfaces have chroma < 10; colour lives in light and
-- in a few accents (Band only on door walls, Hazard at the reactor, Glow for energy).
SciFiKit.Colors = {
	-- Structure neutrals
	Panel = Color3.fromRGB(100, 104, 110), -- main wall panels
	PanelInset = Color3.fromRGB(76, 79, 84), -- insets, upper panels, ceiling backing
	Steel = Color3.fromRGB(60, 63, 68), -- structure, pilasters, legs
	Navy = Color3.fromRGB(40, 42, 46), -- beams, dark trims (key name kept)
	Floor = Color3.fromRGB(52, 53, 55),
	FloorAlt = Color3.fromRGB(56, 57, 58), -- near-identical: no checkerboard
	Dark = Color3.fromRGB(30, 31, 33), -- seams, skirting, fixture housings
	Concrete = Color3.fromRGB(118, 115, 108), -- apron, structural concrete
	OffWhite = Color3.fromRGB(160, 158, 150), -- signage panels only, <= 3 %
	-- Secondary
	Duct = Color3.fromRGB(70, 74, 70), -- insulated duct
	DuctAccent = Color3.fromRGB(56, 86, 92), -- one duct run per room, muted teal
	Rust = Color3.fromRGB(104, 72, 52), -- flanges, old pipes, grime tint
	Grime = Color3.fromRGB(38, 34, 29), -- contact strips, soot
	Glass = Color3.fromRGB(110, 128, 136),
	-- Accents (<= 5-8 % of a frame combined)
	Band = Color3.fromRGB(150, 74, 42), -- kick-plate band: door wall of a room only
	Orange = Color3.fromRGB(206, 112, 44), -- door trims, warm lamp housings
	Hazard = Color3.fromRGB(190, 156, 58), -- hazard stripes, keep-clear boxes
	Glow = Color3.fromRGB(70, 170, 225), -- energy neon
	LampWhite = Color3.fromRGB(236, 238, 240), -- lamp tubes (neutral, not blue)
}
local C = SciFiKit.Colors

-- Named light colours (Kelvin approximations, docs/specs/visual-art-pass.md 5.4)
-- so every builder uses the same ones. Cool work light vs warm practicals; the
-- energy colour is only for the reactor and coils.
SciFiKit.LightColors = {
	WorkCool = Color3.fromRGB(246, 247, 250), -- ~6500 K, overhead high-bay pools (near-neutral white)
	Neutral = Color3.fromRGB(255, 219, 186), -- ~4500 K, catwalk and aisle lamps
	WarmPractical = Color3.fromRGB(255, 180, 107), -- ~3000 K, doors, desks, under the catwalk
	SodiumOld = Color3.fromRGB(255, 147, 44), -- ~2200 K, one old lamp per location
	Energy = Color3.fromRGB(90, 190, 255), -- reactor and coils only
	ScreenAmber = Color3.fromRGB(255, 140, 50),
}
local LC = SciFiKit.LightColors

--[[
	Which PBR library material (MaterialLibrary) a kit part gets, from the
	built-in material it was given. Painted and fabric materials keep the
	part's color as a tint, so one texture serves every paint color.
	Neon, glass and anything unlisted stay as they are.
]]
local function libraryMaterial(material: Enum.Material, color: Color3): string?
	if material == Enum.Material.SmoothPlastic or material == Enum.Material.Plastic then
		return "PaintedPanel"
	elseif material == Enum.Material.DiamondPlate then
		return "FloorPlate"
	elseif material == Enum.Material.Fabric then
		return "TechFabric"
	elseif material == Enum.Material.Rubber then
		return "Rubber"
	elseif material == Enum.Material.Concrete then
		return "Concrete"
	elseif material == Enum.Material.Metal then
		return if color == C.Band then "PaintedPanel" else "RawSteel"
	end
	return nil
end
SciFiKit.libraryMaterial = libraryMaterial

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	local library = libraryMaterial(p.Material, color)
	if library then
		MaterialLibrary.apply(p, library, p.Material)
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
SciFiKit.part = part

-- A detail part: no collision, no queries, no shadow (keeps physics and
-- shadows cheap; big shapes still collide).
local function detail(...): Part
	local p = part(...)
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end
SciFiKit.detail = detail

-- Small decorative detail that low graphics presets may hide (bolts, ribs,
-- cables, clamps, stripes). Never use for anything gameplay depends on.
local function decor(...): Part
	local p = detail(...)
	p:AddTag("DriftlineDecor")
	return p
end
SciFiKit.decor = decor

local function glow(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3?): Part
	return detail(parent, name, size, cframe, color or C.Glow, Enum.Material.Neon)
end
SciFiKit.glow = glow

-- Lights cast shadows by default. Small fills (wall strips, door status,
-- screens) switch them off: shadowed local lights are the main lighting
-- cost, so only fixtures and hero lights keep them.
local function light(
	parent: Instance,
	kind: string,
	color: Color3,
	range: number,
	brightness: number,
	face: Enum.NormalId?
)
	local l = Instance.new(kind) :: any
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = true
	if face and kind ~= "PointLight" then
		l.Face = face
		if kind == "SpotLight" then
			l.Angle = 100
		end
	end
	l.Parent = parent
	return l
end
SciFiKit.light = light

--[[
	A bare light on an invisible anchor part, for lights that have no visible
	fixture (door practicals, under-catwalk lamps). spec: kind "Point" (default)
	or "Spot" (faces down unless spec.face), color, range, brightness, angle,
	shadows (default false).
]]
function SciFiKit.lamp(
	parent: Instance,
	name: string,
	position: Vector3,
	spec: {
		kind: string?,
		color: Color3,
		range: number,
		brightness: number,
		angle: number?,
		shadows: boolean?,
		face: Enum.NormalId?,
	}
)
	local anchor = detail(parent, name, Vector3.one * 0.2, CFrame.new(position), spec.color)
	anchor.Transparency = 1
	local l
	if spec.kind == "Spot" then
		l = light(
			anchor,
			"SpotLight",
			spec.color,
			spec.range,
			spec.brightness,
			spec.face or Enum.NormalId.Bottom
		)
		l.Angle = spec.angle or 100
	else
		l = light(anchor, "PointLight", spec.color, spec.range, spec.brightness)
	end
	l.Shadows = spec.shadows == true
	return anchor
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Cylinder along a line (Roblox cylinders run along their X axis).
local function cylinderBetween(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	isDetail: (boolean | string)?
): Part
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
	local maker = if isDetail == "decor" then decor elseif isDetail then detail else part
	return maker(
		parent,
		name,
		Vector3.new(length, diameter, diameter),
		cf,
		color,
		material,
		Enum.PartType.Cylinder
	)
end
SciFiKit.cylinderBetween = cylinderBetween

--[[
	Wall panel, `width` wide and `height` tall, 1 stud thick behind the base.
	From bottom to top: red base band, light panel with an inset and a vertical
	seam, a blue light strip, upper steel panel. A dark pilaster on the right
	edge separates panels.
]]
function SciFiKit.wallPanel(
	parent: Instance,
	base: CFrame,
	width: number,
	height: number,
	options: { [string]: any }?
)
	local opts = options or {}
	local m = model(parent, "WallPanel")
	local wall =
		part(m, "Wall", Vector3.new(width, height, 1), base * CFrame.new(0, height / 2, 0.5), C.Steel)
	wall.CastShadow = true
	-- Base band (kick plate).
	local bandHeight = 2.2
	detail(
		m,
		"Band",
		Vector3.new(width, bandHeight, 0.3),
		base * CFrame.new(0, bandHeight / 2, -0.15),
		opts.bandColor or C.Steel -- the loud band only goes on a room's door wall (opts.bandColor)
	)
	detail(m, "BandTrim", Vector3.new(width, 0.25, 0.4), base * CFrame.new(0, bandHeight, -0.2), C.Dark)
	-- Contact strip: a thin dark skirting where wall meets floor, so the wall
	-- doesn't look like it floats (cheap stand-in for ambient occlusion).
	detail(m, "Skirting", Vector3.new(width, 0.3, 0.45), base * CFrame.new(0, 0.15, -0.22), C.Dark)
	-- Main panel with an inset.
	local panelTop = math.min(height - 4, 11)
	local panelHeight = panelTop - bandHeight - 0.4
	local panelCenter = bandHeight + 0.4 + panelHeight / 2
	detail(
		m,
		"Panel",
		Vector3.new(width - 0.8, panelHeight, 0.35),
		base * CFrame.new(-0.2, panelCenter, -0.18),
		C.Panel
	)
	detail(
		m,
		"Inset",
		Vector3.new(width - 2.6, panelHeight - 2.2, 0.1),
		base * CFrame.new(-0.2, panelCenter, -0.38),
		C.PanelInset
	)
	detail(
		m,
		"Seam",
		Vector3.new(0.12, panelHeight - 2.2, 0.14),
		base * CFrame.new(-0.2, panelCenter, -0.44),
		C.Navy
	)
	-- Bolts in the panel corners.
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			decor(
				m,
				"Bolt",
				Vector3.new(0.1, 0.3, 0.3),
				base
					* CFrame.new(
						-0.2 + sx * (width / 2 - 0.8),
						panelCenter + sy * (panelHeight / 2 - 0.5),
						-0.4
					)
					* CFrame.Angles(0, math.pi / 2, 0),
				C.Steel,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
	-- Light strip.
	if opts.lightStrip ~= false then
		local stripY = panelTop + 0.6
		detail(m, "StripHousing", Vector3.new(width, 0.8, 0.5), base * CFrame.new(0, stripY, -0.25), C.Navy)
		local strip = glow(
			m,
			"Strip",
			Vector3.new(width - 0.6, opts.stripHeight or 0.25, 0.1),
			base * CFrame.new(0, stripY, -0.52)
		)
		if opts.stripLight and opts.stripLights ~= false then
			light(strip, "SurfaceLight", C.Glow, 12, 1.2, Enum.NormalId.Front).Shadows = false
		end
	end
	-- Upper panel.
	if height > panelTop + 2 then
		local upper = height - panelTop - 1.2
		detail(
			m,
			"Upper",
			Vector3.new(width - 0.8, upper, 0.25),
			base * CFrame.new(-0.2, panelTop + 1.2 + upper / 2, -0.12),
			C.PanelInset
		)
	end
	-- Pilaster on the right edge.
	part(
		m,
		"Pilaster",
		Vector3.new(0.9, height, 0.9),
		base * CFrame.new(width / 2 - 0.2, height / 2, -0.3),
		C.Navy
	)
	return m
end

-- A straight wall made of panels, from local x = -length/2 to +length/2.
function SciFiKit.wall(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	panelWidth: number?,
	options: { [string]: any }?
)
	local m = model(parent, "Wall")
	local w = panelWidth or 8
	local count = math.max(1, math.floor(length / w + 0.5))
	local actual = length / count
	-- Only every few panels get a real light, to keep the light count sane.
	local every = (options and options.lightEvery) or 3
	for i = 1, count do
		local x = -length / 2 + actual * (i - 0.5)
		local panelOptions = table.clone(options or {})
		panelOptions.stripLight = (i % every) == math.ceil(every / 2) % every
		-- options.stripEvery = n: only every n-th panel gets a neon strip (default: all).
		local stripEvery = (options and options.stripEvery) or 1
		if stripEvery > 1 and (i % stripEvery) ~= math.ceil(stripEvery / 2) % stripEvery then
			panelOptions.lightStrip = false
		end
		SciFiKit.wallPanel(m, base * CFrame.new(x, 0, 0), actual, height, panelOptions)
	end
	return m
end

-- Floor of tiles in two tones with dark seams. base = floor center at its top surface.
function SciFiKit.floor(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	tile: number?,
	options: { tone: string? }?
)
	local m = model(parent, "Floor")
	local t = tile or 8
	part(m, "Slab", Vector3.new(width, 1, depth), base * CFrame.new(0, -0.55, 0), C.Dark)
	local nx, nz = math.floor(width / t), math.floor(depth / t)
	for ix = 1, nx do
		for iz = 1, nz do
			local x = -width / 2 + t * (ix - 0.5)
			local z = -depth / 2 + t * (iz - 0.5)
			local color = if (ix + iz) % 2 == 0 or (options and options.tone == "plain")
				then C.Floor
				else C.FloorAlt
			local tileModel = part(
				m,
				"Tile",
				Vector3.new(t - 0.2, 0.2, t - 0.2),
				base * CFrame.new(x, -0.1, z),
				color,
				Enum.Material.DiamondPlate
			)
			tileModel.CastShadow = false
		end
	end
	return m
end

-- Painted floor line (walk lanes, "keep clear" boxes). Flat, no collision.
function SciFiKit.floorLine(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3?)
	local length = (b - a).Magnitude
	return detail(
		parent,
		"FloorLine",
		Vector3.new(width, 0.04, length),
		CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 0.02, 0),
		color or C.Hazard
	)
end

--[[
	Coffered ceiling over a room. base = ceiling center at its underside.
	Beams every `cell` studs; every other cell gets a recessed light fixture.
]]
function SciFiKit.ceiling(
	parent: Instance,
	base: CFrame,
	width: number,
	depth: number,
	cell: number?,
	options: { fixtures: { any }? }?
)
	local m = model(parent, "Ceiling")
	local c = cell or 12
	part(m, "Roof", Vector3.new(width, 2, depth), base * CFrame.new(0, 1.8, 0), C.Steel)
	detail(m, "Backing", Vector3.new(width, 0.3, depth), base * CFrame.new(0, 0.7, 0), C.PanelInset)
	local nx, nz = math.max(1, math.floor(width / c)), math.max(1, math.floor(depth / c))
	local cw, cd = width / nx, depth / nz
	for ix = 0, nx do
		local x = -width / 2 + cw * ix
		detail(m, "BeamX", Vector3.new(1.2, 1.4, depth), base * CFrame.new(x, -0.1, 0), C.Navy)
	end
	for iz = 0, nz do
		local z = -depth / 2 + cd * iz
		detail(m, "BeamZ", Vector3.new(width, 1.2, 1.2), base * CFrame.new(0, 0, z), C.Navy)
	end
	local fixtures = options and options.fixtures
	if fixtures then
		-- Explicit placement (no lamp grid): each entry is a Vector2 of ceiling-local
		-- X/Z studs, or { position = Vector2, <lightFixture options> }.
		for _, entry in fixtures do
			local position = if typeof(entry) == "Vector2" then entry else entry.position
			local fixtureOptions = if typeof(entry) == "Vector2" then nil else entry
			SciFiKit.lightFixture(m, base * CFrame.new(position.X, 0.3, position.Y), fixtureOptions)
		end
		return m
	end
	for ix = 1, nx do
		for iz = 1, nz do
			if (ix + iz) % 2 == 0 then
				local x = -width / 2 + cw * (ix - 0.5)
				local z = -depth / 2 + cd * (iz - 0.5)
				SciFiKit.lightFixture(m, base * CFrame.new(x, 0.3, z))
			end
		end
	end
	return m
end

-- Ceiling light fixture: housing, two glowing tubes and a downward
-- SurfaceLight. base = housing center.
function SciFiKit.lightFixture(
	parent: Instance,
	base: CFrame,
	options: {
		kind: string?, -- "Surface" (default) or "Spot"
		color: Color3?,
		range: number?,
		brightness: number?,
		angle: number?,
		shadows: boolean?,
	}?
)
	local opts = options or {}
	local m = model(parent, "LightFixture")
	local housing = detail(m, "Fixture", Vector3.new(3.4, 0.4, 1.6), base, C.Dark, Enum.Material.Metal)
	for _, off in { -0.4, 0.4 } do
		glow(m, "Tube", Vector3.new(3, 0.15, 0.3), base * CFrame.new(0, -0.22, off), C.LampWhite)
	end
	if opts.kind == "Spot" then
		local spot = light(
			housing,
			"SpotLight",
			opts.color or LC.WorkCool,
			opts.range or 30,
			opts.brightness or 2,
			Enum.NormalId.Bottom
		)
		spot.Angle = opts.angle or 70
		spot.Shadows = opts.shadows == true
	else
		local surface = light(
			housing,
			"SurfaceLight",
			opts.color or C.LampWhite,
			opts.range or 22,
			opts.brightness or 1.4,
			Enum.NormalId.Bottom
		)
		if opts.shadows ~= nil then
			surface.Shadows = opts.shadows
		end
	end
	PropLibrary.swap(m, "LightFixture", base, nil, { glow = C.LampWhite })
	return m
end

--[[
	Insulated flexible duct along a path of points (runs under the ceiling):
	ribbed segments with clamps, saturated blue like the reference.
]]
function SciFiKit.duct(parent: Instance, points: { Vector3 }, diameter: number?, color: Color3?)
	local m = model(parent, "Duct")
	local ductColor = color or C.Duct
	local d = diameter or 2.4
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local length = (b - a).Magnitude
		local dir = (b - a).Unit
		cylinderBetween(m, "Duct", a, b, d, ductColor, Enum.Material.Fabric, true)
		local ribs = math.floor(length / 1.2)
		for r = 1, ribs - 1 do
			local p = a + dir * (r * length / ribs)
			cylinderBetween(
				m,
				"Rib",
				p - dir * 0.12,
				p + dir * 0.12,
				d + 0.18,
				ductColor:Lerp(C.Navy, 0.35),
				Enum.Material.Fabric,
				"decor"
			)
		end
		-- Elbow joint and hanger clamps.
		detail(
			m,
			"Joint",
			Vector3.new(d + 0.3, d + 0.3, d + 0.3),
			CFrame.new(b),
			C.Steel,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		for r = 1, math.floor(length / 10) do
			local p = a + dir * (r * 10)
			cylinderBetween(
				m,
				"Clamp",
				p - dir * 0.25,
				p + dir * 0.25,
				d + 0.35,
				C.Steel,
				Enum.Material.Metal,
				true
			)
			decor(
				m,
				"Hanger",
				Vector3.new(0.25, 3, 0.25),
				CFrame.new(p + Vector3.new(0, d / 2 + 1.5, 0)),
				C.Dark
			)
		end
	end
	return m
end

-- Pipe along points with flanges every ~6 studs. Good along walls in bundles.
function SciFiKit.pipe(parent: Instance, points: { Vector3 }, diameter: number?, color: Color3?)
	local m = model(parent, "Pipe")
	local d = diameter or 0.8
	local c = color or C.Steel
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local length = (b - a).Magnitude
		local dir = (b - a).Unit
		cylinderBetween(m, "Pipe", a, b, d, c, Enum.Material.Metal, true)
		local n = math.max(1, math.floor(length / 6))
		for f = 0, n do
			local p = a + dir * (f * length / n)
			cylinderBetween(
				m,
				"Flange",
				p - dir * 0.12,
				p + dir * 0.12,
				d * 1.45,
				C.Dark,
				Enum.Material.Metal,
				"decor"
			)
		end
		detail(m, "Elbow", Vector3.one * d * 1.25, CFrame.new(b), c, Enum.Material.Metal, Enum.PartType.Ball)
	end
	return m
end

-- Sagging cable bundle between two points.
function SciFiKit.cables(parent: Instance, a: Vector3, b: Vector3, sag: number, count: number?)
	local m = model(parent, "Cables")
	local n = count or 3
	local colors = { C.Dark, C.Navy, C.Band, C.Duct }
	for k = 1, n do
		local offset = Vector3.new(0, 0, (k - (n + 1) / 2) * 0.3)
		local prev = a + offset
		local steps = 8
		for s = 1, steps do
			local t = s / steps
			local p = a:Lerp(b, t) + offset + Vector3.new(0, -sag * 4 * t * (1 - t) * (1 + k * 0.1), 0)
			cylinderBetween(
				m,
				"Cable",
				prev,
				p,
				0.18,
				colors[(k - 1) % #colors + 1],
				Enum.Material.Rubber,
				"decor"
			)
			prev = p
		end
	end
	return m
end

--[[
	Energy coil pylon: octagonal plinth, a column of glowing rings with dark
	spacers, a top cap, and a strong blue light. base = floor point.
]]
function SciFiKit.coil(
	parent: Instance,
	base: CFrame,
	height: number,
	radius: number?,
	lightOptions: { color: Color3?, range: number?, brightness: number?, shadows: boolean? }?
)
	local m = model(parent, "Coil")
	local r = radius or 3
	-- Plinth: two stacked octagons made of rotated boxes.
	for k = 0, 1 do
		local size = Vector3.new(r * 2.6 - k * 1.2, 1.4, r * 1.1 - k * 0.5)
		for a = 0, 3 do
			part(
				m,
				"Plinth",
				size,
				base * CFrame.new(0, 0.7 + k * 1.4, 0) * CFrame.Angles(0, a * math.pi / 4, 0),
				if k == 0 then C.Navy else C.Steel
			)
		end
	end
	local plinthGlow = glow(
		m,
		"PlinthGlow",
		Vector3.new(0.2, r * 2.0, r * 2.0),
		base * CFrame.new(0, 2.85, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Glow
	)
	plinthGlow.Shape = Enum.PartType.Cylinder
	local columnBottom = 2.8
	local columnTop = height - 2
	part(
		m,
		"Core",
		Vector3.new(columnTop - columnBottom, r * 0.9, r * 0.9),
		base * CFrame.new(0, (columnBottom + columnTop) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Dark,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	local rings = math.floor((columnTop - columnBottom) / 1.1)
	for i = 1, rings do
		local y = columnBottom + (i - 0.5) * (columnTop - columnBottom) / rings
		local ring = glow(
			m,
			"Ring",
			Vector3.new(0.35, r * 1.35, r * 1.35),
			base * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2),
			C.Glow
		)
		ring.Shape = Enum.PartType.Cylinder
		detail(
			m,
			"Spacer",
			Vector3.new(0.4, r * 1.2, r * 1.2),
			base * CFrame.new(0, y + 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
			C.Steel,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	-- Cap and collar.
	part(
		m,
		"Cap",
		Vector3.new(1.4, r * 1.9, r * 1.9),
		base * CFrame.new(0, columnTop + 0.7, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Panel,
		nil,
		Enum.PartType.Cylinder
	)
	part(
		m,
		"CapTop",
		Vector3.new(0.6, r * 1.3, r * 1.3),
		base * CFrame.new(0, columnTop + 1.7, 0) * CFrame.Angles(0, 0, math.pi / 2),
		C.Navy,
		nil,
		Enum.PartType.Cylinder
	)
	local lamp = detail(m, "LightSource", Vector3.one * 0.2, base * CFrame.new(0, height * 0.55, 0), C.Glow)
	lamp.Transparency = 1
	local lo = lightOptions or {}
	local coilLight = light(lamp, "PointLight", lo.color or C.Glow, lo.range or 32, lo.brightness or 2.2)
	if lo.shadows ~= nil then
		coilLight.Shadows = lo.shadows
	end
	return m
end

--[[
	Sliding door frame for an opening `width` x `height`. The door itself is
	open (slid into the wall) so players can pass; the frame has orange trim,
	a status light and hazard plates on the jambs.
]]
function SciFiKit.doorFrame(parent: Instance, base: CFrame, width: number, height: number)
	local m = model(parent, "DoorFrame")
	for _, side in { -1, 1 } do
		part(
			m,
			"Jamb",
			Vector3.new(1.4, height + 1.4, 2),
			base * CFrame.new(side * (width / 2 + 0.7), (height + 1.4) / 2, 0),
			C.Navy
		)
		detail(
			m,
			"JambTrim",
			Vector3.new(0.3, height, 2.1),
			base * CFrame.new(side * (width / 2 + 0.15), height / 2, 0),
			C.Orange
		)
		SciFiKit.hazardPlate(m, base * CFrame.new(side * (width / 2 + 0.7), 2.2, -1.05), 1.2, 3)
	end
	part(m, "Header", Vector3.new(width + 2.8, 1.4, 2), base * CFrame.new(0, height + 0.7, 0), C.Navy)
	detail(m, "HeaderTrim", Vector3.new(width, 0.3, 2.1), base * CFrame.new(0, height + 0.15, 0), C.Orange)
	local status =
		glow(m, "Status", Vector3.new(2.4, 0.3, 0.15), base * CFrame.new(0, height + 0.8, -1.05), C.Glow)
	light(status, "PointLight", C.Glow, 8, 1).Shadows = false
	-- The mesh is built for a 10 x 11 opening; other sizes keep the Part frame.
	if math.abs(width - 10) < 0.01 and math.abs(height - 11) < 0.01 then
		PropLibrary.swap(m, "DoorFrame", base, nil, { glow = C.Glow })
	end
	return m
end

-- Black plate with diagonal yellow hazard stripes. base = plate center, facing -Z.
function SciFiKit.hazardPlate(parent: Instance, base: CFrame, width: number, height: number)
	local m = model(parent, "Hazard")
	detail(m, "Plate", Vector3.new(width, height, 0.1), base, C.Dark)
	local stripes = math.floor(height / 0.6)
	for i = 1, stripes do
		local y = -height / 2 + (i - 0.5) * height / stripes
		decor(
			m,
			"Stripe",
			Vector3.new(width * 0.95, 0.22, 0.12),
			base * CFrame.new(0, y, -0.02) * CFrame.Angles(0, 0, math.rad(30)),
			C.Hazard
		)
	end
	return m
end

-- Warning sign: yellow triangle (two wedges) on a dark plate with a bar below.
function SciFiKit.warningSign(parent: Instance, base: CFrame)
	local m = model(parent, "WarningSign")
	detail(m, "Plate", Vector3.new(2.4, 3.2, 0.1), base, C.Panel)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Triangle"
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CastShadow = false
		wedge.Color = C.Hazard
		wedge.Material = Enum.Material.SmoothPlastic
		wedge.Size = Vector3.new(0.1, 1.6, 0.9)
		wedge.CFrame = base * CFrame.new(side * 0.45, 0.4, -0.06) * CFrame.Angles(0, -side * math.pi / 2, 0)
		wedge.Parent = m
	end
	detail(m, "Bar", Vector3.new(1.8, 0.5, 0.12), base * CFrame.new(0, -1.0, -0.06), C.Hazard)
	detail(m, "Mark", Vector3.new(0.18, 0.7, 0.14), base * CFrame.new(0, 0.35, -0.1), C.Dark)
	return m
end

-- Console desk with an angled glowing screen. base = floor point, facing -Z.
function SciFiKit.console(parent: Instance, base: CFrame, width: number?)
	local m = model(parent, "Console")
	local w = width or 5
	part(m, "Body", Vector3.new(w, 3, 2), base * CFrame.new(0, 1.5, 0), C.Steel)
	detail(m, "Kick", Vector3.new(w, 0.6, 2.1), base * CFrame.new(0, 0.3, 0), C.Navy)
	local deck = part(
		m,
		"Deck",
		Vector3.new(w, 0.4, 2.2),
		base * CFrame.new(0, 3.1, -0.1) * CFrame.Angles(math.rad(-15), 0, 0),
		C.Navy
	)
	deck.CastShadow = false
	local screen = glow(
		m,
		"Screen",
		Vector3.new(w - 1, 1.6, 0.15),
		base * CFrame.new(0, 4.3, 0.6) * CFrame.Angles(math.rad(-12), 0, 0),
		Color3.fromRGB(60, 220, 170)
	)
	light(screen, "SurfaceLight", screen.Color, 8, 0.8, Enum.NormalId.Front).Shadows = false
	detail(
		m,
		"ScreenFrame",
		Vector3.new(w - 0.6, 2, 0.12),
		base * CFrame.new(0, 4.3, 0.7) * CFrame.Angles(math.rad(-12), 0, 0),
		C.Dark
	)
	for i = 1, 4 do
		glow(
			m,
			"Button",
			Vector3.new(0.3, 0.1, 0.3),
			base * CFrame.new(-w / 2 + i * w / 5, 3.35, -0.3) * CFrame.Angles(math.rad(-15), 0, 0),
			if i % 2 == 0 then C.Orange else C.Glow
		)
	end
	PropLibrary.swap(m, "Console", base, Vector3.new(w / 5, 1, 1), { glow = Color3.fromRGB(60, 220, 170) })
	return m
end

-- Sci-fi cargo crate with chamfered corners, a stripe and a status light.
function SciFiKit.crate(parent: Instance, base: CFrame, size: Vector3?, accent: Color3?)
	local m = model(parent, "Crate")
	local s = size or Vector3.new(5, 4, 5)
	part(m, "Body", s - Vector3.new(0.4, 0, 0.4), base * CFrame.new(0, s.Y / 2, 0), C.Panel)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			detail(
				m,
				"Corner",
				Vector3.new(0.7, s.Y + 0.1, 0.7),
				base * CFrame.new(x * (s.X / 2 - 0.3), s.Y / 2, z * (s.Z / 2 - 0.3)),
				C.Navy
			)
		end
	end
	detail(
		m,
		"Stripe",
		Vector3.new(s.X - 0.2, 0.6, s.Z - 0.2),
		base * CFrame.new(0, s.Y * 0.62, 0),
		accent or C.Orange
	)
	detail(m, "Lid", Vector3.new(s.X - 1.2, 0.2, s.Z - 1.2), base * CFrame.new(0, s.Y + 0.1, 0), C.PanelInset)
	glow(
		m,
		"Status",
		Vector3.new(0.5, 0.25, 0.1),
		base * CFrame.new(s.X * 0.25, s.Y * 0.35, -s.Z / 2 - 0.02),
		C.Glow
	)
	-- Blender mesh version (baked PBR) once imported; see PropLibrary.
	PropLibrary.swap(m, "Crate", base, s / Vector3.new(5, 4, 5), { accent = accent or C.Orange })
	return m
end

-- Railing along a line at height (for catwalks). Posts every ~4 studs.
function SciFiKit.railing(parent: Instance, a: Vector3, b: Vector3, height: number?)
	local m = model(parent, "Railing")
	local h = height or 3.5
	local dir = (b - a)
	local length = dir.Magnitude
	local posts = math.max(1, math.floor(length / 4))
	for i = 0, posts do
		local p = a + dir * (i / posts)
		part(m, "Post", Vector3.new(0.3, h, 0.3), CFrame.new(p + Vector3.new(0, h / 2, 0)), C.Navy)
	end
	cylinderBetween(
		m,
		"TopRail",
		a + Vector3.new(0, h, 0),
		b + Vector3.new(0, h, 0),
		0.3,
		C.Orange,
		Enum.Material.Metal
	)
	cylinderBetween(
		m,
		"MidRail",
		a + Vector3.new(0, h * 0.5, 0),
		b + Vector3.new(0, h * 0.5, 0),
		0.2,
		C.Steel,
		Enum.Material.Metal,
		true
	)
	return m
end

-- Wall vent fan (round grille with a dark hub), facing -Z.
function SciFiKit.vent(parent: Instance, base: CFrame, diameter: number)
	local m = model(parent, "Vent")
	detail(m, "Frame", Vector3.new(diameter + 1, diameter + 1, 0.4), base, C.Steel)
	detail(
		m,
		"Ring",
		Vector3.new(0.3, diameter, diameter),
		base * CFrame.new(0, 0, -0.3) * CFrame.Angles(0, math.pi / 2, 0),
		C.PanelInset,
		nil,
		Enum.PartType.Cylinder
	)
	detail(
		m,
		"Hole",
		Vector3.new(0.3, diameter - 0.6, diameter - 0.6),
		base * CFrame.new(0, 0, -0.35) * CFrame.Angles(0, math.pi / 2, 0),
		C.Dark,
		nil,
		Enum.PartType.Cylinder
	)
	for k = 0, 3 do
		detail(
			m,
			"Blade",
			Vector3.new(diameter - 1, 0.5, 0.1),
			base * CFrame.new(0, 0, -0.45) * CFrame.Angles(0, 0, k * math.pi / 4 + 0.3),
			C.Steel
		)
	end
	detail(
		m,
		"Hub",
		Vector3.new(0.3, 1, 1),
		base * CFrame.new(0, 0, -0.55) * CFrame.Angles(0, math.pi / 2, 0),
		C.Band,
		nil,
		Enum.PartType.Cylinder
	)
	PropLibrary.swap(m, "Vent", base, Vector3.one * (diameter / 4))
	return m
end

--[[
	Observation window panel: same width/height rules as wallPanel, but the
	middle is a framed window of reinforced glass (sill at 4, top at 9.5).
	The glass blocks movement and bullets; it only opens sight lines.
]]
function SciFiKit.windowPanel(parent: Instance, base: CFrame, width: number, height: number)
	local m = model(parent, "WindowPanel")
	local sill, top = 4, 9.5
	-- Wall below and above the window.
	part(m, "Lower", Vector3.new(width, sill, 1), base * CFrame.new(0, sill / 2, 0.5), C.Steel)
	part(
		m,
		"Upper",
		Vector3.new(width, height - top, 1),
		base * CFrame.new(0, (top + height) / 2, 0.5),
		C.Steel
	)
	detail(m, "Band", Vector3.new(width, 2.2, 0.3), base * CFrame.new(0, 1.1, -0.15), C.Band)
	detail(m, "Skirting", Vector3.new(width, 0.3, 0.45), base * CFrame.new(0, 0.15, -0.22), C.Dark)
	detail(
		m,
		"UpperPanel",
		Vector3.new(width - 0.8, height - top - 1.2, 0.25),
		base * CFrame.new(-0.2, (top + 0.6 + height - 0.6) / 2, -0.12),
		C.PanelInset
	)
	-- Frame and mullion.
	local glassHeight = top - sill
	part(m, "Sill", Vector3.new(width, 0.5, 1.6), base * CFrame.new(0, sill + 0.25, -0.1), C.Navy)
	part(m, "Head", Vector3.new(width, 0.6, 1.4), base * CFrame.new(0, top - 0.3, 0), C.Navy)
	part(m, "Mullion", Vector3.new(0.4, glassHeight, 1.2), base * CFrame.new(0, (sill + top) / 2, 0), C.Navy)
	local glass = part(
		m,
		"Glass",
		Vector3.new(width - 0.4, glassHeight - 0.8, 0.25),
		base * CFrame.new(0, (sill + top) / 2, 0.3),
		C.Glass,
		Enum.Material.Glass
	)
	glass.Transparency = 0.6
	glass.Reflectance = 0.08
	glass.CastShadow = false
	-- Small status light on the frame.
	glow(
		m,
		"FrameLight",
		Vector3.new(0.15, 0.15, 0.1),
		base * CFrame.new(width / 2 - 0.6, top - 0.3, -0.72),
		C.Orange
	)
	part(
		m,
		"Pilaster",
		Vector3.new(0.9, height, 0.9),
		base * CFrame.new(width / 2 - 0.2, height / 2, -0.3),
		C.Navy
	)
	return m
end

--[[
	Sliding door: two leaf panels in a doorFrame opening that slide into the
	wall when someone comes close. The leaves never collide (CanCollide off),
	so a door can never block movement, ability use or a fight; they only
	look the part. Server code animates them (see SciFiKit.runDoors).
	base = floor center of the opening, facing -Z.
]]
SciFiKit.Doors =
	{} :: { { leaves: { BasePart }, closed: { CFrame }, open: { CFrame }, center: Vector3, state: boolean } }

function SciFiKit.slidingDoor(parent: Instance, base: CFrame, width: number, height: number)
	local m = SciFiKit.doorFrame(parent, base, width, height)
	m.Name = "SlidingDoor"
	local leaves, closed, open = {}, {}, {}
	for _, side in { -1, 1 } do
		local leafWidth = width / 2
		local cf = base * CFrame.new(side * leafWidth / 2, height / 2, 0)
		local leaf = part(m, "Leaf", Vector3.new(leafWidth, height, 0.6), cf, C.Panel)
		leaf.CanCollide = false
		leaf.CanQuery = false
		-- Leaf details: a window slit, a hazard edge and a stripe.
		local function onLeaf(
			name: string,
			size: Vector3,
			offset: CFrame,
			color: Color3,
			material: Enum.Material?
		)
			local d = detail(m, name, size, cf * offset, color, material)
			return d
		end
		onLeaf(
			"LeafStripe",
			Vector3.new(leafWidth - 0.4, 0.6, 0.7),
			CFrame.new(0, -height / 2 + 2.6, 0),
			C.Orange
		)
		onLeaf("LeafInset", Vector3.new(leafWidth - 1, height - 4, 0.66), CFrame.new(0, 0.6, 0), C.PanelInset)
		local slit = onLeaf(
			"LeafSlit",
			Vector3.new(0.5, 2.4, 0.7),
			CFrame.new(-side * (leafWidth / 2 - 1), 2.2, 0),
			C.Glow,
			Enum.Material.Neon
		)
		slit.Transparency = 0.2
		onLeaf(
			"LeafEdge",
			Vector3.new(0.3, height, 0.7),
			CFrame.new(-side * (leafWidth / 2 - 0.15), 0, 0),
			C.Hazard
		)
		local group = { leaf }
		for _, child in m:GetChildren() do
			if
				child:IsA("BasePart")
				and child.Name:sub(1, 4) == "Leaf"
				and child ~= leaf
				and not child:GetAttribute("DoorLeaf")
			then
				child:SetAttribute("DoorLeaf", side)
				table.insert(group, child)
			end
		end
		leaf:SetAttribute("DoorLeaf", side)
		for _, p in group do
			table.insert(leaves, p)
			table.insert(closed, p.CFrame)
			table.insert(open, p.CFrame * CFrame.new(side * (leafWidth - 0.6), 0, 0))
		end
	end
	table.insert(SciFiKit.Doors, {
		leaves = leaves,
		closed = closed,
		open = open,
		center = (base * CFrame.new(0, height / 2, 0)).Position,
		state = false,
	})
	return m
end

-- Opens doors when any player is within `radius` studs and closes them
-- again when nobody is. Call once on the server after building.
function SciFiKit.runDoors(radius: number?)
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local r = radius or 14
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	task.spawn(function()
		while true do
			task.wait(0.2)
			local positions = {}
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					table.insert(positions, root.Position)
				end
			end
			for _, door in SciFiKit.Doors do
				local near = false
				for _, position in positions do
					if (position - door.center).Magnitude < r then
						near = true
						break
					end
				end
				if near ~= door.state then
					door.state = near
					for i, leaf in door.leaves do
						if leaf.Parent then
							TweenService
								:Create(
									leaf,
									info,
									{ CFrame = if near then door.open[i] else door.closed[i] }
								)
								:Play()
						end
					end
				end
			end
		end
	end)
end

--[[
	Corridor: floor, lower ceiling with a continuous recessed light channel,
	panelled walls on both sides, glowing floor guide strips, pipe runs in the
	upper corners and a cable tray. base = floor center at the corridor's
	start, running toward -Z for `length` studs.
]]
function SciFiKit.corridor(
	parent: Instance,
	base: CFrame,
	length: number,
	width: number,
	height: number,
	options: {
		lights: boolean?,
		stripLights: boolean?,
		stripEvery: number?,
		stripHeight: number?,
	}?
)
	local opts = options or {}
	local m = model(parent, "Corridor")
	local mid = base * CFrame.new(0, 0, -length / 2)
	SciFiKit.floor(m, mid, width, length, 4)
	-- Ceiling: solid slab, a recessed light channel down the middle.
	part(
		m,
		"CeilingSlab",
		Vector3.new(width + 2, 1.5, length),
		mid * CFrame.new(0, height + 0.75, 0),
		C.Steel
	)
	for _, side in { -1, 1 } do
		detail(
			m,
			"CeilingPanel",
			Vector3.new(width / 2 - 1.4, 0.3, length),
			mid * CFrame.new(side * (width / 4 + 0.7), height - 0.15, 0),
			C.PanelInset
		)
		detail(
			m,
			"ChannelEdge",
			Vector3.new(0.3, 0.6, length),
			mid * CFrame.new(side * 1.25, height - 0.3, 0),
			C.Navy
		)
	end
	glow(
		m,
		"LightChannel",
		Vector3.new(1.6, 0.15, length - 1),
		mid * CFrame.new(0, height - 0.05, 0),
		opts.channelColor or C.LampWhite
	)
	-- Real lights along the channel, every 12 studs (fill, no shadows except the middle one).
	local count = if opts.lights == false then 0 else math.max(1, math.floor(length / 12))
	for i = 1, count do
		local z = -length / 2 + (i - 0.5) * length / count
		local anchor =
			detail(m, "ChannelLight", Vector3.one * 0.2, mid * CFrame.new(0, height - 0.4, z), C.LampWhite)
		anchor.Transparency = 1
		local l = light(anchor, "PointLight", Color3.fromRGB(205, 225, 255), 16, 0.9)
		l.Shadows = i == math.ceil(count / 2)
	end
	-- Walls (both sides face inward).
	SciFiKit.wall(
		m,
		mid * CFrame.new(-width / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0),
		length,
		height,
		6,
		{
			lightEvery = 4,
			stripLights = opts.stripLights,
			stripEvery = opts.stripEvery,
			stripHeight = opts.stripHeight,
		}
	)
	SciFiKit.wall(
		m,
		mid * CFrame.new(width / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0),
		length,
		height,
		6,
		{
			lightEvery = 4,
			stripLights = opts.stripLights,
			stripEvery = opts.stripEvery,
			stripHeight = opts.stripHeight,
		}
	)
	-- Floor guide strips along both walls.
	for _, side in { -1, 1 } do
		glow(
			m,
			"GuideStrip",
			Vector3.new(0.25, 0.06, length - 2),
			mid * CFrame.new(side * (width / 2 - 1.2), 0.03, 0),
			C.Glow
		)
	end
	-- Pipe runs in the upper corners and a cable tray.
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 1.2)
		local a = (mid * CFrame.new(x, height - 1.2, length / 2 - 0.5)).Position
		local b = (mid * CFrame.new(x, height - 1.2, -length / 2 + 0.5)).Position
		SciFiKit.pipe(m, { a, b }, 0.7, if side < 0 then C.Steel else C.Band)
	end
	local trayA = (mid * CFrame.new(-width / 2 + 2.6, height - 0.8, length / 2 - 0.5)).Position
	local trayB = (mid * CFrame.new(-width / 2 + 2.6, height - 0.8, -length / 2 + 0.5)).Position
	detail(
		m,
		"CableTray",
		Vector3.new(1.4, 0.2, (trayB - trayA).Magnitude),
		CFrame.lookAt((trayA + trayB) / 2, trayB),
		C.Dark,
		Enum.Material.Metal
	)
	for k = 1, 3 do
		local offset = Vector3.new((k - 2) * 0.35, 0.2, 0)
		cylinderBetween(
			m,
			"TrayCable",
			trayA + offset,
			trayB + offset,
			0.2,
			({ C.Dark, C.Band, C.Duct })[k],
			Enum.Material.Rubber,
			"decor"
		)
	end
	return m
end

--[[
	Hero energy reactor: a stepped plinth, a glowing core inside a glass
	containment cylinder held by six struts, stacked collars, a crown with
	coolant pipes running out to the floor, and floor conduits that glow.
	base = floor point under the center.
]]
function SciFiKit.reactor(
	parent: Instance,
	base: CFrame,
	height: number,
	radius: number,
	lightOptions: { color: Color3?, range: number?, brightness: number?, crownShadows: boolean? }?
)
	local lo = lightOptions or {}
	local m = model(parent, "Reactor")
	local r = radius
	local function ring(
		name: string,
		y: number,
		diameter: number,
		thickness: number,
		color: Color3,
		material: Enum.Material?,
		isGlow: boolean?
	)
		local cf = base * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2)
		local p = if isGlow
			then glow(m, name, Vector3.new(thickness, diameter, diameter), cf, color)
			else part(m, name, Vector3.new(thickness, diameter, diameter), cf, color, material)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- Stepped plinth (collidable: it's cover).
	ring("Step1", 0.6, r * 3.4, 1.2, C.Navy)
	ring("Step2", 1.7, r * 2.9, 1.0, C.Steel)
	ring("PlinthGlow", 2.25, r * 2.6, 0.12, C.Glow, nil, true)
	ring("Step3", 2.8, r * 2.5, 1.0, C.Panel)
	-- Core and containment.
	local coreBottom, coreTop = 3.3, height - 4.5
	local coreHeight = coreTop - coreBottom
	local coreCf = base * CFrame.new(0, (coreBottom + coreTop) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local core =
		glow(m, "Core", Vector3.new(coreHeight, r * 0.9, r * 0.9), coreCf, Color3.fromRGB(150, 215, 255))
	core.Shape = Enum.PartType.Cylinder
	local glass = part(
		m,
		"Containment",
		Vector3.new(coreHeight, r * 1.7, r * 1.7),
		coreCf,
		C.Glass,
		Enum.Material.Glass
	)
	glass.Shape = Enum.PartType.Cylinder
	glass.Transparency = 0.7
	glass.Reflectance = 0.1
	glass.CastShadow = false
	-- Collars up the containment, with a glowing band in each.
	local collars = math.max(2, math.floor(coreHeight / 4))
	for i = 0, collars do
		local y = coreBottom + i * coreHeight / collars
		ring("Collar", y, r * 1.95, 0.7, C.Navy, Enum.Material.Metal)
		ring("CollarGlow", y, r * 2.0, 0.15, C.Glow, nil, true)
	end
	-- Six struts with orange caps.
	for k = 0, 5 do
		local a = k * math.pi / 3
		local offset = Vector3.new(math.cos(a), 0, math.sin(a)) * r * 1.05
		local bottom = (base * CFrame.new(offset + Vector3.new(0, coreBottom, 0))).Position
		local top = (base * CFrame.new(offset + Vector3.new(0, coreTop, 0))).Position
		part(
			m,
			"Strut",
			Vector3.new(0.7, coreHeight, 0.7),
			base * CFrame.new(offset + Vector3.new(0, (coreBottom + coreTop) / 2, 0)),
			C.Steel
		)
		detail(m, "StrutCap", Vector3.new(0.9, 0.6, 0.9), CFrame.new(top), C.Orange)
		detail(m, "StrutFoot", Vector3.new(1.1, 0.8, 1.1), CFrame.new(bottom), C.Dark, Enum.Material.Metal)
	end
	-- Crown.
	ring("Crown", coreTop + 0.8, r * 2.4, 1.6, C.Panel)
	ring("CrownTrim", coreTop + 1.7, r * 2.1, 0.3, C.Band)
	ring("CrownTop", coreTop + 2.3, r * 1.6, 1.0, C.Steel)
	ring("CrownGlow", coreTop + 2.9, r * 1.1, 0.2, C.Glow, nil, true)
	-- Coolant pipes from the crown out and down to the floor (4 directions).
	for k = 0, 3 do
		local a = k * math.pi / 2 + math.pi / 4
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local p1 = (base * CFrame.new(dir * r * 1.1 + Vector3.new(0, coreTop + 1.2, 0))).Position
		local p2 = (base * CFrame.new(dir * r * 2.6 + Vector3.new(0, coreTop + 1.2, 0))).Position
		local p3 = (base * CFrame.new(dir * r * 2.6 + Vector3.new(0, 0.5, 0))).Position
		SciFiKit.pipe(m, { p1, p2, p3 }, 0.9, if k % 2 == 0 then C.Steel else C.Band)
		-- Floor conduit glowing outward from the plinth.
		local c1 = (base * CFrame.new(dir * r * 1.7 + Vector3.new(0, 0.03, 0))).Position
		local c2 = (base * CFrame.new(dir * r * 4.2 + Vector3.new(0, 0.03, 0))).Position
		local conduit = glow(
			m,
			"Conduit",
			Vector3.new(0.5, 0.06, (c2 - c1).Magnitude),
			CFrame.lookAt((c1 + c2) / 2, c2),
			C.Glow
		)
		conduit.Transparency = 0.1
	end
	-- Light: a strong blue core light plus upward spots on the walls.
	local lamp =
		detail(m, "CoreLight", Vector3.one * 0.2, base * CFrame.new(0, (coreBottom + coreTop) / 2, 0), C.Glow)
	lamp.Transparency = 1
	light(lamp, "PointLight", lo.color or Color3.fromRGB(130, 200, 255), lo.range or 40, lo.brightness or 2.6)
	local crownLamp =
		detail(m, "CrownLight", Vector3.one * 0.2, base * CFrame.new(0, coreTop + 3.2, 0), C.Glow)
	crownLamp.Transparency = 1
	local up =
		light(crownLamp, "SpotLight", lo.color or Color3.fromRGB(120, 190, 255), 22, 1.6, Enum.NormalId.Top)
	up.Angle = 120
	if lo.crownShadows ~= nil then
		up.Shadows = lo.crownShadows
	end
	-- The mesh is built for radius 3, height 20 (tools/blender/build_props.py).
	PropLibrary.swap(
		m,
		"Reactor",
		base,
		Vector3.new(r / 3, height / 20, r / 3),
		{ glow = Color3.fromRGB(150, 215, 255) }
	)
	return m
end

return SciFiKit
