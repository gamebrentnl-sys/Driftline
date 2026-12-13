--[[
	RangeStats

	The dynamic stats shown while practising (docs/specs/firing-range.md 7.5).
	Pure accumulator. The client feeds it from WeaponEvents:

	  Fire          addShots(stats, pellets, t)        every pellet counts as a shot
	  HitConfirmed  addHit(stats, damage, headshot)    server-confirmed hits only
	  Equip         onEquip(stats, weaponId)           resets when the weapon changes
	  Knock event   setTtk(stats, seconds)             from the server

	Plate and carriage hits are cosmetic and never reach the server, so they
	count as shots but not as hits: only trustworthy hits are counted.
]]

local RangeStats = {}

export type Stats = {
	shots: number,
	hits: number,
	headshots: number,
	damage: number,
	ttk: number?,
	weaponId: string?,
	lastShotAt: number?,
}

function RangeStats.new(): Stats
	return { shots = 0, hits = 0, headshots = 0, damage = 0, ttk = nil, weaponId = nil, lastShotAt = nil }
end

function RangeStats.reset(stats: Stats)
	stats.shots = 0
	stats.hits = 0
	stats.headshots = 0
	stats.damage = 0
	stats.ttk = nil
	stats.lastShotAt = nil
end

function RangeStats.addShots(stats: Stats, pellets: number, t: number)
	stats.shots += math.max(1, pellets)
	stats.lastShotAt = t
end

function RangeStats.addHit(stats: Stats, damage: number, headshot: boolean)
	stats.hits += 1
	stats.damage += math.max(0, damage)
	if headshot then
		stats.headshots += 1
	end
end

function RangeStats.setTtk(stats: Stats, seconds: number)
	stats.ttk = seconds
end

-- Resets the numbers when a different weapon is equipped (optional per config).
function RangeStats.onEquip(stats: Stats, weaponId: string, resetOnChange: boolean)
	if resetOnChange and stats.weaponId ~= nil and stats.weaponId ~= weaponId then
		RangeStats.reset(stats)
	end
	stats.weaponId = weaponId
end

-- Hits can never exceed shots (a hit always belongs to a pellet).
function RangeStats.accuracy(stats: Stats): number
	if stats.shots <= 0 then
		return 0
	end
	return math.clamp(stats.hits / stats.shots, 0, 1)
end

function RangeStats.headshotRate(stats: Stats): number
	if stats.hits <= 0 then
		return 0
	end
	return math.clamp(stats.headshots / stats.hits, 0, 1)
end

local function thousands(n: number): string
	local text = tostring(math.floor(n + 0.5))
	local result = text
	repeat
		text = result
		result = string.gsub(text, "^(-?%d+)(%d%d%d)", "%1,%2")
	until result == text
	return result
end

-- "SHOTS 120 · HITS 84 · ACC 70% · HS 12% · DMG 1,260 · TTK 1.12 s"
function RangeStats.format(stats: Stats): string
	local parts = {
		string.format("SHOTS %d", stats.shots),
		string.format("HITS %d", stats.hits),
		string.format("ACC %d%%", math.floor(RangeStats.accuracy(stats) * 100 + 0.5)),
		string.format("HS %d%%", math.floor(RangeStats.headshotRate(stats) * 100 + 0.5)),
		"DMG " .. thousands(stats.damage),
	}
	if stats.ttk then
		table.insert(parts, string.format("TTK %.2f s", stats.ttk))
	end
	return table.concat(parts, " · ")
end

-- Strip opacity: full while shooting, `fadeTo` after `fadeAfter` seconds of quiet.
function RangeStats.opacity(stats: Stats, t: number, fadeAfter: number, fadeTo: number): number
	local last = stats.lastShotAt
	if last and t - last < fadeAfter then
		return 1
	end
	return fadeTo
end

return RangeStats
