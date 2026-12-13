--[[
	StanceService

	Keeps each character's hitboxes in step with its visible crouch or slide
	(Shared.Characters.StanceHitboxes): a few times a second it reads the pose the
	client reported (DLPose, relayed and clamped by PoseRelay), checks it against the
	character's real horizontal speed, and lowers or restores the head, torso and arm
	hitboxes (Hitboxes.setStance). Lag compensation reads the boxes' current place,
	so validation uses the same crouched boxes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PoseNet = require(ReplicatedStorage.Shared.Characters.PoseNet)
local StanceHitboxes = require(ReplicatedStorage.Shared.Characters.StanceHitboxes)
local Hitboxes = require(script.Parent.Parent.Gunplay.Hitboxes)

local StanceService = {}
StanceService.Interval = 0.1
StanceService.DropAttribute = "DLStanceDrop" -- what the server applied (for tests and debugging)

-- One update for one character. Returns the drop in effect.
function StanceService.update(character: Model): number
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return 0
	end
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local drop = StanceHitboxes.dropFor(character:GetAttribute(PoseNet.PoseAttribute), speed)
	if character:GetAttribute(StanceService.DropAttribute) ~= drop then
		character:SetAttribute(StanceService.DropAttribute, drop)
		Hitboxes.setStance(character, drop)
	end
	return drop
end

function StanceService.start()
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if character and character:FindFirstChild(Hitboxes.FolderName) then
					StanceService.update(character)
				end
			end
			task.wait(StanceService.Interval)
		end
	end)
end

return StanceService
