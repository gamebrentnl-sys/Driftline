--[[
	PingKinds

	Data for every ping kind: lifetime, bucket ("slot"), colour, icon, where it
	may be placed. Colour `nil` means "the owner's squad colour".
	Contexts: Ground, Skydive, Downed (which wheel / state the kind is allowed in).
]]

local PingKinds = {}

export type Kind = {
	id: string,
	label: string, -- wheel / feed label (caps)
	lifetime: number,
	slot: string, -- "Location" | "Enemy" | "Item"
	color: Color3?,
	icon: string,
	contexts: { [string]: boolean },
	target: boolean?, -- needs a server-checked DriftlinePingable target
	atOwner: boolean?, -- position is replaced by the pinger's position
	voiceKey: string?,
}

local ALL = { Ground = true, Skydive = true, Downed = true }
local GROUND = { Ground = true }
local GS = { Ground = true, Skydive = true }
local DOWN = { Downed = true }

local function kind(
	id: string,
	label: string,
	lifetime: number,
	slot: string,
	color: Color3?,
	contexts,
	extra
): Kind
	local k: any = {
		id = id,
		label = label,
		lifetime = lifetime,
		slot = slot,
		color = color,
		icon = "Ping" .. id,
		contexts = contexts,
	}
	if extra then
		for key, value in extra do
			k[key] = value
		end
	end
	return k
end

PingKinds.List = {
	Going = kind("Going", "HEADING HERE", 15, "Location", nil, GS),
	Enemy = kind("Enemy", "ENEMY", 6, "Enemy", Color3.fromRGB(255, 75, 75), ALL),
	Item = kind("Item", "ITEM", 25, "Item", nil, GROUND, { target = true }),
	DeathBox = kind(
		"DeathBox",
		"DEATH BOX",
		25,
		"Item",
		Color3.fromRGB(170, 176, 186),
		GROUND,
		{ target = true }
	),
	Bin = kind("Bin", "SUPPLY BIN", 25, "Item", nil, GROUND, { target = true }),
	Banner = kind("Banner", "BANNER", 25, "Item", Color3.fromRGB(235, 235, 240), GROUND, { target = true }),
	Beacon = kind("Beacon", "BEACON", 25, "Item", Color3.fromRGB(120, 230, 230), GROUND, { target = true }),
	Door = kind("Door", "DOOR", 10, "Location", nil, GROUND, { target = true }),
	Looting = kind("Looting", "LOOTING", 20, "Location", nil, GS),
	Attacking = kind("Attacking", "PUSHING", 12, "Location", Color3.fromRGB(255, 154, 60), GROUND),
	Defending = kind("Defending", "HOLDING", 20, "Location", nil, GROUND),
	Watching = kind("Watching", "EYES HERE", 15, "Location", nil, GROUND),
	Heard = kind("Heard", "HEARD THEM", 10, "Enemy", Color3.fromRGB(255, 110, 70), GROUND),
	EnemyWasHere = kind(
		"EnemyWasHere",
		"THEY WERE HERE",
		15,
		"Location",
		Color3.fromRGB(190, 90, 90),
		GROUND
	),
	Avoid = kind("Avoid", "STAY CLEAR", 12, "Location", Color3.fromRGB(255, 194, 60), GS),
	Regroup = kind("Regroup", "REGROUP", 12, "Location", nil, GROUND, { atOwner = true }),
	Help = kind("Help", "NEED HELP", 10, "Location", Color3.fromRGB(255, 255, 255), DOWN, { atOwner = true }),
	Healing = kind(
		"Healing",
		"PATCHING UP",
		8,
		"Location",
		Color3.fromRGB(120, 230, 120),
		DOWN,
		{ atOwner = true }
	),
	NoRevive = kind(
		"NoRevive",
		"LEAVE ME",
		8,
		"Location",
		Color3.fromRGB(150, 156, 166),
		DOWN,
		{ atOwner = true }
	),
	-- System pings (server API only; never accepted from a client).
	System = kind("System", "MARK", 10, "Location", Color3.fromRGB(235, 235, 240), {}),
}

-- Wheels: sector 0 is straight up, clockwise.
PingKinds.Wheels = {
	Ground = { "Enemy", "Attacking", "Defending", "Watching", "Looting", "Regroup", "Avoid", "Heard" },
	Skydive = { "Going", "Enemy", "Looting", "Avoid" },
	Downed = { "Help", "Enemy", "Healing", "NoRevive" },
}

-- Which kind a pingable object's PingKind attribute stands for.
PingKinds.ForTargetKind = {
	Item = "Item",
	DeathBox = "DeathBox",
	Door = "Door",
	Bin = "Bin",
	Beacon = "Beacon",
	Banner = "Banner",
}

-- What a squadmate answers when they ping your marker, by the marker's kind.
PingKinds.ReplyFor = {
	Going = "OnIt",
	Looting = "OnIt",
	Attacking = "OnIt",
	Defending = "OnIt",
	Watching = "OnIt",
	Avoid = "OnIt",
	Regroup = "OnIt",
	Door = "OnIt",
	EnemyWasHere = "OnIt",
	System = "OnIt",
	Item = "Dibs",
	DeathBox = "Dibs",
	Bin = "Dibs",
	Banner = "Coming",
	Beacon = "OnIt",
	Enemy = "Seen",
	Heard = "Seen",
	Help = "Coming",
	Healing = "OnIt",
	NoRevive = "OnIt",
}

-- The wheel for a player state: downed beats skydive beats ground.
function PingKinds.contextFor(downed: boolean, skydiving: boolean): string
	if downed then
		return "Downed"
	end
	return if skydiving then "Skydive" else "Ground"
end

function PingKinds.wheel(context: string, useEnemyWasHere: boolean?): { string }
	local wheel = PingKinds.Wheels[context] or PingKinds.Wheels.Ground
	if context == "Ground" and useEnemyWasHere then
		local copy = table.clone(wheel)
		local index = table.find(copy, "Heard")
		if index then
			copy[index] = "EnemyWasHere"
		end
		return copy
	end
	return wheel
end

function PingKinds.get(id: any): Kind?
	if type(id) ~= "string" then
		return nil
	end
	return PingKinds.List[id]
end

-- Kinds a client may send (everything except System).
function PingKinds.isClientKind(id: any): boolean
	local k = PingKinds.get(id)
	return k ~= nil and id ~= "System"
end

return PingKinds
