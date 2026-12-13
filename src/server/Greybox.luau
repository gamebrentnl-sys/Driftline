--[[
	Greybox

	Builds a simple movement test course when the game starts, so you can feel
	the controller in Studio without building anything by hand. Everything goes
	into a "DriftlineGreybox" folder in Workspace and is rebuilt on every Play,
	so edits here show up the next time you press Play.

	Layout (you spawn at the origin facing the lanes, which run toward +Z):
	  Lane A  (x =   0) Runway with 10-stud stripes and distance markers: sprint and flat slides.
	  Lane B  (x =  40) Hills of 10° to 40°, plus a 50° one past the walkable limit.
	  Lane C  (x = -40) Walls from 3 to 24 studs high: mantle and wall-climb cap (~21).
	  Lane D  (x = -85) Gap jumps of 10 to 35 studs: slide-jump distance.
	  Lane E  (x =  95) Stepped tower and a long 15° slope: long downhill slides.
]]

local Workspace = game:GetService("Workspace")

local Greybox = {}

local FOLDER_NAME = "DriftlineGreybox"

local COLORS = {
	ground = Color3.fromRGB(120, 124, 130),
	stripeA = Color3.fromRGB(150, 155, 162),
	stripeB = Color3.fromRGB(95, 99, 105),
	hill = Color3.fromRGB(196, 140, 72),
	wall = Color3.fromRGB(86, 120, 178),
	gap = Color3.fromRGB(110, 160, 100),
	tower = Color3.fromRGB(160, 100, 170),
	spawn = Color3.fromRGB(240, 240, 240),
}

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Floating text label anchored at a world position.
local function makeLabel(parent: Instance, text: string, position: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "Label"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = parent

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(220, 40)
	billboard.MaxDistance = 120 -- short, so the lobby labels never show from the firing range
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

--[[
	A sloped slab whose top surface runs from (x, y0, z0) to (x, y1, z1).
	Rotation is only around the X axis, so the slope runs along Z.
]]
local function makeSlope(
	parent: Instance,
	name: string,
	x: number,
	width: number,
	z0: number,
	y0: number,
	z1: number,
	y1: number,
	color: Color3
)
	local thickness = 2
	local startPoint = Vector3.new(x, y0, z0)
	local endPoint = Vector3.new(x, y1, z1)
	local length = (endPoint - startPoint).Magnitude
	local mid = (startPoint + endPoint) / 2
	-- lookAt points the part's -Z toward the end point; its up vector is the slope normal.
	local cframe = CFrame.lookAt(mid, endPoint) * CFrame.new(0, -thickness / 2, 0)
	makePart(parent, name, Vector3.new(width, thickness, length + 0.5), cframe, color)
end

local function buildGround(folder: Folder)
	-- Reuse the template Baseplate if the place has one, otherwise add ground.
	if not Workspace:FindFirstChild("Baseplate") then
		makePart(folder, "Ground", Vector3.new(700, 2, 700), CFrame.new(0, -1, 150), COLORS.ground)
	end

	-- Only our spawn should be used while testing.
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant.Enabled = false
		end
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "DriftlineSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, 0), Vector3.new(0, 0.5, 10))
	spawn.Color = COLORS.spawn
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Duration = 0
	spawn.Parent = folder
end

-- Lane A: flat runway with alternating 10-stud stripes.
local function buildRunway(folder: Folder)
	local x = 0
	for i = 0, 19 do
		local z = 15 + i * 10
		local color = if i % 2 == 0 then COLORS.stripeA else COLORS.stripeB
		makePart(folder, "RunwayStripe", Vector3.new(16, 0.2, 10), CFrame.new(x, 0.1, z), color)
		if i % 2 == 0 then
			makeLabel(folder, string.format("%d studs", i * 10), Vector3.new(x - 10, 2, z - 5))
		end
	end
	makeLabel(folder, "RUNWAY: sprint + slide", Vector3.new(x, 8, 12))
end

-- Lane B: symmetrical hills (up, flat top, down) of increasing steepness.
local function buildHills(folder: Folder)
	local x = 40
	local width = 18
	local z = 15
	local hills = {
		{ angle = 10, height = 8 },
		{ angle = 20, height = 12 },
		{ angle = 30, height = 14 },
		{ angle = 40, height = 14 },
		{ angle = 50, height = 12 }, -- steeper than the 45.6° walkable limit
	}
	for _, hill in hills do
		local run = hill.height / math.tan(math.rad(hill.angle))
		local topLength = 10
		local upStart = z
		local topStart = upStart + run
		local downStart = topStart + topLength
		local downEnd = downStart + run

		makeSlope(folder, "HillUp", x, width, upStart, 0, topStart, hill.height, COLORS.hill)
		makePart(
			folder,
			"HillTop",
			Vector3.new(width, hill.height, topLength),
			CFrame.new(x, hill.height / 2, topStart + topLength / 2),
			COLORS.hill
		)
		makeSlope(folder, "HillDown", x, width, downStart, hill.height, downEnd, 0, COLORS.hill)
		makeLabel(
			folder,
			string.format("%d° hill%s", hill.angle, if hill.angle > 45 then " (too steep to walk)" else ""),
			Vector3.new(x, hill.height + 6, topStart + topLength / 2)
		)
		z = downEnd + 25
	end
	makeLabel(folder, "HILLS: slide downhill", Vector3.new(x, 8, 8))
end

-- Lane C: walls of increasing height, thick enough to stand on top.
local function buildWalls(folder: Folder)
	local x = -40
	local heights = { 3, 5, 8, 12, 16, 20, 24 }
	for i, height in heights do
		local z = 25 + (i - 1) * 30
		makePart(folder, "MantleWall", Vector3.new(14, height, 8), CFrame.new(x, height / 2, z), COLORS.wall)
		local note = if height > 21 then " (over cap)" else ""
		makeLabel(folder, string.format("%d studs%s", height, note), Vector3.new(x, height + 4, z))
	end
	makeLabel(folder, "WALLS: mantle + climb", Vector3.new(x, 8, 8))
end

-- Lane D: raised platforms separated by growing gaps, with a run-up.
local function buildGaps(folder: Folder)
	local x = -85
	local height = 6
	local platformLength = 24
	local gaps = { 10, 15, 20, 25, 30, 35 }

	-- Ramp up to the first platform so you can arrive at speed.
	makeSlope(folder, "GapRamp", x, 14, 10, 0, 30, height, COLORS.gap)
	local z = 30
	makePart(
		folder,
		"GapPlatform",
		Vector3.new(14, height, platformLength),
		CFrame.new(x, height / 2, z + platformLength / 2),
		COLORS.gap
	)
	z += platformLength
	for _, gap in gaps do
		makeLabel(folder, string.format("%d stud gap", gap), Vector3.new(x, height + 5, z + gap / 2))
		z += gap
		makePart(
			folder,
			"GapPlatform",
			Vector3.new(14, height, platformLength),
			CFrame.new(x, height / 2, z + platformLength / 2),
			COLORS.gap
		)
		z += platformLength
	end
	makeLabel(folder, "GAPS: slide-jump", Vector3.new(x, 8, 8))
end

-- Lane F: two tall parallel walls to practise wall bounces between them.
local function buildBounceAlley(folder: Folder)
	local gap = 12
	local x = -130
	for _, side in { -1, 1 } do
		makePart(
			folder,
			"BounceWall",
			Vector3.new(2, 30, 60),
			CFrame.new(x + side * (gap / 2 + 1), 15, 50),
			COLORS.wall
		)
	end
	makeLabel(folder, "BOUNCE ALLEY: jump as you touch a wall", Vector3.new(x, 8, 12))
end

-- Lane E: a stepped tower you mantle up, then a long 15° slope back down.
local function buildTower(folder: Folder)
	local x = 95
	local width = 20
	local steps = { 10, 20, 30, 40 }
	local stepDepth = 10
	local z = 20
	for _, height in steps do
		makePart(
			folder,
			"TowerStep",
			Vector3.new(width, height, stepDepth),
			CFrame.new(x, height / 2, z + stepDepth / 2),
			COLORS.tower
		)
		z += stepDepth
	end
	local topHeight = steps[#steps]
	local run = topHeight / math.tan(math.rad(15))
	makeSlope(folder, "LongSlope", x, width, z, topHeight, z + run, 0, COLORS.tower)
	makeLabel(folder, "TOWER: climb, then slide the 15° slope", Vector3.new(x, 8, 8))
end

function Greybox.build()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	buildGround(folder)
	buildRunway(folder)
	buildHills(folder)
	buildWalls(folder)
	buildGaps(folder)
	buildTower(folder)
	buildBounceAlley(folder)

	folder.Parent = Workspace
end

return Greybox
