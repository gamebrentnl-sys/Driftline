--[[
	AbilityRemotes

	The RemoteEvents the ability system uses. The server creates them; clients
	wait for them.

	  Request  client -> server  (slot, requestId, payload)      cast an ability
	  Result   server -> client  (requestId, accepted, reason?)  answer to a Request
	  Reveal   server -> squad   (models, duration)              highlight enemies
	  Effect   server -> all     (kind, data)                    one-shot visuals and tells
	  Debug    client -> server  (action, value?)                legend select and test cheats
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AbilityConfig = require(script.Parent.AbilityConfig)

local NAMES = { "Request", "Result", "Reveal", "Effect", "Debug" }

export type Remotes = {
	Request: RemoteEvent,
	Result: RemoteEvent,
	Reveal: RemoteEvent,
	Effect: RemoteEvent,
	Debug: RemoteEvent,
}

local cached: Remotes? = nil

local function get(): Remotes
	if cached then
		return cached
	end
	local folder
	if RunService:IsServer() then
		folder = ReplicatedStorage:FindFirstChild(AbilityConfig.RemotesFolder)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = AbilityConfig.RemotesFolder
			folder.Parent = ReplicatedStorage
		end
		for _, name in NAMES do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild(AbilityConfig.RemotesFolder)
	end
	local remotes = {}
	for _, name in NAMES do
		remotes[name] = folder:WaitForChild(name)
	end
	cached = remotes :: any
	return cached :: Remotes
end

return { get = get }
