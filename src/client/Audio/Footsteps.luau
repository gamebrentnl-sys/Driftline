--[[
	Footsteps (client)

	Surface-dependent footsteps and movement foley for every character.

	  * Steps come from distance actually travelled on the ground (stride
	    length grows with speed), so a character standing still is silent and
	    cadence always matches the movement, whatever the animation does.
	  * Surface: a short ray down from the root; see Surfaces for the mapping
	    and the "Surface" part attribute override.
	  * Local player: flat (2D) steps under the mix, state from MovementLink
	    (Ground / Slide / Air / Mantle).
	  * Other characters: 3D steps at their feet. State is inferred from
	    replicated physics (grounded ray, vertical speed, speed for slides),
	    updated at AudioConfig.Footsteps.RemoteUpdateRate for the nearest
	    MaxRemoteCharacters only.
	  * Crouch walking (slow) is much quieter; sprinting is loudest.
	  * Jump, soft/heavy landing (by fall height), slide loop, mantle.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local MovementLink = require(ReplicatedStorage.Shared.MovementLink)
local AudioEngine = require(script.Parent.AudioEngine)
local StepMath = require(script.Parent.StepMath)
local Surfaces = require(script.Parent.Surfaces)

local Footsteps = {}

local CONFIG = AudioConfig.Footsteps

type Tracked = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	isLocal: boolean,
	travelled: number,
	grounded: boolean,
	airPeakY: number,
	lastState: string,
	slide: AudioEngine.Handle?,
	lastUpdate: number,
	lastPosition: Vector3,
	surface: string,
	ray: RaycastParams,
}

local tracked: { [Model]: Tracked } = {}

local function probe(entry: Tracked): (boolean, string)
	local root = entry.root
	local reach = entry.humanoid.HipHeight + root.Size.Y / 2 + 1.5
	local hit = Workspace:Raycast(
		root.Position,
		Vector3.new(0, -math.max(reach, CONFIG.SurfaceRayLength), 0),
		entry.ray
	)
	if not hit then
		return false, entry.surface
	end
	local grounded = (root.Position.Y - hit.Position.Y) <= reach
	local instance = hit.Instance
	local surface = Surfaces.resolve(instance:GetAttribute("Surface"), hit.Material.Name)
	return grounded, surface
end

local function feet(entry: Tracked): Vector3
	local root = entry.root
	return root.Position - Vector3.new(0, entry.humanoid.HipHeight + root.Size.Y / 2, 0)
end

local function play(entry: Tracked, localCue: string?, worldCue: string, volume: number)
	if entry.isLocal then
		AudioEngine.play(localCue or worldCue, { volume = volume })
	else
		AudioEngine.play(worldCue, { position = feet(entry), volume = volume, ignore = entry.character })
	end
end

local function stopSlide(entry: Tracked)
	if entry.slide then
		entry.slide:stop(0.15)
		entry.slide = nil
	end
end

local function stateOf(entry: Tracked, grounded: boolean, speed: number, verticalSpeed: number): string
	if entry.isLocal then
		local state = MovementLink.getState()
		if state ~= "Unknown" then
			return state
		end
	end
	return StepMath.inferState(grounded, speed, verticalSpeed, CONFIG.SprintSpeed)
end

local function update(entry: Tracked, now: number)
	local root = entry.root
	if not root.Parent or entry.humanoid.Health <= 0 then
		stopSlide(entry)
		return
	end
	local dt = now - entry.lastUpdate
	entry.lastUpdate = now
	if dt <= 0 or dt > 0.5 then
		entry.lastPosition = root.Position
		return
	end

	local velocity = root.AssemblyLinearVelocity
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = horizontal.Magnitude
	local grounded, surface = probe(entry)
	entry.surface = surface
	local state = stateOf(entry, grounded, speed, velocity.Y)

	-- Air tracking for jump / land.
	if state == "Air" then
		if entry.lastState ~= "Air" then
			entry.airPeakY = root.Position.Y
			if velocity.Y > 8 then
				play(entry, nil, "Move.Jump", 1)
			end
		end
		entry.airPeakY = math.max(entry.airPeakY, root.Position.Y)
	elseif entry.lastState == "Air" then
		local fall = entry.airPeakY - root.Position.Y
		local cue = StepMath.landCue(fall, CONFIG.LandSoftFall, CONFIG.LandHardFall)
		if cue then
			play(entry, nil, cue, 1)
		end
		entry.travelled = 0
	end

	if state == "Mantle" and entry.lastState ~= "Mantle" then
		play(entry, nil, "Move.Mantle", 1)
	end

	-- Slide loop (volume follows speed).
	if state == "Slide" then
		if not entry.slide then
			entry.slide = AudioEngine.play("Move.Slide", {
				follow = if entry.isLocal then nil else root,
				position = if entry.isLocal then nil else feet(entry),
				ignore = entry.character,
				volume = if entry.isLocal then 0.6 else 1,
			})
		end
		if entry.slide then
			entry.slide:setVolume(math.clamp(speed / 25, 0.3, 1) * (if entry.isLocal then 0.6 else 1))
		end
	else
		stopSlide(entry)
	end

	-- Footsteps from travelled ground distance.
	if state == "Ground" and speed >= CONFIG.MinSpeed then
		entry.travelled += speed * dt
		local stride, volume = StepMath.stride(speed, CONFIG)
		if entry.travelled >= stride then
			entry.travelled = 0
			play(entry, "StepLocal." .. surface, "Step." .. surface, volume)
		end
	elseif state ~= "Ground" then
		-- Next landing starts a fresh stride.
		entry.travelled = 0
	end

	entry.lastState = state
	entry.lastPosition = root.Position
end

local function track(character: Model, isLocal: boolean)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or not character.Parent then
		return
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { character }
	ray.IgnoreWater = false
	local entry: Tracked = {
		character = character,
		root = root,
		humanoid = humanoid,
		isLocal = isLocal,
		travelled = 0,
		grounded = true,
		airPeakY = root.Position.Y,
		lastState = "Ground",
		slide = nil,
		lastUpdate = os.clock(),
		lastPosition = root.Position,
		surface = Surfaces.Default,
		ray = ray,
	}
	tracked[character] = entry
	character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(Workspace) then
			stopSlide(entry)
			tracked[character] = nil
		end
	end)
end

local function onPlayer(player: Player)
	local isLocal = player == Players.LocalPlayer
	if player.Character then
		task.spawn(track, player.Character, isLocal)
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(track, character, isLocal)
	end)
end

function Footsteps.start()
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)

	local remoteInterval = 1 / CONFIG.RemoteUpdateRate
	local lastRemote = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local remoteTick = now - lastRemote >= remoteInterval
		local listener = AudioEngine.listenerPosition()
		local remotes = {}
		for _, entry in tracked do
			if entry.isLocal then
				update(entry, now)
			elseif remoteTick then
				local distance = (entry.root.Position - listener).Magnitude
				if distance <= AudioConfig.RangeMax.Footsteps + 10 then
					table.insert(remotes, { entry = entry, distance = distance })
				else
					-- Keep timing fresh so a returning character doesn't burst.
					entry.lastUpdate = now
					stopSlide(entry)
				end
			end
		end
		if remoteTick then
			lastRemote = now
			table.sort(remotes, function(a, b)
				return a.distance < b.distance
			end)
			for i, item in remotes do
				if i > CONFIG.MaxRemoteCharacters then
					item.entry.lastUpdate = now
				else
					update(item.entry, now)
				end
			end
		end
	end)
end

return Footsteps
