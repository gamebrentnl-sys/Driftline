--[[
	Redeploy (server)

	Starts a skydive for one player at a position: the balloon launch. It uses
	the same hand-off as the drop ship (MovementHandoff "Skydive" and the
	DriftlineSkydiving character attribute), so the client's SkydiveClient flies
	it with no changes, and the HUD shows altitude and speed as usual.

	The drop ship only tracks its own skydivers and only exists during a match,
	so redeploy skydives are tracked here:
	  - the client reports Landed through the match remote; MatchService hands
	    it to Redeploy.finish when Redeploy.isActive(player);
	  - every 0.5 s a skydiver standing on something (or past MaxSkydiveTime)
	    is finished anyway, like DropShip:_checkSkydivers.

	Squad follow: Redeploy.start(player, launch, leader) links the player to
	leader as a follower (PlayerAttributes.FollowLeader), exactly like the
	jumpmaster link in the drop ship; X on the client breaks off.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)

local CharacterAttributes = MatchShared.CharacterAttributes
local PlayerAttributes = MatchShared.PlayerAttributes

local CHECK_INTERVAL = 0.5
local TELEPORT_IF_FARTHER = 12 -- studs: only move the root when it isn't at the launch point already

local Redeploy = {}

type Diver = {
	character: Model,
	root: BasePart,
	startedAt: number,
}

local divers: { [Player]: Diver } = {}
local started = false

function Redeploy.isActive(player: Player): boolean
	return divers[player] ~= nil
end

-- Ends a redeploy skydive and hands the character back to movement.
function Redeploy.finish(player: Player)
	local diver = divers[player]
	if not diver then
		return
	end
	divers[player] = nil
	local character = diver.character
	if character.Parent and character:GetAttribute(CharacterAttributes.Skydiving) == true then
		character:SetAttribute(CharacterAttributes.Skydiving, false)
		MovementHandoff.set(character, nil)
	end
	if player.Parent then
		player:SetAttribute(PlayerAttributes.FollowLeader, 0)
	end
end

--[[
	Starts the skydive. launch: world position at the top of the balloon.
	leader (optional): a squadmate who launched first; this player follows them.
	Returns false when the player can't skydive now.
]]
function Redeploy.start(player: Player, launch: Vector3, leader: Player?): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return false
	end
	if character:GetAttribute(CharacterAttributes.Skydiving) == true then
		return false
	end
	if (root.Position - launch).Magnitude > TELEPORT_IF_FARTHER then
		-- Timed out below the top (lag): put them at the launch point.
		root.CFrame = CFrame.new(launch) * root.CFrame.Rotation
	end
	-- Same as the drop ship's eject: the client must own the root to fly it.
	pcall(function()
		root:SetNetworkOwner(player)
	end)
	-- A fresh stamp tells the client this is a new skydive (SkydiveClient).
	character:SetAttribute("DriftlineSkydiveStartedAt", Workspace:GetServerTimeNow())
	character:SetAttribute(CharacterAttributes.Skydiving, true)
	MovementHandoff.set(character, "Skydive")
	local follow = 0
	if leader and leader ~= player and divers[leader] then
		follow = leader.UserId
	end
	player:SetAttribute(PlayerAttributes.FollowLeader, follow)
	divers[player] = { character = character, root = root, startedAt = Workspace:GetServerTimeNow() }
	return true
end

local function check()
	local now = Workspace:GetServerTimeNow()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for player, diver in divers do
		local root = diver.root
		if not root.Parent or player.Parent ~= Players or player.Character ~= diver.character then
			divers[player] = nil
			continue
		end
		-- Someone else ended it (elimination, match end).
		if diver.character:GetAttribute(CharacterAttributes.Skydiving) ~= true then
			divers[player] = nil
			player:SetAttribute(PlayerAttributes.FollowLeader, 0)
			continue
		end
		params.FilterDescendantsInstances = { diver.character }
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params)
		local settled = hit ~= nil and math.abs(root.AssemblyLinearVelocity.Y) < 4
		if settled or now - diver.startedAt > MatchConfig.Skydive.MaxSkydiveTime then
			Redeploy.finish(player)
		end
	end
end

function Redeploy.startLoop()
	if started then
		return
	end
	started = true
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			check()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		divers[player] = nil
	end)
end

return Redeploy
