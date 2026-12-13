--[[
	RangeSpawn

	Gets players into the Proving Yard (docs/specs/firing-range.md, 6.1):
	  - a "PROVING YARD" pad between the two lobby pads at (0, 0.2, -24).
	    Stepping on it streams the entry area, then moves the character to
	    the entry at the back of the armory shed, facing downrange.
	  - Studio shortcut: Workspace attribute DriftlineRangeSpawn = true
	    spawns players at the entry instead of the lobby spawn. Honours
	    DriftlineDisableCheats, never active on live servers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local SciFiKit = require(script.Parent.Parent.Interior.SciFiKit)
local RangeKit = require(script.Parent.RangeKit)

local RangeSpawn = {}

local function entryCFrame(): CFrame
	local entry = RangeConfig.SpawnPad.Entry
	return CFrame.lookAt(entry, entry + Vector3.new(0, 0, -1))
end

local function sendToRange(player: Player, character: Model)
	local entry = entryCFrame()
	-- Streaming is on: ask for the area first so the client never pauses on arrival.
	pcall(function()
		player:RequestStreamAroundAsync(entry.Position, RangeConfig.SpawnPad.StreamTimeout)
	end)
	if character.Parent then
		character:PivotTo(entry)
	end
end

local function studioSpawnEnabled(): boolean
	return RunService:IsStudio()
		and Workspace:GetAttribute("DriftlineDisableCheats") ~= true
		and Workspace:GetAttribute(RangeConfig.StudioSpawnAttribute) == true
end

local connected = false

function RangeSpawn.start(parent: Instance)
	local config = RangeConfig.SpawnPad

	local old = parent:FindFirstChild("PadToProvingYard")
	if old then
		old:Destroy()
	end
	local pad = SciFiKit.part(
		parent,
		"PadToProvingYard",
		Vector3.new(8, 0.4, 8),
		CFrame.new(config.Position),
		SciFiKit.Colors.Glow,
		Enum.Material.Neon
	)
	pad.CanCollide = false
	pad.CanTouch = true
	pad.CastShadow = false

	-- Physical signpost behind the pad instead of a floating label.
	local signBase = CFrame.new(config.Position.X, 0, config.Position.Z - 5)
	for _, side in { -1, 1 } do
		SciFiKit.detail(
			parent,
			"PadSignPost",
			Vector3.new(0.4, 6, 0.4),
			signBase * CFrame.new(side * 3, 3, 0),
			RangeKit.Colors.SteelDark,
			Enum.Material.Metal
		)
	end
	RangeKit.signPlate(
		parent,
		signBase * CFrame.new(0, 5.6, 0.3) * CFrame.Angles(0, math.pi, 0),
		Vector2.new(6.4, 1.6),
		"PROVING YARD",
		RangeKit.Colors.Olive,
		RangeKit.Colors.Stencil,
		false
	)

	local cooldown: { [Player]: number } = {}
	pad.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		if not player or not character then
			return
		end
		local now = os.clock()
		if (cooldown[player] or 0) > now then
			return
		end
		cooldown[player] = now + config.Debounce
		sendToRange(player, character)
	end)
	Players.PlayerRemoving:Connect(function(player)
		cooldown[player] = nil
	end)

	if connected then
		return
	end
	connected = true
	local function onCharacter(player: Player, character: Model)
		if not studioSpawnEnabled() then
			return
		end
		task.defer(function()
			if character.Parent then
				sendToRange(player, character)
			end
		end)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

RangeSpawn.entryCFrame = entryCFrame
-- Streams the entry area, then moves the character there (also used by the main lobby's ProvingYard mode).
RangeSpawn.sendToRange = sendToRange

return RangeSpawn
