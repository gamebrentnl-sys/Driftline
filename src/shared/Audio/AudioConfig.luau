--[[
	AudioConfig

	Every number that shapes Driftline's mix lives here: categories and their
	default volumes, how far sounds carry, how many play at once, occlusion,
	indoor reverb and ducking. Cues themselves are in SoundLibrary.

	Units: distances in studs (movement scale: ~0.33 m per stud), volumes are
	linear gain (1 = unchanged), times in seconds.
]]

local AudioConfig = {}

-- Master switch: false leaves the game silent and creates no audio instances.
AudioConfig.Enabled = true

-- Interaction group shared by our emitters and our listener. Roblox's own
-- default listener (if any) uses the empty group, so it never hears our
-- emitters twice.
AudioConfig.InteractionGroup = "Driftline"

-- ─── Categories (the volume sliders) ────────────────────────────────────────
-- Order is the order the settings menu shows them. Default is the starting
-- slider value (0..1); Mix is a fixed trim the player can't change, used to
-- balance categories against each other.
AudioConfig.Categories = {
	{ id = "Master", label = "Master", default = 0.8, mix = 1 },
	{ id = "Weapons", label = "Weapons", default = 1, mix = 0.9 },
	{ id = "Footsteps", label = "Footsteps", default = 1, mix = 1 },
	{ id = "Combat", label = "Combat feedback", default = 1, mix = 0.8 },
	{ id = "Abilities", label = "Abilities", default = 1, mix = 0.9 },
	{ id = "Characters", label = "Characters", default = 1, mix = 1 },
	{ id = "Environment", label = "Environment", default = 0.8, mix = 0.7 },
	{ id = "Interface", label = "Interface", default = 0.8, mix = 0.8 },
	{ id = "Music", label = "Music", default = 0.6, mix = 0.6 },
	{ id = "Voice", label = "Voice", default = 1, mix = 1 },
}

-- ─── Master bus ─────────────────────────────────────────────────────────────
-- A gentle bus compressor glues the mix; a fast high-ratio stage after it acts
-- as a safety limiter so stacked gunfire never clips.
AudioConfig.MasterCompressor = { Threshold = -14, Ratio = 3, Attack = 0.005, Release = 0.15, MakeupGain = 2 }
AudioConfig.MasterLimiter = { Threshold = -2, Ratio = 30, Attack = 0.0005, Release = 0.06, MakeupGain = 0 }

-- ─── Voice budget ───────────────────────────────────────────────────────────
-- Pooled voices are created once and reused, so playing sounds never creates
-- instances. When the pool is full, the lowest priority (then quietest, then
-- oldest) voice is stolen if the new sound outranks it.
AudioConfig.SpatialVoices = 40
AudioConfig.FlatVoices = 16
-- Sounds whose estimated volume at the listener is below this are skipped.
AudioConfig.AudibleThreshold = 0.01

-- ─── Distance (range profiles) ──────────────────────────────────────────────
-- Volume-over-distance curves for AudioEmitter:SetDistanceAttenuation
-- ({ [studs] = volume }). Roblox interpolates between points.
AudioConfig.Ranges = {
	-- Close gunfire: clear to ~15 studs, still loud mid-range, gone ~300 m.
	Gunfire = { [0] = 1, [15] = 1, [60] = 0.6, [150] = 0.32, [400] = 0.1, [900] = 0 },
	-- Far gunfire layer (the dark "crack + echo"), takes over beyond Distant.Start.
	GunfireFar = { [0] = 0, [100] = 0.2, [200] = 0.55, [500] = 0.4, [1200] = 0.12, [2000] = 0 },
	-- Footsteps: competitive audibility ~30 m (90 studs) like the reference genre.
	Footsteps = { [0] = 1, [6] = 1, [25] = 0.55, [55] = 0.22, [90] = 0.06, [110] = 0 },
	-- Movement foley that is quieter than steps (jump, mantle).
	Foley = { [0] = 1, [5] = 1, [20] = 0.45, [50] = 0.12, [75] = 0 },
	-- Abilities: readable at long range so enemies can react.
	Abilities = { [0] = 1, [15] = 1, [80] = 0.5, [250] = 0.15, [450] = 0 },
	-- Deployable hums and other small looping devices.
	Device = { [0] = 1, [6] = 1, [25] = 0.4, [60] = 0.1, [90] = 0 },
	-- Ambience machines (pumps, turbines).
	Machine = { [0] = 1, [10] = 1, [40] = 0.45, [100] = 0.12, [160] = 0 },
	-- Bullet impacts near you, whizz-bys.
	Impact = { [0] = 1, [8] = 1, [40] = 0.35, [100] = 0.08, [140] = 0 },
}

-- Max distance of each profile (last point), for skipping inaudible sounds.
AudioConfig.RangeMax = {}
for name, curve in AudioConfig.Ranges do
	local maxDistance = 0
	for distance in curve do
		maxDistance = math.max(maxDistance, distance)
	end
	AudioConfig.RangeMax[name] = maxDistance
end

-- Distant gunfire: the far layer only plays for shots beyond Start studs, and
-- the close layer is skipped beyond SkipCloseBeyond.
AudioConfig.Distant = { Start = 140, SkipCloseBeyond = 700 }

-- ─── Occlusion and acoustics ────────────────────────────────────────────────
-- Roblox acoustic simulation (occlusion, diffraction, reverb from geometry)
-- works on AudioEmitters when SoundService.AcousticSimulationEnabled is on.
-- It was announced as a client beta, so it is off by default here and our own
-- cheaper occlusion is used instead. Set UseAcousticSimulation = true to try
-- it (the server sets the SoundService property; our raycast occlusion and
-- indoor reverb then step aside).
AudioConfig.UseAcousticSimulation = false

-- Our occlusion: a ray from the listener to each spatial voice (spread over
-- frames). Blocked voices get a low-pass and a volume drop, like hearing a
-- fight through a wall.
AudioConfig.Occlusion = {
	Enabled = true,
	RaysPerFrame = 6, -- voices checked per frame (round robin)
	BlockedCutoff = 900, -- Hz low-pass when blocked
	OpenCutoff = 20000,
	BlockedVolume = 0.55,
	-- Through two or more walls: darker and quieter.
	DoubleBlockedCutoff = 450,
	DoubleBlockedVolume = 0.3,
	Smoothing = 10, -- per second, how fast the filter follows
}

-- Indoor detection: the camera is indoors inside a DriftlineLightingZone, a
-- DriftlineAudioZone with Indoor=true, or with a roof close above it.
AudioConfig.Indoor = {
	RoofCheckHeight = 40, -- studs up
	RoofRays = 4, -- rays in a small cross; most must hit for "indoors"
	CheckInterval = 0.25,
	BlendTime = 0.6,
}

-- Reverb on the world (3D) bus. Outdoor stays almost dry; indoor adds a
-- short, dense room so gunfire and steps feel enclosed.
AudioConfig.Reverb = {
	Outdoor = {
		DecayTime = 0.6,
		WetLevel = -24,
		DryLevel = 0,
		Density = 0.6,
		Diffusion = 0.7,
		HighCutFrequency = 6000,
	},
	Indoor = {
		DecayTime = 1.1,
		WetLevel = -11,
		DryLevel = 0,
		Density = 1,
		Diffusion = 1,
		HighCutFrequency = 7000,
	},
}

-- ─── Ducking ────────────────────────────────────────────────────────────────
-- Gameplay-critical moments briefly lower ambience and music.
AudioConfig.Ducking = {
	Targets = { Environment = true, Music = true },
	OnLocalFire = { amount = 0.55, hold = 0.25, release = 0.8 },
	OnDamageTaken = { amount = 0.5, hold = 0.4, release = 1.0 },
	OnAbilityUltimate = { amount = 0.6, hold = 1.0, release = 1.5 },
}

-- ─── Footsteps ──────────────────────────────────────────────────────────────
AudioConfig.Footsteps = {
	-- Distance travelled per footstep (studs) by speed band. Faster = longer
	-- stride, so cadence rises less than speed, like real running.
	StrideWalk = 4.2,
	StrideRun = 5.6,
	StrideSprint = 6.6,
	CrouchSpeed = 9, -- below this horizontal speed a grounded character is "crouch walking"
	WalkSpeed = 13,
	SprintSpeed = 18,
	MinSpeed = 2.5, -- no steps below this (standing still makes no noise)
	CrouchVolume = 0.35, -- crouch walking is much quieter (competitive tool)
	WalkVolume = 0.7,
	RunVolume = 0.85,
	SprintVolume = 1,
	LandSoftFall = 6, -- studs of fall for any land sound
	LandHardFall = 18, -- studs of fall for the heavy land
	RemoteUpdateRate = 20, -- Hz, remote characters' step evaluation
	MaxRemoteCharacters = 24, -- nearest characters that get footsteps
	SurfaceRayLength = 6,
}

-- ─── Weapons ────────────────────────────────────────────────────────────────
AudioConfig.Weapons = {
	-- A remote shooter's sounds are capped per shooter and per weapon so a
	-- 1000 RPM SMG doesn't flood the pool: shots closer than this are merged.
	RemoteMinInterval = 0.045,
	-- Tails (outdoor/indoor) play once per burst, not per shot.
	TailMinInterval = 0.12,
	LocalVolume = 1,
	RemoteVolume = 1,
}

-- ─── Ambience ───────────────────────────────────────────────────────────────
AudioConfig.Ambience = {
	CrossfadeTime = 2.5,
	CheckInterval = 0.5,
	BedVolume = 1,
	-- Random one-shots around the listener (creaks, clanks), seconds between.
	SweetenerInterval = { 9, 22 },
	SweetenerDistance = { 25, 70 },
	-- Ambient machine emitters only exist within this distance (pooling).
	EmitterActivateDistance = 170,
}

-- Soundscapes. A place picks one by (1) a DriftlineAudioZone box with a
-- "Soundscape" attribute, (2) an area with a DriftlinePoi attribute named in
-- PoiNames within PoiRadius, else Interior (indoors) or Outdoor.
AudioConfig.Soundscapes = {
	Tidewall = { bed = "Bed.Tidewall", sweeteners = { "Sweetener.Wave", "Sweetener.Clank" } },
	Observatory = { bed = "Bed.Observatory", sweeteners = { "Sweetener.Creak", "Sweetener.Clank" } },
	Glasshouse = { bed = "Bed.Glasshouse", sweeteners = { "Sweetener.Creak" } },
	Interior = { bed = "Bed.Interior", sweeteners = { "Sweetener.Creak" } },
	Outdoor = { bed = "Bed.Outdoor", sweeteners = {} },
}
AudioConfig.PoiNames = {
	Tidewall = "Tidewall",
	["Old Observatory"] = "Observatory",
	Observatory = "Observatory",
	Glasshouse = "Glasshouse",
}
AudioConfig.PoiRadius = 230

-- ─── Combat feedback ────────────────────────────────────────────────────────
AudioConfig.Combat = {
	HitSoundMinInterval = 0.035, -- hitmarker sounds merge faster than this
	LowHealthFraction = 0.3, -- health fraction (no shield) that starts the low-health loop
}

return AudioConfig
