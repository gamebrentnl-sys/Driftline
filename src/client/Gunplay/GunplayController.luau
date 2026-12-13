--[[
	GunplayController

	The client side of gunplay. Reads input, runs each weapon's state (draw,
	fire, reload), and drives the camera, viewmodel, bullets and HUD.

	Controls
	  Left mouse / R2      fire (hold for automatic)
	  Right mouse / L2     aim down sights (hold; see GunplayConfig.AdsToggle)
	  R / X (gamepad)      reload (tactical if the mag isn't empty: faster)
	  1, 2, 3 / scroll / Y switch weapon
	  B                    switch fire mode (auto / single) where the gun has both

	How it feels like Apex
	  - Bullets fly from the screen center with travel time and drop.
	  - Recoil follows a fixed pattern per gun and really moves your aim: pull
	    down against it. The view does not snap back (except the shotgun pump).
	  - Hipfire spread depends on stance (standing, moving, crouched/sliding, air);
	    ADS is almost perfectly accurate.
	  - Firing or aiming stops sprinting; firing right out of a sprint has a short
	    raise delay. ADS slows you down (rifles to half speed).
	  - Reloading with bullets left is faster than reloading an empty mag.

	The movement controller is read through its public fields (state, sprinting,
	crouching); gunplay talks back only through Shared.MovementModifiers.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local Ballistics = require(ReplicatedStorage.Shared.Gunplay.Ballistics)
local MovementModifiers = require(ReplicatedStorage.Shared.MovementModifiers)
local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local PresentationGate = require(ReplicatedStorage.Shared.Frontend.PresentationGate)
local Viewmodel = require(script.Parent.Viewmodel)
local Projectiles = require(script.Parent.Projectiles)
local GunplayHud = require(script.Parent.GunplayHud)

local AIM_STEP_NAME = "DriftlineGunplayAim"
local VIEWMODEL_STEP_NAME = "DriftlineGunplayViewmodel"
local RECOIL_APPLY_SPEED = 38 -- how fast pattern kicks reach the camera (higher = snappier)
local SPRAY_RESET_TIME = 0.12 -- extra seconds without firing before the pattern restarts
local SPRINT_BLOCK_AFTER_FIRE = 0.25
local FIRE_BUFFER = 0.12 -- a click this early still fires a semi-auto shot

local TRIGGER_INPUTS = {
	[Enum.UserInputType.MouseButton1] = true,
}
local ADS_INPUTS = {
	[Enum.UserInputType.MouseButton2] = true,
}

local GunplayController = {}
GunplayController.__index = GunplayController

function GunplayController.new(player: Player, movement)
	local self = setmetatable({}, GunplayController)
	self._player = player
	self._movement = movement
	self._remotes = GunplayNet.get()
	self._projectiles = Projectiles.new()
	self._viewmodel = Viewmodel.new()
	self._hud = GunplayHud.new(player, self._projectiles:effectsFolder())
	self._rng = Random.new()
	self._shotCounter = 0
	self._pendingHits = {}
	self._connections = {}

	self._ammo = {}
	self._fireMode = {}
	for _, weaponId in GunplayConfig.Loadout do
		local weapon = GunplayConfig.Weapons[weaponId]
		self._ammo[weaponId] = weapon.MagSize
		self._fireMode[weaponId] = 1
	end

	self:_resetState()
	return self
end

function GunplayController:_resetState()
	self._triggerHeld = false
	self._triggerPressedAt = -math.huge
	self._adsHeld = false
	self._adsToggled = false
	self._ads = 0
	self._adsTime = 0 -- seconds fully aimed (for shotgun choke)
	self._nextFireTime = 0
	self._lastShotTime = -math.huge
	self._sprayIndex = 0
	self._raiseUntil = 0
	self._sprintBlockUntil = 0
	self._reloadStart = nil :: number?
	self._reloadDuration = 0
	self._reloadEmpty = false
	self._reloadGaveAmmo = false
	self._drawStart = 0
	self._spread = 0
	self._bloom = 0
	self._airTime = 0
	self._pendingRecoil = Vector2.zero -- pitch, yaw still to apply to the camera
	self._recoilOffset = Vector2.zero -- total recoil applied this spray (for recovery)
	for _, weaponId in GunplayConfig.Loadout do
		self._ammo[weaponId] = GunplayConfig.Weapons[weaponId].MagSize
	end
	MovementModifiers.speedMultiplier = 1
	MovementModifiers.sprintBlocked = false
	UserInputService.MouseDeltaSensitivity = 1
end

-- ─── Weapons ────────────────────────────────────────────────────────────────
function GunplayController:_weapon()
	return GunplayConfig.Weapons[self._weaponId]
end

function GunplayController:_equip(weaponId: string)
	if not GunplayConfig.Weapons[weaponId] or weaponId == self._weaponId then
		return
	end
	self._weaponId = weaponId
	self._reloadStart = nil
	self._drawStart = os.clock()
	self._sprayIndex = 0
	self._bloom = 0
	self._adsTime = 0
	self._pendingRecoil = Vector2.zero
	self._recoilOffset = Vector2.zero
	self._viewmodel:setWeapon(weaponId, GunplayConfig.Weapons[weaponId])
	self._remotes.Equip:FireServer(weaponId)
end

function GunplayController:_cycle(step: number)
	local loadout = GunplayConfig.Loadout
	local index = table.find(loadout, self._weaponId) or 1
	index = ((index - 1 + step) % #loadout) + 1
	self:_equip(loadout[index])
end

function GunplayController:_isDrawing(): boolean
	return os.clock() - self._drawStart < self:_weapon().DrawTime
end

function GunplayController:_startReload()
	local weapon = self:_weapon()
	local ammo = self._ammo[self._weaponId]
	if self._reloadStart or ammo >= weapon.MagSize or self:_isDrawing() then
		return
	end
	self._reloadEmpty = ammo == 0
	self._reloadDuration = if self._reloadEmpty then weapon.EmptyReload else weapon.TacticalReload
	self._reloadStart = os.clock()
	self._reloadGaveAmmo = false
	self._adsToggled = false
	self._remotes.Reload:FireServer(self._weaponId)
end

function GunplayController:_reloadProgress(): number?
	if not self._reloadStart then
		return nil
	end
	return math.clamp((os.clock() - self._reloadStart) / self._reloadDuration, 0, 1)
end

function GunplayController:_updateReload()
	local progress = self:_reloadProgress()
	if not progress then
		return
	end
	local weapon = self:_weapon()
	if not self._reloadGaveAmmo and progress >= weapon.ReloadAmmoAt then
		self._ammo[self._weaponId] = weapon.MagSize
		self._reloadGaveAmmo = true
	end
	if progress >= 1 then
		self._reloadStart = nil
	end
end

-- ─── Input ──────────────────────────────────────────────────────────────────
function GunplayController:_bindInput()
	local loadoutKeys = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
	}
	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if TRIGGER_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonR2 then
				self._triggerHeld = true
				self._triggerPressedAt = os.clock()
			elseif ADS_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonL2 then
				self._adsHeld = true
				self._adsToggled = not self._adsToggled
			elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonX then
				self:_startReload()
			elseif input.KeyCode == Enum.KeyCode.B then
				local modes = self:_weapon().FireModes
				self._fireMode[self._weaponId] = (self._fireMode[self._weaponId] % #modes) + 1
			elseif input.KeyCode == Enum.KeyCode.ButtonY then
				self:_cycle(1)
			elseif loadoutKeys[input.KeyCode] then
				local weaponId = GunplayConfig.Loadout[loadoutKeys[input.KeyCode]]
				if weaponId then
					self:_equip(weaponId)
				end
			end
		end)
	)
	table.insert(
		self._connections,
		UserInputService.InputEnded:Connect(function(input)
			if TRIGGER_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonR2 then
				self._triggerHeld = false
			elseif ADS_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonL2 then
				self._adsHeld = false
			end
		end)
	)
	table.insert(
		self._connections,
		UserInputService.InputChanged:Connect(function(input, gameProcessed)
			if not gameProcessed and input.UserInputType == Enum.UserInputType.MouseWheel then
				self:_cycle(if input.Position.Z > 0 then -1 else 1)
			end
		end)
	)
end

-- ─── Movement state ─────────────────────────────────────────────────────────
-- Stance used for spread: "Stand", "Walk", "Sprint", "Crouch" or "Air".
function GunplayController:_stance(dt: number, character: Model): (string, number, boolean)
	local movement = self._movement
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local state = if movement then movement.state else "Ground"

	if state == "Air" then
		self._airTime += dt
	else
		self._airTime = 0
	end
	local grounded = state ~= "Air" or self._airTime < GunplayConfig.AirborneGraceTime

	local stance
	if not grounded then
		stance = "Air"
	elseif state == "Slide" or (movement and movement.crouching) then
		stance = "Crouch"
	elseif movement and movement.sprinting then
		stance = "Sprint"
	elseif speed > 1.5 then
		stance = "Walk"
	else
		stance = "Stand"
	end
	return stance, speed, grounded
end

-- ─── Firing ─────────────────────────────────────────────────────────────────
function GunplayController:_fire(camera: Camera)
	local weapon = self:_weapon()
	local weaponId = self._weaponId
	local now = os.clock()

	self._shotCounter += 1
	local shotId = self._shotCounter
	local aim = camera.CFrame
	local origin = aim.Position

	local patternRadius = nil
	if weapon.PelletPattern then
		local choke = math.clamp(self._adsTime / weapon.ChokeTime, 0, 1) * self._ads
		patternRadius = weapon.PatternRadius + (weapon.ChokeRadius - weapon.PatternRadius) * choke
	end
	local directions = Ballistics.shotDirections(weapon, aim, self._spread, patternRadius, self._rng)

	self._remotes.Fire:FireServer(weaponId, shotId, Workspace:GetServerTimeNow(), origin, directions)

	local muzzle = self._viewmodel:muzzleCFrame() or aim
	local tracerEvery = math.max(1, GunplayConfig.TracerEveryNthShot)
	for pellet, direction in directions do
		local drawTracer = (shotId % tracerEvery) == 0
		self._projectiles:spawn(
			weapon,
			origin,
			direction,
			muzzle.Position,
			drawTracer,
			function(result, flightTime)
				table.insert(
					self._pendingHits,
					{ shotId, pellet, result.Instance, result.Position, flightTime }
				)
			end
		)
	end
	self._projectiles:muzzleFlash(muzzle, weapon)
	self:_ejectCasing(weapon, camera)
	self:_playFireSound(weapon)

	-- Recoil: the next entry of the pattern, plus a little randomness.
	self._sprayIndex += 1
	local pitch, yaw = Ballistics.recoilFor(weapon, self._sprayIndex)
	local adsScale = 1 + (weapon.RecoilAdsScale - 1) * self._ads
	pitch = (pitch + self._rng:NextNumber(-1, 1) * weapon.RecoilRandom[1]) * adsScale
	yaw = (yaw + self._rng:NextNumber(-1, 1) * weapon.RecoilRandom[2]) * adsScale
	self._pendingRecoil += Vector2.new(pitch, yaw)

	-- Hipfire bloom.
	self._bloom = math.min(self._bloom + weapon.SpreadKick * (1 - self._ads), weapon.SpreadKickMax)

	self._viewmodel:kick(self._ads)
	self._ammo[weaponId] -= 1
	self._lastShotTime = now
	self._sprintBlockUntil = now + SPRINT_BLOCK_AFTER_FIRE
end

-- Spent casing out of the ejection port. The shotgun throws its shell when the
-- pump comes back, the others right away.
function GunplayController:_ejectCasing(weapon, camera: Camera)
	local isShell = weapon.PelletPattern ~= nil
	local function eject()
		local port = self._viewmodel:ejectCFrame()
		if port then
			self._projectiles:effects():ejectCasing(port, camera.CFrame, isShell)
		end
	end
	if isShell then
		task.delay(60 / weapon.RPM * 0.5, eject)
	else
		eject()
	end
end

function GunplayController:_playFireSound(weapon)
	local id = if weapon.FireSound ~= "" then weapon.FireSound else GunplayConfig.Feedback.FireSound
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.5
	sound.PlaybackSpeed = 1 + self._rng:NextNumber(-0.04, 0.04)
	sound.Parent = SoundService
	sound:Play()
	task.delay(2, function()
		sound:Destroy()
	end)
end

function GunplayController:_updateFiring(camera: Camera, blocked: boolean)
	local weapon = self:_weapon()
	local weaponId = self._weaponId
	local now = os.clock()
	local interval = Ballistics.fireInterval(weapon)
	local mode = weapon.FireModes[self._fireMode[weaponId]] or weapon.FireModes[1]

	-- Pattern restarts once you stop firing for a moment.
	if now - self._lastShotTime > interval + SPRAY_RESET_TIME then
		self._sprayIndex = 0
	end

	-- A quick click counts for a short moment (FIRE_BUFFER), so taps never get lost.
	local wantsFire = self._triggerHeld or now - self._triggerPressedAt <= FIRE_BUFFER
	if not wantsFire or blocked then
		return
	end

	-- Firing out of a sprint: stop the sprint, then wait for the gun to come up.
	-- The click is kept until the gun is up, so a tap still fires one shot.
	if self._movement and self._movement.sprinting then
		self._sprintBlockUntil = now + SPRINT_BLOCK_AFTER_FIRE
		if self._raiseUntil < now then
			self._raiseUntil = now + weapon.RaiseTime
		end
		self._triggerPressedAt = math.max(self._triggerPressedAt, self._raiseUntil)
		return
	end
	if now < self._raiseUntil then
		return
	end

	if self._ammo[weaponId] <= 0 then
		-- Pulling the trigger on an empty mag reloads, like Apex.
		self._triggerPressedAt = -math.huge
		self:_startReload()
		return
	end

	if self._nextFireTime < now - interval then
		self._nextFireTime = now
	end
	if mode == "Single" then
		if now >= self._nextFireTime and self._triggerPressedAt > self._lastShotTime then
			self._triggerPressedAt = -math.huge
			self:_fire(camera)
			self._nextFireTime = now + interval
		end
	else
		-- Automatic: catch up if the frame was long (keeps the real fire rate).
		local shots = 0
		while now >= self._nextFireTime and self._ammo[weaponId] > 0 and shots < 4 do
			self:_fire(camera)
			self._nextFireTime += interval
			shots += 1
			if not self._triggerHeld then
				-- A tap (already released) fires one bullet.
				self._triggerPressedAt = -math.huge
				break
			end
		end
	end
end

-- ─── Camera: ADS zoom, sensitivity, recoil ──────────────────────────────────
function GunplayController:_updateCamera(dt: number, camera: Camera)
	local weapon = self:_weapon()

	-- FOV: blend whatever movement set (sprint/slide FOV) toward the ADS zoom.
	local adsFov = Ballistics.zoomedFieldOfView(MovementConfig.BaseFieldOfView, weapon.AdsZoom)
	local eased = self._ads * self._ads * (3 - 2 * self._ads)
	if eased > 0 then
		camera.FieldOfView = camera.FieldOfView + (adsFov - camera.FieldOfView) * eased
	end

	-- Sensitivity scales with zoom so aiming feels the same (see config).
	local ratio = math.tan(math.rad(adsFov) / 2) / math.tan(math.rad(MovementConfig.BaseFieldOfView) / 2)
	local adsSensitivity = ratio * GunplayConfig.AdsSensitivityScale
	UserInputService.MouseDeltaSensitivity = 1 + (adsSensitivity - 1) * eased

	-- Recoil: feed the pending pattern kick into the camera quickly but smoothly.
	local alpha = 1 - math.exp(-RECOIL_APPLY_SPEED * dt)
	local apply = self._pendingRecoil * alpha
	self._pendingRecoil -= apply

	-- Recovery (only weapons that have it, e.g. the shotgun pump settling back).
	local now = os.clock()
	if weapon.RecoilRecovery > 0 and now - self._lastShotTime > weapon.RecoilRecoveryDelay then
		local offset = self._recoilOffset
		local magnitude = offset.Magnitude
		if magnitude > 0 then
			local step = math.min(magnitude, weapon.RecoilRecovery * dt)
			local back = -offset / magnitude * step
			apply += back
		end
	end
	if weapon.RecoilRecovery > 0 then
		self._recoilOffset += apply
		if now - self._lastShotTime > 1.5 then
			self._recoilOffset = Vector2.zero
		end
	end

	if apply.Magnitude > 1e-5 then
		local cf = camera.CFrame
		local position = cf.Position
		local rotation = cf - position
		-- Don't push past straight up.
		local currentPitch = math.deg(math.asin(math.clamp(cf.LookVector.Y, -1, 1)))
		local pitch = math.clamp(apply.X, -89 - currentPitch, 80 - currentPitch)
		camera.CFrame = CFrame.new(position)
			* CFrame.Angles(0, -math.rad(apply.Y), 0)
			* rotation
			* CFrame.Angles(math.rad(pitch), 0, 0)
	end
end

-- ─── Main loop ──────────────────────────────────────────────────────────────
function GunplayController:_aimStep(dt: number)
	local camera = Workspace.CurrentCamera
	local character = self._player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- A menu stage owns the camera (main menu, inspect, end lineup): no gun on screen, no firing.
	local presenting = PresentationGate.active
	if presenting or not camera or not character or not humanoid or humanoid.Health <= 0 then
		MovementModifiers.speedMultiplier = 1
		MovementModifiers.sprintBlocked = false
		UserInputService.MouseDeltaSensitivity = 1
		self._viewmodel:setVisible(false)
		return
	end
	self._viewmodel:setVisible(true)

	local weapon = self:_weapon()
	local now = os.clock()
	local stance, speed, grounded = self:_stance(dt, character)
	local mantling = self._movement ~= nil and self._movement.state == "Mantle"

	self:_updateReload()
	local reloading = self._reloadStart ~= nil
	local drawing = self:_isDrawing()

	-- ADS: hold or toggle; not while reloading, drawing or mantling.
	local wantsAds = if GunplayConfig.AdsToggle then self._adsToggled else self._adsHeld
	local canAds = wantsAds and not reloading and not drawing and not mantling
	if canAds then
		self._ads = math.min(1, self._ads + dt / weapon.AdsInTime)
	else
		self._ads = math.max(0, self._ads - dt / weapon.AdsOutTime)
	end
	if self._ads >= 1 then
		self._adsTime += dt
	else
		self._adsTime = 0
	end

	-- Movement hooks: ADS slows you, aiming/firing stops sprint.
	MovementModifiers.speedMultiplier = 1 + (weapon.AdsMoveSpeed - 1) * self._ads
	MovementModifiers.sprintBlocked = canAds or self._triggerHeld or now < self._sprintBlockUntil

	-- Spread: blend toward the stance's value; ADS blends hip -> ADS spread.
	local hip = weapon.HipSpread[stance] or weapon.HipSpread.Stand
	local adsStance = if stance == "Air" then "Air" elseif stance == "Crouch" then "Crouch" else "Stand"
	local adsSpread = weapon.AdsSpread[adsStance] or 0
	local target = hip + (adsSpread - hip) * self._ads
	self._spread += (target - self._spread) * math.clamp(dt * GunplayConfig.SpreadBlendSpeed, 0, 1)
	self._bloom = math.max(0, self._bloom - weapon.SpreadRecovery * dt)
	local spreadNow = self._spread + self._bloom * (1 - self._ads)

	-- Fire.
	local blocked = reloading or drawing or mantling
	local savedSpread = self._spread
	self._spread = spreadNow
	self:_updateFiring(camera, blocked)
	self._spread = savedSpread

	self:_updateCamera(dt, camera)

	-- Send this frame's hits in one message.
	if #self._pendingHits > 0 then
		self._remotes.Hit:FireServer(self._pendingHits)
		self._pendingHits = {}
	end

	-- HUD.
	local viewport = camera.ViewportSize
	local halfAngle = math.rad(spreadNow / 2)
	if weapon.PelletPattern then
		halfAngle = math.rad(spreadNow / 2 + weapon.PatternRadius)
	end
	local radiusPx = math.tan(halfAngle) / math.tan(math.rad(camera.FieldOfView) / 2) * viewport.Y / 2
	local modes = weapon.FireModes
	self._hud:update({
		spreadRadiusPx = radiusPx,
		ads = self._ads,
		lowered = mantling or drawing,
		ammo = self._ammo[self._weaponId],
		magSize = weapon.MagSize,
		weaponName = weapon.DisplayName,
		fireMode = string.upper(modes[self._fireMode[self._weaponId]] or modes[1]),
		canToggleMode = #modes > 1,
		reloadProgress = self:_reloadProgress(),
	})

	self._frameInfo = {
		ads = self._ads,
		sprinting = self._movement ~= nil and self._movement.sprinting and now >= self._raiseUntil,
		lowered = mantling,
		moveSpeed = speed,
		grounded = grounded,
		drawProgress = math.clamp((now - self._drawStart) / weapon.DrawTime, 0, 1),
		reloadProgress = self:_reloadProgress(),
		reloadEmpty = self._reloadEmpty,
	}
end

function GunplayController:_viewmodelStep(dt: number)
	local camera = Workspace.CurrentCamera
	if camera and self._frameInfo then
		self._viewmodel:update(dt, camera, self._frameInfo)
	end
	self._projectiles:step(dt)
end

function GunplayController:start()
	local function onCharacter(character: Model)
		self:_resetState()
		self._projectiles:setLocalCharacter(character)
		self._weaponId = nil
		self:_equip(GunplayConfig.Loadout[1])
		self._frameInfo = nil
	end
	if self._player.Character then
		task.spawn(onCharacter, self._player.Character)
	end
	table.insert(self._connections, self._player.CharacterAdded:Connect(onCharacter))

	self:_bindInput()

	table.insert(
		self._connections,
		self._remotes.HitConfirmed.OnClientEvent:Connect(function(confirms)
			self._hud:onHitsConfirmed(confirms)
		end)
	)
	table.insert(
		self._connections,
		self._remotes.DamageTaken.OnClientEvent:Connect(function(amount, from)
			self._hud:onDamageTaken(amount, from)
		end)
	)
	table.insert(
		self._connections,
		self._remotes.AmmoCorrected.OnClientEvent:Connect(function(weaponId, ammo)
			if self._ammo[weaponId] ~= nil and type(ammo) == "number" then
				self._ammo[weaponId] = ammo
			end
		end)
	)
	table.insert(
		self._connections,
		self._remotes.ShotFired.OnClientEvent:Connect(function(shooter: Player, weaponId, origin, directions)
			local weapon = GunplayConfig.Weapons[weaponId]
			if not weapon or shooter == self._player then
				return
			end
			for _, direction in directions do
				self._projectiles:spawn(weapon, origin, direction, origin, true, nil, shooter.Character)
			end
		end)
	)

	-- Aim runs right after the movement camera effects (Camera + 1), so ADS FOV and
	-- recoil sit on top of them. The viewmodel then follows the final camera.
	RunService:BindToRenderStep(AIM_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, function(dt)
		self:_aimStep(math.min(dt, 1 / 20))
	end)
	RunService:BindToRenderStep(VIEWMODEL_STEP_NAME, Enum.RenderPriority.Camera.Value + 3, function(dt)
		self:_viewmodelStep(math.min(dt, 1 / 20))
	end)
end

function GunplayController:destroy()
	RunService:UnbindFromRenderStep(AIM_STEP_NAME)
	RunService:UnbindFromRenderStep(VIEWMODEL_STEP_NAME)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._viewmodel:destroy()
	self._hud:destroy()
	MovementModifiers.speedMultiplier = 1
	MovementModifiers.sprintBlocked = false
	UserInputService.MouseDeltaSensitivity = 1
end

return GunplayController
