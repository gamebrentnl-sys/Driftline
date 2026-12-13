--[[
	Backdrop

	Distant scenery around the match arena (layer 1 of the art bible): the
	land and sea beyond the playable square, mountain ranges to the west and
	north with snow, a hydro dam between two northern peaks, a city skyline
	to the south-west, villages on the southern hills, relay masts on the
	ridges, the flood barrier continuing along the coast, an offshore tidal
	turbine array and a freight bridge across the southern bay.

	Everything here is far outside the ring, so none of it collides, takes
	queries or casts shadows. It is one persistent model (it must be visible
	from anywhere, including the drop ship) kept to a few hundred large
	parts. The Atmosphere haze gives the aerial perspective; colours also get
	lighter and bluer with distance so ranges separate even on Low.

	Geography matches docs/WORLD.md: the sea is east (+X), the uplands west
	and north. Coordinates are relative to the arena centre.
]]

local Workspace = game:GetService("Workspace")

local Backdrop = {}

Backdrop.ModelName = "DriftlineBackdrop"

local MAX = 2048 -- largest part size Roblox allows on one axis

local LAND = Color3.fromRGB(104, 118, 90)
local SAND = Color3.fromRGB(176, 166, 136)
local SEA = Color3.fromRGB(44, 70, 82)
local ROCK_NEAR = Color3.fromRGB(66, 70, 72)
local ROCK_FAR = Color3.fromRGB(104, 116, 132)
local SNOW = Color3.fromRGB(236, 240, 246)
local CONCRETE = Color3.fromRGB(150, 152, 150)
local WINDOW = Color3.fromRGB(255, 214, 150)
local RED = Color3.fromRGB(255, 60, 40)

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
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(math.min(size.X, MAX), math.min(size.Y, MAX), math.min(size.Z, MAX))
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- Fills an axis-aligned rectangle (x0..x1, z0..z1) with tiles <= 2048.
local function tile(
	parent: Instance,
	name: string,
	center: Vector3,
	x0: number,
	x1: number,
	z0: number,
	z1: number,
	topY: number,
	color: Color3,
	material: Enum.Material
)
	local nx = math.ceil((x1 - x0) / MAX)
	local nz = math.ceil((z1 - z0) / MAX)
	local w, d = (x1 - x0) / nx, (z1 - z0) / nz
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			local t = part(
				parent,
				name,
				Vector3.new(w, 4, d),
				CFrame.new(center + Vector3.new(x0 + w * (i + 0.5), topY - 2, z0 + d * (j + 0.5))),
				color,
				material
			)
			if material == Enum.Material.Glass then
				t.Transparency = 0.15
				t.Reflectance = 0.15
			end
		end
	end
end

-- A peak: a block turned 45 degrees about its long axis (a ridge with a
-- triangular silhouette), half buried, with a smaller snow ridge on top.
local function peak(
	parent: Instance,
	center: Vector3,
	position: Vector3,
	height: number,
	width: number,
	yaw: number,
	color: Color3,
	snow: boolean
)
	local side = height * math.sqrt(2)
	local base = CFrame.new(center + position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.rad(45))
	part(parent, "Peak", Vector3.new(side, side, width), base, color, Enum.Material.Rock)
	-- A lower shoulder at an angle to the main ridge breaks up the silhouette.
	local shoulderSide = side * 0.62
	local shoulder = CFrame.new(center + position + Vector3.new(0, 0, 0))
		* CFrame.Angles(0, yaw + 0.9, 0)
		* CFrame.new(width * 0.25, 0, 0)
		* CFrame.Angles(0, 0, math.rad(45))
	part(
		parent,
		"Shoulder",
		Vector3.new(shoulderSide, shoulderSide, width * 0.8),
		shoulder,
		color:Lerp(Color3.new(0, 0, 0), 0.08),
		Enum.Material.Rock
	)
	if snow then
		local snowSide = side * 0.32
		local snowBase = CFrame.new(
			center + position + Vector3.new(0, height - snowSide / math.sqrt(2) + 2, 0)
		) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.rad(45))
		part(parent, "Snow", Vector3.new(snowSide, snowSide, width * 0.7), snowBase, SNOW, Enum.Material.Snow)
	end
end

-- A range of peaks along a line, heights and widths varying, colours
-- fading to `farColor` with distance from the arena centre.
local function range(
	parent: Instance,
	center: Vector3,
	rng: Random,
	from: Vector2,
	to: Vector2,
	count: number,
	minH: number,
	maxH: number,
	snowAbove: number
)
	for i = 0, count - 1 do
		local t = (i + rng:NextNumber(-0.3, 0.3)) / math.max(1, count - 1)
		local p = from:Lerp(to, math.clamp(t, 0, 1))
		local offset = Vector2.new(rng:NextNumber(-180, 180), rng:NextNumber(-180, 180))
		local pos = p + offset
		local h = rng:NextNumber(minH, maxH)
		local distance = pos.Magnitude
		local fade = math.clamp((distance - 2500) / 3500, 0, 1)
		local color = ROCK_NEAR:Lerp(ROCK_FAR, fade)
		local dir = (to - from).Unit
		-- Ridges (local Z) run roughly along the range.
		local yaw = math.atan2(dir.X, dir.Y) + rng:NextNumber(-0.5, 0.5)
		peak(
			parent,
			center,
			Vector3.new(pos.X, 0, pos.Y),
			h,
			rng:NextNumber(260, 620),
			yaw,
			color,
			h > snowAbove
		)
	end
end

local function lights(parent: Instance, cframe: CFrame, count: number, spacing: number, color: Color3)
	for i = 1, count do
		local l = part(
			parent,
			"Light",
			Vector3.new(2.5, 2.5, 2.5),
			cframe * CFrame.new(0, i * spacing, 0),
			color,
			Enum.Material.Neon
		)
		l.Shape = Enum.PartType.Ball
	end
end

function Backdrop.build(center: Vector3, mapSize: number): Model
	local existing = Workspace:FindFirstChild(Backdrop.ModelName)
	if existing then
		existing:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = Backdrop.ModelName
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local half = mapSize / 2
	local rng = Random.new(5150)

	-- Land and sea beyond the arena (just under the arena ground, so the
	-- arena's own tiles win inside the square). Coast at x = half + 260.
	local coast = half + 260
	local far = 7200
	tile(model, "Land", center, -far, coast, -far, far, -0.4, LAND, Enum.Material.Grass)
	tile(model, "Beach", center, half - 40, coast + 140, -far, far, -0.2, SAND, Enum.Material.Sand)
	tile(model, "Sea", center, coast + 140, far + 2400, -far, far, -1.2, SEA, Enum.Material.Glass)
	tile(
		model,
		"Seabed",
		center,
		coast + 140,
		far + 2400,
		-far,
		far,
		-14,
		Color3.fromRGB(30, 46, 52),
		Enum.Material.Slate
	)

	-- Mountain ranges: west (high, snow) and north (higher), low green hills south.
	range(model, center, rng, Vector2.new(-3300, -3800), Vector2.new(-3400, 3600), 16, 340, 820, 560)
	range(model, center, rng, Vector2.new(-4600, -2600), Vector2.new(-4800, 4600), 12, 700, 1250, 560)
	range(model, center, rng, Vector2.new(-3000, 3400), Vector2.new(1500, 3600), 14, 420, 980, 560)
	range(model, center, rng, Vector2.new(-2600, 4800), Vector2.new(2400, 5200), 10, 800, 1350, 560)
	for i = 0, 9 do
		local x = -1800 + i * 380 + rng:NextNumber(-100, 100)
		local z = -2900 - rng:NextNumber(0, 500)
		local h = rng:NextNumber(110, 260)
		peak(
			model,
			center,
			Vector3.new(x, 0, z),
			h,
			rng:NextNumber(300, 600),
			rng:NextNumber(-0.4, 0.4),
			Color3.fromRGB(96, 116, 84),
			false
		)
	end

	-- Hydro dam between two northern peaks (Corvane Power).
	local dam = Instance.new("Model")
	dam.Name = "HydroDam"
	dam.Parent = model
	for k = -1, 1 do
		part(
			dam,
			"DamWall",
			Vector3.new(320, 300, 40),
			CFrame.new(center + Vector3.new(-700 + k * 300, 150, 3900 - math.abs(k) * 40))
				* CFrame.Angles(0, k * 0.18, 0),
			CONCRETE,
			Enum.Material.Concrete
		)
	end
	part(
		dam,
		"Spillway",
		Vector3.new(60, 280, 8),
		CFrame.new(center + Vector3.new(-700, 140, 3870)),
		SNOW,
		Enum.Material.Glass
	).Transparency =
		0.2
	part(
		dam,
		"Reservoir",
		Vector3.new(1000, 2, 600),
		CFrame.new(center + Vector3.new(-700, 290, 4200)),
		SEA,
		Enum.Material.Glass
	)
	lights(dam, CFrame.new(center + Vector3.new(-1150, 300, 3870)), 1, 6, RED)
	lights(dam, CFrame.new(center + Vector3.new(-250, 300, 3870)), 1, 6, RED)

	-- City skyline to the south-west, lit windows in a few bands.
	local city = Instance.new("Model")
	city.Name = "City"
	city.Parent = model
	for _ = 1, 26 do
		local x = -2600 + rng:NextNumber(-700, 700)
		local z = -3300 + rng:NextNumber(-500, 400)
		local w = rng:NextNumber(50, 130)
		local h = rng:NextNumber(140, 620)
		local tone = rng:NextNumber(0.55, 0.8)
		local cf = CFrame.new(center + Vector3.new(x, h / 2, z))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
		part(
			city,
			"Tower",
			Vector3.new(w, h, w * rng:NextNumber(0.7, 1.3)),
			cf,
			Color3.new(tone * 0.9, tone * 0.95, tone),
			Enum.Material.Glass
		).Reflectance =
			0.2
		for band = 1, math.floor(h / 120) do
			part(
				city,
				"Windows",
				Vector3.new(w + 0.6, 3, w * 0.5),
				cf * CFrame.new(0, -h / 2 + band * 110, 0),
				WINDOW,
				Enum.Material.Neon
			)
		end
		if h > 450 then
			lights(city, cf * CFrame.new(0, h / 2, 0), 1, 3, RED)
		end
	end

	-- Villages on the southern hills: small houses with pitched roofs.
	for _, v in { Vector2.new(500, -2700), Vector2.new(-1100, -2500), Vector2.new(1500, -2400) } do
		for _ = 1, 9 do
			local x = v.X + rng:NextNumber(-140, 140)
			local z = v.Y + rng:NextNumber(-100, 100)
			local yaw = rng:NextNumber(0, math.pi)
			local w, d = rng:NextNumber(20, 34), rng:NextNumber(26, 40)
			local base = CFrame.new(center + Vector3.new(x, 0, z)) * CFrame.Angles(0, yaw, 0)
			part(
				model,
				"House",
				Vector3.new(w, 16, d),
				base * CFrame.new(0, 8, 0),
				Color3.fromRGB(206, 200, 188),
				Enum.Material.Plaster
			)
			for _, s in { -1, 1 } do
				local roof = Instance.new("WedgePart")
				roof.Name = "Roof"
				roof.Anchored = true
				roof.CanCollide = false
				roof.CanQuery = false
				roof.CastShadow = false
				roof.Size = Vector3.new(d, 9, w / 2)
				roof.CFrame = base * CFrame.new(s * w / 4, 20.5, 0) * CFrame.Angles(0, s * math.pi / 2, 0)
				roof.Color = Color3.fromRGB(120, 70, 56)
				roof.Material = Enum.Material.Slate
				roof.Parent = model
			end
		end
	end

	-- Relay masts on the ridges (thin silhouettes with red lights).
	for _, m in { Vector3.new(-3300, 700, 600), Vector3.new(-2000, 820, 3500), Vector3.new(900, 760, 3600) } do
		local foot = CFrame.new(center + m)
		part(
			model,
			"Mast",
			Vector3.new(6, 220, 6),
			foot * CFrame.new(0, 110, 0),
			Color3.fromRGB(210, 210, 210),
			Enum.Material.Metal
		)
		lights(model, foot, 3, 70, RED)
	end

	-- The flood barrier continuing along the coast beyond the arena.
	for _, span in { { half + 80, far }, { -far, -half - 80 } } do
		local z0, z1 = span[1], span[2]
		local length = z1 - z0
		local pieces = math.ceil(length / MAX)
		for i = 0, pieces - 1 do
			local a = z0 + i * length / pieces
			local b = z0 + (i + 1) * length / pieces
			part(
				model,
				"CoastWall",
				Vector3.new(22, 26, b - a),
				CFrame.new(center + Vector3.new(coast + 60, 12, (a + b) / 2)),
				CONCRETE,
				Enum.Material.Concrete
			)
		end
		for z = z0 + 300, z1 - 100, 500 do
			for _, s in { -1, 1 } do
				part(
					model,
					"GateTower",
					Vector3.new(16, 60, 10),
					CFrame.new(center + Vector3.new(coast + 60, 30, z + s * 14)),
					CONCRETE,
					Enum.Material.Concrete
				)
			end
			part(
				model,
				"Gantry",
				Vector3.new(14, 8, 40),
				CFrame.new(center + Vector3.new(coast + 60, 56, z)),
				Color3.fromRGB(38, 140, 150),
				Enum.Material.Metal
			)
			lights(model, CFrame.new(center + Vector3.new(coast + 60, 60, z)), 1, 2, RED)
		end
	end

	-- Offshore tidal turbine array (white towers with red tips).
	for row = 0, 3 do
		for i = 0, 8 do
			local x = coast + 900 + row * 420
			local z = -2000 + i * 500 + (row % 2) * 250
			local foot = CFrame.new(center + Vector3.new(x, 0, z))
			part(
				model,
				"Turbine",
				Vector3.new(90, 10, 10),
				foot * CFrame.new(0, 45, 0) * CFrame.Angles(0, 0, math.pi / 2),
				SNOW,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
			part(model, "Nacelle", Vector3.new(14, 10, 10), foot * CFrame.new(0, 92, 0), SNOW)
			lights(model, foot * CFrame.new(0, 92, 0), 1, 6, RED)
		end
	end

	-- Freight bridge across the southern bay: deck on piers.
	local a = center + Vector3.new(half - 200, 70, -half - 500)
	local b = center + Vector3.new(far, 70, -half - 1900)
	local length = (b - a).Magnitude
	local pieces = math.ceil(length / MAX)
	for i = 0, pieces - 1 do
		local p0 = a:Lerp(b, i / pieces)
		local p1 = a:Lerp(b, (i + 1) / pieces)
		part(
			model,
			"BridgeDeck",
			Vector3.new(30, 8, (p1 - p0).Magnitude),
			CFrame.lookAt((p0 + p1) / 2, p1),
			Color3.fromRGB(120, 124, 128),
			Enum.Material.Concrete
		)
	end
	for d = 0, length, 260 do
		local p = a:Lerp(b, d / length)
		part(
			model,
			"Pier",
			Vector3.new(16, p.Y, 16),
			CFrame.new(Vector3.new(p.X, p.Y / 2 - 4, p.Z)),
			CONCRETE,
			Enum.Material.Concrete
		)
	end
	for d = 300, length, 900 do
		local p = a:Lerp(b, d / length)
		part(
			model,
			"Pylon",
			Vector3.new(10, 140, 10),
			CFrame.new(p + Vector3.new(0, 66, 0)),
			CONCRETE,
			Enum.Material.Concrete
		)
		lights(model, CFrame.new(p + Vector3.new(0, 136, 0)), 1, 2, RED)
	end

	model.Parent = Workspace
	return model
end

return Backdrop
