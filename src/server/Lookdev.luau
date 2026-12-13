--[[
	Lookdev

	A small "look development" area for judging the lighting presets, built by
	code on every Play like the greybox. It sits BEHIND the spawn: turn around
	(the lanes are in front of you, the lookdev area is behind you, toward -Z).

	What's in it and what to look for:

	  Reference spheres (center)
	    White, 18% grey, black, chrome and glass balls on a plinth. The classic
	    lighting check: the grey ball should show a clear warm lit side and a
	    clearly cooler, still-readable shadow side. Black should not vanish.

	  Material board (left)
	    One block per built-in Roblox material we plan to use for greybox and
	    early environment art, each with a label. Check that each reads as its
	    material in every preset, and that metals pick up sky reflections.

	  Shelter (right)
	    A small building with a roof, door gap, window slot and a warm lamp
	    inside. Checks interior light: you should see clearly inside without
	    the outside blowing out.

	  Cover props (front)
	    Container, crates and a supply-crate style box with a neon strip. The
	    neon is the only thing that should bloom.

	  Readability dummies (in a line toward -Z)
	    Player-sized figures at 25, 50, 100, 200 and 400 studs (about 7 to
	    112 m). The haze should fade the far ones but they must stay readable
	    as silhouettes. Two stand in shade and one indoors.

	  Distant cliffs
	    Tall rock pillars far away to show aerial perspective (haze layering).
]]

local Workspace = game:GetService("Workspace")

local Lookdev = {}

local FOLDER_NAME = "DriftlineLookdev"

-- Everything is laid out around this point: behind the spawn and to the right,
-- clear of the firing range (which runs from z = -40 toward -Z between x = -60 and 60).
local ORIGIN = Vector3.new(190, 0, -110)

local PALETTE = {
	plinth = Color3.fromRGB(150, 146, 138),
	-- Environment: sun-bleached, warm neutrals with a few saturated accents.
	concrete = Color3.fromRGB(176, 168, 152),
	rock = Color3.fromRGB(168, 130, 98),
	rockDark = Color3.fromRGB(122, 96, 78),
	sand = Color3.fromRGB(214, 190, 148),
	grass = Color3.fromRGB(112, 132, 70),
	wood = Color3.fromRGB(146, 104, 70),
	metal = Color3.fromRGB(168, 172, 178),
	steelBlue = Color3.fromRGB(64, 98, 132),
	rust = Color3.fromRGB(150, 82, 52),
	accentOrange = Color3.fromRGB(236, 120, 40),
	accentTeal = Color3.fromRGB(40, 170, 176),
	neon = Color3.fromRGB(80, 200, 255),
	-- Characters: saturated so they separate from the environment.
	dummyRed = Color3.fromRGB(200, 52, 48),
	dummyBlue = Color3.fromRGB(46, 96, 210),
	dummyYellow = Color3.fromRGB(232, 190, 40),
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeBall(
	parent: Instance,
	name: string,
	diameter: number,
	position: Vector3,
	color: Color3
): Part
	local ball = makePart(parent, name, Vector3.one * diameter, CFrame.new(position), color)
	ball.Shape = Enum.PartType.Ball
	return ball
end

local function makeLabel(parent: Instance, text: string, position: Vector3, maxDistance: number?)
	local anchor = Instance.new("Part")
	anchor.Name = "Label"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = parent

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(180, 30)
	billboard.MaxDistance = maxDistance or 90
	billboard.LightInfluence = 0
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = billboard
end

-- Reference spheres: white, mid grey, black, chrome, glass.
local function buildSpheres(folder: Folder)
	local base = ORIGIN
	makePart(
		folder,
		"SpherePlinth",
		Vector3.new(26, 3, 8),
		CFrame.new(base + Vector3.new(0, 1.5, 0)),
		PALETTE.plinth
	)

	-- Albedo values chosen to match standard grey-card references:
	-- white ~80% (204), 18% grey (118 in sRGB), black ~4% (30).
	local balls = {
		{ name = "White", color = Color3.fromRGB(204, 204, 204), material = Enum.Material.SmoothPlastic },
		{ name = "Grey18", color = Color3.fromRGB(118, 118, 118), material = Enum.Material.SmoothPlastic },
		{ name = "Black", color = Color3.fromRGB(30, 30, 30), material = Enum.Material.SmoothPlastic },
		{ name = "Chrome", color = Color3.fromRGB(230, 230, 232), material = Enum.Material.Metal },
		{ name = "Glass", color = Color3.fromRGB(200, 225, 235), material = Enum.Material.Glass },
	}
	for i, info in balls do
		local x = (i - 3) * 5
		local ball = makeBall(folder, info.name .. "Ball", 4, base + Vector3.new(x, 5, 0), info.color)
		ball.Material = info.material
		if info.name == "Chrome" then
			ball.Reflectance = 0.8
		elseif info.name == "Glass" then
			ball.Transparency = 0.5
		end
		makeLabel(folder, info.name, base + Vector3.new(x, 8.5, 0), 60)
	end
	makeLabel(folder, "REFERENCE SPHERES", base + Vector3.new(0, 11, 0))
end

-- One block per material, in two rows.
local function buildMaterialBoard(folder: Folder)
	local base = ORIGIN + Vector3.new(-42, 0, 0)
	local swatches = {
		{ "Concrete", Enum.Material.Concrete, PALETTE.concrete },
		{ "Slate", Enum.Material.Slate, Color3.fromRGB(110, 112, 116) },
		{ "Rock", Enum.Material.Rock, PALETTE.rock },
		{ "Sandstone", Enum.Material.Sandstone, Color3.fromRGB(198, 150, 108) },
		{ "Sand", Enum.Material.Sand, PALETTE.sand },
		{ "Grass", Enum.Material.Grass, PALETTE.grass },
		{ "Ground", Enum.Material.Ground, Color3.fromRGB(128, 104, 80) },
		{ "Wood", Enum.Material.Wood, PALETTE.wood },
		{ "WoodPlanks", Enum.Material.WoodPlanks, Color3.fromRGB(160, 120, 84) },
		{ "Brick", Enum.Material.Brick, Color3.fromRGB(162, 92, 70) },
		{ "Metal", Enum.Material.Metal, PALETTE.metal },
		{ "DiamondPlate", Enum.Material.DiamondPlate, Color3.fromRGB(150, 154, 160) },
		{ "CorrodedMetal", Enum.Material.CorrodedMetal, PALETTE.rust },
		{ "Asphalt", Enum.Material.Asphalt, Color3.fromRGB(70, 72, 76) },
		{ "Pavement", Enum.Material.Pavement, Color3.fromRGB(140, 138, 132) },
		{ "Fabric", Enum.Material.Fabric, PALETTE.accentOrange },
		{ "Plastic", Enum.Material.Plastic, PALETTE.accentTeal },
		{ "Snow", Enum.Material.Snow, Color3.fromRGB(236, 240, 245) },
		{ "Ice", Enum.Material.Ice, Color3.fromRGB(170, 206, 230) },
		{ "Neon", Enum.Material.Neon, PALETTE.neon },
	}

	local perRow = 10
	local spacing = 6
	makePart(
		folder,
		"BoardPlinth",
		Vector3.new(perRow * spacing + 2, 1, 2 * spacing + 4),
		CFrame.new(base + Vector3.new(0, 0.5, 0)),
		PALETTE.plinth
	)
	for i, swatch in swatches do
		local name, material, color = swatch[1], swatch[2], swatch[3]
		local column = (i - 1) % perRow
		local row = (i - 1) // perRow
		local x = (column - (perRow - 1) / 2) * spacing
		local z = (row - 0.5) * spacing * 1.4
		makePart(folder, name, Vector3.new(4, 4, 4), CFrame.new(base + Vector3.new(x, 3, z)), color, material)
		makeLabel(folder, name, base + Vector3.new(x, 6.2, z), 45)
	end
	makeLabel(folder, "MATERIAL BOARD", base + Vector3.new(0, 11, 0))
end

-- A small building to judge interior light.
local function buildShelter(folder: Folder)
	local base = ORIGIN + Vector3.new(42, 0, -4)
	local wallColor = PALETTE.concrete
	local w, d, h, t = 24, 18, 12, 1

	makePart(
		folder,
		"ShelterFloor",
		Vector3.new(w, 0.6, d),
		CFrame.new(base + Vector3.new(0, 0.3, 0)),
		Color3.fromRGB(120, 116, 110),
		Enum.Material.Concrete
	)
	-- Back wall (toward -Z) with a window slot.
	makePart(
		folder,
		"WallBackLeft",
		Vector3.new(9, h, t),
		CFrame.new(base + Vector3.new(-7.5, h / 2, -d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallBackRight",
		Vector3.new(9, h, t),
		CFrame.new(base + Vector3.new(7.5, h / 2, -d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallBackLow",
		Vector3.new(6, 5, t),
		CFrame.new(base + Vector3.new(0, 2.5, -d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallBackHigh",
		Vector3.new(6, 3, t),
		CFrame.new(base + Vector3.new(0, h - 1.5, -d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	-- Side walls.
	makePart(
		folder,
		"WallLeft",
		Vector3.new(t, h, d),
		CFrame.new(base + Vector3.new(-w / 2, h / 2, 0)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallRight",
		Vector3.new(t, h, d),
		CFrame.new(base + Vector3.new(w / 2, h / 2, 0)),
		wallColor,
		Enum.Material.Concrete
	)
	-- Front wall (toward spawn) with a door gap in the middle.
	makePart(
		folder,
		"WallFrontLeft",
		Vector3.new(9, h, t),
		CFrame.new(base + Vector3.new(-7.5, h / 2, d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallFrontRight",
		Vector3.new(9, h, t),
		CFrame.new(base + Vector3.new(7.5, h / 2, d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		folder,
		"WallFrontTop",
		Vector3.new(6, 3, t),
		CFrame.new(base + Vector3.new(0, h - 1.5, d / 2)),
		wallColor,
		Enum.Material.Concrete
	)
	-- Roof with an overhang, plus an orange trim stripe (readable accent color).
	makePart(
		folder,
		"Roof",
		Vector3.new(w + 6, 1, d + 6),
		CFrame.new(base + Vector3.new(0, h + 0.5, 0)),
		PALETTE.steelBlue,
		Enum.Material.Metal
	)
	makePart(
		folder,
		"Trim",
		Vector3.new(w + 0.4, 1, d + 0.4),
		CFrame.new(base + Vector3.new(0, h - 0.5, 0)),
		PALETTE.accentOrange,
		Enum.Material.SmoothPlastic
	)

	-- Warm interior lamp. Future-style lighting gives it real shadows.
	local lampFixture = makePart(
		folder,
		"Lamp",
		Vector3.new(2, 0.4, 2),
		CFrame.new(base + Vector3.new(0, h - 0.2, 0)),
		Color3.fromRGB(255, 220, 170),
		Enum.Material.Neon
	)
	lampFixture.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 196, 140)
	light.Brightness = 1.2
	light.Range = 20
	light.Shadows = true
	light.Parent = lampFixture

	makeLabel(folder, "SHELTER (interior light)", base + Vector3.new(0, h + 4, 0))
end

-- Cover props in front of the spheres.
local function buildProps(folder: Folder)
	local base = ORIGIN + Vector3.new(0, 0, 22)

	-- Shipping container.
	makePart(
		folder,
		"Container",
		Vector3.new(20, 8.5, 8),
		CFrame.new(base + Vector3.new(-18, 4.25, 0)),
		PALETTE.steelBlue,
		Enum.Material.CorrodedMetal
	)
	-- Crates.
	makePart(
		folder,
		"CrateA",
		Vector3.new(4, 4, 4),
		CFrame.new(base + Vector3.new(-4, 2, 2)),
		PALETTE.wood,
		Enum.Material.WoodPlanks
	)
	makePart(
		folder,
		"CrateB",
		Vector3.new(4, 4, 4),
		CFrame.new(base + Vector3.new(-4, 6, 2)) * CFrame.Angles(0, math.rad(20), 0),
		PALETTE.wood,
		Enum.Material.WoodPlanks
	)
	makePart(
		folder,
		"CrateC",
		Vector3.new(5, 3, 3),
		CFrame.new(base + Vector3.new(1, 1.5, 3)),
		Color3.fromRGB(96, 110, 76),
		Enum.Material.Fabric
	)

	-- Supply-crate style box: dark body, glowing strip. Neon is the only bloom source here.
	makePart(
		folder,
		"SupplyBox",
		Vector3.new(6, 3, 3.5),
		CFrame.new(base + Vector3.new(14, 1.5, 0)),
		Color3.fromRGB(46, 50, 58),
		Enum.Material.Metal
	)
	local strip = makePart(
		folder,
		"SupplyStrip",
		Vector3.new(6.2, 0.3, 3.7),
		CFrame.new(base + Vector3.new(14, 2.3, 0)),
		PALETTE.neon,
		Enum.Material.Neon
	)
	strip.CastShadow = false
	local glow = Instance.new("PointLight")
	glow.Color = PALETTE.neon
	glow.Brightness = 0.8
	glow.Range = 8
	glow.Parent = strip

	makeLabel(folder, "COVER + PROPS", base + Vector3.new(0, 12, 0))
end

-- Player-sized figure: about 5.5 studs tall, like an R15 character.
local function makeDummy(folder: Folder, name: string, position: Vector3, color: Color3)
	local model = Instance.new("Model")
	model.Name = name
	makePart(
		model,
		"Legs",
		Vector3.new(1.8, 2.6, 1),
		CFrame.new(position + Vector3.new(0, 1.3, 0)),
		Color3.fromRGB(52, 54, 60)
	)
	makePart(model, "Torso", Vector3.new(2.2, 2, 1.1), CFrame.new(position + Vector3.new(0, 3.6, 0)), color)
	local head =
		makeBall(model, "Head", 1.2, position + Vector3.new(0, 5.2, 0), Color3.fromRGB(214, 170, 140))
	head.Material = Enum.Material.SmoothPlastic
	model.Parent = folder
end

-- A line of dummies at growing distances, some in shade, one indoors.
local function buildDummies(folder: Folder)
	local start = ORIGIN + Vector3.new(0, 0, 40)
	-- Stand on this plate and look toward -Z; distances are measured from here.
	local plate = makePart(
		folder,
		"StandHere",
		Vector3.new(4, 0.2, 4),
		CFrame.new(start + Vector3.new(-8, 0.1, 0)),
		PALETTE.accentOrange
	)
	plate.CanCollide = false
	makeLabel(folder, "STAND HERE: dummies at 25-400 studs", start + Vector3.new(-8, 4, 0), 120)
	local distances = { 25, 50, 100, 200, 400 }
	local colors =
		{ PALETTE.dummyRed, PALETTE.dummyBlue, PALETTE.dummyYellow, PALETTE.dummyRed, PALETTE.dummyBlue }
	for i, distance in distances do
		local position = start + Vector3.new(-8, 0, -distance)
		makeDummy(folder, string.format("Dummy%dStuds", distance), position, colors[i])
		makeLabel(
			folder,
			string.format("%d studs (%d m)", distance, math.round(distance * 0.28)),
			position + Vector3.new(0, 8, 0),
			600
		)
	end

	-- One in the shelter's doorway shade, one inside, one behind the container.
	makeDummy(folder, "DummyDoorway", ORIGIN + Vector3.new(42, 0.6, 2), PALETTE.dummyBlue)
	makeDummy(folder, "DummyInside", ORIGIN + Vector3.new(36, 0.6, -6), PALETTE.dummyRed)
	makeDummy(folder, "DummyBehindCover", ORIGIN + Vector3.new(-18, 0, 15), PALETTE.dummyYellow)
end

-- Big rock pillars far away, to show the haze layering into the distance.
local function buildDistantCliffs(folder: Folder)
	local cliffs = {
		{ Vector3.new(-160, 0, -380), Vector3.new(80, 120, 70), 12 },
		{ Vector3.new(120, 0, -520), Vector3.new(120, 180, 90), -18 },
		{ Vector3.new(-60, 0, -820), Vector3.new(220, 260, 120), 6 },
		{ Vector3.new(300, 0, -1200), Vector3.new(300, 340, 160), -10 },
		{ Vector3.new(-420, 0, -1600), Vector3.new(400, 420, 200), 20 },
	}
	for i, cliff in cliffs do
		local position, size, yaw = cliff[1], cliff[2], cliff[3]
		-- Sunk 40 studs into the ground so there's no visible gap below.
		local cframe = CFrame.new(position + Vector3.new(0, size.Y / 2 - 40, 0))
			* CFrame.Angles(0, math.rad(yaw), 0)
		local color = if i % 2 == 0 then PALETTE.rock else PALETTE.rockDark
		makePart(folder, "Cliff" .. i, size, cframe, color, Enum.Material.Rock)
	end
end

function Lookdev.build()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	buildSpheres(folder)
	buildMaterialBoard(folder)
	buildShelter(folder)
	buildProps(folder)
	buildDummies(folder)
	buildDistantCliffs(folder)

	makeLabel(folder, "LOOKDEV AREA  |  ] lighting preset   [ quality", ORIGIN + Vector3.new(0, 16, 30), 200)

	folder.Parent = Workspace
end

return Lookdev
