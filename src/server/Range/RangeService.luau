--[[
	RangeService

	The server side of the range's settings (docs/specs/firing-range.md 7.3):

	  - shared settings live as attributes on ReplicatedStorage.DriftlineRange
	    (Range_<Key>); personal ones (hit markers, dynamic stats, debug overlay)
	    never reach the server
	  - the range leader (first player in, RangeLeader) is the only one who may
	    change shared settings or reset the dummies
	  - RangeSet / RangeAction are the only client requests, both through
	    RemoteGuard: enum names only, no numbers, bounds + leader + not-in-match
	    checks, rate limited
	  - a "Range settings" prompt on the range console in the armory shed

	Dummies read the settings through RangeDummies.applySettings. Later tasks
	read the same attributes (TargetSpeed for the carriages, InfiniteAmmo for
	the armory).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
local RangeLeader = require(ReplicatedStorage.Shared.Range.RangeLeader)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local RangeDummies = require(script.Parent.RangeDummies)

local RangeService = {}

RangeService.ConsoleTag = "DriftlineRangeConsole"
RangeService.PromptName = RangeNet.ConsolePromptName

local folder: Folder? = nil
local remotes: { [string]: RemoteEvent } = {}
local leader = RangeLeader.new(RangeConfig.Leader.AwaySeconds)
local limiters: { Set: any, Action: any } = nil :: any
local started = false

-- ─── Presence ───────────────────────────────────────────────────────────────

local function inRange(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local position = root.Position
	return RangeLayout.inBounds(position.X, position.Z) and position.Y > -20
end
RangeService.inRange = inRange

local function inMatch(player: Player): boolean
	return player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true
end

local function playersInRange(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if inRange(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function notifyRange(payload: { [string]: any })
	for _, player in playersInRange() do
		remotes.RangeEvent:FireClient(player, payload)
	end
end

local function publishLeader()
	if not folder then
		return
	end
	local userId = leader:current() or 0
	if folder:GetAttribute(RangeSettings.LeaderAttribute) ~= userId then
		folder:SetAttribute(RangeSettings.LeaderAttribute, userId)
		notifyRange({ kind = "LeaderChanged", userId = userId })
	end
end

local function presence()
	local t = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		leader:setInRange(player.UserId, inRange(player), t)
	end
	leader:update(t)
	publishLeader()
end

-- ─── Settings ───────────────────────────────────────────────────────────────

local function currentShared(): { [string]: string }
	local values = RangeSettings.sharedDefaults()
	if folder then
		for key in values do
			local stored = folder:GetAttribute(RangeSettings.sharedAttribute(key))
			if type(stored) == "string" and RangeSettings.isValid(key, stored) then
				values[key] = stored
			end
		end
	end
	return values
end
RangeService.currentShared = currentShared

local function apply(key: string, value: string)
	if not folder then
		return
	end
	folder:SetAttribute(RangeSettings.sharedAttribute(key), value)
	RangeDummies.applySettings(RangeSettings.forDummies(currentShared()))
end

-- Shared checks for both remotes: the sender must be the leader, standing in the
-- range and not in a running match.
local function leaderChecks(player: Player, remoteName: string): boolean
	if inMatch(player) then
		RemoteGuard.reject(player, remoteName, "in a match")
		return false
	end
	if not inRange(player) then
		RemoteGuard.reject(player, remoteName, "outside the range")
		return false
	end
	if leader:current() ~= player.UserId then
		RemoteGuard.reject(player, remoteName, "not the range leader")
		return false
	end
	return true
end

local function onSet(player: Player, key: any, value: any)
	if not RemoteGuard.isShortString(key, 24) or not RemoteGuard.isShortString(value, 16) then
		return RemoteGuard.reject(player, "Range.Set", "malformed request")
	end
	if not limiters.Set:allow(player) then
		return RemoteGuard.reject(player, "Range.Set", "rate limit")
	end
	if not RangeSettings.isShared(key) then
		return RemoteGuard.reject(player, "Range.Set", "not a shared setting")
	end
	if not RangeSettings.isValid(key, value) then
		return RemoteGuard.reject(player, "Range.Set", "value not allowed")
	end
	if not leaderChecks(player, "Range.Set") then
		return
	end
	if currentShared()[key] == value then
		return
	end
	apply(key, value)
	notifyRange({ kind = "Notice", text = RangeSettings.describe(key, value), by = player.UserId })
end

local function onAction(player: Player, action: any)
	if not RemoteGuard.isShortString(action, 16) or RangeNet.Actions[action] ~= true then
		return RemoteGuard.reject(player, "Range.Action", "malformed request")
	end
	if not limiters.Action:allow(player) then
		return RemoteGuard.reject(player, "Range.Action", "rate limit")
	end
	if action == "TakeLead" then
		if inMatch(player) or not inRange(player) then
			return RemoteGuard.reject(player, "Range.Action", "cannot take the lead here")
		end
		local t = Workspace:GetServerTimeNow()
		leader:setInRange(player.UserId, true, t)
		if leader:takeLead(player.UserId, t) then
			publishLeader()
		end
		return
	end
	-- ResetDummies
	if not leaderChecks(player, "Range.Action") then
		return
	end
	RangeDummies.resetAll()
	notifyRange({ kind = "Notice", text = "Dummies reset", by = player.UserId })
end

-- ─── Console prompt ─────────────────────────────────────────────────────────

local function attachPrompt(console: Instance)
	if
		console:GetAttribute("RangeConsole") ~= "Settings"
		or console:FindFirstChild(RangeService.PromptName, true)
	then
		return
	end
	local anchor = console:FindFirstChild("Body", true) or console:FindFirstChildWhichIsA("BasePart", true)
	if not anchor or not anchor:IsA("BasePart") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = RangeService.PromptName
	prompt.ActionText = "Range settings"
	prompt.ObjectText = "Range control"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = anchor
end

-- ─── Start ──────────────────────────────────────────────────────────────────

function RangeService.start()
	if started then
		return
	end
	started = true
	remotes = RangeNet.ensureRemotes()
	folder = ReplicatedStorage:FindFirstChild(RangeNet.FolderName) :: Folder
	limiters = {
		Set = RemoteGuard.newLimiter(RangeConfig.Limits.Set.rate, RangeConfig.Limits.Set.burst),
		Action = RemoteGuard.newLimiter(RangeConfig.Limits.Action.rate, RangeConfig.Limits.Action.burst),
	}

	for key, value in RangeSettings.sharedDefaults() do
		(folder :: Folder):SetAttribute(RangeSettings.sharedAttribute(key), value)
	end
	(folder :: Folder):SetAttribute(RangeSettings.LeaderAttribute, 0)
	RangeDummies.applySettings(RangeSettings.forDummies(currentShared()))

	remotes.RangeSet.OnServerEvent:Connect(onSet)
	remotes.RangeAction.OnServerEvent:Connect(onAction)

	Players.PlayerRemoving:Connect(function(player)
		leader:remove(player.UserId)
		limiters.Set:forget(player)
		limiters.Action:forget(player)
		publishLeader()
	end)

	for _, console in CollectionService:GetTagged(RangeService.ConsoleTag) do
		attachPrompt(console)
	end
	CollectionService:GetInstanceAddedSignal(RangeService.ConsoleTag):Connect(attachPrompt)

	task.spawn(function()
		while true do
			presence()
			task.wait(RangeConfig.PresenceInterval)
		end
	end)
end

return RangeService
