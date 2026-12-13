--[[
	Projectiles (client)

	Simulates bullets as real projectiles: each frame a bullet moves along its
	velocity, gravity pulls it down, and a raycast from its last position to its
	new one checks what it hit. Bullets only hit the world and hitboxes (see the
	collision groups in GunplayNet).

	Your own bullets report hits to the server (which re-checks them). Bullets
	from other players are visual only: tracers and impacts.

	Tracers start at the gun's muzzle and blend into the real path (which starts
	at the camera) over the first few studs, so they look right in first person.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)

local TRACER_BLEND_DISTANCE = 40 -- studs over which the tracer joins the real path
local IMPACT_LIFETIME = 0.35

type Bullet = {
	position: Vector3,
	velocity: Vector3,
	gravity: number,
	age: number,
	traveled: number,
	visualOffset: Vector3,
	tracer: BasePart?,
	onHit: ((RaycastResult, number) -> ())?,
	params: RaycastParams,
}

local Projectiles = {}
Projectiles.__index = Projectiles

-- True if the part belongs to an ability deployable (gate, post, wall...).
local function isDeployable(instance: Instance): boolean
	local current: Instance? = instance
	while current and current ~= Workspace do
		if CollectionService:HasTag(current, GunplayNet.DeployableTag) then
			return true
		end
		current = current.Parent
	end
	return false
end

function Projectiles.new()
	local self = setmetatable({}, Projectiles)
	self._bullets = {} :: { Bullet }
	self._folder = Instance.new("Folder")
	self._folder.Name = "DriftlineEffects"
	self._folder.Parent = Workspace
	self._ownParams = RaycastParams.new()
	self._ownParams.FilterType = Enum.RaycastFilterType.Exclude
	self._ownParams.CollisionGroup = GunplayNet.CollisionGroups.Bullets
	return self
end

function Projectiles:effectsFolder(): Folder
	return self._folder
end

-- Call when the local character changes so your own bullets ignore you.
function Projectiles:setLocalCharacter(character: Model?)
	local ignore: { Instance } = { self._folder }
	if character then
		table.insert(ignore, character)
	end
	self._ownParams.FilterDescendantsInstances = ignore
end

local function makeTracer(folder: Instance, color: Color3): Part
	local tracer = Instance.new("Part")
	tracer.Name = "Tracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.CanTouch = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = color
	tracer.Transparency = 0.15
	tracer.Size = Vector3.new(GunplayConfig.TracerWidth, GunplayConfig.TracerWidth, 0.1)
	tracer.CollisionGroup = GunplayNet.CollisionGroups.Effects
	tracer.Parent = folder
	return tracer
end

function Projectiles:_impact(position: Vector3, normal: Vector3, isCharacter: boolean)
	local spark = Instance.new("Part")
	spark.Name = "Impact"
	spark.Anchored = true
	spark.CanCollide = false
	spark.CanQuery = false
	spark.CanTouch = false
	spark.CastShadow = false
	spark.Material = Enum.Material.Neon
	spark.Shape = Enum.PartType.Ball
	spark.Color = if isCharacter then Color3.fromRGB(255, 120, 90) else Color3.fromRGB(255, 230, 170)
	spark.Size = Vector3.new(0.35, 0.35, 0.35)
	spark.CFrame = CFrame.new(position + normal * 0.05)
	spark.CollisionGroup = GunplayNet.CollisionGroups.Effects
	spark.Parent = self._folder
	task.delay(IMPACT_LIFETIME * 0.4, function()
		spark.Transparency = 0.6
		spark.Size *= 0.6
	end)
	task.delay(IMPACT_LIFETIME, function()
		spark:Destroy()
	end)
end

--[[
	Spawns a bullet.
	  origin, direction   the real path (camera for your own shots)
	  muzzle              where the tracer should appear to start
	  onHit               called with (raycastResult, flightTime) when it hits a hitbox or a deployable;
	                      nil for other players' bullets (visual only)
	  ignore              extra instance to ignore (the shooter's character for remote shots)
]]
function Projectiles:spawn(
	weapon,
	origin: Vector3,
	direction: Vector3,
	muzzle: Vector3,
	drawTracer: boolean,
	onHit: ((RaycastResult, number) -> ())?,
	ignore: Instance?
)
	local params = self._ownParams
	if ignore then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.CollisionGroup = GunplayNet.CollisionGroups.Bullets
		params.FilterDescendantsInstances = { self._folder, ignore }
	end
	table.insert(self._bullets, {
		position = origin,
		velocity = direction * weapon.ProjectileSpeed,
		gravity = GunplayConfig.ProjectileGravity * weapon.GravityScale,
		age = 0,
		traveled = 0,
		visualOffset = muzzle - origin,
		tracer = if drawTracer then makeTracer(self._folder, weapon.AccentColor) else nil,
		onHit = onHit,
		params = params,
	})
end

function Projectiles:_drawTracer(bullet: Bullet)
	local tracer = bullet.tracer
	if not tracer then
		return
	end
	local blend = math.max(0, 1 - bullet.traveled / TRACER_BLEND_DISTANCE)
	local head = bullet.position + bullet.visualOffset * blend
	local speed = bullet.velocity.Magnitude
	local length = math.min(GunplayConfig.TracerLength, bullet.traveled)
	if length < 0.05 or speed < 0.01 then
		tracer.Transparency = 1
		return
	end
	tracer.Transparency = 0.15
	local back = head - bullet.velocity / speed * length
	tracer.Size = Vector3.new(GunplayConfig.TracerWidth, GunplayConfig.TracerWidth, length)
	tracer.CFrame = CFrame.lookAt((head + back) / 2, head)
end

function Projectiles:step(dt: number)
	local bullets = self._bullets
	local i = 1
	while i <= #bullets do
		local bullet = bullets[i]
		local remaining = dt
		local finished = false
		-- Substeps keep the arc accurate at low frame rates.
		while remaining > 0 and not finished do
			local h = math.min(remaining, 1 / 60)
			remaining -= h
			local newVelocity = bullet.velocity + Vector3.new(0, -bullet.gravity * h, 0)
			local displacement = (bullet.velocity + newVelocity) * 0.5 * h
			local result = Workspace:Raycast(bullet.position, displacement, bullet.params)
			if result then
				local partial = (result.Position - bullet.position).Magnitude
					/ math.max(displacement.Magnitude, 1e-4)
				local flightTime = bullet.age + h * partial
				local isHitbox = result.Instance:GetAttribute("DriftlineZone") ~= nil
				if (isHitbox or isDeployable(result.Instance)) and bullet.onHit then
					bullet.onHit(result, flightTime)
				end
				self:_impact(result.Position, result.Normal, isHitbox)
				bullet.position = result.Position
				finished = true
			else
				bullet.position += displacement
				bullet.velocity = newVelocity
				bullet.traveled += displacement.Magnitude
				bullet.age += h
				if bullet.age >= GunplayConfig.ProjectileMaxLifetime then
					finished = true
				end
			end
		end

		if finished then
			if bullet.tracer then
				bullet.tracer:Destroy()
			end
			bullets[i] = bullets[#bullets]
			bullets[#bullets] = nil
		else
			self:_drawTracer(bullet)
			i += 1
		end
	end
end

function Projectiles:muzzleFlash(cframe: CFrame, color: Color3)
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Material = Enum.Material.Neon
	flash.Color = color
	flash.Transparency = 0.2
	flash.Size = Vector3.new(0.28, 0.28, 0.5)
	flash.CFrame = cframe * CFrame.new(0, 0, -0.25) * CFrame.Angles(0, 0, math.random() * math.pi)
	flash.CollisionGroup = GunplayNet.CollisionGroups.Effects
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 3
	light.Parent = flash
	flash.Parent = self._folder
	task.delay(0.045, function()
		flash:Destroy()
	end)
end

return Projectiles
