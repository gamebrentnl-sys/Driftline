--[[
	Pois

	The points of interest in the first map slice. All names and themes are
	our own. Each builder gets the POI's center as a CFrame on its flat pad.

	  Saltworks    Industrial salt plant on a flat basin. Big hall, office,
	               warehouse, silos, evaporation pools and a tall smokestack
	               (the slice's main landmark). Mixed close and mid range.
	  Hollow Rest  Small village around a plaza: seven houses (some with two
	               floors and roof access), low walls and a water tower.
	               Mostly close range, rooftop fights.
	  Relay Post   Small site on a hilltop between the two: a radio mast you
	               can see from anywhere, a bunker and a few containers.
	               Long sightlines down to both POIs.
]]

local Kit = require(script.Parent.Kit)

local Pois = {}

local COLORS = {
	concrete = Color3.fromRGB(176, 168, 152),
	concreteDark = Color3.fromRGB(138, 132, 122),
	salt = Color3.fromRGB(236, 234, 226),
	steel = Color3.fromRGB(168, 172, 178),
	steelBlue = Color3.fromRGB(64, 98, 132),
	rust = Color3.fromRGB(150, 82, 52),
	orange = Color3.fromRGB(236, 120, 40),
	red = Color3.fromRGB(196, 54, 44),
	teal = Color3.fromRGB(40, 150, 160),
	stuccoA = Color3.fromRGB(214, 196, 170),
	stuccoB = Color3.fromRGB(196, 168, 146),
	stuccoC = Color3.fromRGB(182, 190, 172),
	stuccoD = Color3.fromRGB(210, 182, 140),
	wood = Color3.fromRGB(146, 104, 70),
}

local function label(parent: Instance, text: string, position: Vector3, maxDistance: number)
	local anchor =
		Kit.newPart(parent, "Label", Vector3.new(0.2, 0.2, 0.2), CFrame.new(position), Color3.new(1, 1, 1))
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CastShadow = false

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 44)
	billboard.MaxDistance = maxDistance
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor

	local text_ = Instance.new("TextLabel")
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.Text = text
	text_.TextColor3 = Color3.new(1, 1, 1)
	text_.TextStrokeTransparency = 0.3
	text_.Font = Enum.Font.GothamBlack
	text_.TextScaled = true
	text_.Parent = billboard
end
Pois.label = label

-- Helper: CFrame at local (x, z) on the pad, facing a yaw in degrees.
local function at(center: CFrame, x: number, z: number, yaw: number?): CFrame
	return center * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- Banded chimney: alternating red and white bands near the top read from far away.
local function smokestack(parent: Instance, base: Vector3, height: number)
	Kit.cylinder(parent, "Smokestack", base, 5, height, COLORS.concreteDark, Enum.Material.Concrete)
	for i = 0, 2 do
		local y = height - 30 + i * 10
		local color = if i % 2 == 0 then COLORS.red else COLORS.salt
		Kit.cylinder(
			parent,
			"StackBand",
			base + Vector3.new(0, y, 0),
			5.3,
			5,
			color,
			Enum.Material.SmoothPlastic
		)
	end
end

function Pois.saltworks(parent: Instance, center: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "Saltworks"

	Kit.building(folder, at(center, 0, 0), {
		name = "ProcessingHall",
		width = 60,
		depth = 36,
		floors = 2,
		wallColor = COLORS.concrete,
		trimColor = COLORS.orange,
		roofColor = COLORS.steelBlue,
		doors = { "front", "back", "right" },
	})
	Kit.building(folder, at(center, -72, 44, 90), {
		name = "Office",
		width = 24,
		depth = 24,
		floors = 2,
		wallColor = COLORS.stuccoA,
		trimColor = COLORS.teal,
		doors = { "front", "back" },
	})
	Kit.building(folder, at(center, 74, 52, 180), {
		name = "Warehouse",
		width = 44,
		depth = 28,
		floors = 1,
		wallColor = COLORS.steel,
		wallMaterial = Enum.Material.Metal,
		trimColor = COLORS.orange,
		doors = { "front", "back", "right" },
	})

	-- Silos with a pipe rack running to the hall: cover and a raised walkway.
	local pos = center.Position
	for i = 0, 2 do
		local siloPos = (center * CFrame.new(64 + i * 20, 0, -46)).Position
		Kit.cylinder(folder, "Silo", siloPos, 8, 40, COLORS.salt, Enum.Material.Metal)
		Kit.cylinder(folder, "SiloBand", siloPos + Vector3.new(0, 30, 0), 8.3, 2, COLORS.orange)
	end
	local rackStart = (center * CFrame.new(30, 14, -24)).Position
	local rackEnd = (center * CFrame.new(64, 14, -46)).Position
	Kit.ramp(folder, "PipeRack", rackStart, rackEnd, 3, COLORS.rust, Enum.Material.CorrodedMetal)
	for t = 0.15, 0.95, 0.4 do
		local p = rackStart:Lerp(rackEnd, t)
		Kit.newPart(
			folder,
			"RackLeg",
			Vector3.new(1, p.Y - pos.Y, 1),
			CFrame.new(p.X, pos.Y + (p.Y - pos.Y) / 2 - 0.5, p.Z),
			COLORS.rust,
			Enum.Material.CorrodedMetal
		)
	end

	smokestack(folder, (center * CFrame.new(-34, 0, -72)).Position, 140)

	-- Evaporation pools: bright white salt beds with low rims (crouch cover).
	for _, offset in
		{ Vector2.new(-90, -100), Vector2.new(-138, -100), Vector2.new(-90, -60), Vector2.new(-138, -60) }
	do
		local poolCenter = center * CFrame.new(offset.X, 0, offset.Y)
		Kit.newPart(
			folder,
			"SaltBed",
			Vector3.new(40, 0.6, 32),
			poolCenter * CFrame.new(0, 0.1, 0),
			COLORS.salt,
			Enum.Material.Sand
		)
		Kit.lowWall(folder, poolCenter * CFrame.new(0, 0, -16), 40, 2.5, COLORS.concreteDark)
		Kit.lowWall(folder, poolCenter * CFrame.new(0, 0, 16), 40, 2.5, COLORS.concreteDark)
		Kit.lowWall(
			folder,
			poolCenter * CFrame.new(-20, 0, 0) * CFrame.Angles(0, math.rad(90), 0),
			32,
			2.5,
			COLORS.concreteDark
		)
		Kit.lowWall(
			folder,
			poolCenter * CFrame.new(20, 0, 0) * CFrame.Angles(0, math.rad(90), 0),
			32,
			2.5,
			COLORS.concreteDark
		)
	end

	-- Yard clutter: containers and crates, spaced for cover every ~15-25 m.
	Kit.container(folder, at(center, 22, 40, 15), COLORS.steelBlue)
	Kit.container(folder, at(center, 22, 40, 15) * CFrame.new(0, 8.5, 0), COLORS.rust)
	Kit.container(folder, at(center, -20, 58, -10), COLORS.teal)
	Kit.container(folder, at(center, 0, -46, 90), COLORS.orange)
	Kit.container(folder, at(center, 120, 0, 80), COLORS.steelBlue)
	Kit.container(folder, at(center, -40, -30, 30), COLORS.rust)
	Kit.crate(folder, at(center, 34, -2, 10))
	Kit.crate(folder, at(center, 38, 4, -20))
	Kit.crate(folder, at(center, -36, 22, 5), 5)
	Kit.crate(folder, at(center, 48, 70, 30))
	Kit.crate(folder, at(center, -100, 10, 0), 5)

	-- Perimeter: broken low walls, not a full fence, so there are many ways in.
	Kit.lowWall(folder, at(center, 0, 110), 50)
	Kit.lowWall(folder, at(center, 110, 100, 45), 40)
	Kit.lowWall(folder, at(center, 140, -20, 90), 50)
	Kit.lowWall(folder, at(center, -160, 20, 90), 40)

	label(folder, "SALTWORKS", center.Position + Vector3.new(0, 70, 0), 3000)
	folder.Parent = parent
end

function Pois.hollowRest(parent: Instance, center: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "HollowRest"

	-- Plaza.
	Kit.newPart(
		folder,
		"Plaza",
		Vector3.new(56, 1, 56),
		center * CFrame.new(0, -0.3, 0),
		Color3.fromRGB(150, 146, 138),
		Enum.Material.Pavement
	)
	Kit.cylinder(folder, "Fountain", center.Position, 6, 3, COLORS.concreteDark, Enum.Material.Concrete)

	-- Houses in a ring, fronts facing the plaza.
	local houses = {
		{ angle = 0, w = 22, d = 24, floors = 2, color = COLORS.stuccoA, trim = COLORS.teal },
		{ angle = 50, w = 20, d = 22, floors = 1, color = COLORS.stuccoB, trim = COLORS.orange },
		{ angle = 100, w = 24, d = 24, floors = 2, color = COLORS.stuccoC, trim = COLORS.red },
		{ angle = 155, w = 20, d = 22, floors = 1, color = COLORS.stuccoD, trim = COLORS.teal },
		{ angle = 205, w = 22, d = 24, floors = 2, color = COLORS.stuccoB, trim = COLORS.orange },
		{ angle = 260, w = 20, d = 22, floors = 1, color = COLORS.stuccoA, trim = COLORS.red },
		{ angle = 310, w = 24, d = 26, floors = 2, color = COLORS.stuccoC, trim = COLORS.orange },
	}
	for i, house in houses do
		local radius = 62
		local a = math.rad(house.angle)
		local position = (center * CFrame.new(math.sin(a) * radius, 0, math.cos(a) * radius)).Position
		-- lookAt points -Z (the front door) at the plaza.
		local base = CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
		Kit.building(folder, base, {
			name = "House" .. i,
			width = house.w,
			depth = house.d,
			floors = house.floors,
			wallColor = house.color,
			trimColor = house.trim,
			roofColor = COLORS.rust,
			doors = { "front", "back" },
		})
	end

	-- Low walls and crates around the plaza for mid-plaza cover.
	Kit.lowWall(folder, at(center, -14, 18, 0), 12)
	Kit.lowWall(folder, at(center, 16, -14, 90), 12)
	Kit.crate(folder, at(center, 20, 20, 25))
	Kit.crate(folder, at(center, -22, -18, 10))
	Kit.crate(folder, at(center, -20, -22, 40))

	-- Water tower: second landmark, and a sniper perch reachable by climbing.
	local towerBase = center * CFrame.new(0, 0, -96)
	for _, leg in { Vector2.new(-5, -5), Vector2.new(5, -5), Vector2.new(-5, 5), Vector2.new(5, 5) } do
		Kit.newPart(
			folder,
			"TowerLeg",
			Vector3.new(1.2, 30, 1.2),
			towerBase * CFrame.new(leg.X, 15, leg.Y),
			COLORS.wood,
			Enum.Material.Wood
		)
	end
	Kit.newPart(
		folder,
		"TowerDeck",
		Vector3.new(14, 1, 14),
		towerBase * CFrame.new(0, 30, 0),
		COLORS.wood,
		Enum.Material.WoodPlanks
	)
	Kit.cylinder(
		folder,
		"TowerTank",
		(towerBase * CFrame.new(0, 30.5, 0)).Position,
		5.5,
		12,
		COLORS.steel,
		Enum.Material.Metal
	)

	label(folder, "HOLLOW REST", center.Position + Vector3.new(0, 60, 0), 3000)
	folder.Parent = parent
end

function Pois.relayPost(parent: Instance, center: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "RelayPost"

	-- Lattice mast: four legs with cross braces, red beacon on top.
	local mastBase = center * CFrame.new(12, 0, -12)
	local height = 160
	local half = 4
	for _, leg in
		{
			Vector2.new(-half, -half),
			Vector2.new(half, -half),
			Vector2.new(-half, half),
			Vector2.new(half, half),
		}
	do
		Kit.newPart(
			folder,
			"MastLeg",
			Vector3.new(1, height, 1),
			mastBase * CFrame.new(leg.X, height / 2, leg.Y),
			COLORS.steel,
			Enum.Material.Metal
		)
	end
	for y = 16, height - 8, 16 do
		Kit.newPart(
			folder,
			"MastBrace",
			Vector3.new(half * 2, 0.6, 0.6),
			mastBase * CFrame.new(0, y, -half),
			COLORS.red,
			Enum.Material.Metal
		)
		Kit.newPart(
			folder,
			"MastBrace",
			Vector3.new(half * 2, 0.6, 0.6),
			mastBase * CFrame.new(0, y, half),
			COLORS.red,
			Enum.Material.Metal
		)
		Kit.newPart(
			folder,
			"MastBrace",
			Vector3.new(0.6, 0.6, half * 2),
			mastBase * CFrame.new(-half, y, 0),
			COLORS.red,
			Enum.Material.Metal
		)
		Kit.newPart(
			folder,
			"MastBrace",
			Vector3.new(0.6, 0.6, half * 2),
			mastBase * CFrame.new(half, y, 0),
			COLORS.red,
			Enum.Material.Metal
		)
	end
	local beacon = Kit.newPart(
		folder,
		"Beacon",
		Vector3.new(3, 3, 3),
		mastBase * CFrame.new(0, height + 1.5, 0),
		COLORS.red,
		Enum.Material.Neon
	)
	beacon.CastShadow = false

	Kit.building(folder, at(center, -18, 10, 180), {
		name = "Bunker",
		width = 22,
		depth = 22,
		floors = 1,
		wallColor = COLORS.concreteDark,
		trimColor = COLORS.orange,
		doors = { "front", "right" },
		windows = true,
	})
	Kit.container(folder, at(center, 26, 22, 70), COLORS.teal)
	Kit.container(folder, at(center, -6, -30, 10), COLORS.rust)
	Kit.lowWall(folder, at(center, 34, -6, 90), 14)
	Kit.lowWall(folder, at(center, -30, -14, 30), 12)

	label(folder, "RELAY POST", center.Position + Vector3.new(0, 40, 0), 3000)
	folder.Parent = parent
end

return Pois
