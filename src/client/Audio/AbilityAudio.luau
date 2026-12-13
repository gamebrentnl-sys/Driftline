--[[
	AbilityAudio (client)

	Sounds for every legend ability, for you and for everyone else. Ability
	logic is untouched; this only listens:

	  * your own casts: AudioEvents "AbilityCast" from AbilityController
	    (predicted, zero delay)
	  * enemy tells: the abilities Effect remote (TailwindStreak, SonarPing,
	    TidelineWave), played 3D where they happen
	  * deployables (CollectionService tag DriftlineDeployable): deploy sound
	    when one appears, a quiet positional hum while Crosswind Gates and
	    Anchor Posts stand, and a break sound when one is destroyed
	  * Crosswind Gate pass-through: AudioEvents "GatePass"
	  * refused casts: AudioEvents "ActionDenied" (the HUD toast)
	  * your tactical charge coming back / your ultimate becoming ready

	Kestrel's sounds are built around moving air (see tools/audio/sounds_world.py).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local AbilityRemotes = require(ReplicatedStorage.Shared.Abilities.AbilityRemotes)
local AbilityState = require(ReplicatedStorage.Shared.Abilities.AbilityState)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local SoundLibrary = require(ReplicatedStorage.Shared.Audio.SoundLibrary)
local AudioEngine = require(script.Parent.AudioEngine)

local Attr = AbilityConfig.Attr

local AbilityAudio = {}

-- Your own cast: which cue plays right away (flat, you're the source).
-- Deployables are left out: their deploy sound plays when the server places them.
local LOCAL_CAST: { [string]: string } = {
	Tailwind = "Tailwind.Cast",
	SonarDart = "SonarDart.Throw",
	Tideline = "Tideline.Cast",
}

-- Broadcast effects (other players' abilities) -> 3D cue at data.position.
local EFFECT_CUES: { [string]: string } = {
	TailwindStreak = "Tailwind.Cast",
	SonarPing = "SonarDart.Ping",
	TidelineWave = "Tideline.Cast",
}

local DEPLOY_CUES: { [string]: { deploy: string?, loop: string? } } = {
	CrosswindGate = { deploy = "CrosswindGate.Deploy", loop = "CrosswindGate.Loop" },
	AnchorPost = { deploy = "AnchorPost.Deploy", loop = "AnchorPost.Loop" },
	Breakwall = { deploy = "Breakwall.Deploy" },
	SonarDart = {},
}

local loops: { [Instance]: AudioEngine.Handle } = {}
local lastLocalTideline = 0

local function modelPosition(model: Instance): Vector3?
	if model:IsA("Model") then
		return model:GetPivot().Position
	elseif model:IsA("BasePart") then
		return model.Position
	end
	return nil
end

local function anchorPart(model: Instance): BasePart?
	if model:IsA("BasePart") then
		return model
	elseif model:IsA("Model") then
		return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function onDeployableAdded(model: Instance)
	if not model:IsDescendantOf(Workspace) then
		return
	end
	local kind = model:GetAttribute(Attr.DeployableKind)
	local cues = type(kind) == "string" and DEPLOY_CUES[kind]
	local position = modelPosition(model)
	if not cues or not position then
		return
	end
	if cues.deploy then
		AudioEngine.play(cues.deploy, { position = position, ignore = model })
	end
	if cues.loop then
		local part = anchorPart(model)
		if part then
			-- Start after the deploy sound has had its moment.
			task.delay(0.8, function()
				if model.Parent and not loops[model] then
					local handle = AudioEngine.play(cues.loop :: string, { follow = part, ignore = model })
					if handle then
						loops[model] = handle
					end
				end
			end)
		end
	end
end

local function onDeployableRemoved(model: Instance)
	local handle = loops[model]
	if handle then
		handle:stop(0.3)
		loops[model] = nil
	end
	local health = model:GetAttribute(Attr.Health)
	local position = modelPosition(model)
	if type(health) == "number" and health <= 0 and position then
		AudioEngine.play("Deployable.Destroyed", { position = position })
	end
end

local function onEffect(kind: any, data: any)
	if type(kind) ~= "string" or type(data) ~= "table" or typeof(data.position) ~= "Vector3" then
		return
	end
	local cue = EFFECT_CUES[kind]
	if not cue then
		return
	end
	-- Our own Tideline already played locally when we cast it.
	if kind == "TidelineWave" and os.clock() - lastLocalTideline < 1 then
		return
	end
	AudioEngine.play(cue, { position = data.position })
	if kind == "TidelineWave" then
		AudioEngine.duck(AudioConfig.Ducking.OnAbilityUltimate)
	end
end

local function onLocalCast(data)
	local cue = LOCAL_CAST[data.abilityId]
	if cue then
		AudioEngine.play(cue)
	elseif data.abilityId and not DEPLOY_CUES[data.abilityId] and SoundLibrary.get("Ability.Generic") then
		-- New abilities without a designed sound still give feedback.
		AudioEngine.play("Ability.Generic")
	end
	if data.abilityId == "Tideline" then
		lastLocalTideline = os.clock()
	end
	if data.slot == "Ultimate" then
		AudioEngine.duck(AudioConfig.Ducking.OnAbilityUltimate)
	end
end

-- Ready cues: poll the replicated attributes a few times a second.
local function watchReady()
	local player = Players.LocalPlayer
	local lastCharges: number? = nil
	local lastUltReady = true
	while true do
		task.wait(0.2)
		local legend = Legends.get(player:GetAttribute(Attr.Legend))
		if legend then
			local now = Workspace:GetServerTimeNow()
			local def = legend.tactical
			local maxCharges = def.charges or 1
			local charges = AbilityState.chargesAt(
				player:GetAttribute(Attr.TacCharges) or maxCharges,
				player:GetAttribute(Attr.TacNextAt) or 0,
				maxCharges,
				def.cooldown or 0,
				now
			)
			if lastCharges and charges > lastCharges then
				AudioEngine.play("Ability.Ready")
			end
			lastCharges = charges
			local ult = AbilityState.ultAt(
				player:GetAttribute(Attr.UltBase) or 0,
				player:GetAttribute(Attr.UltStamp) or now,
				legend.ultimate.chargeTime or 1,
				now
			)
			local ready = ult >= 0.999
			if ready and not lastUltReady then
				AudioEngine.play("Ability.UltReady")
			end
			lastUltReady = ready
		else
			lastCharges = nil
			lastUltReady = true
		end
	end
end

function AbilityAudio.start()
	AudioEvents.on("AbilityCast", onLocalCast)
	AudioEvents.on("GatePass", function()
		AudioEngine.play("CrosswindGate.Pass")
	end)
	AudioEvents.on("ActionDenied", function()
		AudioEngine.play("Action.Denied")
	end)

	local tag = AbilityConfig.Tags.Deployable
	for _, model in CollectionService:GetTagged(tag) do
		task.spawn(onDeployableAdded, model)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(onDeployableAdded)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(onDeployableRemoved)

	task.spawn(function()
		local ok, remotes = pcall(AbilityRemotes.get)
		if ok and remotes then
			remotes.Effect.OnClientEvent:Connect(onEffect)
		end
	end)
	task.spawn(watchReady)
end

return AbilityAudio
