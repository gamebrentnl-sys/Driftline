--[[
	MovementConfig

	Every tuning number for the movement prototype lives here, so you can tweak the
	feel without touching the controller code. Change a value, save, and press Play
	in Studio again (Rojo syncs the file for you).

	Units: studs and seconds. 1 stud is about 0.28 m, so 20 studs/s is about 5.7 m/s.
	Reference speeds come from the research doc (Apex walk 3.8 m/s, sprint 5.7 m/s,
	crouch walk 1.75 m/s, ~1 s flat slide, ~6 m wall climb cap).
]]

local MovementConfig = {}

-- ─── World ──────────────────────────────────────────────────────────────────
-- Roblox's default gravity (196.2) feels floaty-fast for this kind of game.
-- The server applies this value to Workspace.Gravity when the game starts.
MovementConfig.Gravity = 125
MovementConfig.JumpHeight = 4.6 -- studs (about 1.3 m)

-- ─── Ground ─────────────────────────────────────────────────────────────────
MovementConfig.WalkSpeed = 13.5
MovementConfig.SprintSpeed = 20
MovementConfig.CrouchSpeed = 6.25
MovementConfig.BackwardSpeedMultiplier = 0.85 -- walking backwards is a little slower

MovementConfig.GroundAcceleration = 110 -- studs/s² while speeding up toward target speed
MovementConfig.GroundDeceleration = 130 -- studs/s² when stopping or turning hard
MovementConfig.GroundOverspeedDeceleration = 45 -- studs/s² when faster than target (after a landing, etc.)

-- Sprint only works while mostly moving forward (like Apex).
MovementConfig.SprintMinForwardInput = 0.5 -- 0..1, how "forward" the input must be
MovementConfig.SprintToggle = false -- true = tap to toggle sprint, false = hold
MovementConfig.CrouchToggle = false -- true = tap to toggle crouch, false = hold

-- ─── Slide ──────────────────────────────────────────────────────────────────
-- Pressing crouch above this speed starts a slide instead of a crouch.
MovementConfig.SlideMinStartSpeed = 17 -- about 85-90% of sprint speed
MovementConfig.SlideStartBoost = 5 -- one-time speed bonus when the slide starts
MovementConfig.SlideBoostMaxSpeed = 27 -- boost never pushes you above this
MovementConfig.SlideBoostCooldown = 2 -- seconds before another slide gets the boost
MovementConfig.SlideLowFrictionTime = 0.55 -- seconds of low friction at the start of a slide
MovementConfig.SlideFrictionStart = 3 -- studs/s² during the low-friction window
MovementConfig.SlideFriction = 16 -- studs/s² afterwards
MovementConfig.SlideEndSpeed = 9 -- slide ends (becomes crouch) below this speed
MovementConfig.SlideSlopeGravityScale = 0.9 -- how much slopes speed you up or slow you down
MovementConfig.SlideMaxSpeed = 62 -- hard cap on slide speed (long downhill slides)
MovementConfig.SlideSteerRate = 1.4 -- radians/s you can steer while sliding
MovementConfig.SlideSlopeMinAngle = 4 -- degrees; flatter than this counts as flat ground

-- ─── Air ────────────────────────────────────────────────────────────────────
-- Air control uses "air strafing": you can bend your path a little, but you
-- cannot gain speed above sprint speed by strafing. Jumping keeps your speed,
-- so a slide-jump carries the slide's momentum.
MovementConfig.AirWishSpeed = 6 -- how much sideways speed one strafe input can aim for
MovementConfig.AirAcceleration = 6 -- multiplier; higher = sharper mid-air turns
MovementConfig.AirSoftSpeedCap = 20 -- strafing cannot raise speed beyond this (or your entry speed)
MovementConfig.AirDrag = 0.06 -- fraction of horizontal speed lost per second in the air
MovementConfig.MaxHorizontalSpeed = 80 -- absolute safety cap

-- ─── Mantle / wall climb ────────────────────────────────────────────────────
MovementConfig.MantleCheckDistance = 2.6 -- studs in front of your root to look for a wall
MovementConfig.MantleReach = 4.2 -- a ledge this far above your feet gets vaulted immediately
MovementConfig.WallClimbMaxHeight = 21 -- max ledge height above the ground you jumped from (about 6 m)
MovementConfig.WallClimbSpeed = 19 -- studs/s upward while climbing
MovementConfig.WallClimbMaxTime = 1.3 -- seconds before you give up and fall
MovementConfig.MantleVaultTime = 0.22 -- seconds for the final pull-up over the ledge
MovementConfig.MantleExitSpeed = 10 -- forward speed after a vault
MovementConfig.MantleMinForwardInput = 0.5 -- must be holding forward to climb

-- ─── Camera ─────────────────────────────────────────────────────────────────
-- Roblox FieldOfView is vertical. 80 vertical is roughly 110 horizontal on 16:9.
MovementConfig.BaseFieldOfView = 80
MovementConfig.SprintFieldOfViewBonus = 6
MovementConfig.SlideFieldOfViewBonus = 10
MovementConfig.FieldOfViewPerExtraSpeed = 0.25 -- extra FOV per stud/s above sprint speed
MovementConfig.MaxFieldOfView = 100
MovementConfig.FieldOfViewSmoothing = 8 -- higher = snappier FOV changes

MovementConfig.CrouchCameraDrop = 1.6 -- studs the camera drops while crouched
MovementConfig.SlideCameraDrop = 2.1 -- studs the camera drops while sliding
MovementConfig.CameraHeightSmoothing = 12

MovementConfig.SlideTiltDegrees = 3.5
MovementConfig.StrafeTiltDegrees = 1.5 -- lean when strafing at sprint speed
MovementConfig.TiltSmoothing = 8

MovementConfig.HeadBobVertical = 0.09 -- studs
MovementConfig.HeadBobHorizontal = 0.06 -- studs
MovementConfig.HeadBobRadiansPerStud = 0.55 -- step rhythm; higher = faster steps
MovementConfig.HeadBobSprintMultiplier = 1.35

MovementConfig.LandingDipPerSpeed = 0.012 -- camera dip per stud/s of fall speed
MovementConfig.LandingDipMax = 0.7
MovementConfig.LandingDipRecovery = 9

-- ─── Debug ──────────────────────────────────────────────────────────────────
MovementConfig.ShowDebugHud = true -- speed and state readout in the top-left corner

return MovementConfig
