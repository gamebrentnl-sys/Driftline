--[[
	MovementMath

	Pure helper functions for the movement controller. Nothing in here touches
	the character or the world, so these can later run inside a server-authority
	simulation step unchanged.
]]

local MovementMath = {}

-- Removes the vertical part of a vector.
function MovementMath.flatten(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Returns a unit vector, or zero if the vector is (almost) zero.
function MovementMath.safeUnit(v: Vector3): Vector3
	local m = v.Magnitude
	if m < 1e-4 then
		return Vector3.zero
	end
	return v / m
end

-- Shortens a vector so it is no longer than maxLength.
function MovementMath.clampMagnitude(v: Vector3, maxLength: number): Vector3
	local m = v.Magnitude
	if m > maxLength and m > 0 then
		return v * (maxLength / m)
	end
	return v
end

-- Frame-rate independent smoothing factor for exponential lerps.
function MovementMath.smoothAlpha(sharpness: number, dt: number): number
	return 1 - math.exp(-sharpness * dt)
end

--[[
	Ground movement: accelerate horizontal velocity toward the target velocity.
	Uses a gentler rate when you are faster than the target in the same direction,
	so landing from a fast jump bleeds speed instead of stopping dead.
]]
function MovementMath.groundStep(
	velocity: Vector3,
	target: Vector3,
	accel: number,
	decel: number,
	overspeedDecel: number,
	dt: number
): Vector3
	local diff = target - velocity
	local speed = velocity.Magnitude
	local targetSpeed = target.Magnitude
	local sameDirection = MovementMath.safeUnit(velocity):Dot(MovementMath.safeUnit(target))
	local rate = decel -- stopping, or turning against current velocity
	if targetSpeed > 1e-3 and sameDirection >= 0 then
		if speed <= targetSpeed then
			rate = accel
		elseif sameDirection > 0.8 then
			-- Moving the same way but too fast: shed speed gently.
			rate = overspeedDecel
		end
	end
	return velocity + MovementMath.clampMagnitude(diff, rate * dt)
end

--[[
	Air strafing (Quake-style air acceleration).
	You can only add speed along wishDir up to wishSpeed, which bends your path
	when you hold a direction sideways to your velocity. softCap stops strafing
	from raising speed above max(softCap, current speed).
]]
function MovementMath.airStep(
	velocity: Vector3,
	wishDir: Vector3,
	wishSpeed: number,
	accel: number,
	softCap: number,
	dt: number
): Vector3
	if wishDir.Magnitude < 1e-3 then
		return velocity
	end
	local currentAlongWish = velocity:Dot(wishDir)
	local addSpeed = wishSpeed - currentAlongWish
	if addSpeed <= 0 then
		return velocity
	end
	local accelSpeed = math.min(accel * wishSpeed * dt, addSpeed)
	local newVelocity = velocity + wishDir * accelSpeed

	local oldSpeed = velocity.Magnitude
	local newSpeed = newVelocity.Magnitude
	local limit = math.max(softCap, oldSpeed)
	if newSpeed > limit then
		newVelocity = newVelocity * (limit / newSpeed)
	end
	return newVelocity
end

--[[
	Acceleration that a slope adds to a slide, as a horizontal vector.
	Projects gravity onto the ground plane: g - n * (g · n).
	Downhill this speeds you up, uphill it slows you down.
]]
function MovementMath.slopeAcceleration(groundNormal: Vector3, gravity: number): Vector3
	local g = Vector3.new(0, -gravity, 0)
	local alongSlope = g - groundNormal * g:Dot(groundNormal)
	return MovementMath.flatten(alongSlope)
end

--[[
	How much of a move along a slope is horizontal (cos of the slope angle in
	the move direction). Used to raise WalkSpeed so horizontal speed stays the
	same on slopes. Never below 0.5, to stay sane on near-vertical surfaces.
]]
function MovementMath.horizontalFractionOnSlope(direction: Vector3, normal: Vector3): number
	local alongSurface = direction - normal * direction:Dot(normal)
	local unit = MovementMath.safeUnit(alongSurface)
	if unit.Magnitude < 0.5 then
		return 1
	end
	return math.max(MovementMath.flatten(unit).Magnitude, 0.5)
end

--[[
	Vertical speed needed to follow a surface while moving with this horizontal
	velocity (from v · n = 0). Negative when the move goes downhill.
]]
function MovementMath.verticalSpeedOnSurface(horizontal: Vector3, normal: Vector3): number
	if normal.Y < 1e-3 then
		return 0
	end
	return -(horizontal.X * normal.X + horizontal.Z * normal.Z) / normal.Y
end

-- Rotates a horizontal vector toward a target direction by at most maxRadians.
function MovementMath.rotateToward(v: Vector3, targetDir: Vector3, maxRadians: number): Vector3
	local speed = v.Magnitude
	if speed < 1e-3 or targetDir.Magnitude < 1e-3 then
		return v
	end
	local from = v / speed
	local to = MovementMath.safeUnit(targetDir)
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	if angle < 1e-4 then
		return v
	end
	local t = math.min(1, maxRadians / angle)
	-- Signed rotation around the up axis.
	local sign = if from:Cross(to).Y >= 0 then 1 else -1
	local turn = CFrame.fromAxisAngle(Vector3.yAxis, sign * angle * t)
	return turn:VectorToWorldSpace(from) * speed
end

return MovementMath
