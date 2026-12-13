--[[
	GunplayNet

	Names of the RemoteEvents gunplay uses, and the collision groups that keep
	bullets hitting hitboxes and the world but never the visible character parts.
	The server creates everything; clients wait for it.

	Client -> server
	  Equip(weaponId)
	  Reload(weaponId)
	  Fire(weaponId, shotId, fireTime, origin, directions, fireMode)
	  Hit({ { shotId, pellet, hitPart, hitPosition, flightTime }, ... })

	Server -> client
	  ShotFired(shooter, weaponId, origin, directions)     unreliable, to players within 600 m, for tracers
	  HitConfirmed({ result, ... })                        to the shooter
	  DamageTaken(amount, fromPosition, shieldBroken)       to the victim
	  AmmoCorrected(weaponId, ammo)                        when client and server disagree
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunplayNet = {}

GunplayNet.FolderName = "GunplayRemotes"
GunplayNet.RemoteNames = {
	"Equip",
	"Reload",
	"Fire",
	"Hit",
	"ShotFired",
	"HitConfirmed",
	"DamageTaken",
	"AmmoCorrected",
	"SetAttachments",
	"Rejected",
	"AttachmentsApplied",
}

GunplayNet.CollisionGroups = {
	Characters = "DriftlineCharacters", -- visible character parts
	Hitboxes = "DriftlineHitboxes", -- invisible hit zones
	Bullets = "DriftlineBullets", -- used by bullet raycasts: hits world + hitboxes
	WorldOnly = "DriftlineWorldOnly", -- used by the server's wall check: hits world only
	Effects = "DriftlineEffects", -- tracers, viewmodel, impact sparks
}

-- Cosmetic-only remotes: an UnreliableRemoteEvent (may drop or reorder, never
-- queues behind gameplay traffic). Never use these for anything that changes state.
GunplayNet.Unreliable = {
	ShotFired = true,
}

-- Ability deployables (gates, posts, walls) carry this CollectionService tag.
-- Bullets that hit them report the hit so the server can damage them.
GunplayNet.DeployableTag = "DriftlineDeployable"

-- Returns the remotes table (name -> RemoteEvent). Creates them on the server.
function GunplayNet.get(): { [string]: RemoteEvent }
	local folder
	if RunService:IsServer() then
		folder = ReplicatedStorage:FindFirstChild(GunplayNet.FolderName)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = GunplayNet.FolderName
			folder.Parent = ReplicatedStorage
		end
		for _, name in GunplayNet.RemoteNames do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new(
					if GunplayNet.Unreliable[name] then "UnreliableRemoteEvent" else "RemoteEvent"
				)
				remote.Name = name
				remote.Parent = folder
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild(GunplayNet.FolderName)
	end

	local remotes = {}
	for _, name in GunplayNet.RemoteNames do
		remotes[name] = folder:WaitForChild(name) :: RemoteEvent
	end
	return remotes
end

return GunplayNet
