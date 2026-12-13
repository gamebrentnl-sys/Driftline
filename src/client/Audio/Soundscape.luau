--[[
	Soundscape (client)

	Environmental audio around the listener (the camera):

	  * One stereo ambience bed per place (Tidewall, Observatory, Glasshouse,
	    Interior, Outdoor), crossfaded when you move between places. Beds are
	    quiet by design (see AudioConfig.Categories mix) so steps and gunfire
	    stay on top, and they duck during combat.
	  * Indoor amount (0..1) drives the world reverb in AudioEngine: inside a
	    DriftlineLightingZone, a DriftlineAudioZone with Indoor = true, or with
	    a roof right above the camera.
	  * Positional machines: parts tagged "DriftlineAudioSource" with a string
	    attribute Cue ("Pump", "Turbine", "Vent", "WaterFlow", "ClimateUnit",
	    "Generator") hum in 3D while you are within EmitterActivateDistance.
	  * Sweeteners: rare one-shots (creaks, clanks, waves) at random spots
	    around you, chosen per place.

	Places come from (first match wins):
	  1. a box part tagged "DriftlineAudioZone" with attribute Soundscape
	  2. a folder/model with attribute DriftlinePoi (the map's area folders),
	     named in AudioConfig.PoiNames, within AudioConfig.PoiRadius of its
	     DriftlinePoiPosition attribute (or pivot)
	  3. Interior when indoors, else Outdoor
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local LightingZones = require(ReplicatedStorage.Shared.Graphics.LightingZones)
local AudioEngine = require(script.Parent.AudioEngine)

local Soundscape = {}

local ZONE_TAG = "DriftlineAudioZone"
local SOURCE_TAG = "DriftlineAudioSource"
local CONFIG = AudioConfig.Ambience

type Bed = { name: string, handle: AudioEngine.Handle?, level: number, target: number }

local beds: { [string]: Bed } = {}
local current = "Outdoor"
local indoorTarget, indoorAmount = 0, 0
local nextSweetener = 0
local machines: { [Instance]: AudioEngine.Handle } = {}
local rng = Random.new()
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude
roofParams.IgnoreWater = true

local function inside(part: BasePart, point: Vector3): boolean
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

-- Returns (soundscape name or nil, indoor flag from zones).
local function zoneAt(point: Vector3): (string?, boolean)
	local indoor = false
	local name: string? = nil
	for _, zone in CollectionService:GetTagged(ZONE_TAG) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) and inside(zone, point) then
			local scape = zone:GetAttribute("Soundscape")
			if type(scape) == "string" and AudioConfig.Soundscapes[scape] then
				name = scape
			end
			if zone:GetAttribute("Indoor") == true then
				indoor = true
			end
		end
	end
	for _, zone in CollectionService:GetTagged(LightingZones.Tag) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) and inside(zone, point) then
			indoor = true
		end
	end
	return name, indoor
end

-- Area folders carry DriftlinePoi; we don't know where they live, so look
-- through likely containers once in a while and cache.
local poiCache: { { scape: string, position: Vector3 } } = {}
local poiCacheTime = -math.huge

-- Area folders sit near the top of Workspace (e.g. DriftlineArena.Tidewall.Tidewall);
-- only look a few levels deep so a big map never causes a hitch.
local POI_SEARCH_DEPTH = 4

local function refreshPois()
	poiCache = {}
	local function visit(instance: Instance, depth: number)
		if instance:IsA("Folder") or instance:IsA("Model") then
			local poi = instance:GetAttribute("DriftlinePoi")
			local scape = type(poi) == "string" and AudioConfig.PoiNames[poi]
			if scape then
				local position = instance:GetAttribute("DriftlinePoiPosition")
				if typeof(position) ~= "Vector3" and instance:IsA("Model") then
					position = instance:GetPivot().Position
				end
				if typeof(position) == "Vector3" then
					table.insert(poiCache, { scape = scape, position = position })
				end
			end
		end
		if
			depth < POI_SEARCH_DEPTH
			and (instance == Workspace or instance:IsA("Folder") or instance:IsA("Model"))
		then
			for _, child in instance:GetChildren() do
				if child:IsA("Folder") or child:IsA("Model") then
					visit(child, depth + 1)
				end
			end
		end
	end
	visit(Workspace, 0)
end

local function poiAt(point: Vector3): string?
	local best, bestDistance = nil, AudioConfig.PoiRadius
	for _, entry in poiCache do
		local offset = entry.position - point
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if distance < bestDistance then
			best, bestDistance = entry.scape, distance
		end
	end
	return best
end

local function roofAbove(point: Vector3): boolean
	local camera = Workspace.CurrentCamera
	local exclude = {}
	if camera then
		table.insert(exclude, camera)
	end
	local character = game:GetService("Players").LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	roofParams.FilterDescendantsInstances = exclude
	local hits = 0
	local offsets = {
		Vector3.zero,
		Vector3.new(6, 0, 0),
		Vector3.new(-6, 0, 0),
		Vector3.new(0, 0, 6),
		Vector3.new(0, 0, -6),
	}
	local rays = math.min(AudioConfig.Indoor.RoofRays + 1, #offsets)
	for i = 1, rays do
		if
			Workspace:Raycast(
				point + offsets[i],
				Vector3.new(0, AudioConfig.Indoor.RoofCheckHeight, 0),
				roofParams
			)
		then
			hits += 1
		end
	end
	return hits >= math.ceil(rays * 0.75)
end

local function setTarget(name: string)
	current = name
	for bedName, bed in beds do
		bed.target = if bedName == name then 1 else 0
	end
	if not beds[name] then
		beds[name] = { name = name, handle = nil, level = 0, target = 1 }
	end
end

local function updateBeds(dt: number)
	local speed = dt / math.max(CONFIG.CrossfadeTime, 0.1)
	for name, bed in beds do
		if bed.level < bed.target then
			bed.level = math.min(bed.target, bed.level + speed)
		elseif bed.level > bed.target then
			bed.level = math.max(bed.target, bed.level - speed)
		end
		if bed.level > 0 and not (bed.handle and bed.handle:isPlaying()) then
			local def = AudioConfig.Soundscapes[name]
			bed.handle = def and AudioEngine.play(def.bed) or nil
		end
		if bed.handle then
			-- Outdoor wind fades down when you're inside.
			local indoorScale = if name == "Outdoor" then 1 - indoorAmount * 0.7 else 1
			bed.handle:setVolume(bed.level * CONFIG.BedVolume * indoorScale)
			if bed.level <= 0 then
				bed.handle:stop()
				bed.handle = nil
			end
		end
	end
end

-- A source can be a BasePart or a Model (the world uses models; we follow
-- their primary part, or the first part inside).
local function sourceAnchor(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function updateMachines(listener: Vector3)
	local limit = CONFIG.EmitterActivateDistance
	local seen: { [Instance]: boolean } = {}
	for _, source in CollectionService:GetTagged(SOURCE_TAG) do
		if source:IsDescendantOf(Workspace) then
			local anchor = sourceAnchor(source)
			if anchor then
				seen[source] = true
				local near = (anchor.Position - listener).Magnitude <= limit
				local handle = machines[source]
				if near and not (handle and handle:isPlaying()) then
					local cue = source:GetAttribute("Cue")
					if type(cue) == "string" then
						local started =
							AudioEngine.play("Machine." .. cue, { follow = anchor, ignore = source })
						if started then
							machines[source] = started
						end
					end
				elseif not near and handle then
					handle:stop(0.5)
					machines[source] = nil
				end
			end
		end
	end
	-- Sources that were removed or streamed out.
	for source, handle in machines do
		if not seen[source] then
			handle:stop(0.3)
			machines[source] = nil
		end
	end
end

local function playSweetener(listener: Vector3, now: number)
	if now < nextSweetener then
		return
	end
	local interval = CONFIG.SweetenerInterval
	nextSweetener = now + rng:NextNumber(interval[1], interval[2])
	local def = AudioConfig.Soundscapes[current]
	if not def or #def.sweeteners == 0 then
		return
	end
	local cue = def.sweeteners[rng:NextInteger(1, #def.sweeteners)]
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = rng:NextNumber(CONFIG.SweetenerDistance[1], CONFIG.SweetenerDistance[2])
	local position = listener
		+ Vector3.new(math.cos(angle) * distance, rng:NextNumber(-4, 10), math.sin(angle) * distance)
	AudioEngine.play(cue, { position = position })
end

function Soundscape.current(): (string, number)
	return current, indoorAmount
end

function Soundscape.start()
	setTarget("Outdoor")
	nextSweetener = os.clock() + 10
	local checkTimer = math.huge
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local listener = AudioEngine.listenerPosition()
		checkTimer += dt
		if checkTimer >= math.min(CONFIG.CheckInterval, AudioConfig.Indoor.CheckInterval) then
			checkTimer = 0
			if now - poiCacheTime > 10 then
				poiCacheTime = now
				refreshPois()
			end
			local zoneName, zoneIndoor = zoneAt(listener)
			local indoor = zoneIndoor or roofAbove(listener)
			indoorTarget = if indoor then 1 else 0
			local name = zoneName or poiAt(listener) or (if indoor then "Interior" else "Outdoor")
			if name ~= current then
				setTarget(name)
			end
			updateMachines(listener)
		end
		local blend = dt / math.max(AudioConfig.Indoor.BlendTime, 0.05)
		indoorAmount += math.clamp(indoorTarget - indoorAmount, -blend, blend)
		AudioEngine.setIndoor(indoorAmount)
		updateBeds(dt)
		playSweetener(listener, now)
	end)
end

return Soundscape
