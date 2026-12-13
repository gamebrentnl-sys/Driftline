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

	Dummies read the settings through RangeDummies.applySettings.

	Range inventory mode (FR-D, spec 7.6): a player who walks into the range
	outside a match gets an empty loot inventory (Inventory.activate with
	RangeConfig.Armory.StartKit) so they pick their kit from the armory like in
	a match. It ends LeaveGrace seconds after leaving the range, at once on
	death, and is left alone (the match takes over) when MatchAlive turns true.
	Infinite ammo is personal: the client asks with RangeAction InfiniteOn /
	InfiniteOff, the server flips the ledger and mirrors the choice in the
	player attribute RangeInfiniteAmmo.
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
local Inventory = require(script.Parent.Parent.Loot.Inventory)
local RangeDummies = require(script.Parent.RangeDummies)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local Armory = require(script.Parent.Armory)
local ItemCatalog = require(ReplicatedStorage.Shared.Loot.ItemCatalog)

local RangeService = {}

RangeService.ConsoleTag = "DriftlineRangeConsole"
RangeService.PromptName = RangeNet.ConsolePromptName

local folder: Folder? = nil
local remotes: { [string]: RemoteEvent } = {}
local leader = RangeLeader.new(RangeConfig.Leader.AwaySeconds)
local limiters: { Set: any, Action: any } = nil :: any
local started = false

type Mode = { leftAt: number? }
local modes: { [Player]: Mode } = {} -- players in range inventory mode
local infinitePref: { [Player]: boolean } = {} -- default On
-- Your kit survives stepping out of the range and back in (like the reference range);
-- it is dropped on death, when you leave the game or press RESET KIT.
local savedKit: { [Player]: { any } } = {}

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

local updateModes: (number) -> () -- range inventory mode, defined below

local function presence()
	local t = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		leader:setInRange(player.UserId, inRange(player), t)
	end
	leader:update(t)
	publishLeader()
	updateModes(t)
end

-- ─── Range inventory mode ───────────────────────────────────────────────────

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function applyInfinite(player: Player)
	local on = infinitePref[player] ~= false
	if modes[player] or Inventory.isActive(player) then
		player:SetAttribute(RangeNet.InfiniteAmmoAttribute, on)
		Inventory.setInfiniteAmmo(player, on)
	end
end

-- Backpack first so the slots exist, then armor, weapons and the rest.
local function kitOrder(items: { any }): { any }
	local function rank(item: any): number
		local id: string = item.id
		if string.sub(id, 1, 8) == "Backpack" then
			return 1
		elseif string.sub(id, 1, 5) == "Armor" then
			return 2
		elseif ItemCatalog.Items[id] and ItemCatalog.Items[id].Kind == "Weapon" then
			return 3
		end
		return 4
	end
	table.sort(items, function(a, b)
		return rank(a) < rank(b)
	end)
	return items
end

local function leaveMode(player: Player, deactivate: boolean, keepKit: boolean?)
	if not modes[player] then
		return
	end
	modes[player] = nil
	if keepKit and deactivate and not inMatch(player) and Inventory.isActive(player) then
		savedKit[player] = kitOrder(Inventory.takeAll(player))
	else
		savedKit[player] = nil
	end
	player:SetAttribute(RangeNet.InfiniteAmmoAttribute, nil)
	-- A match that took over the inventory keeps it.
	if deactivate and not inMatch(player) then
		Inventory.deactivate(player)
	end
end

local function enterMode(player: Player)
	local mode: Mode = {}
	modes[player] = mode
	task.spawn(function()
		local kit = savedKit[player] or RangeConfig.Armory.StartKit
		savedKit[player] = nil
		Inventory.activate(player, kit)
		if modes[player] == mode then
			applyInfinite(player)
		elseif not modes[player] and Inventory.isActive(player) and not inMatch(player) then
			-- Left the range while activating.
			Inventory.deactivate(player)
		end
	end)
end

function updateModes(t: number)
	for _, player in Players:GetPlayers() do
		local mode = modes[player]
		if inMatch(player) then
			-- The match owns the inventory now (LootService activates it).
			leaveMode(player, false)
		elseif inRange(player) and alive(player) then
			if mode then
				mode.leftAt = nil
			elseif not Inventory.isActive(player) then
				enterMode(player)
			end
		elseif mode then
			if not alive(player) then
				leaveMode(player, true)
			else
				mode.leftAt = mode.leftAt or t
				if t - (mode.leftAt :: number) >= RangeConfig.Armory.LeaveGrace then
					leaveMode(player, true, true)
				end
			end
		end
	end
end

local function matchLive(): boolean
	local matchFolder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	local state = matchFolder and matchFolder:GetAttribute("State")
	return state == MatchShared.States.Dropping or state == MatchShared.States.Playing
end

local function visitorCount(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if inRange(player) and not inMatch(player) then
			count += 1
		end
	end
	return count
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
	if action == "RecoveryDrill" or action == "RestoreVitals" then
		local stateFolder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
		local character = player.Character
		if
			not stateFolder
			or stateFolder:GetAttribute("State") ~= MatchShared.States.Waiting
			or inMatch(player)
			or not modes[player]
			or not Inventory.isActive(player)
			or not inRange(player)
			or not character
			or not Combat.isAlive(character)
		then
			return RemoteGuard.reject(player, "Range.Action", "practice session required")
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or character:GetAttribute("DriftlineUsing") then
			return
		end
		local text
		if action == "RecoveryDrill" then
			humanoid.Health = math.min(humanoid.Health, math.max(1, humanoid.MaxHealth * 0.5))
			character:SetAttribute("Shield", 0)
			text = "Recovery drill  /  Use a medical or shield item"
		else
			Combat.heal(character, humanoid.MaxHealth)
			local _, capacity = Combat.getShield(character)
			Combat.addShield(character, capacity)
			text = "Health and equipped shield restored"
		end
		remotes.RangeEvent:FireClient(player, { kind = "Notice", text = text })
		return
	end
	if action == "ResetKit" then
		if inMatch(player) or not inRange(player) or not modes[player] then
			return RemoteGuard.reject(player, "Range.Action", "not in the range")
		end
		task.spawn(function()
			Inventory.activate(player, RangeConfig.Armory.StartKit)
			applyInfinite(player)
		end)
		return
	end
	if action == "InfiniteOn" or action == "InfiniteOff" then
		if inMatch(player) or not inRange(player) then
			return RemoteGuard.reject(player, "Range.Action", "not in the range")
		end
		infinitePref[player] = action == "InfiniteOn"
		applyInfinite(player)
		return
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

local PROMPTS = {
	Settings = { name = RangeNet.ConsolePromptName, action = "Range settings", object = "Range control" },
	Legend = { name = RangeNet.LegendPromptName, action = "Change legend", object = "Legend select" },
	Bench = { name = RangeNet.BenchPromptName, action = "Attachments", object = "Armory bench" },
}

local function attachPrompt(console: Instance)
	local spec = PROMPTS[console:GetAttribute("RangeConsole")]
	if not spec or console:FindFirstChild(spec.name, true) then
		return
	end
	local anchor = console:FindFirstChild("Body", true) or console:FindFirstChildWhichIsA("BasePart", true)
	if not anchor or not anchor:IsA("BasePart") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = spec.name
	prompt.ActionText = spec.action
	prompt.ObjectText = spec.object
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
		modes[player] = nil
		savedKit[player] = nil
		infinitePref[player] = nil
		leader:remove(player.UserId)
		limiters.Set:forget(player)
		limiters.Action:forget(player)
		publishLeader()
	end)

	for _, console in CollectionService:GetTagged(RangeService.ConsoleTag) do
		attachPrompt(console)
	end
	CollectionService:GetInstanceAddedSignal(RangeService.ConsoleTag):Connect(attachPrompt)

	local function watchCharacter(player: Player)
		player.CharacterRemoving:Connect(function()
			savedKit[player] = nil
			leaveMode(player, true) -- death or respawn: back to the plain lobby loadout
		end)
	end
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end
	Players.PlayerAdded:Connect(watchCharacter)

	Armory.start(visitorCount, matchLive)

	task.spawn(function()
		while true do
			presence()
			task.wait(RangeConfig.PresenceInterval)
		end
	end)
end

return RangeService
