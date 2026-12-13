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
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local WeaponEffects = require(script.Parent.WeaponEffects)
local WeaponEvents = require(script.Parent.WeaponEvents)

local TRACER_BLEND_DISTANCE = 40 -- studs over which the tracer joins the real path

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
	weapon: any,
	origin: Vector3,
}

local Projectiles = {}
Projectiles.__index = Projectiles

-- Range plates and silhouettes (FR-E): your own bullet hit one, so tell the range client.
-- Purely visual, the server is never involved.
local function reportRangeTarget(result: RaycastResult, bullet: Bullet)
	local part = result.Instance
	if not CollectionService:HasTag(part, RangeNet.Tags.RangeTarget) then
		return
	end
	local zone = part:GetAttribute("TargetZone")
	WeaponEvents.fire("RangeTargetHit", {
		part = part,
		position = result.Position,
		weapon = bullet.weapon,
		distance = (result.Position - bullet.origin).Magnitude,
		zone = if zone == "Head" then "Head" else "Body",
	})
end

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
	self._effects = WeaponEffects.new(self._folder)
	self._ownParams = RaycastParams.new()
	self._ownParams.FilterType = Enum.RaycastFilterType.Exclude
	self._ownParams.CollisionGroup = GunplayNet.CollisionGroups.Bullets
	return self
end

function Projectiles:effectsFolder(): Folder
	return self._folder
end

-- Muzzle flashes, impacts and casings.
function Projectiles:effects()
	return self._effects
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
		tracer = if drawTracer
			then makeTracer(self._folder, weapon.FlashColor or GunplayConfig.Effects.DefaultFlashColor)
			else nil,
		onHit = onHit,
		params = params,
		weapon = weapon,
		origin = origin,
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
	self._effects:step(dt)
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
				self._effects:impact(result, isHitbox)
				if bullet.onHit then
					reportRangeTarget(result, bullet)
				end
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

function Projectiles:muzzleFlash(cframe: CFrame, weapon)
	self._effects:muzzleFlash(
		cframe,
		weapon.FlashColor or GunplayConfig.Effects.DefaultFlashColor,
		weapon.FlashScale
	)
end

return Projectiles
