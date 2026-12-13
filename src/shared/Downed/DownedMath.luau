--[[
	DownedMath

	Pure rules for knockdowns, revives and banners. No engine calls, so the unit
	tests can run every case. Statuses of a squad member:
	  "standing"  alive and not downed
	  "downed"    alive, crawling, bleeding out
	  "dead"      dead, a banner may bring them back
	  "out"       gone for good
]]

local DownedMath = {}

export type Status = "standing" | "downed" | "dead" | "out"

-- Seconds of bleedout for the player's Nth knock (1-based). Later knocks reuse the last entry.
function DownedMath.bleedoutSeconds(seconds: { number }, knockCount: number): number
	local index = math.clamp(math.floor(knockCount), 1, #seconds)
	return seconds[index]
end

-- How many members are standing, optionally ignoring one (the character being hit).
function DownedMath.standingCount(statuses: { Status }, exceptIndex: number?): number
	local count = 0
	for index, status in statuses do
		if index ~= exceptIndex and status == "standing" then
			count += 1
		end
	end
	return count
end

-- Lethal damage downs a character only if some other squadmate is standing.
function DownedMath.canDown(statuses: { Status }, selfIndex: number): boolean
	return DownedMath.standingCount(statuses, selfIndex) >= 1
end

-- Members that must die when nobody is standing any more: every downed one.
function DownedMath.wipeTargets(statuses: { Status }): { number }
	local targets = {}
	if DownedMath.standingCount(statuses) > 0 then
		return targets
	end
	for index, status in statuses do
		if status == "downed" then
			table.insert(targets, index)
		end
	end
	return targets
end

-- True when nobody on the squad is standing and nobody is downed any more (squad is out).
function DownedMath.squadOut(statuses: { Status }): boolean
	for _, status in statuses do
		if status == "standing" or status == "downed" then
			return false
		end
	end
	return true
end

-- 0-1 progress of a hold that started at startedAt.
function DownedMath.holdProgress(startedAt: number, now: number, duration: number): number
	if duration <= 0 then
		return 1
	end
	return math.clamp((now - startedAt) / duration, 0, 1)
end

-- A hold that finishes earlier than duration - tolerance is not a real hold.
function DownedMath.holdComplete(startedAt: number, now: number, duration: number, tolerance: number): boolean
	return now - startedAt >= duration - tolerance
end

function DownedMath.bannerExpired(diedAt: number, now: number, window: number): boolean
	return now - diedAt >= window
end

-- Bleedout pause: while being revived the end time slides later by the paused time.
function DownedMath.extendEnd(endsAt: number, pausedFor: number): number
	return endsAt + math.max(pausedFor, 0)
end

-- Remaining bleedout seconds, never negative.
function DownedMath.remaining(endsAt: number, now: number): number
	return math.max(endsAt - now, 0)
end

-- True when the person may still be respawned by a beacon.
function DownedMath.canRespawn(respawnsUsed: number, maxRespawns: number): boolean
	return respawnsUsed < maxRespawns
end

return DownedMath
