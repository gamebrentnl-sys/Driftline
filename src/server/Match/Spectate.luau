--[[
	Spectate (server)

	Who a dead player watches. When your squad still has someone in the fight, you
	spectate a squadmate: the server picks the target (player attributes
	Spectating / SpectateTarget), points the player's ReplicationFocus at them so
	their area streams in, and lets the player switch (SpectateNext) or leave the
	match (LeaveMatch). Clients only request; the target is always a living
	squadmate, never an enemy.

	The camera itself is client side (client/Downed/Spectate).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)

local PlayerAttributes = MatchShared.PlayerAttributes

local Spectate = {}
Spectate.__index = Spectate

function Spectate.new(match: any)
	local self = setmetatable({}, Spectate)
	self._match = match
	self._left = {} :: { [Player]: boolean } -- chose "leave match" this match
	return self
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function Spectate:_clear(player: Player)
	if player:GetAttribute(PlayerAttributes.Spectating) ~= false then
		player:SetAttribute(PlayerAttributes.Spectating, false)
	end
	if player:GetAttribute(PlayerAttributes.SpectateTarget) ~= 0 then
		player:SetAttribute(PlayerAttributes.SpectateTarget, 0)
	end
	if player.ReplicationFocus ~= nil then
		player.ReplicationFocus = nil
	end
end

-- Squadmates this combatant could watch, in slot order.
function Spectate:_targets(combatant: any): { Player }
	local list = {}
	for _, member in combatant.squad.members do
		local other = member.player
		if
			other
			and other ~= combatant.player
			and member.alive
			and other.Parent == Players
			and rootOf(other)
		then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute(PlayerAttributes.SquadSlot) or 0)
			< (b:GetAttribute(PlayerAttributes.SquadSlot) or 0)
	end)
	return list
end

function Spectate:isSpectating(player: Player): boolean
	return player:GetAttribute(PlayerAttributes.Spectating) == true
end

-- Call every few ticks while a match runs.
function Spectate:update()
	local roster = self._match.roster
	if not roster then
		return
	end
	for _, squad in roster.squads do
		for _, combatant in squad.members do
			local player = combatant.player
			if not player or player.Parent ~= Players then
				continue
			end
			local out = not combatant.alive and not self._left[player]
			local awaiting = player:GetAttribute(DownedShared.PlayerAttributes.AwaitingRespawn) == true
			local targets = if out then self:_targets(combatant) else {}
			if not out or (#targets == 0 and not awaiting) then
				self:_clear(player)
				continue
			end
			if #targets == 0 then
				-- Waiting for a respawn with nobody to watch.
				player:SetAttribute(PlayerAttributes.Spectating, true)
				player:SetAttribute(PlayerAttributes.SpectateTarget, 0)
				player.ReplicationFocus = nil
				continue
			end
			local current = player:GetAttribute(PlayerAttributes.SpectateTarget)
			local target: Player? = nil
			for _, candidate in targets do
				if candidate.UserId == current then
					target = candidate
				end
			end
			target = target or targets[1]
			local targetPlayer = target :: Player
			player:SetAttribute(PlayerAttributes.Spectating, true)
			player:SetAttribute(PlayerAttributes.SpectateTarget, targetPlayer.UserId)
			local root = rootOf(targetPlayer)
			if root and player.ReplicationFocus ~= root then
				player.ReplicationFocus = root
			end
		end
	end
end

-- direction: 1 or -1.
function Spectate:next(player: Player, direction: number)
	local combatant = self._match.roster and self._match.roster:get(player)
	if not combatant or not self:isSpectating(player) then
		return
	end
	local targets = self:_targets(combatant)
	if #targets == 0 then
		return
	end
	local current = player:GetAttribute(PlayerAttributes.SpectateTarget)
	local index = 0
	for i, candidate in targets do
		if candidate.UserId == current then
			index = i
		end
	end
	index = ((index - 1 + direction) % #targets) + 1
	player:SetAttribute(PlayerAttributes.SpectateTarget, targets[index].UserId)
	local root = rootOf(targets[index])
	if root then
		player.ReplicationFocus = root
	end
end

-- The player stops watching and goes back to the lobby; the squad plays on.
function Spectate:leave(player: Player)
	local roster = self._match.roster
	local combatant = roster and roster:get(player)
	if not combatant or not self:isSpectating(player) then
		return
	end
	self._left[player] = true
	self:_clear(player)
	if combatant.recoverable then
		-- Giving up the banner window.
		self._match:expireRecoverable(combatant)
	end
	pcall(function()
		player:LoadCharacter()
	end)
end

function Spectate:reset()
	self._left = {}
	for _, player in Players:GetPlayers() do
		self:_clear(player)
	end
end

return Spectate
