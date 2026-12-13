--[[
	Arena

	A greybox battle royale test map, built by code when the server starts, far
	away from the movement course (which doubles as the lobby). It is only meant
	to test the match loop: a big ground plane, rolling hills, a handful of
	named areas made of blocks to land on, and scattered rocks.

	Everything goes into the model Workspace.DriftlineArena. Set MatchConfig.Map.BuildGreybox
	to false once a real map exists.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local RunService = game:GetService("RunService")
local World = require(script.Parent.Parent.World)
local Validator = require(script.Parent.Parent.World.Validator)

local Arena = {}

local FOLDER_NAME = "DriftlineArena"
local GROUND_TILES = 3 -- per side; a single part can be at most 2048 studs long
local GROUND_THICKNESS = 8

-- Our own area names (placeholders until the real map exists).
local AREAS = {
	{ name = "Saltworks", position = Vector2.new(-0.55, -0.5), color = Color3.fromRGB(196, 186, 160) },
	{ name = "Relay Ridge", position = Vector2.new(0.5, -0.6), color = Color3.fromRGB(120, 140, 170) },
	{ name = "Glasshouse", position = Vector2.new(0.05, -0.1), color = Color3.fromRGB(150, 190, 180) },
	{ name = "Cinder Yard", position = Vector2.new(-0.6, 0.35), color = Color3.fromRGB(150, 110, 95) },
	{ name = "Tidewall", position = Vector2.new(0.6, 0.45), color = Color3.fromRGB(110, 150, 120) },
	{ name = "Old Observatory", position = Vector2.new(-0.05, 0.65), color = Color3.fromRGB(170, 150, 185) },
	{ name = "Pumpline", position = Vector2.new(0.2, 0.2), color = Color3.fromRGB(180, 160, 110) },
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

-- Small wayfinding signs at the foot of an area's landmark, one on each side,
-- instead of giant floating names. The HUD minimap and the "entering" banner
-- find areas through the DriftlinePoi attributes set in buildArea.
local SIGN_SIZE = Vector3.new(12, 3, 0.4)
local SIGN_HEIGHT = 9

local function makeSigns(parent: Instance, text: string, base: Vector3, towerWidth: number)
	for side = 0, 3 do
		local yaw = CFrame.Angles(0, side * math.pi / 2, 0)
		local cframe = CFrame.new(base + Vector3.new(0, SIGN_HEIGHT, 0))
			* yaw
			* CFrame.new(0, 0, -(towerWidth / 2 + SIGN_SIZE.Z / 2))
		local sign = makePart(parent, "Sign", SIGN_SIZE, cframe, Color3.fromRGB(37, 45, 57))
		sign.CanCollide = false
		sign.CanQuery = false
		sign.CanTouch = false
		sign.CastShadow = false
		sign:SetAttribute("DriftlineMinimapIgnore", true)

		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.4
		gui.MaxDistance = 450
		gui.Parent = sign

		local stripe = Instance.new("Frame")
		stripe.BorderSizePixel = 0
		stripe.BackgroundColor3 = Color3.fromRGB(217, 136, 54)
		stripe.Size = UDim2.new(0, 14, 1, 0)
		stripe.Parent = gui

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(34, 0)
		label.Size = UDim2.new(1, -44, 1, 0)
		label.Text = string.upper(text)
		label.TextColor3 = Color3.fromRGB(216, 233, 255)
		label.TextScaled = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.FontFace = Font.new(Font.fromEnum(Enum.Font.TitilliumWeb).Family, Enum.FontWeight.Bold)
		label.Parent = gui
		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0.18, 0)
		padding.PaddingBottom = UDim.new(0.18, 0)
		padding.Parent = label
	end
end

local function buildGround(folder: Instance, center: Vector3, size: number)
	local tile = size / GROUND_TILES
	for i = 0, GROUND_TILES - 1 do
		for j = 0, GROUND_TILES - 1 do
			local x = center.X - size / 2 + tile * (i + 0.5)
			local z = center.Z - size / 2 + tile * (j + 0.5)
			local shade = if (i + j) % 2 == 0 then 0 else 6
			makePart(
				folder,
				"Ground",
				Vector3.new(tile, GROUND_THICKNESS, tile),
				CFrame.new(x, center.Y - GROUND_THICKNESS / 2, z),
				Color3.fromRGB(104 + shade, 122 + shade, 92 + shade)
			)
		end
	end
end

-- Low, wide hills made of two wedges around a flat top.
local function buildHill(
	folder: Instance,
	rng: Random,
	position: Vector3,
	width: number,
	height: number,
	length: number
)
	local color = Color3.fromRGB(118, 132, 98)
	local slope = height * 2.5
	local cframe = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local topCFrame = cframe * CFrame.new(0, height / 2, 0)
	makePart(folder, "HillTop", Vector3.new(width, height, length), topCFrame, color)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "HillSlope"
		wedge.Anchored = true
		wedge.Size = Vector3.new(width, height, slope)
		wedge.CFrame = cframe
			* CFrame.new(0, height / 2, side * (length / 2 + slope / 2))
			* CFrame.Angles(0, if side == 1 then math.pi else 0, 0)
		wedge.Color = color
		wedge.Material = Enum.Material.SmoothPlastic
		wedge.Parent = folder
	end
end

-- A cluster of blocky buildings with flat roofs to land on. Areas that have
-- an authored location (World/) build that instead; the random numbers are
-- still drawn so every other area, hill and rock stays exactly where it was.
local function buildArea(
	folder: Instance,
	detailFolder: Instance,
	rng: Random,
	origin: Vector3,
	name: string,
	color: Color3
)
	local areaFolder = Instance.new("Folder")
	areaFolder.Name = name
	-- Read by the client HUD (minimap labels, "entering" banner).
	areaFolder:SetAttribute("DriftlinePoi", name)
	areaFolder:SetAttribute("DriftlinePoiPosition", origin)
	areaFolder.Parent = folder
	local location = World.get(name)
	local count = rng:NextInteger(7, 11)
	for _ = 1, count do
		local offset = Vector3.new(rng:NextNumber(-130, 130), 0, rng:NextNumber(-130, 130))
		local size = Vector3.new(rng:NextNumber(30, 70), rng:NextNumber(18, 60), rng:NextNumber(30, 70))
		local yaw = CFrame.Angles(0, math.rad(rng:NextInteger(0, 3) * 90), 0)
		if not location then
			local cframe = CFrame.new(origin + offset + Vector3.new(0, size.Y / 2, 0)) * yaw
			makePart(areaFolder, "Building", size, cframe, color)
		end
	end
	-- One tall landmark per area, easy to spot from the ship.
	local towerHeight = rng:NextNumber(90, 140)
	if location then
		local started = os.clock()
		-- Authored locations carry their own signage and landmark lettering.
		location.build(areaFolder, detailFolder, CFrame.new(origin))
		print(string.format("[World] %s built in %.2f s", name, os.clock() - started))
		if RunService:IsStudio() and location.probes then
			local detailModel = detailFolder:FindFirstChild(location.Name)
			local roots = { areaFolder }
			if detailModel then
				table.insert(roots, detailModel)
			end
			task.defer(Validator.run, name, CFrame.new(origin), location.probes, roots)
		end
		return
	end
	makePart(
		areaFolder,
		"Landmark",
		Vector3.new(16, towerHeight, 16),
		CFrame.new(origin + Vector3.new(0, towerHeight / 2, 0)),
		color:Lerp(Color3.new(1, 1, 1), 0.3)
	)
	makeSigns(areaFolder, name, origin, 16)
end

-- True if a point is inside an authored location's clear radius.
local function nearAuthored(
	authored: { { origin: Vector3, radius: number } },
	point: Vector3,
	extra: number
): boolean
	for _, info in authored do
		local flat = Vector3.new(point.X - info.origin.X, 0, point.Z - info.origin.Z)
		if flat.Magnitude < info.radius + extra then
			return true
		end
	end
	return false
end

function Arena.build(): Model
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	-- A persistent model streams to every client in full, so the ground is visible
	-- from the drop ship far above (normal streaming only loads what is near you).
	local folder = Instance.new("Model")
	folder.Name = FOLDER_NAME
	folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local map = MatchConfig.Map
	local center = map.Center
	local size = MatchConfig.studs(map.SizeMeters)
	local half = size / 2
	local rng = Random.new(1207)

	-- Detail of authored locations streams normally (only near you).
	local existingDetail = Workspace:FindFirstChild(World.DetailModelName)
	if existingDetail then
		existingDetail:Destroy()
	end
	local detailFolder = Instance.new("Model")
	detailFolder.Name = World.DetailModelName

	buildGround(folder, center, size)

	local authored = {}
	for _, area in AREAS do
		local origin = center + Vector3.new(area.position.X * half, 0, area.position.Y * half)
		local location = World.get(area.name)
		if location then
			table.insert(authored, { origin = origin, radius = location.Radius })
		end
	end

	for _, area in AREAS do
		local origin = center + Vector3.new(area.position.X * half, 0, area.position.Y * half)
		buildArea(folder, detailFolder, rng, origin, area.name, area.color)
	end

	for _ = 1, 28 do
		local x = rng:NextNumber(-half, half) * 0.9
		local z = rng:NextNumber(-half, half) * 0.9
		local width, height, length = rng:NextNumber(80, 220), rng:NextNumber(10, 40), rng:NextNumber(40, 160)
		local position = center + Vector3.new(x, 0, z)
		if nearAuthored(authored, position, math.max(width, length) / 2 + height * 2.5) then
			-- Still draw the hill's yaw so the sequence doesn't shift.
			rng:NextNumber(0, math.pi * 2)
		else
			buildHill(folder, rng, position, width, height, length)
		end
	end

	for _ = 1, 160 do
		local position = center + Vector3.new(rng:NextNumber(-half, half), 0, rng:NextNumber(-half, half))
		local rockSize = Vector3.new(rng:NextNumber(6, 20), rng:NextNumber(4, 14), rng:NextNumber(6, 20))
		local yaw = rng:NextNumber(0, math.pi)
		if not nearAuthored(authored, position, 10) then
			makePart(
				folder,
				"Rock",
				rockSize,
				CFrame.new(position + Vector3.new(0, rockSize.Y / 2 - 1, 0)) * CFrame.Angles(0, yaw, 0),
				Color3.fromRGB(128, 126, 120)
			)
		end
	end

	folder.Parent = Workspace
	detailFolder.Parent = Workspace
	World.Backdrop.build(center, size)
	return folder
end

return Arena
