--[[
	PoseNet

	Replicates the little bit of movement state other clients need to pose a
	character in third person: the movement state (Slide, Crouch, ...) and the
	aim pitch. Purely cosmetic: nothing in gameplay reads these values.

	Client -> server: UnreliableRemoteEvent `DriftlinePose` (stateCode, pitch),
	sent only on change and at most SendRate times per second.
	Server -> everyone: character attributes `DLPose` (string) and `DLAim`
	(radians, + = looking up), validated and clamped on the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PoseNet = {}

PoseNet.RemoteName = "DriftlinePose"
PoseNet.PoseAttribute = "DLPose"
PoseNet.AimAttribute = "DLAim"
PoseNet.SendRate = 12 -- per second, max
PoseNet.ServerMaxRate = 30 -- per second; extra packets are dropped
PoseNet.MaxPitch = math.rad(80)
PoseNet.PitchStep = math.rad(2) -- resend when pitch moved this much

-- Order matters: the index is what goes over the wire.
PoseNet.States = { "Ground", "Sprint", "Crouch", "Slide", "Air", "Mantle" }
PoseNet.Codes = {} :: { [string]: number }
for index, name in PoseNet.States do
	PoseNet.Codes[name] = index
end

function PoseNet.remote(): UnreliableRemoteEvent
	if RunService:IsServer() then
		local remote = ReplicatedStorage:FindFirstChild(PoseNet.RemoteName)
		if not remote then
			remote = Instance.new("UnreliableRemoteEvent")
			remote.Name = PoseNet.RemoteName
			remote.Parent = ReplicatedStorage
		end
		return remote :: UnreliableRemoteEvent
	end
	return ReplicatedStorage:WaitForChild(PoseNet.RemoteName) :: UnreliableRemoteEvent
end

return PoseNet
