--[[
	CameraEffects

	Camera "feel" layered on top of Roblox's first-person camera:
	- FOV widens when sprinting, more when sliding, and a bit more at high speed.
	- Camera drops when crouching or sliding (via Humanoid.CameraOffset).
	- Tilt (roll) while sliding and a small lean when strafing.
	- Head bob tied to your step rhythm on the ground.
	- A short dip when you land from a fall.

	Must run every frame right after the default camera has updated, because the
	default camera rebuilds its CFrame each frame (so roll and bob never stack up).
]]

local Players = game:GetService("Players")

local MovementMath = require(game:GetService("ReplicatedStorage").Shared.MovementMath)

-- Share of head bob, tilt and landing dip kept with "Reduce camera motion" on
-- (player setting DL_ReducedMotion).
local REDUCED_MOTION_SCALE = 0.2

local CameraEffects = {}
CameraEffects.__index = CameraEffects

function CameraEffects.new(config)
	local self = setmetatable({}, CameraEffects)
	self._config = config
	self._fov = config.BaseFieldOfView
	self._cameraDrop = 0
	self._roll = 0
	self._bobPhase = 0
	self._bobWeight = 0
	self._landingDip = 0
	return self
end

-- Call when the character lands. fallSpeed is the downward speed at impact (positive).
function CameraEffects:onLanded(fallSpeed: number)
	local config = self._config
	self._landingDip =
		math.max(self._landingDip, math.min(fallSpeed * config.LandingDipPerSpeed, config.LandingDipMax))
end

function CameraEffects:reset()
	self._fov = self._config.BaseFieldOfView
	self._cameraDrop = 0
	self._roll = 0
	self._bobPhase = 0
	self._bobWeight = 0
	self._landingDip = 0
end

--[[
	info fields:
	  state ("Ground" | "Slide" | "Air" | "Mantle"), sprinting, crouching, grounded,
	  horizontalSpeed, localVelocity (velocity in camera space)
]]
function CameraEffects:update(dt: number, camera: Camera, humanoid: Humanoid, info)
	local config = self._config
	local sliding = info.state == "Slide"

	-- Field of view.
	local targetFov = config.BaseFieldOfView
	if sliding then
		targetFov += config.SlideFieldOfViewBonus
	elseif info.sprinting then
		targetFov += config.SprintFieldOfViewBonus
	end
	local extraSpeed = math.max(0, info.horizontalSpeed - config.SprintSpeed)
	targetFov = math.min(targetFov + extraSpeed * config.FieldOfViewPerExtraSpeed, config.MaxFieldOfView)
	self._fov += (targetFov - self._fov) * MovementMath.smoothAlpha(config.FieldOfViewSmoothing, dt)
	camera.FieldOfView = self._fov

	-- Camera height (crouch / slide).
	local targetDrop = 0
	if sliding then
		targetDrop = config.SlideCameraDrop
	elseif info.crouching then
		targetDrop = config.CrouchCameraDrop
	end
	self._cameraDrop += (targetDrop - self._cameraDrop) * MovementMath.smoothAlpha(
		config.CameraHeightSmoothing,
		dt
	)
	humanoid.CameraOffset = Vector3.new(0, -self._cameraDrop, 0)

	-- Roll: slide tilt plus a lean into strafes.
	local targetRoll = 0
	if sliding then
		targetRoll += math.rad(config.SlideTiltDegrees)
	end
	local strafeAmount = math.clamp(info.localVelocity.X / config.SprintSpeed, -1, 1)
	targetRoll -= strafeAmount * math.rad(config.StrafeTiltDegrees)
	self._roll += (targetRoll - self._roll) * MovementMath.smoothAlpha(config.TiltSmoothing, dt)

	-- Head bob: only when running on the ground (not sliding).
	local bobbing = info.grounded and not sliding and info.horizontalSpeed > 1
	local targetWeight = 0
	if bobbing then
		targetWeight = math.clamp(info.horizontalSpeed / config.SprintSpeed, 0, 1.2)
		if info.sprinting then
			targetWeight *= config.HeadBobSprintMultiplier
		end
		self._bobPhase += info.horizontalSpeed * config.HeadBobRadiansPerStud * dt
	end
	self._bobWeight += (targetWeight - self._bobWeight) * MovementMath.smoothAlpha(10, dt)
	local bobX = math.cos(self._bobPhase) * config.HeadBobHorizontal * self._bobWeight
	local bobY = -math.abs(math.sin(self._bobPhase)) * config.HeadBobVertical * self._bobWeight

	-- Landing dip recovers smoothly.
	self._landingDip -= self._landingDip * MovementMath.smoothAlpha(config.LandingDipRecovery, dt)

	local player = Players.LocalPlayer
	local motion = if player and player:GetAttribute("DL_ReducedMotion") == true
		then REDUCED_MOTION_SCALE
		else 1
	camera.CFrame = camera.CFrame
		* CFrame.new(bobX * motion, (bobY - self._landingDip) * motion, 0)
		* CFrame.Angles(0, 0, self._roll * motion)
end

return CameraEffects
