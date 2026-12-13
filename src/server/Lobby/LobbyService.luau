--[[
	LobbyService (server)

	The main lobby's queue (spec 11, LB-A). LobbyQueue (pure) holds the rules; this
	file connects it to players: requests from MatchService, attributes on players and
	on the DriftlineMatch folder, notices, respawns for players who stay in the lobby
	while a match runs, and the start list MatchService takes when the countdown ends.

	Clients only read attributes and send SetReady / Queue / SetMode / Requeue;
	nothing here trusts a client value except after type checks.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local LobbyQueue = require(ReplicatedStorage.Shared.Lobby.LobbyQueue)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)

local PlayerAttributes = MatchShared.PlayerAttributes
local QueueAttributes = MatchShared.QueueAttributes
local Requests = MatchShared.Requests
local States = MatchShared.States

local STEP = 0.25
local RANGE_SPAWN_ATTRIBUTE = "DriftlineRangeSpawn" -- CFrame on Workspace, set by the firing range build

local LobbyService = {}
LobbyService.__index = LobbyService

-- match: MatchService (state, folder, lobbySquads, banner, debug flag).
function LobbyService.new(match: any)
	local self = setmetatable({}, LobbyService)
	self._match = match
	self._queue = LobbyQueue.new(LobbyConfig.DefaultMode)
	local limit = LobbyConfig.ToggleLimit
	self._limiter = RemoteGuard.newLimiter(limit.count / limit.window, limit.count)
	self._snapshot = nil :: LobbyQueue.Snapshot?
	self._running = false -- a match is starting or running
	self._startIds = nil :: { number }?
	self._connections = {} :: { [Player]: { RBXScriptConnection } }
	-- character -> set of mates it is persistent for (weak: characters go away on respawn)
	self._persist = setmetatable({}, { __mode = "k" }) :: { [Model]: { [Player]: boolean } }
	return self
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

function LobbyService:queue(): any
	return self._queue
end

-- ─── Players ────────────────────────────────────────────────────────────────

function LobbyService:_publishPlayer(player: Player)
	local flags = self._queue:flags(player.UserId)
	if not flags then
		return
	end
	player:SetAttribute(PlayerAttributes.LobbyReady, flags.ready)
	player:SetAttribute(PlayerAttributes.Queued, flags.queued)
	player:SetAttribute(PlayerAttributes.QueueSince, flags.since)
	player:SetAttribute(PlayerAttributes.LobbyMode, flags.mode)
	player:SetAttribute(PlayerAttributes.Requeue, flags.requeue)
end

-- A player who stays in the lobby while a match runs respawns by hand (CharacterAutoLoads is off).
function LobbyService:_respawnLater(player: Player)
	task.delay(Players.RespawnTime, function()
		if
			player.Parent == Players
			and not Players.CharacterAutoLoads
			and (player:GetAttribute(PlayerAttributes.SquadId) or 0) == 0
		then
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if not humanoid or humanoid.Health <= 0 then
				pcall(function()
					player:LoadCharacter()
				end)
			end
		end
	end)
end

function LobbyService:_hookCharacter(player: Player, character: Model)
	-- Squadmates need each other's characters on screen in the lobby even when far apart
	-- (StreamingEnabled): persistent per player, and added for each mate in _syncPersistence.
	pcall(function()
		character.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	end)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Connect(function()
		if not Players.CharacterAutoLoads and (player:GetAttribute(PlayerAttributes.SquadId) or 0) == 0 then
			self:_respawnLater(player)
		end
	end)
end

function LobbyService:_addPlayer(player: Player)
	self._queue:addPlayer(player.UserId)
	self:_publishPlayer(player)
	self._connections[player] = {
		player.CharacterAdded:Connect(function(character)
			self:_hookCharacter(player, character)
		end),
	}
	if player.Character then
		task.spawn(function()
			self:_hookCharacter(player, player.Character)
		end)
	elseif not Players.CharacterAutoLoads then
		-- Joined while a match runs: land in the lobby once.
		task.defer(function()
			if player.Parent == Players and not player.Character then
				pcall(function()
					player:LoadCharacter()
				end)
			end
		end)
	end
end

function LobbyService:start()
	Players.PlayerAdded:Connect(function(player)
		self:_addPlayer(player)
	end)
	for _, player in Players:GetPlayers() do
		self:_addPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._queue:playerLeft(player.UserId, function(userId)
			local who = Players:GetPlayerByUserId(userId)
			return if who then who.DisplayName else "A squadmate"
		end)
		self._limiter:forget(player)
		for _, connection in self._connections[player] or {} do
			connection:Disconnect()
		end
		self._connections[player] = nil
	end)
	task.spawn(function()
		while true do
			self:_step()
			task.wait(STEP)
		end
	end)
end

-- ─── Squadmate persistence (LB-B) ───────────────────────────────────────────

-- Each lobby squadmate's character is persistent for the others in the squad, so the
-- lineup can clone it from anywhere. Removed again when the squad changes.
function LobbyService:_syncPersistence()
	local wanted: { [Player]: { [Player]: boolean } } = {}
	for _, group in self._match.lobbySquads:lobbyGroups() do
		for _, userId in group.members do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				local mates = wanted[player] or {}
				wanted[player] = mates
				for _, otherId in group.members do
					local other = Players:GetPlayerByUserId(otherId)
					if other and other ~= player then
						mates[other] = true
					end
				end
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if not character then
			continue
		end
		local current = self._persist[character] or {}
		self._persist[character] = current
		local want = wanted[player] or {}
		for mate in want do
			if not current[mate] then
				current[mate] = true
				pcall(function()
					character:AddPersistentPlayer(mate)
				end)
			end
		end
		for mate in current do
			if not want[mate] then
				current[mate] = nil
				pcall(function()
					character:RemovePersistentPlayer(mate)
				end)
			end
		end
	end
end

-- ─── Per-step update ────────────────────────────────────────────────────────

function LobbyService:_context(): LobbyQueue.Context
	local match = self._match
	local settings = MatchConfig.resolve()
	local manual = MatchConfig.manualStart()
	local countdown = if manual
		then MatchConfig.DebugControls.StartDelay
		elseif settings.debug then MatchConfig.Debug.LobbyCountdown
		else LobbyConfig.StartCountdown
	return {
		mapReady = Workspace:GetAttribute("DriftlineMapReady") ~= false,
		released = not manual or match._debugStart == true,
		minPlayers = settings.minPlayersToStart,
		countdown = countdown,
		lockSeconds = LobbyConfig.LockSeconds,
		matchRunning = self._running or match.state ~= States.Waiting,
	}
end

function LobbyService:_step()
	local match = self._match
	self._queue:setGroups(match.lobbySquads:lobbyGroups())
	local snapshot = self._queue:tick(now(), self:_context())
	self._snapshot = snapshot
	local folder = match.folder
	folder:SetAttribute(QueueAttributes.State, snapshot.state)
	folder:SetAttribute(QueueAttributes.Count, snapshot.count)
	folder:SetAttribute(QueueAttributes.Needed, snapshot.needed)
	folder:SetAttribute(QueueAttributes.StartsAt, snapshot.startsAt)
	folder:SetAttribute(QueueAttributes.LockAt, snapshot.lockAt)
	for _, notice in self._queue:drainNotices() do
		for _, userId in notice.to do
			local who = Players:GetPlayerByUserId(userId)
			if who then
				match:_banner(who, notice.text, "info")
			end
		end
	end
	for _, player in Players:GetPlayers() do
		self:_publishPlayer(player)
	end
	self:_syncPersistence()
end

-- ─── Match hand-over ────────────────────────────────────────────────────────

-- Queued user ids when the countdown has ended, else nil.
function LobbyService:takeStart(): { number }?
	local snapshot = self._snapshot
	return if snapshot then snapshot.start else nil
end

function LobbyService:startsAt(): number
	local snapshot = self._snapshot
	return if snapshot then snapshot.startsAt else 0
end

-- MatchService calls this as soon as it takes the start list (no new countdown meanwhile).
function LobbyService:beginMatch()
	self._running = true
end

-- The players the match really took (after characters were ensured).
function LobbyService:matchStarted(players: { Player })
	local ids = {}
	for _, player in players do
		table.insert(ids, player.UserId)
	end
	self._queue:consume(ids)
end

function LobbyService:matchEnded()
	self._queue:matchEnded(now())
	self._running = false
	self:_step()
end

-- Players for _runMatch: the queued ones (or everybody with RequireQueue off).
function LobbyService:startPlayers(ids: { number }?): { Player }
	if not LobbyConfig.RequireQueue then
		return Players:GetPlayers()
	end
	local list = {}
	for _, userId in ids or self._queue:queuedIds() do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			table.insert(list, player)
		end
	end
	return list
end

-- ─── Requests ───────────────────────────────────────────────────────────────

function LobbyService:_modeUsable(modeId: string): boolean
	local mode = LobbyConfig.mode(modeId)
	if not mode or not mode.enabled then
		return false
	end
	if
		mode.requiresWorkspaceAttribute
		and Workspace:GetAttribute(mode.requiresWorkspaceAttribute) ~= true
	then
		return false
	end
	return true
end

-- Moves ready group members to the range entry (only when the range build published a spawn).
function LobbyService:_enterRange(userIds: { number })
	local spawn = Workspace:GetAttribute(RANGE_SPAWN_ATTRIBUTE)
	if typeof(spawn) ~= "CFrame" then
		return
	end
	for index, userId in userIds do
		local player = Players:GetPlayerByUserId(userId)
		local character = player and player.Character
		if player and character then
			local target = (spawn :: CFrame) * CFrame.new((index - 1) * 4, 0, 0)
			pcall(function()
				player:RequestStreamAroundAsync(target.Position)
			end)
			character:PivotTo(target)
		end
	end
end

function LobbyService:_inMatch(player: Player): boolean
	return (player:GetAttribute(PlayerAttributes.SquadId) or 0) ~= 0
end

function LobbyService:_toggleAllowed(player: Player): boolean
	if not self._limiter:allow(player) then
		RemoteGuard.reject(player, "MatchRemote", "queue toggle flood")
		return false
	end
	return true
end

-- Debug F6: queue the presser's group so the short match starts with them in it.
function LobbyService:debugQueue(player: Player)
	if LobbyConfig.RequireQueue and not self._running then
		self._queue:forceQueue(player.UserId, now())
	end
end

-- request is one of SetReady, Queue, SetMode, Requeue. The caller did the cooldown and the name check.
function LobbyService:onRequest(player: Player, request: string, arg: unknown)
	self:_handle(player, request, arg)
	self:_step() -- publish right away so the button answers at once
end

function LobbyService:_handle(player: Player, request: string, arg: unknown)
	local match = self._match
	local queue = self._queue
	if not queue:has(player.UserId) then
		return
	end
	if request == Requests.Requeue then
		if arg ~= nil then
			RemoteGuard.reject(player, "MatchRemote", "unexpected argument")
			return
		end
		if match.state == States.Ending then
			queue:requeue(player.UserId, true)
		end
		return
	end
	if request == Requests.SetMode then
		if not RemoteGuard.isShortString(arg, 24) then
			RemoteGuard.reject(player, "MatchRemote", "SetMode needs a mode id")
			return
		end
		if not self:_modeUsable(arg :: string) then
			match:_banner(player, "That mode is not available", "info")
			return
		end
		local ok, reason = queue:setMode(player.UserId, arg :: string)
		if not ok and reason == "only the leader picks" then
			match:_banner(player, "Only the squad leader picks the mode", "info")
		end
		return
	end
	if type(arg) ~= "boolean" then
		RemoteGuard.reject(player, "MatchRemote", `{request} needs a boolean`)
		return
	end
	if not self:_toggleAllowed(player) then
		return
	end
	if self:_inMatch(player) then
		return
	end
	if request == Requests.SetReady then
		queue:setReady(player.UserId, arg, now(), LobbyConfig.LockSeconds)
	elseif arg then
		self:_queueRequest(player)
	else
		local ok, reason = queue:cancel(player.UserId, now(), LobbyConfig.LockSeconds)
		if not ok and reason == "locked" then
			match:_banner(player, "The match is about to start", "info")
		end
	end
end

function LobbyService:_queueRequest(player: Player)
	local match = self._match
	local queue = self._queue
	local modeId = queue:mode(player.UserId)
	local mode = LobbyConfig.mode(modeId)
	if not mode or not self:_modeUsable(modeId) then
		match:_banner(player, "That mode is not available", "info")
		return
	end
	local isRange = mode.kind == "Range"
	local ok, _, members = queue:queue(player.UserId, now(), isRange)
	if not ok then
		return
	end
	if isRange then
		if members then
			self:_enterRange(members)
		end
		return
	end
	-- Studio debug: PLAY starts the short match like F6 does.
	if
		match.state == States.Waiting
		and MatchConfig.manualStart()
		and MatchConfig.DebugControls.PlayStartsMatch ~= false
	then
		match._debugStart = true
	end
end

return LobbyService
