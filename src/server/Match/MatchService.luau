--[[
	MatchService

	The server-side battle royale loop:

	  Waiting  → players gather in the lobby (the movement course). Once enough are
	             in, a countdown runs; it resets if players leave.
	  Dropping → squads are formed, the ring schedule starts and the drop ship
	             flies. Players jump with their jumpmaster and skydive down.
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
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)
local RingMath = require(ReplicatedStorage.Shared.Match.RingMath)
local Roster = require(script.Parent.Roster)
local Ring = require(script.Parent.Ring)
local DropShip = require(script.Parent.DropShip)
local Dummies = require(script.Parent.Dummies)
local MatchStats = require(script.Parent.MatchStats)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local DownedService = require(script.Parent.Parent.Downed.DownedService)

local States = MatchShared.States
local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes
local Requests = MatchShared.Requests
local Events = MatchShared.Events

local UPDATE_INTERVAL = 0.1
local RING_KILL_WINDOW = 3 -- a death within this many seconds of a ring hit counts as a ring death
local REQUEST_COOLDOWN = 0.2
local LANDED_MAX_HEIGHT = 30 -- studs: a "Landed" report must have ground this close below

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
	self._watch = {} :: { [any]: { RBXScriptConnection } }
	self._watching = {} :: { [Player]: boolean }
	self.downed = DownedService.new(self)

	local map = MatchConfig.Map
	folder:SetAttribute("MapCenter", map.Center)
	folder:SetAttribute("MapSize", MatchConfig.studs(map.SizeMeters))
	folder:SetAttribute("MapName", map.DisplayName or "")
	return self
end

function MatchService:start()
	self.downed:start()
	self.remote.OnServerEvent:Connect(function(player, request)
		self:_onRequest(player, request)
	end)
	Players.PlayerAdded:Connect(function(player)
		self:_resetPlayer(player)
	end)
	for _, player in Players:GetPlayers() do
		self:_resetPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._lastRequest[player] = nil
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

function MatchService:_resetPlayer(player: Player)
	player:SetAttribute(PlayerAttributes.SquadId, 0)
	player:SetAttribute(PlayerAttributes.SquadSlot, 0)
	player:SetAttribute(PlayerAttributes.MatchAlive, false)
	player:SetAttribute(PlayerAttributes.Jumpmaster, false)
	player:SetAttribute(PlayerAttributes.FollowLeader, 0)
	player:SetAttribute(PlayerAttributes.Placement, 0)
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
	self:_setState(States.Waiting, nil)

	local countdownEnds: number? = nil
	while true do
		self:_updateCounts()
		local count = #Players:GetPlayers()
		local now = Workspace:GetServerTimeNow()
		if count >= settings.minPlayersToStart then
			if not countdownEnds then
				countdownEnds = now + settings.lobbyCountdown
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
		self:_feed(combatant.name .. " was eliminated")
		self:_updateCounts()
	end
end

function MatchService:_runMatch()
	local settings = self.settings
	local rng = Random.new()
	local players = ensureCharacters(Players:GetPlayers())
	if #players == 0 then
		return
	end

	-- Dead players stay dead until a beacon respawns them (or the match ends).
	Players.CharacterAutoLoads = false

	-- Squads
	local roster = Roster.new()
	roster:addPlayers(players, settings.squadSize, rng)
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

	-- Ring
	local map = MatchConfig.Map
	local ringConfig = MatchConfig.Ring
	local phases = RingMath.buildSchedule(
		rng,
		ringConfig.Rounds,
		RingMath.flat(map.Center),
		MatchConfig.studs(map.SizeMeters),
		ringConfig.StartRadiusScale,
		ringConfig.EdgeBias,
		ringConfig.HiddenTime,
		settings.ringTimeScale,
		nil
	)
	self.ring = Ring.new(self.folder, phases)
	self.ring:start(ringConfig.TickInterval)

	-- Drop ship
	self.ship = DropShip.new(self.folder, rng, settings.shipFlightTime)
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
		self:_checkForEnd()
		task.wait(UPDATE_INTERVAL)
	end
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
		self:_feed(combatant.name .. " " .. (if cause == "left" then "left" else "was eliminated"))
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
	self:_feed(combatant.name .. " " .. how)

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

	task.wait(settings.endScreenTime)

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
	self.roster = nil
	self.ring = nil
	self.ship = nil
	self._winner = nil
	Dummies.clear()
	for _, player in Players:GetPlayers() do
		self:_resetPlayer(player)
		pcall(function()
			player:LoadCharacter()
		end)
	end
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

function MatchService:_onRequest(player: Player, request: unknown)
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

return MatchService
