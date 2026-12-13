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
-- Steepest slope you can stand on. Source/Apex use a surface normal of 0.7,
-- which is about 45.6°. Steeper than this you slide off instead of walking.
MovementConfig.MaxWalkableSlope = 45.6
-- Roblox's Humanoid loses horizontal speed on slopes; this makes up for it so
-- you move at the same horizontal speed uphill and downhill, as in Apex.
MovementConfig.SlopeSpeedCompensation = true
MovementConfig.CoyoteTime = 0.2 -- seconds you can still jump after running off an edge (Apex: 0.2)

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
-- Numbers are scaled from Apex's own slide values (in Source "hammer units"):
-- sprint 260 hu/s = our 20 studs/s, so 1 hu/s = 0.077 studs/s.
--   slide starts above 200 hu/s  -> 15.4 studs/s
--   slide boost      +150 hu/s   -> +11.5 studs/s, every 2 s at most
--   boost cap         400 hu/s   -> 30.8 studs/s
-- Friction is Source-style: part constant, part proportional to speed. That
-- gives a natural top speed on each slope instead of a hard wall: shallow
-- slopes hold your speed, steeper slopes keep accelerating you for longer.
MovementConfig.SlideMinStartSpeed = 15.4
MovementConfig.SlideStartBoost = 11.5 -- one-time speed bonus when the slide starts
MovementConfig.SlideBoostMaxSpeed = 30.8 -- boost never pushes you above this
MovementConfig.SlideBoostCooldown = 2 -- seconds before another slide gets the boost
MovementConfig.SlideFrictionConstant = 3 -- studs/s² always lost
MovementConfig.SlideFrictionPerSpeed = 0.5 -- extra studs/s² lost per stud/s of speed
MovementConfig.SlideEarlyFrictionScale = 0.5 -- friction multiplier at the start of a slide
MovementConfig.SlideEarlyFrictionTime = 0.35 -- seconds the reduced friction lasts
MovementConfig.SlideEndSpeed = 9 -- slide ends (becomes crouch) below this speed
-- Gravity used for slope acceleration while sliding (studs/s²). Kept separate from
-- world gravity: Apex's gravity scaled to our units is ~58, world gravity (125)
-- made downhill slides hit top speed far too fast. 80 sits between the two so
-- 10° slopes hold your speed, 15° builds it over a few seconds, 20°+ is fast.
MovementConfig.SlideSlopeGravity = 80
MovementConfig.SlideSlopeGravityScale = 1 -- multiplier on top, for quick tuning
MovementConfig.SlideMaxSpeed = 42 -- hard cap (about 550 hu/s)
MovementConfig.SlideSteerRate = 1.4 -- radians/s you can steer while sliding
MovementConfig.SlideBrake = 10 -- extra studs/s² when holding against the slide direction
MovementConfig.SlideSlopeMinAngle = 2 -- degrees; flatter than this counts as flat ground
MovementConfig.SlideAirGraceTime = 0.2 -- seconds you can leave the ground (bumps, crests) and stay sliding
MovementConfig.SlideSnapDistance = 2.5 -- studs below your feet a slide still "sees" the ground
MovementConfig.SlideSnapPull = 10 -- studs/s extra downward pull to stay on the slope over crests
-- Landing while holding crouch starts a slide when you are fast enough, or when
-- you fall hard while moving (Apex: >90 hu/s sideways and >200 hu/s down).
MovementConfig.SlideLandMinSpeed = 7
MovementConfig.SlideLandMinFallSpeed = 15.4

-- ─── Air ────────────────────────────────────────────────────────────────────
-- Air control uses Source-style "air strafing": you can bend your path, but you
-- cannot gain speed above sprint speed by strafing. Jumping keeps your speed,
-- so a slide-jump carries the slide's momentum. Apex values: air speed 60 hu/s,
-- air acceleration 500 hu/s², no air friction.
MovementConfig.AirWishSpeed = 4.6 -- 60 hu/s
MovementConfig.AirAcceleration = 8.3 -- x AirWishSpeed = 38 studs/s² (500 hu/s²)
MovementConfig.AirSoftSpeedCap = 20 -- strafing cannot raise speed beyond this (or your entry speed)
MovementConfig.AirDrag = 0 -- Apex has no air friction
MovementConfig.MaxHorizontalSpeed = 80 -- absolute safety cap

-- ─── Mantle / wall climb ────────────────────────────────────────────────────
MovementConfig.MantleCheckDistance = 2.6 -- studs in front of your root to look for a wall
MovementConfig.MantleReach = 4.2 -- a ledge this far above your feet gets vaulted immediately
MovementConfig.WallClimbMaxHeight = 21 -- max ledge height above the ground you jumped from (about 6 m)
MovementConfig.WallClimbSpeed = 19 -- studs/s upward while climbing
MovementConfig.WallClimbMaxTime = 1.3 -- seconds before you give up and fall
MovementConfig.WallClimbSpeedFade = 0.45 -- climb speed drops by this share toward the end
MovementConfig.WallClimbMaxFallSpeed = 25 -- studs/s; falling faster than this, you can only vault, not climb
-- You get ONE wall climb per jump; it resets when you land.
MovementConfig.MantleVaultTime = 0.22 -- seconds for the final pull-up over the ledge
MovementConfig.MantleExitSpeed = 10 -- forward speed after a vault
MovementConfig.MantleMinForwardInput = 0.5 -- must be holding forward to climb

-- ─── Movement tech ──────────────────────────────────────────────────────────
-- Apex doesn't publish these numbers; they're tuned to match how the techs feel.

-- Jump fatigue: chaining jumps quickly makes each one a bit lower.
-- Resets after JumpFatigueWindow without jumping, on a wall bounce or mantle,
-- and coyote jumps are always full height (as in Apex).
MovementConfig.JumpFatigueWindow = 1.2 -- seconds between jumps that count as a chain
MovementConfig.JumpFatiguePerJump = 0.12 -- height lost per chained jump (12%)
MovementConfig.JumpFatigueMin = 0.6 -- never lower than 60% of a full jump

-- Wall bounce: in the air, jump just as you touch a wall (without holding
-- forward into it, which climbs instead) to kick off it.
MovementConfig.WallBounceWindow = 0.2 -- seconds after touching the wall that jump still works
MovementConfig.WallBounceCheckDistance = 1.8 -- studs from your root to count as touching
MovementConfig.WallBounceRestitution = 0.45 -- how much of the into-wall speed bounces back
MovementConfig.WallBouncePush = 7 -- extra studs/s away from the wall
MovementConfig.WallBounceJumpScale = 0.95 -- vertical kick as a share of a full jump

-- Lurch: right after a jump, changing your movement input bends your path
-- sharply once (this is what's left of tap-strafing in Apex).
MovementConfig.LurchWindow = 0.2 -- seconds after a jump
MovementConfig.LurchStrength = 0.55 -- 0..1, how far toward the new direction
MovementConfig.LurchSpeedLoss = 0.1 -- share of speed lost by a lurch

-- Superglide: at the end of a mantle, press jump and then crouch almost at the
-- same time to launch forward. Mantle jump: just jump at the end of a mantle.
MovementConfig.SuperglideInputWindow = 0.05 -- max seconds between jump and crouch (~3 frames at 60 FPS)
MovementConfig.SuperglideSpeed = 37 -- studs/s forward (Apex: 10.3 m/s)
MovementConfig.SuperglideHop = 12 -- studs/s upward

-- Fall stun: big drops slow you on landing (Apex: starts at 7.6 m, max 1 s at 20 m).
-- Landing into a slide on a downhill slope avoids it.
MovementConfig.FallStunMinHeight = 27 -- studs
MovementConfig.FallStunMaxHeight = 72 -- studs
MovementConfig.FallStunMaxTime = 1 -- seconds
MovementConfig.FallStunSpeedMultiplier = 0.45 -- move speed while stunned
-- Landing after a zipline/balloon exit: momentum carries and friction sheds it,
-- instead of the hard stop of a normal standing landing.
MovementConfig.RideLandingCarryTime = 1 -- seconds of gentle braking after the landing
MovementConfig.RideLandingDeceleration = 28 -- studs/s² while letting go of the keys in that time
MovementConfig.RideLandingStunSpeedKeep = 0.5 -- a fall stun keeps at least this much speed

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
MovementConfig.ShowDebugHud = true -- allow the developer overlay (hidden until you press F3, see HudConfig.Debug)

return MovementConfig
