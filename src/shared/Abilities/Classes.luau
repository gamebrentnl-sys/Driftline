--[[
	Classes

	The five legend classes. Each class has a role and a class perk that every
	legend in the class shares, and that perk ties the class to a kind of map
	object, which spreads squads out over the map (same structure as Apex).

	The perk names and objects here are Driftline's own. `implemented` says
	whether the perk already works; most of them need map objects, loot or
	healing items that other parts of the game will add later.
]]

export type ClassPerk = {
	name: string,
	description: string,
	mapObject: string?,
	implemented: boolean,
}

export type ClassDef = {
	id: string,
	displayName: string,
	role: string,
	color: Color3,
	perks: { ClassPerk },
}

local Classes: { [string]: ClassDef } = {
	Assault = {
		id = "Assault",
		displayName = "Assault",
		role = "Win fights",
		color = Color3.fromRGB(224, 86, 70),
		perks = {
			{
				name = "Hidden Stash",
				description = "Opens the locked side drawer of supply crates for weapon attachments.",
				mapObject = "Supply crates",
				implemented = false,
			},
			{
				name = "Bandolier",
				description = "More ammo per stack and an extra grenade slot.",
				implemented = false,
			},
			{
				name = "Shield Snap",
				description = "When your shield breaks you reload and move faster for a moment.",
				implemented = false,
			},
		},
	},
	Skirmisher = {
		id = "Skirmisher",
		displayName = "Skirmisher",
		role = "Get in and out",
		color = Color3.fromRGB(240, 176, 60),
		perks = {
			{
				name = "Drop Spotter",
				description = "Sees what is inside supply drops before they land.",
				mapObject = "Supply drops",
				implemented = false,
			},
			{
				name = "Quickstep",
				description = "Moves faster while using healing items.",
				implemented = false,
			},
		},
	},
	Recon = {
		id = "Recon",
		displayName = "Recon",
		role = "Find enemies",
		color = Color3.fromRGB(80, 170, 230),
		perks = {
			{
				name = "Relay Tap",
				description = "Taps survey relays quickly to reveal nearby squads, without revealing yourself.",
				mapObject = "Survey relays",
				implemented = false,
			},
			{
				name = "Threat Sight",
				description = "Enemies in view are outlined while aiming down sights.",
				implemented = false,
			},
		},
	},
	Support = {
		id = "Support",
		displayName = "Support",
		role = "Keep the squad alive",
		color = Color3.fromRGB(110, 200, 120),
		perks = {
			{
				name = "Lifeline Cache",
				description = "Recovery beacons always spawn in fallen allies' crates.",
				mapObject = "Death crates",
				implemented = false,
			},
			{
				name = "Steady Hands",
				description = "Revives faster and moves faster while healing.",
				implemented = false,
			},
		},
	},
	Controller = {
		id = "Controller",
		displayName = "Controller",
		role = "Hold ground",
		color = Color3.fromRGB(170, 120, 220),
		perks = {
			{
				name = "Ring Survey",
				description = "Reads ring terminals to see where the next ring will be.",
				mapObject = "Ring terminals",
				implemented = false,
			},
			{
				name = "Inner Charge",
				description = "Extra 25 shield overcharge while inside the ring.",
				implemented = false,
			},
			{
				name = "Long Reach",
				description = "Pick up your own deployables from a distance: aim at one and press E.",
				implemented = true,
			},
		},
	},
}

return Classes
