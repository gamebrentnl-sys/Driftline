--[[
	SkinnedArms

	Runtime for the skinned first-person arms (spec 10, H3). The imported model

	  ReplicatedStorage.DriftlineAssets.Arms.<LegendId>
	    Arms_Glove / Arms_Sleeve / Arms_Armor / Arms_Energy   (MeshParts, each with the
	    same 39 Bones inside, rig type Custom, see docs/ASSET_IMPORT.md step J)
	    Marker_Root/Front/Top, Marker_<Side>Shoulder/Elbow/Wrist/Palm

	is cloned into the viewmodel, placed rigidly at the gun's root like any other
	viewmodel part and then posed by writing Bone.Transform every frame:

	  - right arm: stays in the bind pose (right hand on the shared pistol grip)
	  - left arm: two-bone IK (ArmIK) from the shoulder marker to the weapon's
	    Marker_LeftHand, moved by the reload / pump / inspect offsets the viewmodel
	    already computes; the hand follows their rotation, half the roll goes to the
	    twist bone. A target out of reach stops short (no popping).
	  - fingers: PoseBlend of HandPoses (right GripPistol -> GripTrigger by trigger
	    pull, left per-weapon pose -> MagGrab while reaching for the magazine)
	  - clips: bone tracks blend over that pose; a clip that stops halfway (reload
	    cancelled, inspect broken off) fades out instead of snapping

	Authored rotations (HandPoses, clips) are in the rig's Blender rest frames. The importer
	gives the bones other local axes, so every rotation is re-expressed in the bone's real
	frame first (BoneFrames with Shared.Characters.ArmRest). Written raw, the arm swings
	about the wrong axis and the thumbs bend sideways.

	Only rotations are written (no translations), so bone scale/unit questions never
	matter. Without the asset (or without markers/bones) apply() returns false and
	HeroArms (rigid v2 arms) or the weapon's own arms stay.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ArmIK = require(ReplicatedStorage.Shared.Gunplay.ArmIK)
local ArmRest = require(ReplicatedStorage.Shared.Characters.ArmRest)
local BoneFrames = require(ReplicatedStorage.Shared.Gunplay.BoneFrames)
local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local PoseBlend = require(ReplicatedStorage.Shared.Characters.PoseBlend)
local HeroArms = require(script.Parent.HeroArms)

local IK = GunplayConfig.Viewmodel.Ik

local SkinnedArms = {}
SkinnedArms.__index = SkinnedArms

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Driftline] " .. message)
	end
end

local ARM_BONES = { "upperarm", "lowerarm", "lowerarm_twist", "hand" }

type BoneInfo = {
	bone: Bone,
	name: string,
	parentName: string?,
	bindInverse: CFrame, -- design-axes bind rotation, inverted
	bind: CFrame,
}

-- Bind rotation of every bone of one part, in the part's local axes (chain of Bone.CFrame).
local function bindRotations(part: BasePart): { [Bone]: CFrame }
	local result: { [Bone]: CFrame } = {}
	local function rotationOf(bone: Bone): CFrame
		local cached = result[bone]
		if cached then
			return cached
		end
		local parent = bone.Parent
		local rotation = bone.CFrame.Rotation
		if parent and parent:IsA("Bone") then
			rotation = rotationOf(parent) * rotation
		end
		result[bone] = rotation
		return rotation
	end
	for _, descendant in part:GetDescendants() do
		if descendant:IsA("Bone") then
			rotationOf(descendant)
		end
	end
	return result
end

local FINGERS = { "thumb", "index", "middle", "ring", "pinky" }

-- Full bind CFrame (part-local) of every bone of a part.
local function bindFrames(part: BasePart): { [Bone]: CFrame }
	local result: { [Bone]: CFrame } = {}
	local function frameOf(bone: Bone): CFrame
		local cached = result[bone]
		if cached then
			return cached
		end
		local frame = bone.CFrame
		local parent = bone.Parent
		if parent and parent:IsA("Bone") then
			frame = frameOf(parent) * frame
		end
		result[bone] = frame
		return frame
	end
	for _, descendant in part:GetDescendants() do
		if descendant:IsA("Bone") then
			frameOf(descendant)
		end
	end
	return result
end

-- Fallback for a rig without ArmRest data (only an estimate: thumbs and fingertips are off).
-- Per finger bone: C = A^-1 * E, where A is the bone's actual bind frame (design axes) and E the
-- frame HandPoses assumes: Y along the bone, Z towards the palm, X = Y x Z (the curl axis, across
-- the palm). The palm side follows from handedness (right: d x across, left: across x d), so no
-- axis convention of the importer is needed. Transform = C * q * C^-1.
local function fingerFrames(byName: { [string]: BoneInfo }, full: { [Bone]: CFrame }, relative: CFrame)
	local result: { [string]: CFrame } = {}
	local function position(name: string): Vector3?
		local info = byName[name]
		return info and (relative * full[info.bone]).Position
	end
	for _, side in { "l", "r" } do
		local index, pinky = position("index_01_" .. side), position("pinky_01_" .. side)
		if not (index and pinky) or (pinky - index).Magnitude < 1e-4 then
			continue
		end
		local across = (pinky - index).Unit
		for _, finger in FINGERS do
			local previous: Vector3? = nil
			local points = {}
			for i = 1, 3 do
				points[i] = position(string.format("%s_%02d_%s", finger, i, side))
			end
			for i = 1, 3 do
				local here, nextPoint = points[i], points[i + 1]
				local name = string.format("%s_%02d_%s", finger, i, side)
				if not here then
					continue
				end
				local direction: Vector3? = nil
				if nextPoint then
					direction = nextPoint - here
				elseif points[i - 1] then
					direction = here - points[i - 1]
				end
				if not direction or direction.Magnitude < 1e-4 then
					direction = previous
				end
				if direction and direction.Magnitude > 1e-4 then
					local d = direction.Unit
					previous = d
					local n = if side == "r" then d:Cross(across) else across:Cross(d)
					if n.Magnitude > 1e-4 then
						n = n.Unit
						local expected = CFrame.fromMatrix(Vector3.zero, d:Cross(n), d, n)
						result[name] = byName[name].bind:Inverse() * expected
					end
				end
			end
		end
	end
	return result
end

local function quatToCFrame(q): CFrame
	return CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4])
end

-- Returns true when the hero's skinned arms replaced the weapon's own.
function SkinnedArms.apply(built, player: Player?): boolean
	if not built.imported or not player then
		return false
	end
	local legend = player:GetAttribute("Legend")
	if type(legend) ~= "string" then
		return false
	end
	local source = HeroArms.findSource(legend)
	if not source or not source:FindFirstChildWhichIsA("Bone", true) then
		return false
	end

	-- Two import layouts are accepted:
	--   baked:  every Arms_* MeshPart holds its own copy of the bone tree (what the tester builds by hand)
	--   raw:    the importer's layout, one bone tree under a separate holder part ("RootPart") and
	--           Motor6Ds on the MeshParts. The tree is grafted into every mesh below, so a plain
	--           re-import works without manual work (docs/ASSET_IMPORT.md step J).
	local markers: { [string]: Vector3 } = {}
	local meshes: { BasePart } = {}
	local holder: BasePart? = nil
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") then
			local markerName = string.match(descendant.Name, "^Marker_(%w+)")
			if markerName then
				markers[markerName] = descendant.CFrame.Position
			elseif descendant:IsA("MeshPart") and descendant.Name ~= "RootPart" then
				table.insert(meshes, descendant)
			elseif not holder and descendant:FindFirstChildWhichIsA("Bone", true) then
				holder = descendant
			end
		end
	end
	local root, front, top = markers.Root, markers.Front, markers.Top
	if not (root and front and top) or #meshes == 0 then
		warnOnce(legend, `Arms '{legend}' have bones but no Marker_Root/Front/Top. Import the whole FBX.`)
		return false
	end
	for _, side in { "Left", "Right" } do
		for _, joint in { "Shoulder", "Elbow", "Wrist" } do
			if not markers[side .. joint] then
				warnOnce(legend, `Arms '{legend}' miss Marker_{side}{joint}; using the rigid arms.`)
				return false
			end
		end
	end
	local unit = (front - root).Magnitude
	if unit < 1e-4 then
		return false
	end
	local backAxis = (root - front).Unit
	local upAxis = (top - root).Unit
	local rightAxis = upAxis:Cross(backAxis).Unit
	upAxis = backAxis:Cross(rightAxis).Unit
	local frame = CFrame.fromMatrix(root, rightAxis, upAxis, backAxis)
	local scale = 1 / unit
	local function toDesign(point: Vector3): Vector3
		return frame:PointToObjectSpace(point) * scale
	end

	local self = setmetatable({}, SkinnedArms)
	self.legend = legend
	self.importScale = scale
	self.scale = 1
	self.parts = {}
	self.sides = {}

	local rigs = {}
	for _, side in { "l", "r" } do
		local name = if side == "l" then "Left" else "Right"
		rigs[side] = {
			shoulder = toDesign(markers[name .. "Shoulder"]),
			elbow = toDesign(markers[name .. "Elbow"]),
			wrist = toDesign(markers[name .. "Wrist"]),
			pole = if side == "l" then IK.PoleLeft else IK.PoleRight,
		}
	end
	self.rigs = rigs

	-- Support hand: where the arms' palm sits vs where the weapon wants it.
	local palm = if markers.LeftPalm then toDesign(markers.LeftPalm) else rigs.l.wrist
	self.leftShift = if built.leftHand then built.leftHand - palm else Vector3.zero
	self.leftFrame = CFrame.identity
	if built.leftHandFwd and built.leftHandUp and built.leftHand then
		local forward = built.leftHandFwd - built.leftHand
		local up = built.leftHandUp - built.leftHand
		if forward.Magnitude > 1e-4 and up.Magnitude > 1e-4 then
			-- Rotation from the gun axes (the arms are authored on them) to the weapon's frame.
			local f = forward.Unit
			local u = (up - f * up:Dot(f)).Unit
			local r = f:Cross(u)
			local target = CFrame.fromMatrix(Vector3.zero, r, u, -f)
			self.leftFrame = target -- gun frame (right X, up Y, back Z) is the identity
		end
	end

	local leftGroup = HeroArms.leftGroupOf(built)

	local model = Instance.new("Model")
	model.Name = "SkinnedArms"
	for _, sourcePart in meshes do
		local part = sourcePart:Clone()
		for _, child in part:GetChildren() do
			if not (child:IsA("SurfaceAppearance") or child:IsA("Bone")) then
				child:Destroy()
			end
		end
		if holder and not part:FindFirstChildWhichIsA("Bone") then
			-- Raw import: copy the shared tree into this mesh, re-expressing the top bones
			-- relative to the mesh (children keep their parent-relative CFrames).
			for _, topBone in holder:GetChildren() do
				if topBone:IsA("Bone") then
					local copy = topBone:Clone()
					copy.CFrame = sourcePart.CFrame:ToObjectSpace(holder.CFrame * topBone.CFrame)
					copy.Parent = part
				end
			end
		end
		local relative = frame:ToObjectSpace(sourcePart.CFrame)
		local offset = CFrame.new(relative.Position * scale) * relative.Rotation
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.CollisionGroup = GunplayNet.CollisionGroups.Effects
		part:SetAttribute("HeroArm", true)
		part.Parent = model

		-- Bones of this part by name with their bind rotation in design axes.
		local bind = bindRotations(part)
		local byName: { [string]: BoneInfo } = {}
		for bone, rotation in bind do
			local parentBone = bone.Parent
			local design = relative.Rotation * rotation
			byName[bone.Name] = {
				bone = bone,
				name = bone.Name,
				parentName = if parentBone and parentBone:IsA("Bone") then parentBone.Name else nil,
				bind = design,
				bindInverse = design:Inverse(),
			}
		end
		local entry = { part = part, bones = byName, conj = {} :: { [string]: CFrame } }
		if GunplayConfig.Viewmodel.Ik.FingerAutoAxis then
			entry.conj = fingerFrames(byName, bindFrames(part), relative.Rotation)
		end
		-- Exact frames from the rig itself win over the estimate (arm bones have no estimate).
		for name, info in byName do
			local rest = ArmRest[name]
			if rest then
				entry.conj[name] = BoneFrames.conj(info.bind, BoneFrames.quat(rest.rot))
			end
		end
		table.insert(self.parts, entry)

		entry.offset = offset
	end
	if math.abs(scale - 1) > 1e-3 then
		model:ScaleTo(scale)
	end
	model.Parent = built.model
	self.model = model

	-- Bone lookup sanity: every part needs the arm chain, or the rig is not what we expect.
	for _, entry in self.parts do
		for _, side in { "l", "r" } do
			for _, base in ARM_BONES do
				if not entry.bones[`{base}_{side}`] then
					warnOnce(legend, `Arms '{legend}': bone {base}_{side} missing in {entry.part.Name}.`)
					model:Destroy()
					return false
				end
			end
		end
	end

	-- Only commit the swap once all chains pass validation.
	HeroArms.dropWeaponArms(built)
	for _, entry in self.parts do
		table.insert(built.parts, entry.part)
		table.insert(built.offsets, entry.offset)
		table.insert(built.groups, "Skinned")
		if built.looks then
			table.insert(built.looks, string.match(entry.part.Name, "_(%w+)$") or "Glove")
		end
	end
	self.leftPose = "Handguard"
	self.fist = false
	self.last = {}
	self.base = {} -- last IK / finger-pose Transform per bone name (what a clip blends from)
	self.shown = {} :: { [string]: CFrame } -- what a clip (or its fade) last wrote, per bone name
	self.clipKey = nil :: string?
	self.fadeFrom = nil :: { [string]: CFrame }?
	self.fade = 0
	self.lastIk = { l = nil, r = nil }
	self.fingerKey = {}
	self.fingerPose = nil :: string?
	built.skinned = self
	built.leftGroup = leftGroup
	return true
end

-- Rescale for the viewmodel FOV emulation (model:ScaleTo is absolute).
function SkinnedArms:setScale(s: number)
	if self.scale ~= s then
		self.scale = s
		self.model:ScaleTo(self.importScale * s)
	end
end

function SkinnedArms:setLeftPose(name: string)
	self.leftPose = name
end

local IDENTITY = CFrame.identity

local function writeArm(self, side: string, result)
	local deltas = {
		[`upperarm_{side}`] = result.upper,
		[`lowerarm_{side}`] = result.lower,
		[`lowerarm_twist_{side}`] = result.twist,
		[`hand_{side}`] = result.hand,
	}
	for _, entry in self.parts do
		for name, delta in deltas do
			local info = entry.bones[name]
			local parentDelta = if info.parentName then deltas[info.parentName] else nil
			local transform = info.bindInverse
				* (parentDelta and parentDelta:Inverse() or IDENTITY)
				* delta
				* info.bind
			info.bone.Transform = transform
			self.base[name] = transform
		end
	end
end

local function solveSide(self, side: string, wristTarget: Vector3, handRotation: CFrame)
	local last = self.lastIk[side]
	if
		last
		and (last.position - wristTarget).Magnitude < 1e-5
		and last.rotation:FuzzyEq(handRotation, 1e-5)
	then
		return
	end
	self.lastIk[side] = { position = wristTarget, rotation = handRotation }
	local result = ArmIK.pose(self.rigs[side], wristTarget, handRotation)
	self.clamped = result.clamped
	self.lastResult = result
	writeArm(self, side, result)
end

-- Bone-local Transform for a HandPoses quaternion, remapped into this bone's own frame.
local function fingerTransform(entry, bone: string, q): CFrame
	return BoneFrames.remap(entry.conj[bone], quatToCFrame(q))
end

local function writeFingers(self, side: string, weights: { [string]: number })
	local blended = PoseBlend.blend(side, weights)
	for _, entry in self.parts do
		for bone, q in blended do
			local info = entry.bones[bone]
			if info then
				local transform = fingerTransform(entry, bone, q)
				info.bone.Transform = transform
				self.base[bone] = transform
			end
		end
	end
end

--[[
	Per frame, after the viewmodel's offsets are known. All in design space (unscaled):
	  leftChain      the viewmodel's support-hand offset (reload reach, pump)
	  triggerPull    0..1
	  magReach       0..1, how far the support hand has opened/closed on the magazine
	  clipBones      optional { [boneName] = {x,y,z,w} } from the playing clip (bone-local, relative
	                 to bind); clipWeight 0..1 blends them over the IK/finger pose (fade in/out)
	  clipKey, dt    name of the playing clip (nil = none) and the frame time: when the clip
	                 changes or stops halfway, the bones cross-fade from where they are
]]
function SkinnedArms:update(
	leftChain: CFrame,
	triggerPull: number,
	magReach: number,
	clipBones: { [string]: { number } }?,
	clipWeight: number?,
	clipKey: string?,
	dt: number?
)
	-- Left arm IK (the right arm keeps its bind pose on the pistol grip).
	local rig = self.rigs.l
	local wristTarget = leftChain * (rig.wrist + self.leftShift)
	solveSide(self, "l", wristTarget, leftChain.Rotation * self.leftFrame)

	-- Fingers: recompute only when the quantised inputs changed.
	-- Dev switch (Workspace attribute DL_ArmsFist): both hands in the Fist pose through the real
	-- finger path, to check the bone axes in Play without a command-bar script.
	local fist = Workspace:GetAttribute("DL_ArmsFist") == true
	if fist ~= self.fist then
		self.fist = fist
		self.fingerKey.r, self.fingerKey.l = nil, nil
	end
	if fist then
		writeFingers(self, "r", { Fist = 1 })
		writeFingers(self, "l", { Fist = 1 })
		self.fingerKey.r, self.fingerKey.l = -1, -1
		self:_applyClip(clipBones, clipWeight or 0, clipKey, dt or 0)
		return
	end
	local qPull = math.floor(math.clamp(triggerPull, 0, 1) * 20 + 0.5)
	if self.fingerKey.r ~= qPull then
		self.fingerKey.r = qPull
		local pull = qPull / 20
		writeFingers(self, "r", { GripPistol = 1 - pull, GripTrigger = pull })
	end
	local qMag = math.floor(math.clamp(magReach, 0, 1) * 20 + 0.5)
	if self.fingerKey.l ~= qMag or self.fingerPose ~= self.leftPose then
		self.fingerKey.l = qMag
		self.fingerPose = self.leftPose
		local reach = qMag / 20
		writeFingers(self, "l", { [self.leftPose] = 1 - reach, MagGrab = reach })
	end

	self:_applyClip(clipBones, clipWeight or 0, clipKey, dt or 0)
end

-- Clip layer (ClipPlayer): bone tracks override the IK/finger pose, blended by `weight`.
-- A change of clip (or a clip that stops before its end) starts a short cross-fade from the
-- transforms on screen, so a cancelled reload or inspect never snaps.
function SkinnedArms:_applyClip(
	clipBones: { [string]: { number } }?,
	weight: number,
	key: string?,
	dt: number
)
	if key ~= self.clipKey then
		self.clipKey = key
		self.fadeFrom = if next(self.shown) then self.shown else nil
		self.shown = {}
		self.fade = 0
	end
	local fadeFrom = self.fadeFrom
	local alpha = 1
	if fadeFrom then
		self.fade += dt
		local x = math.clamp(self.fade / math.max(IK.InterruptBlend or 0.14, 1e-3), 0, 1)
		alpha = x * x * (3 - 2 * x)
		if alpha >= 1 then
			fadeFrom = nil
			self.fadeFrom = nil
		end
	end
	local shown = self.shown
	local active = if clipBones and weight > 0 then clipBones else nil

	local function write(name: string, q: { number }?)
		local base = self.base[name] or IDENTITY
		local from = fadeFrom and fadeFrom[name]
		local last: CFrame? = nil
		for _, entry in self.parts do
			local info = entry.bones[name]
			if info then
				local target = base
				if q then
					local clip = fingerTransform(entry, name, q)
					target = if weight >= 1 then clip else base:Lerp(clip, weight)
				end
				if from then
					target = from:Lerp(target, alpha)
				end
				info.bone.Transform = target
				last = target
			end
		end
		-- Remember it only while a clip or a fade still owns the bone.
		shown[name] = if q or from then last else nil
	end

	if active then
		for name, q in active do
			write(name, q)
		end
	end
	-- Bones the clip no longer drives: fade back, or hand them back to the IK / finger pose.
	if fadeFrom then
		for name in fadeFrom do
			if not (active and active[name]) then
				write(name, nil)
			end
		end
	end
	for name in shown do
		if not (active and active[name]) and not (fadeFrom and fadeFrom[name]) then
			write(name, nil)
		end
	end
end

-- Bone positions in the world (for the debug coverage tool).
function SkinnedArms:boneWorldPositions(): { Vector3 }
	local out = {}
	local entry = self.parts[1]
	if entry then
		for _, info in entry.bones do
			table.insert(out, info.bone.TransformedWorldCFrame.Position)
		end
	end
	return out
end

return SkinnedArms
