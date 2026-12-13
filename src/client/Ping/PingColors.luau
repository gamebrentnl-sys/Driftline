--[[
	PingColors

	Colours for ping markers: the kind's own colour, rarity colour for items
	(from the loot catalogue when it exists), else the owner's squad colour.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)

local PingColors = {}

local catalog: any = nil
local catalogLooked = false

local function lootCatalog(): any
	if not catalogLooked then
		catalogLooked = true
		local loot = ReplicatedStorage.Shared:FindFirstChild("Loot")
		local module = loot and loot:FindFirstChild("ItemCatalog")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" and type(result.rarityColor) == "function" then
				catalog = result
			end
		end
	end
	return catalog
end

function PingColors.rarity(rarity: number?): Color3
	local value = math.floor(rarity or 0)
	local loot = lootCatalog()
	if loot and value >= 1 then
		return loot.rarityColor(value)
	end
	return PingConfig.RarityColors[math.clamp(value, 0, 4)]
end

-- The squad colour of a player (by userId); the local player gets slot 1's colour.
function PingColors.squad(userId: number): Color3
	local palette = HudStyle.Colors.Squad
	local owner = Players:GetPlayerByUserId(userId)
	local slot = owner and owner:GetAttribute("SquadSlot")
	if type(slot) ~= "number" then
		slot = 1
	end
	return palette[((slot - 1) % #palette) + 1]
end

function PingColors.forRecord(record: any): Color3
	local kind = PingKinds.List[record.kind]
	if record.kind == "Item" or record.kind == "Bin" then
		return PingColors.rarity(record.rarity)
	end
	if kind and kind.color then
		return kind.color
	end
	return PingColors.squad(record.ownerUserId)
end

return PingColors
