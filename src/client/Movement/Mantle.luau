--[[
	Mantle

	Wall climb and ledge vault, driven by raycasts:
	1. A forward ray from the root finds a wall you are facing.
	2. A downward ray from just past the wall face finds the top of the ledge.
	3. A short upward ray checks there is room to stand on the ledge.

	If the ledge is within reach, you vault onto it. If the wall is taller, you
	climb upward until the ledge comes within reach, the height cap is used up,
	or the climb times out and you fall off.
]]

local MovementMath = require(game:GetService("ReplicatedStorage").Shared.MovementMath)

local STANDING_CLEARANCE = 4.5 -- studs of headroom needed above a ledge
local SAFETY_TIMEOUT = 2.5 -- seconds; a mantle never lasts longer than this

local Mantle = {}
Mantle.__index = Mantle

function Mantle.new(config)
	local self = setmetatable({}, Mantle)
	self._config = config
	self.phase = nil :: string? -- "Climb" | "VaultUp" | "VaultOver" | nil
	self._timer = 0
	self._phaseTimer = 0
	self._ledge = nil :: Vector3?
	self._wallNormal = Vector3.zero
	return self
end

function Mantle:isActive(): boolean
	return self.phase ~= nil
end

-- True during the final pull-up over the ledge (where superglides and mantle jumps happen).
-- True while climbing up a wall (not yet vaulting over the top).
function Mantle:isClimbing(): boolean
	return self.phase == "Climb"
end

function Mantle:isVaulting(): boolean
	return self.phase == "VaultUp" or self.phase == "VaultOver"
end

function Mantle:cancel()
	self.phase = nil
	self._ledge = nil
end

-- Finds a wall straight ahead. Returns the raycast result or nil.
function Mantle:_findWall(rootPosition: Vector3, look: Vector3, params: RaycastParams): RaycastResult?
	local result = workspace:Raycast(rootPosition, look * self._config.MantleCheckDistance, params)
	if not result then
		return nil
	end
	local normal = result.Normal
	-- Must be a mostly vertical surface that faces us.
	if math.abs(normal.Y) > 0.35 then
		return nil
	end
	if MovementMath.flatten(normal).Unit:Dot(-look) < 0.5 then
		return nil
	end
	return result
end

-- Looks for a standable ledge top between feetY and feetY + maxAbove.
function Mantle:_findLedge(
	wall: RaycastResult,
	feetY: number,
	maxAbove: number,
	params: RaycastParams
): Vector3?
	local inward = -MovementMath.flatten(wall.Normal).Unit
	local probe = wall.Position + inward * 1.2
	local topY = feetY + maxAbove + 0.5
	local bottomY = feetY + 0.3
	if topY <= bottomY then
		return nil
	end
	local origin = Vector3.new(probe.X, topY, probe.Z)
	local result = workspace:Raycast(origin, Vector3.new(0, bottomY - topY, 0), params)
	if not result or result.Normal.Y < 0.7 then
		return nil
	end
	-- Room to stand up there?
	local blocked = workspace:Raycast(
		result.Position + Vector3.new(0, 0.1, 0),
		Vector3.yAxis * STANDING_CLEARANCE,
		params
	)
	if blocked then
		return nil
	end
	return result.Position
end

--[[
	Tries to start a mantle. ctx fields:
	  rootPosition, look (flat unit), feetY, groundY (feet height when you left the ground),
	  params (RaycastParams that exclude the character),
	  canClimb (false once you've used your one wall climb for this jump),
	  verticalVelocity
]]
function Mantle:tryStart(ctx): boolean
	local config = self._config
	local wall = self:_findWall(ctx.rootPosition, ctx.look, ctx.params)
	if not wall then
		return false
	end

	local climbedSoFar = ctx.feetY - ctx.groundY
	local reachLeft = config.WallClimbMaxHeight - climbedSoFar
	if reachLeft <= 0.5 then
		return false
	end

	self._wallNormal = MovementMath.flatten(wall.Normal).Unit
	self._timer = 0
	self._phaseTimer = 0

	local ledge = self:_findLedge(wall, ctx.feetY, math.min(config.MantleReach, reachLeft), ctx.params)
	if ledge then
		self._ledge = ledge
		self.phase = "VaultUp"
		return true
	end

	-- No ledge within reach yet: climb if there is height budget left.
	-- Like Apex: one climb per jump, and not when you're already falling fast.
	if
		ctx.canClimb
		and reachLeft > config.MantleReach
		and ctx.verticalVelocity > -config.WallClimbMaxFallSpeed
	then
		self.phase = "Climb"
		return true
	end
	return false
end

--[[
	Advances the mantle. Returns (velocity, finished, exitVelocity).
	velocity is the full root velocity to apply this frame.
	When finished is true, exitVelocity is what the character should keep.
]]
function Mantle:update(dt: number, ctx): (Vector3, boolean, Vector3)
	local config = self._config
	self._timer += dt
	self._phaseTimer += dt

	if self._timer > SAFETY_TIMEOUT then
		self:cancel()
		return Vector3.zero, true, Vector3.zero
	end

	if self.phase == "Climb" then
		local wall = self:_findWall(ctx.rootPosition, ctx.look, ctx.params)
		local climbedSoFar = ctx.feetY - ctx.groundY
		if
			not wall
			or not ctx.holdingForward
			or self._phaseTimer > config.WallClimbMaxTime
			or climbedSoFar > config.WallClimbMaxHeight - config.MantleReach + 0.5
		then
			-- Lost the wall, let go, or ran out of climb: drop off, pushed slightly away.
			local away = self._wallNormal * 3
			self:cancel()
			return Vector3.zero, true, Vector3.new(away.X, math.min(ctx.velocity.Y, 2), away.Z)
		end
		self._wallNormal = MovementMath.flatten(wall.Normal).Unit

		local reachLeft = config.WallClimbMaxHeight - climbedSoFar
		local ledge = self:_findLedge(wall, ctx.feetY, math.min(config.MantleReach, reachLeft), ctx.params)
		if ledge then
			self._ledge = ledge
			self.phase = "VaultUp"
			self._phaseTimer = 0
		else
			-- Keep climbing, pressed lightly into the wall.
			-- Climb speed fades toward the end, like Apex's climb.
			local fade = 1
				- config.WallClimbSpeedFade * math.clamp(self._phaseTimer / config.WallClimbMaxTime, 0, 1)
			local velocity = Vector3.yAxis * config.WallClimbSpeed * fade - self._wallNormal * 2
			return velocity, false, Vector3.zero
		end
	end

	local ledge = self._ledge :: Vector3
	if self.phase == "VaultUp" then
		-- Rise until the feet clear the ledge.
		if ctx.feetY >= ledge.Y + 0.25 then
			self.phase = "VaultOver"
			self._phaseTimer = 0
		else
			local riseNeeded = ledge.Y + 0.25 - ctx.feetY
			local upSpeed =
				math.max(config.WallClimbSpeed, riseNeeded / math.max(config.MantleVaultTime * 0.6, dt))
			return Vector3.yAxis * upSpeed - self._wallNormal * 1, false, Vector3.zero
		end
	end

	-- VaultOver: move forward onto the ledge.
	local targetRoot = Vector3.new(ledge.X, ctx.feetY, ledge.Z) - self._wallNormal * 0.8
	local toTarget = MovementMath.flatten(targetRoot - ctx.rootPosition)
	local remaining = math.max(config.MantleVaultTime * 0.4 - self._phaseTimer, dt)
	if toTarget.Magnitude < 0.4 or self._phaseTimer > config.MantleVaultTime then
		self:cancel()
		return Vector3.zero, true, -self._wallNormal * config.MantleExitSpeed
	end
	local velocity = toTarget / remaining
	velocity = MovementMath.clampMagnitude(velocity, 40) + Vector3.yAxis * 2
	return velocity, false, Vector3.zero
end

return Mantle
