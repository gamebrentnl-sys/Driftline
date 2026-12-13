--[[
	MatchService

	The server-side battle royale loop:

	  Waiting  → players gather in the lobby (the movement course). Once enough are
	             in, a countdown runs; it resets if players leave.
	  LegendSelect → squads are formed (parties, lobby squads, fill), then each squad
	             picks legends in turn; the last picker is the jumpmaster. Skipped
	             when MatchConfig.LegendSelect.Enabled is false.
	  Dropping → the ring schedule starts and the drop ship flies. Players jump with their jumpmaster and skydive down.
	  Playing  → everyone has landed. The ring keeps shrinking and hurting anyone
	             outside it.
	  Ending   → one squad is left (the champions), or no players are left alive.
	             The end screen shows, then everyone goes back to the lobby.

	Eliminations come from Humanoid.Died (and leaving the game). With a squadmate
	standing, lethal damage knocks a combatant down instead (Downed/DownedService):
	they can be revived, and a dead member leaves a banner that a respawn beacon can
	turn back into a player. A squad is out when nobody is standing or downed.

	Everything the clients need is published as attributes on
	ReplicatedStorage.DriftlineMatch; see MatchShared for the names.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local KillEvent = require(ReplicatedStorage.Shared.Match.KillEvent)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)
local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)
local EndZones = require(script.Parent.EndZones)
local OutOfBounds = require(script.Parent.OutOfBounds)
local Roster = require(script.Parent.Roster)
local Ring = require(script.Parent.Ring)
local DropShip = require(script.Parent.DropShip)
local Redeploy = require(script.Parent.Parent.Traversal.Redeploy)
local Dummies = require(script.Parent.Dummies)
local MatchStats = require(script.Parent.MatchStats)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local LobbyService = require(script.Parent.Parent.Lobby.LobbyService)
local DownedService = require(script.Parent.Parent.Downed.DownedService)
local AbilityService = require(script.Parent.Parent.Abilities.AbilityService)
local LobbySquads = require(script.Parent.LobbySquads)
local Spectate = require(script.Parent.Spectate)
local Legends = require(ReplicatedStorage.Shared.Abilities.Legends)
local LegendPick = require(ReplicatedStorage.Shared.Match.LegendPick)
local SquadBuilder = require(ReplicatedStorage.Shared.Match.SquadBuilder)

local States = MatchShared.States
local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes
local Requests = MatchShared.Requests
local Events = MatchShared.Events

local UPDATE_INTERVAL = 0.1
local RING_KILL_WINDOW = 3 -- a death within this many seconds of a ring hit counts as a ring death
local REQUEST_COOLDOWN = 0.2
local LANDED_MAX_HEIGHT = 30 -- studs: a "Landed" report must have ground this close below
local SELECT_STEP = 0.1
local MAX_USER_ID = 2 ^ 53

local MatchService = {}
MatchService.__index = MatchService

function MatchService.new()
	local self = setmetatable({}, MatchService)

	local folder = Instance.new("Folder")
	folder.Name = MatchShared.FOLDER_NAME
	local remote = Instance.new("RemoteEvent")
	remote.Name = MatchShared.REMOTE_NAME
	remote.Parent = folder
	folder.Parent = ReplicatedStorage

	self.folder = folder
	self.remote = remote
	self.state = States.Waiting
	self.roster = nil :: any
	self.ring = nil :: any
	self.ship = nil :: any
	self.settings = MatchConfig.resolve()
	self._connections = {} :: { RBXScriptConnection }
	self._lastRequest = {} :: { [Player]: number }
	self._ending = false
	self._startIds = nil :: { number }? -- queued user ids taken from the lobby for the next match
	self._debugStart = false -- the debug start key was pressed (Studio only)
	self._aborted = false -- the running match was cut short with the debug abort key
	self._watch = {} :: { [any]: { RBXScriptConnection } }
	self._watching = {} :: { [Player]: boolean }
	self._announced = setmetatable({}, { __mode = "k" }) :: { [any]: boolean } -- deaths already in the kill feed
	self.downed = DownedService.new(self)
	self.lobbySquads = LobbySquads.new(remote)
	self.lobby = LobbyService.new(self)
	self.spectate = Spectate.new(self)
	self._inviteLimiter = RemoteGuard.newLimiter(2, 5)
	self._picks = {} :: { [number]: any } -- squadId -> LegendPick (only during LegendSelect)
	self._pickedBy = {} :: { [number]: Player }

	local map = MatchConfig.Map
	folder:SetAttribute("MapCenter", map.Center)
	folder:SetAttribute("MapSize", MatchConfig.studs(map.SizeMeters))
	folder:SetAttribute("MapName", map.DisplayName or "")
	return self
end

function MatchService:start()
	self.downed:start()
	self.lobby:start()
	self.remote.OnServerEvent:Connect(function(player, request, arg)
		self:_onRequest(player, request, arg)
	end)
	Players.PlayerAdded:Connect(function(player)
		self:_resetPlayer(player)
	end)
	for _, player in Players:GetPlayers() do
		self:_resetPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._lastRequest[player] = nil
		self._inviteLimiter:forget(player)
		self.lobbySquads:removePlayer(player)
		self:_removeFromPick(player)
		if self.ship then
			self.ship:removePlayer(player)
		end
		self:eliminate(player, "left")
	end)

	task.spawn(function()
		while true do
			self:_runLobby()
			self:_runMatch()
			self:_runEnding()
		end
	end)
end

-- ─── Helpers ────────────────────────────────────────────────────────────────

function MatchService:_setState(state: string, endsAt: number?)
	self.state = state
	self.folder:SetAttribute("State", state)
	self.folder:SetAttribute("StateEndsAt", endsAt or 0)
end

function MatchService:_banner(target: Player?, text: string, kind: string?)
	if target then
		self.remote:FireClient(target, Events.Banner, text, kind or "info")
	else
		self.remote:FireAllClients(Events.Banner, text, kind or "info")
	end
end

function MatchService:_feed(text: string)
	self.remote:FireAllClients(Events.Feed, text)
end

--[[
	Structured kill-feed line for a knockdown or a death: who did it, with which
	weapon, headshot or not. Built only from the server's own damage record
	(Combat.creditFor); the client just draws it. A death announced here is not
	repeated as a text line (see _feedEliminated).
]]
function MatchService:_killFeed(combatant: Roster.Combatant, knocked: boolean, ringCause: boolean)
	local model = combatant.model
	local credit = model and Combat.creditFor(model)
	local converted = nil
	if credit then
		local attacker = credit.attacker
		converted = {
			attackerName = if attacker then attacker.DisplayName else nil,
			attackerUserId = if attacker then attacker.UserId else nil,
			weaponId = credit.weaponId,
			headshot = credit.headshot,
			source = credit.source,
			wasDowned = credit.wasDowned,
			at = credit.at,
		}
	end
	local event = KillEvent.build(
		combatant.name,
		if combatant.player then combatant.player.UserId else nil,
		converted,
		knocked,
		ringCause,
		Workspace:GetServerTimeNow()
	)
	if not knocked then
		self._announced[combatant] = true
	end
	self.remote:FireAllClients(Events.Kill, event)
end

-- The old text line for an elimination, unless the structured line already told everyone.
function MatchService:_feedEliminated(combatant: Roster.Combatant, text: string)
	if not self._announced[combatant] then
		self:_feed(text)
	end
end

function MatchService:_resetPlayer(player: Player)
	player:SetAttribute(PlayerAttributes.SquadId, 0)
	player:SetAttribute(PlayerAttributes.SquadSlot, 0)
	player:SetAttribute(PlayerAttributes.MatchAlive, false)
	player:SetAttribute(PlayerAttributes.Jumpmaster, false)
	player:SetAttribute(PlayerAttributes.FollowLeader, 0)
	player:SetAttribute(PlayerAttributes.Placement, 0)
	player:SetAttribute(PlayerAttributes.PickOrder, 0)
	player:SetAttribute(PlayerAttributes.PickTurnEndsAt, 0)
	player:SetAttribute(PlayerAttributes.PickLocked, false)
	player:SetAttribute(PlayerAttributes.Spectating, false)
	player:SetAttribute(PlayerAttributes.SpectateTarget, 0)
	self.lobbySquads:resetPlayer(player)
end

function MatchService:_updateCounts()
	local roster = self.roster
	if roster then
		self.folder:SetAttribute("SquadsLeft", roster.aliveSquads)
		self.folder:SetAttribute("PlayersLeft", #roster:aliveCombatants())
	else
		self.folder:SetAttribute("SquadsLeft", 0)
		self.folder:SetAttribute("PlayersLeft", 0)
	end
	self.folder:SetAttribute("PlayersInServer", #Players:GetPlayers())
end

-- ─── Lobby ──────────────────────────────────────────────────────────────────

function MatchService:_runLobby()
	self.settings = MatchConfig.resolve()
	local settings = self.settings
	self.folder:SetAttribute("Debug", settings.debug)
	self.folder:SetAttribute("MinPlayers", settings.minPlayersToStart)
	local manual = MatchConfig.manualStart()
	self.folder:SetAttribute("DebugControls", MatchConfig.debugControlsEnabled())
	self.folder:SetAttribute("ManualStart", manual)
	self._debugStart = false
	self:_setState(States.Waiting, nil)

	if LobbyConfig.RequireQueue then
		self:_runQueueLobby()
		return
	end

	local countdownEnds: number? = nil
	while true do
		self:_updateCounts()
		local count = #Players:GetPlayers()
		local now = Workspace:GetServerTimeNow()
		-- The countdown only runs once the map (terrain, locations) is built. With no attribute
		-- (an old arena path) the lobby behaves as before.
		local mapReady = Workspace:GetAttribute("DriftlineMapReady") ~= false
		-- Debug mode: wait for the start key unless the auto-start attribute is on. Re-read each
		-- tick so a Workspace attribute change in Studio works without a restart.
		manual = MatchConfig.manualStart()
		self.folder:SetAttribute("ManualStart", manual)
		local released = not manual or self._debugStart
		if count >= settings.minPlayersToStart and mapReady and released then
			if not countdownEnds then
				local delay = if manual then MatchConfig.DebugControls.StartDelay else settings.lobbyCountdown
				countdownEnds = now + delay
				self:_setState(States.Waiting, countdownEnds)
			elseif now >= countdownEnds then
				return
			end
		elseif countdownEnds then
			countdownEnds = nil
			self:_setState(States.Waiting, nil)
		end
		task.wait(0.25)
	end
end

-- Queue lobby: LobbyService runs the queue and the countdown; the match starts with the queued players.
function MatchService:_runQueueLobby()
	local shownEnds = 0
	while true do
		self:_updateCounts()
		self.folder:SetAttribute("ManualStart", MatchConfig.manualStart())
		local endsAt = self.lobby:startsAt()
		if endsAt ~= shownEnds then
			shownEnds = endsAt
			self:_setState(States.Waiting, if endsAt > 0 then endsAt else nil)
		end
		local start = self.lobby:takeStart()
		if start then
			self._startIds = start
			self.lobby:beginMatch()
			return
		end
		task.wait(0.25)
	end
end

-- ─── Match ──────────────────────────────────────────────────────────────────

-- Makes sure each queued player has a character to put in the ship.
local function ensureCharacters(players: { Player }): { Player }
	local ready = {}
	for _, player in players do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			pcall(function()
				player:LoadCharacter()
			end)
		end
	end
	local deadline = os.clock() + 5
	for _, player in players do
		while player.Parent == Players and not player.Character and os.clock() < deadline do
			task.wait(0.1)
		end
		local character = player.Character
		if character and character:WaitForChild("HumanoidRootPart", 3) then
			table.insert(ready, player)
		end
	end
	return ready
end

function MatchService:_watchCombatant(combatant: Roster.Combatant)
	-- Re-watching (a respawn gives a new character) drops the old connections first.
	for _, connection in self._watch[combatant] or {} do
		connection:Disconnect()
	end
	local connections = {}
	self._watch[combatant] = connections
	local model = combatant.model
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	table.insert(
		connections,
		humanoid.Died:Connect(function()
			local now = Workspace:GetServerTimeNow()
			local cause = if now - combatant.lastRingDamage <= RING_KILL_WINDOW then "ring" else "died"
			self:_onCombatantDied(combatant, cause)
		end)
	)
	if combatant.player and not self._watching[combatant.player] then
		self._watching[combatant.player] = true
		local player = combatant.player
		-- A new character during the match (reset, fell off) means you are out, unless
		-- a respawn beacon is the one loading it.
		table.insert(
			self._connections,
			player.CharacterAdded:Connect(function(character)
				if character ~= combatant.model and not combatant.respawning then
					self:_onCombatantDied(combatant, "died")
				end
			end)
		)
	end
end

-- A Humanoid died. Downed or standing members may stay recoverable (banner); otherwise
-- the combatant is out, and downed squadmates die with a squad that has no one standing.
function MatchService:_onCombatantDied(combatant: Roster.Combatant, cause: string)
	if not combatant.alive or self.state == States.Waiting or self.state == States.Ending then
		return
	end
	self:_killFeed(combatant, false, cause == "ring")
	if self.downed:onDied(combatant) then
		self:_updateCounts()
		self:_checkForEnd()
		return
	end
	self:_removeForGood(combatant, cause)
end

function MatchService:_removeForGood(combatant: Roster.Combatant, cause: string)
	for _, member in self.roster:wipeCheck(combatant.squad, combatant) do
		self.downed:killForWipe(member)
		self:_eliminateCombatant(member, "wiped")
	end
	self:_eliminateCombatant(combatant, cause)
end

-- Marks a recoverable combatant out for good (banner expired, squad wiped).
function MatchService:_markOut(combatant: Roster.Combatant)
	if combatant.player then
		combatant.player:SetAttribute(PlayerAttributes.MatchAlive, false)
		MatchStats.out(combatant.player)
	end
end

-- The banner window ran out: this member is out of the match, the squad plays on.
function MatchService:expireRecoverable(combatant: Roster.Combatant)
	if self.downed:finalizeRecoverable(combatant) then
		self:_markOut(combatant)
		self:_feedEliminated(combatant, combatant.name .. " was eliminated")
		self:_updateCounts()
	end
end

function MatchService:_runMatch()
	local settings = self.settings
	local rng = Random.new()
	local startIds = self._startIds
	local players = ensureCharacters(self.lobby:startPlayers(startIds))
	self._startIds = nil
	if #players > 0 then
		self.lobby:matchStarted(players)
	end
	-- Anybody queued but not taken must not start a second match on their own.
	self.lobby:dropStart(startIds)
	if #players == 0 then
		return
	end

	-- Dead players stay dead until a beacon respawns them (or the match ends).
	Players.CharacterAutoLoads = false

	-- Squads: lobby squads and parties stay together, fill-willing groups top up.
	local byId = {}
	for _, player in players do
		byId[player.UserId] = player
	end
	local squadLists = {}
	for _, ids in SquadBuilder.build(self.lobbySquads:groups(players), settings.squadSize, rng) do
		local list = {}
		for _, userId in ids do
			table.insert(list, byId[userId])
		end
		table.insert(squadLists, list)
	end
	local roster = Roster.new()
	roster:addSquads(squadLists)
	if settings.dummySquads > 0 then
		for _, models in Dummies.spawn(settings.dummySquads, settings.squadSize, rng) do
			roster:addDummySquad(models)
		end
	end
	self.roster = roster
	self._ending = false
	self.downed:onMatchStart()

	local shipSquads = {}
	for _, squad in roster.squads do
		local squadPlayers = {}
		for _, member in squad.members do
			member.model = if member.player then member.player.Character else member.model
			local player = member.player
			if player then
				player:SetAttribute(PlayerAttributes.SquadId, squad.id)
				player:SetAttribute(PlayerAttributes.SquadSlot, member.slot)
				player:SetAttribute(PlayerAttributes.MatchAlive, true)
				player:SetAttribute(PlayerAttributes.Placement, 0)
				table.insert(squadPlayers, player)
			end
			self:_watchCombatant(member)
		end
		if #squadPlayers > 0 then
			table.insert(shipSquads, { squadId = squad.id, players = squadPlayers })
		end
	end
	self.folder:SetAttribute("SquadsAtStart", roster.squadsAtStart)
	self:_updateCounts()
	MatchStats.begin(players)

	if MatchConfig.LegendSelect.Enabled then
		self:_runLegendSelect(shipSquads, settings, rng)
		if self._ending then
			return
		end
		-- The last picker leads the squad (they go first in the ship). Players who
		-- left during select are dropped.
		for _, entry in shipSquads do
			for i = #entry.players, 1, -1 do
				if entry.players[i].Parent ~= Players then
					table.remove(entry.players, i)
				end
			end
			table.sort(entry.players, function(a, b)
				local aLeads = a:GetAttribute(PlayerAttributes.Jumpmaster) == true
				local bLeads = b:GetAttribute(PlayerAttributes.Jumpmaster) == true
				if aLeads ~= bLeads then
					return aLeads
				end
				return (a:GetAttribute(PlayerAttributes.SquadSlot) or 0)
					< (b:GetAttribute(PlayerAttributes.SquadSlot) or 0)
			end)
		end
	end

	-- Ring
	local map = MatchConfig.Map
	local ringConfig = MatchConfig.Ring
	-- Backward schedule from an end zone when the map has them; the forward builder is the fallback.
	local phases = EndZones.buildSchedule(rng, settings)
	if not phases then
		phases = RingMath.buildSchedule(
			rng,
			ringConfig.Rounds,
			RingMath.flat(map.Center),
			MatchConfig.studs(map.SizeMeters),
			ringConfig.StartRadiusScale,
			ringConfig.EdgeBias,
			settings.ringHiddenTime,
			settings.ringTimeScale,
			nil
		)
	end
	self.ring = Ring.new(self.folder, phases)
	self.oob = OutOfBounds.new(function(combatant)
		self:_eliminateCombatant(combatant, "OutOfBounds")
	end)
	self.ring:start(ringConfig.TickInterval)

	-- Drop ship
	self.ship = DropShip.new(self.folder, rng, settings.shipFlightTime)
	self.ship.onJumpmasterChanged = function(_, newLeader)
		self:_banner(newLeader, "You are the jumpmaster", "jumpmaster")
	end
	self.ship.onFormationLost = function(follower)
		self:_banner(follower, "Lost formation - flying solo", "info")
	end
	self.ship:launch(shipSquads)
	self:_setState(States.Dropping, self.ship.launchTime + settings.shipFlightTime)
	for _, entry in shipSquads do
		local jumpmaster = entry.players[1]
		self:_banner(jumpmaster, "You are the jumpmaster", "jumpmaster")
	end
	if settings.debug then
		local speed = 1 / settings.ringTimeScale
		local text = "Debug match: %d dummy squads, ring %.1fx faster"
		self:_feed(string.format(text, settings.dummySquads, speed))
	end

	-- Main loop
	while not self._ending do
		local now = Workspace:GetServerTimeNow()
		local started = self.ring:update(now, roster:aliveCombatants(), function() end)
		if started then
			self:_announcePhase(started)
		end
		if self.state == States.Dropping and self.ship:isFinished() then
			self:_setState(States.Playing, nil)
		end
		self.oob:update(now, roster:aliveCombatants())
		self.spectate:update()
		self:_checkForEnd()
		task.wait(UPDATE_INTERVAL)
	end
end

-- ─── Legend select ──────────────────────────────────────────────────────────

local function shuffled(list: { any }, rng: Random): { any }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

-- Each squad picks legends in a random turn order, one of each per squad. The
-- last picker becomes jumpmaster. Runs every human squad in parallel.
function MatchService:_runLegendSelect(shipSquads: { any }, settings: any, rng: Random)
	local config = MatchConfig.LegendSelect
	local startTime = Workspace:GetServerTimeNow()
	self._picks = {}
	local pickedBy = {} :: { [number]: Player } -- userId -> player, this select only
	self._pickedBy = pickedBy

	for _, entry in shipSquads do
		local order = shuffled(entry.players, rng)
		local ids, preferred = {}, {}
		for index, player in order do
			table.insert(ids, player.UserId)
			pickedBy[player.UserId] = player
			player:SetAttribute(PlayerAttributes.PickOrder, index)
			player:SetAttribute(PlayerAttributes.SquadSlot, index)
			player:SetAttribute(PlayerAttributes.PickLocked, false)
			player:SetAttribute(PlayerAttributes.Jumpmaster, false)
			local legend = player:GetAttribute("Legend")
			if type(legend) == "string" then
				preferred[player.UserId] = legend
			end
			local combatant = self.roster:get(player)
			if combatant then
				combatant.slot = index
			end
			-- Stand still in the lobby until the ship takes you.
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if character and root and root:IsA("BasePart") then
				MovementHandoff.set(character, "Select")
				root.Anchored = true
			end
		end
		local pick = LegendPick.new(ids, Legends.order, settings.legendTurnTime, startTime, preferred)
		self._picks[entry.squadId] = pick
		local first = pickedBy[pick:current() :: number]
		first:SetAttribute(PlayerAttributes.PickTurnEndsAt, pick:turnEndsAt())
	end

	-- Fewest-turns-first is not needed: all squads share one clock and finish together
	-- or earlier. Squads of one human are done after a single turn.
	self:_setState(States.LegendSelect, startTime + settings.legendTurnTime * settings.squadSize)
	local function allDone(): boolean
		for _, pick in self._picks do
			if not pick:isDone() then
				return false
			end
		end
		return true
	end
	while not allDone() and not self._ending do
		local now = Workspace:GetServerTimeNow()
		for _, pick in self._picks do
			for _, made in pick:tick(now) do
				self:_applyPick(pick, made.userId, made.legend, pickedBy)
			end
		end
		task.wait(SELECT_STEP)
	end

	-- Lineup reveal, then the ship.
	if not self._ending and config.RevealTime > 0 then
		self.folder:SetAttribute("LegendReveal", true)
		self:_setState(States.LegendSelect, Workspace:GetServerTimeNow() + config.RevealTime)
		task.wait(config.RevealTime)
		self.folder:SetAttribute("LegendReveal", false)
	end
	for _, player in pickedBy do
		player:SetAttribute(PlayerAttributes.PickTurnEndsAt, 0)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") and root.Parent then
			root.Anchored = false
			MovementHandoff.set(character, nil)
		end
	end
	self._picks = {}
end

-- Records a locked pick: sets the legend, hands the turn on, names the jumpmaster.
function MatchService:_applyPick(pick: any, userId: number, legend: string, pickedBy: { [number]: Player })
	local player = pickedBy[userId]
	if player and player.Parent == Players then
		AbilityService.setLegend(player, legend)
		player:SetAttribute(PlayerAttributes.PickLocked, true)
		player:SetAttribute(PlayerAttributes.PickTurnEndsAt, 0)
	end
	local nextId = pick:current()
	if nextId then
		local nextPlayer = pickedBy[nextId]
		if nextPlayer then
			nextPlayer:SetAttribute(PlayerAttributes.PickTurnEndsAt, pick:turnEndsAt())
		end
	end
	self:_markJumpmaster(pick, pickedBy)
end

function MatchService:_markJumpmaster(pick: any, pickedBy: { [number]: Player })
	if not MatchConfig.LegendSelect.LastPickerIsJumpmaster then
		return
	end
	local leader = pick:jumpmaster()
	if not pick:isDone() then
		leader = nil
	end
	for _, pickEntry in pick:picks() do
		local player = pickedBy[pickEntry.userId]
		if player then
			player:SetAttribute(PlayerAttributes.Jumpmaster, pickEntry.userId == leader)
		end
	end
end

-- A player left during legend select.
function MatchService:_removeFromPick(player: Player)
	if self.state ~= States.LegendSelect then
		return
	end
	local squadId = player:GetAttribute(PlayerAttributes.SquadId)
	local pick = self._picks[squadId]
	if not pick then
		return
	end
	pick:remove(player.UserId, Workspace:GetServerTimeNow())
	-- The next player's turn clock restarts; publish it.
	local nextId = pick:current()
	if nextId then
		local nextPlayer = Players:GetPlayerByUserId(nextId)
		if nextPlayer then
			nextPlayer:SetAttribute(PlayerAttributes.PickTurnEndsAt, pick:turnEndsAt())
		end
	end
	self:_markJumpmaster(pick, self._pickedBy)
end

function MatchService:_announcePhase(phase: RingMath.Phase)
	if phase.kind == "Preview" then
		self:_banner(nil, string.format("Ring %d revealed", phase.round), "ring")
	elseif phase.kind == "Closing" then
		self:_banner(nil, string.format("Ring %d closing", phase.round), "ring")
	elseif phase.kind == "Closed" then
		self:_banner(nil, "Final ring closed", "ring")
	end
end

-- ─── Eliminations and the end ───────────────────────────────────────────────

-- Public: knock a player out of the match (used by Died, leaving, and later systems).
function MatchService:eliminate(player: Player, cause: string)
	local combatant = self.roster and self.roster:get(player)
	if not combatant then
		return
	end
	if cause == "left" then
		self.downed:onLeft(combatant)
	end
	if combatant.recoverable then
		self.downed:finalizeRecoverable(combatant)
		self:_markOut(combatant)
		self:_feedEliminated(
			combatant,
			combatant.name .. " " .. (if cause == "left" then "left" else "was eliminated")
		)
		self:_updateCounts()
	elseif combatant.alive then
		self:_removeForGood(combatant, cause)
	end
end

function MatchService:_eliminateCombatant(combatant: Roster.Combatant, cause: string)
	if self.state == States.Waiting or self.state == States.Ending or not combatant.alive then
		return
	end
	local squad, placement = self.roster:eliminate(combatant)
	local player = combatant.player
	if player then
		player:SetAttribute(PlayerAttributes.MatchAlive, false)
		MatchStats.out(player)
		if self.ship then
			self.ship:removePlayer(player)
		end
		local character = combatant.model
		if character and character.Parent then
			MovementHandoff.set(character, nil)
			character:SetAttribute(CharacterAttributes.InShip, false)
			character:SetAttribute(CharacterAttributes.Skydiving, false)
		end
	end

	local how = "was eliminated"
	if cause == "ring" then
		how = "was taken by the ring"
	elseif cause == "left" then
		how = "left"
	end
	self:_feedEliminated(combatant, combatant.name .. " " .. how)

	if squad and placement then
		for _, member in squad.members do
			if member.player then
				member.player:SetAttribute(PlayerAttributes.Placement, placement)
				self:_banner(member.player, string.format("Squad eliminated · #%d", placement), "eliminated")
			end
		end
		self:_feed(string.format("Squad %d eliminated · #%d", squad.id, placement))
		self.downed:onSquadOut(squad)
	end
	self:_updateCounts()
	self:_checkForEnd()
end

function MatchService:_checkForEnd()
	local roster = self.roster
	if self._ending or not roster then
		return
	end
	local winner = roster:winner()
	-- With a single squad (solo testing without dummies) there's no "last squad" to wait for.
	local decided = roster.squadsAtStart > 1 and winner ~= nil
	local nobody = roster.aliveSquads == 0 or roster:aliveHumanCount() == 0
	if decided or nobody then
		self._ending = true
		self._winner = if decided then winner else nil
	end
end

function MatchService:_runEnding()
	local settings = self.settings
	local roster = self.roster
	if self.ring then
		self.ring:stop()
	end
	if self.ship then
		self.ship:destroy()
	end

	local now = Workspace:GetServerTimeNow()
	MatchStats.finish()
	self:_setState(States.Ending, now + settings.endScreenTime)

	local winner = self._winner
	if winner then
		winner.placement = 1
		local names = {}
		for _, member in winner.members do
			table.insert(names, member.name)
			if member.player then
				member.player:SetAttribute(PlayerAttributes.Placement, 1)
			end
		end
		self.folder:SetAttribute("ChampionSquad", winner.id)
		self.folder:SetAttribute("ChampionNames", table.concat(names, ", "))
		for _, member in winner.members do
			if member.player then
				self:_banner(member.player, "You are the champions", "champion")
			end
		end
	elseif roster then
		self.folder:SetAttribute("ChampionSquad", 0)
		self.folder:SetAttribute("ChampionNames", "")
	end

	-- A debug abort skips the champion screen: you asked to go back to the lobby.
	task.wait(if self._aborted then 0.5 else settings.endScreenTime)
	self._aborted = false

	-- Back to the lobby.
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._connections = {}
	for _, connections in self._watch do
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	self._watch = {}
	self._watching = {}
	self.downed:reset()
	self.spectate:reset()
	self.roster = nil
	self.ring = nil
	self.ship = nil
	self._winner = nil
	Dummies.clear()
	for _, player in Players:GetPlayers() do
		-- Players who stayed in the lobby keep their character; only match players respawn.
		local wasInMatch = (player:GetAttribute(PlayerAttributes.SquadId) or 0) ~= 0
		self:_resetPlayer(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if wasInMatch or not humanoid or humanoid.Health <= 0 then
			pcall(function()
				player:LoadCharacter()
			end)
		end
	end
	self.lobbySquads:refresh()
	self.lobby:matchEnded()
	Players.CharacterAutoLoads = true
	self.folder:SetAttribute("ChampionSquad", 0)
	self.folder:SetAttribute("ChampionNames", "")
	self.folder:SetAttribute("SquadsAtStart", 0)
	self:_updateCounts()
end

-- ─── Requests ───────────────────────────────────────────────────────────────

-- True when the character is close enough to the ground to have landed. The
-- server also ends skydives by itself once a diver settles; this only stops a
-- client from ending its skydive early high in the air.
local function nearGround(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	return Workspace:Raycast(root.Position, Vector3.new(0, -LANDED_MAX_HEIGHT, 0), params) ~= nil
end

-- Ship and skydive requests carry no argument.
local SHIP_REQUESTS = {
	[Requests.Jump] = true,
	[Requests.HandOff] = true,
	[Requests.BreakOff] = true,
	[Requests.Landed] = true,
}

-- The player a user-id argument names, if they are in this server (and not the sender).
local function playerArg(player: Player, arg: unknown): Player?
	if not RemoteGuard.isInteger(arg, 1, MAX_USER_ID) then
		return nil
	end
	local target = Players:GetPlayerByUserId(arg :: number)
	if target == player then
		return nil
	end
	return target
end

function MatchService:_onRequest(player: Player, request: unknown, arg: unknown)
	if not RemoteGuard.isOneOf(request, Requests) then
		RemoteGuard.reject(player, "MatchRemote", "unknown request")
		return
	end
	local now = os.clock()
	if now - (self._lastRequest[player] or 0) < REQUEST_COOLDOWN then
		RemoteGuard.reject(player, "MatchRemote", "too fast")
		return
	end
	self._lastRequest[player] = now

	if request == Requests.PickLegend then
		self:_onPickRequest(player, arg)
		return
	end
	if request == Requests.SpectateNext then
		if arg ~= 1 and arg ~= -1 then
			RemoteGuard.reject(player, "MatchRemote", "SpectateNext needs 1 or -1")
			return
		end
		self.spectate:next(player, arg :: number)
		return
	end
	if request == Requests.LeaveMatch then
		if arg ~= nil then
			RemoteGuard.reject(player, "MatchRemote", "unexpected argument")
			return
		end
		self.spectate:leave(player)
		return
	end
	if request == Requests.DebugStart or request == Requests.DebugAbort then
		self:_onDebugRequest(player, request, arg)
		return
	end
	if
		request == Requests.SetReady
		or request == Requests.Queue
		or request == Requests.SetMode
		or request == Requests.Requeue
	then
		self.lobby:onRequest(player, request :: string, arg)
		return
	end
	if request == Requests.SetFill then
		if type(arg) ~= "boolean" then
			RemoteGuard.reject(player, "MatchRemote", "SetFill needs a boolean")
			return
		end
		self.lobbySquads:setFill(player, arg)
		return
	end
	if
		request == Requests.Invite
		or request == Requests.AcceptInvite
		or request == Requests.DeclineInvite
		or request == Requests.Kick
		or request == Requests.LeaveSquad
	then
		self:_onSquadRequest(player, request, arg)
		return
	end

	-- Everything below is a ship request: no argument allowed.
	if arg ~= nil or not SHIP_REQUESTS[request] then
		RemoteGuard.reject(player, "MatchRemote", "unexpected argument")
		return
	end
	-- Balloon redeploys (Traversal) skydive without a drop ship.
	if request == Requests.Landed and Redeploy.isActive(player) then
		if not nearGround(player) then
			RemoteGuard.reject(player, "MatchRemote", "landed while still high up")
			return
		end
		Redeploy.finish(player)
		return
	end
	local ship = self.ship
	if not ship then
		return
	end
	if request == Requests.Jump then
		ship:requestJump(player)
	elseif request == Requests.HandOff then
		ship:requestHandOff(player)
	elseif request == Requests.BreakOff then
		ship:requestBreakOff(player)
	elseif request == Requests.Landed then
		if not nearGround(player) then
			RemoteGuard.reject(player, "MatchRemote", "landed while still high up")
			return
		end
		ship:finishSkydive(player)
	end
end

-- Studio debug keys. Refused on live servers (and outside debug mode) no matter what the client says.
function MatchService:_onDebugRequest(player: Player, request: string, arg: unknown)
	if arg ~= nil then
		RemoteGuard.reject(player, "MatchRemote", "unexpected argument")
		return
	end
	if not MatchConfig.debugControlsEnabled() then
		RemoteGuard.reject(player, "MatchRemote", "debug controls are off")
		return
	end
	if request == Requests.DebugStart then
		if self.state == States.Waiting then
			self.lobby:debugQueue(player)
			self._debugStart = true
		end
	elseif self.state ~= States.Waiting and self.state ~= States.Ending and not self._ending then
		self._aborted = true
		self._winner = nil
		self._ending = true
		self:_feed("Debug: match aborted, back to the lobby")
	end
end

-- True when the player is not in the running match (they stay in the lobby).
function MatchService:_inLobby(player: Player): boolean
	return (player:GetAttribute(PlayerAttributes.SquadId) or 0) == 0
end

-- Lobby squad requests: while the lobby is open, or between players who are both outside the match.
function MatchService:_onSquadRequest(player: Player, request: string, arg: unknown)
	if request == Requests.LeaveSquad then
		if arg ~= nil then
			RemoteGuard.reject(player, "MatchRemote", "unexpected argument")
		elseif self.state == States.Waiting or self:_inLobby(player) then
			self.lobbySquads:leave(player)
		end
		return
	end
	if request == Requests.Invite and not self._inviteLimiter:allow(player) then
		RemoteGuard.reject(player, "MatchRemote", "invite flood")
		return
	end
	local target = playerArg(player, arg)
	if not target then
		RemoteGuard.reject(player, "MatchRemote", "bad player argument")
		return
	end
	if self.state ~= States.Waiting and not (self:_inLobby(player) and self:_inLobby(target)) then
		return
	end
	if request == Requests.Invite then
		self.lobbySquads:invite(player, target)
	elseif request == Requests.AcceptInvite then
		self.lobbySquads:accept(player, target)
	elseif request == Requests.DeclineInvite then
		self.lobbySquads:decline(player, target)
	elseif request == Requests.Kick then
		self.lobbySquads:kick(player, target)
	end
end

-- PickLegend(legendId): only in legend select, only on your turn, never a taken legend.
function MatchService:_onPickRequest(player: Player, arg: unknown)
	if not RemoteGuard.isShortString(arg, 32) or not Legends.get(arg :: string) then
		RemoteGuard.reject(player, "MatchRemote", "bad legend id")
		return
	end
	if self.state ~= States.LegendSelect then
		RemoteGuard.reject(player, "MatchRemote", "pick outside legend select")
		return
	end
	local squadId = player:GetAttribute(PlayerAttributes.SquadId)
	local pick = self._picks[squadId]
	if not pick then
		return
	end
	local ok, reason = pick:pick(player.UserId, arg :: string, Workspace:GetServerTimeNow())
	if not ok then
		RemoteGuard.reject(player, "MatchRemote", "pick refused: " .. tostring(reason))
		return
	end
	self:_applyPick(pick, player.UserId, arg :: string, self._pickedBy)
end

return MatchService
