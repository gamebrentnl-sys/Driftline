--[[
	MovementMonitor

	Watches where each player's character goes and flags movement that the
	custom movement controller can't produce (speed hacks, teleports, fly-up).
	See SecurityConfig.Movement for modes and limits.

	It stays out of the way of legal movement:
	- It skips characters that are dead, anchored, in the drop ship, skydiving,
	  or handed to another controller (DriftlineMovementSuspended).
	- Any server-side move of the root (LoadCharacter, teleport pads, PivotTo,
	  the drop ship's eject) fires the root's CFrame changed signal, which
	  resets the samples and gives a short grace period. Physics replication
	  from the owning client doesn't fire that signal, so the client can't use it.
	- A violation adds to a score that decays over time; one odd sample never
	  does anything.

	In the default "Observe" mode it only logs through RemoteGuard.reject.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SecurityConfig = require(script.Parent.SecurityConfig)
local RemoteGuard = require(script.Parent.RemoteGuard)
local MovementCheck = require(script.Parent.MovementCheck)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local CONFIG = SecurityConfig.Movement
local SUSPENDED_ATTRIBUTE = "DriftlineMovementSuspended"

type Tracked = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	samples: { MovementCheck.Sample },
	graceUntil: number,
	score: number,
	lastGood: CFrame?,
	observedSpeed: number?,
	connections: { RBXScriptConnection },
}

local MovementMonitor = {}

local tracked: { [Player]: Tracked } = {}
local started = false

local function untrack(player: Player)
	local entry = tracked[player]
	if entry then
		for _, connection in entry.connections do
			connection:Disconnect()
		end
		tracked[player] = nil
	end
end

local function shouldSkip(entry: Tracked): boolean
	local character = entry.character
	if not character.Parent or not entry.root.Parent then
		return true
	end
	if entry.humanoid.Health <= 0 or entry.root.Anchored then
		return true
	end
	if character:GetAttribute(MatchShared.CharacterAttributes.InShip) == true then
		return true
	end
	if character:GetAttribute(MatchShared.CharacterAttributes.Skydiving) == true then
		return true
	end
	local suspended = character:GetAttribute(SUSPENDED_ATTRIBUTE)
	return suspended ~= nil and suspended ~= false
end

local function track(player: Player, character: Model)
	untrack(player)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not humanoid or not root:IsA("BasePart") or not humanoid:IsA("Humanoid") then
		return
	end
	if player.Character ~= character then
		return
	end
	local entry: Tracked = {
		character = character,
		root = root,
		humanoid = humanoid,
		samples = {},
		graceUntil = os.clock() + CONFIG.SpawnGrace,
		score = 0,
		lastGood = nil,
		observedSpeed = nil,
		connections = {},
	}
	-- Server-side moves: reset and give grace.
	table.insert(
		entry.connections,
		root:GetPropertyChangedSignal("CFrame"):Connect(function()
			table.clear(entry.samples)
			entry.observedSpeed = nil
			entry.graceUntil = math.max(entry.graceUntil, os.clock() + CONFIG.ServerMoveGrace)
		end)
	)
	tracked[player] = entry
end

local function correct(entry: Tracked)
	local lastGood = entry.lastGood
	if not lastGood then
		return
	end
	-- This fires the CFrame signal above, which resets the samples.
	entry.root.AssemblyLinearVelocity = Vector3.zero
	entry.root.CFrame = lastGood
end

local function step(dt: number)
	local t = os.clock()
	for player, entry in tracked do
		entry.score = MovementCheck.decay(entry.score, dt, CONFIG.DecayPerSecond)
		if shouldSkip(entry) or t < entry.graceUntil then
			table.clear(entry.samples)
			entry.observedSpeed = nil
			continue
		end
		local samples = entry.samples
		table.insert(samples, { t = t, position = entry.root.Position })
		MovementCheck.trim(samples, t, CONFIG.Window * 1.5)
		entry.observedSpeed = MovementCheck.horizontalSpeed(samples, CONFIG.SpeedWindow)

		local verdict = MovementCheck.evaluate(samples, CONFIG)
		if verdict.ok then
			if entry.score < 1 then
				entry.lastGood = entry.root.CFrame
			end
			continue
		end
		entry.score += verdict.weight
		-- Start a fresh window so one burst isn't counted again next sample.
		local newest = samples[#samples]
		table.clear(samples)
		table.insert(samples, newest)

		if entry.score >= CONFIG.LogThreshold then
			RemoteGuard.reject(player, "Movement", verdict.reason or "unknown")
		end
		if CONFIG.Mode == "Correct" and entry.score >= CONFIG.CorrectThreshold then
			RemoteGuard.reject(player, "Movement", "corrected to last good position")
			entry.score = 0
			correct(entry)
		end
	end
end

--[[
	Horizontal speed (studs/s) measured by the server from positions over the
	last SpeedWindow seconds, or nil when there's no fresh measurement (just
	spawned, teleported, skydiving). Use it instead of the root's
	AssemblyLinearVelocity when a reward depends on speed: the owning client
	reports that velocity and can set it to anything.
]]
function MovementMonitor.observedSpeed(player: Player): number?
	local entry = tracked[player]
	return entry and entry.observedSpeed
end

--[[
	Gives a player a grace period (no checks, fresh samples) after a legal move the
	monitor can't predict, such as a server teleport whose old position the owning
	client keeps sending for a moment (Traversal test commands, balloon launch fix-up).
]]
function MovementMonitor.grace(player: Player, seconds: number)
	local entry = tracked[player]
	if entry then
		table.clear(entry.samples)
		entry.observedSpeed = nil
		entry.graceUntil = math.max(entry.graceUntil, os.clock() + seconds)
	end
end

-- For tests and the debug HUD: current score of a player (nil if untracked).
function MovementMonitor.scoreOf(player: Player): number?
	local entry = tracked[player]
	return entry and entry.score
end

function MovementMonitor.start()
	if started or CONFIG.Mode == "Off" then
		return
	end
	started = true

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			track(player, character)
		end)
		player.CharacterRemoving:Connect(function()
			untrack(player)
		end)
		if player.Character then
			task.spawn(track, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(untrack)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CONFIG.SampleInterval then
			step(elapsed)
			elapsed = 0
		end
	end)
end

return MovementMonitor
