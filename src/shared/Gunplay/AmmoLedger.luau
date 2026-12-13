--[[
	AmmoLedger

	The server's record of one player's weapons: which one is equipped, how many
	rounds are in each magazine, whether a reload is running, and how fast they
	have been firing. Pure Luau (time passed in) so the anti-exploit rules can be
	unit-tested headless (see tests/gunplay).

	Reserve ammo (loot spec 02): `reserve[ammoType]` is the player's spare ammo. While
	`infiniteReserve` is true (the default; training, lobby, Studio) reloads always fill
	the magazine. In a match the inventory turns it off, a reload takes
	min(missing rounds, reserve) at MagIn and a reload with an empty reserve is refused.

	Rules
	  - Firing needs: the weapon equipped, drawn, not mid-reload, a round in the
	    mag, and a fire rate within tolerance (shots counted over the last second).
	  - A reload grants ammo once, at its MagIn point (minus a latency tolerance).
	    Swapping weapons cancels it; if MagIn already passed, the ammo stays
	    (the client sees the same thing).
	  - Asking to reload twice, or with a full mag, does nothing.
	  - Magazine size comes from the weapon's effective stats (attachments).
]]

export type Stats = {
	MagSize: number,
	AmmoType: string?,
	TacticalReload: number,
	EmptyReload: number,
	ReloadAmmoAt: number,
	DrawTime: number,
	RPM: number,
}

local AmmoLedger = {}
AmmoLedger.__index = AmmoLedger

--[[
	getStats(weaponId) -> effective stats or nil (unknown weapon)
	tolerance: seconds of latency allowance on draw and reload timers
	fireRateTolerance: multiplier on the allowed shots per second
]]
function AmmoLedger.new(
	getStats: (string) -> Stats?,
	loadout: { string },
	tolerance: number,
	fireRateTolerance: number
)
	local self = setmetatable({}, AmmoLedger)
	self._getStats = getStats
	self._tolerance = tolerance
	self._fireRateTolerance = fireRateTolerance
	self.ammo = {} :: { [string]: number }
	for _, weaponId in loadout do
		local stats = getStats(weaponId)
		if stats then
			self.ammo[weaponId] = stats.MagSize
		end
	end
	self.equipped = loadout[1]
	self.reserve = {} :: { [string]: number }
	self.infiniteReserve = true
	self.reloadWeapon = nil :: string?
	self.reloadReadyAt = 0
	self.drawReadyAt = 0
	self._recentShots = {} :: { number }
	return self
end

function AmmoLedger:has(weaponId: string): boolean
	return self.ammo[weaponId] ~= nil
end

-- Reserve ammo of one type (inventory is the source of truth; this is its mirror).
function AmmoLedger:setReserve(ammoType: string, amount: number)
	self.reserve[ammoType] = math.max(0, math.floor(amount))
end

function AmmoLedger:reserveOf(ammoType: string): number
	return self.reserve[ammoType] or 0
end

function AmmoLedger:grantAmmo(ammoType: string, amount: number)
	self.reserve[ammoType] = (self.reserve[ammoType] or 0) + math.max(0, math.floor(amount))
end

-- Replaces the weapon list. Weapons that stay keep their magazine; new ones get
-- mags[weaponId] (rounds) or a full magazine. Equipped weapon stays if still held.
function AmmoLedger:setLoadout(loadout: { string }, mags: { [string]: number }?)
	local old = self.ammo
	self.ammo = {}
	for _, weaponId in loadout do
		local stats = self._getStats(weaponId)
		if stats then
			local mag = old[weaponId] or (mags and mags[weaponId]) or stats.MagSize
			self.ammo[weaponId] = math.clamp(math.floor(mag), 0, stats.MagSize)
		end
	end
	if self.equipped and self.ammo[self.equipped] == nil then
		self.equipped = nil
		self.reloadWeapon = nil
	end
end

function AmmoLedger:_settleReload(now: number)
	if self.reloadWeapon and now >= self.reloadReadyAt then
		local weaponId = self.reloadWeapon
		local stats = self._getStats(weaponId)
		if stats then
			local ammoType = stats.AmmoType
			if self.infiniteReserve or ammoType == nil then
				self.ammo[weaponId] = stats.MagSize
			else
				local have = self.reserve[ammoType] or 0
				local take = math.min(stats.MagSize - (self.ammo[weaponId] or 0), have)
				self.ammo[weaponId] = (self.ammo[weaponId] or 0) + take
				self.reserve[ammoType] = have - take
			end
		end
		self.reloadWeapon = nil
	end
end

-- Applies a finished reload now (the ledger is otherwise lazy). Call before reading reserves.
function AmmoLedger:settle(now: number)
	self:_settleReload(now)
end

-- extraTolerance: the player's ping, added to the fixed tolerance.
function AmmoLedger:equip(weaponId: string, now: number, extraTolerance: number): boolean
	if not self:has(weaponId) then
		return false
	end
	self:_settleReload(now)
	self.reloadWeapon = nil -- a swap cancels a reload that hasn't reached MagIn
	self.equipped = weaponId
	local stats = self._getStats(weaponId) :: Stats
	self.drawReadyAt = now + stats.DrawTime - self._tolerance - extraTolerance
	return true
end

function AmmoLedger:reload(weaponId: string, now: number, extraTolerance: number): boolean
	if weaponId ~= self.equipped then
		return false
	end
	self:_settleReload(now)
	local stats = self._getStats(weaponId)
	if not stats or self.reloadWeapon then
		return false
	end
	local ammo = self.ammo[weaponId]
	if ammo >= stats.MagSize then
		return false
	end
	if not self.infiniteReserve and stats.AmmoType and (self.reserve[stats.AmmoType] or 0) <= 0 then
		return false
	end
	local duration = if ammo > 0 then stats.TacticalReload else stats.EmptyReload
	self.reloadWeapon = weaponId
	self.reloadReadyAt = now + duration * stats.ReloadAmmoAt - self._tolerance - extraTolerance
	return true
end

-- Tries to spend one round. Returns ok and, when refused, why.
function AmmoLedger:fire(weaponId: string, now: number): (boolean, string?)
	if weaponId ~= self.equipped then
		return false, "not equipped"
	end
	if now < self.drawReadyAt then
		return false, "still drawing"
	end
	self:_settleReload(now)
	if self.reloadWeapon == weaponId then
		return false, "reloading"
	end
	if (self.ammo[weaponId] or 0) <= 0 then
		return false, "empty"
	end
	local stats = self._getStats(weaponId) :: Stats
	local recent = self._recentShots
	while #recent > 0 and now - recent[1] > 1 do
		table.remove(recent, 1)
	end
	local allowed = math.floor(stats.RPM / 60 * self._fireRateTolerance) + 2
	if #recent >= allowed then
		return false, "fire rate"
	end
	table.insert(recent, now)
	self.ammo[weaponId] -= 1
	return true, nil
end

-- Attachments changed the magazine size: clamp what's loaded to the new size.
function AmmoLedger:clampToMag(weaponId: string)
	local stats = self._getStats(weaponId)
	if stats and self.ammo[weaponId] then
		self.ammo[weaponId] = math.min(self.ammo[weaponId], stats.MagSize)
	end
end

return AmmoLedger
