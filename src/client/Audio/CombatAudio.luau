--[[
	CombatAudio (client)

	Hit and damage feedback for the local player. Listens to the gunplay
	remotes (never fires them):

	  HitConfirmed(confirms)        -> body / head / shield hit, shield break, kill
	  DamageTaken(amount, from, shieldBroken)
	                                -> damage thud (+ your own shield breaking)

	Also a low-health heartbeat loop while health (with no shield left) is
	under AudioConfig.Combat.LowHealthFraction, and ability-denied feedback.

	One sound per confirm batch: the most important result wins (kill >
	shield break > head > shield > body), so shotgun pellets don't stack.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local AudioEngine = require(script.Parent.AudioEngine)
local FeedbackRules = require(script.Parent.FeedbackRules)

local CombatAudio = {}

local lastHitSound = 0
local lowHealth: AudioEngine.Handle? = nil

local function onHitsConfirmed(confirms: any)
	if type(confirms) ~= "table" then
		return
	end
	local now = os.clock()
	local cues = FeedbackRules.hitCues(confirms)
	if #cues == 0 then
		return
	end
	-- Hitmarker ticks merge at very high fire rates; kills and breaks always play.
	local primary = cues[1]
	if primary == "Hit.Body" or primary == "Hit.Shield" or primary == "Hit.Head" then
		if now - lastHitSound < AudioConfig.Combat.HitSoundMinInterval then
			return
		end
	end
	lastHitSound = now
	for _, cue in cues do
		AudioEngine.play(cue)
	end
end

local function onDamageTaken(_amount: any, _from: any, shieldBroken: any)
	AudioEngine.play("Self.Damage")
	if shieldBroken == true then
		AudioEngine.play("Self.ShieldBreak")
	end
	AudioEngine.duck(AudioConfig.Ducking.OnDamageTaken)
end

local function updateLowHealth(character: Model?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local shield = character and character:GetAttribute("Shield")
	local low = humanoid ~= nil
		and FeedbackRules.isLowHealth(
			humanoid.Health,
			humanoid.MaxHealth,
			if type(shield) == "number" then shield else 0,
			AudioConfig.Combat.LowHealthFraction
		)
	if low and not lowHealth then
		lowHealth = AudioEngine.play("Self.LowHealth")
	elseif not low and lowHealth then
		lowHealth:stop(0.6)
		lowHealth = nil
	end
end

local function watchCharacter(character: Model)
	if lowHealth then
		lowHealth:stop(0.2)
		lowHealth = nil
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local function refresh()
		updateLowHealth(character)
	end
	humanoid.HealthChanged:Connect(refresh)
	character:GetAttributeChangedSignal("Shield"):Connect(refresh)
	humanoid.Died:Connect(function()
		if lowHealth then
			lowHealth:stop(0.3)
			lowHealth = nil
		end
	end)
	refresh()
end

function CombatAudio.start()
	local player = Players.LocalPlayer
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	task.spawn(function()
		local ok, remotes = pcall(GunplayNet.get)
		if not ok or not remotes then
			warn("[Audio] gunplay remotes not found; hit feedback is silent")
			return
		end
		if remotes.HitConfirmed then
			remotes.HitConfirmed.OnClientEvent:Connect(onHitsConfirmed)
		end
		if remotes.DamageTaken then
			remotes.DamageTaken.OnClientEvent:Connect(onDamageTaken)
		end
	end)
end

return CombatAudio
