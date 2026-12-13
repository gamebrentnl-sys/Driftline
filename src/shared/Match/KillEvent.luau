--[[
	KillEvent

	The structured kill-feed line the server sends for knockdowns and
	eliminations (MatchShared.Events.Kill), and the pure rules that build it.
	No Instances, no remotes: only strings, numbers and tables, so the rules are
	unit-tested headless (tests/specs/KillEvent.spec.luau).

	Payload (all fields plain data, built on the server from real combat state):
	  victim         display name
	  victimUserId   number?           nil for a dummy
	  killer         display name?     nil for the ring, bleedout, a reset or an unknown cause
	  killerUserId   number?
	  weaponId       string?           a GunplayConfig weapon id, only with a killer
	  kind           "kill"            a standing player (or one with no knock) was eliminated
	                 "knock"           the victim went down
	                 "finish"          a downed victim was finished off
	                 "ring"            the ring took the victim
	  headshot       boolean           the lethal or knocking shot was a headshot
	  knock          boolean           true for kind "knock" (same as kind == "knock")

	Server-authoritative: only the server builds these. A client takes the line
	through KillEvent.sanitize before it draws anything.
]]

local KillEvent = {}

KillEvent.Kinds = { kill = true, knock = true, finish = true, ring = true }

-- Damage credit older than this (seconds) does not name a killer (a reset
-- long after the last shot is not that shooter's kill).
KillEvent.CreditWindow = 10

local MAX_NAME_LENGTH = 40
local MAX_WEAPON_LENGTH = 32

--[[
	Which kind of line is this?
	  source     the damage source that finished the victim ("Weapon", "Ring", "Bleedout", ...)
	  knocked    the victim was downed by this damage (lethal damage became a knockdown)
	  wasDowned  the victim was already downed when the damage landed
	  ringCause  MatchService decided it was a ring death
]]
function KillEvent.kindFor(source: string?, knocked: boolean, wasDowned: boolean, ringCause: boolean): string
	if knocked then
		return "knock"
	end
	if ringCause or source == "Ring" then
		return "ring"
	end
	if wasDowned and source == "Weapon" then
		return "finish"
	end
	return "kill"
end

local function cleanName(value: any): string?
	if type(value) ~= "string" or #value == 0 then
		return nil
	end
	return string.sub(value, 1, MAX_NAME_LENGTH)
end

local function cleanUserId(value: any): number?
	if type(value) == "number" and value == value and value >= 1 and value % 1 == 0 and value < 2 ^ 53 then
		return value
	end
	return nil
end

--[[
	Builds the payload. credit = the last damage that counted for the victim:
	  { attackerName, attackerUserId, weaponId, headshot, source, wasDowned, at }
	or nil. now = server time; stale credit is ignored.
	A killer is never the victim, and the ring and bleedout never have one.
]]
export type Credit = {
	attackerName: string?,
	attackerUserId: number?,
	weaponId: string?,
	headshot: boolean?,
	source: string?,
	wasDowned: boolean?,
	at: number?,
}

function KillEvent.build(
	victimName: string,
	victimUserId: number?,
	credit: Credit?,
	knocked: boolean,
	ringCause: boolean,
	now: number
): { [string]: any }
	local usable = credit
	if usable and usable.at and now - usable.at > KillEvent.CreditWindow then
		usable = nil
	end
	local kind = KillEvent.kindFor(
		if usable then usable.source else nil,
		knocked,
		usable ~= nil and usable.wasDowned == true,
		ringCause
	)

	local hasKiller = usable ~= nil
		and usable.attackerName ~= nil
		and kind ~= "ring"
		and usable.source ~= "Bleedout"
		and usable.attackerUserId ~= victimUserId
	local event: { [string]: any } = {
		victim = cleanName(victimName) or "?",
		victimUserId = cleanUserId(victimUserId),
		kind = kind,
		headshot = hasKiller and usable ~= nil and usable.headshot == true,
		knock = kind == "knock",
	}
	if hasKiller and usable then
		event.killer = cleanName(usable.attackerName)
		event.killerUserId = cleanUserId(usable.attackerUserId)
		event.weaponId = if type(usable.weaponId) == "string"
			then string.sub(usable.weaponId, 1, MAX_WEAPON_LENGTH)
			else nil
	end
	return event
end

--[[
	Client side: validates a payload received from the network. Returns a clean
	table or nil (unknown shape: draw nothing).
]]
function KillEvent.sanitize(raw: any): { [string]: any }?
	if type(raw) ~= "table" then
		return nil
	end
	local victim = cleanName(raw.victim)
	if not victim or type(raw.kind) ~= "string" or not KillEvent.Kinds[raw.kind] then
		return nil
	end
	local event: { [string]: any } = {
		victim = victim,
		victimUserId = cleanUserId(raw.victimUserId),
		kind = raw.kind,
		headshot = raw.headshot == true,
		knock = raw.kind == "knock",
	}
	local killer = cleanName(raw.killer)
	if killer then
		event.killer = killer
		event.killerUserId = cleanUserId(raw.killerUserId)
		if type(raw.weaponId) == "string" and #raw.weaponId > 0 and #raw.weaponId <= MAX_WEAPON_LENGTH then
			event.weaponId = raw.weaponId
		end
	end
	return event
end

return KillEvent
