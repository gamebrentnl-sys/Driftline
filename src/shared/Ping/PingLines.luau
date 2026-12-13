--[[
	PingLines

	Original spoken lines per legend and ping key (shown in the comms feed and
	played as audio when a voice asset with the `audio` key exists). Unknown
	legends use `Default`. No Apex lines.

	A line is { text = "...", audio = "VO_<Legend>_<Key>_<n>" }. `{item}` is
	replaced by the (sanitised) item label.
]]

local PingLines = {}

local TABLE: { [string]: { [string]: { string } } } = {
	Kestrel = {
		Going = { "Heading here.", "Moving to this spot." },
		Enemy = { "Hostile, there!", "Contact, marked." },
		Heard = { "I hear them close.", "Footsteps, somewhere there." },
		Looting = { "Checking this spot for gear." },
		Attacking = { "Pushing this one!" },
		Defending = { "Holding this spot." },
		Watching = { "Eyes on this." },
		Avoid = { "Stay clear of there." },
		Regroup = { "On me, regroup." },
		EnemyWasHere = { "They were here." },
		Item_Weapon = { "Weapon over here: {item}." },
		Item_Ammo = { "{item} here." },
		Item_Armor = { "Armor here." },
		Item_Heal = { "Patch-up kit here." },
		Item = { "{item} here." },
		Door = { "Door, here." },
		DeathBox = { "Their box is here." },
		Bin = { "Supply bin here." },
		Banner = { "Banner here, grab it." },
		Beacon = { "Beacon here." },
		OnIt = { "On my way." },
		Dibs = { "Calling that one." },
		Seen = { "Got eyes." },
		Coming = { "Hang on, coming to you." },
		Help = { "Need a hand here!" },
		Healing = { "Patching up." },
		NoRevive = { "Leave me, keep fighting." },
	},
	Lumen = {
		Going = { "Proceeding to marked point.", "Going there next." },
		Enemy = { "Enemy contact, marking it.", "Hostiles at my mark." },
		Heard = { "Audio contact in that direction." },
		Looting = { "Searching this area." },
		Attacking = { "Engaging at the mark." },
		Defending = { "I'll hold this position." },
		Watching = { "Watching this angle." },
		Avoid = { "Avoid that area." },
		Regroup = { "Regrouping on my position." },
		EnemyWasHere = { "Signs of hostiles here." },
		Item_Weapon = { "{item}, marked." },
		Item_Ammo = { "Ammunition: {item}." },
		Item_Armor = { "Protective gear located." },
		Item_Heal = { "Medical supplies here." },
		Item = { "{item}, marked." },
		Door = { "Entry point." },
		DeathBox = { "Supply cache from the fallen." },
		Bin = { "Supply bin located." },
		Banner = { "Banner located." },
		Beacon = { "Beacon located." },
		OnIt = { "Acknowledged." },
		Dibs = { "I'll take that." },
		Seen = { "Confirmed, I see them." },
		Coming = { "En route to you." },
		Help = { "Requesting assistance." },
		Healing = { "Recovering." },
		NoRevive = { "Don't risk it for me." },
	},
	Halden = {
		Going = { "We push here.", "This way." },
		Enemy = { "Enemy. Right there.", "Got hostiles." },
		Heard = { "Someone's moving out there." },
		Looting = { "Gearing up here." },
		Attacking = { "Hitting them here." },
		Defending = { "Digging in here." },
		Watching = { "I've got this side." },
		Avoid = { "Don't go that way." },
		Regroup = { "Form up on me." },
		EnemyWasHere = { "Someone came through." },
		Item_Weapon = { "{item} here." },
		Item_Ammo = { "Ammo here." },
		Item_Armor = { "Plating, right here." },
		Item_Heal = { "Heals here." },
		Item = { "{item} here." },
		Door = { "Door." },
		DeathBox = { "Box here, pick it clean." },
		Bin = { "Bin here." },
		Banner = { "Banner here." },
		Beacon = { "Beacon here." },
		OnIt = { "Right behind you." },
		Dibs = { "That one's mine." },
		Seen = { "Seen." },
		Coming = { "Hold on, I'm coming." },
		Help = { "I'm down, get to me." },
		Healing = { "Patching myself." },
		NoRevive = { "Leave me. Fight." },
	},
	Default = {
		Going = { "Heading here." },
		Enemy = { "Enemy there!" },
		Heard = { "I hear enemies." },
		Looting = { "Looting here." },
		Attacking = { "Pushing here." },
		Defending = { "Holding here." },
		Watching = { "Watching here." },
		Avoid = { "Avoid this." },
		Regroup = { "Regroup on me." },
		EnemyWasHere = { "They were here." },
		Item_Weapon = { "{item} here." },
		Item_Ammo = { "{item} here." },
		Item_Armor = { "Armor here." },
		Item_Heal = { "Heals here." },
		Item = { "{item} here." },
		Door = { "Door here." },
		DeathBox = { "Death box here." },
		Bin = { "Supply bin here." },
		Banner = { "Banner here." },
		Beacon = { "Beacon here." },
		OnIt = { "On my way." },
		Dibs = { "Mine." },
		Seen = { "Seen." },
		Coming = { "Coming." },
		Help = { "Need help!" },
		Healing = { "Healing." },
		NoRevive = { "Leave me." },
	},
}

PingLines.Table = TABLE

-- Key for a ping: item pings pick a variant by the item's category.
function PingLines.keyFor(kind: string, category: string?): string
	if kind == "Item" and category then
		local variant = "Item_" .. category
		if TABLE.Default[variant] then
			return variant
		end
	end
	return kind
end

function PingLines.list(legendId: string?, key: string): { string }
	local legend = if legendId then TABLE[legendId] else nil
	local lines = (legend and legend[key]) or TABLE.Default[key]
	return lines or {}
end

function PingLines.audioKey(legendId: string?, key: string, index: number): string
	return string.format("VO_%s_%s_%d", legendId or "Default", key, index)
end

-- Picks a line index at random, never the one used last (lastIndex).
function PingLines.pick(
	legendId: string?,
	key: string,
	random: Random,
	lastIndex: number?
): (string?, number?)
	local lines = PingLines.list(legendId, key)
	local count = #lines
	if count == 0 then
		return nil, nil
	end
	local index = random:NextInteger(1, count)
	if count > 1 and index == lastIndex then
		index = index % count + 1
	end
	return lines[index], index
end

-- Removes rich-text angle brackets and control characters, caps the length.
function PingLines.sanitize(text: any, maxLength: number?): string
	if type(text) ~= "string" then
		return ""
	end
	local clean = string.gsub(text, "[<>%c]", "")
	return string.sub(clean, 1, maxLength or 32)
end

function PingLines.format(line: string, item: string?): string
	local name = PingLines.sanitize(item or "item", 32)
	return (string.gsub(line, "{item}", function()
		return name
	end))
end

return PingLines
