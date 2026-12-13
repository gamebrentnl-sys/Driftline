--[[
	PoseRelay

	Receives each client's cosmetic pose (see Shared.Characters.PoseNet),
	validates it and publishes it as character attributes for other clients.
	Bad or too-frequent packets are dropped silently.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PoseNet = require(ReplicatedStorage.Shared.Characters.PoseNet)

local PoseRelay = {}

function PoseRelay.start()
	local remote = PoseNet.remote()
	local budget: { [Player]: { tokens: number, last: number } } = {}

	remote.OnServerEvent:Connect(function(player: Player, stateCode: any, pitch: any)
		-- Token bucket rate limit.
		local now = os.clock()
		local entry = budget[player]
		if not entry then
			entry = { tokens = PoseNet.ServerMaxRate, last = now }
			budget[player] = entry
		end
		entry.tokens =
			math.min(PoseNet.ServerMaxRate, entry.tokens + (now - entry.last) * PoseNet.ServerMaxRate)
		entry.last = now
		if entry.tokens < 1 then
			return
		end
		entry.tokens -= 1

		if type(stateCode) ~= "number" or type(pitch) ~= "number" then
			return
		end
		if stateCode ~= stateCode or pitch ~= pitch or math.abs(pitch) == math.huge then
			return -- NaN / inf
		end
		local state = PoseNet.States[math.floor(stateCode)]
		if not state then
			return
		end
		local character = player.Character
		if not character then
			return
		end
		local clamped = math.clamp(pitch, -PoseNet.MaxPitch, PoseNet.MaxPitch)
		character:SetAttribute(PoseNet.PoseAttribute, state)
		character:SetAttribute(PoseNet.AimAttribute, math.floor(clamped * 100 + 0.5) / 100)
	end)

	Players.PlayerRemoving:Connect(function(player)
		budget[player] = nil
	end)
end

return PoseRelay
