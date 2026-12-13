--[[
	AudioEvents

	A tiny client-side signal bus so gameplay code can tell the audio system
	what happened without depending on it. Emitting with nobody listening does
	nothing, so other systems can call this freely (and the audio system can be
	turned off without touching them).

	  AudioEvents.emit("WeaponFire", { weaponId = "Kestrel" })
	  local disconnect = AudioEvents.on("WeaponFire", function(payload) ... end)

	Events the audio system listens to (payload fields in braces):
	  WeaponFire       { weaponId }                    local shot (first person)
	  WeaponReload     { weaponId, empty, duration }   reload started
	  WeaponReloadCancel { weaponId }
	  WeaponEquip      { weaponId }
	  WeaponDryFire    { weaponId }                    trigger on an empty mag
	  WeaponFireMode   { weaponId, mode }
	  WeaponClipEvent  { weaponId, name }              viewmodel clip beat (MagSlap, ChargeRelease, ...)
	  AbilityCast      { slot, abilityId, legendId }   local cast (predicted)
	  Ui               { name }                        see UiSounds
	  Music            { name? }                       see Music (nil name = stop)
]]

local AudioEvents = {}

type Listener = (payload: any) -> ()

local listeners: { [string]: { Listener } } = {}

function AudioEvents.on(name: string, callback: Listener): () -> ()
	local list = listeners[name]
	if not list then
		list = {}
		listeners[name] = list
	end
	table.insert(list, callback)
	return function()
		local index = table.find(list, callback)
		if index then
			table.remove(list, index)
		end
	end
end

function AudioEvents.emit(name: string, payload: any?)
	local list = listeners[name]
	if not list then
		return
	end
	for _, callback in table.clone(list) do
		-- Audio must never break gameplay code that emits.
		local ok, err = pcall(callback, payload or {})
		if not ok then
			warn("[Audio] " .. name .. " handler failed: " .. tostring(err))
		end
	end
end

return AudioEvents
