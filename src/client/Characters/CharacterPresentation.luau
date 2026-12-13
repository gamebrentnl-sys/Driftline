--[[
	CharacterPresentation

	Third-person procedural animation layers on top of the default R15
	animations: aim pitch, speed lean, landing dip, air tuck and mantle reach
	(plus optional crouch/slide poses, see PresentationConfig.FullBodyStances).

	How it layers
	  The Animator writes each Motor6D.Transform before PreSimulation. We add
	  our offsets in PreSimulation. If the Animator didn't touch a joint this
	  frame, Transform still holds our previous result; we detect that and start
	  from the previous base instead, so offsets never accumulate.

	  Every layer is driven by a frame-rate-independent spring (Shared.Gunplay.Spring
	  substeps at 240 Hz), so there is no snapping between states.

	Inputs
	  Other players: character attributes DLPose / DLAim (Shared.Characters.PoseNet).
	  Local player: read straight from the movement controller, and reported to
	  the server for everyone else (12 Hz max, only on change).

	Nothing here moves body parts outside the default animation range by more than
	a few degrees unless FullBodyStances is on, so the visible body keeps matching
	the (standing) hitboxes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Spring = require(ReplicatedStorage.Shared.Gunplay.Spring)
local PoseNet = require(ReplicatedStorage.Shared.Characters.PoseNet)
local Config = require(ReplicatedStorage.Shared.Characters.PresentationConfig)
local HoldConfig = require(ReplicatedStorage.Shared.Characters.WeaponHoldConfig)
local HeroBody = require(ReplicatedStorage.Shared.Characters.HeroBody)
local WeaponHold = require(script.Parent.WeaponHold)

local rad = math.rad

local JOINTS = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	RightHip = "RightUpperLeg",
	LeftHip = "LeftUpperLeg",
	RightKnee = "RightLowerLeg",
	LeftKnee = "LeftLowerLeg",
	RightShoulder = "RightUpperArm",
	LeftShoulder = "LeftUpperArm",
	RightElbow = "RightLowerArm",
	LeftElbow = "LeftLowerArm",
	RightWrist = "RightHand",
	LeftWrist = "LeftHand",
}

type Rig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	motors: { [string]: Motor6D },
	applied: { [Motor6D]: { result: CFrame, base: CFrame } },
	aim: any,
	lean: any,
	landing: any,
	stance: any, -- X = air, Y = mantle, Z = unused
	crouch: any, -- X = crouch, Y = slide
	lastVelocity: Vector3,
	lastAirSpeed: number,
	wasAir: boolean,
	hold: any, -- WeaponHold.State
}

local CharacterPresentation = {}

local rigs: { [Model]: Rig } = {}
local localController: any = nil

local function buildRig(character: Model): Rig?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return nil
	end
	local motors = {}
	for jointName, partName in JOINTS do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(jointName)
		if motor and motor:IsA("Motor6D") then
			motors[jointName] = motor
		end
	end
	return {
		character = character,
		humanoid = humanoid,
		root = root :: BasePart,
		motors = motors,
		applied = {},
		aim = Spring.new(Config.Aim.Frequency, Config.Aim.Damping),
		lean = Spring.new(Config.Lean.Frequency, Config.Lean.Damping),
		landing = Spring.new(Config.Landing.Frequency, Config.Landing.Damping),
		stance = Spring.new(Config.Air.Frequency, Config.Air.Damping),
		crouch = Spring.new(Config.StanceFrequency, 1),
		lastVelocity = Vector3.zero,
		lastAirSpeed = 0,
		wasAir = false,
		hold = WeaponHold.newState(),
	}
end

local function poseOf(rig: Rig, isLocal: boolean): (string, number)
	if isLocal and localController then
		local state = localController.state
		local pose = if state == "Slide"
			then "Slide"
			elseif state == "Mantle" then "Mantle"
			elseif state == "Air" then "Air"
			elseif localController.crouching then "Crouch"
			elseif localController.sprinting then "Sprint"
			else "Ground"
		local look = Workspace.CurrentCamera.CFrame.LookVector
		return pose, math.asin(math.clamp(look.Y, -1, 1))
	end
	local pose = rig.character:GetAttribute(PoseNet.PoseAttribute)
	local aim = rig.character:GetAttribute(PoseNet.AimAttribute)
	return (if type(pose) == "string" then pose else "Ground"), (if type(aim) == "number" then aim else 0)
end

-- Adds `extra` on top of whatever the Animator wrote this frame.
local function layer(rig: Rig, jointName: string, build: (CFrame) -> CFrame)
	local motor = rig.motors[jointName]
	if not motor then
		return
	end
	local current = motor.Transform
	local applied = rig.applied[motor]
	local base = if applied and current == applied.result then applied.base else current
	local result = build(base)
	motor.Transform = result
	rig.applied[motor] = { result = result, base = base }
end

local function blendTo(base: CFrame, target: CFrame, weight: number): CFrame
	if weight <= 0.001 then
		return base
	end
	return base:Lerp(target, math.clamp(weight, 0, 1))
end

local function step(rig: Rig, dt: number, isLocal: boolean)
	local pose, pitch = poseOf(rig, isLocal)
	local root = rig.root
	local velocity = root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local accel = (flat - rig.lastVelocity) / math.max(dt, 1 / 240)
	rig.lastVelocity = flat

	-- Aim pitch.
	rig.aim.target = Vector3.new(math.clamp(pitch, -PoseNet.MaxPitch, PoseNet.MaxPitch), 0, 0)
	local aim = rig.aim:step(dt).X

	-- Speed lean (forward) and turn lean (sideways), in the root's frame.
	local L = Config.Lean
	local forwardSpeed = flat:Dot(root.CFrame.LookVector)
	local sideAccel = accel:Dot(root.CFrame.RightVector)
	local grounded = pose ~= "Air" and pose ~= "Mantle"
	rig.lean.target = if grounded
		then Vector3.new(
			math.clamp(forwardSpeed * L.ForwardPerSpeed, -L.MaxForward, L.MaxForward),
			math.clamp(sideAccel * L.SidePerAccel, -L.MaxSide, L.MaxSide),
			0
		)
		else Vector3.zero
	local lean = rig.lean:step(dt)

	-- Landing dip: kick the spring when we touch down after a real fall.
	local inAir = pose == "Air"
	if inAir then
		rig.lastAirSpeed = math.max(0, -velocity.Y)
	elseif rig.wasAir and rig.lastAirSpeed >= Config.Landing.MinFallSpeed then
		local dip = math.min(Config.Landing.MaxDip, rig.lastAirSpeed * Config.Landing.DipPerSpeed)
		rig.landing:impulse(Vector3.new(0, -dip * Config.Landing.Frequency * 2 * math.pi, 0))
		rig.lastAirSpeed = 0
	end
	rig.wasAir = inAir
	local dipY = rig.landing:step(dt).Y

	rig.stance.target = Vector3.new(if inAir then 1 else 0, if pose == "Mantle" then 1 else 0, 0)
	local stance = rig.stance:step(dt)
	local airW, mantleW = stance.X, stance.Y

	local crouchW, slideW = 0, 0
	if Config.FullBodyStances then
		rig.crouch.target =
			Vector3.new(if pose == "Crouch" then 1 else 0, if pose == "Slide" then 1 else 0, 0)
		local c = rig.crouch:step(dt)
		crouchW, slideW = c.X, c.Y
	end

	local S, C, A = Config.Slide, Config.Crouch, Config.Air

	-- Weapon hold (C4): targets for shoulder, elbow and wrist; nil = plain animation.
	local hold, holdWeight = WeaponHold.update(rig, dt, pose, aim * Config.Aim.Neck, pose == "Mantle")

	layer(rig, "Root", function(base)
		local posed = base
		if slideW > 0.001 then
			posed = blendTo(
				posed,
				CFrame.new(0, -S.RootDrop, 0) * CFrame.Angles(rad(S.RootLeanBack), rad(S.RootYaw), 0),
				slideW
			)
		end
		if crouchW > 0.001 then
			posed = blendTo(posed, CFrame.new(0, -C.RootDrop, 0), crouchW)
		end
		return CFrame.new(0, dipY, 0) * posed * CFrame.Angles(-rad(lean.X), 0, -rad(lean.Y))
	end)
	layer(rig, "Waist", function(base)
		local extra = CFrame.Angles(aim * Config.Aim.Waist + rad(C.Waist) * crouchW - rad(12) * slideW, 0, 0)
		return base * extra
	end)
	layer(rig, "Neck", function(base)
		return base * CFrame.Angles(aim * Config.Aim.Neck, 0, 0)
	end)
	for _, side in { "Right", "Left" } do
		local lead = side == "Right"
		layer(rig, side .. "Hip", function(base)
			local posed = base
			if slideW > 0.001 then
				posed =
					blendTo(posed, CFrame.Angles(rad(if lead then S.LeadHip else S.TuckHip), 0, 0), slideW)
			end
			if crouchW > 0.001 then
				posed = blendTo(posed, CFrame.Angles(rad(C.Hip), 0, 0), crouchW)
			end
			return posed * CFrame.Angles(rad(A.HipTuck) * airW, 0, 0)
		end)
		layer(rig, side .. "Knee", function(base)
			local posed = base
			if slideW > 0.001 then
				posed =
					blendTo(posed, CFrame.Angles(rad(if lead then S.LeadKnee else S.TuckKnee), 0, 0), slideW)
			end
			if crouchW > 0.001 then
				posed = blendTo(posed, CFrame.Angles(rad(C.Knee), 0, 0), crouchW)
			end
			return posed * CFrame.Angles(-rad(A.KneeTuck) * airW, 0, 0)
		end)
		layer(rig, side .. "Shoulder", function(base)
			local posed = base
			if mantleW > 0.001 then
				posed = blendTo(base, CFrame.Angles(rad(Config.Mantle.ShoulderReach), 0, 0), mantleW)
			end
			local target = hold and hold[side .. "Shoulder"]
			return if target then blendTo(posed, target, holdWeight) else posed
		end)
		for _, joint in { "Elbow", "Wrist" } do
			if hold then
				layer(rig, side .. joint, function(base)
					local target = hold[side .. joint]
					return if target then blendTo(base, target, holdWeight) else base
				end)
			end
		end
	end
end

local function track(character: Model)
	if rigs[character] then
		return
	end
	local rig = buildRig(character)
	if rig then
		rigs[character] = rig
	end
end

local function untrack(character: Model)
	local rig = rigs[character]
	if rig then
		WeaponHold.destroy(rig)
	end
	rigs[character] = nil
end

-- Sends the local pose to the server (other clients see it via attributes).
local function startReporter(player: Player)
	local remote = PoseNet.remote()
	local lastCode, lastPitch, lastSent = 0, 0, 0
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		if not character or not localController then
			return
		end
		local now = os.clock()
		if now - lastSent < 1 / PoseNet.SendRate then
			return
		end
		local rig = rigs[character]
		if not rig then
			return
		end
		local pose, pitch = poseOf(rig, true)
		local code = PoseNet.Codes[pose] or 1
		if code ~= lastCode or math.abs(pitch - lastPitch) >= PoseNet.PitchStep then
			lastCode, lastPitch, lastSent = code, pitch, now
			remote:FireServer(code, pitch)
		end
	end)
end

function CharacterPresentation.start(controller: any?)
	localController = controller
	local player = Players.LocalPlayer

	local function watch(other: Player)
		if other.Character then
			track(other.Character)
		end
		other.CharacterAdded:Connect(track)
		other.CharacterRemoving:Connect(untrack)
	end
	Players.PlayerAdded:Connect(watch)
	for _, other in Players:GetPlayers() do
		watch(other)
	end

	startReporter(player)

	-- Hide your own hero armor while the camera is in your head (first person),
	-- show it when the camera is outside (skydive, orbit, spectating).
	local armorHidden: boolean? = nil
	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local armor = character and character:FindFirstChild("DriftlineArmor")
		local head = character and character:FindFirstChild("Head")
		local camera = Workspace.CurrentCamera
		if not character or not armor or not head or not camera then
			armorHidden = nil
			return
		end
		local hide = (camera.CFrame.Position - (head :: BasePart).Position).Magnitude < 2
		local held = character:FindFirstChild(WeaponHold.ModelName)
		local heldKey = if held then tostring(held:GetAttribute("Weapon")) else ""
		if hide ~= armorHidden or armor:GetAttribute("LocalApplied") ~= heldKey then
			armorHidden = hide
			armor:SetAttribute("LocalApplied", heldKey)
			-- The folder (rigid armour), skinned body meshes and the held gun.
			local groups: { Instance } = { armor }
			if held then
				table.insert(groups, held)
			end
			for _, child in character:GetChildren() do
				if child:GetAttribute(HeroBody.MeshAttr) ~= nil then
					table.insert(groups, child)
				end
			end
			for _, group in groups do
				local parts = group:GetDescendants()
				table.insert(parts, group)
				for _, part in parts do
					if part:IsA("BasePart") then
						part.LocalTransparencyModifier = if hide then 1 else 0
					end
				end
			end
		end
	end)

	if not Config.Enabled then
		return
	end
	local sinceRefresh = HoldConfig.RefreshInterval
	RunService.PreSimulation:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		local cameraPos = camera and camera.CFrame.Position or Vector3.zero
		sinceRefresh += dt
		if sinceRefresh >= HoldConfig.RefreshInterval then
			sinceRefresh = 0
			WeaponHold.refreshAllowed(rigs, cameraPos)
		end
		for character, rig in rigs do
			if not character.Parent or rig.humanoid.Health <= 0 then
				continue
			end
			local isLocal = character == player.Character
			local distance = (rig.root.Position - cameraPos).Magnitude
			-- Your own body is hidden in first person; skip it there.
			if (isLocal and distance < 2) or distance > Config.MaxDistance then
				continue
			end
			step(rig, dt, isLocal)
		end
	end)
end

return CharacterPresentation
