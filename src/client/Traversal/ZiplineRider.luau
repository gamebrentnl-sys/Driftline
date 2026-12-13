--[[
	ZiplineRider (client)

	Grabbing, riding and leaving ziplines and balloon cables
	(docs/specs/map/p0b-traversal.md section 6).

	- Each frame (when not riding) it looks for the nearest cable within
	  AttachRange of your reach point (root + ReachHeight; 64-stud spatial grid)
	  and shows the "E Zipline" prompt. Proximity decides; aiming along a cable
	  (within AimCone, either way) only breaks near-ties between cables.
	- E attaches at once (client prediction) and tells the server; a refusal
	  ("Detach" from the server) drops you where you are.
	- Riding drives the root with a LinearVelocity (like SkydiveClient) plus an
	  AlignOrientation that keeps you upright, facing where you aim. You ease
	  onto the cable over MountTime, then accelerate at Accel to the cable's max.
	- Exits: Space jumps off, C / Ctrl drops off, E lets go, the end of the
	  cable pops you off at full speed (vertical cables: onto the roof).

	The movement controller stands aside while isRiding() is true, and picks
	up the exit velocity through consumeExit() on its next step, so air
	control, slides and wall bounces carry on from the zipline's momentum.
	It calls onGroundedOrMantle() to reset the attach counter (3 per airtime).

	Module state is shared: MovementController and TraversalMain require the
	same instance. Nothing runs until start() is called.
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cable = require(ReplicatedStorage.Shared.Traversal.Cable)
local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)

local ZIP = TraversalConfig.Zipline
local BALLOON = TraversalConfig.Balloon
local BUILD = TraversalConfig.Build
local NAMES = TraversalConfig.Names
local REQUESTS = TraversalConfig.Requests
local CUES = TraversalConfig.Cues

local RENDER_STEP_NAME = "DriftlineZipline"
local ACTION_DETACH = "DriftlineZiplineDetach"
local ACTION_GRAB = "DriftlineZiplineGrab"
local TEST_ATTRIBUTE = "DriftlineTraversalTest"
local ACTION_JUMP = "DriftlineZiplineJump"
local ACTION_CROUCH = "DriftlineZiplineCrouch"
local POSITION_GAIN = 14 -- per second: how hard the rider is pulled onto the cable line
local MAX_CORRECTION = 40 -- studs/s
local SKYDIVING_ATTRIBUTE = "DriftlineSkydiving"
local DOWNED_ATTRIBUTE = "DriftlineDowned"
local SUSPENDED_ATTRIBUTE = "DriftlineMovementSuspended"
local TOP_WAIT = 2 -- seconds a balloon rider waits at the top for the server's launch
local MAX_STEP = 0.25 -- seconds: longest frame the ride trusts
local AIM_TIE_BREAK = 1.5 -- studs: a cable you aim along wins over one this much closer

export type Exit = {
	velocity: Vector3,
	jumped: boolean,
	reason: string,
}

type CableInfo = {
	cable: Cable.Cable,
	balloon: string?,
	topLook: Vector3?,
}

type Ride = {
	id: string,
	info: CableInfo,
	t: number,
	sign: number,
	speed: number,
	maxSpeed: number,
	elapsed: number,
	mountOffset: Vector3, -- where you grabbed, relative to the hang point; fades over MountTime
	lastPosition: Vector3,
	stuckTime: number,
	topTime: number,
	loopCued: boolean,
	dismount: number?, -- seconds into the roof dismount (vertical lines), nil before
	dismountFrom: Vector3?,
	dismountTo: Vector3?,
}

local ZiplineRider = {}
local dismountStep: (Ride, BasePart, number) -> boolean

local cables: { [string]: CableInfo } = {}
local grid: { [string]: { string } } = {}
local ride: Ride? = nil
local pendingExit: Exit? = nil
local attachesUsed = 0
local lastOffLine = -math.huge
local lastExit = -math.huge
local remote: RemoteEvent? = nil
local player: Player? = nil
local candidate: { id: string, t: number }? = nil
local prompt: ProximityPrompt? = nil
local promptAttachment: Attachment? = nil
local linear: LinearVelocity? = nil
local align: AlignOrientation? = nil
local rideAttachment: Attachment? = nil
local cueEvent: BindableEvent? = nil
local startedFlag = false
local stateGetter: (() -> string)? = nil

-- ─── Public interface for the movement controller ──────────────────────────

function ZiplineRider.isRiding(): boolean
	return ride ~= nil
end

-- The exit to hand to the movement controller (once), or nil.
function ZiplineRider.consumeExit(): Exit?
	local exit = pendingExit
	pendingExit = nil
	return exit
end

-- Landing or starting a mantle resets the attach counter (Apex rule).
function ZiplineRider.onGroundedOrMantle()
	attachesUsed = 0
end

-- Speed along the cable (for the debug HUD), 0 when not riding.
function ZiplineRider.speed(): number
	return if ride then ride.speed else 0
end

-- Lets the rider see the movement state ("Mantle" blocks grabbing).
function ZiplineRider.setStateGetter(getter: () -> string)
	stateGetter = getter
end

-- ─── Cable registry (ReplicatedStorage.DriftlineCables) ────────────────────

local function cellKey(x: number, z: number): string
	return string.format("%d,%d", math.floor(x / BUILD.GridCell), math.floor(z / BUILD.GridCell))
end

local function addToGrid(id: string, cable: Cable.Cable)
	-- Every cell the cable's samples (and the AttachRange around them) touch.
	local seen = {}
	local reach = ZIP.AttachRange + 1
	for _, point in Cable.samples(cable, BUILD.GridCell / 4) do
		for dx = -1, 1 do
			for dz = -1, 1 do
				local key = cellKey(point.X + dx * reach, point.Z + dz * reach)
				if not seen[key] then
					seen[key] = true
					grid[key] = grid[key] or {}
					table.insert(grid[key], id)
				end
			end
		end
	end
end

local function removeFromGrid(id: string)
	for key, list in grid do
		local index = table.find(list, id)
		if index then
			table.remove(list, index)
			if #list == 0 then
				grid[key] = nil
			end
		end
	end
end

function ZiplineRider.addCable(config: Instance)
	local id = config:GetAttribute("Id")
	local a = config:GetAttribute("A")
	local b = config:GetAttribute("B")
	if type(id) ~= "string" or typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then
		return
	end
	if cables[id] then
		removeFromGrid(id)
	end
	local sag = config:GetAttribute("Sag")
	local cable = Cable.new(id, a, b, if type(sag) == "number" then sag else 0, ZIP.VerticalAngle)
	local balloon = config:GetAttribute("Balloon")
	local topLook = config:GetAttribute("TopLook")
	cables[id] = {
		cable = cable,
		balloon = if type(balloon) == "string" then balloon else nil,
		topLook = if typeof(topLook) == "Vector3" then topLook else nil,
	}
	addToGrid(id, cable)
end

function ZiplineRider.removeCable(id: string)
	cables[id] = nil
	removeFromGrid(id)
end

-- ─── Helpers ────────────────────────────────────────────────────────────────

local function cue(name: string, position: Vector3)
	local event = cueEvent
	if event then
		event:SetAttribute("DriftlineAudioCue", name)
		event:Fire(name, position)
	end
end

local function characterParts(): (Model?, Humanoid?, BasePart?)
	local character = player and player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return character, nil, nil
	end
	return character, humanoid, root
end

local function blocked(character: Model, humanoid: Humanoid): boolean
	return humanoid.Health <= 0
		or character:GetAttribute(DOWNED_ATTRIBUTE) == true
		or character:GetAttribute(SKYDIVING_ATTRIBUTE) == true
		or character:GetAttribute(SUSPENDED_ATTRIBUTE) == true
		or character:GetAttribute("DriftlineInPod") == true
end

local function flatUnit(v: Vector3): Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 1e-4 then flat.Unit else Vector3.zero
end

local function cameraLook(): Vector3
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
end

-- Where you reach from: about head height. Range checks (client and server) use this.
function ZiplineRider.reachPoint(root: BasePart): Vector3
	return root.Position + Vector3.new(0, ZIP.ReachHeight, 0)
end

local function hangPoint(cable: Cable.Cable, t: number): Vector3
	return Cable.point(cable, t) - Vector3.new(0, ZIP.HangOffset, 0)
end

-- ─── Finding a cable to grab ────────────────────────────────────────────────

--[[
	The best cable to grab from `position` (the reach point) with aim `look`, or nil.
	The closest cable in AttachRange wins; one you aim along gets AIM_TIE_BREAK studs of credit.
	Pure apart from the registry; exposed for tests.
]]
function ZiplineRider.findCandidate(position: Vector3, look: Vector3, _inAir: boolean?): (string?, number?)
	local list = grid[cellKey(position.X, position.Z)]
	if not list then
		return nil, nil
	end
	local cosCone = math.cos(math.rad(ZIP.AimCone))
	local bestId, bestT, bestDistance = nil, nil, math.huge
	for _, id in list do
		local info = cables[id]
		if not info then
			continue
		end
		local cable = info.cable
		local point, t, distance = Cable.closest(cable, position)
		if info.balloon then
			-- Balloons: only the bottom of the winch cable, near the ring.
			if (point - cable.a).Magnitude > BALLOON.ClientGrabHeight then
				continue
			end
		end
		if distance > ZIP.AttachRange then
			continue
		end
		-- Proximity decides; aiming along a (non-vertical) cable only breaks near-ties.
		local score = distance
		if not cable.vertical then
			local direction = Cable.direction(cable, t)
			local alignment = math.abs(flatUnit(direction):Dot(flatUnit(look)))
			if alignment >= cosCone then
				score -= AIM_TIE_BREAK
			end
		end
		if score >= bestDistance then
			continue
		end
		bestId, bestT, bestDistance = id, t, score
	end
	return bestId, bestT
end

-- Whether you may grab now, and why not (for the Studio debug output).
local function grabState(character: Model, humanoid: Humanoid, now: number): (boolean, string?)
	if ride then
		return false, "already riding"
	end
	if blocked(character, humanoid) then
		return false, "dead, downed, skydiving, in a pod or movement suspended"
	end
	if now - lastExit < ZIP.ReattachDelay then
		return false, "just let go"
	end
	if stateGetter and stateGetter() == "Mantle" then
		return false, "mantling"
	end
	if now - lastOffLine >= ZIP.AirtimeReset then
		attachesUsed = 0
	end
	if attachesUsed >= ZIP.AttachesPerAirtime then
		return false, "3 grabs this airtime"
	end
	return true, nil
end

local function canGrab(character: Model, humanoid: Humanoid, now: number): boolean
	return (grabState(character, humanoid, now))
end

local function debugPrint(...: any)
	if RunService:IsStudio() then
		print("[Traversal]", ...)
	end
end

local function updatePrompt(id: string?, t: number?)
	local p = prompt
	local holder = promptAttachment
	if not p or not holder then
		return
	end
	if not id or not t then
		candidate = nil
		p.Enabled = false
		return
	end
	local info = cables[id]
	candidate = { id = id, t = t }
	holder.WorldPosition = Cable.point(info.cable, t)
	p.ActionText = if info.balloon then "Storm balloon" else "Zipline"
	p.Enabled = true
end

-- ─── Riding ─────────────────────────────────────────────────────────────────

local function bindExits()
	ContextActionService:BindActionAtPriority(ACTION_DETACH, function(_, state)
		if state == Enum.UserInputState.Begin then
			ZiplineRider.exit("Detach")
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
	ContextActionService:BindActionAtPriority(ACTION_JUMP, function(_, state)
		if state == Enum.UserInputState.Begin then
			ZiplineRider.exit("Jump")
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:BindActionAtPriority(ACTION_CROUCH, function(_, state)
		if state == Enum.UserInputState.Begin then
			ZiplineRider.exit("Crouch")
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)
end

local function unbindExits()
	ContextActionService:UnbindAction(ACTION_DETACH)
	ContextActionService:UnbindAction(ACTION_JUMP)
	ContextActionService:UnbindAction(ACTION_CROUCH)
end

local function destroyConstraints()
	for _, instance in { linear, align, rideAttachment } do
		if instance then
			(instance :: Instance):Destroy()
		end
	end
	linear = nil
	align = nil
	rideAttachment = nil
end

-- Starts riding cable `id` from parameter t (client prediction; the server confirms).
-- look (optional) replaces the camera aim for choosing the direction (Studio test hook).
function ZiplineRider.attach(id: string, t: number, lookOverride: Vector3?): boolean
	local info = cables[id]
	local character, humanoid, root = characterParts()
	if not info or not character or not humanoid or not root then
		debugPrint("grab refused: no cable or no character", id)
		return false
	end
	local ok, why = grabState(character, humanoid, os.clock())
	if not ok then
		debugPrint("grab refused:", why)
		return false
	end
	local cable = info.cable
	local look = lookOverride or cameraLook()
	local sign = if info.balloon
		then (if cable.chord.Y >= 0 then 1 else -1)
		else Cable.travelSign(cable, t, look)
	local direction = Cable.direction(cable, t) * sign
	local maxSpeed = if info.balloon
		then BALLOON.RiseSpeed
		elseif cable.vertical then ZIP.VerticalSpeed
		else ZIP.Speed
	-- Keep the speed you bring along the cable (never above its max); balloons pull at full speed.
	local speed = if info.balloon
		then maxSpeed
		else math.clamp(root.AssemblyLinearVelocity:Dot(direction), 0, maxSpeed)

	attachesUsed += 1
	ride = {
		id = id,
		info = info,
		t = t,
		sign = sign,
		speed = speed,
		maxSpeed = maxSpeed,
		elapsed = 0,
		mountOffset = root.Position - hangPoint(cable, t),
		lastPosition = root.Position,
		stuckTime = 0,
		topTime = 0,
		loopCued = false,
	}

	local attachment = Instance.new("Attachment")
	attachment.Name = "DriftlineZiplineAttachment"
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "DriftlineZiplineVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = direction * speed
	velocity.Parent = root
	local orientation = Instance.new("AlignOrientation")
	orientation.Name = "DriftlineZiplineOrientation"
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.MaxTorque = math.huge
	orientation.Responsiveness = 60
	orientation.CFrame = CFrame.lookAt(Vector3.zero, flatUnit(look) + Vector3.new(0, 0, 1e-4))
	orientation.Parent = root
	rideAttachment = attachment
	linear = velocity
	align = orientation

	humanoid.AutoRotate = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	updatePrompt(nil, nil)
	bindExits()

	if remote then
		if info.balloon then
			remote:FireServer(REQUESTS.Balloon, info.balloon)
		else
			remote:FireServer(REQUESTS.Attach, id, t)
		end
	end
	cue(if info.balloon then CUES.BalloonGrab else CUES.ZipAttach, root.Position)
	return true
end

-- The velocity to leave with, for an exit reason.
local function exitVelocity(current: Ride, reason: string, root: BasePart): (Vector3, boolean)
	local cable = current.info.cable
	local along = Cable.direction(cable, current.t) * current.sign
	local rideVelocity = along * current.speed
	local look = cameraLook()

	if reason == "Jump" then
		-- A small forward-up hop: JumpOffSpeed along the cable (or along your aim
		-- on vertical cables, where any direction is allowed) plus a normal jump.
		local forward = if cable.vertical then flatUnit(look) else flatUnit(along)
		local jumpSpeed = math.sqrt(2 * Workspace.Gravity * MovementConfig.JumpHeight)
		return forward * ZIP.JumpOffSpeed + Vector3.new(0, jumpSpeed, 0), true
	elseif reason == "Crouch" then
		-- Drop straight down, keeping forward speed (capped).
		local flat = Vector3.new(rideVelocity.X, 0, rideVelocity.Z)
		if flat.Magnitude > ZIP.ExitSpeedManual then
			flat = flat.Unit * ZIP.ExitSpeedManual
		end
		return flat + Vector3.new(0, math.min(rideVelocity.Y, 0), 0), false
	elseif reason == "End" then
		local velocity = rideVelocity
		if velocity.Magnitude > ZIP.Speed then
			velocity = velocity.Unit * ZIP.Speed
		end
		if cable.vertical and current.sign * cable.chord.Y > 0 then
			-- After the roof dismount: step onto the roof with a small forward push.
			local push = current.info.topLook or flatUnit(look)
			return flatUnit(push) * ZIP.RoofPush, false
		end
		return velocity, false
	elseif reason == "Launch" then
		-- Balloon top: the server's skydive takes over; leave with a small pop.
		local forward = flatUnit(look)
		return forward * BALLOON.LaunchForwardSpeed + Vector3.new(0, BALLOON.LaunchUpSpeed, 0), false
	end
	-- "Detach" (E), refused by the server, downed, stuck: let go with capped speed.
	local velocity = rideVelocity
	if velocity.Magnitude > ZIP.ExitSpeedManual then
		velocity = velocity.Unit * ZIP.ExitSpeedManual
	end
	local _ = root
	return velocity, false
end

--[[
	Leaves the cable. reason: "Jump" | "Crouch" | "Detach" | "End" | "Launch" |
	"Server" | "Downed" | "Stuck". tellServer defaults to true.
]]
function ZiplineRider.exit(reason: string, tellServer: boolean?)
	local current = ride
	if not current then
		return
	end
	local _, humanoid, root = characterParts()
	ride = nil
	unbindExits()
	destroyConstraints()
	local now = os.clock()
	lastExit = now
	lastOffLine = now

	local velocity, jumped = Vector3.zero, false
	if root then
		velocity, jumped = exitVelocity(current, reason, root)
		root.AssemblyLinearVelocity = velocity
	end
	if humanoid then
		humanoid.AutoRotate = true
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	pendingExit = { velocity = velocity, jumped = jumped, reason = reason }

	if tellServer ~= false and remote and reason ~= "Launch" then
		remote:FireServer(REQUESTS.Detach)
	end
	if root then
		cue(if reason == "Launch" then CUES.BalloonLaunch else CUES.ZipDetach, root.Position)
	end
	if reason == "Launch" and root and RunService:IsStudio() then
		-- Studio check: the match skydive (SkydiveClient) should have taken over by now.
		local launchedRoot = root
		task.delay(0.4, function()
			local character = launchedRoot.Parent
			if
				character
				and character:GetAttribute(SKYDIVING_ATTRIBUTE) == true
				and not launchedRoot:FindFirstChild("DriftlineSkydiveVelocity")
			then
				warn(
					"[Traversal] balloon launch: the skydive did not take over (check Output for [Skydive] lines)"
				)
			end
		end)
	end
end

-- One frame of the roof dismount. Returns true when it is done.
dismountStep = function(current: Ride, root: BasePart, dt: number): boolean
	if not current.dismount then
		local push = current.info.topLook or flatUnit(cameraLook())
		push = flatUnit(push)
		current.dismount = 0
		current.dismountFrom = root.Position
		current.dismountTo = root.Position + Vector3.new(0, ZIP.DismountRise, 0) + push * ZIP.DismountForward
	end
	local from = current.dismountFrom :: Vector3
	local to = current.dismountTo :: Vector3
	current.dismount = (current.dismount :: number) + dt
	local alpha = math.clamp((current.dismount :: number) / ZIP.DismountTime, 0, 1)
	-- Rise early (ease out), move over late (ease in-out): clears the roof edge first.
	local rise = 1 - (1 - alpha) ^ 3
	local over = alpha * alpha * (3 - 2 * alpha)
	local delta = to - from
	local target = from + Vector3.new(0, delta.Y * rise, 0) + Vector3.new(delta.X, 0, delta.Z) * over
	local l = linear
	if l then
		local velocity = (target - root.Position) * POSITION_GAIN * 1.5
		if velocity.Magnitude > MAX_CORRECTION then
			velocity = velocity.Unit * MAX_CORRECTION
		end
		l.VectorVelocity = velocity
	end
	return alpha >= 1
end

local function rideStep(current: Ride, dt: number)
	local character, humanoid, root = characterParts()
	if not character or not humanoid or not root or not root.Parent then
		ZiplineRider.exit("Server", true)
		return
	end
	if character:GetAttribute(SKYDIVING_ATTRIBUTE) == true then
		-- The server launched the balloon skydive.
		ZiplineRider.exit("Launch", false)
		return
	end
	if blocked(character, humanoid) then
		ZiplineRider.exit("Downed")
		return
	end

	local cable = current.info.cable
	current.elapsed += dt
	current.speed = math.min(current.speed + ZIP.Accel * dt, current.maxSpeed)
	if current.speed >= current.maxSpeed - 0.01 and not current.loopCued then
		current.loopCued = true
		cue(CUES.ZipLoop, root.Position)
	end

	current.t = Cable.advance(cable, current.t, current.sign * current.speed * dt)
	local atEnd = (current.sign > 0 and current.t >= 1) or (current.sign < 0 and current.t <= 0)
	local along = Cable.direction(cable, current.t) * current.sign

	-- Ease from where you grabbed onto the hang line over MountTime.
	local hang = hangPoint(cable, current.t)
	local alpha = math.clamp(current.elapsed / ZIP.MountTime, 0, 1)
	local eased = 1 - (1 - alpha) * (1 - alpha)
	local target = hang + current.mountOffset * (1 - eased)

	if atEnd then
		if current.info.balloon then
			-- Hold at the top until the server launches the skydive.
			current.topTime += dt
			current.speed = 0
			if current.topTime > TOP_WAIT then
				ZiplineRider.exit("End")
				return
			end
		elseif cable.vertical and current.sign * cable.chord.Y > 0 then
			-- Top of a vertical line: a short scripted climb up and over onto the roof,
			-- like Apex's zipline-top pop, so you always land on the ledge.
			if dismountStep(current, root, dt) then
				ZiplineRider.exit("End")
			end
			return
		else
			ZiplineRider.exit("End")
			return
		end
	end

	local correction = (target - root.Position) * POSITION_GAIN
	if correction.Magnitude > MAX_CORRECTION then
		correction = correction.Unit * MAX_CORRECTION
	end
	local feedForward = if atEnd then Vector3.zero else along * current.speed
	local l = linear
	if l then
		l.VectorVelocity = feedForward + correction
	end
	local a = align
	if a then
		local face = flatUnit(cameraLook())
		if face.Magnitude > 0.5 then
			a.CFrame = CFrame.lookAt(Vector3.zero, face)
		end
	end

	-- Blocked by geometry (the cable runs too close to something): drop off.
	if current.elapsed > ZIP.MountTime and not atEnd and current.speed > 4 then
		local moved = (root.Position - current.lastPosition).Magnitude
		if moved < current.speed * dt * 0.3 then
			current.stuckTime += dt
			if current.stuckTime >= ZIP.StuckTime then
				ZiplineRider.exit("Stuck")
				return
			end
		else
			current.stuckTime = 0
		end
	end
	current.lastPosition = root.Position
end

local function idleStep()
	local character, humanoid, root = characterParts()
	if not character or not humanoid or not root then
		updatePrompt(nil, nil)
		return
	end
	if not canGrab(character, humanoid, os.clock()) then
		updatePrompt(nil, nil)
		return
	end
	local id, t = ZiplineRider.findCandidate(ZiplineRider.reachPoint(root), cameraLook())
	updatePrompt(id, t)
end

-- ─── Start ──────────────────────────────────────────────────────────────────

function ZiplineRider.start(localPlayer: Player, event: RemoteEvent)
	if startedFlag then
		return
	end
	startedFlag = true
	player = localPlayer
	remote = event
	local cueInstance = ReplicatedStorage.Shared.Traversal:FindFirstChild(NAMES.CueEvent)
	if cueInstance and cueInstance:IsA("BindableEvent") then
		cueEvent = cueInstance
	end

	-- Prompt: a ProximityPrompt on a small invisible local part that follows the nearest
	-- cable point, so it gets the Driftline prompt look (Hud/Prompts) and touch support.
	-- The key itself is bound below (E / gamepad X) and doesn't depend on the prompt.
	local holder = Instance.new("Part")
	holder.Name = "DriftlineZiplinePromptHolder"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(0, -10000, 0)
	holder.Parent = Workspace
	local attachment = Instance.new("Attachment")
	attachment.Name = "DriftlineZiplinePrompt"
	attachment.Parent = holder
	local p = Instance.new("ProximityPrompt")
	p.Name = "DriftlineZiplinePrompt"
	p.ActionText = "Zipline"
	p.ObjectText = ""
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.GamepadKeyCode = Enum.KeyCode.ButtonX
	p.HoldDuration = 0
	p.RequiresLineOfSight = false
	p.MaxActivationDistance = ZIP.AttachRange + ZIP.HangOffset + 8
	p.Enabled = false
	p.Parent = attachment
	p.Triggered:Connect(function()
		local c = candidate
		if c then
			ZiplineRider.attach(c.id, c.t)
		end
	end)
	prompt = p
	promptAttachment = attachment

	-- E / gamepad X grabs the current candidate directly (sunk only when it grabbed, so
	-- other E prompts still work when no cable is in reach). The prompt's own trigger
	-- may fire for the same press; attach() refuses the second call while riding.
	ContextActionService:BindActionAtPriority(ACTION_GRAB, function(_, state)
		if state ~= Enum.UserInputState.Begin or ride then
			return Enum.ContextActionResult.Pass
		end
		local c = candidate
		if c and ZiplineRider.attach(c.id, c.t) then
			return Enum.ContextActionResult.Sink
		end
		if not c and RunService:IsStudio() then
			ZiplineRider.debugNearest()
		end
		return Enum.ContextActionResult.Pass
	end, false, 2900, Enum.KeyCode.E, Enum.KeyCode.ButtonX)

	if RunService:IsStudio() then
		ZiplineRider._watchTestCommands(localPlayer)
	end

	-- The server refused an attach or took you off: only for the cable you are on
	-- (a late refusal must not drop you from the next line).
	event.OnClientEvent:Connect(function(message, reason, cableId)
		local current = ride
		if message == REQUESTS.Detach then
			debugPrint("server refused or detached:", reason, cableId)
		end
		if message == REQUESTS.Detach and current and (cableId == nil or cableId == current.id) then
			ZiplineRider.exit("Server", false)
		end
	end)

	local folder = ReplicatedStorage:WaitForChild(NAMES.CablesFolder, 60)
	if folder then
		for _, child in folder:GetChildren() do
			ZiplineRider.addCable(child)
		end
		folder.ChildAdded:Connect(function(child)
			ZiplineRider.addCable(child)
		end)
		folder.ChildRemoved:Connect(function(child)
			local id = child:GetAttribute("Id")
			if type(id) == "string" then
				ZiplineRider.removeCable(id)
			end
		end)
	end

	-- Before the movement controller (Camera + 1), so an exit is picked up the same frame.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value, function(dt)
		-- Real frame time (capped only against long hitches): at low frame rates a tight cap
		-- slowed the whole ride (Z1 took 25 s at ~35 studs/s in Studio).
		dt = math.min(dt, MAX_STEP)
		local current = ride
		if current then
			rideStep(current, dt)
		else
			idleStep()
		end
	end)

	localPlayer.CharacterAdded:Connect(function()
		if ride then
			ride = nil
			unbindExits()
			destroyConstraints()
		end
		pendingExit = nil
		attachesUsed = 0
	end)
end

-- Studio: prints the nearest cable and its distance (E pressed with nothing in reach).
function ZiplineRider.debugNearest()
	local _, _, root = characterParts()
	if not root then
		return
	end
	local reach = ZiplineRider.reachPoint(root)
	local bestId, bestDistance = nil, math.huge
	for id, info in cables do
		local _, _, distance = Cable.closest(info.cable, reach)
		if distance < bestDistance then
			bestId, bestDistance = id, distance
		end
	end
	local character, humanoid = characterParts()
	if character and humanoid then
		local ok, why = grabState(character, humanoid, os.clock())
		if not ok then
			debugPrint("E: can't grab right now:", why)
			return
		end
	end
	if bestId then
		debugPrint(
			string.format(
				"E: nothing in reach; nearest cable %s is %.1f studs away (reach %d)",
				bestId,
				bestDistance,
				ZIP.AttachRange
			)
		)
	else
		debugPrint("E: no cables registered on this client")
	end
end

--[[
	Studio-only test hook, driven by the player attribute DriftlineTraversalTest
	(set it from the server command bar through TestRig.command, which also
	teleports you next to a line or balloon first). The value is
	"<command>#<counter>" so the same command can be sent twice:
	  grab    grab the nearest cable in reach, whatever you aim at
	  jump | crouch | detach    leave the cable like Space / C / E
	Prints what happened to the Output.
]]
function ZiplineRider.runTestCommand(command: string): boolean
	local character, humanoid, root = characterParts()
	if not character or not humanoid or not root then
		debugPrint("test: no character")
		return false
	end
	if command == "grab" then
		local id, t = ZiplineRider.findCandidate(ZiplineRider.reachPoint(root), cameraLook(), true)
		if not id or not t then
			debugPrint("test: no cable within", ZIP.AttachRange, "studs of", ZiplineRider.reachPoint(root))
			return false
		end
		-- Ride toward the far end, whatever the camera faces.
		local direction = Cable.direction(cables[id].cable, t)
		local ok = ZiplineRider.attach(id, t, if t < 0.5 then direction else -direction)
		debugPrint("test: grab", id, string.format("t=%.3f", t), if ok then "riding" else "refused")
		return ok
	end
	local exits = { jump = "Jump", crouch = "Crouch", detach = "Detach" }
	local reason = exits[command]
	if reason then
		if not ride then
			debugPrint("test: not riding")
			return false
		end
		ZiplineRider.exit(reason)
		debugPrint("test: exit", reason)
		return true
	end
	debugPrint("test: unknown command", command)
	return false
end

function ZiplineRider._watchTestCommands(localPlayer: Player)
	localPlayer:GetAttributeChangedSignal(TEST_ATTRIBUTE):Connect(function()
		local value = localPlayer:GetAttribute(TEST_ATTRIBUTE)
		if type(value) == "string" and value ~= "" then
			local command = string.gsub(string.split(value, "#")[1], "^%s*(.-)%s*$", "%1")
			-- Run on the next frame, after the controller and physics caught up.
			task.defer(ZiplineRider.runTestCommand, command)
		end
	end)
end

-- For tests: clear the registry.
function ZiplineRider._reset()
	table.clear(cables)
	table.clear(grid)
	ride = nil
	pendingExit = nil
	attachesUsed = 0
	lastOffLine = -math.huge
	lastExit = -math.huge
end

return ZiplineRider
