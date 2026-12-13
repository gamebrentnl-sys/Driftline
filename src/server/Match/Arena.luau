--[[
	Arena

	The battle royale map, built by code when the server starts, far away from
	the movement course (which doubles as the lobby).

	With MatchConfig.Map.UseTerrain (the default) the ground is smooth Terrain
	from the shared height function (Shared/Map/MapHeight), the 15 named
	locations come from Shared/Map/MapLayout, and bridges and canal walls come
	from Map/Network. Locations that have an authored module (World/) are built
	for real; the others are greybox block clusters until their packages land.
	With UseTerrain = false the old flat greybox path (ground tiles, random
	hills and rocks) is used, a quick way back.

	Everything goes into Workspace.DriftlineArena (persistent: silhouettes only)
	and Workspace.DriftlineWorldStructure / DriftlineWorldDetail (streamed).
	The attribute Workspace.DriftlineMapReady is false while building and true
	when done; the lobby countdown waits for it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
local RunService = game:GetService("RunService")
local World = require(script.Parent.Parent.World)
local Validator = require(script.Parent.Parent.World.Validator)
local MapTerrain = require(script.Parent.Parent.Map.MapTerrain)
local Network = require(script.Parent.Parent.Map.Network)
local Greybox = require(script.Parent.Parent.Map.Greybox)
local Markers = require(script.Parent.Parent.Map.Markers)
local Rail = require(script.Parent.Parent.Map.Rail)
local TraversalService = require(script.Parent.Parent.Traversal.TraversalService)
local BuiltMarkers = {
	Tidewall = require(script.Parent.Parent.World.Markers.Tidewall),
	Glasshouse = require(script.Parent.Parent.World.Markers.Glasshouse),
	["Old Observatory"] = require(script.Parent.Parent.World.Markers.Observatory),
	["Cinder Yard"] = require(script.Parent.Parent.World.Markers.CinderYard),
	["Ferrous Quay"] = require(script.Parent.Parent.World.Markers.FerrousQuay),
	Pumpline = require(script.Parent.Parent.World.Markers.Pumpline),
	Highstep = require(script.Parent.Parent.World.Markers.Highstep),
	Saltworks = require(script.Parent.Parent.World.Markers.Saltworks),
	["Basalt Cut"] = require(script.Parent.Parent.World.Markers.BasaltCut),
	["Low Line Station"] = require(script.Parent.Parent.World.Markers.LowLineStation),
	["Gannet Point"] = require(script.Parent.Parent.World.Markers.GannetPoint),
	["Relay Ridge"] = require(script.Parent.Parent.World.Markers.RelayRidge),
	Copperline = require(script.Parent.Parent.World.Markers.Copperline),
	["Gale Row"] = require(script.Parent.Parent.World.Markers.GaleRow),
}

local Arena = {}

local FOLDER_NAME = "DriftlineArena"
local STRUCTURE_NAME = "DriftlineWorldStructure"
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
	structureFolder: Instance,
	rng: Random,
	origin: Vector3,
	name: string,
	color: Color3,
	tier: string?,
	groundAt: ((position: Vector3) -> number)?
)
	local areaFolder = Instance.new("Folder")
	areaFolder.Name = name
	-- Read by the client HUD (minimap labels, "entering" banner) and the loot system.
	areaFolder:SetAttribute("DriftlinePoi", name)
	areaFolder:SetAttribute("DriftlinePoiPosition", origin)
	if tier then
		areaFolder:SetAttribute("DriftlineLootTier", tier)
	end
	areaFolder.Parent = folder
	local location = World.get(name)
	local count = rng:NextInteger(7, 11)
	for _ = 1, count do
		local offset = Vector3.new(rng:NextNumber(-130, 130), 0, rng:NextNumber(-130, 130))
		local size = Vector3.new(rng:NextNumber(30, 70), rng:NextNumber(18, 60), rng:NextNumber(30, 70))
		local yaw = CFrame.Angles(0, math.rad(rng:NextInteger(0, 3) * 90), 0)
		if not location then
			local position = origin + offset
			-- On terrain, blocks sit on the ground below them (sunk a little so slopes don't leave gaps).
			local base = if groundAt then groundAt(position) - 1.5 else origin.Y
			local cframe = CFrame.new(position.X, base + size.Y / 2, position.Z) * yaw
			makePart(areaFolder, "Building", size, cframe, color)
		end
	end
	-- One tall landmark per area, easy to spot from the ship.
	local towerHeight = rng:NextNumber(90, 140)
	if location then
		local started = os.clock()
		-- Authored locations carry their own signage and landmark lettering.
		location.build(areaFolder, detailFolder, CFrame.new(origin), structureFolder)
		print(string.format("[World] %s built in %.2f s", name, os.clock() - started))
		if RunService:IsStudio() and location.probes then
			local detailModel = detailFolder:FindFirstChild(location.Name)
			local roots = { areaFolder }
			if detailModel then
				table.insert(roots, detailModel)
			end
			local streamedModel = structureFolder:FindFirstChild(location.Name)
			if streamedModel then
				table.insert(roots, streamedModel)
			end
			task.defer(Validator.run, name, CFrame.new(origin), location.probes, roots)
		end
		return
	end
	local baseY = if groundAt then groundAt(origin) - 1.5 else origin.Y
	local landmarkBase = Vector3.new(origin.X, baseY, origin.Z)
	makePart(
		areaFolder,
		"Landmark",
		Vector3.new(16, towerHeight, 16),
		CFrame.new(landmarkBase + Vector3.new(0, towerHeight / 2, 0)),
		color:Lerp(Color3.new(1, 1, 1), 0.3)
	)
	makeSigns(areaFolder, name, landmarkBase + Vector3.new(0, 1.5, 0), 16)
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

-- The areas to build, in the order the old greybox drew its random numbers (so the greybox
-- placeholders of the unbuilt locations stay where they were), then the new locations.
local LEGACY_ORDER =
	{ "Saltworks", "Relay Ridge", "Glasshouse", "Cinder Yard", "Tidewall", "Old Observatory", "Pumpline" }

local function layoutAreas(): { MapLayout.Location }
	local ordered = {}
	local seen = {}
	for _, name in LEGACY_ORDER do
		local location = MapLayout.location(name)
		if location then
			table.insert(ordered, location)
			seen[name] = true
		end
	end
	for _, location in MapLayout.Locations do
		if not seen[location.name] then
			table.insert(ordered, location)
		end
	end
	return ordered
end

-- A location without an authored module: greybox blocks, landmark, signs and markers.
local function buildGreyboxArea(
	folder: Instance,
	detailFolder: Instance,
	centre: Vector3,
	location: MapLayout.Location
)
	local origin = MapLayout.toWorld(location.x, location.groundY, location.z) :: Vector3
	local areaFolder = Instance.new("Folder")
	areaFolder.Name = location.name
	areaFolder:SetAttribute("DriftlinePoi", location.name)
	areaFolder:SetAttribute("DriftlinePoiPosition", origin)
	areaFolder:SetAttribute("DriftlineLootTier", location.tier)
	areaFolder.Parent = folder
	local result = Greybox.build(location, areaFolder, centre)
	if result.landmark then
		local base = Vector3.new(
			centre.X + result.landmark.x,
			result.landmark.baseY + 1.5,
			centre.Z + result.landmark.z
		)
		makeSigns(areaFolder, location.name, base, 16)
	end
	local markerFolder = Instance.new("Folder")
	markerFolder.Name = location.name .. "Markers"
	markerFolder.Parent = detailFolder
	Markers.scatterGreybox(
		markerFolder,
		centre,
		location.name,
		location.class,
		location.tier,
		result.blocks,
		function(x, z)
			return MapHeight.heightAt(x, z)
		end
	)
end

local function buildTerrainMap(folder: Model, detailFolder: Model, structureFolder: Model, center: Vector3)
	-- Terrain first, then the network (bridges, canal walls), then the locations.
	MapTerrain.build(center)
	Network.build(folder, center)
	local railCounts = Rail.build(folder, structureFolder, center)
	print(
		string.format(
			"[Map] rail: %d deck pieces, %d piers, %d stairs, %d wagons",
			railCounts.decks,
			railCounts.piers,
			railCounts.stairs,
			railCounts.wagons
		)
	)

	local rng = Random.new(1207)
	local function groundAt(position: Vector3): number
		return center.Y + MapHeight.heightAt(position.X - center.X, position.Z - center.Z)
	end
	for _, location in layoutAreas() do
		local origin = MapLayout.toWorld(location.x, location.groundY, location.z) :: Vector3
		local color = Color3.fromRGB(location.color[1], location.color[2], location.color[3])
		if World.get(location.name) then
			buildArea(
				folder,
				detailFolder,
				structureFolder,
				rng,
				origin,
				location.name,
				color,
				location.tier,
				groundAt
			)
			-- Markers for the built locations come from World/Markers/<Name>.luau.
			local params = BuiltMarkers[location.name]
			if params then
				local markerFolder = Instance.new("Folder")
				markerFolder.Name = location.name .. "Markers"
				markerFolder.Parent = detailFolder
				if params.floorZones then
					Markers.scatterZones(markerFolder, center, location, params)
				else
					Markers.scatterBuilt(markerFolder, center, location, params)
				end
			end
		else
			buildGreyboxArea(folder, detailFolder, center, location)
		end
	end

	-- Spill-off camps (no minimap label, no DriftlinePoi): only a DriftlineCamp attribute.
	for _, camp in MapLayout.Camps do
		local campFolder = Instance.new("Folder")
		campFolder.Name = "Camp" .. camp.id
		campFolder:SetAttribute("DriftlineCamp", camp.id)
		campFolder.Parent = folder
		local result = Greybox.buildCamp(camp, campFolder, center)
		local markerFolder = Instance.new("Folder")
		markerFolder.Name = "Camp" .. camp.id .. "Markers"
		markerFolder.Parent = detailFolder
		Markers.scatterGreybox(markerFolder, center, camp.id, "Camp", "Low", result.blocks, function(x, z)
			return MapHeight.heightAt(x, z)
		end)
	end

	-- Care package sites in open, flat, dry ground away from locations and roads.
	local careFolder = Instance.new("Folder")
	careFolder.Name = "CarePackageSites"
	careFolder.Parent = detailFolder
	local made = Markers.carePackages(careFolder, center, 12, function(x, z)
		for _, location in MapLayout.Locations do
			if (x - location.x) ^ 2 + (z - location.z) ^ 2 < (location.radius + 150) ^ 2 then
				return nil
			end
		end
		local h, _, water = MapHeight.sample(x, z)
		if water or MapHeight.slopeAt(x, z, 6) > 5 or MapHeight.roadAt(x, z) < 30 then
			return nil
		end
		return h
	end)
	print(string.format("[Map] markers: %d care package sites", made))
	Markers.watchDebug()
end

local function buildGreyboxMap(
	folder: Model,
	detailFolder: Model,
	structureFolder: Model,
	center: Vector3,
	size: number
)
	local half = size / 2
	local rng = Random.new(1207)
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
		buildArea(folder, detailFolder, structureFolder, rng, origin, area.name, area.color, nil, nil)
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
end

-- Builds the whole map. Yields while the terrain is written (the lobby keeps working; the
-- countdown waits for Workspace.DriftlineMapReady).
function Arena.build(): Model
	local started = os.clock()
	Workspace:SetAttribute("DriftlineMapReady", false)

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

	-- Detail of authored locations streams normally (only near you).
	local existingDetail = Workspace:FindFirstChild(World.DetailModelName)
	if existingDetail then
		existingDetail:Destroy()
	end
	local detailFolder = Instance.new("Model")
	detailFolder.Name = World.DetailModelName

	-- Streamed structure for future locations (default streaming, no persistence).
	local existingStructure = Workspace:FindFirstChild(STRUCTURE_NAME)
	if existingStructure then
		existingStructure:Destroy()
	end
	local structureFolder = Instance.new("Model")
	structureFolder.Name = STRUCTURE_NAME

	if map.UseTerrain then
		buildTerrainMap(folder, detailFolder, structureFolder, center)
	else
		buildGreyboxMap(folder, detailFolder, structureFolder, center, size)
	end

	folder.Parent = Workspace
	detailFolder.Parent = Workspace
	structureFolder.Parent = Workspace
	World.Backdrop.build(center, size)
	-- Ziplines and balloons go last: they find the built locations (anchor pairs, roofs).
	if map.UseTerrain then
		TraversalService.buildAll()
	end

	Workspace:SetAttribute("DriftlineMapReady", true)
	print(string.format("[Map] ready in %.1f s", os.clock() - started))
	return folder
end

return Arena
