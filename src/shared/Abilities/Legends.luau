--[[
	Legends

	Data for every legend: class, passive, tactical and ultimate. Behaviour
	lives in kit modules (server: src/server/Abilities/Kits, client:
	src/client/Abilities/Kits), keyed by each ability's `id`. Tuning numbers sit
	in `params` so balancing never needs a code change.

	Each kit follows the Apex pattern of one clear verb per legend, a counter for
	every ability, and a visible tell for enemies. Cooldowns are in seconds;
	distances in studs (AbilityConfig.METERS converts from metres).

	Adding a legend: copy one entry, give it new ids, then add a server kit and
	(optionally) a client kit with the same id.
]]

local AbilityConfig = require(script.Parent.AbilityConfig)

local M = AbilityConfig.METERS

export type AbilityDef = {
	id: string,
	name: string,
	description: string,
	cooldown: number?, -- tactical: seconds per charge
	charges: number?, -- tactical: max charges
	cooldownDelay: number?, -- tactical: recharge starts this long after the cast
	chargeTime: number?, -- ultimate: seconds to fill from empty
	castTime: number?, -- wind-up before the effect happens (can be interrupted)
	params: { [string]: any },
}

export type PassiveDef = {
	id: string,
	name: string,
	description: string,
	params: { [string]: any },
}

export type LegendDef = {
	id: string,
	displayName: string,
	class: string,
	tagline: string,
	color: Color3,
	passive: PassiveDef,
	tactical: AbilityDef,
	ultimate: AbilityDef,
}

local Legends: { [string]: LegendDef } = {}

-- ── Kestrel · Skirmisher · verb: dash ───────────────────────────────────────
Legends.Kestrel = {
	id = "Kestrel",
	displayName = "Kestrel",
	class = "Skirmisher",
	tagline = "A courier who never takes the long way round.",
	color = Color3.fromRGB(240, 176, 60),
	passive = {
		id = "Slipstream",
		name = "Slipstream",
		description = "While you move faster than a sprint (sliding, dashing), Tailwind recharges twice as fast.",
		params = {
			speedThreshold = 21, -- studs/s; sprint is 20
			rechargeRate = 2, -- 2 = twice as fast
		},
	},
	tactical = {
		id = "Tailwind",
		name = "Tailwind",
		description = "Short hop-dash in the direction you're moving (or looking). Works in the air. 2 charges.",
		cooldown = 9,
		charges = 2,
		castTime = 0,
		params = {
			dashSpeed = 46, -- studs/s horizontal (about 13 m/s)
			lift = 18, -- studs/s upward kick so you leave the ground
			keepFasterSpeed = true, -- never slows you down if you are already faster
		},
	},
	ultimate = {
		id = "CrosswindGate",
		name = "Crosswind Gate",
		description = "Plants a wind gate. Anyone who runs through it is flung forward. Enemies can use it too, or shoot it down.",
		chargeTime = 120,
		castTime = 0.3,
		params = {
			placeDistance = 7,
			width = 12,
			height = 13,
			boostSpeed = 50, -- studs/s along the gate after passing (about 14 m/s)
			boostLift = 14,
			reuseDelay = 0.8, -- per player, per gate
			lifetime = 30,
			health = 150,
			maxActive = 1,
		},
	},
}

-- ── Lumen · Recon · verb: scan ──────────────────────────────────────────────
Legends.Lumen = {
	id = "Lumen",
	displayName = "Lumen",
	class = "Recon",
	tagline = "Former deep-sea sonar tech. Hears you before she sees you.",
	color = Color3.fromRGB(80, 170, 230),
	passive = {
		id = "LateralLine",
		name = "Lateral Line",
		description = "Enemies sprinting, sliding or dashing within 25 m show up as direction marks around your crosshair.",
		params = {
			radius = 25 * M,
			minSpeed = 15, -- studs/s; walking (12) stays silent
		},
	},
	tactical = {
		id = "SonarDart",
		name = "Sonar Dart",
		description = "Throw a dart that sticks and pings 3 times, revealing enemies within 25 m to your squad. Enemies see the pings and can shoot it.",
		cooldown = 22,
		charges = 1,
		castTime = 0,
		params = {
			throwSpeed = 120,
			gravityScale = 0.6,
			maxFlightTime = 2.5,
			radius = 25 * M,
			pulses = 3,
			pulseInterval = 1.5,
			firstPulseDelay = 0.4,
			revealDuration = 3,
			health = 50,
			maxActive = 2,
		},
	},
	ultimate = {
		id = "Tideline",
		name = "Tideline",
		description = "After a short wind-up, send out a 75 m sonar wave. Every enemy it passes is revealed for 6 s.",
		chargeTime = 180,
		castTime = 0.6,
		params = {
			radius = 75 * M,
			travelTime = 2,
			revealDuration = 6,
		},
	},
}

-- ── Halden · Controller · verb: anchor ──────────────────────────────────────
Legends.Halden = {
	id = "Halden",
	displayName = "Halden",
	class = "Controller",
	tagline = "Dock engineer. Whatever you're running from, she's already bolted it shut.",
	color = Color3.fromRGB(170, 120, 220),
	passive = {
		id = "Ballast",
		name = "Ballast",
		description = "Fortified: takes 15% less damage and can't be slowed.",
		params = {
			damageTakenMultiplier = 0.85,
		},
	},
	tactical = {
		id = "AnchorPost",
		name = "Anchor Post",
		description = "Throw a post that drags enemies within 10 m to 70% speed for 12 s. It hums and glows; shoot it to break it. 2 charges.",
		cooldown = 16,
		charges = 2,
		castTime = 0,
		params = {
			throwSpeed = 75,
			gravityScale = 1,
			maxFlightTime = 2.5,
			radius = 10 * M,
			slowMultiplier = 0.7,
			lifetime = 12,
			health = 150,
			maxActive = 2,
			pickupRange = 70 * M, -- Controller perk: remote pickup
		},
	},
	ultimate = {
		id = "Breakwall",
		name = "Breakwall",
		description = "Raise a 7 m wide wall from the ground in front of you. It blocks bullets and movement for 25 s or until destroyed.",
		chargeTime = 150,
		castTime = 0.5,
		params = {
			placeDistance = 10,
			width = 24,
			height = 10,
			thickness = 1.5,
			riseTime = 0.6,
			lifetime = 25,
			health = 500,
			maxActive = 1,
		},
	},
}

-- Display order for menus.
local ORDER = { "Kestrel", "Lumen", "Halden" }

local module = {
	byId = Legends,
	order = ORDER,
}

function module.get(id: string?): LegendDef?
	if type(id) ~= "string" then
		return nil
	end
	return Legends[id]
end

-- Returns the ability definition for a slot ("Tactical" or "Ultimate").
function module.ability(legend: LegendDef, slot: string): AbilityDef?
	if slot == "Tactical" then
		return legend.tactical
	elseif slot == "Ultimate" then
		return legend.ultimate
	end
	return nil
end

return module
