--[[
	SecurityConfig

	Server-only tuning for remote validation and movement monitoring. It lives in
	ServerScriptService on purpose: clients can't read the thresholds.

	See docs/NETWORK_SECURITY.md for what every value protects and why it has
	the size it has.
]]

local SecurityConfig = {}

-- ─── Rejection log ──────────────────────────────────────────────────────────
-- Rejected requests are counted per player and reason. A warn() line goes out
-- at most once per LogInterval per (player, reason), with the count since the
-- last line, so a flood can't flood the Output window or the server log.
SecurityConfig.Log = {
	Enabled = true,
	LogInterval = 10, -- seconds
}

-- ─── Rate limits (token buckets) ────────────────────────────────────────────
-- rate: tokens refilled per second, burst: bucket size.
-- Gunplay and abilities keep their own limits (fire rate per weapon, ability
-- token bucket). These cover the remotes that had none.
SecurityConfig.RateLimits = {
	MatchRequest = { rate = 5, burst = 5 }, -- Jump, HandOff, BreakOff, Landed
	AbilityDebug = { rate = 2, burst = 4 }, -- legend select menu and Studio cheats
	LootPickup = { rate = 8, burst = 12 }, -- Pickup(itemId)
	LootDrop = { rate = 6, burst = 8 }, -- Drop(slot, count)
	LootUse = { rate = 4, burst = 6 }, -- Use(itemId | nil)
	LootEquip = { rate = 6, burst = 8 }, -- EquipSlot(slot)
	LootBox = { rate = 8, burst = 10 }, -- BoxTake(boxId, entry)
}

-- ─── Movement monitor ───────────────────────────────────────────────────────
-- The custom movement controller is client-owned (Workspace.AuthorityMode is
-- off until the Server Authority port). The server can't predict it, so the
-- monitor only checks distance over time against the fastest legal movement,
-- with generous slack for ping jitter.
--
-- Mode:
--   "Off"      do nothing
--   "Observe"  count and log suspicious movement, never touch the player (default)
--   "Correct"  also put the player back at the last good position after
--              repeated, clear violations. Test in Studio before turning on.
SecurityConfig.Movement = {
	Mode = "Observe",
	SampleInterval = 0.1, -- seconds between position samples
	Window = 1.0, -- seconds of movement compared against the speed limit

	-- Horizontal: MovementConfig.MaxHorizontalSpeed (80) is the controller's
	-- absolute cap; every legal source (sprint 20, slide 42, superglide 37,
	-- Tailwind dash 46, Crosswind Gate 50) stays under it.
	MaxHorizontalSpeed = 80,
	HorizontalSlack = 1.25, -- x the cap, for frame and ping jitter
	HorizontalFlatSlack = 12, -- studs added per window (burst delivery)

	-- Upward: jump, wall climb (19), lift from abilities. Falling is not limited
	-- (gravity can make it fast); a big upward teleport is.
	MaxUpwardSpeed = 60,
	UpwardFlatSlack = 10,

	-- MovementMonitor.observedSpeed() averages over this many seconds.
	SpeedWindow = 0.3,

	-- A single sample jump this large (studs) is a teleport.
	TeleportDistance = 120,

	-- Server-side moves (spawns, teleport pads, the drop ship, PivotTo) reset
	-- the baseline and give this much grace (seconds).
	ServerMoveGrace = 1.5,
	SpawnGrace = 3,

	-- Violation score: each bad window adds 1 (a teleport adds 3). The score
	-- decays by DecayPerSecond. Crossing LogThreshold logs; crossing
	-- CorrectThreshold corrects when Mode = "Correct".
	DecayPerSecond = 0.5,
	LogThreshold = 3,
	CorrectThreshold = 6,
}

return SecurityConfig
