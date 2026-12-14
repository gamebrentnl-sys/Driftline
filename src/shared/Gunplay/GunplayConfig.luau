--[[
	GunplayConfig

	Every gunplay tuning number lives here: weapons, recoil patterns, spread, ADS,
	damage, shields, hit feedback, lag compensation and the firing range. Change a
	value, save, stop and press Play again. Both the client and the server read
	this file, so the server always validates against the same numbers.

	Units
	  Apex measures in "hammer units" (hu, Source engine). The movement prototype
	  maps Apex sprint speed 260 hu/s to 20 studs/s, so 1 hu = 20/260 studs. We use
	  the same scale for bullets, so the ratio of bullet speed to player speed (what
	  decides how much you lead a target) matches Apex exactly. A Roblox character
	  (~5.5 studs tall) is then about as tall as an Apex legend (~72 hu).
	  1 m = 39.37 hu = about 3 studs.

	Angles are in degrees.

	Reference numbers (Apex, Dec 2026; sources in the PR description):
	  R-301 rifle: 15 body, 810 RPM, 29,000 hu/s, ADS move x0.5, tac 2.4 s / empty 3.2 s
	  R-99 SMG: 12-13 body, 1080 RPM, 19,000 hu/s, gravity x1.2, ADS move x0.825
	  Peacekeeper: 9 pellets x 11, 20,000 hu/s, ADS move x0.9, choke tightens on ADS
	  TTK (body only): rifle ~0.5 s vs 100 HP, ~1.1 s vs 200 HP
	Our weapons are original. They copy the roles and the feel, not the guns.
]]

local HU = 20 / 260 -- studs per hammer unit
local METER = 39.37 * HU -- studs per meter

local GunplayConfig = {}

GunplayConfig.Units = {
	HammerUnit = HU,
	Meter = METER,
}

-- ─── Projectiles ────────────────────────────────────────────────────────────
-- Bullets are real projectiles with travel time and drop (like Apex), simulated
-- in small raycast steps. Gravity = base x the weapon's GravityScale.
-- Apex's base world gravity is about 750 hu/s² (approximate, Source default).
GunplayConfig.ProjectileGravity = 750 * HU -- studs/s²
GunplayConfig.ProjectileMaxLifetime = 1.6 -- seconds before a bullet is removed
GunplayConfig.TracerLength = 9 -- studs, visual only
GunplayConfig.TracerWidth = 0.07
GunplayConfig.TracerEveryNthShot = 1 -- 1 = every bullet draws a tracer

-- Muzzle flash, impacts and casings (src/client/Gunplay/WeaponEffects.luau).
-- Weapons can set FlashColor and FlashScale; otherwise these defaults are used.
GunplayConfig.Effects = {
	DefaultFlashColor = Color3.fromRGB(110, 190, 255), -- energy blue, also tracers
	FlashScale = 1,
	FlashTime = 0.05, -- seconds on screen
	FlashPetals = 4,
	FlashSparks = 6,
	FlashSmoke = 2,
	FlashLightRange = 14,
	FlashLightBrightness = 4,
	ImpactColor = Color3.fromRGB(255, 190, 110),
	CharacterImpactColor = Color3.fromRGB(255, 90, 70),
	ImpactSparks = 10,
	ImpactDust = 3,
	ScorchLifetime = 12,
	MaxScorches = 60,
	CasingColor = Color3.fromRGB(214, 162, 70),
	ShellColor = Color3.fromRGB(200, 45, 40),
	CasingLifetime = 1.6,
	MaxCasings = 30,
	-- Shield hits (shooter's screen): a flash on the body in the shield tier's
	-- color and colored sparks; a bigger burst when the shield breaks.
	ShieldFlashTime = 0.12, -- seconds the target glows per hit
	ShieldFlashFill = 0.55, -- Highlight fill transparency at the start of the glow
	ShieldHitSparks = 8,
	ShieldBreakShards = 28,
	ShieldBreakTime = 0.35,
}

-- ─── Aiming down sights ─────────────────────────────────────────────────────
GunplayConfig.AdsToggle = false -- true = click right mouse to toggle ADS, false = hold
-- 1.0 keeps the same "feel" between hipfire and ADS: sensitivity is scaled by
-- the zoom so the crosshair moves over the same part of the screen per inch of
-- mouse (Apex's default "per optic" behaviour). Raise to make ADS faster.
GunplayConfig.AdsSensitivityScale = 1.0

-- ─── Spread ─────────────────────────────────────────────────────────────────
-- Weapon spread values are the full cone width in degrees, like Apex's
-- "spread" numbers. A value of 6 means bullets land within a 6° wide circle.
GunplayConfig.SpreadBlendSpeed = 9 -- how fast spread follows your stance (per second)
GunplayConfig.AirborneGraceTime = 0.12 -- small hops don't count as airborne

-- ─── Health and shields ─────────────────────────────────────────────────────
GunplayConfig.MaxHealth = 100
-- Shield tiers like Apex body shields: damage hits the shield first, extra damage
-- from the shot that breaks it carries over into health.
GunplayConfig.ShieldTiers = {
	[0] = { Name = "None", Capacity = 0, Color = Color3.fromRGB(255, 70, 70) },
	[1] = { Name = "White", Capacity = 50, Color = Color3.fromRGB(235, 235, 235) },
	[2] = { Name = "Blue", Capacity = 75, Color = Color3.fromRGB(45, 155, 255) },
	[3] = { Name = "Purple", Capacity = 100, Color = Color3.fromRGB(175, 85, 255) },
	[4] = { Name = "Gold", Capacity = 100, Color = Color3.fromRGB(255, 205, 50) },
	[5] = { Name = "Red", Capacity = 125, Color = Color3.fromRGB(255, 55, 55) },
}
GunplayConfig.PlayerStartShieldTier = 3 -- players spawn with a purple shield for testing
GunplayConfig.HealthDamageColor = Color3.fromRGB(255, 70, 70) -- damage numbers when the hit reaches health

-- ─── Hit zones ──────────────────────────────────────────────────────────────
-- Invisible hitbox parts are welded to each character's limbs, slightly larger
-- than the visible body (Apex hitboxes are a little generous).
GunplayConfig.HitboxPadding = 0.15 -- extra size as a fraction (0.15 = 15% bigger)
GunplayConfig.ZoneByLimb = {
	-- R15
	Head = "Head",
	UpperTorso = "Body",
	LowerTorso = "Body",
	LeftUpperArm = "Body",
	LeftLowerArm = "Body",
	LeftHand = "Body",
	RightUpperArm = "Body",
	RightLowerArm = "Body",
	RightHand = "Body",
	LeftUpperLeg = "Legs",
	LeftLowerLeg = "Legs",
	LeftFoot = "Legs",
	RightUpperLeg = "Legs",
	RightLowerLeg = "Legs",
	RightFoot = "Legs",
	-- R6
	Torso = "Body",
	["Left Arm"] = "Body",
	["Right Arm"] = "Body",
	["Left Leg"] = "Legs",
	["Right Leg"] = "Legs",
}

-- ─── Server hit validation and lag compensation ─────────────────────────────
-- The shooter's client decides what its bullets hit (so what you see is what you
-- hit, "favor the shooter"). The server then checks the claim:
--   1. the shot was really fired (ammo, fire rate, weapon, muzzle near your head)
--   2. the bullet's path at that flight time passes the claimed hit point
--   3. no wall blocks the path
--   4. the target really was there: its hitbox history is rewound to the time
--      the shooter saw it (shooter ping + target ping/2 + interpolation)
GunplayConfig.LagCompensation = {
	HistorySeconds = 1.0, -- how much hitbox history the server keeps
	MaxRewind = 0.45, -- never rewind further than this (seconds); protects the target
	InterpolationDelay = 0.12, -- Roblox shows other players about this far in the past
	ExtraRewindMargin = 0.06,
	HitTolerance = 1.25, -- studs a claimed hit may sit outside the rewound hitbox
	PathTolerance = 4, -- studs the hit may sit off the simulated bullet path
	MuzzleTolerance = 7, -- studs the muzzle may be from the shooter's head (+ speed x ping)
	FireTimeTolerance = 0.25, -- seconds of clock error allowed on fire timestamps
	FireRateTolerance = 1.2, -- server allows bursts up to this x the fire rate
	ShotRecordLifetime = 3, -- seconds the server remembers a shot for late hit reports
}

-- ─── Hit feedback ───────────────────────────────────────────────────────────
GunplayConfig.Feedback = {
	DamageNumbers = true,
	StackDamageNumbers = true, -- Apex-style: hits on the same target add up in one number
	StackWindow = 0.9, -- seconds a stacked number stays open for more hits
	DamageNumberLifetime = 1.1,
	HitmarkerTime = 0.14,
	HeadshotColor = Color3.fromRGB(255, 220, 60),
	KillColor = Color3.fromRGB(255, 60, 60),
	-- Hit, shield-break and kill sounds now come from the audio system
	-- (src/client/Audio/CombatAudio.luau, SoundLibrary "Hit.*" cues). These
	-- legacy hooks stay "" so nothing plays twice.
	HitSound = "",
	HeadshotSoundPitch = 1.45,
	ShieldBreakSound = "",
	ShieldBreakSoundPitch = 0.6,
	FireSound = "", -- per-weapon FireSound overrides this
}

-- ─── Viewmodel ──────────────────────────────────────────────────────────────
GunplayConfig.Viewmodel = {
	HipOffset = Vector3.new(0.95, -0.40, -1.10), -- gun position relative to the camera (studs), for Fov.Reference (retuned in H3: tools/blender/viewmodel_framing.py)
	HipRotation = Vector3.new(1, 3, -3), -- pitch, yaw, roll (degrees): muzzle turned a bit toward the center
	AdsDistance = 1.35, -- how far in front of the eye the sight sits when aiming
	SprintOffset = Vector3.new(0.35, -0.35, 0.15),
	SprintRotation = Vector3.new(-12, 35, 18), -- pitch, yaw, roll while sprinting
	BobAdsScale = 0.12, -- step bob left while aiming (the rest of the motion is in Animation)
	KickSpring = { Frequency = 16, Damping = 0.65 }, -- visual kick spring
	LowerOffset = Vector3.new(0, -1.4, 0.4), -- while drawing or mantling

	-- Colors and materials for imported (Blender) viewmodels, by the <Look> part
	-- of each mesh name. Color "Body"/"Accent"/"Glow" use the weapon's colors.
	-- Parts that came with baked textures (a SurfaceAppearance) ignore these.
	-- Glove/Sleeve/Armor are the fallback when the hero has no colors of its own.
	Looks = {
		Body = { Color = "Body", Material = "SmoothPlastic", Reflectance = 0.05 },
		Dark = { Color = Color3.fromRGB(24, 26, 31), Material = "Metal" },
		Accent = { Color = "Accent", Material = "SmoothPlastic" },
		Glow = { Color = "Glow", Material = "Neon" },
		Rubber = { Color = Color3.fromRGB(20, 21, 24), Material = "Rubber" },
		Polymer = { Color = Color3.fromRGB(30, 32, 36), Material = "SmoothPlastic" },
		Metal = { Color = Color3.fromRGB(120, 124, 130), Material = "Metal" },
		Glove = { Color = Color3.fromRGB(44, 47, 54), Material = "Fabric" },
		Sleeve = { Color = Color3.fromRGB(28, 38, 62), Material = "Fabric" },
		Armor = { Color = Color3.fromRGB(52, 58, 70), Material = "SmoothPlastic" },
		Brass = { Color = Color3.fromRGB(214, 162, 70), Material = "Metal" },
		Glass = { Color = Color3.fromRGB(150, 210, 235), Material = "Glass", Transparency = 0.75 },
	},
	DefaultGlowColor = Color3.fromRGB(90, 200, 255), -- energy coils and sights

	-- Viewmodel field of view emulation (spec 10, section 5.1). The viewmodel is drawn
	-- at the world FOV, so it is scaled by tan(world / 2) / tan(Reference / 2) about
	-- Pivot (design space, the middle of gun + arms) to look like Reference.
	-- HipOffset below is authored for Reference. TrackKick: also follow the sprint/slide
	-- FOV kick (costs a rescale per frame during kicks; off = base FOV setting only).
	Fov = {
		Reference = 70, -- vertical degrees
		Compensate = true,
		RescaleStep = 0.01,
		Pivot = Vector3.new(0, -0.25, -0.9),
		TrackKick = false,
	},

	-- Skinned arms (spec 10, section 6.4). Shoulders, elbows and wrists come from the
	-- Marker_<Side>Shoulder/Elbow/Wrist cubes inside the arms FBX; Pole is only used
	-- when the bind arm is straight (bend direction, design space).
	-- Clips (ClipPlayer data, src/shared/Gunplay/Clips): Enabled = false falls back to the
	-- procedural reload/inspect/equip. ClipBlend: seconds to fade the clip's arm bones in and
	-- out over the IK pose. InterruptBlend: seconds to cross-fade the gun and arm when an
	-- action is cut short or replaced (reload cancelled, inspect broken off).
	Ik = {
		ClipBlend = 0.08,
		InterruptBlend = 0.14,
		ClipsEnabled = true,
		-- Hand pose and clip rotations are re-expressed in each imported bone's own frame using the
		-- rig's rest frames (Shared.Characters.ArmRest). FingerAutoAxis is the estimate used for a
		-- rig without that data: finger frames derived from the bone positions.
		FingerAutoAxis = true,
		PoleRight = Vector3.new(0.6, -1, 0.3),
		PoleLeft = Vector3.new(-0.6, -1, 0.2),
	},

	-- Per-weapon hip pose tweaks (optional): { HipOffset = Vector3, HipRotation = Vector3,
	-- LeftHandPose = "Handguard" | "Narrow" | "Vertical" | "Pump" } (HandPoses names).
	PerWeapon = {
		Kestrel = { LeftHandPose = "Handguard" },
		Wisp = { LeftHandPose = "Narrow" },
		Breaker = { LeftHandPose = "Pump" },
	},

	-- Procedural animation layers (src/client/Gunplay/Viewmodel.luau). All of it is
	-- visual only. Springs are exact (same motion at any frame rate).
	Animation = {
		AdsMotionScale = 0.15, -- how much of the sway/bob/inertia is left while aiming
		PoseRate = 9, -- how fast stance poses blend in/out (1/s)
		-- Camera-turn inertia: the gun lags behind fast turns and springs back.
		Sway = { Frequency = 4.2, Damping = 0.72, Gain = 2.5, Max = 0.09, Position = 0.35, Roll = 0.9 },
		-- Body acceleration inertia: start/stop, strafe, jump and landing jolts.
		Inertia = {
			Frequency = 3.6,
			Damping = 0.62,
			Gain = 0.03, -- push (studs/s) per stud/s of velocity change
			LandGain = 0.03, -- the same for the frame you land
			MaxImpulse = 1.6,
			PitchFromVertical = 60, -- pitch impulse (degrees/s) per stud/s of vertical push
			RollFromLateral = 45,
		},
		StrafeRoll = 3.5, -- degrees at full strafe speed
		StrafeRate = 7,
		Bob = {
			Amount = 0.022,
			Stride = 7, -- studs walked per bob cycle (two steps)
			SprintStride = 9,
			SprintScale = 1.7,
			Pitch = 0.35,
			Yaw = 0.5,
			Roll = 0.8,
		},
		Breath = { Period = 4.2, Amount = 0.006, Pitch = 0.25, Roll = 0.15 },
		SlidePose = { Offset = Vector3.new(-0.12, -0.06, 0.08), Rotation = Vector3.new(3, 6, -16) },
		CrouchPose = { Offset = Vector3.new(-0.04, -0.03, 0.02), Rotation = Vector3.new(0, 2, -4) },
		AirPose = { Offset = Vector3.new(0, 0.03, 0.03), Rotation = Vector3.new(3, 0, 0) },
		ActionSpring = { Frequency = 5, Damping = 0.5 },
		EquipOvershoot = 1.4,
		EquipSettle = -28, -- degrees/s pitch impulse when a weapon comes up
		MagSeatKnock = 0.9, -- studs/s upward knock when the new mag seats
		Flinch = 1.6, -- damage flinch strength
		Reload = { Roll = 26, EmptyRoll = 32, ChargeTravel = 0.12 },
		BoltTravel = 0.11,
		TriggerAngle = 14,
		Ability = {
			Duration = 0.45,
			Offset = Vector3.new(0.05, -0.25, 0.1),
			Rotation = Vector3.new(-12, -6, 14),
		},
		-- Inspect: { time 0..1, offset, rotation (degrees) }
		InspectTrack = {
			{ 0, Vector3.zero, Vector3.zero },
			{ 0.16, Vector3.new(-0.35, 0.12, 0.15), Vector3.new(8, -48, 32) },
			{ 0.4, Vector3.new(-0.38, 0.14, 0.12), Vector3.new(10, -52, 36) },
			{ 0.55, Vector3.new(-0.2, 0.1, 0.05), Vector3.new(6, 30, -28) },
			{ 0.68, Vector3.new(-0.2, 0.08, 0.05), Vector3.new(4, 34, -30) },
			{ 0.8, Vector3.new(-0.1, 0.0, 0.0), Vector3.new(-14, 8, -8) },
			{ 1, Vector3.zero, Vector3.zero },
		},
		Energy = {
			HeatPerShot = 0.045, -- scaled by fire rate; full heat after a long burst
			CoolRate = 1.6,
			HotColor = Color3.fromRGB(215, 245, 255),
			ReloadDim = 0.45,
			LowAmmoFraction = 0.25,
			LowColor = Color3.fromRGB(255, 176, 40),
			CounterColor = Color3.fromRGB(110, 225, 255),
			CounterSize = Vector2.new(0.16, 0.07),
		},
	},
}

-- ─── Weapons ────────────────────────────────────────────────────────────────
--[[
	Fields
	  Damage            per bullet/pellet to the body
	  HeadMultiplier    head damage = Damage x this (rounded down)
	  LegMultiplier
	  HeadshotMaxDistance  beyond this (studs) a head hit counts as a body hit
	  RPM               rounds per minute
	  FireModes         list: "Auto", "Single" (B toggles)
	  MagSize
	  TacticalReload    seconds, mag not empty (faster, like Apex)
	  EmptyReload       seconds, mag empty
	  ReloadAmmoAt      fraction of the reload when the ammo is actually added
	  DrawTime          seconds to pull the weapon out
	  RaiseTime         sprint-to-fire delay: time from pressing fire while sprinting
	  AdsInTime / AdsOutTime
	  AdsZoom           1 = no zoom; 1.25 = 25% magnified iron sights
	  AdsMoveSpeed      movement speed multiplier while aiming (Apex: rifles 0.5)
	  ProjectileSpeed   studs/s
	  GravityScale      x ProjectileGravity
	  Pellets           bullets per shot
	  HipSpread         { Stand, Walk, Sprint, Crouch, Air } full cone width in degrees
	  AdsSpread         { Stand, Crouch, Air }
	  SpreadKick        extra hipfire spread per shot (bloom), decays at SpreadRecovery/s
	  Recoil            pattern: per-shot { pitch up, yaw right } in degrees. Fixed, so
	                    it can be learned; after the last entry it loops LoopFrom..end.
	  RecoilScale       multiplies the whole pattern
	  RecoilAdsScale    ADS recoil multiplier (Apex: about the same as hip)
	  RecoilRandom      { pitch, yaw } random extra per shot, small so patterns stay learnable
	  RecoilRecovery    degrees/s the aim drifts back after you stop firing. 0 = Apex-style
	                    (you pull down yourself; the view does not return)
	  ViewKick          visual-only kick on the gun model
]]
GunplayConfig.Weapons = {}

-- Kestrel: assault rifle. Accurate mid-range workhorse, rises then wobbles.
GunplayConfig.Weapons.Kestrel = {
	DisplayName = "KESTREL AR",
	AmmoType = "Light", -- reserve ammo type (shared/Loot/ItemCatalog.Ammo)
	Slot = 1,
	Damage = 14,
	HeadMultiplier = 1.5,
	LegMultiplier = 0.8,
	HeadshotMaxDistance = 300 * METER,
	RPM = 780,
	FireModes = { "Auto", "Single" },
	MagSize = 25,
	TacticalReload = 2.3,
	EmptyReload = 3.0,
	ReloadAmmoAt = 0.72,
	DrawTime = 0.6,
	RaiseTime = 0.3,
	AdsInTime = 0.26,
	AdsOutTime = 0.22,
	AdsZoom = 1.25,
	AdsMoveSpeed = 0.5,
	ProjectileSpeed = 28000 * HU,
	GravityScale = 1.0,
	Pellets = 1,
	HipSpread = { Stand = 6.0, Walk = 8.0, Sprint = 9.5, Crouch = 4.5, Air = 9.5 },
	AdsSpread = { Stand = 0, Crouch = 0, Air = 5.5 },
	SpreadKick = 0.35,
	SpreadKickMax = 2.5,
	SpreadRecovery = 6,
	Recoil = {
		-- Opening kick: mostly up, nudging right.
		{ 0.55, 0.05 },
		{ 0.5, 0.08 },
		{ 0.48, 0.1 },
		{ 0.45, 0.1 },
		{ 0.42, 0.07 },
		{ 0.38, 0.03 },
		-- Mid mag: rises less, drifts left.
		{ 0.32, -0.1 },
		{ 0.3, -0.14 },
		{ 0.29, -0.17 },
		{ 0.28, -0.17 },
		{ 0.27, -0.13 },
		{ 0.26, -0.08 },
		{ 0.25, -0.03 },
		{ 0.24, 0.02 },
		-- Late mag: gentle climb with a slow right-left weave.
		{ 0.22, 0.1 },
		{ 0.21, 0.14 },
		{ 0.2, 0.14 },
		{ 0.2, 0.08 },
		{ 0.2, 0 },
		{ 0.2, -0.08 },
		{ 0.2, -0.14 },
		{ 0.2, -0.14 },
		{ 0.2, -0.08 },
		{ 0.2, 0 },
		{ 0.2, 0.08 },
	},
	RecoilLoopFrom = 15,
	RecoilScale = 1.0,
	RecoilAdsScale = 1.0,
	RecoilRandom = { 0.03, 0.04 },
	RecoilRecovery = 0,
	RecoilRecoveryDelay = 0.2,
	ViewKick = { Back = 0.12, Pitch = 2.2, Roll = 1.2 },
	Color = Color3.fromRGB(34, 62, 120), -- deep blue (flat fallback; baked textures win)
	AccentColor = Color3.fromRGB(240, 190, 40), -- signal yellow
	FlashColor = Color3.fromRGB(110, 190, 255),
	FireSound = "",
}

-- Wisp: SMG. Very fast fire rate, strong early kick to the left, falls off at range.
GunplayConfig.Weapons.Wisp = {
	DisplayName = "WISP SMG",
	AmmoType = "Light", -- reserve ammo type (shared/Loot/ItemCatalog.Ammo)
	Slot = 2,
	Damage = 11,
	HeadMultiplier = 1.25,
	LegMultiplier = 0.85,
	HeadshotMaxDistance = 1500 * HU,
	RPM = 1000,
	FireModes = { "Auto" },
	MagSize = 22,
	TacticalReload = 1.8,
	EmptyReload = 2.4,
	ReloadAmmoAt = 0.7,
	DrawTime = 0.35,
	RaiseTime = 0.22,
	AdsInTime = 0.22,
	AdsOutTime = 0.2,
	AdsZoom = 1.2,
	AdsMoveSpeed = 0.825,
	ProjectileSpeed = 18500 * HU,
	GravityScale = 1.2,
	Pellets = 1,
	HipSpread = { Stand = 2.5, Walk = 3.5, Sprint = 5.0, Crouch = 2.0, Air = 7.0 },
	AdsSpread = { Stand = 0.35, Crouch = 0.25, Air = 5.0 },
	SpreadKick = 0.12,
	SpreadKickMax = 1.2,
	SpreadRecovery = 7,
	Recoil = {
		-- Hard opening pull up and to the left.
		{ 0.4, -0.1 },
		{ 0.38, -0.12 },
		{ 0.36, -0.14 },
		{ 0.34, -0.12 },
		{ 0.3, -0.08 },
		-- Then a tight zig-zag that keeps climbing a little.
		{ 0.24, 0.06 },
		{ 0.22, 0.1 },
		{ 0.22, 0.12 },
		{ 0.2, 0.08 },
		{ 0.2, 0.02 },
		{ 0.2, -0.04 },
		{ 0.2, -0.08 },
		{ 0.2, -0.06 },
		{ 0.19, 0 },
		{ 0.19, 0.06 },
		{ 0.19, 0.1 },
		{ 0.19, 0.08 },
		{ 0.19, 0.02 },
		{ 0.19, -0.04 },
		{ 0.19, -0.08 },
		{ 0.19, -0.06 },
		{ 0.19, 0 },
	},
	RecoilLoopFrom = 6,
	RecoilScale = 1.0,
	RecoilAdsScale = 1.0,
	RecoilRandom = { 0.03, 0.05 },
	RecoilRecovery = 0,
	RecoilRecoveryDelay = 0.2,
	ViewKick = { Back = 0.08, Pitch = 1.4, Roll = 1.6 },
	Color = Color3.fromRGB(55, 60, 66),
	AccentColor = Color3.fromRGB(60, 200, 255),
	FlashColor = Color3.fromRGB(150, 220, 255),
	FlashScale = 0.8,
	FireSound = "",
}

-- Breaker: pump shotgun. Fixed pellet pattern (two in the middle, a ring of six),
-- tightens while you aim ("choke"). Big single kick that settles back.
GunplayConfig.Weapons.Breaker = {
	DisplayName = "BREAKER SG",
	AmmoType = "Shell", -- reserve ammo type (shared/Loot/ItemCatalog.Ammo)
	Slot = 3,
	Damage = 11, -- per pellet
	HeadMultiplier = 1.25,
	LegMultiplier = 1.0,
	HeadshotMaxDistance = 100 * METER,
	RPM = 52, -- includes the pump
	FireModes = { "Single" },
	MagSize = 6,
	TacticalReload = 2.4,
	EmptyReload = 3.2,
	ReloadAmmoAt = 0.75,
	DrawTime = 0.8,
	RaiseTime = 0.3,
	AdsInTime = 0.22,
	AdsOutTime = 0.2,
	AdsZoom = 1.15,
	AdsMoveSpeed = 0.9,
	ProjectileSpeed = 20000 * HU,
	GravityScale = 1.0,
	Pellets = 8,
	-- Pattern positions, 1 = PatternRadius. Fixed every shot, like Apex shotguns.
	PelletPattern = {
		Vector2.new(-0.14, 0),
		Vector2.new(0.14, 0),
		Vector2.new(0, 1),
		Vector2.new(0.87, 0.5),
		Vector2.new(0.87, -0.5),
		Vector2.new(0, -1),
		Vector2.new(-0.87, -0.5),
		Vector2.new(-0.87, 0.5),
	},
	PatternRadius = 2.6, -- degrees from the center at hipfire
	ChokeRadius = 1.4, -- degrees after aiming for ChokeTime
	ChokeTime = 0.6,
	PelletJitter = 0.12, -- degrees of random wiggle per pellet
	-- The pattern moves with your stance spread too (center offset):
	HipSpread = { Stand = 1.0, Walk = 1.6, Sprint = 2.4, Crouch = 0.8, Air = 3.5 },
	AdsSpread = { Stand = 0, Crouch = 0, Air = 2.5 },
	SpreadKick = 0,
	SpreadKickMax = 0,
	SpreadRecovery = 6,
	Recoil = { { 2.4, 0.25 } },
	RecoilLoopFrom = 1,
	RecoilScale = 1.0,
	RecoilAdsScale = 0.9,
	RecoilRandom = { 0.2, 0.35 },
	RecoilRecovery = 9, -- a big pump kick settles back on its own
	RecoilRecoveryDelay = 0.12,
	ViewKick = { Back = 0.35, Pitch = 9, Roll = 3 },
	Color = Color3.fromRGB(92, 70, 52),
	AccentColor = Color3.fromRGB(255, 205, 60),
	FlashColor = Color3.fromRGB(255, 180, 90),
	FlashScale = 1.4,
	FireSound = "",
}

-- Weapons in loadout order (keys 1, 2, 3).
GunplayConfig.Loadout = { "Kestrel", "Wisp", "Breaker" }
-- Outside a live match (lobby, training range, Studio debug) reserve ammo is endless
-- and the player holds the whole Loadout. In a match the loot inventory decides both.
GunplayConfig.InfiniteReserveOutsideMatch = true

-- ─── Debugging ─────────────────────────────────────────────────────────────
GunplayConfig.Debug = {
	LogRejectedHits = true, -- the server prints why it refused a hit (Output window)
	ShowHitboxes = false, -- draw the invisible hitboxes (red = head, yellow = body, blue = legs)
}

-- ─── Firing range ───────────────────────────────────────────────────────────
-- Built behind the spawn (turn around when you spawn). Dummies get the shield
-- tier written next to them and refill 3 seconds after the last hit.
GunplayConfig.Range = {
	Enabled = true,
	Origin = Vector3.new(0, 0, -40), -- start of the range, it runs toward -Z (the map-slice pad sits just in front)
	DummyDistancesMeters = { 10, 25, 50, 75, 100 },
	DummyShieldTiers = { 0, 1, 2, 3, 5 },
	StrafeDummyDistanceMeters = 30, -- a dummy that strafes left and right to practice leading
	StrafeDummySpeed = 20, -- studs/s, Apex sprint speed
	StrafeWidth = 30,
	-- Extra moving targets: distance (m), speed (studs/s), lane width (studs), shield tier.
	-- Walk speed is about 12 studs/s, sprint 20.
	MovingDummies = {
		{ Meters = 15, Speed = 12, Width = 18, Tier = 1 },
		{ Meters = 60, Speed = 20, Width = 36, Tier = 2 },
	},
	DummyRegenDelay = 3,
	DummyRespawnTime = 2,

	-- Dummies inside the Coil Station interior (vertical slice), in the hall's
	-- local space (origin = hall floor center, -Z = front door). Kept clear of
	-- the coils, crates, walk lane and consoles; Tier 5 stands on the catwalk.
	CoilStationDummies = {
		{ Position = Vector3.new(10, 0, -32), Tier = 0 },
		{ Position = Vector3.new(-20, 0, -8), Tier = 1 },
		{ Position = Vector3.new(18, 0, -6), Tier = 2 },
		{ Position = Vector3.new(-18, 0, 28), Tier = 3 },
		{ Position = Vector3.new(28.5, 10, 0), Tier = 5 },
	},
	CoilStationStrafer = { Position = Vector3.new(0, 0, 31), Speed = 20, Width = 14, Tier = 3 },
}

return GunplayConfig
