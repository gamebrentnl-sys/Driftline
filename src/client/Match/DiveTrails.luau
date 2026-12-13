--[[
	DiveTrails (client visuals)

	A trail behind every skydiver: your squad in its slot colours, everyone else in
	warm white (enemy drop lines are fair information, like in Apex). Removed when
	the dive ends. On the Low graphics tier only your own squad gets trails, with a
	shorter life.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local A = MatchShared.PlayerAttributes
local TRAIL_NAME = "DriftlineDiveTrail"
local CHECK_INTERVAL = 0.25

local DiveTrails = {}
DiveTrails.__index = DiveTrails

function DiveTrails.new()
	local self = setmetatable({}, DiveTrails)
	self._player = Players.LocalPlayer
	self._elapsed = 0
	return self
end

local function isLow(player: Player): boolean
	local tier = player:GetAttribute("DriftlineQuality") or player:GetAttribute("DriftlineGraphicsTier")
	return tier == "Low"
end

local function removeTrail(root: BasePart)
	for _, name in { TRAIL_NAME, TRAIL_NAME .. "A", TRAIL_NAME .. "B" } do
		local found = root:FindFirstChild(name)
		if found then
			found:Destroy()
		end
	end
end

local function addTrail(root: BasePart, color: Color3, lifetime: number, startAlpha: number)
	local a = Instance.new("Attachment")
	a.Name = TRAIL_NAME .. "A"
	a.Position = Vector3.new(-1.2, 0, 0)
	a.Parent = root
	local b = Instance.new("Attachment")
	b.Name = TRAIL_NAME .. "B"
	b.Position = Vector3.new(1.2, 0, 0)
	b.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = TRAIL_NAME
	trail.Attachment0 = a
	trail.Attachment1 = b
	trail.Color = ColorSequence.new(color)
	trail.Lifetime = lifetime
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new(startAlpha, 1)
	trail.WidthScale = NumberSequence.new(MatchConfig.Trails.Width / 2.4, 0)
	trail.Parent = root
end

function DiveTrails:_scan()
	local mySquad = self._player:GetAttribute(A.SquadId) or 0
	local low = isLow(self._player) or HudStyle.reducedEffects()
	local trails = MatchConfig.Trails
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local diving = character:GetAttribute(MatchShared.CharacterAttributes.Skydiving) == true
			local has = root:FindFirstChild(TRAIL_NAME) ~= nil
			local ownSquad = mySquad ~= 0 and other:GetAttribute(A.SquadId) == mySquad
			local wanted = diving and (ownSquad or not low)
			if wanted and not has then
				if ownSquad then
					local slot = other:GetAttribute(A.SquadSlot) or 1
					local color = HudStyle.Colors.Squad[((slot - 1) % #HudStyle.Colors.Squad) + 1]
					addTrail(root, color, trails.OwnLifetime * (if low then 0.5 else 1), 0.2)
				else
					addTrail(root, trails.EnemyColor, trails.EnemyLifetime, 0.5)
				end
			elseif has and not wanted then
				removeTrail(root)
			end
		end
	end
end

function DiveTrails:start()
	RunService.Heartbeat:Connect(function(dt)
		self._elapsed += dt
		if self._elapsed >= CHECK_INTERVAL then
			self._elapsed = 0
			self:_scan()
		end
	end)
end

return DiveTrails
