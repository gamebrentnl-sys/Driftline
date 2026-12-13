--[[
	SkydiveClient

	Flies your character from the drop ship to the ground, Apex style.

	- Look down and hold forward to dive (top speed 25 m/s); look level to glide
	  far. Speed built in a dive carries over for a while after you pull up, so
	  "dip and glide" covers ground fastest.
	- A / D strafe, holding back brakes.
	- Within ~30 m of the ground you take the landing pose: no more steering, and
	  you slow down to a soft touch-down.
	- Squadmates linked to the jumpmaster fly in formation behind them; press X
	  (gamepad X) to break off and fly yourself.

	How it hands off: the server sets DriftlineSkydiving on the character (and
	MovementHandoff says movement is suspended). This module then drives the root
	with a LinearVelocity and an AlignOrientation, which overpower the Humanoid.
	When it touches down it removes both and tells the server, which hands the
	character back to the movement controller.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local OrbitCamera = require(script.Parent.OrbitCamera)

local CharacterAttributes = MatchShared.CharacterAttributes
local PlayerAttributes = MatchShared.PlayerAttributes
local Requests = MatchShared.Requests

local RENDER_STEP_NAME = "DriftlineSkydive"
local ACTION_BREAK_OFF = "DriftlineBreakOff"
local MAX_TILT = math.rad(65) -- body pitch in a full dive
local GROUND_PROBE = 2000
local TOUCHDOWN_MARGIN = 1.5
-- Set by the server when a skydive starts (Traversal/Redeploy): tells a new skydive from an old one.
local SKYDIVE_STAMP = "DriftlineSkydiveStartedAt"
local STICK_DEADZONE = 0.2
local FLOOR_TRUST_HEIGHT = 8 -- studs: above this, a non-Air FloorMaterial is ignored

local SkydiveClient = {}

local function debugPrint(message: string)
	if RunService:IsStudio() then
		print("[Skydive] " .. message)
	end
end
SkydiveClient.__index = SkydiveClient

local function studs(meters: number): number
	return MatchConfig.studs(meters)
end

local function expAlpha(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

function SkydiveClient.new(remote: RemoteEvent)
	local self = setmetatable({}, SkydiveClient)
	self._remote = remote
	self._player = Players.LocalPlayer
	self._controls = nil :: any
	self._active = false
	self._finishedLocally = false
	self._finishedStamp = nil :: any
	self._waitPrinted = false
	self._velocity = Vector3.zero
	self._attachment = nil :: Attachment?
	self._linear = nil :: LinearVelocity?
	self._align = nil :: AlignOrientation?
	self._brokeOff = false

	-- Read by the HUD.
	self.altitude = 0 -- metres above the ground
	self.speed = 0 -- metres per second
	self.landing = false
	self.followingName = nil :: string?
	return self
end

function SkydiveClient:isActive(): boolean
	return self._active
end

function SkydiveClient:start()
	-- Bind first: the flight must never wait on the control scripts.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 11, function(dt)
		self:_step(math.min(dt, 1 / 20))
	end)
	debugPrint("ready")

	task.spawn(function()
		local playerScripts = self._player:WaitForChild("PlayerScripts")
		local ok, playerModule = pcall(function()
			return require(playerScripts:WaitForChild("PlayerModule", 10) :: ModuleScript) :: any
		end)
		if ok and playerModule then
			self._controls = playerModule:GetControls()
		end
	end)
end

-- ─── Input ──────────────────────────────────────────────────────────────────

function SkydiveClient:_moveVector(): Vector3
	local controls = self._controls
	if controls then
		local ok, vector = pcall(function()
			return controls:GetMoveVector()
		end)
		if ok and typeof(vector) == "Vector3" and vector.Magnitude > 0.01 then
			return vector
		end
	end
	-- Fallback when the PlayerModule controls are missing or idle (it happened in
	-- Studio): read WASD and the left stick directly.
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		x += 1
	end
	if x == 0 and z == 0 and UserInputService.GamepadEnabled then
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > STICK_DEADZONE then
				x, z = input.Position.X, -input.Position.Y
			end
		end
	end
	local vector = Vector3.new(x, 0, z)
	return if vector.Magnitude > 1 then vector.Unit else vector
end

function SkydiveClient:_bindActions()
	ContextActionService:BindActionAtPriority(ACTION_BREAK_OFF, function(_, state)
		if state == Enum.UserInputState.Begin and self.followingName then
			self._brokeOff = true
			self._remote:FireServer(Requests.BreakOff)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.X, Enum.KeyCode.ButtonX)
end

-- ─── Start / finish ─────────────────────────────────────────────────────────

function SkydiveClient:_begin(character: Model, root: BasePart)
	debugPrint(string.format("begin at %.0f studs/s", root.AssemblyLinearVelocity.Magnitude))
	self._active = true
	self._brokeOff = false
	self._velocity = root.AssemblyLinearVelocity

	local attachment = Instance.new("Attachment")
	attachment.Name = "DriftlineSkydiveAttachment"
	attachment.Parent = root

	local linear = Instance.new("LinearVelocity")
	linear.Name = "DriftlineSkydiveVelocity"
	linear.Attachment0 = attachment
	linear.RelativeTo = Enum.ActuatorRelativeTo.World
	linear.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linear.MaxForce = math.huge
	linear.VectorVelocity = self._velocity
	linear.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Name = "DriftlineSkydiveOrientation"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = true
	align.CFrame = CFrame.fromOrientation(0, OrbitCamera.yaw, 0)
	align.Parent = root

	self._attachment = attachment
	self._linear = linear
	self._align = align

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = false
	end
	OrbitCamera.claim("Skydive")
	self:_bindActions()
end

function SkydiveClient:_cleanup(character: Model?)
	for _, instance in { self._linear, self._align, self._attachment } do
		if instance then
			(instance :: Instance):Destroy()
		end
	end
	self._linear = nil
	self._align = nil
	self._attachment = nil
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.AutoRotate = true
		end
	end
	if self._active then
		OrbitCamera.release("Skydive")
		ContextActionService:UnbindAction(ACTION_BREAK_OFF)
	end
	self._active = false
	self.landing = false
	self.followingName = nil
end

function SkydiveClient:_touchDown(character: Model, root: BasePart)
	local velocity = root.AssemblyLinearVelocity
	self:_cleanup(character)
	root.AssemblyLinearVelocity = Vector3.new(velocity.X * 0.3, math.max(velocity.Y, -10), velocity.Z * 0.3)
	-- Face where the camera looks, so first person picks up from there.
	local camera = Workspace.CurrentCamera
	if camera then
		local position = root.Position
		root.CFrame = CFrame.new(position) * CFrame.fromOrientation(0, OrbitCamera.yaw, 0)
		camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.fromOrientation(0, OrbitCamera.yaw, 0)
	end
	self._finishedLocally = true
	self._finishedStamp = character:GetAttribute(SKYDIVE_STAMP)
	debugPrint("touchdown, telling the server")
	self._remote:FireServer(Requests.Landed)
end

-- ─── Flight ─────────────────────────────────────────────────────────────────

-- Distance from the root down to the nearest surface (ignores characters).
local function groundDistance(root: BasePart): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -GROUND_PROBE, 0), params)
	return if hit then root.Position.Y - hit.Position.Y else GROUND_PROBE
end

-- Velocity you are aiming for, from the camera and your input.
function SkydiveClient:_wishVelocity(move: Vector3): (Vector3, number)
	local config = MatchConfig.Skydive
	local rotation = OrbitCamera.rotation()
	local flatLook = Vector3.new(rotation.LookVector.X, 0, rotation.LookVector.Z)
	flatLook = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-flatLook.Z, 0, flatLook.X)

	local lookDown = math.max(-OrbitCamera.pitch, 0)
	local level = math.rad(config.GlideLevelAngle)
	local dive = math.clamp((lookDown - level) / (math.rad(config.DiveFullAngle) - level), 0, 1)
	local forward = -move.Z
	local strafe = move.X

	local horizontal, sink
	if forward > 0.1 then
		local glide, diveForward = config.GlideHorizontalMeters, config.DiveHorizontalMeters
		horizontal = studs(glide + (diveForward - glide) * dive) * forward
		local glideSink, maxDive = config.GlideSinkMeters, config.MaxDiveSpeedMeters
		sink = studs(glideSink + (maxDive - glideSink) * dive * dive)
	elseif forward < -0.1 then
		horizontal = studs(config.BrakeForwardMeters)
		sink = studs(config.IdleSinkMeters)
	else
		horizontal = studs(config.IdleForwardMeters)
		sink = studs(config.IdleSinkMeters)
	end

	local sideways = right * strafe * studs(config.StrafeMeters)
	local wish = flatLook * horizontal + sideways + Vector3.new(0, -sink, 0)
	local maxSpeed = studs(config.MaxDiveSpeedMeters)
	if wish.Magnitude > maxSpeed then
		wish = wish.Unit * maxSpeed
	end
	return wish, if forward > 0.1 then dive else 0
end

-- Momentum: speed up quickly toward a faster target, lose speed slowly when the
-- target is slower, and turn toward the target direction at TurnRate.
local function approach(current: Vector3, target: Vector3, dt: number): Vector3
	local config = MatchConfig.Skydive
	local currentSpeed = current.Magnitude
	local targetSpeed = target.Magnitude
	local speed
	if targetSpeed > currentSpeed then
		speed = math.min(currentSpeed + studs(config.AccelerationMeters) * dt, targetSpeed)
	else
		speed = math.max(currentSpeed - studs(config.SpeedDecayMeters) * dt, targetSpeed)
	end
	local direction = if currentSpeed > 1e-3 then current.Unit else target.Unit
	if targetSpeed > 1e-3 then
		direction = direction:Lerp(target.Unit, expAlpha(config.TurnRate, dt))
		direction = if direction.Magnitude > 1e-3 then direction.Unit else target.Unit
	end
	return direction * speed
end

-- Formation velocity when following the jumpmaster, or nil if not following.
function SkydiveClient:_followVelocity(root: BasePart): Vector3?
	self.followingName = nil
	if self._brokeOff then
		return nil
	end
	local leaderId = self._player:GetAttribute(PlayerAttributes.FollowLeader)
	if type(leaderId) ~= "number" or leaderId == 0 then
		return nil
	end
	local leader = Players:GetPlayerByUserId(leaderId)
	local leaderCharacter = leader and leader.Character
	local leaderRoot = leaderCharacter and leaderCharacter:FindFirstChild("HumanoidRootPart")
	if
		not leader
		or not leaderRoot
		or not leaderRoot:IsA("BasePart")
		or leaderCharacter:GetAttribute(CharacterAttributes.Skydiving) ~= true
	then
		return nil
	end
	self.followingName = leader.DisplayName

	local config = MatchConfig.Skydive
	local look = leaderRoot.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-flatLook.Z, 0, flatLook.X)
	local slot = self._player:GetAttribute(PlayerAttributes.SquadSlot) or 2
	local side = if slot % 2 == 0 then -1 else 1
	local offset = right * side * studs(config.FollowSideSpacingMeters)
		- flatLook * studs(config.FollowBackSpacingMeters)
		+ Vector3.new(0, 2, 0)
	local desired = leaderRoot.Position + offset
	local velocity = leaderRoot.AssemblyLinearVelocity + (desired - root.Position) * config.FollowGain
	local maxSpeed = studs(config.MaxDiveSpeedMeters) * 1.5
	if velocity.Magnitude > maxSpeed then
		velocity = velocity.Unit * maxSpeed
	end
	return velocity
end

function SkydiveClient:_step(dt: number)
	local character = self._player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local wanted = character ~= nil and character:GetAttribute(CharacterAttributes.Skydiving) == true

	-- Reset a local landing when the skydive ended, or when a new one started (balloon
	-- launch) before we saw the last one end.
	if not wanted or character:GetAttribute(SKYDIVE_STAMP) ~= self._finishedStamp then
		self._finishedLocally = false
	end
	if
		not character
		or not root
		or not root:IsA("BasePart")
		or not humanoid
		or humanoid.Health <= 0
		or not wanted
		or self._finishedLocally
	then
		if self._active then
			debugPrint(if not wanted then "ended by the server" else "ended (character gone or dead)")
			self:_cleanup(character)
		elseif wanted and self._finishedLocally and not self._waitPrinted then
			self._waitPrinted = true
			debugPrint("landed already, waiting for the server to end the skydive")
		end
		if not wanted then
			self._waitPrinted = false
		end
		return
	end
	if not self._active then
		self:_begin(character, root)
	end

	local config = MatchConfig.Skydive
	OrbitCamera.updateLook(dt)

	local height = groundDistance(root)
	local feet = humanoid.HipHeight + root.Size.Y / 2
	self.altitude = math.max(height - feet, 0) * MatchConfig.MetersPerStud
	self.landing = height - feet <= studs(config.LandingPoseHeightMeters)

	-- FloorMaterial alone can be stale for a moment when a skydive starts mid-air (balloon
	-- launch from a zipline ride): only trust it close to the ground.
	local nearGround = height - feet <= FLOOR_TRUST_HEIGHT
	if height - feet <= TOUCHDOWN_MARGIN or (nearGround and humanoid.FloorMaterial ~= Enum.Material.Air) then
		debugPrint(string.format("touchdown at %.1f studs above ground", height - feet))
		self:_touchDown(character, root)
		return
	end

	local tilt = 0
	if self.landing then
		-- Landing pose: no steering, forward speed fades, soft sink.
		local horizontal = Vector3.new(self._velocity.X, 0, self._velocity.Z)
		horizontal *= 1 - expAlpha(config.LandingBrake, dt)
		local vertical = self._velocity.Y
		local target = -studs(config.LandingSinkMeters)
		vertical += (target - vertical) * expAlpha(4, dt)
		self._velocity = horizontal + Vector3.new(0, vertical, 0)
	else
		local follow = self:_followVelocity(root)
		if follow then
			self._velocity = follow
			local leaderTilt = math.clamp(-follow.Y / studs(config.MaxDiveSpeedMeters), 0, 1)
			tilt = leaderTilt * MAX_TILT
		else
			local wish, dive = self:_wishVelocity(self:_moveVector())
			self._velocity = approach(self._velocity, wish, dt)
			tilt = dive * MAX_TILT
		end
	end

	self.speed = self._velocity.Magnitude * MatchConfig.MetersPerStud
	local linear = self._linear
	if linear then
		linear.VectorVelocity = self._velocity
	end
	local align = self._align
	if align then
		local flat = Vector3.new(self._velocity.X, 0, self._velocity.Z)
		local yaw = if flat.Magnitude > 2 then math.atan2(-flat.X, -flat.Z) else OrbitCamera.yaw
		align.CFrame = CFrame.fromOrientation(-tilt, yaw, 0)
	end

	-- Third-person camera; show your own body while it is out of first person.
	OrbitCamera.place(root.Position, config.CameraDistance, 4)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = 0
		end
	end
end

return SkydiveClient
