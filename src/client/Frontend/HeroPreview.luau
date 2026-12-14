--[[
	HeroPreview

	Puts a hero on the hangar platform (or in the end-of-match lineup) and
	poses it.

	The model is a copy of the player's R15 avatar. When the legend's hero
	meshes are imported (DriftlineAssets.Characters, see the characters
	thread's Shared.Characters.HeroArmor), the copy is dressed in them; until
	then the plain avatar is a stand-in and the menu says so ("hero model in
	production"), so nobody mistakes it for the final hero.

	The copy is purely local: no physics, no collisions, no scripts. Poses come
	from HeroPoses (procedural Motor6D transforms). Each legend has a short
	restrained effect (Kestrel: wind ribbons; Lumen: a sonar ring; Halden: a
	dust ring) that respects reduced motion and reduced flashes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LegendPresentation = require(ReplicatedStorage.Shared.Frontend.LegendPresentation)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local LobbyIdle = require(ReplicatedStorage.Shared.Lobby.LobbyIdle)
local Study = require(ReplicatedStorage.Shared.Characters.KestrelStudy)
local Courier = require(script.Parent.Courier)
local HeroPoses = require(script.Parent.HeroPoses)
local FrontendSettings = require(script.Parent.FrontendSettings)

local HeroPreview = {}
HeroPreview.__index = HeroPreview

local REMOVE_CLASSES = {
	Script = true,
	LocalScript = true,
	ModuleScript = true,
	Sound = true,
	ForceField = true,
	Tool = true,
	BillboardGui = true,
	ProximityPrompt = true,
	Animator = true,
}

-- The characters thread's armour fitter (Shared.Characters.HeroArmor), if present.
-- apply(rig, legendId) dresses a standard R15 rig in the hero's imported meshes
-- and returns false (changing nothing) when that hero isn't imported yet.
local function heroArmor(): any
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = shared and shared:FindFirstChild("Characters")
	local module = folder and folder:FindFirstChild("HeroArmor")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" and type(result.apply) == "function" then
			return result
		end
	end
	return nil
end

-- Makes a lifeless, collision-free local copy of a character model.
local function prepare(source: Model): Model?
	local wasArchivable = source.Archivable
	source.Archivable = true
	local ok, copy = pcall(function()
		return source:Clone()
	end)
	source.Archivable = wasArchivable
	if not ok or not copy then
		return nil
	end
	local rig = copy :: Model
	for _, descendant in rig:GetDescendants() do
		if REMOVE_CLASSES[descendant.ClassName] or descendant.Name == "Animate" then
			descendant:Destroy()
		end
	end
	for _, descendant in rig:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			descendant.LocalTransparencyModifier = 0
		elseif descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = 0
		end
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.PlatformStand = true
		humanoid.BreakJointsOnDeath = false
		pcall(function()
			humanoid.EvaluateStateMachine = false
		end)
	end
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
		root.Transparency = 1
		rig.PrimaryPart = root
	end
	rig.Name = "DriftlinePreviewHero"
	return rig
end

-- Builds the preview rig: a copy of the player's avatar, dressed in the
-- legend's imported hero armour when it exists. Returns the rig and whether it
-- is a stand-in (plain avatar, hero not imported yet).
function HeroPreview.makeRig(legendId: string?, player: Player?, source: Model?): (Model?, boolean)
	local who = player or Players.LocalPlayer
	local character = source or (who and who.Character)
	if not character or not character:FindFirstChildOfClass("Humanoid") then
		return nil, true
	end
	local rig = prepare(character)
	if not rig then
		return nil, true
	end
	local standIn = true
	local armor = heroArmor()
	if armor and legendId then
		local ok, applied = pcall(armor.apply, rig, legendId, source == nil)
		standIn = not (ok and applied == true)
	end
	return rig, standIn
end

-- A neutral grey R15 rig for a squadmate whose character has not streamed in (yields).
function HeroPreview.makeSilhouette(): Model?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok or not model then
		return nil
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Color = Color3.fromRGB(96, 104, 116)
			descendant.Material = Enum.Material.SmoothPlastic
		elseif descendant:IsA("Decal") or descendant:IsA("Shirt") or descendant:IsA("Pants") then
			descendant:Destroy()
		end
	end
	return model
end

-- Skinned hero bodies only deform inside a WorldModel, so a ViewportFrame parent
-- gets one (reused when it already has it). Any other parent is used as is.
function HeroPreview.container(parent: Instance): Instance
	if parent:IsA("ViewportFrame") then
		local existing = parent:FindFirstChildOfClass("WorldModel")
		if existing then
			return existing
		end
		local world = Instance.new("WorldModel")
		world.Parent = parent
		return world
	end
	return parent
end

function HeroPreview.new(parent: Instance, feet: CFrame, legendId: string?, player: Player?, source: Model?)
	local self = setmetatable({}, HeroPreview)
	self._parent = parent
	self._feet = feet
	self._t = 0
	self._introT = 0
	self._intro = nil :: { HeroPoses.Keyframe }?
	self._pose = HeroPoses.Poses.Neutral
	self._motors = {} :: { [string]: Motor6D }
	self._effects = {} :: { Instance }
	self._wind = nil :: BasePart?
	self.legendId = legendId
	self.player = player
	self.standIn = true
	self._source = source
	self._idle = nil :: any -- LobbyIdle when the lobby idle layer is on
	self._gesture = nil :: { frames: { HeroPoses.Keyframe }, t: number }?
	self._lock = 0 -- 0..1 blend toward "square up to the camera"
	self._lockTarget = 0
	self:_rebuild()
	return self
end

-- Rebuilds the rig from the current character (or the source model).
function HeroPreview:rebuild()
	self:_rebuild()
end

-- Swaps the model the rig is copied from (nil = the player's own character).
function HeroPreview:setSource(source: Model?)
	self._source = source
	self:_rebuild()
end

-- Turns the lobby idle layer on (breathing, weight shift, look-around, fidget). seed makes
-- every rig move differently.
function HeroPreview:setLobbyIdle(seed: number?)
	self._idle = if seed then LobbyIdle.new(seed, LobbyConfig.Idle) else nil
end

-- "ReadyOn" | "ReadyOff" (HeroPoses.Gestures). Ignored with reduced motion.
function HeroPreview:playGesture(name: string)
	local frames = HeroPoses.Gestures[name]
	if frames and not FrontendSettings.reducedMotion() then
		self._gesture = { frames = frames, t = 0 }
	end
end

-- Square up to the camera while the match is about to start.
function HeroPreview:setLock(on: boolean)
	self._lockTarget = if on then 1 else 0
	if FrontendSettings.reducedMotion() then
		self._lock = self._lockTarget
	end
end

-- Height of the rig from feet to head top in studs (a default avatar when there is no rig).
function HeroPreview:height(): number
	if self._courier then
		return 5.84
	end
	local rig = self.rig
	if not rig then
		return 5.5
	end
	local _, size = rig:GetBoundingBox()
	return size.Y
end

function HeroPreview:head(): BasePart?
	local head = self.rig and self.rig:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

function HeroPreview:_rebuild()
	self._courier = false
	if self.rig then
		self.rig:Destroy()
		self.rig = nil
	end
	local rig, standIn = HeroPreview.makeRig(self.legendId, self.player, self._source)
	self.standIn = standIn
	if not rig then
		return
	end
	self._motors = {}
	for _, descendant in rig:GetDescendants() do
		if descendant:IsA("Motor6D") then
			self._motors[descendant.Name] = descendant
		end
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	local root = rig.PrimaryPart
	local hip = if humanoid then humanoid.HipHeight else 2
	local rootHalf = if root then root.Size.Y / 2 else 1
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
		hip = 2 -- R6 legs are 2 studs; HipHeight is 0 there
	end
	-- Face the camera (+Z in hangar space is toward the camera; models face -Z).
	rig:PivotTo(self._feet * CFrame.new(0, hip + rootHalf, 0) * CFrame.Angles(0, math.pi, 0))
	self._rootCFrame = rig:GetPivot()
	rig.Parent = HeroPreview.container(self._parent)
	self.rig = rig
	if self.legendId == "Kestrel" and not self._source and not Study.enabled() then
		Courier.request(function(entries)
			if self.rig ~= rig or self.legendId ~= "Kestrel" then
				return
			end
			local model = Courier.clone(entries)
			Courier.pose(model, self._feet, {}, {})
			model.Parent = rig.Parent
			self.rig = model
			self._courier = true
			self.standIn = false
			self._motors = {}
			rig:Destroy()
		end)
	end
end

-- Shows a legend: swaps the model if the legend has its own, sets the pose
-- and plays its intro (unless intros are reduced).
function HeroPreview:setLegend(legendId: string?, playIntro: boolean)
	local changed = legendId ~= self.legendId
	self.legendId = legendId
	if changed or not self.rig then
		self:_rebuild()
	end
	local look = LegendPresentation.get(legendId)
	self._pose = HeroPoses.Poses[look.pose] or HeroPoses.Poses.Neutral
	self:_clearEffects()
	if playIntro and not FrontendSettings.reducedCinematics() and not FrontendSettings.reducedMotion() then
		self._intro = HeroPoses.Intros[look.intro] or HeroPoses.Intros.None
		self._introT = 0
	else
		self._intro = nil
	end
	if look.effect == "Wind" then
		self:_makeWind(look.accent)
	end
end

function HeroPreview:setPose(poseName: string)
	self._pose = HeroPoses.Poses[poseName] or HeroPoses.Poses.Neutral
	self._intro = nil
end

-- ─── Effects ────────────────────────────────────────────────────────────────

function HeroPreview:_clearEffects()
	for _, effect in self._effects do
		effect:Destroy()
	end
	self._effects = {}
	self._wind = nil
end

-- Kestrel: three thin ribbons that curl around the hero, low key.
function HeroPreview:_makeWind(color: Color3)
	local holder = Instance.new("Part")
	holder.Name = "WindRibbons"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = self._feet
	holder.Parent = self._parent
	for i = 0, 2 do
		local angle = i * math.pi * 2 / 3
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(math.cos(angle) * 2.4, 0.6 + i * 1.6, math.sin(angle) * 2.4)
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(math.cos(angle + 2.2) * 2.4, 1.6 + i * 1.6, math.sin(angle + 2.2) * 2.4)
		a1.Parent = holder
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.CurveSize0 = 2.4
		beam.CurveSize1 = -2.4
		beam.Width0 = 0.02
		beam.Width1 = 0.16
		beam.FaceCamera = true
		beam.Segments = 24
		beam.LightEmission = 0.4
		beam.LightInfluence = 0.2
		beam.Color = ColorSequence.new(Color3.fromRGB(220, 245, 255), color)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = holder
	end
	table.insert(self._effects, holder)
	self._wind = holder
end

-- Lumen: a thin ring that expands along the floor and fades.
function HeroPreview:_sonar(color: Color3)
	local ring = Instance.new("Part")
	ring.Name = "SonarRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = if FrontendSettings.reducedFlashes() then 0.8 else 0.45
	ring.Size = Vector3.new(0.05, 2, 2)
	ring.CFrame = self._feet * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = self._parent
	table.insert(self._effects, ring)
	local tween = TweenService:Create(
		ring,
		TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.05, 22, 22), Transparency = 1 }
	)
	tween:Play()
	tween.Completed:Once(function()
		ring:Destroy()
	end)
end

-- Halden: a puff of dust around the planted foot.
function HeroPreview:_dust()
	local emitterPart = Instance.new("Part")
	emitterPart.Name = "StompDust"
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.Transparency = 1
	emitterPart.Size = Vector3.new(3, 0.2, 3)
	emitterPart.CFrame = self._feet * CFrame.new(0.6, 0.1, 0)
	emitterPart.Parent = self._parent
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 146, 140))
	emitter.LightInfluence = 1
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.8) })
	emitter.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(85, 85)
	emitter.Drag = 5
	emitter.Acceleration = Vector3.new(0, 1, 0)
	emitter.Parent = emitterPart
	emitter:Emit(28)
	table.insert(self._effects, emitterPart)
	task.delay(1.4, function()
		emitterPart:Destroy()
	end)
end

function HeroPreview:_onEvent(name: string)
	local look = LegendPresentation.get(self.legendId)
	if name == "Sonar" then
		self:_sonar(look.accent)
	elseif name == "Stomp" then
		self:_dust()
	elseif name == "Burst" and self._wind then
		-- Ribbons briefly brighten with the dash (not with reduced flashes).
		if not FrontendSettings.reducedFlashes() then
			for _, beam in self._wind:GetChildren() do
				if beam:IsA("Beam") then
					beam.LightEmission = 0.8
					task.delay(0.35, function()
						if beam.Parent then
							beam.LightEmission = 0.4
						end
					end)
				end
			end
		end
	end
end

-- ─── Per frame ──────────────────────────────────────────────────────────────

local function toCFrame(angles: Vector3?): CFrame
	if not angles then
		return CFrame.identity
	end
	return CFrame.Angles(math.rad(angles.X), math.rad(angles.Y), math.rad(angles.Z))
end

local V = Vector3.new

-- Base pose + lobby idle layer + gesture + lock-in (spec 11, 6.4). With reduced motion: base pose only.
function HeroPreview:_lobbyPose(base: HeroPoses.Pose, dt: number, reduced: boolean): HeroPoses.Pose
	if reduced then
		return base
	end
	self._lock += math.clamp(self._lockTarget - self._lock, -dt / 0.6, dt / 0.6)
	local lock = self._lock
	local idle = self._idle:step(dt)
	local calm = 1 - lock -- the weight shift and look-around settle while squaring up
	local pose = table.clone(base)
	local function add(joint: string, delta: Vector3)
		pose[joint] = (pose[joint] or Vector3.zero) + delta
	end
	add("Waist", V(idle.breath, 0, 0))
	add("Neck", V(-idle.breath * 0.5 + idle.lookPitch * calm, idle.lookYaw * calm, 0))
	add("LeftShoulder", V(0, 0, -idle.shoulder))
	add("RightShoulder", V(0, 0, idle.shoulder))
	add("Root", V(0, 0, idle.roll * calm))
	add("LeftKnee", V(-math.max(idle.knee, 0) * calm, 0, 0))
	add("RightKnee", V(-math.max(-idle.knee, 0) * calm, 0, 0))
	if idle.fidget > 0 then
		local delta = HeroPoses.Fidgets[self.legendId or ""]
		if delta then
			local wobble = 1
			if self.legendId == "Lumen" then
				wobble = 0.6 + 0.4 * math.sin(idle.fidgetU * math.pi * 10)
			end
			pose = HeroPoses.add(pose, delta, idle.fidget * wobble)
		end
	end
	local gesture = self._gesture
	if gesture then
		gesture.t += dt
		local delta, done = HeroPoses.sample(gesture.frames, gesture.t)
		pose = HeroPoses.add(pose, delta, 1)
		if done then
			self._gesture = nil
		end
	end
	if lock > 0 then
		-- Square up: turn the hips to the camera and centre the weight, chest up a touch.
		local root = pose.Root or Vector3.zero
		pose.Root = V(root.X, root.Y * calm, root.Z)
		pose = HeroPoses.add(pose, { Waist = V(2, 0, 0), Neck = V(4, 0, 0) }, lock)
	end
	return pose
end

function HeroPreview:step(dt: number)
	if not self.rig then
		return
	end
	self._t += dt
	local reduced = FrontendSettings.reducedMotion()
	local pose = self._pose
	if self._intro then
		local before = self._introT
		self._introT += dt
		local done
		pose, done = HeroPoses.sample(self._intro, self._introT)
		for _, event in HeroPoses.events(self._intro, before, self._introT) do
			self:_onEvent(event)
		end
		if done then
			self._intro = nil
		end
	end
	if self._idle then
		pose = self:_lobbyPose(pose, dt, reduced)
	else
		pose = HeroPoses.idle(pose, self._t, if reduced then 0 else 1)
	end

	if self._courier then
		Courier.pose(self.rig, self._feet, pose, self._pose)
	end
	for name, motor in self._motors do
		local angles = pose[name]
		local transform = toCFrame(angles)
		if name == "Root" and pose.RootOffset then
			transform = CFrame.new(pose.RootOffset) * transform
		end
		motor.Transform = transform
	end
	-- R6 rigs have no Root joint we can bend; give them a gentle sway instead.
	if not self._motors.Root and self._rootCFrame and self.rig.PrimaryPart then
		local sway = if reduced then 0 else math.sin(self._t * 0.45) * 0.02
		self.rig.PrimaryPart.CFrame = self._rootCFrame * CFrame.Angles(0, 0, sway)
	end

	if self._wind and not reduced then
		self._wind.CFrame = self._feet * CFrame.Angles(0, self._t * 0.6, 0)
	end
end

function HeroPreview:destroy()
	self:_clearEffects()
	if self.rig then
		self.rig:Destroy()
		self.rig = nil
	end
end

return HeroPreview
