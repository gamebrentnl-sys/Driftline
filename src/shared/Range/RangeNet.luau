--[[
	RangeNet

	Names shared by the range's server and client code (docs/specs/firing-range.md
	7.1, 7.3): the container folder, remotes, tags and attributes.

	  ReplicatedStorage.DriftlineRange            Folder (created by the server); attributes
	                                              Range_<Setting> (shared settings), Range_Leader (userId, 0 = none)
	    Remotes.RangeEvent                        RemoteEvent, server -> client
	                                              { kind = "Knock", ttk, tier, distance, damage }
	                                              { kind = "Notice", text }   a setting changed
	                                              { kind = "LeaderChanged", userId }
	    Remotes.RangeSet                          RemoteEvent, client -> server: (key: string, value: string)
	    Remotes.RangeAction                       RemoteEvent, client -> server: ("ResetDummies" | "TakeLead")
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RangeNet = {}

RangeNet.FolderName = "DriftlineRange"
RangeNet.RemotesName = "Remotes"
RangeNet.Remotes = {
	RangeEvent = "RangeEvent",
	RangeSet = "RangeSet",
	RangeAction = "RangeAction",
}

RangeNet.Actions = {
	RecoveryDrill = true,
	RestoreVitals = true,
	ResetDummies = true,
	TakeLead = true,
	InfiniteOn = true, -- personal: your own ammo setting (any player in the range)
	InfiniteOff = true,
	ResetKit = true, -- personal: empty your range inventory (otherwise it is kept)
}

-- ProximityPrompt on the range console (server creates it, the client opens the panel).
RangeNet.ConsolePromptName = "RangeConsolePrompt"
RangeNet.LegendPromptName = "RangeLegendPrompt" -- opens the legend select
RangeNet.BenchPromptName = "RangeBenchPrompt" -- opens the N bench (attachments)
-- Player attribute set by the server while the range inventory mode is on.
RangeNet.InfiniteAmmoAttribute = "RangeInfiniteAmmo"

RangeNet.Tags = {
	Dummy = "DriftlineRangeDummy", -- every range dummy (all groups)
	Target = "DriftlineTarget", -- abilities treat tagged models as enemies
	RangeTarget = "DriftlineRangeTarget", -- steel plates, silhouettes, carriage boards (client-only feedback)
}

RangeNet.Attributes = {
	Group = "RangeGroup", -- "Lane", "Yard" or "Coil"
	Distance = "RangeDistance", -- metres from the firing line (debug overlay only)
	Down = "RangeDown", -- true while knocked
}

-- Server: creates the folder and remotes once and returns them by name.
function RangeNet.ensureRemotes(): { [string]: RemoteEvent }
	local folder = ReplicatedStorage:FindFirstChild(RangeNet.FolderName)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = RangeNet.FolderName
		folder.Parent = ReplicatedStorage
	end
	local remotes = folder:FindFirstChild(RangeNet.RemotesName)
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = RangeNet.RemotesName
		remotes.Parent = folder
	end
	local result: { [string]: RemoteEvent } = {}
	for name in RangeNet.Remotes do
		local remote = remotes:FindFirstChild(name)
		if not remote then
			remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = remotes
		end
		result[name] = remote :: RemoteEvent
	end
	return result
end

-- Client: the DriftlineRange folder (holds the shared setting attributes).
function RangeNet.waitForFolder(timeout: number?): Instance?
	return ReplicatedStorage:WaitForChild(RangeNet.FolderName, timeout or 30)
end

-- Client: waits for one remote by name.
function RangeNet.waitForRemote(name: string, timeout: number?): RemoteEvent?
	local folder = RangeNet.waitForFolder(timeout)
	local remotes = folder and folder:WaitForChild(RangeNet.RemotesName, timeout or 30)
	local remote = remotes and remotes:WaitForChild(name, timeout or 30)
	return remote :: RemoteEvent?
end

return RangeNet
