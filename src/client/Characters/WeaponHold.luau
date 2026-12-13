--[[
	WeaponHold

	The third-person weapon hold (spec 10 task C4): the gun a character carries
	and the arm pose that holds it. CharacterPresentation owns the per-frame
	loop and calls in here.

	  Gun     When the character attribute DLWeapon (server, WeaponMirror) names
	          a weapon, the viewmodel's Gun/Guard/Mag blocks (WeaponModels, scaled
	          WeaponHoldConfig.GunScale) are welded to RightHand at the grip. The
	          world LOD (DriftlineAssets.WorldWeapons.<Weapon>, weapon-models W5)
	          replaces them when it is imported: see `findWorldModel`.
	  Pose    Both arms are solved with a two-bone IK (Shared.Characters.ArmIK) in
	          the UpperTorso's frame and written as Motor6D.Transform targets for
	          shoulder, elbow and wrist. The right hand sits on the grip, the left
	          on the weapon's left-hand point; sprinting lowers the gun 35 degrees
	          and turns it across the chest. Weight blends in/out over BlendTime.
	  Range   Only the nearest MaxHeld characters within Range studs carry a gun
	          (refresh every RefreshInterval); the others lose it and use the
	          default arms.

	Everything here is cosmetic: parts are Massless, non-colliding and not
	queryable, so hitboxes (welded to the limbs) and hit registration are unchanged.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmIK = require(ReplicatedStorage.Shared.Characters.ArmIK)
local Config = require(ReplicatedStorage.Shared.Characters.WeaponHoldConfig)
local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local WeaponModels = require(script.Parent.Parent.Gunplay.WeaponModels)

local rad = math.rad

local WeaponHold = {}
WeaponHold.Attribute = "DLWeapon"
WeaponHold.ModelName = "DriftlineHeldWeapon"

local HAND_NAMES = {
	RightHand = true,
	RightSleeve = true,
	LeftHand = true,
	LeftSleeve = true,
	PumpHand = true,
}
-- Hand pointing along the gun: the hand's -Y axis (finger direction at rest) goes to -Z.
local HAND_ROT = CFrame.Angles(math.pi / 2, 0, 0)

export type Side = {
	shoulder: Motor6D,
	elbow: Motor6D,
	wrist: Motor6D,
	shoulderPos: Vector3,
	upperLen: number,
	lowerLen: number,
	wristOffset: Vector3, -- wrist joint in the hand part's frame
}

export type State = {
	weapon: string, -- "" when nothing is held
	weight: number, -- 0..1
	sprint: number, -- 0..1
	allowed: boolean, -- inside Range / MaxHeld
	active: boolean, -- wrote transforms last frame
	gun: Model?,
	gunWeapon: string?,
	leftPoint: Vector3, -- left hand, in gun space (unscaled)
	right: Side?,
	left: Side?,
}

function WeaponHold.newState(): State
	return {
		weapon = "",
		weight = 0,
		sprint = 0,
		allowed = true,
		active = false,
		gun = nil,
		gunWeapon = nil,
		leftPoint = Config.GripPoint + Config.LeftHandFallback,
		right = nil,
		left = nil,
	}
end

-- Reads limb lengths and joint offsets from the character's own Motor6Ds, so
-- the solver follows whatever proportions R15 has. nil when a joint is missing.
function WeaponHold.readSide(character: Model, prefix: string): Side?
	local function motor(partName: string, name: string): Motor6D?
		local part = character:FindFirstChild(partName)
		local found = part and part:FindFirstChild(name)
		return if found and found:IsA("Motor6D") then found else nil
	end
	local shoulder = motor(prefix .. "UpperArm", prefix .. "Shoulder")
	local elbow = motor(prefix .. "LowerArm", prefix .. "Elbow")
	local wrist = motor(prefix .. "Hand", prefix .. "Wrist")
	if not (shoulder and elbow and wrist) then
		return nil
	end
	return {
		shoulder = shoulder,
		elbow = elbow,
		wrist = wrist,
		shoulderPos = shoulder.C0.Position,
		upperLen = (elbow.C0.Position - shoulder.C1.Position).Magnitude,
		lowerLen = (wrist.C0.Position - elbow.C1.Position).Magnitude,
		wristOffset = wrist.C1.Position,
	}
end

-- Gun-space point of the left hand for a built viewmodel (nil = use the fallback).
local function leftPointOf(built): Vector3?
	if built.leftHand then
		return built.leftHand
	end
	local index = built.byName and built.byName.PumpHand
	return if index then built.offsets[index].Position else nil
end

-- World LOD hook (weapon-models W5): DriftlineAssets.WorldWeapons.<Weapon>.
-- Returns it when imported; its markers are read once that format is final.
function WeaponHold.findWorldModel(weaponId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local folder = assets and assets:FindFirstChild("WorldWeapons")
	return folder and folder:FindFirstChild(weaponId)
end

-- Transform of the gun root relative to the hand part (right hand center).
local function gunInHand(): CFrame
	return HAND_ROT:Inverse() * CFrame.new(-Config.GripPoint * Config.GunScale)
end
WeaponHold.gunInHand = gunInHand

local function removeGun(state: State)
	if state.gun then
		state.gun:Destroy()
		state.gun = nil
		state.gunWeapon = nil
	end
end

local function attachGun(character: Model, state: State, weaponId: string)
	removeGun(state)
	local hand = character:FindFirstChild("RightHand")
	local weapon = GunplayConfig.Weapons[weaponId]
	if not (hand and hand:IsA("BasePart") and weapon) then
		return
	end
	local ok, built = pcall(WeaponModels.build, weaponId, weapon)
	if not ok or not built then
		return
	end
	local model = Instance.new("Model")
	model.Name = WeaponHold.ModelName
	model:SetAttribute("Weapon", weaponId)
	local scale = Config.GunScale
	local root = gunInHand()
	for index, part in built.parts do
		local group = built.groups and built.groups[index]
		if
			HAND_NAMES[part.Name]
			or group == "LeftArm"
			or group == "RightArm"
			or string.match(part.Name, "^LeftArm")
			or string.match(part.Name, "^RightArm")
		then
			part:Destroy()
			continue
		end
		local offset = built.offsets[index]
		part.Size *= scale
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		local partInHand = root * (CFrame.new(offset.Position * scale) * offset.Rotation)
		part.CFrame = (hand :: BasePart).CFrame * partInHand
		local weld = Instance.new("Weld")
		weld.Part0 = hand :: BasePart
		weld.Part1 = part
		weld.C0 = partInHand
		weld.Parent = part
		part.Parent = model
	end
	built.model:Destroy()
	model.Parent = character
	state.gun = model
	state.gunWeapon = weaponId
	state.leftPoint = leftPointOf(built) or (Config.GripPoint + Config.LeftHandFallback)
end

-- Joint -> target Transform for one hold frame, in the UpperTorso's frame.
-- `aim` = extra gun pitch (radians) the torso does not already carry; `sprint` 0..1.
function WeaponHold.solve(state: State, aim: number, sprint: number): { [string]: CFrame }?
	local right, left = state.right, state.left
	if not (right and left) then
		return nil
	end
	local S = Config.Sprint
	local holdRot = CFrame.Angles(aim + rad(S.Pitch) * sprint, rad(S.Yaw) * sprint, rad(S.Roll) * sprint)
	local rightCenter = Config.RightHand
	local handRot = holdRot * HAND_ROT

	local out: { [string]: CFrame } = {}
	local function arm(side: Side, prefix: string, handCenter: Vector3, pole: Vector3)
		local wristTarget = handCenter + handRot:VectorToWorldSpace(side.wristOffset)
		local sol =
			ArmIK.solve(side.shoulderPos, wristTarget, side.upperLen, side.lowerLen, pole, Config.MaxStretch)
		out[prefix .. "Shoulder"] =
			ArmIK.transformFor(CFrame.identity, sol.upperQ, side.shoulder.C0, side.shoulder.C1)
		out[prefix .. "Elbow"] = ArmIK.transformFor(sol.upperQ, sol.lowerQ, side.elbow.C0, side.elbow.C1)
		out[prefix .. "Wrist"] =
			ArmIK.transformFor(sol.lowerQ, handRot.Rotation, side.wrist.C0, side.wrist.C1)
	end
	arm(right, "Right", rightCenter, Config.RightPole)

	-- Left hand: the gun's left-hand point, carried by the same rotation as the gun.
	local gunRoot = rightCenter - holdRot:VectorToWorldSpace(Config.GripPoint * Config.GunScale)
	local leftCenter = gunRoot + holdRot:VectorToWorldSpace(state.leftPoint * Config.GunScale)
	arm(left, "Left", leftCenter, Config.LeftPole)
	return out
end

-- Picks which of the rigs get a gun: within Range and among the MaxHeld nearest.
-- rigs: { [Model]: { root: BasePart, hold: State? } }
function WeaponHold.refreshAllowed(rigs: { [any]: any }, cameraPos: Vector3)
	local candidates = {}
	for _, rig in rigs do
		local hold: State? = rig.hold
		if hold then
			local distance = (rig.root.Position - cameraPos).Magnitude
			hold.allowed = false
			if distance <= Config.Range then
				table.insert(candidates, { hold = hold, distance = distance })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	for index = 1, math.min(#candidates, Config.MaxHeld) do
		candidates[index].hold.allowed = true
	end
end

-- Advances one rig. Returns the target transforms and the blend weight (nil when
-- nothing is held and the arms are back to the animation).
function WeaponHold.update(
	rig: any,
	dt: number,
	pose: string,
	aim: number,
	blockedPose: boolean
): ({ [string]: CFrame }?, number)
	local state: State = rig.hold
	local character: Model = rig.character
	local value = character:GetAttribute(WeaponHold.Attribute)
	local weapon = if type(value) == "string" then value else ""
	state.weapon = weapon

	local wants = Config.Enabled
		and state.allowed
		and weapon ~= ""
		and not blockedPose
		and GunplayConfig.Weapons[weapon] ~= nil
	local target = if wants then 1 else 0
	local step = dt / math.max(Config.BlendTime, 1e-3)
	state.weight = if state.weight < target
		then math.min(target, state.weight + step)
		else math.max(target, state.weight - step)
	state.sprint = math.clamp(state.sprint + (if pose == "Sprint" then step else -step), 0, 1)

	if wants then
		if state.gunWeapon ~= weapon then
			attachGun(character, state, weapon)
		end
	elseif state.weight <= 0 then
		removeGun(state)
	end

	if state.weight <= 0.001 then
		local wasActive = state.active
		state.active = false
		return if wasActive then {} else nil, 0 -- {} once: lets the layers write the plain animation back
	end
	if not state.right then
		state.right = WeaponHold.readSide(character, "Right")
		state.left = WeaponHold.readSide(character, "Left")
	end
	state.active = true
	local targets = WeaponHold.solve(state, aim, state.sprint)
	return targets, state.weight
end

function WeaponHold.destroy(rig: any)
	if rig.hold then
		removeGun(rig.hold)
	end
end

return WeaponHold
