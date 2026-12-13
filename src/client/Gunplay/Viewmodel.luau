--[[
	Viewmodel

	Places the first-person gun and arms in front of the camera every frame and
	layers procedural motion on top:
	  - hip <-> ADS blend (the sight's aim point slides onto the screen center)
	  - sprint pose (gun tilted down and to the side)
	  - sway (the gun lags a little behind fast mouse turns)
	  - bob while moving
	  - kick spring on every shot (visual only; real recoil moves the camera)
	  - draw, reload (left hand pulls the mag, new mag in, charge on empty) and
	    shotgun pump motions
	  - lowered while mantling

	Parts live under the camera, so only you see them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local Spring = require(ReplicatedStorage.Shared.Gunplay.Spring)
local WeaponModels = require(script.Parent.WeaponModels)

local VM = GunplayConfig.Viewmodel

local Viewmodel = {}
Viewmodel.__index = Viewmodel

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function bump(x: number, from: number, to: number): number
	-- 0 outside [from, to], rises to 1 in the middle and back to 0.
	if x <= from or x >= to then
		return 0
	end
	return math.sin((x - from) / (to - from) * math.pi)
end

function Viewmodel.new()
	local self = setmetatable({}, Viewmodel)
	self._built = nil
	self._weapon = nil
	self._kickPosition = Spring.new(VM.KickSpring.Frequency, VM.KickSpring.Damping)
	self._kickRotation = Spring.new(VM.KickSpring.Frequency, VM.KickSpring.Damping)
	self._sway = Vector2.zero
	self._lastLook = nil :: Vector3?
	self._bobPhase = 0
	self._bobWeight = 0
	self._sprintAlpha = 0
	self._lowerAlpha = 0
	self._pumpTime = math.huge
	self._cframes = {}
	return self
end

function Viewmodel:setWeapon(weaponId: string, weapon)
	if self._built then
		self._built.model:Destroy()
	end
	self._weapon = weapon
	self._built = WeaponModels.build(weaponId, weapon)
	self._built.model.Parent = Workspace.CurrentCamera
	self._kickPosition:reset()
	self._kickRotation:reset()
	self._pumpTime = math.huge
end

function Viewmodel:setVisible(visible: boolean)
	if self._built then
		self._built.model.Parent = if visible then Workspace.CurrentCamera else nil
	end
end

-- Visual kick for one shot.
function Viewmodel:kick(adsAlpha: number)
	local kick = self._weapon.ViewKick
	local scale = 1 - adsAlpha * 0.45
	self._kickPosition:impulse(Vector3.new(0, 0, kick.Back * 30 * scale))
	local roll = (math.random() * 2 - 1) * kick.Roll
	self._kickRotation:impulse(Vector3.new(kick.Pitch * 30 * scale, 0, roll * 30 * scale))
	if self._weapon.PelletPattern then
		self._pumpTime = 0
	end
end

-- World CFrame of the muzzle (for tracers and the flash).
function Viewmodel:muzzleCFrame(): CFrame?
	if not self._built or not self._rootCFrame then
		return nil
	end
	return self._rootCFrame * CFrame.new(self._built.muzzle)
end

-- World CFrame of the ejection port (for spent casings), if the model has one.
function Viewmodel:ejectCFrame(): CFrame?
	if not self._built or not self._rootCFrame or not self._built.eject then
		return nil
	end
	return self._rootCFrame * CFrame.new(self._built.eject)
end

--[[
	info fields:
	  ads (0..1), sprinting, lowered, moveSpeed (studs/s), grounded,
	  drawProgress (0..1, 1 = ready), reloadProgress (0..1 or nil), reloadEmpty
]]
function Viewmodel:update(dt: number, camera: Camera, info)
	local built = self._built
	if not built then
		return
	end

	-- Sway from how fast the camera turned this frame.
	local look = camera.CFrame.LookVector
	local swayTarget = Vector2.zero
	if self._lastLook and dt > 0 then
		local localDelta = camera.CFrame:VectorToObjectSpace(look - self._lastLook)
		swayTarget = Vector2.new(-localDelta.X, -localDelta.Y) / dt * VM.SwayAmount * 0.1
		local magnitude = swayTarget.Magnitude
		if magnitude > VM.SwayMax then
			swayTarget = swayTarget / magnitude * VM.SwayMax
		end
	end
	self._lastLook = look
	local swayScale = 1 - info.ads * (1 - VM.SwayAdsScale)
	self._sway = self._sway:Lerp(swayTarget * swayScale, math.clamp(dt * 12, 0, 1))

	-- Bob.
	local moving = info.grounded and info.moveSpeed > 1
	self._bobWeight += ((if moving then math.min(info.moveSpeed / 20, 1.2) else 0) - self._bobWeight) * math.clamp(
		dt * 8,
		0,
		1
	)
	self._bobPhase += info.moveSpeed * 0.55 * dt
	local bobScale = VM.BobAmount * self._bobWeight * (1 - info.ads * (1 - VM.BobAdsScale))
	local bob =
		Vector3.new(math.cos(self._bobPhase) * bobScale, -math.abs(math.sin(self._bobPhase)) * bobScale, 0)

	-- Sprint and lowered poses.
	local sprintTarget = if info.sprinting and info.ads < 0.05 then 1 else 0
	self._sprintAlpha += (sprintTarget - self._sprintAlpha) * math.clamp(dt * 10, 0, 1)
	local lowerTarget = if info.lowered then 1 else 0
	self._lowerAlpha += (lowerTarget - self._lowerAlpha) * math.clamp(dt * 12, 0, 1)

	-- Hip <-> ADS.
	local hipRot = VM.HipRotation
	local hip = CFrame.new(VM.HipOffset)
		* CFrame.Angles(math.rad(hipRot.X), math.rad(hipRot.Y), math.rad(hipRot.Z))
	local ads = CFrame.new(0, 0, -VM.AdsDistance) * CFrame.new(-built.aim)
	local pose = hip:Lerp(ads, ease(info.ads))

	local sprintRot = VM.SprintRotation * ease(self._sprintAlpha)
	local sprintPose = CFrame.new(VM.SprintOffset * ease(self._sprintAlpha))
		* CFrame.Angles(math.rad(sprintRot.X), math.rad(sprintRot.Y), math.rad(sprintRot.Z))

	-- Draw: rises from below.
	local drawLower = 1 - ease(info.drawProgress)
	local lower = CFrame.new(VM.LowerOffset * math.max(drawLower, ease(self._lowerAlpha)))
		* CFrame.Angles(math.rad(-30 * math.max(drawLower, self._lowerAlpha)), 0, 0)

	-- Reload: tilt the gun, mag out and back in, charge at the end of an empty reload.
	local reloadPose = CFrame.identity
	local magOffset = CFrame.identity
	local leftArmOffset = CFrame.identity
	if info.reloadProgress then
		local r = info.reloadProgress
		local tilt = bump(r, 0, 1)
		reloadPose = CFrame.new(0.1 * tilt, -0.25 * tilt, 0.1 * tilt)
			* CFrame.Angles(math.rad(10 * tilt), math.rad(-10 * tilt), math.rad(-28 * tilt))
		local ammoAt = self._weapon.ReloadAmmoAt
		local out = bump(r, 0.12, ammoAt)
		magOffset = CFrame.new(0, -1.1 * out, 0.15 * out)
		-- The left hand reaches for the mag, pulls it out, brings the new one in
		-- and goes back to the handguard.
		if built.magGrab and built.leftHand then
			local reach = ease((r - 0.02) / 0.1) * (1 - ease((r - ammoAt) / 0.14))
			leftArmOffset = CFrame.new(magOffset.Position * reach + (built.magGrab - built.leftHand) * reach)
				* CFrame.Angles(0, 0, math.rad(-15 * reach))
		end
		if info.reloadEmpty then
			local charge = bump(r, ammoAt + 0.05, 0.98)
			reloadPose *= CFrame.new(0, 0, 0.08 * charge) * CFrame.Angles(math.rad(-6 * charge), 0, 0)
		end
	end

	-- Pump after each shotgun shot.
	local pumpOffset = CFrame.identity
	if self._pumpTime < 1 then
		self._pumpTime += dt
		local interval = 60 / self._weapon.RPM
		local p = bump(self._pumpTime, interval * 0.25, interval * 0.8)
		pumpOffset = CFrame.new(0, 0, 0.3 * p)
		reloadPose *= CFrame.Angles(0, 0, math.rad(-6 * p))
	end

	-- Kick springs.
	local kickPos = self._kickPosition:step(dt)
	local kickRot = self._kickRotation:step(dt)
	local kick = CFrame.new(0, 0, kickPos.Z) * CFrame.Angles(math.rad(kickRot.X), 0, math.rad(kickRot.Z))

	local sway = CFrame.new(self._sway.X, self._sway.Y, 0)
		* CFrame.Angles(self._sway.Y * 0.6, self._sway.X * 0.6, self._sway.X * 0.8)

	local root = camera.CFrame * pose * sprintPose * lower * sway * CFrame.new(bob) * reloadPose * kick
	self._rootCFrame = root

	local cframes = self._cframes
	local groups = built.groups
	for i, offset in built.offsets do
		local group = groups[i]
		local cf
		if group == "Mag" then
			cf = root * magOffset * offset
		elseif group == "Pump" then
			cf = root * pumpOffset * offset
		elseif group == "LeftArm" then
			cf = root * leftArmOffset * offset
		else
			cf = root * offset
		end
		cframes[i] = cf
	end
	Workspace:BulkMoveTo(built.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function Viewmodel:destroy()
	if self._built then
		self._built.model:Destroy()
		self._built = nil
	end
end

return Viewmodel
