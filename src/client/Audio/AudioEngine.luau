--[[
	AudioEngine (client)

	The mixer and voice manager everything else plays through. Built on
	Roblox's modular audio objects (AudioPlayer, AudioEmitter, AudioListener,
	AudioFader, AudioFilter, AudioReverb, AudioCompressor, Wire).

	Signal graph (created once, on the client only):

	  3D:   AudioPlayer -> AudioFilter -> AudioEmitter  ~air~  AudioListener
	        AudioListener -> AudioReverb -> World fader --.
	  2D:   AudioPlayer -> AudioFilter -> <Category> fader --+-> Master fader
	                                                         |   -> Compressor -> Limiter
	                                                         '   -> AudioDeviceOutput

	  * Every voice is pooled: playing a sound never creates instances.
	  * Category volume: 2D voices go through their category's fader; 3D voices
	    get the category gain on their AudioPlayer.Volume (one listener keeps
	    acoustic simulation cheap).
	  * Our emitters and listener share AudioConfig.InteractionGroup so the
	    engine's default listener (if any) can't hear them a second time.
	  * Occlusion: unless Roblox acoustic simulation is switched on, a few rays
	    per frame check listener -> voice; blocked voices are low-passed.

	API:
	  AudioEngine.start()
	  AudioEngine.play(cueName, options?) -> Handle?
	      options: position (Vector3), follow (BasePart or Attachment),
	               volume, pitch (multipliers), source (any key for cooldowns),
	               ignore (Instance the occlusion ray should skip)
	  handle:stop(fadeTime?), handle:setVolume(multiplier), handle:setPosition(v3),
	  handle:isPlaying()
	  AudioEngine.duck(spec)               -- AudioConfig.Ducking entry
	  AudioEngine.setIndoor(amount 0..1)   -- reverb blend, set by Soundscape
	  AudioEngine.listenerPosition()
	  AudioEngine.stats()                  -- for the debug overlay and tests
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local AudioSettings = require(ReplicatedStorage.Shared.Audio.AudioSettings)
local SoundLibrary = require(ReplicatedStorage.Shared.Audio.SoundLibrary)
local AudioAssets = require(script.Parent.AudioAssets)
local VoicePolicy = require(script.Parent.VoicePolicy)

local AudioEngine = {}

type Voice = {
	index: number,
	spatial: boolean,
	player: any, -- AudioPlayer
	filter: any, -- AudioFilter
	emitter: any?, -- AudioEmitter
	anchor: Attachment?,
	outWire: Wire?,
	-- state
	busy: boolean,
	generation: number,
	cue: string?,
	cueDef: SoundLibrary.Cue?,
	priority: number,
	startedAt: number,
	endsAt: number,
	baseVolume: number, -- cue volume x options x variation
	userVolume: number, -- handle:setVolume multiplier
	follow: Instance?,
	ignore: Instance?,
	range: string?,
	occlusion: number, -- current filter cutoff target
	occlusionVolume: number,
	cutoff: number,
	fadeFrom: number?,
	fadeStart: number,
	fadeTime: number,
	endedConnection: RBXScriptConnection?,
}

export type Handle = {
	stop: (self: Handle, fadeTime: number?) -> (),
	setVolume: (self: Handle, multiplier: number) -> (),
	setPosition: (self: Handle, position: Vector3) -> (),
	isPlaying: (self: Handle) -> boolean,
}

local started = false
local root: Folder
local spatialVoices: { Voice } = {}
local flatVoices: { Voice } = {}
local categoryFaders: { [string]: any } = {}
local masterFader: any
local worldFader: any
local reverb: any
local listener: any
local deviceOutput: any
local duckLevels: { [string]: number } = {}
local duckState: { [string]: { amount: number, holdUntil: number, release: number } } = {}
local lastPlayed: { [string]: number } = {}
local rng = Random.new()
local indoorAmount = 0
local occlusionCursor = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
local useOwnOcclusion = AudioConfig.Occlusion.Enabled and not AudioConfig.UseAcousticSimulation
local counters =
	{ played = 0, skippedRange = 0, skippedBudget = 0, skippedCooldown = 0, missingAsset = 0, stolen = 0 }

-- ─── helpers ────────────────────────────────────────────────────────────────

local function wire(source: Instance, target: Instance, parent: Instance?): Wire
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent or target
	return w
end

local function categoryGain(category: string): number
	return AudioSettings.gain(category) * (duckLevels[category] or 1)
end

local function listenerCFrame(): CFrame
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame else CFrame.new()
end

function AudioEngine.listenerPosition(): Vector3
	return listenerCFrame().Position
end

local function anchorFor(voice: Voice): Attachment
	return voice.anchor :: Attachment
end

-- Estimated gain from a range curve at a distance (linear between points).
local function curveGain(range: string, distance: number): number
	local curve = AudioConfig.Ranges[range]
	if not curve then
		return 1
	end
	return VoicePolicy.sampleCurve(curve, distance)
end

-- ─── graph ──────────────────────────────────────────────────────────────────

local function makeVoice(index: number, spatial: boolean): Voice
	local player = Instance.new("AudioPlayer")
	player.Name = "Player"
	local filter = Instance.new("AudioFilter")
	filter.Name = "Occlusion"
	filter.FilterType = Enum.AudioFilterType.Lowpass12dB
	filter.Frequency = AudioConfig.Occlusion.OpenCutoff
	local voice: Voice = {
		index = index,
		spatial = spatial,
		player = player,
		filter = filter,
		emitter = nil,
		anchor = nil,
		outWire = nil,
		busy = false,
		generation = 0,
		cue = nil,
		cueDef = nil,
		priority = 0,
		startedAt = 0,
		endsAt = 0,
		baseVolume = 1,
		userVolume = 1,
		follow = nil,
		ignore = nil,
		range = nil,
		occlusion = AudioConfig.Occlusion.OpenCutoff,
		occlusionVolume = 1,
		cutoff = AudioConfig.Occlusion.OpenCutoff,
		fadeFrom = nil,
		fadeStart = 0,
		fadeTime = 0,
		endedConnection = nil,
	}
	if spatial then
		local anchor = Instance.new("Attachment")
		anchor.Name = "DriftlineVoice" .. index
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = AudioConfig.InteractionGroup
		emitter.Parent = anchor
		player.Parent = anchor
		filter.Parent = anchor
		wire(player, filter)
		wire(filter, emitter)
		anchor.Parent = Workspace.Terrain
		voice.anchor = anchor
		voice.emitter = emitter
	else
		local holder = Instance.new("Folder")
		holder.Name = "Flat" .. index
		holder.Parent = root
		player.Parent = holder
		filter.Parent = holder
		wire(player, filter)
		voice.outWire = wire(filter, categoryFaders.Interface, holder)
	end
	return voice
end

local function buildGraph()
	root = Instance.new("Folder")
	root.Name = "DriftlineAudioGraph"
	root.Parent = SoundService

	deviceOutput = Instance.new("AudioDeviceOutput")
	deviceOutput.Name = "Output"
	deviceOutput.Player = Players.LocalPlayer
	deviceOutput.Parent = root

	local limiter = Instance.new("AudioCompressor")
	limiter.Name = "Limiter"
	for key, value in AudioConfig.MasterLimiter do
		(limiter :: any)[key] = value
	end
	limiter.Parent = root
	local compressor = Instance.new("AudioCompressor")
	compressor.Name = "BusCompressor"
	for key, value in AudioConfig.MasterCompressor do
		(compressor :: any)[key] = value
	end
	compressor.Parent = root

	masterFader = Instance.new("AudioFader")
	masterFader.Name = "Master"
	masterFader.Volume = AudioSettings.gain("Master")
	masterFader.Parent = root
	wire(masterFader, compressor)
	wire(compressor, limiter)
	wire(limiter, deviceOutput)

	for _, category in AudioConfig.Categories do
		if category.id ~= "Master" then
			local fader = Instance.new("AudioFader")
			fader.Name = category.id
			fader.Volume = categoryGain(category.id)
			fader.Parent = root
			wire(fader, masterFader)
			categoryFaders[category.id] = fader
		end
	end

	worldFader = Instance.new("AudioFader")
	worldFader.Name = "World"
	worldFader.Parent = root
	wire(worldFader, masterFader)

	reverb = Instance.new("AudioReverb")
	reverb.Name = "Room"
	reverb.Bypass = AudioConfig.UseAcousticSimulation
	for key, value in AudioConfig.Reverb.Outdoor do
		(reverb :: any)[key] = value
	end
	reverb.Parent = root
	wire(reverb, worldFader)

	listener = Instance.new("AudioListener")
	listener.Name = "DriftlineListener"
	listener.AudioInteractionGroup = AudioConfig.InteractionGroup
	wire(listener, reverb, root)

	local function placeListener()
		local camera = Workspace.CurrentCamera
		if camera then
			listener.Parent = camera
		end
	end
	placeListener()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(placeListener)

	for i = 1, AudioConfig.SpatialVoices do
		spatialVoices[i] = makeVoice(i, true)
	end
	for i = 1, AudioConfig.FlatVoices do
		flatVoices[i] = makeVoice(i, false)
	end
end

-- ─── voices ─────────────────────────────────────────────────────────────────

local function applyVolume(voice: Voice)
	local def = voice.cueDef
	if not def then
		return
	end
	local gain = voice.baseVolume * voice.userVolume
	if voice.spatial then
		gain *= categoryGain(def.category) * voice.occlusionVolume
	end
	if voice.fadeFrom then
		local t = math.clamp((os.clock() - voice.fadeStart) / math.max(voice.fadeTime, 1e-3), 0, 1)
		gain *= voice.fadeFrom * (1 - t)
	end
	voice.player.Volume = gain
end

local function release(voice: Voice)
	if voice.endedConnection then
		voice.endedConnection:Disconnect()
		voice.endedConnection = nil
	end
	if voice.player.IsPlaying then
		voice.player:Stop()
	end
	voice.busy = false
	voice.cue = nil
	voice.cueDef = nil
	voice.follow = nil
	voice.ignore = nil
	voice.fadeFrom = nil
	voice.generation += 1
end

local function activeCount(cue: string): (number, Voice?)
	local count, oldest = 0, nil
	for _, list in { spatialVoices, flatVoices } do
		for _, voice in list do
			if voice.busy and voice.cue == cue then
				count += 1
				if not oldest or voice.startedAt < oldest.startedAt then
					oldest = voice
				end
			end
		end
	end
	return count, oldest
end

local function pickVoice(list: { Voice }, priority: number, now: number, assetId: string): Voice?
	-- A free voice that already holds this file avoids reloading it (sheets
	-- make this the common case).
	for _, voice in list do
		if not voice.busy and voice.player.Asset == assetId then
			return voice
		end
	end
	local candidates = {}
	for _, voice in list do
		table.insert(candidates, {
			busy = voice.busy,
			priority = voice.priority,
			startedAt = voice.startedAt,
			loudness = if voice.busy then voice.player.Volume else 0,
		})
	end
	local index = VoicePolicy.choose(candidates, priority, now)
	return if index then list[index] else nil
end

local function makeHandle(voice: Voice): Handle
	local generation = voice.generation
	local handle = {}
	function handle.stop(_self, fadeTime: number?)
		if voice.generation ~= generation or not voice.busy then
			return
		end
		if fadeTime and fadeTime > 0 then
			voice.fadeFrom = 1
			voice.fadeStart = os.clock()
			voice.fadeTime = fadeTime
			voice.endsAt = os.clock() + fadeTime
		else
			release(voice)
		end
	end
	function handle.setVolume(_self, multiplier: number)
		if voice.generation == generation and voice.busy then
			voice.userVolume = multiplier
			applyVolume(voice)
		end
	end
	function handle.setPosition(_self, position: Vector3)
		if voice.generation == generation and voice.busy and voice.anchor then
			voice.anchor.WorldPosition = position
		end
	end
	function handle.isPlaying(_self): boolean
		return voice.generation == generation and voice.busy
	end
	return handle :: any
end

local function setRange(voice: Voice, range: string)
	if voice.range == range or not voice.emitter then
		return
	end
	voice.range = range
	local ok, err = pcall(function()
		voice.emitter:SetDistanceAttenuation(AudioConfig.Ranges[range])
	end)
	if not ok then
		warn("[Audio] SetDistanceAttenuation failed: " .. tostring(err))
	end
end

local warnedUnknown: { [string]: boolean } = {}

function AudioEngine.play(cueName: string, options: { [string]: any }?): Handle?
	if not started then
		return nil
	end
	local def = SoundLibrary.get(cueName)
	if not def then
		if not warnedUnknown[cueName] then
			warnedUnknown[cueName] = true
			warn("[Audio] unknown cue " .. cueName)
		end
		return nil
	end
	local opts = options or {}
	local now = os.clock()

	-- Cooldown (per cue, per source).
	if def.cooldown then
		local key = cueName .. "|" .. tostring(opts.source or "")
		if now - (lastPlayed[key] or -math.huge) < def.cooldown then
			counters.skippedCooldown += 1
			return nil
		end
		lastPlayed[key] = now
	end

	-- Pick a file. Missing files make the cue silent, never an error.
	local assetName = def.assets[rng:NextInteger(1, #def.assets)]
	local assetId, regionStart, regionLength = AudioAssets.resolve(assetName)
	if not assetId then
		-- Try the other variations before giving up.
		for _, other in def.assets do
			assetId, regionStart, regionLength = AudioAssets.resolve(other)
			if assetId then
				break
			end
		end
		if not assetId then
			counters.missingAsset += 1
			AudioAssets.noteMissing(assetName)
			return nil
		end
	end

	local spatial = def.range ~= nil and (opts.position ~= nil or opts.follow ~= nil)
	local position: Vector3? = opts.position
	if spatial and not position and opts.follow then
		local follow = opts.follow
		if follow:IsA("BasePart") then
			position = follow.Position
		elseif follow:IsA("Attachment") then
			position = follow.WorldPosition
		end
	end

	-- Skip one-shots too far away to hear (saves voices).
	if spatial and position and not def.loop then
		local distance = (position - AudioEngine.listenerPosition()).Magnitude
		local estimate = curveGain(def.range :: string, distance) * def.volume * (opts.volume or 1)
		if estimate < AudioConfig.AudibleThreshold then
			counters.skippedRange += 1
			return nil
		end
	end

	-- Per-cue voice limit: steal this cue's oldest voice.
	local count, oldest = activeCount(cueName)
	local voice: Voice?
	if def.maxVoices and count >= def.maxVoices and oldest then
		release(oldest)
		voice = if oldest.spatial == spatial then oldest else nil
		counters.stolen += 1
	end
	if not voice then
		voice = pickVoice(if spatial then spatialVoices else flatVoices, def.priority, now, assetId :: string)
	end
	if not voice then
		counters.skippedBudget += 1
		return nil
	end
	if voice.busy then
		counters.stolen += 1
		release(voice)
	end

	-- Set up the voice.
	local v = voice :: Voice
	v.busy = true
	v.generation += 1
	v.cue = cueName
	v.cueDef = def
	v.priority = def.priority
	v.startedAt = now
	v.userVolume = 1
	v.follow = if spatial then opts.follow else nil
	v.ignore = opts.ignore
	v.fadeFrom = nil
	v.occlusionVolume = 1
	v.occlusion = AudioConfig.Occlusion.OpenCutoff
	v.cutoff = AudioConfig.Occlusion.OpenCutoff
	v.filter.Frequency = v.cutoff
	local vary = def.vary or 0
	v.baseVolume = def.volume * (opts.volume or 1) * (1 - rng:NextNumber() * vary)
	local pitchRange = def.pitch
	local pitch = if pitchRange then rng:NextNumber(pitchRange[1], pitchRange[2]) else 1
	pitch *= opts.pitch or 1

	if spatial then
		setRange(v, def.range :: string)
		anchorFor(v).WorldPosition = position or AudioEngine.listenerPosition()
	elseif v.outWire then
		local fader = categoryFaders[def.category] or categoryFaders.Interface
		if v.outWire.TargetInstance ~= fader then
			v.outWire.TargetInstance = fader
		end
	end

	local player = v.player
	if player.Asset ~= assetId then
		player.Asset = assetId
	end
	-- Sheet sounds: start at their offset and stop after their length (the
	-- sheet has silence between sounds, so a late stop never bleeds).
	local startAt = regionStart or 0
	player.Looping = def.loop == true and regionStart == nil
	player.PlaybackSpeed = pitch
	player.TimePosition = startAt
	applyVolume(v)
	player:Play()
	if startAt > 0 then
		player.TimePosition = startAt
	end
	-- End time: the region length, or a fallback in case Ended never fires
	-- (asset failed to load).
	if regionLength then
		v.endsAt = now + regionLength / math.max(pitch, 0.05) + 0.03
	else
		v.endsAt = if def.loop then math.huge else now + 12
	end
	local generation = v.generation
	v.endedConnection = player.Ended:Connect(function()
		if v.generation == generation and not (v.cueDef and v.cueDef.loop) then
			release(v)
		end
	end)
	counters.played += 1
	return makeHandle(v)
end

-- ─── ducking ────────────────────────────────────────────────────────────────

function AudioEngine.duck(spec: { amount: number, hold: number, release: number })
	local now = os.clock()
	for category in AudioConfig.Ducking.Targets do
		local state = duckState[category]
		if not state or state.amount > spec.amount or now > state.holdUntil then
			duckState[category] =
				{ amount = spec.amount, holdUntil = now + spec.hold, release = spec.release }
		else
			state.holdUntil = math.max(state.holdUntil, now + spec.hold)
		end
	end
end

local function updateDucking(dt: number)
	local now = os.clock()
	for _, category in AudioConfig.Categories do
		local id = category.id
		local state = duckState[id]
		local level = duckLevels[id] or 1
		local target = 1
		local speed = 8
		if state then
			if now < state.holdUntil then
				target = state.amount
				speed = 20 -- duck in fast
			else
				speed = 1 / math.max(state.release, 0.05) * 3
			end
		end
		local newLevel = level + (target - level) * math.min(1, dt * speed)
		if math.abs(newLevel - 1) < 0.002 and target == 1 then
			newLevel = 1
			duckState[id] = nil
		end
		duckLevels[id] = newLevel
	end
end

-- ─── indoor reverb ──────────────────────────────────────────────────────────

function AudioEngine.setIndoor(amount: number)
	indoorAmount = math.clamp(amount, 0, 1)
end

function AudioEngine.indoorAmount(): number
	return indoorAmount
end

local function updateReverb()
	if AudioConfig.UseAcousticSimulation then
		return
	end
	local a, b = AudioConfig.Reverb.Outdoor, AudioConfig.Reverb.Indoor
	for key, outdoorValue in a do
		local indoorValue = (b :: any)[key]
		if type(outdoorValue) == "number" and type(indoorValue) == "number" then
			(reverb :: any)[key] = outdoorValue + (indoorValue - outdoorValue) * indoorAmount
		end
	end
end

-- ─── per frame ──────────────────────────────────────────────────────────────

local function occlusionFor(voice: Voice, from: Vector3)
	local anchor = voice.anchor :: Attachment
	local target = anchor.WorldPosition
	local offset = target - from
	if offset.Magnitude < 4 then
		voice.occlusion = AudioConfig.Occlusion.OpenCutoff
		voice.occlusionVolume = 1
		return
	end
	local exclude: { Instance } = {}
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	if voice.ignore then
		table.insert(exclude, voice.ignore)
	end
	rayParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(from, offset, rayParams)
	local config = AudioConfig.Occlusion
	if not hit or (hit.Position - target).Magnitude < 2 then
		voice.occlusion = config.OpenCutoff
		voice.occlusionVolume = 1
		return
	end
	-- Something is in the way; is there a second wall?
	local direction = offset.Unit
	local rest = target - (hit.Position + direction * 1.5)
	local second = if rest:Dot(direction) > 2
		then Workspace:Raycast(hit.Position + direction * 1.5, rest, rayParams)
		else nil
	if second and (second.Position - target).Magnitude >= 2 then
		voice.occlusion = config.DoubleBlockedCutoff
		voice.occlusionVolume = config.DoubleBlockedVolume
	else
		voice.occlusion = config.BlockedCutoff
		voice.occlusionVolume = config.BlockedVolume
	end
end

local function step(dt: number)
	local now = os.clock()
	updateDucking(dt)
	updateReverb()

	masterFader.Volume = AudioSettings.gain("Master")
	for id, fader in categoryFaders do
		fader.Volume = categoryGain(id)
	end

	local listenerPos = AudioEngine.listenerPosition()
	local active: { Voice } = {}
	for _, list in { spatialVoices, flatVoices } do
		for _, voice in list do
			if voice.busy then
				if now >= voice.endsAt then
					release(voice)
				else
					-- Follow moving sources; stop loops whose source is gone.
					local follow = voice.follow
					if follow then
						if follow.Parent == nil then
							voice.follow = nil
							if voice.cueDef and voice.cueDef.loop then
								release(voice)
								continue
							end
						elseif follow:IsA("BasePart") then
							anchorFor(voice).WorldPosition = follow.Position
						elseif follow:IsA("Attachment") then
							anchorFor(voice).WorldPosition = follow.WorldPosition
						end
					end
					if voice.spatial then
						table.insert(active, voice)
					end
				end
			end
		end
	end

	-- Occlusion: a few voices per frame, round robin.
	if useOwnOcclusion and #active > 0 then
		local count = math.min(AudioConfig.Occlusion.RaysPerFrame, #active)
		for _ = 1, count do
			occlusionCursor = occlusionCursor % #active + 1
			occlusionFor(active[occlusionCursor], listenerPos)
		end
	end

	local smoothing = math.min(1, dt * AudioConfig.Occlusion.Smoothing)
	for _, list in { spatialVoices, flatVoices } do
		for _, voice in list do
			if voice.busy then
				if voice.spatial then
					-- Smooth the cutoff in log space so it sounds even.
					local current = math.log(voice.cutoff)
					local target = math.log(voice.occlusion)
					voice.cutoff = math.exp(current + (target - current) * smoothing)
					voice.filter.Frequency = voice.cutoff
				end
				applyVolume(voice)
			end
		end
	end
end

-- ─── lifecycle ──────────────────────────────────────────────────────────────

-- Load every uploaded file up front so the first shot isn't late.
local preloaded: { [string]: boolean } = {}
local function preload()
	-- PreloadAsync wants instances: bare id strings are treated as images ("Asset type does not match").
	local holder = Instance.new("Folder")
	holder.Name = "DriftlinePreload"
	local sounds = {}
	for _, cueName in SoundLibrary.allAssets() do
		local id = AudioAssets.resolve(cueName)
		if id and not preloaded[id] then
			preloaded[id] = true
			local sound = Instance.new("Sound")
			sound.SoundId = id
			sound.Parent = holder
			table.insert(sounds, sound)
		end
	end
	if #sounds > 0 then
		local ok, err = pcall(function()
			ContentProvider:PreloadAsync(sounds)
		end)
		if not ok then
			warn("[Audio] preload failed: " .. tostring(err))
		end
	end
	holder:Destroy()
end

function AudioEngine.start()
	if started or not AudioConfig.Enabled then
		return
	end
	AudioAssets.start()
	buildGraph()
	started = true
	RunService.Heartbeat:Connect(step)
	task.spawn(preload)
	AudioAssets.onAdded(function()
		task.defer(preload)
	end)
end

function AudioEngine.isStarted(): boolean
	return started
end

function AudioEngine.stats(): { [string]: number }
	local busySpatial, busyFlat = 0, 0
	for _, voice in spatialVoices do
		busySpatial += if voice.busy then 1 else 0
	end
	for _, voice in flatVoices do
		busyFlat += if voice.busy then 1 else 0
	end
	local result = table.clone(counters) :: { [string]: number }
	result.spatialBusy = busySpatial
	result.spatialTotal = #spatialVoices
	result.flatBusy = busyFlat
	result.flatTotal = #flatVoices
	result.indoor = indoorAmount
	return result
end

return AudioEngine
