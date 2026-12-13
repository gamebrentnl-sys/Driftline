--[[
	WeaponEvents

	A tiny event bus for the local player's weapon. Gunplay fires events here;
	the viewmodel, HUD, audio and effects listen, so they never need to read
	gunplay's internals. Every event passes one data table.

	  local WeaponEvents = require(script.Parent.WeaponEvents)
	  local disconnect = WeaponEvents.connect("Fire", function(data) ... end)

	Events (data fields)
	  StateChanged       state, previous, weaponId
	                     states: Unequipped, Equipping, Idle, Firing, Reloading,
	                     Inspecting, Disabled (see WeaponStateMachine)
	  Equip              weaponId, drawTime, firstDraw
	  Holster            weaponId
	  Fire               weaponId, shotIndex, ammoLeft, lastRound   (same frame as the shot)
	  Empty              weaponId                                   (trigger pulled on an empty mag)
	  ReloadStart        weaponId, duration, empty
	  ReloadMarker       weaponId, marker = "MagOut" | "MagIn" | "Charge" | "Done"
	                     MagIn is when ammo is granted; Charge only on empty reloads
	  ReloadInterrupted  weaponId, reason ("Swap", "Death", ...)
	  AdsChanged         weaponId, aiming
	  InspectStart       weaponId, duration
	  InspectEnd         weaponId, interrupted
	  AttachmentsChanged weaponId, attachments ({ [slot] = attachmentId })
	  HitConfirmed       confirms (server-confirmed hits, see GunplayServer)
	  Rejected           weaponId?, reason, count (server refused shots or hits)
	  RangeTargetHit     part, position, weapon, distance, zone   (your own bullet hit a
	                     range plate/silhouette tagged DriftlineRangeTarget; client-only,
	                     the server never hears about it. weapon = effective stats table,
	                     distance in studs from the bullet origin, zone "Head" | "Body")
]]

local WeaponEvents = {}

local listeners: { [string]: { (any) -> () } } = {}

function WeaponEvents.connect(name: string, callback: (any) -> ()): () -> ()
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

function WeaponEvents.fire(name: string, data: any)
	local list = listeners[name]
	if not list then
		return
	end
	-- Copy so a listener can disconnect itself while we iterate.
	for _, callback in table.clone(list) do
		local ok, err = pcall(callback, data)
		if not ok then
			warn(string.format("[WeaponEvents] %s listener error: %s", name, tostring(err)))
		end
	end
end

return WeaponEvents
