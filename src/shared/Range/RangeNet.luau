--[[
	RangeNet

	Names shared by the range's server and client code (docs/specs/firing-range.md
	7.1, 7.3): the container folder, remotes, tags and attributes.

	  ReplicatedStorage.DriftlineRange            Folder (created by the server)
	    Remotes.RangeEvent                        RemoteEvent, server -> client
	                                              { kind = "Knock", ttk, tier, distance, damage }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RangeNet = {}

RangeNet.FolderName = "DriftlineRange"
RangeNet.RemotesName = "Remotes"
RangeNet.Remotes = {
	RangeEvent = "RangeEvent",
}

RangeNet.Tags = {
	Dummy = "DriftlineRangeDummy", -- every range dummy (all groups)
	Target = "DriftlineTarget", -- abilities treat tagged models as enemies
}

RangeNet.Attributes = {
	Group = "RangeGroup", -- "Lane", "Yard" or "Coil"
	Distance = "RangeDistance", -- metres from the firing line (debug overlay only)
	Down = "RangeDown", -- true while knocked
}

-- Server: creates the folder and remotes once and returns the RangeEvent remote.
function RangeNet.ensureRemotes(): RemoteEvent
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
	local event = remotes:FindFirstChild(RangeNet.Remotes.RangeEvent)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = RangeNet.Remotes.RangeEvent
		event.Parent = remotes
	end
	return event :: RemoteEvent
end

-- Client: waits for the RangeEvent remote.
function RangeNet.waitForEvent(timeout: number?): RemoteEvent?
	local folder = ReplicatedStorage:WaitForChild(RangeNet.FolderName, timeout or 30)
	local remotes = folder and folder:WaitForChild(RangeNet.RemotesName, timeout or 30)
	local event = remotes and remotes:WaitForChild(RangeNet.Remotes.RangeEvent, timeout or 30)
	return event :: RemoteEvent?
end

return RangeNet
