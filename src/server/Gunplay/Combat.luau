--[[
	Combat

	The one place health and shields change. Other systems (ring damage, abilities,
	the match loop) should call Combat.applyDamage instead of setting
	Humanoid.Health themselves, so shields, kill credit and hit feedback stay right.

	Shields are attributes on the character Model:
	  Shield      current shield points
	  MaxShield   capacity of the current tier
	  ShieldTier  0-5 (see GunplayConfig.ShieldTiers)
	  LastDamaged server time of the last hit (for dummy regen)
	  DamageTakenMultiplier (optional) scales incoming damage (Fortified passives)
	Health is Humanoid.Health (MaxHealth from GunplayConfig).

	Combat.creditFor(character) returns who last damaged it (attacker, weapon,
	headshot, source, whether it was already downed, time) for the kill feed.

	Combat.Died fires (victimCharacter, killerPlayer?, weaponId?, info?) when damage
	from applyDamage brings health to 0.

	Knockdowns: DownedService registers a lethal interceptor (setLethalInterceptor).
	When damage would kill a character and the interceptor says "down instead", health
	is set to the downed pool, the shield is cleared, Combat.Downed fires
	(victimCharacter, killerPlayer?, weaponId?) and the result has downed = true.
	A downed character takes damage on its pool (shield bypassed); 0 is a normal death.
	Characters with the attribute DriftlineInvulnerable take no damage.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local Ballistics = require(ReplicatedStorage.Shared.Gunplay.Ballistics)
local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)

local Combat = {}

local diedEvent = Instance.new("BindableEvent")
Combat.Died = diedEvent.Event
-- Fires (victimCharacter, attackerPlayer?, damage, info) after every hit that
-- dealt damage. Used for match statistics (Match/MatchStats.luau).
local damagedEvent = Instance.new("BindableEvent")
Combat.Damaged = damagedEvent.Event
-- Fires (victimCharacter, attackerPlayer?, weaponId?, info?) when lethal damage downed a character instead.
local downedEvent = Instance.new("BindableEvent")
Combat.Downed = downedEvent.Event

-- Last damage per character, for the kill feed. Weak keys: gone with the character.
export type Credit = {
	attacker: Player?,
	weaponId: string?,
	headshot: boolean,
	source: string?,
	wasDowned: boolean,
	at: number,
}
local credits: { [Model]: Credit } = setmetatable({}, { __mode = "k" }) :: any

function Combat.creditFor(character: Model): Credit?
	return credits[character]
end

-- Decides whether lethal damage downs a character (true) or kills it (false).
-- Set by DownedService; nil means every lethal hit kills, like before.
type LethalInterceptor = (character: Model, info: DamageInfo) -> boolean
local lethalInterceptor: LethalInterceptor? = nil

function Combat.setLethalInterceptor(interceptor: LethalInterceptor?)
	lethalInterceptor = interceptor
end

export type DamageInfo = {
	attacker: Player?,
	weaponId: string?,
	zone: string?,
	headshot: boolean?,
	source: string?, -- "Weapon", "Ring", ...
	bypassShield: boolean?, -- ring damage ignores shields, like Apex
}

export type DamageResult = {
	damage: number,
	shieldDamage: number,
	healthDamage: number,
	shieldBroken: boolean,
	killed: boolean,
	downed: boolean?,
	tierBefore: number,
	shieldLeft: number,
	healthLeft: number,
}

function Combat.getShield(character: Model): (number, number, number)
	return character:GetAttribute("Shield") or 0,
		character:GetAttribute("MaxShield") or 0,
		character:GetAttribute("ShieldTier") or 0
end

-- Sets a character's shield tier. fill = true also fills it to capacity.
function Combat.setShield(character: Model, tier: number, fill: boolean?)
	local info = GunplayConfig.ShieldTiers[tier] or GunplayConfig.ShieldTiers[0]
	character:SetAttribute("ShieldTier", tier)
	character:SetAttribute("MaxShield", info.Capacity)
	local current = character:GetAttribute("Shield") or 0
	if fill then
		current = info.Capacity
	end
	character:SetAttribute("Shield", math.min(current, info.Capacity))
end

function Combat.getArmorTier(character: Model): number
	return character:GetAttribute("ShieldTier") or 0
end

-- Restores health, never above max. Returns the amount actually healed.
function Combat.heal(character: Model, amount: number): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not Combat.isAlive(character) or amount <= 0 then
		return 0
	end
	local before = humanoid.Health
	humanoid.Health = math.min(humanoid.MaxHealth, before + amount)
	return humanoid.Health - before
end

-- Restores shield, never above the armor's capacity. Returns the amount added.
function Combat.addShield(character: Model, amount: number): number
	local shield, max = Combat.getShield(character)
	if amount <= 0 or max <= 0 or not Combat.isAlive(character) then
		return 0
	end
	local new = math.min(max, shield + amount)
	character:SetAttribute("Shield", new)
	return new - shield
end

function Combat.setupCharacter(character: Model, shieldTier: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.MaxHealth = GunplayConfig.MaxHealth
		humanoid.Health = GunplayConfig.MaxHealth
	end
	Combat.setShield(character, shieldTier, true)
end

function Combat.isAlive(character: Model?): boolean
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and humanoid:GetState() ~= Enum.HumanoidStateType.Dead
end

local function sameSquad(attacker: Player?, victim: Player?): boolean
	if not attacker or not victim or attacker == victim then
		return false
	end
	local a = attacker:GetAttribute("SquadId")
	local b = victim:GetAttribute("SquadId")
	return a ~= nil and a ~= 0 and a == b
end

-- Deals damage. Returns what happened, or nil if nothing was hit (dead, friendly).
function Combat.applyDamage(character: Model, amount: number, info: DamageInfo?): DamageResult?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not Combat.isAlive(character) or amount <= 0 then
		return nil
	end
	info = info or {}
	if character:GetAttribute(DownedShared.CharacterAttributes.Invulnerable) == true then
		return nil
	end
	local victimPlayer = Players:GetPlayerFromCharacter(character)
	if sameSquad(info.attacker, victimPlayer) then
		return nil
	end

	-- Passives like Fortified set DamageTakenMultiplier (e.g. 0.85). Ring damage ignores it.
	local multiplier = character:GetAttribute("DamageTakenMultiplier")
	if type(multiplier) == "number" and info.source ~= "Ring" then
		amount = math.floor(amount * multiplier + 0.5)
		if amount <= 0 then
			return nil
		end
	end

	local isDowned = character:GetAttribute(DownedShared.CharacterAttributes.Downed) == true
	local shield, _, tier = Combat.getShield(character)
	local newShield, newHealth, shieldDamage, healthDamage =
		Ballistics.applyToPool(shield, humanoid.Health, amount, info.bypassShield or isDowned)

	-- Lethal damage on a standing character may knock it down instead of killing it.
	local downed = false
	if newHealth <= 0 and not isDowned and lethalInterceptor and lethalInterceptor(character, info) then
		downed = true
		newHealth = DownedConfig.HealthPool
		newShield = 0
	end

	character:SetAttribute("Shield", newShield)
	character:SetAttribute("LastDamaged", Workspace:GetServerTimeNow())
	-- Recorded before Humanoid.Health changes, because Humanoid.Died (match loop)
	-- reads it as soon as the health reaches zero.
	credits[character] = {
		attacker = info.attacker,
		weaponId = info.weaponId,
		headshot = info.headshot == true,
		source = info.source,
		wasDowned = isDowned,
		at = Workspace:GetServerTimeNow(),
	}
	humanoid.Health = newHealth
	if downed then
		downedEvent:Fire(character, info.attacker, info.weaponId, info)
	end

	local dealt = shieldDamage + healthDamage
	if dealt > 0 then
		damagedEvent:Fire(character, info.attacker, dealt, info)
	end

	local killed = newHealth <= 0
	if killed then
		diedEvent:Fire(character, info.attacker, info.weaponId, info)
	end

	return {
		damage = shieldDamage + healthDamage,
		shieldDamage = shieldDamage,
		healthDamage = healthDamage,
		shieldBroken = shield > 0 and newShield <= 0,
		killed = killed,
		downed = downed,
		tierBefore = if shield > 0 then tier else 0,
		shieldLeft = newShield,
		healthLeft = newHealth,
	}
end

return Combat
