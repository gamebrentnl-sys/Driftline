--[[
	DamageInterface

	How the match loop hurts players (ring damage) without owning health or
	shields itself. Health and shields belong to the gunplay code.

	If ServerScriptService.Server.Gunplay.Combat exists, damage goes through
	Combat.applyDamage(character, amount, info) with info.bypassShield = true,
	because Apex ring damage ignores shields. Otherwise it lowers Humanoid.Health
	directly, so the ring works before the gunplay code is merged.

	setHandler() replaces both, for tests or a different combat module.
]]

local DamageInterface = {}

export type DamageInfo = {
	source: string, -- "Ring"
	bypassShield: boolean,
}

type Handler = (character: Model, amount: number, info: DamageInfo) -> ()

local customHandler: Handler? = nil
local combatModule: any = nil
local lookedForCombat = false

local function findCombat(): any
	if lookedForCombat then
		return combatModule
	end
	lookedForCombat = true
	local serverFolder = script.Parent.Parent
	local gunplay = serverFolder:FindFirstChild("Gunplay")
	local combat = gunplay and gunplay:FindFirstChild("Combat")
	if combat and combat:IsA("ModuleScript") then
		local ok, result = pcall(require, combat)
		if ok and type(result) == "table" and type(result.applyDamage) == "function" then
			combatModule = result
		else
			warn("[Match] Found Gunplay.Combat but could not use it; ring damage goes to Humanoid.Health")
		end
	end
	return combatModule
end

local function fallback(character: Model, amount: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.max(humanoid.Health - amount, 0)
	end
end

function DamageInterface.setHandler(handler: Handler?)
	customHandler = handler
end

function DamageInterface.applyDamage(character: Model, amount: number, info: DamageInfo)
	if customHandler then
		customHandler(character, amount, info)
		return
	end
	local combat = findCombat()
	if combat then
		combat.applyDamage(character, amount, info)
	else
		fallback(character, amount)
	end
end

function DamageInterface.applyRingDamage(character: Model, amount: number)
	DamageInterface.applyDamage(character, amount, { source = "Ring", bypassShield = true })
end

return DamageInterface
