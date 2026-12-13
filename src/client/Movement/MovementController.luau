--[[
	MovementController

	The custom first-person movement controller. It keeps the default Humanoid
	(for collisions, steps, slopes and animations) but decides the horizontal
	velocity itself every frame, then hands it to the Humanoid as a direction
	plus a speed. That gives full control over acceleration, slides, momentum
	and air strafing while staying compatible with normal Roblox characters.

	States:
	  Ground  - walking, sprinting or crouch-walking
	  Slide   - sliding; friction, slope acceleration and light steering
	  Air     - jumping or falling; momentum kept, limited air strafing
	  Mantle  - wall climb or ledge vault (see Mantle.luau)

	Networking note: this runs on the client, which owns its character physics
	by default. See the README for the plan to move it to Server Authority.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementMath = require(ReplicatedStorage.Shared.MovementMath)
local MovementInput = require(script.Parent.MovementInput)
local Mantle = require(script.Parent.Mantle)
local CameraEffects = require(script.Parent.CameraEffects)
local DebugHud = require(script.Parent.DebugHud)

local flatten = MovementMath.flatten
local safeUnit = MovementMath.safeUnit

local RENDER_STEP_NAME = "DriftlineMovement"

local MovementController = {}
MovementController.__index = MovementController

function MovementController.new(player: Player, config)
	local self = setmetatable({}, MovementController)
	self._player = player
	self._config = config
	self._input = MovementInput.new(config)
	self._mantle = Mantle.new(config)
	self._cameraEffects = CameraEffects.new(config)
	self._hud = if config.ShowDebugHud then DebugHud.new(player) else nil

	self._character = nil :: Model?
	self._humanoid = nil :: Humanoid?
	self._root = nil :: BasePart?
	self._rayParams = RaycastParams.new()
	self._rayParams.FilterType = Enum.RaycastFilterType.Exclude

	self:_resetState()
	return self
end

function MovementController:_resetState()
	self.state = "Ground"
	self.sprinting = false
	self.crouching = false
	self._slideTime = 0
	self._slideAirTime = 0
	self._slideVelocity = Vector3.zero
	self._lastSlideBoost = -math.huge
	self._groundFeetY = 0
	self._wasGrounded = true
	self._lastVerticalVelocity = 0
	self._pendingHorizontal = nil :: Vector3?
	self._pendingRootVelocity = nil :: Vector3?
	self._mantle:cancel()
	self._cameraEffects:reset()
end

function MovementController:start()
	local function onCharacter(character: Model)
		self:_setupCharacter(character)
	end
	if self._player.Character then
		onCharacter(self._player.Character)
	end
	self._player.CharacterAdded:Connect(onCharacter)

	-- Run right after the default camera updates, so camera effects layer on top.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		self._pendingRootVelocity = nil
		self:_step(dt)
	end)
	self._preSimulation = RunService.PreSimulation:Connect(function()
		self:_applyPending()
	end)
end

function MovementController:_setupCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self._character = character
	self._humanoid = humanoid
	self._root = root
	self._rayParams.FilterDescendantsInstances = { character }

	humanoid.UseJumpPower = false
	humanoid.JumpHeight = self._config.JumpHeight
	humanoid.WalkSpeed = self._config.WalkSpeed
	-- The default ladder climbing would fight our wall climb.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)

	self:_resetState()
	self._groundFeetY = self:_feetY()
end

function MovementController:_feetY(): number
	local root = self._root :: BasePart
	local humanoid = self._humanoid :: Humanoid
	return root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
end

function MovementController:_groundNormal(): Vector3
	local root = self._root :: BasePart
	local humanoid = self._humanoid :: Humanoid
	local length = humanoid.HipHeight + root.Size.Y / 2 + 2
	local result = workspace:Raycast(root.Position, Vector3.new(0, -length, 0), self._rayParams)
	return if result then result.Normal else Vector3.yAxis
end

-- Hands a horizontal velocity to the Humanoid as direction + speed.
function MovementController:_applyHorizontal(velocity: Vector3)
	self._pendingHorizontal = velocity
	self:_applyPending()
end

-- Applies the latest movement decision. Also runs right before physics each
-- frame (PreSimulation), so the default control scripts cannot overwrite it.
function MovementController:_applyPending()
	local humanoid = self._humanoid
	local velocity = self._pendingHorizontal
	if not humanoid or not velocity then
		return
	end
	local speed = velocity.Magnitude
	if speed > 0.05 then
		humanoid.WalkSpeed = speed
		humanoid:Move(velocity / speed, false)
	else
		humanoid.WalkSpeed = self._config.WalkSpeed
		humanoid:Move(Vector3.zero, false)
	end
	local root = self._root
	if self._pendingRootVelocity and root then
		root.AssemblyLinearVelocity = self._pendingRootVelocity
	end
end

function MovementController:_startSlide(velocity: Vector3, now: number): Vector3
	local config = self._config
	local speed = velocity.Magnitude
	if now - self._lastSlideBoost >= config.SlideBoostCooldown then
		local boosted = math.min(speed + config.SlideStartBoost, math.max(speed, config.SlideBoostMaxSpeed))
		velocity = safeUnit(velocity) * boosted
		self._lastSlideBoost = now
	end
	self.state = "Slide"
	self.sprinting = false
	self._slideTime = 0
	self._slideAirTime = 0
	self._slideVelocity = velocity
	return velocity
end

--[[
	One frame of sliding. The slide keeps its own velocity instead of re-reading
	the character's, so slopes, small bumps and the Humanoid's ground handling
	can't quietly eat momentum. Returns nil when the slide has run out of speed.
]]
function MovementController:_stepSlide(
	dt: number,
	actualVelocity: Vector3,
	grounded: boolean,
	wishDir: Vector3,
	inputAmount: number
): Vector3?
	local config = self._config
	self._slideTime += dt
	local v = self._slideVelocity

	-- Hit a wall or something solid: trust the real velocity instead.
	if v.Magnitude > 1 and actualVelocity.Magnitude < v.Magnitude * 0.5 then
		v = flatten(actualVelocity)
	end

	if grounded then
		-- Gravity along the slope: g·sin(angle), pointing downhill.
		-- Downhill this beats friction and you keep speeding up; uphill it brakes.
		local normal = self:_groundNormal()
		local slopeAngle = math.deg(math.acos(math.clamp(normal.Y, -1, 1)))
		if slopeAngle >= config.SlideSlopeMinAngle and normal.Y > 0.2 then
			local downhill = MovementMath.slopeAcceleration(normal, workspace.Gravity) / normal.Y
			v += downhill * config.SlideSlopeGravityScale * dt
		end

		-- Source-style friction: constant part plus a part that grows with speed.
		local speed = v.Magnitude
		local friction = config.SlideFrictionConstant + config.SlideFrictionPerSpeed * speed
		if self._slideTime < config.SlideEarlyFrictionTime then
			friction *= config.SlideEarlyFrictionScale
		end
		if inputAmount > 0.1 and wishDir:Dot(safeUnit(v)) < -0.5 then
			friction += config.SlideBrake
		end
		v = safeUnit(v) * math.max(0, speed - friction * dt)
	end

	-- Light steering toward your input.
	if inputAmount > 0.1 then
		v = MovementMath.rotateToward(v, wishDir, config.SlideSteerRate * dt)
	end

	v = MovementMath.clampMagnitude(v, config.SlideMaxSpeed)
	self._slideVelocity = v
	if grounded and v.Magnitude < config.SlideEndSpeed then
		return nil
	end
	return v
end

function MovementController:_step(dt: number)
	local humanoid = self._humanoid
	local root = self._root
	local camera = workspace.CurrentCamera
	if not humanoid or not root or not camera or humanoid.Health <= 0 or not root.Parent then
		return
	end
	dt = math.min(dt, 1 / 20) -- avoid huge jumps after a hitch

	local config = self._config
	local input = self._input
	local now = time()

	-- ── Read input ──────────────────────────────────────────────────────────
	local moveVector = input:getMoveVector()
	local inputAmount = math.min(moveVector.Magnitude, 1)
	local forwardAmount = if inputAmount > 0.05 then -moveVector.Z / moveVector.Magnitude else 0

	local look = safeUnit(flatten(camera.CFrame.LookVector))
	if look.Magnitude < 0.5 then
		-- Looking straight up or down: use the camera's up vector for "forward".
		look = safeUnit(flatten(camera.CFrame.UpVector * -math.sign(camera.CFrame.LookVector.Y)))
	end
	local right = safeUnit(flatten(camera.CFrame.RightVector))
	local wishDir = safeUnit(right * moveVector.X - look * moveVector.Z)

	local crouchPressed = input:consumeCrouchPressed()
	local wantsCrouch = input:wantsCrouch()

	-- ── Read physics state ──────────────────────────────────────────────────
	local velocity = root.AssemblyLinearVelocity
	local horizontal = flatten(velocity)
	local humanoidState = humanoid:GetState()
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		and humanoidState ~= Enum.HumanoidStateType.Jumping
		and humanoidState ~= Enum.HumanoidStateType.Freefall
	local feetY = self:_feetY()

	-- ── Mantle (overrides everything else while active) ─────────────────────
	if self.state == "Mantle" then
		local mantleVelocity, finished, exitVelocity = self._mantle:update(dt, {
			rootPosition = root.Position,
			look = look,
			feetY = feetY,
			groundY = self._groundFeetY,
			velocity = velocity,
			holdingForward = forwardAmount >= config.MantleMinForwardInput,
			params = self._rayParams,
		})
		if finished then
			self.state = "Air"
			self._pendingRootVelocity = exitVelocity
			self:_applyHorizontal(flatten(exitVelocity))
			self._pendingRootVelocity = nil
		else
			self._pendingRootVelocity = mantleVelocity
			self:_applyHorizontal(flatten(mantleVelocity))
		end
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	-- ── Slide ───────────────────────────────────────────────────────────────
	if self.state == "Slide" then
		local jumped = humanoidState == Enum.HumanoidStateType.Jumping
		if grounded then
			self._slideAirTime = 0
		else
			self._slideAirTime += dt
		end

		if wantsCrouch and not jumped and self._slideAirTime <= config.SlideAirGraceTime then
			local slideVelocity = self:_stepSlide(dt, velocity, grounded, wishDir, inputAmount)
			if slideVelocity then
				self:_applyHorizontal(slideVelocity)
				self:_finishFrame(dt, camera, humanoid, root, grounded)
				return
			end
			-- Slide ran out of speed: you are now crouching.
			self.state = "Ground"
			self.crouching = true
		else
			-- Jumped (slide-jump), released crouch, or really left the ground.
			-- Carry the slide's full speed into the next state.
			horizontal = self._slideVelocity
			self.state = if grounded then "Ground" else "Air"
		end
	end

	if not grounded then
		-- ── Air ─────────────────────────────────────────────────────────────
		if self.state ~= "Air" then
			-- Just left the ground (jump, slide-jump or walked off a ledge).
			-- Horizontal velocity carries over untouched: that is the slide-jump.
			self.state = "Air"
		end

		-- Try to grab a wall when pushing forward into it.
		if forwardAmount >= config.MantleMinForwardInput and inputAmount > 0.5 then
			local started = self._mantle:tryStart({
				rootPosition = root.Position,
				look = look,
				feetY = feetY,
				groundY = self._groundFeetY,
				params = self._rayParams,
			})
			if started then
				self.state = "Mantle"
				self._lastVerticalVelocity = 0
				self.sprinting = false
				self.crouching = false
				self:_finishFrame(dt, camera, humanoid, root, grounded)
				return
			end
		end

		horizontal = MovementMath.airStep(
			horizontal,
			wishDir * inputAmount,
			config.AirWishSpeed,
			config.AirAcceleration,
			config.AirSoftSpeedCap,
			dt
		)
		horizontal *= math.max(0, 1 - config.AirDrag * dt)
		horizontal = MovementMath.clampMagnitude(horizontal, config.MaxHorizontalSpeed)
		self:_applyHorizontal(horizontal)
		self._lastVerticalVelocity = velocity.Y
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	-- ── Grounded ────────────────────────────────────────────────────────────
	self._groundFeetY = feetY

	if self.state == "Air" or self.state == "Mantle" then
		-- Landed.
		local fallSpeed = math.max(0, -self._lastVerticalVelocity)
		self._cameraEffects:onLanded(fallSpeed)
		local landSpeed = horizontal.Magnitude
		local canSlide = landSpeed >= config.SlideMinStartSpeed
			or (landSpeed >= config.SlideLandMinSpeed and fallSpeed >= config.SlideLandMinFallSpeed)
		if wantsCrouch and canSlide then
			-- Landing on a downhill slope turns some of the fall into slide speed.
			local normal = self:_groundNormal()
			if normal.Y < 0.999 then
				local fullVelocity = Vector3.new(horizontal.X, self._lastVerticalVelocity, horizontal.Z)
				local alongSlope = fullVelocity - normal * fullVelocity:Dot(normal)
				local alongFlat = flatten(alongSlope)
				if alongSlope.Magnitude > landSpeed and alongFlat.Magnitude > 0.1 then
					horizontal = alongFlat.Unit * alongSlope.Magnitude
				end
			end
			horizontal = self:_startSlide(horizontal, now)
			self:_applyHorizontal(horizontal)
			self._lastVerticalVelocity = 0
			self:_finishFrame(dt, camera, humanoid, root, grounded)
			return
		end
		self.state = "Ground"
	end
	self._lastVerticalVelocity = 0

	-- ── Ground (walk / sprint / crouch) ─────────────────────────────────────
	local speed = horizontal.Magnitude
	if crouchPressed and speed >= config.SlideMinStartSpeed then
		horizontal = self:_startSlide(horizontal, now)
		self:_applyHorizontal(horizontal)
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	self.crouching = wantsCrouch
	local canSprint = not self.crouching
		and inputAmount > 0.1
		and forwardAmount >= config.SprintMinForwardInput
	self.sprinting = canSprint and input:wantsSprint()
	if inputAmount <= 0.1 then
		input:cancelSprintToggle()
	end

	local targetSpeed
	if self.crouching then
		targetSpeed = config.CrouchSpeed
	elseif self.sprinting then
		targetSpeed = config.SprintSpeed
	else
		targetSpeed = config.WalkSpeed
	end
	if forwardAmount < -0.3 then
		targetSpeed *= config.BackwardSpeedMultiplier
	end

	horizontal = MovementMath.groundStep(
		horizontal,
		wishDir * inputAmount * targetSpeed,
		config.GroundAcceleration,
		config.GroundDeceleration,
		config.GroundOverspeedDeceleration,
		dt
	)
	self.state = "Ground"
	self:_applyHorizontal(horizontal)
	self:_finishFrame(dt, camera, humanoid, root, grounded)
end

-- Camera effects and debug readout, shared by every state.
function MovementController:_finishFrame(
	dt: number,
	camera: Camera,
	humanoid: Humanoid,
	root: BasePart,
	grounded: boolean
)
	local velocity = root.AssemblyLinearVelocity
	local horizontalSpeed = flatten(velocity).Magnitude
	local localVelocity = camera.CFrame:VectorToObjectSpace(velocity)

	self._cameraEffects:update(dt, camera, humanoid, {
		state = self.state,
		sprinting = self.sprinting,
		crouching = self.crouching,
		grounded = grounded,
		horizontalSpeed = horizontalSpeed,
		localVelocity = localVelocity,
	})

	if self._hud then
		local label = self.state
		if self.state == "Ground" then
			label = if self.crouching then "Crouch" elseif self.sprinting then "Sprint" else "Walk"
		end
		self._hud:update(label, horizontalSpeed, velocity.Y)
	end
end

function MovementController:destroy()
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	if self._preSimulation then
		self._preSimulation:Disconnect()
	end
	self._input:destroy()
	if self._hud then
		self._hud:destroy()
	end
end

return MovementController
