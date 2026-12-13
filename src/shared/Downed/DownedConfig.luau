--[[
	DownedConfig

	Every number for knockdowns, revives, banners, respawn beacons and the pod.
	Reference values come from public genre knowledge (see docs/specs/01-downed-revive-respawn.md,
	section 2); anything marked "tune" is our own guess for the person to adjust after playing.
]]

local DownedConfig = {
	-- Health pool of a downed character. Damage hits this pool; 0 means dead.
	HealthPool = 100,

	-- Bleedout seconds by the player's knock count this match (4th knock and later use the last).
	BleedoutSeconds = { 90, 60, 30, 15 },

	Revive = {
		HoldSeconds = 5,
		Range = 8, -- studs, ProximityPrompt MaxActivationDistance
		RangeSlack = 3, -- studs of extra distance the server tolerates on Triggered
		EarlyTolerance = 0.25, -- seconds: Triggered earlier than hold - this is rejected
		HealthAfter = 20,
		ResumeBleedoutOnCancel = true,
	},

	-- Client-owned movement while downed (MovementModifiers.lock).
	Crawl = {
		SpeedMultiplier = 0.3, -- tune
		CameraHeightOffset = -1.2, -- studs
		FovTightenDegrees = 6,
	},

	Banner = {
		-- PR C turns this on; until banners exist a player who dies is simply out.
		Enabled = true,
		WindowSeconds = 90,
		PickupHoldSeconds = 1,
		Range = 8,
		DropOnCarrierDown = true,
	},

	Beacon = {
		UseHoldSeconds = 5,
		Range = 8,
		CooldownSeconds = 20, -- tune: reusable, per beacon
		DisableFromRound = 6, -- beacons stop working from this ring round on
		-- Placeholder spots (offsets from the map centre, studs) until the map spec
		-- places DriftlineRespawnBeaconSite markers.
		Spots = {
			Vector3.new(400, 0, 300),
			Vector3.new(-700, 0, 500),
			Vector3.new(900, 0, -800),
			Vector3.new(-1100, 0, -600),
			Vector3.new(150, 0, 1300),
			Vector3.new(-300, 0, -1400),
		},
	},

	Pod = {
		DropHeight = 120, -- studs above the beacon
		FallSeconds = 6, -- tune
		GraceSeconds = 3, -- invulnerable this long after landing, too
		ShowTrail = true,
	},

	MaxRespawnsPerPlayer = 1,
	RespawnHealth = 100,

	-- The server checks that a character is not above CrawlSpeed * this many studs/s.
	CrawlSpeedCheckFactor = 1.5,

	-- Studio-only test mode (attributes on Workspace).
	Debug = {
		TestAttribute = "DriftlineDownedTest",
		ActionAttribute = "DriftlineDownTestAction",
		TargetAttribute = "DriftlineDownTestTarget", -- "dummy" (default) or "self"
		DummySquadmates = 2,
		-- Workspace number attribute that overrides every bleedout (Studio only), e.g. 15.
		BleedoutAttribute = "DriftlineDownedBleedout",
	},
}

return DownedConfig
