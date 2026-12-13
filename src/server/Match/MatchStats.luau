--[[
	MatchStats

	Real per-player numbers for the end-of-match screen, kept as attributes on
	each Player (they replicate, so the client just reads them):

	  StatKills     eliminations credited to you (Combat.Died's killer)
	  StatDamage    damage you dealt to other players and dummies (shield + health)
	  StatSurvived  seconds from the drop until you were eliminated or the match ended

	Only what the game actually measures is tracked. Knockdowns, revives and
	assists don't exist yet, so they aren't shown anywhere.

	MatchService calls begin() when squads are formed, out() on elimination and
	finish() at the end.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MatchStats = {}

MatchStats.Attributes = {
	Kills = "StatKills",
	Damage = "StatDamage",
	Survived = "StatSurvived",
}
local A = MatchStats.Attributes

local inMatch: { [Player]: boolean } = {}
local startedAt = 0
local hooked = false

local function combat(): any
	local server = script.Parent.Parent
	local gunplay = server:FindFirstChild("Gunplay")
	local module = gunplay and gunplay:FindFirstChild("Combat")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end

local function hook()
	if hooked then
		return
	end
	hooked = true
	local Combat = combat()
	if not Combat then
		return
	end
	if Combat.Died then
		Combat.Died:Connect(function(victim: Model, killer: Player?)
			if killer and inMatch[killer] and Players:GetPlayerFromCharacter(victim) ~= killer then
				killer:SetAttribute(A.Kills, (killer:GetAttribute(A.Kills) or 0) + 1)
			end
		end)
	end
	if Combat.Damaged then
		Combat.Damaged:Connect(function(victim: Model, attacker: Player?, amount: number)
			if attacker and inMatch[attacker] and Players:GetPlayerFromCharacter(victim) ~= attacker then
				attacker:SetAttribute(
					A.Damage,
					(attacker:GetAttribute(A.Damage) or 0) + math.floor(amount + 0.5)
				)
			end
		end)
	end
end

function MatchStats.begin(players: { Player })
	hook()
	inMatch = {}
	startedAt = Workspace:GetServerTimeNow()
	for _, player in players do
		inMatch[player] = true
		player:SetAttribute(A.Kills, 0)
		player:SetAttribute(A.Damage, 0)
		player:SetAttribute(A.Survived, 0)
	end
end

-- The player is out: freeze their survival time (kills still count until the end,
-- e.g. a grenade that lands after you die, but there are none of those yet).
function MatchStats.out(player: Player)
	if inMatch[player] and (player:GetAttribute(A.Survived) or 0) == 0 then
		player:SetAttribute(A.Survived, math.floor(Workspace:GetServerTimeNow() - startedAt))
	end
end

function MatchStats.finish()
	for player in inMatch do
		if player.Parent then
			MatchStats.out(player)
		end
	end
	inMatch = {}
end

return MatchStats
