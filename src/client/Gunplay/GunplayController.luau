--[[
	GunplayController

	The client side of gunplay. Reads input, drives the weapon state machine
	(draw, fire, reload, inspect), and runs the camera, viewmodel, bullets and HUD.

	Controls
	  Left mouse / R2      fire (hold for automatic)
	  Right mouse / L2     aim down sights (hold; see GunplayConfig.AdsToggle)
	  R / X (gamepad)      reload (tactical if the mag isn't empty: faster)
	  1, 2, 3 / scroll / Y switch weapon
	  B                    switch fire mode (auto / single) where the gun has both
	  T                    inspect the weapon

	How it feels like Apex
	  - Bullets fly from the screen center with travel time and drop.
	  - Recoil follows a fixed pattern per gun and really moves your aim: pull
	    down against it. The view does not snap back (except the shotgun pump).
	  - Hipfire spread depends on stance (standing, moving, crouched/sliding, air);
	    ADS is almost perfectly accurate.
	  - Firing or aiming stops sprinting; firing right out of a sprint has a short
	    raise delay. ADS slows you down (rifles to half speed).
	  - Reloading with bullets left is faster than reloading an empty mag.

	Weapon state lives in WeaponStateMachine (shared, unit-tested). Every state
	change, shot, reload marker and confirmed hit is published on WeaponEvents,
	which the viewmodel, HUD, audio and effects can listen to. Local feedback
	(muzzle flash, kick, ammo) happens the frame you fire; hitmarkers and damage
	numbers wait for the server's confirmation, so nothing is shown twice or
	shown before the server agrees.

	Effective weapon stats come from Attachments.resolve(base, selection); the
	server resolves the same selection, so both sides use identical numbers.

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
local Attachments = require(ReplicatedStorage.Shared.Gunplay.Attachments)
local WeaponStateMachine = require(ReplicatedStorage.Shared.Gunplay.WeaponStateMachine)
local MovementModifiers = require(ReplicatedStorage.Shared.MovementModifiers)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local PresentationGate = require(ReplicatedStorage.Shared.Frontend.PresentationGate)
local Viewmodel = require(script.Parent.Viewmodel)
local Projectiles = require(script.Parent.Projectiles)
local GunplayHud = require(script.Parent.GunplayHud)
local WeaponEvents = require(script.Parent.WeaponEvents)
local Menu = require(script.Parent.Parent.Menu.Menu)
local LootClient = require(script.Parent.Parent.Loot.LootClient)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)

local AIM_STEP_NAME = "DriftlineGunplayAim"
local VIEWMODEL_STEP_NAME = "DriftlineGunplayViewmodel"
local RECOIL_APPLY_SPEED = 38 -- how fast pattern kicks reach the camera (higher = snappier)
local SPRAY_RESET_TIME = 0.12 -- extra seconds without firing before the pattern restarts
local SPRINT_BLOCK_AFTER_FIRE = 0.25
local FIRE_BUFFER = 0.12 -- a click this early still fires a semi-auto shot
local MAX_SHOTS_PER_FRAME = 4 -- automatic catch-up after a long frame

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
	-- The viewmodel may read movement state itself (slide/air poses).
	self._viewmodel = Viewmodel.new(movement)
	self._hud = GunplayHud.new(player, self._projectiles:effectsFolder())
	self._rng = Random.new()
	self._shotCounter = 0
	self._pendingHits = {}
	self._connections = {}
	self._inputBlockers = {} :: { [string]: boolean }

	self._fireMode = {}
	self._attachments = {} :: { [string]: { [string]: string } }
	self._effective = {} :: { [string]: any }
	for _, weaponId in GunplayConfig.Loadout do
		self._fireMode[weaponId] = 1
		self._attachments[weaponId] = {}
	end

	self:_newMachine()
	self:_resetState()
	return self
end

-- Effective stats for a weapon (base + attachments), cached.
function GunplayController:_stats(weaponId: string)
	local stats = self._effective[weaponId]
	if not stats then
		stats = Attachments.resolve(weaponId, GunplayConfig.Weapons[weaponId], self._attachments[weaponId])
		self._effective[weaponId] = stats
	end
	return stats
end

function GunplayController:_newMachine()
	self._machine = WeaponStateMachine.new(function(weaponId)
		return self:_stats(weaponId)
	end, WeaponEvents.fire)
end

function GunplayController:_resetState()
	self._triggerHeld = false
	self._triggerPressedAt = -math.huge
	self._adsHeld = false
	self._adsToggled = false
	self._ads = 0
	self._adsActive = false
	self._adsTime = 0 -- seconds fully aimed (for shotgun choke)
	self._nextFireTime = 0
	self._lastShotTime = -math.huge
	self._raiseUntil = 0
	self._sprintBlockUntil = 0
	self._spread = 0
	self._spreadNow = 0
	self._bloom = 0
	self._airTime = 0
	self._pendingRecoil = Vector2.zero -- pitch, yaw still to apply to the camera
	self._recoilOffset = Vector2.zero -- total recoil applied this spray (for recovery)
	MovementModifiers.speedMultiplier = 1
	MovementModifiers.sprintBlocked = false
	UserInputService.MouseDeltaSensitivity = 1
end

-- ─── Weapons ────────────────────────────────────────────────────────────────
function GunplayController:_weaponId(): string?
	return self._machine.weaponId
end

function GunplayController:_weapon()
	local weaponId = self._machine.weaponId
	return if weaponId then self:_stats(weaponId) else nil
end

function GunplayController:_equip(weaponId: string)
	if not GunplayConfig.Weapons[weaponId] then
		return
	end
	if not self._machine:equip(weaponId, os.clock()) then
		return
	end
	self._bloom = 0
	self._adsTime = 0
	self._pendingRecoil = Vector2.zero
	self._recoilOffset = Vector2.zero
	self._viewmodel:setWeapon(weaponId, self:_stats(weaponId))
	self._remotes.Equip:FireServer(weaponId)
end

-- Weapon ids in slot order. In a loot match these are the weapons you carry; otherwise
-- the fixed training loadout.
function GunplayController:_loadout(): { string }
	local loot = LootClient.get()
	if not loot:isActive() then
		return GunplayConfig.Loadout
	end
	local list = {}
	for slot = 1, 2 do
		local id = loot:weaponInSlot(slot)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

-- Names for the three slot chips (nil = default loadout names).
function GunplayController:_slotNames(): { string }?
	local loot = LootClient.get()
	if not loot:isActive() then
		return nil
	end
	local names = {}
	for slot = 1, 2 do
		local id = loot:weaponInSlot(slot)
		local weapon = id and GunplayConfig.Weapons[id]
		names[slot] = if weapon then weapon.DisplayName else "EMPTY"
	end
	names[3] = "FISTS"
	return names
end

function GunplayController:_selectSlot(slot: number)
	local loot = LootClient.get()
	if loot:isActive() then
		if slot == 3 then
			loot:requestEquipSlot(0)
			self._machine:unequip()
			return
		end
		local id = loot:weaponInSlot(slot)
		if id then
			loot:requestEquipSlot(slot)
			self:_equip(id)
		end
		return
	end
	local weaponId = GunplayConfig.Loadout[slot]
	if weaponId then
		self:_equip(weaponId)
	end
end

-- Follows the server inventory: reserve ammo, weapons you no longer hold, first pickup.
function GunplayController:_syncInventory()
	local loot = LootClient.get()
	local machine = self._machine
	local active = loot:isActive()
	-- The range's "Infinite ammo" keeps reloads endless while the inventory is on (the
	-- server sets RangeInfiniteAmmo and its own ledger flag).
	machine:setInfiniteReserve(not active or self._player:GetAttribute("RangeInfiniteAmmo") == true)
	if not active then
		if self._lootWasActive then
			self._lootWasActive = false
			machine:refill(GunplayConfig.Loadout)
			self:_equip(GunplayConfig.Loadout[1])
		end
		return
	end
	self._lootWasActive = true
	for _, ammoType in ItemCatalog.AmmoTypes do
		machine:setReserve(ammoType, loot:reserveOf(ammoType))
	end
	local held = {}
	for slot = 1, 2 do
		local id = loot:weaponInSlot(slot)
		if id then
			held[id] = true
		end
	end
	local current = machine.weaponId
	if current and not held[current] then
		machine:unequip()
	end
	if machine.weaponId == nil then
		local want = loot:weaponInSlot(loot:inventory().activeWeapon)
		if want then
			self:_equip(want)
		end
	end
end

function GunplayController:_cycle(step: number)
	local loadout = self:_loadout()
	if #loadout == 0 then
		return
	end
	local index = table.find(loadout, self:_weaponId() or loadout[1]) or 1
	index = ((index - 1 + step) % #loadout) + 1
	self:_equip(loadout[index])
end

function GunplayController:_startReload()
	local weaponId = self:_weaponId()
	if weaponId and self._machine:reload(os.clock()) then
		self._adsToggled = false
		self._remotes.Reload:FireServer(weaponId)
	end
end

--[[
	Attachments. The client asks; the server checks (only outside live matches,
	see Attachments.AllowInMatches) and answers with the cleaned selection,
	which is what we then apply. Nothing changes locally until the server agrees.
]]
function GunplayController:requestAttachments(weaponId: string, selection: { [string]: string })
	self._remotes.SetAttachments:FireServer(weaponId, Attachments.sanitize(weaponId, selection))
end

function GunplayController:attachmentsOf(weaponId: string): { [string]: string }
	return table.clone(self._attachments[weaponId] or {})
end

function GunplayController:_applyAttachments(weaponId: string, selection: { [string]: string }, ammo: number?)
	if not GunplayConfig.Weapons[weaponId] then
		return
	end
	self._attachments[weaponId] = Attachments.sanitize(weaponId, selection)
	self._effective[weaponId] = nil
	local stats = self:_stats(weaponId)
	self._machine:setAmmo(weaponId, ammo or math.min(self._machine:ammoOf(weaponId), stats.MagSize))
	if self:_weaponId() == weaponId then
		self._viewmodel:setWeapon(weaponId, stats)
	end
	WeaponEvents.fire(
		"AttachmentsChanged",
		{ weaponId = weaponId, attachments = self:attachmentsOf(weaponId) }
	)
end

-- ─── Input ──────────────────────────────────────────────────────────────────
-- Another UI that frees the mouse (training bench) can pause weapon input.
function GunplayController:setInputBlocked(key: string, blocked: boolean)
	self._inputBlockers[key] = if blocked then true else nil
end

-- True while a menu or panel has the mouse: no firing, reloading or switching.
function GunplayController:_inputBlocked(): boolean
	return next(self._inputBlockers) ~= nil or Menu.get():isOpen() or LootClient.get().inventoryOpen
end

function GunplayController:_bindInput()
	local loadoutKeys = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
	}
	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or self:_inputBlocked() then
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
			elseif input.KeyCode == Enum.KeyCode.T then
				self._machine:inspect(os.clock())
			elseif input.KeyCode == Enum.KeyCode.B then
				local weaponId = self:_weaponId()
				local weapon = self:_weapon()
				if weaponId and weapon and #weapon.FireModes > 1 then
					self._fireMode[weaponId] = (self._fireMode[weaponId] % #weapon.FireModes) + 1
					WeaponEvents.fire(
						"FireModeChanged",
						{ weaponId = weaponId, mode = weapon.FireModes[self._fireMode[weaponId]] }
					)
				end
			elseif input.KeyCode == Enum.KeyCode.ButtonY then
				self:_cycle(1)
			elseif loadoutKeys[input.KeyCode] then
				self:_selectSlot(loadoutKeys[input.KeyCode])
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
			if
				not gameProcessed
				and not self:_inputBlocked()
				and input.UserInputType == Enum.UserInputType.MouseWheel
			then
				self:_cycle(if input.Position.Z > 0 then -1 else 1)
			end
		end)
	)
end

-- ─── Movement state ─────────────────────────────────────────────────────────
-- Stance used for spread: "Stand", "Walk", "Sprint", "Crouch" or "Air".
function GunplayController:_stance(dt: number, character: Model): (string, number, boolean, Vector3)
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
	return stance, speed, grounded, velocity
end

-- ─── Firing ─────────────────────────────────────────────────────────────────
function GunplayController:_fire(camera: Camera, spreadNow: number): boolean
	local weapon = self:_weapon()
	local weaponId = self:_weaponId() :: string
	local now = os.clock()

	-- The state machine spends the round (and refuses if it can't).
	if not self._machine:fire(now) then
		return false
	end

	self._shotCounter += 1
	local shotId = self._shotCounter
	local aim = camera.CFrame
	local origin = aim.Position

	local patternRadius = nil
	if weapon.PelletPattern then
		local choke = math.clamp(self._adsTime / weapon.ChokeTime, 0, 1) * self._ads
		patternRadius = weapon.PatternRadius + (weapon.ChokeRadius - weapon.PatternRadius) * choke
	end
	local directions = Ballistics.shotDirections(weapon, aim, spreadNow, patternRadius, self._rng)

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
	local sprayIndex = self._machine.shotIndex
	local pitch, yaw = Ballistics.recoilFor(weapon, sprayIndex)
	local adsScale = 1 + (weapon.RecoilAdsScale - 1) * self._ads
	local randomScale = weapon.RecoilRandomScale or 1
	pitch = (pitch + self._rng:NextNumber(-1, 1) * weapon.RecoilRandom[1] * randomScale) * adsScale
	yaw = (yaw + self._rng:NextNumber(-1, 1) * weapon.RecoilRandom[2] * randomScale) * adsScale
	self._pendingRecoil += Vector2.new(pitch, yaw)

	-- Hipfire bloom.
	self._bloom = math.min(self._bloom + weapon.SpreadKick * (1 - self._ads), weapon.SpreadKickMax)

	-- Visual kick on the gun (presentation only; the camera recoil above is gameplay).
	self._viewmodel:kick(self._ads)
	if self._viewmodel.onShot then
		self._viewmodel:onShot({
			weaponId = weaponId,
			shotIndex = sprayIndex,
			ammoLeft = self._machine:ammoOf(weaponId),
			ads = self._ads,
		})
	end
	self._lastShotTime = now
	self._sprintBlockUntil = now + SPRINT_BLOCK_AFTER_FIRE
	return true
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

function GunplayController:_updateFiring(camera: Camera, blocked: boolean, spreadNow: number)
	local machine = self._machine
	local weapon = self:_weapon()
	local weaponId = self:_weaponId()
	if not weapon or not weaponId then
		return
	end
	local now = os.clock()
	local interval = Ballistics.fireInterval(weapon)
	local mode = weapon.FireModes[self._fireMode[weaponId]] or weapon.FireModes[1]

	-- Pattern restarts once you stop firing for a moment.
	if now - self._lastShotTime > interval + SPRAY_RESET_TIME then
		machine:resetSpray()
	end
	if not self._triggerHeld then
		machine:stopFire()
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

	local canFire, reason = machine:canFire()
	if not canFire then
		if reason == "empty" then
			-- Pulling the trigger on an empty mag reloads, like Apex.
			self._triggerPressedAt = -math.huge
			WeaponEvents.fire("Empty", { weaponId = weaponId })
			self:_startReload()
		end
		return
	end

	if self._nextFireTime < now - interval then
		self._nextFireTime = now
	end
	if mode == "Single" then
		if now >= self._nextFireTime and self._triggerPressedAt > self._lastShotTime then
			self._triggerPressedAt = -math.huge
			if self:_fire(camera, spreadNow) then
				self._nextFireTime = now + interval
			end
		end
	else
		-- Automatic: catch up if the frame was long (keeps the real fire rate).
		local shots = 0
		while now >= self._nextFireTime and shots < MAX_SHOTS_PER_FRAME do
			if not self:_fire(camera, spreadNow) then
				break
			end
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

	-- Gameplay recoil: feed the pending pattern kick into the camera quickly but
	-- smoothly. The remainder carries over, so the total is the same at any frame rate.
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
			apply += -offset / magnitude * step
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
	local machine = self._machine
	-- A menu stage owns the camera (main menu, inspect, end lineup): no gun on screen, no firing.
	local presenting = PresentationGate.active
	-- Downed (crawling) or busy reviving: gun lowered, no firing, no ADS.
	local rooted = character ~= nil
		and (
			character:GetAttribute("DriftlineDowned") == true
			or character:GetAttribute("DriftlineReviving") == true
		)
	presenting = presenting or rooted
	if presenting or not camera or not character or not humanoid or humanoid.Health <= 0 then
		-- Dead: no firing, no reload, no ADS until the next life (a new life gets
		-- a fresh state machine). Still loading: just wait.
		if humanoid and humanoid.Health <= 0 then
			machine:disable("Death")
		end
		self._triggerHeld = false
		self._pendingHits = {}
		MovementModifiers.speedMultiplier = 1
		MovementModifiers.sprintBlocked = false
		UserInputService.MouseDeltaSensitivity = 1
		self._viewmodel:setVisible(false)
		return
	end
	local weapon = self:_weapon()
	local weaponId = self:_weaponId()
	if not weapon or not weaponId then
		-- Fists (loot match, nothing equipped): no gun, no firing, slowed only by item use.
		self._triggerHeld = false
		self._pendingHits = {}
		self._ads = 0
		MovementModifiers.speedMultiplier = LootClient.get():moveMultiplier()
		MovementModifiers.sprintBlocked = false
		self._viewmodel:setVisible(false)
		self._hud:setUnarmed(self:_slotNames())
		return
	end
	self._viewmodel:setVisible(true)

	local now = os.clock()
	machine:update(now)
	local stance, speed, grounded, velocity = self:_stance(dt, character)
	local mantling = self._movement ~= nil and self._movement.state == "Mantle"
	local state = machine.state
	local reloading = state == "Reloading"
	local drawing = state == "Equipping"

	-- ADS: hold or toggle; not while reloading, drawing or mantling.
	local wantsAds = if GunplayConfig.AdsToggle then self._adsToggled else self._adsHeld
	local canAds = wantsAds and not reloading and not drawing and not mantling and state ~= "Disabled"
	if canAds then
		machine:cancelInspect()
		self._ads = math.min(1, self._ads + dt / weapon.AdsInTime)
	else
		self._ads = math.max(0, self._ads - dt / weapon.AdsOutTime)
	end
	if canAds ~= self._adsActive then
		self._adsActive = canAds
		WeaponEvents.fire("AdsChanged", { weaponId = weaponId, aiming = canAds })
	end
	if self._ads >= 1 then
		self._adsTime += dt
	else
		self._adsTime = 0
	end

	-- Movement hooks: ADS slows you, aiming/firing stops sprint.
	MovementModifiers.speedMultiplier = (1 + (weapon.AdsMoveSpeed - 1) * self._ads)
		* LootClient.get():moveMultiplier()
	MovementModifiers.sprintBlocked = canAds or self._triggerHeld or now < self._sprintBlockUntil

	-- Spread: blend toward the stance's value; ADS blends hip -> ADS spread.
	local hip = weapon.HipSpread[stance] or weapon.HipSpread.Stand
	local adsStance = if stance == "Air" then "Air" elseif stance == "Crouch" then "Crouch" else "Stand"
	local adsSpread = weapon.AdsSpread[adsStance] or 0
	local target = hip + (adsSpread - hip) * self._ads
	self._spread += (target - self._spread) * math.clamp(dt * GunplayConfig.SpreadBlendSpeed, 0, 1)
	self._bloom = math.max(0, self._bloom - weapon.SpreadRecovery * dt)
	local spreadNow = self._spread + self._bloom * (1 - self._ads)
	self._spreadNow = spreadNow

	-- Fire (mantling lowers the gun but doesn't cancel a reload, like Apex).
	-- No firing in the drop ship or while skydiving (the server checks too).
	local flags = MatchShared.CharacterAttributes
	local noFire = character:GetAttribute(flags.InShip) == true
		or character:GetAttribute(flags.Skydiving) == true
	if self:_inputBlocked() then
		-- A menu opened mid-spray: let go of the trigger and aim.
		noFire = true
		self._triggerHeld = false
		self._adsHeld = false
		self._adsToggled = false
	end
	self:_updateFiring(camera, mantling or noFire, spreadNow)
	self:_updateCamera(dt, camera)

	-- Send this frame's hits in one message.
	if #self._pendingHits > 0 then
		self._remotes.Hit:FireServer(self._pendingHits)
		self._pendingHits = {}
	end

	-- HUD.
	state = machine.state
	local reloadProgress, reloadEmpty = machine:reloadProgress(now)
	local viewport = camera.ViewportSize
	local halfAngle = math.rad(spreadNow / 2)
	if weapon.PelletPattern then
		halfAngle = math.rad(spreadNow / 2 + weapon.PatternRadius)
	end
	local radiusPx = math.tan(halfAngle) / math.tan(math.rad(camera.FieldOfView) / 2) * viewport.Y / 2
	local modes = weapon.FireModes
	local ammo = machine:ammoOf(weaponId)
	self._hud:update({
		spreadRadiusPx = radiusPx,
		ads = self._ads,
		lowered = mantling or drawing,
		ammo = ammo,
		magSize = weapon.MagSize,
		weaponId = weaponId,
		weaponName = weapon.DisplayName,
		fireMode = string.upper(modes[self._fireMode[weaponId]] or modes[1]),
		canToggleMode = #modes > 1,
		reloadProgress = reloadProgress,
		state = state,
		-- additive fields for the loot inventory (nil = endless reserve / default slot names)
		reserve = if machine.infiniteReserve or not weapon.AmmoType
			then nil
			else machine:reserveOf(weapon.AmmoType),
		slotNames = self:_slotNames(),
	})

	-- What the viewmodel needs this frame. Field names are a contract with the
	-- viewmodel thread: add fields, don't rename them.
	local movement = self._movement
	self._frameInfo = {
		ads = self._ads,
		sprinting = movement ~= nil and movement.sprinting and now >= self._raiseUntil,
		lowered = mantling,
		moveSpeed = speed,
		grounded = grounded,
		drawProgress = machine:drawProgress(now),
		reloadProgress = reloadProgress,
		reloadEmpty = reloadEmpty,
		inspectProgress = machine:inspectProgress(now),
		state = state,
		weaponId = weaponId,
		ammo = ammo,
		magSize = weapon.MagSize,
		firing = state == "Firing",
		movementState = if movement then movement.state else "Ground",
		velocity = velocity,
		crouching = movement ~= nil and movement.crouching == true,
		swayScale = weapon.SwayScale or 1,
		reticle = weapon.Reticle,
	}
end

function GunplayController:_viewmodelStep(dt: number)
	local camera = Workspace.CurrentCamera
	if camera and self._frameInfo then
		self._viewmodel:update(dt, camera, self._frameInfo)
	end
	self._projectiles:step(dt)
end

-- Read-only snapshot for debug panels and the training range.
function GunplayController:debugSnapshot()
	local weaponId = self:_weaponId()
	local weapon = self:_weapon()
	return {
		state = self._machine.state,
		weaponId = weaponId,
		spread = self._spreadNow or 0,
		sprayIndex = self._machine.shotIndex,
		ads = self._ads,
		ammo = if weaponId then self._machine:ammoOf(weaponId) else 0,
		magSize = if weapon then weapon.MagSize else 0,
		attachments = if weaponId then self:attachmentsOf(weaponId) else {},
	}
end

function GunplayController:start()
	local function onCharacter(character: Model)
		-- Fresh weapon state on every life: full mags, first weapon drawn.
		self:_newMachine()
		self:_resetState()
		self._machine:refill(GunplayConfig.Loadout)
		self._projectiles:setLocalCharacter(character)
		self._frameInfo = nil
		self._lootWasActive = false
		self:_equip(GunplayConfig.Loadout[1])
		self:_syncInventory()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				if self._player.Character == character then
					self._machine:disable("Death")
				end
			end)
		end
	end
	if self._player.Character then
		task.spawn(onCharacter, self._player.Character)
	end
	table.insert(self._connections, self._player.CharacterAdded:Connect(onCharacter))

	self:_bindInput()

	table.insert(
		self._connections,
		LootClient.get().changed:Connect(function()
			self:_syncInventory()
		end)
	)
	table.insert(
		self._connections,
		LootClient.get().slotSelected:Connect(function(slot)
			self:_selectSlot(slot)
		end)
	)
	self:_syncInventory()

	table.insert(
		self._connections,
		self._remotes.HitConfirmed.OnClientEvent:Connect(function(confirms)
			self._hud:onHitsConfirmed(confirms)
			WeaponEvents.fire("HitConfirmed", { confirms = confirms })
			self:_shieldEffects(confirms)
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
			if GunplayConfig.Weapons[weaponId] and type(ammo) == "number" then
				self._machine:setAmmo(weaponId, ammo)
			end
		end)
	)
	table.insert(
		self._connections,
		self._remotes.Rejected.OnClientEvent:Connect(function(weaponId, reason, count)
			WeaponEvents.fire("Rejected", { weaponId = weaponId, reason = reason, count = count or 1 })
			if self._hud.onRejected then
				self._hud:onRejected(reason, count or 1)
			end
		end)
	)
	table.insert(
		self._connections,
		self._remotes.AttachmentsApplied.OnClientEvent:Connect(function(weaponId, selection, ammo)
			if type(weaponId) == "string" and type(selection) == "table" then
				self:_applyAttachments(weaponId, selection, if type(ammo) == "number" then ammo else nil)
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

-- Shield VFX for confirmed hits (shooter's screen): glow + sparks in the
-- shield tier's color, and a burst when the shield breaks.
function GunplayController:_shieldEffects(confirms: any)
	if type(confirms) ~= "table" then
		return
	end
	local effects = self._projectiles:effects()
	for _, confirm in confirms do
		if type(confirm) ~= "table" or typeof(confirm.target) ~= "Instance" then
			continue
		end
		if typeof(confirm.position) ~= "Vector3" or (tonumber(confirm.shieldDamage) or 0) <= 0 then
			continue
		end
		local tier = GunplayConfig.ShieldTiers[confirm.tierBefore or 0] or GunplayConfig.ShieldTiers[0]
		if confirm.shieldBroken then
			effects:shieldBreak(confirm.target, confirm.position, tier.Color)
		else
			effects:shieldHit(confirm.target, confirm.position, tier.Color)
		end
	end
end

return GunplayController
