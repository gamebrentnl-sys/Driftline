--[[
	MatchShared

	Names both sides agree on: match states, attribute names and the remote.

	The server keeps the whole match state as attributes on a folder called
	ReplicatedStorage.DriftlineMatch, so every client can read it and draw the
	HUD, ring and ship by itself. Times are server times from
	Workspace:GetServerTimeNow(), so all clients count down together.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchShared = {}

MatchShared.FOLDER_NAME = "DriftlineMatch"
MatchShared.REMOTE_NAME = "MatchRemote"

MatchShared.States = {
	Waiting = "Waiting", -- lobby: waiting for players, then a countdown
	LegendSelect = "LegendSelect", -- squads are formed; each squad picks legends in turn
	Dropping = "Dropping", -- ship flying, players jumping and skydiving
	Playing = "Playing", -- everyone has landed
	Ending = "Ending", -- champion / placement screen
}

MatchShared.RingPhases = {
	Hidden = "Hidden", -- ring 1 not revealed yet
	Preview = "Preview", -- next ring shown, counting down to the close
	Closing = "Closing", -- ring moving and shrinking
	Closed = "Closed", -- final ring has closed
}

-- Attributes on a Player.
MatchShared.PlayerAttributes = {
	SquadId = "SquadId", -- number, 0 = not in a match
	SquadSlot = "SquadSlot", -- 1..3 within the squad
	MatchAlive = "MatchAlive", -- boolean, still in the running
	Jumpmaster = "Jumpmaster", -- boolean
	FollowLeader = "FollowLeader", -- UserId of the jumpmaster you follow, 0 = flying solo
	Placement = "Placement", -- number once your squad is out (1 = champion)
	PickOrder = "PickOrder", -- 1..3: your turn in legend select (SquadSlot follows it)
	PickTurnEndsAt = "PickTurnEndsAt", -- server time your pick turn ends, 0 = not your turn
	PickLocked = "PickLocked", -- boolean, you have locked in a legend
	LobbySquadId = "LobbySquadId", -- number, 0 = not in a lobby squad
	LobbySquadLeader = "LobbySquadLeader", -- boolean
	Spectating = "Spectating", -- boolean: the server has you watching a squadmate
	SpectateTarget = "SpectateTarget", -- UserId of the squadmate you watch, 0 = nobody
	FillSquad = "DL_FillSquad", -- boolean (default true): accept strangers to fill the squad
	-- Main lobby queue (LobbyService writes these; clients never set them).
	LobbyReady = "LobbyReady", -- boolean: squad member is ready (leaders and solo players: always false)
	Queued = "Queued", -- boolean: in the queue for the next match
	QueueSince = "QueueSince", -- server time the group queued, 0 = not queued
	LobbyMode = "LobbyMode", -- mode id of your group ("Trios", "ProvingYard")
	Requeue = "Requeue", -- boolean: pressed QUEUE AGAIN on the end screen
}

-- Attributes on the DriftlineMatch folder written by LobbyService.
MatchShared.QueueAttributes = {
	State = "QueueState", -- Idle | Searching | Starting | InProgress
	Count = "QueueCount", -- players queued
	Needed = "QueueNeeded", -- players needed to start
	StartsAt = "QueueStartsAt", -- server time the countdown ends, 0 = none
	LockAt = "QueueLockAt", -- server time after which cancel is refused, 0 = none
}

-- Attributes on a character Model.
MatchShared.CharacterAttributes = {
	InShip = "DriftlineInShip",
	Skydiving = "DriftlineSkydiving",
}

-- Client -> server requests.
MatchShared.Requests = {
	Jump = "Jump", -- leave the ship (the jumpmaster takes the linked squad along)
	HandOff = "HandOff", -- jumpmaster passes the role to a squadmate
	BreakOff = "BreakOff", -- stop following the jumpmaster
	Landed = "Landed", -- skydive finished
	Invite = "Invite", -- (userId) invite a lobby player to your squad
	AcceptInvite = "AcceptInvite", -- (userId of the inviter)
	DeclineInvite = "DeclineInvite", -- (userId of the inviter)
	LeaveSquad = "LeaveSquad", -- leave your lobby squad
	Kick = "Kick", -- (userId) lobby squad leader removes a member
	SetFill = "SetFill", -- (boolean) fill the squad with strangers
	SetReady = "SetReady", -- (boolean) squad member ready / unready
	Queue = "Queue", -- (boolean) leader or solo: queue the group (true) / cancel (false, any member)
	SetMode = "SetMode", -- (modeId) leader or solo picks the mode
	Requeue = "Requeue", -- QUEUE AGAIN on the end screen
	PickLegend = "PickLegend", -- (legendId) lock in a legend on your turn
	SpectateNext = "SpectateNext", -- (1 | -1) watch the next / previous living squadmate
	LeaveMatch = "LeaveMatch", -- stop spectating and go back to the lobby
	DebugStart = "DebugStart", -- Studio debug only: start the match now
	DebugAbort = "DebugAbort", -- Studio debug only: end the running match, back to the lobby
}

-- Server -> client events.
MatchShared.Events = {
	Banner = "Banner", -- (text, kind) big centred message
	Feed = "Feed", -- (text) small line in the feed
	Kill = "Kill", -- (KillEvent payload) structured kill-feed line: killer, weapon, kind, headshot
	SquadInvite = "SquadInvite", -- (fromUserId) someone invited you to a squad
}

-- Waits for the folder the server creates (client side).
function MatchShared.waitForFolder(): Folder
	return ReplicatedStorage:WaitForChild(MatchShared.FOLDER_NAME) :: Folder
end

return MatchShared
