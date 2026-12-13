--[[
	Targets

	Who counts as an enemy for abilities: other players' characters in a
	different squad, plus anything tagged DriftlineTarget (test dummies).
	Squads are a SquadId attribute on the Player (or on a tagged model). The
	match/squad system can set it; until then every player is their own squad.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local AbilityConfig = require(script.Parent.AbilityConfig)

local Attr = AbilityConfig.Attr

local Targets = {}

function Targets.squadOfPlayer(player: Player): string
	local squad = player:GetAttribute(Attr.SquadId)
	if type(squad) == "string" and squad ~= "" then
		return squad
	end
	return "player:" .. player.UserId
end

-- Squad of a model (a character or a tagged target), or nil if it is neither.
function Targets.squadOfModel(model: Model): string?
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return Targets.squadOfPlayer(player)
	end
	local squad = model:GetAttribute(Attr.SquadId)
	if type(squad) == "string" then
		return squad
	end
	return nil
end

local function isAlive(model: Model): boolean
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and model:FindFirstChild("HumanoidRootPart") ~= nil
end

-- Every living enemy model of `squad`.
function Targets.enemiesOf(squad: string): { Model }
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and Targets.squadOfPlayer(player) ~= squad and isAlive(character) then
			table.insert(list, character)
		end
	end
	for _, model in CollectionService:GetTagged(AbilityConfig.Tags.Target) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and isAlive(model) then
			local modelSquad = model:GetAttribute(Attr.SquadId)
			if modelSquad ~= squad then
				table.insert(list, model)
			end
		end
	end
	return list
end

-- Enemies of `squad` whose root is within `radius` of `center`.
function Targets.enemiesInRadius(squad: string, center: Vector3, radius: number): { Model }
	local list = {}
	for _, model in Targets.enemiesOf(squad) do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - center).Magnitude <= radius then
			table.insert(list, model)
		end
	end
	return list
end

-- Speed multiplier from ability slows on a model at server time `now` (1 = none).
function Targets.slowMultiplier(model: Instance, now: number): number
	local untilTime = model:GetAttribute(Attr.SlowUntil)
	local multiplier = model:GetAttribute(Attr.SlowMultiplier)
	if type(untilTime) == "number" and type(multiplier) == "number" and now < untilTime then
		return multiplier
	end
	return 1
end

return Targets
