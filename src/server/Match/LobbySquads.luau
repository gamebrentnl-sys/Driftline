--[[
	LobbySquads (server)

	Squads made before the match: in-game invites (LobbyRoster holds the rules),
	Roblox parties and the "fill my squad" choice. MatchService asks groups() for
	everyone's group when the match starts and hands them to SquadBuilder.

	Priority: lobby squad > Roblox party (Player.PartyId) > the numeric "PartyId"
	attribute (a Studio test hook, read as the party "attr:<n>") > solo.

	State is published as player attributes (LobbySquadId, LobbySquadLeader,
	DL_FillSquad); clients only send requests, MatchService validates the arguments.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LobbyRoster = require(ReplicatedStorage.Shared.Match.LobbyRoster)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local SquadBuilder = require(ReplicatedStorage.Shared.Match.SquadBuilder)

local PlayerAttributes = MatchShared.PlayerAttributes

local LobbySquads = {}
LobbySquads.__index = LobbySquads

function LobbySquads.new(remote: RemoteEvent)
	local self = setmetatable({}, LobbySquads)
	local config = MatchConfig.Squads
	self._remote = remote
	self._roster = LobbyRoster.new(MatchConfig.SquadSize, config.InviteExpiry, config.MaxPendingInvites)
	return self
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

function LobbySquads:resetPlayer(player: Player)
	player:SetAttribute(PlayerAttributes.LobbySquadId, 0)
	player:SetAttribute(PlayerAttributes.LobbySquadLeader, false)
	if player:GetAttribute(PlayerAttributes.FillSquad) == nil then
		player:SetAttribute(PlayerAttributes.FillSquad, MatchConfig.Squads.FillDefault)
	end
end

function LobbySquads:_publish()
	for _, player in Players:GetPlayers() do
		local id = self._roster:squadIdOf(player.UserId)
		player:SetAttribute(PlayerAttributes.LobbySquadId, id)
		player:SetAttribute(
			PlayerAttributes.LobbySquadLeader,
			id > 0 and self._roster:isLeader(player.UserId)
		)
	end
end

-- Re-publishes LobbySquadId / LobbySquadLeader (after a match reset them).
function LobbySquads:refresh()
	self:_publish()
end

-- Every lobby squad as { leader, members } (players alone are not listed).
function LobbySquads:lobbyGroups(): { { leader: number, members: { number } } }
	local list = {}
	for _, userId in self._roster:allMembers() do
		if self._roster:isLeader(userId) then
			table.insert(list, { leader = userId, members = self._roster:membersOf(userId) })
		end
	end
	return list
end

function LobbySquads:removePlayer(player: Player)
	self._roster:removePlayer(player.UserId)
	self:_publish()
end

function LobbySquads:invite(player: Player, target: Player)
	local ok = self._roster:invite(player.UserId, target.UserId, now())
	if ok then
		self._remote:FireClient(target, MatchShared.Events.SquadInvite, player.UserId)
	end
end

function LobbySquads:accept(player: Player, inviter: Player)
	self._roster:accept(player.UserId, inviter.UserId, now())
	self:_publish()
end

function LobbySquads:decline(player: Player, inviter: Player)
	self._roster:decline(player.UserId, inviter.UserId)
end

function LobbySquads:leave(player: Player)
	self._roster:leave(player.UserId)
	self:_publish()
end

function LobbySquads:kick(leader: Player, target: Player)
	self._roster:kick(leader.UserId, target.UserId)
	self:_publish()
end

function LobbySquads:setFill(player: Player, fill: boolean)
	player:SetAttribute(PlayerAttributes.FillSquad, fill)
end

-- Roblox party id of a player, "" when none or unavailable.
local function partyKey(player: Player): string
	if MatchConfig.Squads.UseRobloxParties then
		local ok, id = pcall(function()
			return (player :: any).PartyId
		end)
		if ok and type(id) == "string" and id ~= "" then
			return id
		end
	end
	local attribute = player:GetAttribute("PartyId")
	if type(attribute) == "number" and attribute > 0 then
		return "attr:" .. attribute
	end
	return ""
end

-- Groups for the given players (those who are in this match), as SquadBuilder wants them.
function LobbySquads:groups(players: { Player }): { SquadBuilder.Group }
	local entries: { SquadBuilder.Entry } = {}
	for _, player in players do
		table.insert(entries, {
			userId = player.UserId,
			lobbySquadId = self._roster:squadIdOf(player.UserId),
			partyKey = partyKey(player),
			fill = player:GetAttribute(PlayerAttributes.FillSquad) ~= false,
		})
	end
	return SquadBuilder.groupsFrom(entries)
end

return LobbySquads
