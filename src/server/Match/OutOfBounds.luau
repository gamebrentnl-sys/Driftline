--[[
	OutOfBounds (server)

	Players outside the combat area (the boundary ridges above the cliff line,
	the sea, anything above the ceiling) get a 15 second countdown and are then
	eliminated. The countdown is the character attribute DriftlineOOBUntil (server
	time when they die); the client shows the warning from it. Stepping back in
	clears it. Players in the drop ship or skydiving are never checked.

	Boxes come from MapLayout.OutOfBounds. Server only: no remotes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapConfig = require(ReplicatedStorage.Shared.Map.MapConfig)
local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local CharacterAttributes = MatchShared.CharacterAttributes

local OutOfBounds = {}
OutOfBounds.__index = OutOfBounds

OutOfBounds.Attribute = "DriftlineOOBUntil"

function OutOfBounds.new(onEliminate: (any) -> ())
	local self = setmetatable({}, OutOfBounds)
	self._onEliminate = onEliminate
	self._nextCheck = 0
	return self
end

-- True if a local position (studs from the arena centre) is out of bounds.
function OutOfBounds.isOut(x: number, y: number, z: number): boolean
	for _, box in MapLayout.OutOfBounds do
		if MapLayout.insideBox(box, x, y, z) then
			return true
		end
	end
	return false
end

-- Call often; it only acts every MapConfig.OOB.CheckInterval seconds.
function OutOfBounds:update(now: number, combatants: { any })
	if now < self._nextCheck then
		return
	end
	self._nextCheck = now + MapConfig.OOB.CheckInterval
	local centre = MatchConfig.Map.Center
	for _, combatant in combatants do
		local model = combatant.model
		local root = model and model:FindFirstChild("HumanoidRootPart")
		if not (combatant.alive and root and root:IsA("BasePart")) then
			continue
		end
		local exempt = model:GetAttribute(CharacterAttributes.InShip) == true
			or model:GetAttribute(CharacterAttributes.Skydiving) == true
		local position = root.Position - centre
		if not exempt and OutOfBounds.isOut(position.X, position.Y, position.Z) then
			local deadline = model:GetAttribute(OutOfBounds.Attribute)
			if type(deadline) ~= "number" then
				model:SetAttribute(OutOfBounds.Attribute, now + MapConfig.OOB.Countdown)
			elseif now >= deadline then
				model:SetAttribute(OutOfBounds.Attribute, nil)
				self._onEliminate(combatant)
			end
		elseif model:GetAttribute(OutOfBounds.Attribute) ~= nil then
			model:SetAttribute(OutOfBounds.Attribute, nil)
		end
	end
end

return OutOfBounds
