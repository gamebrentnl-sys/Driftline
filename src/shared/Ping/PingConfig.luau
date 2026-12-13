--[[
	PingConfig

	Every tunable number of the ping system (docs/specs/ping-system.md, docs/PING.md).
	Values marked "Apex" in the spec are measured; the rest are Driftline choices
	to be tuned after Studio play-tests.
]]

local PingConfig = {}

-- World / validation (studs; 1 stud = 0.28 m)
PingConfig.MaxDistance = 2000 -- ~560 m
PingConfig.MaxDistanceSkydive = 3500
PingConfig.PositionSlack = 60
PingConfig.TargetSlack = 12
PingConfig.SkyDistance = 400
PingConfig.ItemSnapRadius = 4
PingConfig.ItemSnapMaxCamera = 60
PingConfig.MarkerHitRadiusPx = 36 -- at 1080p, scaled with HudStyle.scaleFor
PingConfig.ReplyExtend = 5 -- seconds, once per ping
PingConfig.PingSquadmates = false
PingConfig.AllowSoloPings = nil :: boolean? -- nil = MatchConfig.isDebug(); true/false forces
PingConfig.EnableRequests = false -- reserved op "Request" (inventory requests)
PingConfig.MirrorToChat = false
PingConfig.InputPriority = 2000
PingConfig.StudsToMetres = 0.28

PingConfig.Keys = {
	Mouse = Enum.UserInputType.MouseButton3,
	Keyboard = { Enum.KeyCode.G },
	Gamepad = Enum.KeyCode.ButtonR1,
	GamepadComboBlocker = Enum.KeyCode.ButtonL1, -- LB held + RB = ultimate, not a ping
}

PingConfig.Gesture = { HoldTime = 0.22, DoubleTapWindow = 0.30 }
PingConfig.Wheel = { RadiusPx = 150, DeadzonePx = 28, StickDeadzone = 0.35, UseEnemyWasHere = false }
PingConfig.Rate = { PerSecond = 2.5, Burst = 6, ReplyPerSecond = 5, ReplyBurst = 10 }
PingConfig.Spam = { Count = 8, Window = 5, QuietFor = 6 }
PingConfig.Slots = { Location = 1, Enemy = 1, Item = 3 }
PingConfig.Markers = { Pool = 16, MaxVisible = 12, EdgeInset = 0.06, FadeTime = 1.5, IconPx = 26 }
PingConfig.Feed = { Lines = 4, LineTime = 6 }
PingConfig.SweepInterval = 0.25
PingConfig.PredictionTimeout = 3 -- a predicted marker with no server answer is dropped
PingConfig.MaxClientIds = 32 -- remembered client ids per player (for cancelling predictions)
PingConfig.LabelMaxLength = 32

PingConfig.Attributes = {
	Downed = "DriftlineDowned",
	Skydiving = "DriftlineSkydiving",
	InShip = "DriftlineInShip",
	Tag = "DriftlinePingable",
	TargetId = "DriftlinePingTargetId",
	Hidden = "PingHidden",
}

-- Generic genre rarity colours (index = rarity 0..4); used if Shared.Loot has no palette.
PingConfig.RarityColors = {
	[0] = Color3.fromRGB(220, 224, 230),
	[1] = Color3.fromRGB(80, 160, 255),
	[2] = Color3.fromRGB(175, 95, 255),
	[3] = Color3.fromRGB(255, 200, 60),
	[4] = Color3.fromRGB(255, 95, 70),
}

-- UI sounds. Dedicated cues do not exist yet; these existing names are played instead.
PingConfig.Sounds = {
	PingLocation = "Notify",
	PingEnemy = "Notify",
	PingItem = "Select",
	PingReply = "Confirm",
	PingCancel = "Back",
	PingWheelOpen = "Tab",
	PingWheelTick = "Hover",
	PingDenied = "Error",
}

-- Player attributes written by the settings menu (session only).
PingConfig.Settings = {
	Scale = "DL_PingScale",
	Voice = "DL_PingVoice",
	Feed = "DL_PingFeed",
	Beam = "DL_PingBeam",
	MutedPrefix = "DL_PingMuted_", -- + userId
}

PingConfig.Remotes = { Folder = "DriftlinePing", Request = "PingRequest", Event = "PingEvent" }

return PingConfig
