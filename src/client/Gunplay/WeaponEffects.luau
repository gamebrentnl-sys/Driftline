--[[
	WeaponEffects (client)

	The punchy, bright side of shooting:
	  muzzleFlash   energy-style flash: hot core, star petals, a forward jet,
	                a light pulse, sparks and a puff of smoke
	  impact        burst of sparks, a quick flash, dust in the surface's color
	                and a scorch mark that fades out after a while
	  shieldHit     target glows in its shield tier's color, colored sparks
	  shieldBreak   expanding ring, flash and a spray of shards when a shield
	                hits zero
	  ejectCasing   a brass casing that flies out of the ejection port, spins,
	                bounces once and fades

	Particles use Roblox's built-in textures (rbxasset://textures/particles/...),
	so nothing has to be uploaded. Everything sits in the Effects collision
	group so bullets and the camera ignore it. Tuning is in
	GunplayConfig.Effects.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)

local FX = GunplayConfig.Effects

local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

-- Particle count scaled by the player's graphics preset (cosmetic only;
-- hits on players always show their sparks).
local function count(base: number): number
	return math.max(1, math.floor(base * GraphicsQuality.effectScale(Players.LocalPlayer) + 0.5))
end

local WeaponEffects = {}
WeaponEffects.__index = WeaponEffects

type Casing = {
	part: BasePart,
	position: Vector3,
	velocity: Vector3,
	spin: Vector3,
	rotation: CFrame,
	age: number,
	bounced: boolean,
}

local function effectPart(name: string, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.CollisionGroup = GunplayNet.CollisionGroups.Effects
	return part
end

local function sequence(values: { { number } }): NumberSequence
	local points = {}
	for _, v in values do
		table.insert(points, NumberSequenceKeypoint.new(v[1], v[2]))
	end
	return NumberSequence.new(points)
end

local function emitter(parent: Instance, props): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.LockedToPart = false
	e.LightInfluence = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

function WeaponEffects.new(folder: Instance)
	local self = setmetatable({}, WeaponEffects)
	self._folder = folder
	self._casings = {} :: { Casing }
	self._scorches = {} :: { BasePart }
	self._rng = Random.new()

	-- One invisible host part with attachments we move to wherever an effect
	-- happens, then Emit() a burst. Particles stay in world space.
	local host = effectPart("EffectsHost")
	host.Transparency = 1
	host.Size = Vector3.new(0.1, 0.1, 0.1)
	host.CFrame = CFrame.new(0, -10000, 0)
	host.Parent = folder
	self._host = host

	local muzzleAttachment = Instance.new("Attachment")
	muzzleAttachment.Parent = host
	self._muzzleAttachment = muzzleAttachment
	self._muzzleSparks = emitter(muzzleAttachment, {
		Texture = SPARK_TEXTURE,
		Brightness = 6,
		LightEmission = 1,
		Size = sequence({ { 0, 0.12 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.06, 0.16),
		Speed = NumberRange.new(25, 55),
		SpreadAngle = Vector2.new(18, 18),
		EmissionDirection = Enum.NormalId.Front,
		Drag = 6,
	})
	self._muzzleSmoke = emitter(muzzleAttachment, {
		Texture = SMOKE_TEXTURE,
		Color = ColorSequence.new(Color3.fromRGB(190, 200, 215)),
		LightInfluence = 0.6,
		Transparency = sequence({ { 0, 0.7 }, { 1, 1 } }),
		Size = sequence({ { 0, 0.25 }, { 1, 1.1 } }),
		Lifetime = NumberRange.new(0.25, 0.5),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(25, 25),
		EmissionDirection = Enum.NormalId.Front,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Drag = 4,
	})

	local impactAttachment = Instance.new("Attachment")
	impactAttachment.Parent = host
	self._impactAttachment = impactAttachment
	self._impactSparks = emitter(impactAttachment, {
		Texture = SPARK_TEXTURE,
		Brightness = 5,
		LightEmission = 1,
		Size = sequence({ { 0, 0.14 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.12, 0.3),
		Speed = NumberRange.new(14, 34),
		SpreadAngle = Vector2.new(55, 55),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -60, 0),
		Drag = 3,
	})
	self._impactDust = emitter(impactAttachment, {
		Texture = SMOKE_TEXTURE,
		LightInfluence = 0.8,
		Transparency = sequence({ { 0, 0.45 }, { 1, 1 } }),
		Size = sequence({ { 0, 0.3 }, { 1, 1.4 } }),
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(3, 7),
		SpreadAngle = Vector2.new(30, 30),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
		Drag = 5,
	})
	self._shieldShards = emitter(impactAttachment, {
		Texture = SPARK_TEXTURE,
		Brightness = 8,
		LightEmission = 1,
		Size = sequence({ { 0, 0.22 }, { 0.6, 0.12 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.25, 0.55),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(180, 180),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-360, 360),
		Acceleration = Vector3.new(0, -30, 0),
		Drag = 4,
	})

	-- One Highlight reused for the shield glow (Roblox caps how many
	-- Highlights can render at once, so never create one per hit).
	local glow = Instance.new("Highlight")
	glow.Name = "ShieldGlow"
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.Enabled = false
	glow.Parent = folder
	self._shieldGlow = glow
	self._glowToken = 0
	return self
end

-- ─── Muzzle flash ──────────────────────────────────────────────────────────

function WeaponEffects:muzzleFlash(cframe: CFrame, color: Color3, scale: number?)
	local s = (scale or 1) * FX.FlashScale
	local folder = self._folder
	local roll = CFrame.Angles(0, 0, self._rng:NextNumber(0, math.pi * 2))
	local base = cframe * roll
	local parts = {}

	local core = effectPart("FlashCore", Enum.PartType.Ball)
	core.Color = Color3.new(1, 1, 1):Lerp(color, 0.25)
	core.Size = Vector3.new(0.3, 0.3, 0.3) * s
	core.CFrame = base * CFrame.new(0, 0, -0.08 * s)
	table.insert(parts, core)

	-- Star petals around the muzzle.
	local petals = FX.FlashPetals
	for i = 1, petals do
		local angle = (i / petals) * math.pi * 2
		local length = self._rng:NextNumber(0.35, 0.6) * s
		local petal = effectPart("FlashPetal")
		petal.Color = color
		petal.Transparency = 0.15
		petal.Size = Vector3.new(0.05 * s, length, 0.05 * s)
		petal.CFrame = base
			* CFrame.Angles(0, 0, angle)
			* CFrame.new(0, length * 0.5, -0.12 * s)
			* CFrame.Angles(math.rad(-25), 0, 0)
		table.insert(parts, petal)
	end

	-- Forward jet.
	local jetLength = self._rng:NextNumber(0.7, 1.1) * s
	local jet = effectPart("FlashJet")
	jet.Color = color
	jet.Transparency = 0.2
	jet.Size = Vector3.new(0.14 * s, 0.14 * s, jetLength)
	jet.CFrame = base * CFrame.new(0, 0, -jetLength * 0.5 - 0.05)
	table.insert(parts, jet)

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = FX.FlashLightRange
	light.Brightness = FX.FlashLightBrightness
	light.Shadows = false
	light.Parent = core

	for _, part in parts do
		part.Parent = folder
	end

	self._muzzleAttachment.WorldCFrame = cframe
	self._muzzleSparks.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(color, 0.5), color)
	self._muzzleSparks:Emit(count(FX.FlashSparks))
	self._muzzleSmoke:Emit(count(FX.FlashSmoke))

	-- Two frames bright, one frame fading, gone.
	task.delay(FX.FlashTime * 0.6, function()
		for _, part in parts do
			part.Transparency = 0.6
			part.Size *= 0.7
		end
		light.Brightness *= 0.4
	end)
	task.delay(FX.FlashTime, function()
		for _, part in parts do
			part:Destroy()
		end
	end)
end

-- ─── Impacts ───────────────────────────────────────────────────────────────

function WeaponEffects:impact(result: RaycastResult, isCharacter: boolean)
	local position, normal = result.Position, result.Normal
	local surface = CFrame.lookAt(position, position + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	-- surface: +Y points out of the surface.

	local flash = effectPart("ImpactFlash", Enum.PartType.Ball)
	flash.Color = if isCharacter then FX.CharacterImpactColor else FX.ImpactColor
	flash.Size = Vector3.new(0.4, 0.4, 0.4)
	flash.CFrame = CFrame.new(position + normal * 0.06)
	flash.Parent = self._folder
	task.delay(0.04, function()
		flash.Transparency = 0.5
		flash.Size *= 0.6
	end)
	task.delay(0.09, function()
		flash:Destroy()
	end)

	self._impactAttachment.WorldCFrame = surface
	if isCharacter then
		self._impactSparks.Color = ColorSequence.new(FX.CharacterImpactColor)
		self._impactSparks:Emit(FX.ImpactSparks // 2)
		return
	end
	self._impactSparks.Color = ColorSequence.new(Color3.fromRGB(255, 245, 220), FX.ImpactColor)
	self._impactSparks:Emit(count(FX.ImpactSparks))
	local hit = result.Instance
	local dustColor = if hit:IsA("BasePart")
		then hit.Color:Lerp(Color3.fromRGB(200, 200, 200), 0.4)
		else Color3.new(0.7, 0.7, 0.7)
	self._impactDust.Color = ColorSequence.new(dustColor)
	self._impactDust:Emit(count(FX.ImpactDust))

	-- Scorch mark on static world geometry (not on moving or tiny parts).
	if hit:IsA("BasePart") and hit.Anchored and hit.Transparency < 0.5 then
		self:_scorch(surface, position)
	end
end

-- ─── Shields ──────────────────────────────────────────────────────────────

-- Glow the target in its shield color for a moment (shared Highlight).
function WeaponEffects:_glow(target: Instance, color: Color3, strength: number)
	local glow = self._shieldGlow
	self._glowToken += 1
	local token = self._glowToken
	glow.Adornee = target
	glow.FillColor = color
	glow.OutlineColor = color
	glow.FillTransparency = math.clamp(1 - (1 - FX.ShieldFlashFill) * strength, 0, 1)
	glow.OutlineTransparency = math.clamp(1 - 0.6 * strength, 0, 1)
	glow.Enabled = true
	local duration = FX.ShieldFlashTime * (if strength > 1 then 2 else 1)
	TweenService:Create(
		glow,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FillTransparency = 1, OutlineTransparency = 1 }
	):Play()
	task.delay(duration, function()
		if token == self._glowToken and glow.Parent then
			glow.Enabled = false
			glow.Adornee = nil
		end
	end)
end

-- A hit that took shield points: glow + sparks in the tier's color.
function WeaponEffects:shieldHit(target: Instance, position: Vector3, color: Color3)
	self:_glow(target, color, 1)
	local camera = Workspace.CurrentCamera
	local toCamera = if camera then camera.CFrame.Position - position else Vector3.new(0, 0, 1)
	if toCamera.Magnitude < 1e-3 then
		toCamera = Vector3.new(0, 0, 1)
	end
	self._impactAttachment.WorldCFrame = CFrame.lookAt(position, position + toCamera)
		* CFrame.Angles(-math.pi / 2, 0, 0)
	self._impactSparks.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	self._impactSparks:Emit(count(FX.ShieldHitSparks))
end

-- The shield just broke: bright flash, expanding ring, shards, light pulse.
-- Always shown in full (it is gameplay information, not decoration).
function WeaponEffects:shieldBreak(target: Instance, position: Vector3, color: Color3)
	self:_glow(target, color, 1.6)
	local center = position
	if target:IsA("Model") then
		local root = target:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			center = root.Position
		end
	end
	local t = FX.ShieldBreakTime
	local info = TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local flash = effectPart("ShieldBreakFlash", Enum.PartType.Ball)
	flash.Color = color
	flash.Transparency = 0.2
	flash.Size = Vector3.one * 2
	flash.CFrame = CFrame.new(center)
	flash.Parent = self._folder
	TweenService:Create(flash, info, { Size = Vector3.one * 7, Transparency = 1 }):Play()

	local ring = effectPart("ShieldBreakRing", Enum.PartType.Cylinder)
	ring.Color = color
	ring.Transparency = 0.1
	ring.Size = Vector3.new(0.08, 2, 2)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = self._folder
	TweenService:Create(ring, info, { Size = Vector3.new(0.04, 10, 10), Transparency = 1 }):Play()

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 5
	light.Shadows = false
	light.Parent = flash
	TweenService:Create(light, info, { Brightness = 0 }):Play()

	self._impactAttachment.WorldCFrame = CFrame.new(center)
	self._shieldShards.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	self._shieldShards:Emit(FX.ShieldBreakShards)
	task.delay(t, function()
		flash:Destroy()
		ring:Destroy()
	end)
end

function WeaponEffects:_scorch(surface: CFrame, position: Vector3)
	local mark = effectPart("Scorch", Enum.PartType.Cylinder)
	mark.Material = Enum.Material.SmoothPlastic
	mark.Color = Color3.fromRGB(18, 18, 20)
	mark.Transparency = 0.25
	local size = self._rng:NextNumber(0.16, 0.24)
	mark.Size = Vector3.new(0.01, size, size)
	-- A cylinder's axis is X: turn it so the flat face lies on the surface.
	mark.CFrame = (surface - surface.Position + position + (surface.UpVector * 0.006))
		* CFrame.Angles(0, 0, math.pi / 2)
	mark.Parent = self._folder
	local scorches = self._scorches
	table.insert(scorches, mark)
	if #scorches > count(FX.MaxScorches) then
		table.remove(scorches, 1):Destroy()
	end
	task.delay(FX.ScorchLifetime, function()
		if mark.Parent then
			mark:Destroy()
		end
	end)
end

-- ─── Casings ───────────────────────────────────────────────────────────────

--[[
	port: world CFrame of the ejection port. camera: used to throw the casing
	out to the right and slightly up/back from your view, like Apex does.
]]
function WeaponEffects:ejectCasing(port: CFrame, camera: CFrame, isShell: boolean?)
	local part = effectPart("Casing", Enum.PartType.Cylinder)
	part.Material = Enum.Material.Metal
	if isShell then
		part.Color = FX.ShellColor
		part.Size = Vector3.new(0.22, 0.09, 0.09)
	else
		part.Color = FX.CasingColor
		part.Size = Vector3.new(0.16, 0.055, 0.055)
	end
	part.Parent = self._folder

	local rng = self._rng
	local velocity = camera.RightVector * rng:NextNumber(9, 13)
		+ camera.UpVector * rng:NextNumber(5, 8)
		+ camera.LookVector * rng:NextNumber(-2.5, 0.5)
	local casing: Casing = {
		part = part,
		position = port.Position,
		velocity = velocity,
		spin = Vector3.new(rng:NextNumber(-25, 25), rng:NextNumber(-30, 30), rng:NextNumber(-10, 10)),
		rotation = port.Rotation * CFrame.Angles(0, math.pi / 2, 0),
		age = 0,
		bounced = false,
	}
	table.insert(self._casings, casing)
	if #self._casings > count(FX.MaxCasings) then
		local oldest = table.remove(self._casings, 1)
		if oldest then
			oldest.part:Destroy()
		end
	end
end

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
castParams.CollisionGroup = GunplayNet.CollisionGroups.WorldOnly

function WeaponEffects:step(dt: number)
	local casings = self._casings
	local i = 1
	while i <= #casings do
		local c = casings[i]
		c.age += dt
		local displacement = c.velocity * dt
		c.velocity += Vector3.new(0, -Workspace.Gravity * 0.5 * dt, 0)
		if not c.bounced then
			castParams.FilterDescendantsInstances = { self._folder }
			local hit = Workspace:Raycast(c.position, displacement, castParams)
			if hit then
				c.bounced = true
				c.position = hit.Position + hit.Normal * 0.04
				local v = c.velocity
				c.velocity = (v - 2 * v:Dot(hit.Normal) * hit.Normal) * 0.35
				c.spin *= 0.5
				displacement = Vector3.zero
			end
		end
		c.position += displacement
		c.rotation *= CFrame.Angles(c.spin.X * dt, c.spin.Y * dt, c.spin.Z * dt)
		c.part.CFrame = CFrame.new(c.position) * c.rotation
		local life = FX.CasingLifetime
		if c.age > life * 0.7 then
			c.part.Transparency = math.clamp((c.age - life * 0.7) / (life * 0.3), 0, 1)
		end
		if c.age >= life then
			c.part:Destroy()
			casings[i] = casings[#casings]
			casings[#casings] = nil
		else
			i += 1
		end
	end
end

function WeaponEffects:destroy()
	for _, c in self._casings do
		c.part:Destroy()
	end
	table.clear(self._casings)
	for _, mark in self._scorches do
		mark:Destroy()
	end
	table.clear(self._scorches)
	self._shieldGlow:Destroy()
	self._host:Destroy()
end

return WeaponEffects
