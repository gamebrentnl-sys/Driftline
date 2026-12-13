--[[
	Ring (server)

	Runs the ring schedule for one match and deals ring damage.

	The server publishes each phase as attributes on ReplicatedStorage.DriftlineMatch
	(the circle it moves from, the circle it moves to, and when the phase starts and
	ends). Clients draw the wall and the map ring from those numbers on their own, so
	nothing is sent every frame.

	Damage: every TickInterval seconds, each living combatant outside the current
	circle takes the round's damage through DamageInterface. Players still in the
	drop ship are skipped.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)
local DamageInterface = require(script.Parent.DamageInterface)

local CharacterAttributes = MatchShared.CharacterAttributes

local Ring = {}
Ring.__index = Ring

function Ring.new(folder: Folder, phases: { RingMath.Phase })
	local self = setmetatable({}, Ring)
	self._folder = folder
	self._phases = phases
	self._index = 0
	self._phaseStart = 0
	self._startedAt = 0
	self._nextTick = math.huge
	self._tickInterval = 1.5
	return self
end

function Ring:start(tickInterval: number)
	self._tickInterval = tickInterval
	self._startedAt = Workspace:GetServerTimeNow()
	self._nextTick = self._startedAt + tickInterval
	self:_enter(1, self._startedAt)
end

function Ring:_enter(index: number, startTime: number)
	self._index = index
	self._phaseStart = startTime
	local phase = self._phases[index]
	local folder = self._folder
	folder:SetAttribute("RingPhase", phase.kind)
	folder:SetAttribute("RingRound", phase.round)
	folder:SetAttribute("RingRounds", #self._phases // 2 - 1)
	folder:SetAttribute("RingDamage", phase.damage)
	folder:SetAttribute("RingPhaseStart", startTime)
	folder:SetAttribute("RingPhaseEnd", if phase.duration == math.huge then 0 else startTime + phase.duration)
	folder:SetAttribute("RingFromX", phase.from.center.X)
	folder:SetAttribute("RingFromZ", phase.from.center.Y)
	folder:SetAttribute("RingFromRadius", phase.from.radius)
	folder:SetAttribute("RingToX", phase.to.center.X)
	folder:SetAttribute("RingToZ", phase.to.center.Y)
	folder:SetAttribute("RingToRadius", phase.to.radius)
	folder:SetAttribute("RingActive", true)
end

function Ring:currentPhase(): RingMath.Phase
	return self._phases[self._index]
end

function Ring:currentCircle(now: number): RingMath.Circle
	return RingMath.circleAt(self:currentPhase(), now - self._phaseStart)
end

-- Advances phases. Returns the phase if a new one started this step.
function Ring:_advance(now: number): RingMath.Phase?
	local started = nil
	while true do
		local phase = self:currentPhase()
		local phaseEnd = self._phaseStart + phase.duration
		if now < phaseEnd or self._index >= #self._phases then
			break
		end
		self:_enter(self._index + 1, phaseEnd)
		started = self:currentPhase()
	end
	return started
end

--[[
	Call often (a few times per second). combatants: the living ones.
	onDamaged(combatant) is called after each ring hit.
	Returns the phase if a new one started.
]]
function Ring:update(now: number, combatants: { any }, onDamaged: (any) -> ()): RingMath.Phase?
	local started = self:_advance(now)

	while now >= self._nextTick do
		self._nextTick += self._tickInterval
		local phase = self:currentPhase()
		local circle = self:currentCircle(now)
		for _, combatant in combatants do
			local model = combatant.model
			local root = model and model:FindFirstChild("HumanoidRootPart")
			if
				combatant.alive
				and root
				and root:IsA("BasePart")
				and model:GetAttribute(CharacterAttributes.InShip) ~= true
				and RingMath.isOutside(RingMath.flat(root.Position), circle)
			then
				combatant.lastRingDamage = now
				DamageInterface.applyRingDamage(model, phase.damage)
				onDamaged(combatant)
			end
		end
	end

	return started
end

function Ring:stop()
	self._folder:SetAttribute("RingActive", false)
end

return Ring
