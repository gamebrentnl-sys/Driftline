--[[
	AbilityConfig

	Global numbers and names for the legend/ability system. Per-ability numbers
	live with each legend in Legends.luau.

	Units: 1 stud ≈ 0.28 m, so 1 m ≈ 3.57 studs.
]]

local AbilityConfig = {}

AbilityConfig.METERS = 1 / 0.28 -- studs per metre

-- Legend everyone gets when they join (the debug menu can change it).
AbilityConfig.DefaultLegend = "Kestrel"

-- Ultimate Accelerant: flat ultimate charge an accelerant adds. Apex uses 35% today
-- (it used to be 20%); the debug menu has a button that applies one.
AbilityConfig.UltAccelerantAmount = 0.35

-- Ultimate starts empty at the start of a life/selection, like Apex matches.
AbilityConfig.StartingUltCharge = 0

-- Server leniency for predicted casts: a charge that finishes within this many
-- seconds is accepted, so tiny clock differences never cause a rejection.
AbilityConfig.ServerTimeTolerance = 0.15

-- Requests per second a client may send before extra ones are dropped.
AbilityConfig.MaxRequestsPerSecond = 8

-- The aim origin a client sends must be this close to their head (studs).
AbilityConfig.MaxAimOriginOffset = 12

-- How long the client waits for a server answer before assuming it was lost.
AbilityConfig.PredictionTimeout = 2

-- Debug cheats (fill ultimate, reset cooldowns). Always on in Studio; set this to
-- true only for private test servers.
AbilityConfig.AllowDebugCheatsOutsideStudio = false

-- Key bindings (keyboard / gamepad). Apex defaults: Q tactical, Z ultimate,
-- LB tactical, LB+RB ultimate. E is interact (Controller remote pickup).
AbilityConfig.Keys = {
	Tactical = { Enum.KeyCode.Q },
	Ultimate = { Enum.KeyCode.Z },
	Pickup = { Enum.KeyCode.E },
	LegendMenu = { Enum.KeyCode.L, Enum.KeyCode.DPadUp },
	GamepadTactical = Enum.KeyCode.ButtonL1,
	GamepadUltimateCombo = Enum.KeyCode.ButtonR1, -- pressed together with LB
}
-- LB+RB: how long after LB the RB press may come to count as the ultimate.
AbilityConfig.GamepadComboWindow = 0.12

-- Attribute names. Player attributes replicate to every client automatically.
AbilityConfig.Attr = {
	Legend = "Legend",
	SquadId = "SquadId", -- owned by the match loop (number, 0 = no squad)
	TacCharges = "TacCharges",
	TacNextAt = "TacNextAt",
	TacUses = "TacUses", -- counts accepted casts; lets the client match predictions
	UltBase = "UltBase",
	UltStamp = "UltStamp",
	UltUses = "UltUses",
	CastUntil = "CastUntil", -- server time until which a cast (wind-up) is running
	-- On characters (any model that can be hit by abilities):
	SlowMultiplier = "AbilitySlowMultiplier",
	SlowUntil = "AbilitySlowUntil",
	DamageTakenMultiplier = "DamageTakenMultiplier", -- for gunplay: Fortified-style passives
	-- On deployables:
	DeployableKind = "DeployableKind",
	OwnerUserId = "OwnerUserId",
	Health = "Health",
	MaxHealth = "MaxHealth",
	ExpiresAt = "ExpiresAt",
}

-- CollectionService tags.
AbilityConfig.Tags = {
	Deployable = "DriftlineDeployable",
	Target = "DriftlineTarget", -- non-player things abilities treat as enemies (test dummies)
}

AbilityConfig.RemotesFolder = "AbilityRemotes"

-- Reveal highlight colours (what a scan shows your squad).
AbilityConfig.RevealColor = Color3.fromRGB(255, 70, 60)

return AbilityConfig
