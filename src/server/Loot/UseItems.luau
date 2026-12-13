--[[
	UseItems (server)

	Timed consumables: Patch and Field kit heal, Cell and Battery restore shield. The
	server owns the timer. The count only goes down when the effect applies, and the
	client sees progress through two character attributes:
	  DriftlineUsing       item id being used (nil when idle)
	  DriftlineUseEndsAt   server time the effect lands

	Cancelled by: Use(nil) from the client, switching weapon, firing, dying, the match
	flags that forbid it (ship, skydive), the item vanishing, or starting another use.
	Moving is allowed (the client slows itself to LootConfig.Use.MoveSpeedMultiplier).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)
local LootConfig = require(ReplicatedStorage.Shared.Loot.LootConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local GunplayServer = require(script.Parent.Parent.Gunplay.GunplayServer)
local Inventory = require(script.Parent.Inventory)

local UseItems = {}

type Use = {
	id: string,
	endsAt: number,
	weapon: string?,
	ammo: number,
	token: number,
}

local uses: { [Player]: Use } = {}
local tokenCounter = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- What would this item do right now? 0 = nothing to gain.
local function gain(character: Model, id: string): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return 0
	end
	local rule = LootConfig.Use[id]
	local def = ItemCatalog.get(id)
	if not rule or not def then
		return 0
	end
	local missingHealth = humanoid.MaxHealth - humanoid.Health
	local shield, max = Combat.getShield(character)
	local missingShield = max - shield
	if def.Kind == "Heal" then
		return missingHealth
	end
	return missingShield
end

local function ledgerSignature(player: Player): (string?, number)
	local ledger = GunplayServer.getLedger(player)
	if not ledger then
		return nil, 0
	end
	local equipped = ledger.equipped
	return equipped, if equipped then ledger.ammo[equipped] or 0 else 0
end

local function clearAttributes(player: Player)
	local character = player.Character
	if character then
		character:SetAttribute("DriftlineUsing", nil)
		character:SetAttribute("DriftlineUseEndsAt", nil)
	end
end

function UseItems.isUsing(player: Player): boolean
	return uses[player] ~= nil
end

function UseItems.cancel(player: Player, _reason: string?)
	if uses[player] then
		uses[player] = nil
		clearAttributes(player)
	end
end

local function finish(player: Player, use: Use)
	if uses[player] ~= use then
		return
	end
	uses[player] = nil
	clearAttributes(player)
	local character = player.Character
	if not character or not Combat.isAlive(character) or Inventory.countOf(player, use.id) < 1 then
		return
	end
	local rule = LootConfig.Use[use.id]
	local def = ItemCatalog.get(use.id) :: ItemCatalog.Item
	if gain(character, use.id) <= 0 then
		return -- already full: nothing is spent
	end
	if not Inventory.consume(player, use.id) then
		return
	end
	if def.Kind == "Heal" then
		local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		Combat.heal(character, if rule.HealFull then humanoid.MaxHealth else rule.Heal)
	else
		local _, max = Combat.getShield(character)
		Combat.addShield(character, if rule.ShieldFull then max else rule.Shield)
	end
end

-- Returns true if the use started. Reason strings are for logs and Feedback.
function UseItems.start(player: Player, id: string): (boolean, string?)
	local character = player.Character
	if not character or not Combat.isAlive(character) then
		return false, "Dead"
	end
	local def = ItemCatalog.get(id)
	if not def or not def.Usable then
		return false, "NotUsable"
	end
	local flags = MatchShared.CharacterAttributes
	if character:GetAttribute(flags.InShip) == true or character:GetAttribute(flags.Skydiving) == true then
		return false, "NotAllowed"
	end
	if uses[player] then
		return false, "Busy"
	end
	if Inventory.countOf(player, id) < 1 then
		return false, "Missing"
	end
	if gain(character, id) <= 0 then
		return false, "NothingToHeal"
	end
	tokenCounter += 1
	local weapon, ammo = ledgerSignature(player)
	local use: Use = {
		id = id,
		endsAt = now() + (def.UseTime :: number),
		weapon = weapon,
		ammo = ammo,
		token = tokenCounter,
	}
	uses[player] = use
	character:SetAttribute("DriftlineUsing", id)
	character:SetAttribute("DriftlineUseEndsAt", use.endsAt)
	task.spawn(function()
		while uses[player] == use do
			if now() >= use.endsAt then
				finish(player, use)
				return
			end
			local char = player.Character
			if not char or not Combat.isAlive(char) then
				UseItems.cancel(player, "died")
				return
			end
			local flagsNow = MatchShared.CharacterAttributes
			if
				char:GetAttribute(flagsNow.InShip) == true
				or char:GetAttribute(flagsNow.Skydiving) == true
			then
				UseItems.cancel(player, "ship")
				return
			end
			-- switching weapon or pulling the trigger cancels
			local w, a = ledgerSignature(player)
			if w ~= use.weapon or a < use.ammo then
				UseItems.cancel(player, "weapon")
				return
			end
			task.wait(0.1)
		end
	end)
	return true, nil
end

function UseItems.forget(player: Player)
	uses[player] = nil
end

return UseItems
