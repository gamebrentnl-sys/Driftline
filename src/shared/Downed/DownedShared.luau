--[[
	DownedShared

	Names that the server (DownedService) and the clients (HUD, audio, movement,
	gunplay) agree on. Everything is an attribute or a prompt, so there are no
	remotes. Server writes, everybody reads.
]]

local DownedShared = {}

-- Attributes on a character Model.
DownedShared.CharacterAttributes = {
	Downed = "DriftlineDowned", -- bool, the one flag other systems read (ping, HUD, gunplay)
	DownEndsAt = "DriftlineDownEndsAt", -- server time the bleedout ends (moves later while being revived)
	DownStartedAt = "DriftlineDownStartedAt",
	DownDuration = "DriftlineDownDuration", -- seconds of this bleedout, for the HUD bar
	ReviveProgress = "DriftlineReviveProgress", -- 0-1, on the downed character
	Reviving = "DriftlineReviving", -- bool, on the reviver (or banner/beacon user busy holding)
	Invulnerable = "DriftlineInvulnerable", -- bool, pod fall and landing grace
	InPod = "DriftlineInPod", -- bool
}

-- Attributes on a Player.
DownedShared.PlayerAttributes = {
	DownCount = "DownCount", -- how many times you have been knocked this match
	DeadRecoverable = "DeadRecoverable", -- bool, dead but a banner can bring you back
	AwaitingRespawn = "DriftlineAwaitingRespawn", -- bool, same meaning for the ping and squad specs
	BannerEndsAt = "BannerEndsAt", -- server time your banner expires (0 = none)
	BannersCarried = "BannersCarried", -- number of squadmate banners you carry
	Respawns = "Respawns", -- how many times you were respawned this match
	Knocks = "StatKnocks",
	Revives = "StatRevives",
}

-- Instances.
DownedShared.RevivePromptName = "DownedRevivePrompt"
DownedShared.BannerTag = "DriftlineBanner"
DownedShared.BeaconTag = "DriftlineBeacon"
DownedShared.BeaconSiteTag = "DriftlineRespawnBeaconSite"
DownedShared.PingableTag = "DriftlinePingable"
DownedShared.BannersFolder = "DriftlineBanners"
DownedShared.BeaconsFolder = "DriftlineBeacons"

-- Audio events (AudioEvents.emit names).
DownedShared.AudioEvents = {
	Downed = "Downed",
	BleedHeartbeat = "BleedHeartbeat",
	ReviveStart = "ReviveStart",
	ReviveLoop = "ReviveLoop",
	ReviveComplete = "ReviveComplete",
	BannerPickup = "BannerPickup",
	BeaconUse = "BeaconUse",
	PodFall = "PodFall",
	PodLand = "PodLand",
	SquadWiped = "SquadWiped",
}

return DownedShared
