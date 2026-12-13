--[[
	MovementController

	The custom first-person movement controller. It keeps the default Humanoid
	(for collisions, steps and animations) but decides the horizontal velocity
	itself every frame, then hands it to the Humanoid as a direction plus a
	speed.

	Two rules keep momentum honest on slopes:
	1. On the ground the controller keeps its OWN velocity instead of reading the
	   character's back each frame. Roblox's Humanoid loses horizontal speed on
	   slopes, and reading that back every frame compounds the loss, which made
	   steep hills nearly impossible to walk up and killed downhill slides.
	   The real velocity is only trusted when something blocks you (a wall).
	2. The Humanoid's WalkSpeed is the speed along the surface, so on a slope it
	   is raised by 1/cos(angle) to keep the horizontal speed you asked for,
	   like Source-engine movement does.

	States:
	  Ground  - walking, sprinting or crouch-walking
	  Slide   - sliding; Source-style friction, slope gravity, light steering
	  Air     - jumping or falling; momentum kept, limited air strafing
	  Mantle  - wall climb or ledge vault (see Mantle.luau)
	  Zipline - riding a zipline or balloon cable (Traversal/ZiplineRider drives;
	            this controller only keeps camera effects and the debug HUD)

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

-- Optional hooks from other systems (gunplay: ADS slow, no sprint while firing).
-- Looked up defensively so movement works without that module.
local modifiersModule = ReplicatedStorage.Shared:FindFirstChild("MovementModifiers")
local MovementModifiers = if modifiersModule and modifiersModule:IsA("ModuleScript")
	then require(modifiersModule) :: any
	else nil

-- Abilities (dashes, launch gates, slows) talk to movement through MovementLink.
local linkModule = ReplicatedStorage.Shared:FindFirstChild("MovementLink")
local MovementLink = if linkModule and linkModule:IsA("ModuleScript") then require(linkModule) :: any else nil

-- Ziplines and balloons (Traversal/ZiplineRider): while you ride, the rider drives the
-- character and this controller stands aside; the exit velocity comes back through
-- consumeExit(). Looked up defensively like the hooks above.
local traversalFolder = script.Parent.Parent:FindFirstChild("Traversal")
local riderModule = traversalFolder and traversalFolder:FindFirstChild("ZiplineRider")
local ZiplineRider = if riderModule and riderModule:IsA("ModuleScript")
	then require(riderModule) :: any
	else nil

local flatten = MovementMath.flatten
local safeUnit = MovementMath.safeUnit

local RENDER_STEP_NAME = "DriftlineMovement"
local BLOCKED_RATIO = 0.55 -- real speed below this share of ours means something blocked us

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
	self._moveVelocity = Vector3.zero -- our own horizontal velocity
	self._slideTime = 0
	self._slideAirTime = 0
	self._lastSlideBoost = -math.huge
	self._airTime = 0
	self._leftGroundByJump = false
	self._coyoteJumpUsed = false
	self._groundFeetY = 0
	self._lastVerticalVelocity = 0
	-- Movement tech state
	self._wasJumping = false
	self._lastJumpTime = -math.huge
	self._jumpFatigue = 0
	self._lurchUntil = 0
	self._lurchUsed = true
	self._lurchBaseDir = Vector3.zero
	self._touchingWall = false
	self._wallTouchStart = 0
	self._wallBounceUsed = false
	self._airPeakY = 0
	self._stunUntil = 0
	self._fromRide = false -- in the air after leaving a zipline/balloon
	self._rideCarryUntil = 0 -- gentle braking after such a landing
	self._mantleJumpTime = nil :: number?
	self._climbUsed = false -- one wall climb per jump
	self._pendingHorizontal = nil :: Vector3?
	self._pendingRootVelocity = nil :: Vector3?
	self._pendingNormal = nil :: Vector3?
	self._queuedImpulse = nil :: any -- from MovementLink.applyImpulse (abilities)
	self._mantle:cancel()
	self._cameraEffects:reset()
end

function MovementController:start()
	if MovementLink then
		self._unbindLink = MovementLink.bind({
			applyImpulse = function(impulse)
				self._queuedImpulse = impulse
			end,
			getState = function()
				return self.state
			end,
		})
	end

	if ZiplineRider then
		ZiplineRider.setStateGetter(function()
			return self.state
		end)
	end

	local function onCharacter(character: Model)
		self:_setupCharacter(character)
	end
	if self._player.Character then
		task.spawn(onCharacter, self._player.Character)
	end
	self._player.CharacterAdded:Connect(onCharacter)

	-- Run right after the default camera updates, so camera effects layer on top.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		self._pendingRootVelocity = nil
		self:_step(dt)
	end)
	-- Re-apply right before physics so the default control scripts can't overwrite it.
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

	local config = self._config
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = config.JumpHeight
	humanoid.WalkSpeed = config.WalkSpeed
	-- Steeper than this is not standable, like Source/Apex (about 45°).
	humanoid.MaxSlopeAngle = config.MaxWalkableSlope
	-- The default ladder climbing would fight our wall climb.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	-- Never trip over at high speed.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	self:_resetState()
	self._groundFeetY = self:_feetY()
end

function MovementController:_feetY(): number
	local root = self._root :: BasePart
	local humanoid = self._humanoid :: Humanoid
	return root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
end

-- Raycasts below the feet. Returns the surface normal, or nil if nothing is within reach.
function MovementController:_probeGround(extraReach: number): Vector3?
	local root = self._root :: BasePart
	local humanoid = self._humanoid :: Humanoid
	local length = humanoid.HipHeight + root.Size.Y / 2 + extraReach
	local result = workspace:Raycast(root.Position, Vector3.new(0, -length, 0), self._rayParams)
	return if result then result.Normal else nil
end

--[[
	Hands a horizontal velocity to the Humanoid as direction + speed.
	surfaceNormal (optional) is the ground you're on: WalkSpeed is then raised
	so the horizontal part of the motion matches what we asked for.
]]
function MovementController:_applyHorizontal(velocity: Vector3, surfaceNormal: Vector3?)
	self._pendingHorizontal = velocity
	self._pendingNormal = surfaceNormal
	self:_applyPending()
end

function MovementController:_applyPending()
	local humanoid = self._humanoid
	local velocity = self._pendingHorizontal
	if not humanoid or not velocity then
		return
	end
	local speed = velocity.Magnitude
	if speed > 0.05 then
		local direction = velocity / speed
		local walkSpeed = speed
		local normal = self._pendingNormal
		if normal and self._config.SlopeSpeedCompensation then
			walkSpeed = speed / MovementMath.horizontalFractionOnSlope(direction, normal)
		end
		humanoid.WalkSpeed = walkSpeed
		humanoid:Move(direction, false)
	else
		humanoid.WalkSpeed = self._config.WalkSpeed
		humanoid:Move(Vector3.zero, false)
	end
	local root = self._root
	if self._pendingRootVelocity and root then
		root.AssemblyLinearVelocity = self._pendingRootVelocity
	end
end

-- Our own velocity, unless the character was clearly blocked (wall, obstacle).
function MovementController:_ownVelocity(measured: Vector3): Vector3
	local own = self._moveVelocity
	if own.Magnitude > 2 and measured.Magnitude < own.Magnitude * BLOCKED_RATIO then
		return measured
	end
	return own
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
	self._moveVelocity = velocity
	return velocity
end

-- One frame of sliding on (or just above) the ground.
function MovementController:_stepSlide(
	dt: number,
	velocity: Vector3,
	normal: Vector3?,
	onGround: boolean,
	wishDir: Vector3,
	inputAmount: number
): Vector3
	local config = self._config
	self._slideTime += dt

	if onGround then
		-- Gravity along the slope: g·sin(angle), pointing downhill.
		-- Downhill this beats friction and you keep speeding up; uphill it brakes.
		if normal and normal.Y > 0.2 then
			local slopeAngle = math.deg(math.acos(math.clamp(normal.Y, -1, 1)))
			if slopeAngle >= config.SlideSlopeMinAngle then
				local downhill = MovementMath.slopeAcceleration(normal, config.SlideSlopeGravity) / normal.Y
				velocity += downhill * config.SlideSlopeGravityScale * dt
			end
		end

		-- Source-style friction: a constant part plus a part that grows with speed.
		local speed = velocity.Magnitude
		local friction = config.SlideFrictionConstant + config.SlideFrictionPerSpeed * speed
		if self._slideTime < config.SlideEarlyFrictionTime then
			friction *= config.SlideEarlyFrictionScale
		end
		if inputAmount > 0.1 and wishDir:Dot(safeUnit(velocity)) < -0.5 then
			friction += config.SlideBrake
		end
		velocity = safeUnit(velocity) * math.max(0, speed - friction * dt)
	end

	-- Light steering toward your input.
	if inputAmount > 0.1 then
		velocity = MovementMath.rotateToward(velocity, wishDir, config.SlideSteerRate * dt)
	end

	return MovementMath.clampMagnitude(velocity, config.SlideMaxSpeed)
end

-- How many chained jumps the next jump would count as.
function MovementController:_nextJumpFatigue(now: number): number
	if now - self._lastJumpTime < self._config.JumpFatigueWindow then
		return self._jumpFatigue + 1
	end
	return 0
end

function MovementController:_resetJumpFatigue()
	self._jumpFatigue = 0
	self._lastJumpTime = -math.huge
end

-- Called on every jump (ground jump, slide-jump, coyote jump, wall bounce).
function MovementController:_onJump(now: number, wishDir: Vector3, countsForFatigue: boolean)
	if countsForFatigue then
		self._jumpFatigue = self:_nextJumpFatigue(now)
		self._lastJumpTime = now
	end
	-- Open the lurch window.
	self._lurchUntil = now + self._config.LurchWindow
	self._lurchUsed = false
	self._lurchBaseDir = wishDir
end

-- Big drops: stun for up to FallStunMaxTime and cut horizontal speed.
function MovementController:_applyFallStun(
	fallHeight: number,
	horizontal: Vector3,
	now: number,
	keep: number?
): Vector3
	local config = self._config
	if fallHeight <= config.FallStunMinHeight then
		return horizontal
	end
	local severity = math.clamp(
		(fallHeight - config.FallStunMinHeight) / (config.FallStunMaxHeight - config.FallStunMinHeight),
		0,
		1
	)
	self._stunUntil = math.max(self._stunUntil, now + severity * config.FallStunMaxTime)
	return horizontal * math.max(1 - severity, keep or 0)
end

-- Finds a wall right next to you in the air (for wall bounces).
function MovementController:_findTouchingWall(root: BasePart, directions: { Vector3 }): RaycastResult?
	local reach = self._config.WallBounceCheckDistance
	for _, direction in directions do
		if direction.Magnitude > 0.5 then
			local result = workspace:Raycast(root.Position, direction * reach, self._rayParams)
			if result and math.abs(result.Normal.Y) < 0.35 then
				return result
			end
		end
	end
	return nil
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
	local jumpPressed = input:consumeJumpPressed()
	local wantsCrouch = input:wantsCrouch()
	-- Downed or reviving (DownedClient): no jump, slide, crouch or sprint, slower or no walking.
	local lock = if MovementModifiers then MovementModifiers.lock else nil
	if lock then
		if lock.crouchBlocked or lock.slideBlocked then
			crouchPressed = false
			wantsCrouch = false
		end
		if lock.jumpBlocked then
			jumpPressed = false
		end
	end

	-- ── Zipline / balloon: the rider is in charge; inputs above are dropped ──
	if ZiplineRider then
		if ZiplineRider.isRiding() then
			self:_stepRiding(dt, camera, humanoid, root)
			return
		end
		local exit = ZiplineRider.consumeExit()
		if exit then
			self:_leaveRiding(exit, dt, now, wishDir, camera, humanoid, root)
			return
		end
	end

	-- ── Read physics state ──────────────────────────────────────────────────
	local velocity = root.AssemblyLinearVelocity
	local measured = flatten(velocity)
	local horizontal = measured
	local humanoidState = humanoid:GetState()
	local jumping = humanoidState == Enum.HumanoidStateType.Jumping
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		and not jumping
		and humanoidState ~= Enum.HumanoidStateType.Freefall
	local feetY = self:_feetY()
	local groundNormal = self:_probeGround(if self.state == "Slide" then config.SlideSnapDistance else 1.5)
	-- Only standable ground counts for slope maths; steeper surfaces act like walls.
	if groundNormal and groundNormal.Y < math.cos(math.rad(config.MaxWalkableSlope)) then
		groundNormal = nil
	end
	if jumping then
		self._leftGroundByJump = true
	end
	if jumping and not self._wasJumping then
		-- The Humanoid just jumped off the ground (normal jump or slide-jump).
		self:_onJump(now, wishDir, true)
	end
	self._wasJumping = jumping

	-- ── Ability impulse (dash, launch gate): launch into the air with that velocity
	local impulse = self._queuedImpulse
	if impulse then
		self._queuedImpulse = nil
		local launch = if impulse.mode == "Add" then velocity + impulse.velocity else impulse.velocity
		if self.state == "Mantle" then
			self._mantle:cancel()
			self._mantleJumpTime = nil
		end
		self.sprinting = false
		self._moveVelocity = flatten(launch)
		self._pendingRootVelocity = launch
		self._lastVerticalVelocity = launch.Y
		if launch.Y > 0 then
			self.state = "Air"
			self._airTime = 0
			self._airPeakY = feetY
			self._leftGroundByJump = true -- no coyote jump after a launch
			self._touchingWall = false
			self._wallBounceUsed = false
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		self:_applyHorizontal(flatten(launch))
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	-- ── Mantle (overrides everything else while active) ─────────────────────
	if self.state == "Mantle" then
		-- Superglide / mantle jump: inputs at the very end of a mantle.
		if self._mantle:isVaulting() then
			if jumpPressed and not self._mantleJumpTime then
				self._mantleJumpTime = now
			end
			local jumpTime = self._mantleJumpTime
			if jumpTime then
				local superglide = crouchPressed and now - jumpTime <= config.SuperglideInputWindow
				local mantleJump = not superglide and now - jumpTime > config.SuperglideInputWindow
				if superglide or mantleJump then
					self._mantle:cancel()
					self._mantleJumpTime = nil
					self.state = "Air"
					self._airTime = 0
					self._leftGroundByJump = true
					self._airPeakY = feetY
					self:_resetJumpFatigue()
					local launch
					if superglide then
						launch = look * config.SuperglideSpeed + Vector3.yAxis * config.SuperglideHop
						self.crouching = true
					else
						local jumpSpeed = math.sqrt(2 * workspace.Gravity * config.JumpHeight)
						launch = look * config.MantleExitSpeed + Vector3.yAxis * jumpSpeed
					end
					self:_onJump(now, wishDir, false)
					self._moveVelocity = flatten(launch)
					self._pendingRootVelocity = launch
					self:_applyHorizontal(flatten(launch))
					self:_finishFrame(dt, camera, humanoid, root, grounded)
					return
				end
			end
		else
			self._mantleJumpTime = nil
		end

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
			self._airTime = 0
			self._mantleJumpTime = nil
			self._airPeakY = feetY
			self:_resetJumpFatigue() -- touching a wall resets jump fatigue
			self._leftGroundByJump = true -- no coyote jump after a vault
			self._moveVelocity = flatten(exitVelocity)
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
		if grounded then
			self._slideAirTime = 0
		else
			self._slideAirTime += dt
		end
		local ownVelocity = self:_ownVelocity(measured)

		if wantsCrouch and not jumping and self._slideAirTime <= config.SlideAirGraceTime then
			local slideVelocity =
				self:_stepSlide(dt, ownVelocity, groundNormal, grounded, wishDir, inputAmount)
			self._moveVelocity = slideVelocity

			if not grounded or slideVelocity.Magnitude >= config.SlideEndSpeed then
				-- Follow downhill slopes and crests instead of flying off them.
				if groundNormal then
					local surfaceY = MovementMath.verticalSpeedOnSurface(slideVelocity, groundNormal)
					local pull = if grounded then 0 else config.SlideSnapPull
					if surfaceY - pull < 0 then
						local y = math.min(velocity.Y, surfaceY - pull)
						self._pendingRootVelocity = Vector3.new(slideVelocity.X, y, slideVelocity.Z)
					end
				end
				self:_applyHorizontal(slideVelocity, if grounded then groundNormal else nil)
				self:_finishFrame(dt, camera, humanoid, root, grounded)
				return
			end
			-- Slide ran out of speed: you are now crouching.
			horizontal = slideVelocity
			self.state = "Ground"
			self.crouching = true
		else
			-- Jumped (slide-jump), released crouch, or really left the ground.
			-- Carry the slide's full speed into the next state.
			horizontal = ownVelocity
			if grounded then
				self.state = "Ground"
			else
				self.state = "Air"
				self._airTime = 0
				self._airPeakY = feetY
				self._coyoteJumpUsed = false
			end
		end
	end

	if not grounded then
		-- ── Air ─────────────────────────────────────────────────────────────
		if self.state ~= "Air" then
			-- Just left the ground (jump or walked off a ledge): keep our speed.
			horizontal = self:_ownVelocity(measured)
			self.state = "Air"
			self._airTime = 0
			self._airPeakY = feetY
			self._coyoteJumpUsed = false
			self._touchingWall = false
			self._wallBounceUsed = false
		end
		self._airTime += dt
		self._airPeakY = math.max(self._airPeakY, feetY)

		-- Coyote time: you can still jump shortly after running off an edge.
		if
			jumpPressed
			and not self._leftGroundByJump
			and not self._coyoteJumpUsed
			and self._airTime <= config.CoyoteTime
		then
			self._coyoteJumpUsed = true
			self._leftGroundByJump = true
			jumpPressed = false
			-- Coyote jumps are always full height (they cancel jump fatigue in Apex).
			local jumpSpeed = math.sqrt(2 * workspace.Gravity * config.JumpHeight)
			self._pendingRootVelocity = Vector3.new(horizontal.X, jumpSpeed, horizontal.Z)
			self:_resetJumpFatigue()
			self:_onJump(now, wishDir, true)
			self._airPeakY = feetY
		end

		-- Wall bounce: jump right as you touch a wall to kick off it.
		local wall = self:_findTouchingWall(root, { safeUnit(horizontal), look, wishDir })
		if wall and not self._touchingWall then
			self._wallTouchStart = now
			self._wallBounceUsed = false
		end
		self._touchingWall = wall ~= nil
		local pushingIntoWall = wall ~= nil
			and forwardAmount >= config.MantleMinForwardInput
			and look:Dot(-wall.Normal) > 0.5
		if
			wall
			and jumpPressed
			and not pushingIntoWall
			and not self._wallBounceUsed
			and now - self._wallTouchStart <= config.WallBounceWindow
		then
			self._wallBounceUsed = true
			local normal = safeUnit(flatten(wall.Normal))
			local intoWall = math.min(horizontal:Dot(normal), 0)
			local bounced = horizontal - normal * intoWall * (1 + config.WallBounceRestitution)
			bounced += normal * config.WallBouncePush
			bounced = MovementMath.clampMagnitude(bounced, config.MaxHorizontalSpeed)
			local jumpSpeed = math.sqrt(2 * workspace.Gravity * config.JumpHeight)
				* config.WallBounceJumpScale
			self:_resetJumpFatigue() -- touching a wall resets jump fatigue
			self:_onJump(now, wishDir, false)
			self._airPeakY = feetY
			self._moveVelocity = bounced
			self._pendingRootVelocity = Vector3.new(bounced.X, jumpSpeed, bounced.Z)
			self:_applyHorizontal(bounced)
			self._lastVerticalVelocity = jumpSpeed
			self:_finishFrame(dt, camera, humanoid, root, grounded)
			return
		end

		-- Lurch: one sharp redirect right after a jump when your input changes.
		if
			not self._lurchUsed
			and now <= self._lurchUntil
			and inputAmount > 0.5
			and wishDir:Dot(self._lurchBaseDir) < 0.7
			and horizontal.Magnitude > 1
		then
			self._lurchUsed = true
			local speed = horizontal.Magnitude * (1 - config.LurchSpeedLoss)
			local direction = safeUnit(
				horizontal / horizontal.Magnitude * (1 - config.LurchStrength)
					+ wishDir * config.LurchStrength
			)
			horizontal = direction * speed
		end

		-- Try to grab a wall when pushing forward into it.
		if forwardAmount >= config.MantleMinForwardInput and inputAmount > 0.5 then
			local started = self._mantle:tryStart({
				rootPosition = root.Position,
				look = look,
				feetY = feetY,
				groundY = self._groundFeetY,
				params = self._rayParams,
				canClimb = not self._climbUsed,
				verticalVelocity = velocity.Y,
			})
			if started then
				if ZiplineRider then
					ZiplineRider.onGroundedOrMantle() -- a mantle resets the zipline attach counter
				end
				if self._mantle:isClimbing() then
					self._climbUsed = true
				end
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
		self._moveVelocity = horizontal
		self:_applyHorizontal(horizontal)
		self._lastVerticalVelocity = velocity.Y
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	-- ── Grounded ────────────────────────────────────────────────────────────
	self._groundFeetY = feetY
	self._leftGroundByJump = false
	self._climbUsed = false
	if ZiplineRider then
		ZiplineRider.onGroundedOrMantle() -- landing resets the zipline attach counter
	end

	if self.state == "Air" then
		-- Landed: keep the speed we had in the air (unless we hit something).
		horizontal = self:_ownVelocity(measured)
		local fromRide = self._fromRide
		self._fromRide = false
		local stunKeep = if fromRide then config.RideLandingStunSpeedKeep else 0
		if fromRide then
			self._rideCarryUntil = now + config.RideLandingCarryTime
		end
		local fallSpeed = math.max(0, -self._lastVerticalVelocity)
		local fallHeight = self._airPeakY - feetY
		self._cameraEffects:onLanded(fallSpeed)
		local landSpeed = horizontal.Magnitude
		local canSlide = landSpeed >= config.SlideMinStartSpeed
			or (landSpeed >= config.SlideLandMinSpeed and fallSpeed >= config.SlideLandMinFallSpeed)
		if wantsCrouch and canSlide then
			-- Landing on a downhill slope turns some of the fall into slide speed.
			if groundNormal and groundNormal.Y < 0.999 then
				local fullVelocity = Vector3.new(horizontal.X, self._lastVerticalVelocity, horizontal.Z)
				local alongSlope = fullVelocity - groundNormal * fullVelocity:Dot(groundNormal)
				local alongFlat = flatten(alongSlope)
				if alongSlope.Magnitude > landSpeed and alongFlat.Magnitude > 0.1 then
					horizontal = alongFlat.Unit * alongSlope.Magnitude
				end
			end
			-- Flat or uphill landings from high up still stun (only downhill slides avoid it).
			local downhillLanding = groundNormal ~= nil and groundNormal.Y < 0.98
			if not downhillLanding then
				horizontal = self:_applyFallStun(fallHeight, horizontal, now, stunKeep)
			end
			horizontal = self:_startSlide(horizontal, now)
			self._lastVerticalVelocity = 0
			self:_applyHorizontal(horizontal, groundNormal)
			self:_finishFrame(dt, camera, humanoid, root, grounded)
			return
		end
		horizontal = self:_applyFallStun(fallHeight, horizontal, now, stunKeep)
		self.state = "Ground"
	elseif self.state == "Ground" then
		horizontal = self:_ownVelocity(measured)
	end
	self._lastVerticalVelocity = 0

	-- ── Ground (walk / sprint / crouch) ─────────────────────────────────────
	local stunned = now < self._stunUntil

	-- Jump fatigue: the next jump is lower if it chains onto the last one.
	local fatigue = self:_nextJumpFatigue(now)
	local jumpScale = math.max(config.JumpFatigueMin, 1 - config.JumpFatiguePerJump * fatigue)
	humanoid.JumpHeight = if lock and lock.jumpBlocked then 0 else config.JumpHeight * jumpScale

	local speed = horizontal.Magnitude
	if crouchPressed and not stunned and speed >= config.SlideMinStartSpeed then
		horizontal = self:_startSlide(horizontal, now)
		self:_applyHorizontal(horizontal, groundNormal)
		self:_finishFrame(dt, camera, humanoid, root, grounded)
		return
	end

	self.crouching = wantsCrouch
	local canSprint = not self.crouching
		and inputAmount > 0.1
		and forwardAmount >= config.SprintMinForwardInput
	local sprintBlocked = (MovementModifiers ~= nil and MovementModifiers.sprintBlocked == true)
		or (lock ~= nil and lock.sprintBlocked)
	self.sprinting = canSprint and not stunned and not sprintBlocked and input:wantsSprint()
	if inputAmount <= 0.1 or sprintBlocked then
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
	if stunned then
		targetSpeed *= config.FallStunSpeedMultiplier
	end
	if MovementModifiers and type(MovementModifiers.speedMultiplier) == "number" then
		targetSpeed *= MovementModifiers.speedMultiplier
	end
	if lock then
		targetSpeed *= lock.speedMultiplier
	end
	if MovementLink then
		targetSpeed *= MovementLink.getSpeedMultiplier() -- ability slows (e.g. Anchor Post)
	end

	-- Just landed from a zipline/balloon, faster than a sprint: friction sheds the speed
	-- gently unless you steer against it (holding back still brakes hard).
	local deceleration = config.GroundDeceleration
	if
		now < self._rideCarryUntil
		and speed > config.SprintSpeed
		and (inputAmount <= 0.1 or wishDir:Dot(horizontal) >= 0)
	then
		deceleration = config.GroundOverspeedDeceleration
	end
	horizontal = MovementMath.groundStep(
		horizontal,
		wishDir * inputAmount * targetSpeed,
		config.GroundAcceleration,
		deceleration,
		config.GroundOverspeedDeceleration,
		dt
	)
	self.state = "Ground"
	self._moveVelocity = horizontal
	self:_applyHorizontal(horizontal, groundNormal)
	self:_finishFrame(dt, camera, humanoid, root, grounded)
end

-- One frame while ZiplineRider drives the character.
function MovementController:_stepRiding(dt: number, camera: Camera, humanoid: Humanoid, root: BasePart)
	if self.state ~= "Zipline" then
		if self.state == "Mantle" then
			self._mantle:cancel()
			self._mantleJumpTime = nil
		end
		self.state = "Zipline"
		self.sprinting = false
		self.crouching = false
		self._input:cancelSprintToggle()
	end
	self._fromRide = false
	-- Nothing for the Humanoid: the rider's LinearVelocity moves the root.
	self._pendingHorizontal = nil
	self._pendingNormal = nil
	self._lastVerticalVelocity = root.AssemblyLinearVelocity.Y
	self:_finishFrame(dt, camera, humanoid, root, false)
end

--[[
	Leaving a zipline or balloon: continue in the air with the exit velocity,
	through the same pending-velocity path as launches and mantle exits, so air
	strafing, lurch (after a jump-off), wall bounces, mantles and landing slides
	all work from the zipline's momentum.
]]
function MovementController:_leaveRiding(
	exit: any,
	dt: number,
	now: number,
	wishDir: Vector3,
	camera: Camera,
	humanoid: Humanoid,
	root: BasePart
)
	local velocity: Vector3 = exit.velocity
	self._fromRide = true
	-- Crouch held through the ride (or a crouch-off with toggle crouch) slides on landing.
	self._input:syncAfterRide(exit.reason == "Crouch")
	self.state = "Air"
	self.sprinting = false
	self.crouching = false
	self._airTime = 0
	self._airPeakY = self:_feetY()
	self._leftGroundByJump = true -- no coyote jump off a line
	self._coyoteJumpUsed = true
	self._touchingWall = false
	self._wallBounceUsed = false
	self._climbUsed = false -- one wall climb is available again after a line
	self._mantleJumpTime = nil
	self._moveVelocity = flatten(velocity)
	self._lastVerticalVelocity = velocity.Y
	self._pendingRootVelocity = velocity
	if exit.jumped then
		self:_resetJumpFatigue()
		self:_onJump(now, wishDir, false) -- opens the lurch window like any jump
	end
	self:_applyHorizontal(flatten(velocity))
	self:_finishFrame(dt, camera, humanoid, root, false)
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
	-- No strafe lean on a zipline (looking sideways would roll the camera).
	local localVelocity = if self.state == "Zipline"
		then Vector3.zero
		else camera.CFrame:VectorToObjectSpace(velocity)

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
	if self._unbindLink then
		self._unbindLink()
	end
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
