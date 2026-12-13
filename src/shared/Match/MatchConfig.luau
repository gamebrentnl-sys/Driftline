--[[
	MatchConfig

	Every number for the battle royale match loop lives here: lobby, squads, drop
	ship, skydive, ring rounds and end screen. Change a value, save, and press Play
	again (Rojo syncs the file for you).

	Units: Apex reference numbers are written in metres and seconds, because that
	is how the sources give them. The code turns metres into studs with
	MatchConfig.studs() (1 stud is about 0.28 m, the same scale as movement).

	Ring sources (checked Dec 2026):
	  - Season 18 ring update (preshrink and close times, damage 4 / 15):
	    https://esports.gg/guides/apex-legends/apex-ring-changes-explained-more-damage-faster-games
	  - Community wiki round table, 1.5 s damage tick:
	    https://apexlegends.fandom.com/wiki/The_Ring
	  EA's patch notes up to Season 31 list no later ring timing changes.
	Skydive sources: https://apexlegends.wiki.gg/wiki/Skydive (top dive speed 25.1 m/s,
	landing pose within ~30 m of the ground) and dive/glide guides (dip then glide).

	Short-match debug mode
	  Runs a whole match in about 4 minutes, starts with 1 player, and adds dummy
	  squads that the ring eliminates, so you can test placements and the champion
	  screen alone in Studio. It is ON automatically in Studio and OFF on live
	  servers. To force it, set DebugShortMatch below to true or false, or give
	  Workspace a boolean attribute "DriftlineDebugMatch" in Studio.

	Debug controls (Studio only)
	  In debug mode the match does NOT start by itself: you roam the lobby, the
	  training areas and Coil Station, press DebugControls.StartKey (F6) to start the
	  short match and DebugControls.AbortKey (F7) to leave a running match and return
	  to the lobby. The server checks both (Studio + debug mode); live servers ignore
	  them. To get the old automatic start back, give Workspace a boolean attribute
	  "DriftlineDebugAutoStart" = true, or set DebugControls.ManualStart to false.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchConfig = {}

MatchConfig.MetersPerStud = 0.28

function MatchConfig.studs(meters: number): number
	return meters / MatchConfig.MetersPerStud
end

-- nil = automatic (on in Studio, off on live servers). true / false forces it.
MatchConfig.DebugShortMatch = nil :: boolean?

-- ─── Lobby and squads ───────────────────────────────────────────────────────
MatchConfig.SquadSize = 3 -- trios, like Apex
MatchConfig.MaxPlayers = 45 -- 15 trios. Set the same number in Game Settings > Places.
MatchConfig.MinPlayersToStart = 2
MatchConfig.LobbyCountdown = 30 -- seconds once enough players are in
MatchConfig.EndScreenTime = 15 -- seconds the champion / placement screen stays up

-- Squad forming in the lobby: invites, Roblox parties and the fill choice.
MatchConfig.Squads = {
	FillDefault = true,
	InviteExpiry = 30, -- seconds
	MaxPendingInvites = 5,
	LobbyPanelKey = Enum.KeyCode.J,
	LobbyPanelGamepad = Enum.KeyCode.DPadRight,
	UseRobloxParties = true,
}

-- Legend select: each squad picks in turn, one of each legend per squad.
MatchConfig.LegendSelect = {
	Enabled = true, -- false skips straight to the ship
	TurnTime = 8, -- seconds per pick (Driftline choice; Apex gave 30 s at launch)
	RevealTime = 3, -- seconds the squad lineup shows after the last pick
	LastPickerIsJumpmaster = true, -- Apex default
}

-- ─── Map ────────────────────────────────────────────────────────────────────
-- The test arena is built by code far away from the movement course, which is
-- the lobby. Size is the width of the square playable area.
MatchConfig.Map = {
	Center = Vector3.new(0, 0, 9000),
	SizeMeters = 1200, -- research doc: ~1.2-1.5 km for 30-45 players
	BuildGreybox = true, -- false once a real map exists (it must then be centred on Center)
	UseTerrain = true, -- smooth Terrain + MapLayout locations; false = old flat greybox ground (quick way back)
	DisplayName = "Storm Coast Proving Grounds", -- shown by the match intro (frontend)
}

-- ─── Drop ship ──────────────────────────────────────────────────────────────
-- A random straight line across the map. Apex does not publish ship numbers;
-- these give a flight of about 75 s and enough height to glide ~1 km.
MatchConfig.Ship = {
	AltitudeMeters = 420, -- above Map.Center
	FlightTime = 75, -- seconds from one map edge to the other
	DoorOpenDelay = 4, -- seconds after launch before anyone can jump
	HandOffCooldown = 1, -- seconds between jumpmaster hand-offs per squad
	AutoDropWarning = 10, -- seconds before the end of the line to warn
	MaxCenterOffset = 0.35, -- how far the path may pass from the map centre (share of half the map)
	Overhang = 0.12, -- extra path length past each map edge (share of map size)
}

-- ─── Skydive ────────────────────────────────────────────────────────────────
-- Look down and hold forward to dive fast; look level to glide far. Speed you
-- build in a dive carries over for a while when you pull up ("dip and glide").
MatchConfig.Skydive = {
	MaxDiveSpeedMeters = 25.1, -- Apex top dive speed (150 on its speed meter)
	DiveFullAngle = 70, -- degrees below the horizon for a full-speed dive
	GlideLevelAngle = 15, -- looking down up to this far still glides level (the orbit camera rests at -15°)
	DiveHorizontalMeters = 4, -- forward speed left over in a vertical dive
	GlideHorizontalMeters = 15, -- forward speed when looking level
	GlideSinkMeters = 5, -- sink speed when looking level and holding forward
	IdleForwardMeters = 3, -- drift forward with no input
	IdleSinkMeters = 11, -- fall speed with no input
	BrakeForwardMeters = 0.5, -- holding back
	StrafeMeters = 6,
	AccelerationMeters = 9, -- m/s² gained while diving
	SpeedDecayMeters = 2.2, -- m/s² lost after pulling up: lower = longer dip-and-glide
	TurnRate = 3, -- how fast the flight direction follows your aim (per second)
	LandingPoseHeightMeters = 30, -- Apex: landing pose and no steering within ~30 m
	LandingSinkMeters = 9, -- touch-down speed during the landing pose
	LandingBrake = 2.5, -- how fast forward speed fades in the landing pose (per second)
	FollowGain = 1.6, -- squadmates following the jumpmaster close gaps this fast
	FollowSideSpacingMeters = 5,
	FollowBackSpacingMeters = 4,
	MaxFollowGapMeters = 60, -- a follower further away than this for FollowGapGrace is unlinked
	FollowGapGrace = 2, -- seconds
	MaxSkydiveTime = 240, -- safety net: the server ends a skydive after this long
	CameraDistance = 22, -- studs behind you while skydiving
}

-- Dive trails behind skydivers (client visuals).
MatchConfig.Trails = {
	OwnLifetime = 1.6,
	EnemyLifetime = 1.0,
	EnemyColor = Color3.fromRGB(255, 241, 220),
	Width = 2.4,
}

-- Squadmate nameplates in the world.
MatchConfig.Nameplates = {
	MaxDistanceStuds = 1500,
	NameHideMeters = 80, -- the name hides beyond this, the chevron stays
	DistanceShowMeters = 25, -- distance text appears beyond this
}

-- Spectating a squadmate after you are out.
MatchConfig.Spectate = {
	LeaveHoldTime = 1.5, -- seconds to hold the leave key
}

-- ─── Ring ───────────────────────────────────────────────────────────────────
-- Times in seconds. Damage is per tick, straight to health (Apex ring damage
-- ignores shields). Diameter is a share of the map width: Apex maps are about
-- 2 km wide and ring 1 ends ~1,200 m, ring 2 650 m, 3 400 m, 4 200 m, 5 100 m.
MatchConfig.Ring = {
	HiddenTime = 90, -- after the ship launches, before ring 1 is revealed
	TickInterval = 1.5,
	StartRadiusScale = 1.02, -- the first ring just covers the map corners
	EdgeBias = 0.5, -- keep new centres this share of their radius away from the map edge
	Rounds = {
		{ Wait = 75, Close = 260, Damage = 3, Diameter = 0.6 },
		{ Wait = 120, Close = 65, Damage = 4, Diameter = 0.325 },
		{ Wait = 90, Close = 45, Damage = 10, Diameter = 0.2 },
		{ Wait = 90, Close = 50, Damage = 15, Diameter = 0.1 },
		{ Wait = 75, Close = 50, Damage = 20, Diameter = 0.05 },
		{ Wait = 60, Close = 120, Damage = 25, Diameter = 0 },
	},
}

-- ─── Debug overrides (short-match mode) ─────────────────────────────────────
MatchConfig.Debug = {
	MinPlayersToStart = 1,
	LobbyCountdown = 8,
	EndScreenTime = 10,
	ShipFlightTime = 35,
	RingTimeScale = 0.15, -- ring waits and closes run ~7x faster (~3 min of ring)
	DummySquads = 5, -- standing dummy trios for the ring to eliminate
	LegendTurnTime = 2, -- seconds per legend pick
	LandingGraceSeconds = 75, -- the ring stays hidden this long after the ship has finished its line
}

MatchConfig.DebugControls = {
	ManualStart = true, -- false = the debug match counts down by itself like before
	StartKey = Enum.KeyCode.F6,
	AbortKey = Enum.KeyCode.F7,
	StartDelay = 2, -- seconds between the start key and the legend select
	PlayStartsMatch = true, -- Studio debug: PLAY in the lobby starts the short match like the start key
}

function MatchConfig.isDebug(): boolean
	local attribute = Workspace:GetAttribute("DriftlineDebugMatch")
	if typeof(attribute) == "boolean" then
		return attribute
	end
	if MatchConfig.DebugShortMatch ~= nil then
		return MatchConfig.DebugShortMatch :: boolean
	end
	return RunService:IsStudio()
end

-- True when the debug start / abort keys exist: Studio only, and only in debug mode.
function MatchConfig.debugControlsEnabled(): boolean
	return RunService:IsStudio() and MatchConfig.isDebug()
end

-- True when the lobby waits for the start key instead of counting down by itself.
function MatchConfig.manualStart(): boolean
	if not MatchConfig.debugControlsEnabled() then
		return false
	end
	local attribute = Workspace:GetAttribute("DriftlineDebugAutoStart")
	if typeof(attribute) == "boolean" then
		return not attribute
	end
	return MatchConfig.DebugControls.ManualStart
end

-- The hint text for the current match state (nil = show nothing). Pure, so it can be tested.
function MatchConfig.debugHint(enabled: boolean, manual: boolean, state: string): string?
	local keys = MatchConfig.DebugControls
	if not enabled then
		return nil
	end
	if state == "Waiting" then
		if manual then
			return string.format("%s  start debug match", keys.StartKey.Name)
		end
		return nil
	elseif state == "Ending" then
		return nil
	end
	return string.format("%s  abort match, back to lobby", keys.AbortKey.Name)
end

export type Settings = {
	debug: boolean,
	squadSize: number,
	minPlayersToStart: number,
	lobbyCountdown: number,
	endScreenTime: number,
	shipFlightTime: number,
	ringTimeScale: number,
	dummySquads: number,
	legendTurnTime: number,
	ringHiddenTime: number, -- HiddenTime to hand to the ring schedule (before the time scale)
}

-- The numbers for one match, with debug overrides applied.
function MatchConfig.resolve(): Settings
	local debug = MatchConfig.isDebug()
	local overrides = MatchConfig.Debug
	-- The short debug match runs the ring ~7x faster, which closed it on players still in the
	-- air. Keep ring 1 hidden until the ship has emptied and everyone could glide down.
	local hiddenTime = MatchConfig.Ring.HiddenTime
	if debug then
		hiddenTime = math.max(
			hiddenTime,
			(overrides.ShipFlightTime + overrides.LandingGraceSeconds) / overrides.RingTimeScale
		)
	end
	return {
		debug = debug,
		squadSize = MatchConfig.SquadSize,
		minPlayersToStart = if debug then overrides.MinPlayersToStart else MatchConfig.MinPlayersToStart,
		lobbyCountdown = if debug then overrides.LobbyCountdown else MatchConfig.LobbyCountdown,
		endScreenTime = if debug then overrides.EndScreenTime else MatchConfig.EndScreenTime,
		shipFlightTime = if debug then overrides.ShipFlightTime else MatchConfig.Ship.FlightTime,
		ringTimeScale = if debug then overrides.RingTimeScale else 1,
		dummySquads = if debug then overrides.DummySquads else 0,
		ringHiddenTime = hiddenTime,
		legendTurnTime = if debug then overrides.LegendTurnTime else MatchConfig.LegendSelect.TurnTime,
	}
end

return MatchConfig
