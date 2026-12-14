--[[
	Viewmodel

	Places the first-person gun and arms in front of the camera every frame. The
	final pose is built from layers, each one small and independent:

	  1. Base pose      hip <-> ADS blend (the sight's aim point slides onto the
	                    screen center), per-weapon hip tweaks
	  2. Stance poses   sprint, crouch, slide, airborne, lowered (mantle), each a
	                    weight that eases in and out (frame-rate independent)
	  3. Procedural     - inertia: the gun lags behind camera turns (sway) and
	                      behind the body's acceleration (start/stop, strafe,
	                      jump, landing) through exact damped springs
	                    - strafe tilt, step bob synced to the distance walked,
	                      subtle breathing when idle
	  4. Actions        equip (raise with a settle), reload (gun tilts, the left
	                    hand pulls the mag, new mag seats, charging handle on
	                    empty), inspect, shotgun pump, ability gesture, damage
	                    flinch
	  5. Kick           visual-only recoil springs (real recoil moves the camera)
	  6. Mechanisms     bolt cycles per shot and locks back on empty, trigger
	                    pull, charging handle, energy coil heat, mag window and
	                    a live ammo counter on the gun

	Clips: when the weapon has clip data (Shared.Gunplay.Clips, made in Blender by
	tools/blender/clips_kestrel_ar.py), equip, reload, empty reload and inspect play it
	instead of the procedural motion: gun root, magazine and charging-handle offsets plus the
	support arm's bones and all finger bones. A clip never owns time: its position is the
	weapon state machine's progress (reload/inspect/draw) times its length, so gameplay timings
	do not change. Without clip data the procedural layers below are used.

	Interruptions: when the playing action changes (a reload is cancelled, an inspect is
	broken off by firing, a reload starts mid-inspect) the gun, magazine, charging handle
	and support hand cross-fade from the pose on screen to the new one, so nothing snaps.

	Field of view: Roblox draws the viewmodel at the world FOV, so the whole viewmodel
	(part sizes, offsets, bones) is scaled by tan(world / 2) / tan(reference / 2)
	about a pivot (ViewmodelFov, GunplayConfig.Viewmodel.Fov). Skinned arms (SkinnedArms)
	are placed like any part and posed by two-bone IK for the support hand.

	Everything visual only: no gameplay values are read back from here. ADS
	scales every motion down so aiming stays steady. Parts live under the camera,
	so only you see them.

	Inputs: GunplayController's info table each frame, kick()/onShot() per shot,
	the DamageTaken remote (flinch) and the player's TacUses/UltUses/Legend
	attributes (ability gesture, hero arm colors).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)
local ClipPlayer = require(ReplicatedStorage.Shared.Gunplay.ClipPlayer)
local Clips = require(ReplicatedStorage.Shared.Gunplay.Clips)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local Spring = require(ReplicatedStorage.Shared.Gunplay.Spring)
local ViewmodelDebug = require(script.Parent.ViewmodelDebug)
local ViewmodelFov = require(ReplicatedStorage.Shared.Gunplay.ViewmodelFov)
local ViewmodelLooks = require(script.Parent.ViewmodelLooks)
local WeaponModels = require(script.Parent.WeaponModels)

local Motion = require(ReplicatedStorage.Shared.Range.YardMotion)
local YardCollection = require(script.Parent.YardCollection)
local YardMeshes = require(script.Parent.YardMeshes)
local YardFinish = require(script.Parent.YardFinish)
local VM = GunplayConfig.Viewmodel
local ANIM = VM.Animation

local ARM_LOOKS = { Glove = true, Sleeve = true, Armor = true }

local Viewmodel = {}
Viewmodel.__index = Viewmodel

-- ─── Small math helpers ─────────────────────────────────────────────────────
local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function easeOutBack(x: number, overshoot: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + x * x * ((overshoot + 1) * x + overshoot)
end

local function bump(x: number, from: number, to: number): number
	-- 0 outside [from, to], rises smoothly to 1 in the middle and back to 0.
	if x <= from or x >= to then
		return 0
	end
	return math.sin((x - from) / (to - from) * math.pi)
end

local function window(x: number, inStart: number, inEnd: number, outStart: number, outEnd: number): number
	-- Eases 0 -> 1 over [inStart, inEnd], holds, eases back to 0 over [outStart, outEnd].
	return ease((x - inStart) / math.max(inEnd - inStart, 1e-3))
		* (1 - ease((x - outStart) / math.max(outEnd - outStart, 1e-3)))
end

-- Frame-rate independent exponential approach (same result at any FPS).
local function approach(current: number, target: number, rate: number, dt: number): number
	return target + (current - target) * math.exp(-rate * dt)
end

local function angles(v: Vector3): CFrame
	return CFrame.Angles(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
end

local function pose(offset: Vector3, rotation: Vector3, weight: number): CFrame
	if weight <= 1e-4 then
		return CFrame.identity
	end
	return CFrame.new(offset * weight) * angles(rotation * weight)
end

local function clampMagnitude(v: Vector3, max: number): Vector3
	local m = v.Magnitude
	if m > max then
		return v / m * max
	end
	return v
end

-- Keyframed pose track: { {t, offset, rotation}, ... } sorted by t (0..1).
local function sampleTrack(track, t: number): (Vector3, Vector3)
	if t <= track[1][1] then
		return track[1][2], track[1][3]
	end
	for i = 1, #track - 1 do
		local a, b = track[i], track[i + 1]
		if t <= b[1] then
			local f = ease((t - a[1]) / (b[1] - a[1]))
			return a[2]:Lerp(b[2], f), a[3]:Lerp(b[3], f)
		end
	end
	local last = track[#track]
	return last[2], last[3]
end

-- ─── Construction ───────────────────────────────────────────────────────────
function Viewmodel.new(movement: any?)
	local self = setmetatable({}, Viewmodel)
	self._movement = movement
	self._player = Players.LocalPlayer
	self._built = nil
	self._weapon = nil
	self._weaponId = nil
	self._connections = {}

	local kick = VM.KickSpring
	self._kickPosition = Spring.new(kick.Frequency, kick.Damping)
	self._kickRotation = Spring.new(kick.Frequency, kick.Damping)
	self._swaySpring = Spring.new(ANIM.Sway.Frequency, ANIM.Sway.Damping) -- x = yaw, y = pitch (radians-ish)
	self._inertiaSpring = Spring.new(ANIM.Inertia.Frequency, ANIM.Inertia.Damping) -- position lag (studs)
	self._tiltSpring = Spring.new(ANIM.Inertia.Frequency, ANIM.Inertia.Damping) -- rotation lag (degrees)
	self._actionSpring = Spring.new(ANIM.ActionSpring.Frequency, ANIM.ActionSpring.Damping) -- equip/mag seat/ability

	self._lastCamera = nil :: CFrame?
	self._lastVelocity = nil :: Vector3?
	self._wasGrounded = true
	self._airTime = 0
	self._bobPhase = 0
	self._bobWeight = 0
	self._time = 0
	self._weights = { sprint = 0, crouch = 0, slide = 0, air = 0, lower = 0, strafe = 0, inspect = 0 }
	self._pumpTime = math.huge
	self._boltTime = math.huge
	self._triggerPull = 0
	self._heat = 0
	self._lastReload = nil :: number?
	self._abilityTime = math.huge
	self._cframes = {}
	self._scale = 1
	self._appliedScale = nil :: number?
	self._baseSizes = {}
	self._mapped = {}
	self._lastAmmo = nil :: number?
	self._frame = 0
	self._lastShotFrame = -1
	self._clipName = nil :: string?
	self._clipLast = -1
	self._clipEvents = {}
	self._clipBones = {} :: { [string]: { number } }
	self._actionBlend = {} :: { [string]: any }
	self.onClipEvent = nil :: ((name: string, weaponId: string) -> ())? -- sound hook (WeaponEvents)

	self:_connectEvents()
	return self
end

function Viewmodel:_connectEvents()
	-- Ability gesture: the server counts accepted casts on player attributes.
	local player = self._player
	if player then
		for _, attribute in { "TacUses", "UltUses" } do
			table.insert(
				self._connections,
				player:GetAttributeChangedSignal(attribute):Connect(function()
					self._abilityTime = 0
				end)
			)
		end
		table.insert(
			self._connections,
			player:GetAttributeChangedSignal("DL_InPractice"):Connect(function()
				if self._built and self._weaponId then
					self:setWeapon(self._weaponId, self._weapon)
				end
			end)
		)
		table.insert(
			self._connections,
			player:GetAttributeChangedSignal("Legend"):Connect(function()
				-- Rebuild: the new hero may bring its own arm meshes.
				if self._built and self._weaponId then
					self:setWeapon(self._weaponId, self._weapon)
				end
			end)
		)
	end

	-- Damage flinch.
	task.spawn(function()
		local ok, remotes = pcall(GunplayNet.get)
		if ok and remotes and remotes.DamageTaken then
			table.insert(
				self._connections,
				remotes.DamageTaken.OnClientEvent:Connect(function(amount)
					if type(amount) == "number" then
						self:flinch(amount)
					end
				end)
			)
		end
	end)
end

function Viewmodel:setWeapon(weaponId: string, weapon)
	if self._built then
		self._built.model:Destroy()
	end
	self._weapon = weapon
	self._weaponId = weaponId
	self._built = WeaponModels.build(weaponId, weapon)
	ViewmodelLooks.prepare(self._built, weapon, self._player, weaponId)
	YardMeshes.start(self._built, weaponId)
	YardCollection.start(self._built, weaponId)
	self._built.model.Parent = Workspace.CurrentCamera
	self._appliedScale = nil
	self._baseSizes = {}
	self._mapped = {}
	-- BulkMoveTo requires one transform per part, even after switching to a smaller model.
	table.clear(self._cframes)
	self._kickPosition:reset()
	self._kickRotation:reset()
	self._pumpTime = math.huge
	self._boltTime = math.huge
	self._heat = 0
	self._lastAmmo = nil
	self._weights.inspect = 0
	self._actionBlend = {}
	table.clear(self._clipBones)
	-- Settle wobble once the gun comes up (a clip has its own settle).
	local clipSet = if VM.Ik.ClipsEnabled then Clips.forWeapon(weaponId) else nil
	if not (clipSet and clipSet.Equip) then
		self._actionSpring:impulse(Vector3.new(0, 0, ANIM.EquipSettle))
	end
	self._clipName = nil
end

function Viewmodel:setVisible(visible: boolean)
	if self._built then
		self._built.model.Parent = if visible then Workspace.CurrentCamera else nil
	end
end

-- ─── Events ─────────────────────────────────────────────────────────────────
-- Visual kick for one shot (called by GunplayController).
function Viewmodel:kick(adsAlpha: number)
	local kick = self._weapon.ViewKick
	local scale = 1 - adsAlpha * 0.45
	self._kickPosition:impulse(Vector3.new(0, 0, kick.Back * 30 * scale))
	local roll = (math.random() * 2 - 1) * kick.Roll
	self._kickRotation:impulse(Vector3.new(kick.Pitch * 30 * scale, 0, roll * 30 * scale))
	if self._weapon.PelletPattern then
		self._pumpTime = 0
	end
	self:onShot(nil)
end

-- Mechanisms for one shot: bolt cycle, trigger, coil heat.
-- Safe to call more than once per shot (only the first call in a frame counts).
function Viewmodel:onShot(_data: any?)
	if self._lastShotFrame == self._frame then
		return
	end
	self._lastShotFrame = self._frame
	self._boltTime = 0
	self._triggerPull = 1
	self._heat = math.min(1, self._heat + ANIM.Energy.HeatPerShot * (600 / math.max(self._weapon.RPM, 60)))
end

function Viewmodel:_seat()
	-- Mag seated: a short upward knock.
	self._actionSpring:impulse(Vector3.new(0, ANIM.MagSeatKnock, 0))
end

function Viewmodel:flinch(amount: number)
	local strength = math.clamp(amount / 40, 0.15, 1) * ANIM.Flinch
	local yaw = (math.random() * 2 - 1) * strength
	self._tiltSpring:impulse(Vector3.new(-strength * 0.6, yaw, yaw * 1.4))
	self._inertiaSpring:impulse(Vector3.new(0, -strength * 0.02, strength * 0.02))
end

-- Design-space point after the FOV scale.
function Viewmodel:_map(point: Vector3): Vector3
	return ViewmodelFov.map(point, self._scale, VM.Fov.Pivot)
end

-- Rescales part sizes and cached offsets to the FOV scale `s` (only when it changed enough).
function Viewmodel:_applyScale(s: number)
	local built = self._built
	self._appliedScale = s
	self._scale = s
	local pivot = VM.Fov.Pivot
	for i, part in built.parts do
		local group = built.groups[i]
		local offset = built.offsets[i]
		self._mapped[i] = CFrame.new(ViewmodelFov.map(offset.Position, s, pivot)) * offset.Rotation
		if group ~= "Skinned" then
			local base = self._baseSizes[i]
			if not base then
				base = part.Size
				self._baseSizes[i] = base
			end
			part.Size = base * s
		end
	end
	if built.skinned then
		built.skinned:setScale(s)
	end
	YardFinish.scale(built, s, self._mapped, pivot)
end

-- World CFrame of the muzzle (for tracers and the flash).
function Viewmodel:muzzleCFrame(): CFrame?
	if not self._built or not self._rootCFrame then
		return nil
	end
	return self._rootCFrame * CFrame.new(self:_map(self._built.muzzle))
end

-- World CFrame of the ejection port (for spent casings), if the model has one.
function Viewmodel:ejectCFrame(): CFrame?
	if not self._built or not self._rootCFrame or not self._built.eject then
		return nil
	end
	return self._rootCFrame * CFrame.new(self:_map(self._built.eject))
end

-- ─── Per-frame update ───────────────────────────────────────────────────────
--[[
	info fields (from GunplayController):
	  ads (0..1), sprinting, lowered, moveSpeed (studs/s), grounded,
	  drawProgress (0..1, 1 = ready), reloadProgress (0..1 or nil), reloadEmpty
	optional: inspectProgress (0..1 or nil), ammo, magSize, firing,
	  movementState, velocity, crouching, swayScale (attachments)
]]
function Viewmodel:update(dt: number, camera: Camera, info)
	local built = self._built
	if not built or dt <= 0 then
		return
	end
	if built.pendingFinish and YardCollection.install(built) then
		self._appliedScale = nil
	end
	if (built.waitForHands or built.waitForTrim) and YardMeshes.install(built) then
		self._appliedScale = nil
	end
	self._frame += 1
	local weapon = self._weapon
	local perWeapon = VM.PerWeapon[self._weaponId] or {}
	self._time += dt
	local ads = ease(info.ads)
	-- Every procedural motion shrinks while aiming; attachments (stocks) can scale sway further.
	local steady = (1 - ads * (1 - ANIM.AdsMotionScale)) * (info.swayScale or 1)

	-- Movement state (prefer the movement controller, fall back to info).
	local movement = self._movement
	local movementState = info.movementState
		or (movement and movement.state)
		or (if info.grounded then "Ground" else "Air")
	local crouching = if info.crouching ~= nil
		then info.crouching
		else (movement ~= nil and movement.crouching == true)
	local velocity: Vector3 = info.velocity or Vector3.zero
	if not info.velocity then
		local character = self._player and self._player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			velocity = root.AssemblyLinearVelocity
		end
	end
	local localVelocity = camera.CFrame:VectorToObjectSpace(velocity)
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude

	-- ── Layer 2: stance weights ──
	local w = self._weights
	local sliding = movementState == "Slide"
	local airborne = movementState == "Air"
	w.sprint = approach(
		w.sprint,
		if info.sprinting and info.ads < 0.05 and not sliding then 1 else 0,
		ANIM.PoseRate,
		dt
	)
	w.slide = approach(w.slide, if sliding then 1 else 0, ANIM.PoseRate * 1.3, dt)
	w.crouch = approach(w.crouch, if crouching and not sliding then 1 else 0, ANIM.PoseRate, dt)
	w.air = approach(w.air, if airborne then 1 else 0, ANIM.PoseRate * 0.7, dt)
	w.lower = approach(w.lower, if info.lowered then 1 else 0, ANIM.PoseRate * 1.4, dt)
	local strafeTarget = math.clamp(localVelocity.X / 20, -1, 1) * (1 - ads * 0.8)
	w.strafe = approach(w.strafe, strafeTarget, ANIM.StrafeRate, dt)

	-- ── FOV emulation: scale of everything about the pivot ──
	local fov = VM.Fov
	local wanted = 1
	if fov.Compensate then
		local worldFov = MovementConfig.BaseFieldOfView
		if fov.TrackKick and info.worldFov then
			worldFov = info.worldFov
		end
		wanted = ViewmodelFov.scaleFor(worldFov, fov.Reference)
	end
	if ViewmodelFov.changed(self._appliedScale, wanted, fov.RescaleStep) then
		self:_applyScale(wanted)
	end
	local fovScale = self._scale
	local pivot = fov.Pivot

	-- ── Layer 1: base pose ──
	local origin = perWeapon.HipOffset or VM.HipOffset
	if built.yard then
		origin += Vector3.new(-0.104, -0.024, -0.115)
	end
	local hipOffset = ViewmodelFov.hipOffset(origin, fovScale, pivot)
	local hipRot = perWeapon.HipRotation or VM.HipRotation
	local hip = CFrame.new(hipOffset) * angles(hipRot)
	local adsPose = CFrame.new(0, 0, -VM.AdsDistance)
		* CFrame.new(-ViewmodelFov.map(built.aim, fovScale, pivot))
	local base = hip:Lerp(adsPose, ads)

	local stance = pose(VM.SprintOffset, VM.SprintRotation, ease(w.sprint))
		* pose(ANIM.SlidePose.Offset, ANIM.SlidePose.Rotation, ease(w.slide) * (1 - ads * 0.7))
		* pose(ANIM.CrouchPose.Offset, ANIM.CrouchPose.Rotation, ease(w.crouch) * (1 - ads))
		* pose(ANIM.AirPose.Offset, ANIM.AirPose.Rotation, ease(w.air) * (1 - ads))
		* CFrame.Angles(0, 0, math.rad(-ANIM.StrafeRoll * w.strafe))

	-- ── Layer 3: procedural inertia ──
	-- Camera turn -> the gun lags (impulse proportional to the turn, so the total
	-- push is the same at any frame rate).
	local turnImpulse = Vector3.zero
	if self._lastCamera then
		local delta = self._lastCamera:ToObjectSpace(camera.CFrame)
		local rx, ry = delta:ToEulerAnglesYXZ()
		-- Ignore teleports / respawns.
		if math.abs(rx) < 0.6 and math.abs(ry) < 0.6 then
			turnImpulse = Vector3.new(-ry, -rx, 0) * ANIM.Sway.Gain
		end
	end
	self._lastCamera = camera.CFrame
	self._swaySpring:impulse(turnImpulse)
	local sway = self._swaySpring:step(dt)
	sway = Vector3.new(
		math.clamp(sway.X, -ANIM.Sway.Max, ANIM.Sway.Max),
		math.clamp(sway.Y, -ANIM.Sway.Max, ANIM.Sway.Max),
		0
	)

	-- Body acceleration -> the gun lags (start, stop, strafe, jump, landing).
	if self._lastVelocity then
		local dv = camera.CFrame:VectorToObjectSpace(velocity - self._lastVelocity)
		local landing = info.grounded and not self._wasGrounded
		local scale = if landing then ANIM.Inertia.LandGain else ANIM.Inertia.Gain
		local push = clampMagnitude(-dv * scale, ANIM.Inertia.MaxImpulse)
		if push.Magnitude > 1e-4 then
			self._inertiaSpring:impulse(push)
			-- Rotation: vertical jolts pitch the muzzle, sideways ones roll it.
			self._tiltSpring:impulse(
				Vector3.new(
					push.Y * ANIM.Inertia.PitchFromVertical,
					0,
					-push.X * ANIM.Inertia.RollFromLateral
				)
			)
		end
	end
	self._lastVelocity = velocity
	self._wasGrounded = info.grounded
	local inertia = self._inertiaSpring:step(dt) * steady
	local tilt = self._tiltSpring:step(dt) * steady

	-- Step bob: phase advances with distance walked so it syncs with footsteps.
	local moving = info.grounded and not sliding and horizontalSpeed > 1
	local bobTarget = if moving then math.min(horizontalSpeed / 18, 1.25) else 0
	self._bobWeight = approach(self._bobWeight, bobTarget, 8, dt)
	local stride = if info.sprinting then ANIM.Bob.SprintStride else ANIM.Bob.Stride
	self._bobPhase = (self._bobPhase + horizontalSpeed * dt / stride * math.pi * 2) % (math.pi * 4)
	local bobAmount = ANIM.Bob.Amount * self._bobWeight * (1 - info.ads * (1 - VM.BobAdsScale))
	if info.sprinting then
		bobAmount *= ANIM.Bob.SprintScale
	end
	local phase = self._bobPhase
	local bobPos =
		Vector3.new(math.sin(phase * 0.5) * bobAmount, -math.abs(math.cos(phase * 0.5)) * bobAmount * 0.7, 0)
	local bobRot = Vector3.new(
		math.cos(phase) * ANIM.Bob.Pitch,
		math.sin(phase * 0.5) * ANIM.Bob.Yaw,
		math.sin(phase * 0.5) * ANIM.Bob.Roll
	) * self._bobWeight * (if info.sprinting then ANIM.Bob.SprintScale else 1) * (1 - ads * 0.9)

	-- Idle breathing (fades out while moving and almost fully in ADS).
	local breathWeight = (1 - math.min(self._bobWeight, 1)) * steady
	local breath = math.sin(self._time * math.pi * 2 / ANIM.Breath.Period)
	local breathPos = Vector3.new(0, breath * ANIM.Breath.Amount, 0) * breathWeight
	local breathRot = Vector3.new(
		breath * ANIM.Breath.Pitch,
		0,
		math.sin(self._time * 1.3) * ANIM.Breath.Roll
	) * breathWeight

	local procedural = CFrame.new(Vector3.new(-sway.X, sway.Y, 0) * ANIM.Sway.Position * steady)
		* CFrame.Angles(sway.Y * steady, sway.X * steady, sway.X * ANIM.Sway.Roll * steady)
		* CFrame.new(inertia)
		* angles(tilt)
		* CFrame.new(bobPos + breathPos)
		* angles(bobRot + breathRot)

	-- ── Layer 4: actions ──
	-- Equip: rise from below with a little overshoot, then the settle spring.
	-- Which clip (if any) plays: it follows the state machine's progress.
	local clipSet = if VM.Ik.ClipsEnabled then Clips.forWeapon(self._weaponId) else nil
	local clipName: string? = nil
	local clipProgress = 0
	if clipSet then
		if info.reloadProgress then
			clipName = if info.reloadEmpty then "ReloadEmpty" else "Reload"
			clipProgress = info.reloadProgress
		elseif info.inspectProgress then
			clipName = "Inspect"
			clipProgress = info.inspectProgress
		elseif info.drawProgress < 1 then
			clipName = "Equip"
			clipProgress = info.drawProgress
		end
	end
	local clip = if clipName and clipSet then clipSet[clipName] else nil
	if not clip then
		clipName = nil
	end

	local draw = info.drawProgress
	local drawLower = if clipName == "Equip" then 0 else 1 - easeOutBack(draw, ANIM.EquipOvershoot)
	local loweredAmount = math.max(drawLower, ease(w.lower))
	local lower = CFrame.new(VM.LowerOffset * loweredAmount)
		* CFrame.Angles(math.rad(-30 * loweredAmount), math.rad(10 * drawLower), math.rad(20 * drawLower))

	local action = CFrame.identity
	local magOffset = CFrame.identity
	local leftArmOffset = CFrame.identity
	local chargeOffset = CFrame.identity
	local boltLocked = info.ammo == 0
	local magReach = 0

	if info.reloadProgress then
		local r = info.reloadProgress
		local ammoAt = weapon.ReloadAmmoAt
		-- Gun rolls toward the support hand and dips, a little extra for an empty reload.
		local reloadTilt = window(r, 0, 0.14, 0.86, 1)
		local roll = if info.reloadEmpty then ANIM.Reload.EmptyRoll else ANIM.Reload.Roll
		action *= CFrame.new(0.1 * reloadTilt, -0.22 * reloadTilt, 0.08 * reloadTilt) * CFrame.Angles(
			math.rad(12 * reloadTilt),
			math.rad(-12 * reloadTilt),
			math.rad(-roll * reloadTilt)
		)
		-- Mag: drops out (with a small rotation), new mag rises and seats at ammoAt.
		local outT = window(r, 0.1, 0.3, ammoAt - 0.22, ammoAt)
		magOffset = CFrame.new(0, -1.1 * outT, 0.2 * outT)
			* CFrame.Angles(math.rad(-25 * outT), 0, math.rad(12 * outT))
		if built.magGrab and built.leftHand then
			local reach = window(r, 0.02, 0.12, ammoAt, ammoAt + 0.14)
			magReach = reach
			leftArmOffset = CFrame.new(magOffset.Position * reach + (built.magGrab - built.leftHand) * reach)
				* CFrame.Angles(0, 0, math.rad(-15 * reach))
		end
		if self._lastReload and self._lastReload < ammoAt and r >= ammoAt and not clip then
			self:_seat()
		end
		if info.reloadEmpty then
			-- Hand goes to the charging handle, pulls it, gun kicks back a little.
			local charge = window(r, ammoAt + 0.06, ammoAt + 0.14, 0.9, 0.97)
			action *= CFrame.new(0, 0, 0.06 * charge) * CFrame.Angles(
				math.rad(-5 * charge),
				math.rad(6 * charge),
				0
			)
			chargeOffset = CFrame.new(0, 0, ANIM.Reload.ChargeTravel * charge)
			if built.charge and built.leftHand then
				local reach = window(r, ammoAt + 0.02, ammoAt + 0.1, 0.92, 0.99)
				leftArmOffset = leftArmOffset
					* CFrame.new(
						(built.charge - built.leftHand) * reach
							+ Vector3.new(0, 0, ANIM.Reload.ChargeTravel * charge)
					)
			end
			boltLocked = r < ammoAt + 0.12
		end
		self._lastReload = r
	else
		self._lastReload = nil
	end

	-- Inspect: show the left side, flip to the right side, check the mag.
	local inspect = info.inspectProgress
	if inspect then
		if built.yard and not clip then
			action *= Motion.inspect(self._weaponId, inspect)
		else
			local offset, rotation = sampleTrack(ANIM.InspectTrack, inspect)
			action *= CFrame.new(offset) * angles(rotation)
		end
		if inspect > 0.68 and inspect < 0.9 and built.magGrab then
			local tap = bump(inspect, 0.7, 0.86)
			magReach = tap
			magOffset = CFrame.new(0, -0.18 * tap, 0)
			if built.leftHand then
				leftArmOffset =
					CFrame.new((built.magGrab - built.leftHand) * tap + Vector3.new(0, -0.18 * tap, 0))
			end
		end
	end

	-- Clip layer: replaces the procedural reload/inspect/equip motion with the clip's tracks.
	local clipBones: { [string]: { number } }? = nil
	local clipWeight = 0
	if clip and clipName then
		local length = clip.length
		local time = math.clamp(clipProgress, 0, 1) * length
		if self._clipName ~= clipName then
			self._clipName = clipName
			table.clear(self._clipBones)
			self._clipLast = -1
		end
		-- Events (MagSeat knocks the gun, the rest go to the sound hook).
		for _, name in ClipPlayer.eventsBetween(clip, self._clipLast, time, self._clipEvents) do
			if name == "MagSeat" then
				self:_seat()
			end
			AudioEvents.emit("WeaponClipEvent", { weaponId = self._weaponId, name = name })
			if self.onClipEvent then
				self.onClipEvent(name, self._weaponId)
			end
		end
		self._clipLast = time
		local tracks = clip.tracks
		if tracks.Root then
			action = ClipPlayer.cframe(tracks.Root, time)
		else
			action = CFrame.identity
		end
		if tracks.Mag then
			magOffset = ClipPlayer.cframe(tracks.Mag, time)
		end
		if tracks.Charge then
			chargeOffset = ClipPlayer.cframe(tracks.Charge, time)
		end
		if built.skinned or built.fingers then
			if built.skinned then
				leftArmOffset = CFrame.identity
			elseif tracks.LeftHand then
				leftArmOffset = ClipPlayer.cframe(tracks.LeftHand, time)
			end
			clipWeight = ClipPlayer.blendWeight(time, length, VM.Ik.ClipBlend)
			clipBones = self._clipBones
			for name, track in tracks do
				if name ~= "Root" and name ~= "Mag" and name ~= "Charge" and name ~= "LeftHand" then
					local qx, qy, qz, qw = ClipPlayer.rotation(track, time)
					if qx then
						local q = clipBones[name]
						if not q then
							q = { 0, 0, 0, 1 }
							clipBones[name] = q
						end
						q[1], q[2], q[3], q[4] = qx, qy, qz, qw
					end
				end
			end
		elseif tracks.LeftHand then
			-- Rigid arms: the support hand follows the palm track.
			leftArmOffset = ClipPlayer.cframe(tracks.LeftHand, time)
		end
		magReach = 0
	else
		self._clipName = nil
	end

	-- Shotgun pump after each shot.
	local pumpOffset = CFrame.identity
	if self._pumpTime < 1 then
		self._pumpTime += dt
		local interval = 60 / weapon.RPM
		local p = bump(self._pumpTime, interval * 0.25, interval * 0.8)
		pumpOffset = CFrame.new(0, 0, 0.3 * p)
		action *= CFrame.Angles(0, 0, math.rad(-6 * p))
	end

	-- Ability gesture: quick dip and roll away from the left hand.
	if self._abilityTime < ANIM.Ability.Duration then
		self._abilityTime += dt
		local g = bump(self._abilityTime, 0, ANIM.Ability.Duration)
		action *= pose(ANIM.Ability.Offset, ANIM.Ability.Rotation, g)
	end

	if built.yard then
		action *= Motion.performance(
			draw,
			inspect,
			w.sprint * self._bobWeight,
			phase,
			(1 - ads) * (1 - w.lower)
		)
	end

	-- Cross-fade whenever the action changes, from the pose that was on screen. A clip or
	-- procedural action that ran to its end is already back at rest, so this only shows when
	-- something was cut short.
	local actionKey = clipName
		or (if info.reloadProgress then "Reload" elseif inspect then "Inspect" else "None")
	local blend = self._actionBlend
	if blend.key ~= actionKey then
		blend.key = actionKey
		blend.elapsed = 0
		blend.fromAction, blend.fromLeft, blend.fromMag, blend.fromCharge =
			blend.action, blend.left, blend.mag, blend.charge
	end
	if blend.fromAction then
		blend.elapsed += dt
		local alpha = ease(blend.elapsed / math.max(VM.Ik.InterruptBlend, 1e-3))
		action = blend.fromAction:Lerp(action, alpha)
		leftArmOffset = blend.fromLeft:Lerp(leftArmOffset, alpha)
		magOffset = blend.fromMag:Lerp(magOffset, alpha)
		chargeOffset = blend.fromCharge:Lerp(chargeOffset, alpha)
		if alpha >= 1 then
			blend.fromAction = nil
		end
	end
	blend.action, blend.left, blend.mag, blend.charge = action, leftArmOffset, magOffset, chargeOffset

	local actionKnock = self._actionSpring:step(dt)
	action *= CFrame.new(0, actionKnock.Y, 0) * CFrame.Angles(
		math.rad(actionKnock.Z),
		0,
		math.rad(actionKnock.Z * 0.5)
	)

	-- ── Layer 5: kick ──
	local kickPos = self._kickPosition:step(dt)
	local kickRot = self._kickRotation:step(dt)
	local kick = CFrame.new(0, 0, kickPos.Z) * CFrame.Angles(math.rad(kickRot.X), 0, math.rad(kickRot.Z))

	local root = camera.CFrame * base * stance * lower * procedural * action * kick
	self._rootCFrame = root

	-- ── Layer 6: mechanisms ──
	local boltOffset = CFrame.identity
	local cycle = 60 / math.max(weapon.RPM, 60)
	if boltLocked then
		boltOffset = CFrame.new(0, 0, ANIM.BoltTravel)
	elseif self._boltTime < cycle then
		self._boltTime += dt
		boltOffset = CFrame.new(0, 0, ANIM.BoltTravel * bump(self._boltTime, 0, cycle * 0.9))
	end
	self._triggerPull = approach(self._triggerPull, if info.firing then 1 else 0, 30, dt)
	local triggerOffset = CFrame.identity
	if built.triggerPivot then
		local triggerAt = built.triggerPivot
		triggerOffset = CFrame.new(triggerAt)
			* CFrame.Angles(math.rad(ANIM.TriggerAngle * self._triggerPull), 0, 0)
			* CFrame.new(-triggerAt)
	end

	-- Dynamic offsets (design units) scaled like everything else, so the support hand and
	-- the magazine it reaches for stay together at any FOV.
	local function scaled(cf: CFrame): CFrame
		if built.yard then
			return Motion.mapTransform(cf, fovScale, pivot)
		end
		return CFrame.new(cf.Position * fovScale) * cf.Rotation
	end
	local magScaled = scaled(magOffset)
	local leftScaled = scaled(leftArmOffset)
	local pumpScaled = scaled(pumpOffset)
	local chargeScaled = scaled(chargeOffset)
	local boltScaled = scaled(boltOffset)

	local cframes = self._cframes
	local mapped = self._mapped
	local groups = built.groups
	local looks = built.looks
	local leftFrame, rightFrame
	local leftPose = if built.leftGroup == "Pump" then leftScaled * pumpScaled else leftScaled
	if built.yard and built.joints then
		local function forearm(side, hand)
			local joint = built.joints[side]
			if not joint then
				return hand
			end
			local wrist = self:_map(joint.wrist)
			local elbow = self:_map(joint.elbow)
			local home = hip * elbow
			local drift = if side == "Left" then -1 else 1
			local shift = Vector3.new(
				drift * (0.13 + 0.045 * math.sin(phase * 0.5) * self._bobWeight),
				0.035 * breath * breathWeight,
				0
			) * fovScale
			local target = root:PointToObjectSpace(camera.CFrame * (home + shift))
			return Motion.sleeve(hand, wrist, elbow, target)
		end
		leftFrame = forearm("Left", leftPose)
		rightFrame = forearm("Right", CFrame.identity)
	end
	for i, offset in mapped do
		local group = groups[i]
		local cf
		if leftFrame and built.sleeves[i] then
			cf = root * (if built.sleeves[i] == "Left" then leftFrame else rightFrame) * offset
		elseif built.yard and group == "Pump" and built.parts[i]:GetAttribute("HeroArm") then
			cf = root * leftPose * offset
		elseif group == "Mag" then
			cf = root * magScaled * offset
		elseif group == "Pump" then
			-- A pump-action support hand rides the pump and also reaches during reloads.
			local isHand = looks ~= nil and ARM_LOOKS[looks[i]] == true
			cf = if isHand then root * leftScaled * pumpScaled * offset else root * pumpScaled * offset
		elseif group == "LeftArm" then
			cf = root * leftScaled * offset
		elseif group == "Bolt" then
			cf = root * boltScaled * offset
		elseif group == "Charge" then
			cf = root * chargeScaled * offset
		elseif group == "Trigger" then
			cf = root * triggerOffset * offset
		else
			cf = root * offset
		end
		cframes[i] = cf
	end
	Workspace:BulkMoveTo(built.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

	-- Skinned arms: the right hand stays on the grip; the support hand follows the weapon's
	-- left-hand point plus the reload/pump offsets, fingers follow the trigger and the mag.
	local skinned = built.skinned
	if skinned then
		local leftChain = if built.leftGroup == "Pump" then leftArmOffset * pumpOffset else leftArmOffset
		skinned:setLeftPose(perWeapon.LeftHandPose or "Handguard")
		skinned:update(leftChain, self._triggerPull, magReach, clipBones, clipWeight, clipName, dt)
	end
	if built.fingers then
		YardMeshes.animate(built, dt, {
			draw = draw,
			inspect = inspect,
			gesture = self._abilityTime / ANIM.Ability.Duration,
			reach = magReach,
			pull = self._triggerPull,
			pose = perWeapon.LeftHandPose or "Handguard",
			bones = clipBones,
			weight = clipWeight,
		})
	end
	if Workspace:GetAttribute("DL_ViewmodelDebug") then
		ViewmodelDebug.update(self, camera, dt)
	end

	-- Energy indicators and ammo counter.
	self._heat = approach(self._heat, 0, ANIM.Energy.CoolRate, dt)
	ViewmodelLooks.updateEnergy(
		built,
		self._heat,
		info.ammo,
		info.magSize or weapon.MagSize,
		info.reloadProgress ~= nil
	)
end

function Viewmodel:destroy()
	for _, connection in self._connections do
		local isSignal = typeof(connection) == "RBXScriptConnection"
		if isSignal or (type(connection) == "table" and type(connection.Disconnect) == "function") then
			connection:Disconnect()
		end
	end
	table.clear(self._connections)
	if self._built then
		self._built.model:Destroy()
		self._built = nil
	end
end

return Viewmodel
