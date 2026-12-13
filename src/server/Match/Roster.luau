--[[
	Roster

	Who is in the match: combatants (players or debug dummies) grouped into
	squads, who is still alive, and the placement each squad finished in.

	A squad's placement is the number of squads still alive when its last member
	is eliminated: the first squad out of 15 places 15th, the winner places 1st.
]]

local Players = game:GetService("Players")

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
		lastRingDamage = -math.huge,
	}
	table.insert(squad.members, combatant)
	self.byId[id] = combatant
	return combatant
end

--[[
	Fills squads of squadSize in a random order. Players who share the number
	attribute "PartyId" are kept together first (a hook for parties and
	matchmaking later), then the rest fill the gaps.
]]
function Roster:addPlayers(players: { Player }, squadSize: number, rng: Random)
	local shuffled = table.clone(players)
	for i = #shuffled, 2, -1 do
		local j = rng:NextInteger(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	table.sort(shuffled, function(a, b)
		local partyA = a:GetAttribute("PartyId") or 0
		local partyB = b:GetAttribute("PartyId") or 0
		return partyA > partyB
	end)

	local squad: Squad? = nil
	for _, player in shuffled do
		if squad == nil or #squad.members >= squadSize then
			squad = self:_newSquad()
		end
		self:_add(squad :: Squad, "player:" .. player.UserId, player.DisplayName, player, player.Character)
	end
end

-- Adds a squad of dummies (debug mode). Returns the new squad.
function Roster:addDummySquad(models: { Model }): Squad
	local squad = self:_newSquad()
	for _, model in models do
		self:_add(squad, "dummy:" .. squad.id .. ":" .. (#squad.members + 1), model.Name, nil, model)
	end
	return squad
end

function Roster:get(player: Player): Combatant?
	return self.byId["player:" .. player.UserId]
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
	for _, combatant in self:aliveCombatants() do
		if combatant.player and combatant.player.Parent == Players then
			count += 1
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
