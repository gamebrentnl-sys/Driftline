--[[
	Roster

	Who is in the match: combatants (players or debug dummies) grouped into
	squads, who is still alive, and the placement each squad finished in.

	A squad's placement is the number of squads still alive when its last member
	is eliminated: the first squad out of 15 places 15th, the winner places 1st.

	Statuses of a combatant (see DownedMath):
	  standing   alive = true,  downed = false
	  downed     alive = true,  downed = true     (crawling, can be revived)
	  dead       alive = false, recoverable = true (a banner may bring them back)
	  out        alive = false, recoverable = false
	A squad is out when nobody is alive (standing or downed).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DownedMath = require(ReplicatedStorage.Shared.Downed.DownedMath)
local SquadBuilder = require(ReplicatedStorage.Shared.Match.SquadBuilder)

local Roster = {}
Roster.__index = Roster

export type Combatant = {
	id: string,
	name: string,
	player: Player?, -- nil for a dummy
	model: Model?,
	squad: Squad,
	slot: number,
	alive: boolean,
	downed: boolean,
	recoverable: boolean, -- dead, but a banner can still bring this combatant back
	knocks: number, -- times knocked down this match
	respawns: number, -- times respawned by a beacon this match
	lastRingDamage: number,
}

export type Squad = {
	id: number,
	members: { Combatant },
	alive: boolean,
	placement: number?,
}

function Roster.new()
	local self = setmetatable({}, Roster)
	self.squads = {} :: { Squad }
	self.byId = {} :: { [string]: Combatant }
	self.aliveSquads = 0
	self.squadsAtStart = 0
	return self
end

function Roster:_newSquad(): Squad
	local squad: Squad = { id = #self.squads + 1, members = {}, alive = true, placement = nil }
	table.insert(self.squads, squad)
	self.aliveSquads += 1
	self.squadsAtStart += 1
	return squad
end

function Roster:_add(squad: Squad, id: string, name: string, player: Player?, model: Model?): Combatant
	local combatant: Combatant = {
		id = id,
		name = name,
		player = player,
		model = model,
		squad = squad,
		slot = #squad.members + 1,
		alive = true,
		downed = false,
		recoverable = false,
		knocks = 0,
		respawns = 0,
		lastRingDamage = -math.huge,
	}
	table.insert(squad.members, combatant)
	self.byId[id] = combatant
	return combatant
end

-- Adds ready-made squads (lists of players, see SquadBuilder). Slots follow list order.
function Roster:addSquads(squads: { { Player } })
	for _, players in squads do
		local squad = self:_newSquad()
		for _, player in players do
			self:_add(squad, "player:" .. player.UserId, player.DisplayName, player, player.Character)
		end
	end
end

--[[
	Fills squads of squadSize in a random order, without lobby squads or fill
	choices: every player counts as a solo (the numeric attribute "PartyId" is
	kept as a test hook for parties). MatchService builds squads with LobbySquads
	and SquadBuilder and calls addSquads; this stays for tests and quick setups.
]]
function Roster:addPlayers(players: { Player }, squadSize: number, rng: Random)
	local entries = {}
	for _, player in players do
		local party = player:GetAttribute("PartyId")
		table.insert(entries, {
			userId = player.UserId,
			partyKey = if type(party) == "number" and party > 0 then "attr:" .. party else "",
		})
	end
	local byId = {}
	for _, player in players do
		byId[player.UserId] = player
	end
	local squads = {}
	for _, ids in SquadBuilder.build(SquadBuilder.groupsFrom(entries), squadSize, rng) do
		local list = {}
		for _, userId in ids do
			table.insert(list, byId[userId])
		end
		table.insert(squads, list)
	end
	self:addSquads(squads)
end

-- Adds a squad of dummies (debug mode). Returns the new squad.
function Roster:addDummySquad(models: { Model }): Squad
	local squad = self:_newSquad()
	for _, model in models do
		self:_add(squad, "dummy:" .. squad.id .. ":" .. (#squad.members + 1), model.Name, nil, model)
	end
	return squad
end

-- Adds a dummy to an existing squad (Studio test mode for knockdowns). Returns it.
function Roster:addDummyToSquad(squad: Squad, model: Model): Combatant
	return self:_add(squad, "dummy:" .. squad.id .. ":" .. (#squad.members + 1), model.Name, nil, model)
end

function Roster:get(player: Player): Combatant?
	return self.byId["player:" .. player.UserId]
end

-- The combatant that owns this character model, if any.
function Roster:getByModel(model: Instance?): Combatant?
	if not model then
		return nil
	end
	for _, squad in self.squads do
		for _, member in squad.members do
			if member.model == model then
				return member
			end
		end
	end
	return nil
end

function Roster:status(combatant: Combatant): DownedMath.Status
	if combatant.alive then
		return if combatant.downed then "downed" else "standing"
	end
	return if combatant.recoverable then "dead" else "out"
end

function Roster:statuses(squad: Squad): { DownedMath.Status }
	local list = {}
	for _, member in squad.members do
		table.insert(list, self:status(member))
	end
	return list
end

-- Standing members of a squad (alive and not downed), optionally not counting one.
function Roster:standingCount(squad: Squad, except: Combatant?): number
	local count = 0
	for _, member in squad.members do
		if member ~= except and member.alive and not member.downed then
			count += 1
		end
	end
	return count
end

-- Downed members that must die now because nobody on their squad is standing.
function Roster:wipeCheck(squad: Squad, except: Combatant?): { Combatant }
	local targets = {}
	if self:standingCount(squad, except) > 0 then
		return targets
	end
	for _, member in squad.members do
		if member ~= except and member.alive and member.downed then
			table.insert(targets, member)
		end
	end
	return targets
end

function Roster:setDowned(combatant: Combatant, downed: boolean)
	combatant.downed = downed and combatant.alive
	if downed then
		combatant.knocks += 1
	end
end

-- A dead member waiting for a banner (still counts as not alive).
function Roster:markRecoverable(combatant: Combatant)
	combatant.alive = false
	combatant.downed = false
	combatant.recoverable = true
end

-- A recoverable member is gone for good (banner expired, left, squad wiped).
function Roster:finalizeRecoverable(combatant: Combatant): boolean
	if not combatant.recoverable then
		return false
	end
	combatant.recoverable = false
	return true
end

-- Brings a recoverable member back (beacon). False if the squad is already out.
function Roster:revive(combatant: Combatant): boolean
	if not combatant.recoverable or not combatant.squad.alive then
		return false
	end
	combatant.recoverable = false
	combatant.alive = true
	combatant.downed = false
	combatant.respawns += 1
	return true
end

function Roster:aliveCombatants(): { Combatant }
	local list = {}
	for _, squad in self.squads do
		for _, member in squad.members do
			if member.alive then
				table.insert(list, member)
			end
		end
	end
	return list
end

function Roster:aliveHumanCount(): number
	local count = 0
	for _, squad in self.squads do
		for _, member in squad.members do
			local inRace = member.alive or member.recoverable
			if inRace and member.player and member.player.Parent == Players then
				count += 1
			end
		end
	end
	return count
end

function Roster:winner(): Squad?
	if self.aliveSquads ~= 1 then
		return nil
	end
	for _, squad in self.squads do
		if squad.alive then
			return squad
		end
	end
	return nil
end

--[[
	Marks a combatant out. Returns the squad and its placement if this was the
	squad's last member, otherwise nil.
]]
function Roster:eliminate(combatant: Combatant): (Squad?, number?)
	if not combatant.alive then
		return nil, nil
	end
	combatant.alive = false
	combatant.downed = false
	local squad = combatant.squad
	for _, member in squad.members do
		if member.alive then
			return nil, nil
		end
	end
	local placement = self.aliveSquads
	squad.alive = false
	squad.placement = placement
	self.aliveSquads -= 1
	return squad, placement
end

return Roster
