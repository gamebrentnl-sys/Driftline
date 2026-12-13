--[[
	WeaponStateMachine

	The local player's weapon state, in one place, with explicit transitions.
	Pure Luau (no Roblox types): time is passed in, events go to an `emit`
	callback, so it can be unit-tested headless (see tests/gunplay).

	States
	  Unequipped  no weapon in hand (spawn, before the first equip)
	  Equipping   drawing the weapon; can't fire, aim, reload or inspect
	  Idle        ready
	  Firing      trigger held and shooting (back to Idle when released)
	  Reloading   reload running; ammo is granted at the MagIn marker
	  Inspecting  looking at the weapon; any action cancels it
	  Disabled    dead, mantling, or otherwise unable to use the weapon

	Aiming and sprinting are not states: you can aim while firing, and sprint
	while reloading (like Apex). They are flags the controller checks.

	Transitions (anything not listed is refused with a reason)
	  equip      any state except Disabled -> Equipping (cancels reload/inspect)
	  (timer)    Equipping -> Idle after the draw time
	  fire       Idle | Firing | Inspecting -> Firing (needs ammo; Inspecting is cancelled)
	  stopFire   Firing -> Idle
	  reload     Idle | Firing | Inspecting -> Reloading (not when the mag is full)
	  (timer)    Reloading -> Idle at the end; markers MagOut, MagIn (ammo), Charge (empty only), Done
	  inspect    Idle -> Inspecting
	  (timer)    Inspecting -> Idle
	  disable    any -> Disabled (cancels reload/inspect; remembers the weapon)
	  enable     Disabled -> Equipping (re-draw) or Unequipped

	Guarantees
	  - one reload at a time; a second reload request is refused
	  - ammo is granted once per reload, only at MagIn; an interrupted reload
	    before MagIn grants nothing, one interrupted after MagIn keeps the ammo
	  - no firing while Equipping, Reloading, Disabled or with an empty mag
	  - firing consumes exactly one round per shot
]]

export type WeaponStats = {
	MagSize: number,
	AmmoType: string?,
	TacticalReload: number,
	EmptyReload: number,
	ReloadAmmoAt: number,
	DrawTime: number,
	InspectTime: number?,
	ReloadMarkers: { [string]: number }?,
}

export type Emit = (name: string, data: { [string]: any }) -> ()

local WeaponStateMachine = {}
WeaponStateMachine.__index = WeaponStateMachine

local DEFAULT_INSPECT_TIME = 2.6

function WeaponStateMachine.new(getStats: (weaponId: string) -> WeaponStats, emit: Emit?)
	local self = setmetatable({}, WeaponStateMachine)
	self._getStats = getStats
	self._emit = emit or function() end
	self.state = "Unequipped"
	self.weaponId = nil :: string?
	self.ammo = {} :: { [string]: number }
	-- Reserve ammo per ammo type (client mirror of the server inventory). While
	-- infiniteReserve is true (training, lobby) reloads never run dry.
	self.reserve = {} :: { [string]: number }
	self.infiniteReserve = true
	self._equipEnd = 0
	self._equippedBefore = {} :: { [string]: boolean }
	self._reload = nil :: {
		start: number,
		duration: number,
		empty: boolean,
		markers: { any },
		nextMarker: number,
		gaveAmmo: boolean,
	}?
	self._inspectEnd = 0
	self._inspectDuration = 0
	self._disabledWeapon = nil :: string?
	self.shotIndex = 0
	return self
end

function WeaponStateMachine:_setState(state: string)
	if state == self.state then
		return
	end
	local previous = self.state
	self.state = state
	self._emit("StateChanged", { state = state, previous = previous, weaponId = self.weaponId })
end

function WeaponStateMachine:stats(): WeaponStats?
	return if self.weaponId then self._getStats(self.weaponId) else nil
end

function WeaponStateMachine:ammoOf(weaponId: string): number
	local ammo = self.ammo[weaponId]
	if ammo == nil then
		ammo = self._getStats(weaponId).MagSize
		self.ammo[weaponId] = ammo
	end
	return ammo
end

-- Fills every known magazine (respawn).
function WeaponStateMachine:refill(weaponIds: { string })
	for _, weaponId in weaponIds do
		self.ammo[weaponId] = self._getStats(weaponId).MagSize
	end
end

-- Sets ammo directly (server correction). Clamped to the magazine.
function WeaponStateMachine:setAmmo(weaponId: string, ammo: number)
	self.ammo[weaponId] = math.clamp(math.floor(ammo), 0, self._getStats(weaponId).MagSize)
end

-- ─── Interruptions ──────────────────────────────────────────────────────────
function WeaponStateMachine:setInfiniteReserve(infinite: boolean)
	self.infiniteReserve = infinite
end

-- Mirrors the server's reserve for one ammo type (display and reload gating).
function WeaponStateMachine:setReserve(ammoType: string, amount: number)
	self.reserve[ammoType] = math.max(0, math.floor(amount))
end

function WeaponStateMachine:reserveOf(ammoType: string): number
	return self.reserve[ammoType] or 0
end

function WeaponStateMachine:_reserveFor(weaponId: string): (string?, boolean)
	local ammoType = self._getStats(weaponId).AmmoType
	return ammoType, self.infiniteReserve or ammoType == nil
end

function WeaponStateMachine:_cancelReload(reason: string)
	if self._reload then
		self._reload = nil
		self._emit("ReloadInterrupted", { weaponId = self.weaponId, reason = reason })
	end
end

function WeaponStateMachine:_cancelInspect(interrupted: boolean)
	if self.state == "Inspecting" then
		self._emit("InspectEnd", { weaponId = self.weaponId, interrupted = interrupted })
	end
end

-- ─── Actions ────────────────────────────────────────────────────────────────
function WeaponStateMachine:equip(weaponId: string, now: number): (boolean, string?)
	if self.state == "Disabled" then
		self._disabledWeapon = weaponId -- remembered for when we come back
		return false, "disabled"
	end
	if weaponId == self.weaponId and self.state ~= "Unequipped" then
		return false, "already equipped"
	end
	self:_cancelReload("Swap")
	self:_cancelInspect(true)
	if self.weaponId then
		self._emit("Holster", { weaponId = self.weaponId })
	end
	self.weaponId = weaponId
	self.shotIndex = 0
	local stats = self._getStats(weaponId)
	self:ammoOf(weaponId)
	local firstDraw = not self._equippedBefore[weaponId]
	self._equippedBefore[weaponId] = true
	self._equipEnd = now + stats.DrawTime
	self:_setState("Equipping")
	self._emit("Equip", { weaponId = weaponId, drawTime = stats.DrawTime, firstDraw = firstDraw })
	return true, nil
end

-- Can a shot be fired right now? (does not change state)
function WeaponStateMachine:canFire(): (boolean, string?)
	local state = self.state
	if state ~= "Idle" and state ~= "Firing" and state ~= "Inspecting" then
		return false, state
	end
	if not self.weaponId or self:ammoOf(self.weaponId) <= 0 then
		return false, "empty"
	end
	return true, nil
end

-- Records one shot. Returns false (and why) if it isn't allowed.
function WeaponStateMachine:fire(now: number): (boolean, string?)
	local ok, reason = self:canFire()
	if not ok then
		if reason == "empty" and self.weaponId then
			self._emit("Empty", { weaponId = self.weaponId })
		end
		return false, reason
	end
	local _ = now
	local weaponId = self.weaponId :: string
	self:_cancelInspect(true)
	self.ammo[weaponId] -= 1
	self.shotIndex += 1
	self:_setState("Firing")
	local left = self.ammo[weaponId]
	self._emit(
		"Fire",
		{ weaponId = weaponId, shotIndex = self.shotIndex, ammoLeft = left, lastRound = left == 0 }
	)
	return true, nil
end

function WeaponStateMachine:stopFire()
	if self.state == "Firing" then
		self:_setState("Idle")
	end
end

-- Starts the recoil pattern over (called when the trigger has been released long enough).
function WeaponStateMachine:resetSpray()
	self.shotIndex = 0
end

function WeaponStateMachine:reload(now: number): (boolean, string?)
	local state = self.state
	if state == "Reloading" then
		return false, "already reloading"
	end
	if state ~= "Idle" and state ~= "Firing" and state ~= "Inspecting" then
		return false, state
	end
	local weaponId = self.weaponId :: string
	local stats = self._getStats(weaponId)
	local ammo = self:ammoOf(weaponId)
	if ammo >= stats.MagSize then
		return false, "full"
	end
	local ammoType, infinite = self:_reserveFor(weaponId)
	if not infinite and (self.reserve[ammoType :: string] or 0) <= 0 then
		return false, "no reserve"
	end
	self:_cancelInspect(true)
	local empty = ammo == 0
	local duration = if empty then stats.EmptyReload else stats.TacticalReload

	-- Markers in time order. MagIn always sits at ReloadAmmoAt (when ammo is granted).
	local markerTimes = stats.ReloadMarkers or {}
	local markers = {
		{ name = "MagOut", at = markerTimes.MagOut or math.min(0.15, stats.ReloadAmmoAt * 0.5) },
		{ name = "MagIn", at = stats.ReloadAmmoAt },
	}
	if empty then
		table.insert(
			markers,
			{ name = "Charge", at = markerTimes.Charge or math.min(0.9, stats.ReloadAmmoAt + 0.12) }
		)
	end
	table.insert(markers, { name = "Done", at = 1 })
	table.sort(markers, function(a, b)
		return a.at < b.at
	end)

	self._reload = {
		start = now,
		duration = duration,
		empty = empty,
		markers = markers,
		nextMarker = 1,
		gaveAmmo = false,
	}
	self.shotIndex = 0
	self:_setState("Reloading")
	self._emit("ReloadStart", { weaponId = weaponId, duration = duration, empty = empty })
	return true, nil
end

function WeaponStateMachine:inspect(now: number): (boolean, string?)
	if self.state ~= "Idle" then
		return false, self.state
	end
	local stats = self:stats() :: WeaponStats
	self._inspectDuration = stats.InspectTime or DEFAULT_INSPECT_TIME
	self._inspectEnd = now + self._inspectDuration
	self:_setState("Inspecting")
	self._emit("InspectStart", { weaponId = self.weaponId, duration = self._inspectDuration })
	return true, nil
end

-- Cancels an inspect because of another action (aiming, sprinting into a slide...).
function WeaponStateMachine:cancelInspect()
	if self.state == "Inspecting" then
		self:_cancelInspect(true)
		self:_setState("Idle")
	end
end

-- Puts the weapon away (fists). Cancels reload and inspect; `equip` brings a weapon back.
function WeaponStateMachine:unequip()
	if self.state == "Disabled" then
		self._disabledWeapon = nil
		return
	end
	self:_cancelReload("Unequip")
	self:_cancelInspect(true)
	if self.weaponId then
		self._emit("Holster", { weaponId = self.weaponId })
	end
	self.weaponId = nil
	self.shotIndex = 0
	self:_setState("Unequipped")
end

function WeaponStateMachine:disable(reason: string)
	if self.state == "Disabled" then
		return
	end
	self:_cancelReload(reason)
	self:_cancelInspect(true)
	self._disabledWeapon = self.weaponId
	self:_setState("Disabled")
end

function WeaponStateMachine:enable(now: number)
	if self.state ~= "Disabled" then
		return
	end
	local weaponId = self._disabledWeapon
	self._disabledWeapon = nil
	if weaponId then
		-- Re-draw the weapon (short), like coming out of a mantle.
		self:_setState("Unequipped")
		self.weaponId = nil
		self:equip(weaponId, now)
	else
		self:_setState("Unequipped")
	end
end

-- ─── Timers ─────────────────────────────────────────────────────────────────
function WeaponStateMachine:update(now: number)
	local state = self.state
	if state == "Equipping" and now >= self._equipEnd then
		self:_setState("Idle")
	elseif state == "Inspecting" and now >= self._inspectEnd then
		self._emit("InspectEnd", { weaponId = self.weaponId, interrupted = false })
		self:_setState("Idle")
	elseif state == "Reloading" and self._reload then
		local reload = self._reload
		local progress = (now - reload.start) / reload.duration
		while reload.nextMarker <= #reload.markers and progress >= reload.markers[reload.nextMarker].at do
			local marker = reload.markers[reload.nextMarker]
			reload.nextMarker += 1
			if marker.name == "MagIn" and not reload.gaveAmmo then
				reload.gaveAmmo = true
				local weaponId = self.weaponId :: string
				local magSize = self._getStats(weaponId).MagSize
				local ammoType, infinite = self:_reserveFor(weaponId)
				if infinite then
					self.ammo[weaponId] = magSize
				else
					local have = self.reserve[ammoType :: string] or 0
					local take = math.min(magSize - (self.ammo[weaponId] or 0), have)
					self.ammo[weaponId] = (self.ammo[weaponId] or 0) + take
					self.reserve[ammoType :: string] = have - take
				end
			end
			self._emit("ReloadMarker", { weaponId = self.weaponId, marker = marker.name })
		end
		if progress >= 1 then
			self._reload = nil
			self:_setState("Idle")
		end
	end
end

-- ─── Read-only views for the viewmodel and HUD ──────────────────────────────
function WeaponStateMachine:reloadProgress(now: number): (number?, boolean)
	local reload = self._reload
	if not reload then
		return nil, false
	end
	return math.clamp((now - reload.start) / reload.duration, 0, 1), reload.empty
end

function WeaponStateMachine:drawProgress(now: number): number
	if self.state ~= "Equipping" then
		return 1
	end
	local stats = self:stats()
	if not stats or stats.DrawTime <= 0 then
		return 1
	end
	return math.clamp(1 - (self._equipEnd - now) / stats.DrawTime, 0, 1)
end

function WeaponStateMachine:inspectProgress(now: number): number?
	if self.state ~= "Inspecting" or self._inspectDuration <= 0 then
		return nil
	end
	return math.clamp(1 - (self._inspectEnd - now) / self._inspectDuration, 0, 1)
end

return WeaponStateMachine
