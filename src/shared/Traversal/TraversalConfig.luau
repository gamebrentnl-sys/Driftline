--[[
	TraversalConfig

	Ziplines and storm-watch balloons (docs/specs/map/p0b-traversal.md).
	Speeds come from Apex measurements (apexmovement.tech, zipline basics and
	velocities) converted with 1 hu/s = 0.077 studs/s. Don't change them
	without saying why in the PR.

	Server-side checks read the same table; the movement monitor's caps
	(SecurityConfig.Movement: 80 horizontal, 60 up) must stay above Speed,
	VerticalSpeed and RiseSpeed (a test checks this).
]]

local TraversalConfig = {}

TraversalConfig.Zipline = {
	Speed = 46, -- studs/s (Apex 600 hu/s)
	VerticalSpeed = 37, -- studs/s on cables steeper than VerticalAngle (Apex 480 hu/s)
	Accel = 31, -- studs/s² toward the cable's max (Apex 400 hu/s²)
	MountTime = 0.5, -- seconds to ease from where you grabbed onto the cable
	JumpOffSpeed = 31, -- studs/s along the cable when jumping off (Apex 400 hu/s)
	ExitSpeedManual = 34, -- studs/s cap for crouch-off and E detach (Apex 445 hu/s)
	AttachRange = 6, -- studs from your reach point to the cable (client)
	ReachHeight = 2.5, -- reach point = root + this (about head height): cables hang above you
	ServerAttachRange = 8, -- studs (server's view of the root)
	ServerAttachLagSlack = 0.15, -- seconds of server-measured speed added to the range (ping)
	ServerOffCableRange = 10, -- studs: further than this while riding is "off cable"
	AimCone = 35, -- degrees: aiming along a cable within this breaks ties between nearby cables
	AttachesPerAirtime = 3,
	AirtimeReset = 3, -- seconds off a line that also reset the attach counter
	HangOffset = 3.2, -- root hangs this far below the cable
	VerticalAngle = 45, -- degrees: steeper cables are "vertical"
	RoofPush = 8, -- studs/s forward when stepping off the top of a vertical cable onto the roof
	DismountRise = 3.5, -- studs: the roof dismount lifts you this much (clears the roof edge)...
	DismountForward = 5.5, -- ...and carries you this far toward the roof (anchor LookVector)
	DismountTime = 0.35, -- seconds
	ReattachDelay = 0.3, -- seconds after any exit before you can grab again
	StuckTime = 0.35, -- seconds of little progress (blocked by geometry) before you drop off
}

TraversalConfig.Balloon = {
	RiseSpeed = 46, -- studs/s (Apex 600 hu/s)
	TopHeight = 390, -- launch point above the ground ring (envelope top at +400)
	-- The gondola hangs just above the launch point and the 28-stud envelope above it
	-- (envelope top ≈ ring + 427; the spec had +400, which put riders inside the envelope).
	Cooldown = 2, -- seconds per player between balloon grabs
	FollowWindow = 3, -- squadmates who grab within this many seconds follow the first
	Timeout = 9.5, -- seconds: the server launches you at the top after this at the latest
	GrabRange = 8, -- studs from the ground ring (server)
	ClientGrabHeight = 14, -- studs: you can grab the bottom this much of the cable
	MinRiseRate = 30, -- studs/s average the server expects while rising
	RiseSlack = 12, -- studs of allowance on that average (lag, mount)
	MaxHorizontalDrift = 10, -- studs from the cable while rising
	-- Launch at the top: an upward throw along your aim; the skydive keeps the speed and
	-- turns it toward where you fly (SkydiveClient approach), giving a real launch, not a drop.
	LaunchUpSpeed = 40, -- studs/s (≈ 11 m/s)
	LaunchForwardSpeed = 25, -- studs/s along your aim (≈ 7 m/s)
	CableBottom = 7.5, -- studs above the ring where the cable starts
}

TraversalConfig.Server = {
	CheckInterval = 0.25, -- seconds between riding checks
	OffCableStrikes = 2, -- consecutive failed checks before forcing a detach
	RequestRate = 10, -- remote requests per second
	RequestBurst = 10,
}

-- Building rules (warn, don't error).
TraversalConfig.Build = {
	MinLength = 10,
	MaxLength = 1000,
	MaxSagRatio = 0.03,
	LongLineSagRatio = 0.012, -- sag given to the long map lines
	MinClearance = 10, -- studs above terrain along long lines
	ClearanceStep = 10,
	PoleCableHeight = 8, -- cable height above a pole's base (feet clear the ground at the low end)
	GridCell = 64, -- studs, client spatial grid
}

-- Names shared by server and client.
TraversalConfig.Names = {
	CablesFolder = "DriftlineCables", -- ReplicatedStorage folder of Configuration objects
	Remote = "TraversalRequest",
	AnchorName = "ZiplineAnchor",
	PairAttribute = "ZiplinePair",
	TestOnlyTag = "DriftlineTestOnly",
	TraversalAttribute = "DriftlineTraversal", -- character: "Zipline" | "Balloon" | nil
	CableAttribute = "DriftlineCable", -- character: cable id while riding
	CueEvent = "Cue", -- BindableEvent in ReplicatedStorage.Shared.Traversal (audio hooks)
}

-- Requests (client -> server) and replies (server -> client).
TraversalConfig.Requests = {
	Attach = "Attach", -- (cableId: string, t: number)
	Detach = "Detach", -- ()
	Balloon = "Balloon", -- (balloonId: string)
}

-- Audio cues fired on the Cue BindableEvent (client): Cue:Fire(name, position).
TraversalConfig.Cues = {
	ZipAttach = "ZipAttach",
	ZipLoop = "ZipLoop", -- fired once when the ride reaches full speed; stop on ZipDetach
	ZipDetach = "ZipDetach",
	BalloonGrab = "BalloonGrab",
	BalloonLaunch = "BalloonLaunch",
}

return TraversalConfig
