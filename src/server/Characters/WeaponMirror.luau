--[[
	WeaponMirror

	Mirrors each player's equipped weapon (the AmmoLedger's `equipped`) onto
	their character as attribute `DLWeapon` ("" = nothing held), so every client
	can draw the third-person gun and pose the arms (spec 10 task C4).

	Visual only: nothing in gameplay reads it. It is polled a few times a second
	instead of hooked into each equip path (client Equip, loot pickup/drop, death
	box, loadout reset), so a new path can never forget to update it; a
	SetAttribute with the same value does not replicate again.
	Nothing is held while downed, reviving, in the dropship or skydiving.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local WeaponMirror = {}
WeaponMirror.Attribute = "DLWeapon"
WeaponMirror.Interval = 0.2

-- What `DLWeapon` should say for a character with this ledger state.
function WeaponMirror.valueFor(character: Instance, equipped: any): string
	local flags = MatchShared.CharacterAttributes
	if
		character:GetAttribute(flags.InShip) == true
		or character:GetAttribute(flags.Skydiving) == true
		or character:GetAttribute("DriftlineDowned") == true
		or character:GetAttribute("DriftlineReviving") == true
	then
		return ""
	end
	return if type(equipped) == "string" then equipped else ""
end

-- Writes the attribute when it changed. Returns true if it did.
function WeaponMirror.sync(character: Instance, equipped: any): boolean
	local value = WeaponMirror.valueFor(character, equipped)
	if character:GetAttribute(WeaponMirror.Attribute) == value then
		return false
	end
	character:SetAttribute(WeaponMirror.Attribute, value)
	return true
end

-- getLedger(player) -> ledger or nil (GunplayServer.getLedger).
function WeaponMirror.start(getLedger: (Player) -> any?)
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if character then
					local ledger = getLedger(player)
					WeaponMirror.sync(character, if ledger then ledger.equipped else nil)
				end
			end
			task.wait(WeaponMirror.Interval)
		end
	end)
end

return WeaponMirror
