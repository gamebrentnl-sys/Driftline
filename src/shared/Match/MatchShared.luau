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
}

-- Server -> client events.
MatchShared.Events = {
	Banner = "Banner", -- (text, kind) big centred message
	Feed = "Feed", -- (text) small line in the feed
}

-- Waits for the folder the server creates (client side).
function MatchShared.waitForFolder(): Folder
	return ReplicatedStorage:WaitForChild(MatchShared.FOLDER_NAME) :: Folder
end

return MatchShared
