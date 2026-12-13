--[[
	DownedService

	Knockdowns, revives, banners and respawns on top of the match loop. The rules
	are in docs/specs/01-downed-revive-respawn.md; the numbers in DownedConfig.

	  Standing --lethal damage, a squadmate stands--> Downed (crawls, bleeds out)
	  Downed   --held revive prompt for 5 s---------> Standing (20 health)
	  Downed   --bleedout / pool empty--------------> Dead (banner if the squad still stands)
	  Dead     --banner carried to a beacon----------> Standing again, dropped in a pod

	One writer: everything that changes who is standing runs on the server's main
	thread inside this module or MatchService, so a revive and a wipe in the same
	moment resolve in order. There are no remotes; prompts and attributes only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedMath = require(ReplicatedStorage.Shared.Downed.DownedMath)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)
local Combat = require(script.Parent.Parent.Gunplay.Combat)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local Banners = require(script.Parent.Banners)
local Beacons = require(script.Parent.Beacons)
local Holds = require(script.Parent.Holds)
local Pod = require(script.Parent.Pod)
local Dummies = require(script.Parent.Parent.Match.Dummies)
local TestMode = require(script.Parent.TestMode)

local CharacterAttributes = DownedShared.CharacterAttributes
local PlayerAttributes = DownedShared.PlayerAttributes
local MatchPlayerAttributes = MatchShared.PlayerAttributes
local States = MatchShared.States

local TICK = 0.1

local DownedService = {}
DownedService.__index = DownedService

type State = {
	prompt: ProximityPrompt?,
	reviver: any?, -- Roster.Combatant currently reviving
	reviveStart: number,
}

function DownedService.new(match)
	local self = setmetatable({}, DownedService)
	self.match = match
	self.states = {} :: { [any]: State }
	self.banners = Banners.new(self)
	self.beacons = Beacons.new(self)
	self._started = false
	self._accumulator = 0
	-- Spec 02 (loot) fills the death box; the default does nothing.
	self.onDeathBox = function(_combatant, _position) end
	return self
end

-- ─── Small helpers ─────────────────────────────────────────────────────────

function DownedService:isLive(): boolean
	local state = self.match.state
	return self.match.roster ~= nil and (state == States.Playing or state == States.Dropping)
end

function DownedService:feed(text: string)
	self.match:_feed(text)
end

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- True when the combatant's body is within range (+ slack) of the position.
function DownedService:inRange(combatant, position: Vector3, range: number): boolean
	local root = rootOf(combatant.model)
	if not root then
		return false
	end
	return (root.Position - position).Magnitude <= range + DownedConfig.Revive.RangeSlack
end

function DownedService:onBusy(player: Player, busy: boolean)
	local character = player.Character
	if character then
		character:SetAttribute(CharacterAttributes.Reviving, busy)
	end
end

function DownedService.isDowned(character: Instance?): boolean
	return character ~= nil and character:GetAttribute(CharacterAttributes.Downed) == true
end

local function bleedoutFor(knocks: number): number
	local override = Workspace:GetAttribute(DownedConfig.Debug.BleedoutAttribute)
	if type(override) == "number" and override > 0 and game:GetService("RunService"):IsStudio() then
		return override
	end
	return DownedMath.bleedoutSeconds(DownedConfig.BleedoutSeconds, knocks)
end

-- ─── Start ──────────────────────────────────────────────────────────────────

function DownedService:start()
	if self._started then
		return
	end
	self._started = true
	Combat.setLethalInterceptor(function(character, info)
		return self:_shouldDown(character, info)
	end)
	Combat.Downed:Connect(function(character, attacker, weaponId, info)
		self:_onDowned(character, attacker, weaponId, info)
	end)
	RunService.Heartbeat:Connect(function(dt)
		self._accumulator += dt
		if self._accumulator >= TICK then
			local elapsed = self._accumulator
			self._accumulator = 0
			self:_tick(elapsed)
		end
	end)
	TestMode.start(self)
end

-- Called at the start of each match and when it ends.
function DownedService:reset()
	TestMode.reset()
	for combatant in self.states do
		self:_clearDowned(combatant)
	end
	self.states = {}
	self.banners:clear()
	self.beacons:clear()
	for _, player in Players:GetPlayers() do
		player:SetAttribute(PlayerAttributes.DownCount, 0)
		player:SetAttribute(PlayerAttributes.DeadRecoverable, false)
		player:SetAttribute(PlayerAttributes.AwaitingRespawn, false)
		player:SetAttribute(PlayerAttributes.Respawns, 0)
		player:SetAttribute(PlayerAttributes.Knocks, 0)
		player:SetAttribute(PlayerAttributes.Revives, 0)
	end
end

function DownedService:onMatchStart()
	self:reset()
	if DownedConfig.Banner.Enabled then
		self.beacons:build()
	end
end

-- ─── Going down ─────────────────────────────────────────────────────────────

function DownedService:_shouldDown(character: Model, info): boolean
	if info and info.source == "TestKill" then
		return false
	end
	if not self:isLive() then
		return false
	end
	local roster = self.match.roster
	local combatant = roster:getByModel(character)
	if not combatant or not combatant.alive or combatant.downed then
		return false
	end
	return roster:standingCount(combatant.squad, combatant) >= 1
end

function DownedService:_onDowned(character: Model, attacker: Player?, _weaponId: string?, _info: any?)
	local roster = self.match.roster
	local combatant = roster and roster:getByModel(character)
	if not combatant then
		return
	end
	roster:setDowned(combatant, true)
	local now = Workspace:GetServerTimeNow()
	local duration = bleedoutFor(combatant.knocks)
	character:SetAttribute(CharacterAttributes.Downed, true)
	character:SetAttribute(CharacterAttributes.DownStartedAt, now)
	character:SetAttribute(CharacterAttributes.DownDuration, duration)
	character:SetAttribute(CharacterAttributes.DownEndsAt, now + duration)
	character:SetAttribute(CharacterAttributes.ReviveProgress, 0)
	character:SetAttribute(CharacterAttributes.Reviving, false)
	if combatant.player then
		combatant.player:SetAttribute(PlayerAttributes.DownCount, combatant.knocks)
		self.match:_banner(combatant.player, "You are down", "downed")
	end
	self.states[combatant] = { prompt = nil, reviver = nil, reviveStart = 0 }
	self:_createRevivePrompt(combatant)
	-- A downed carrier leaves the banners on the ground.
	if DownedConfig.Banner.DropOnCarrierDown then
		local root = rootOf(character)
		self.banners:dropCarried(combatant, if root then root.Position else nil)
	end

	local attackerCombatant = attacker and roster:get(attacker)
	if attacker and attackerCombatant and attacker ~= combatant.player then
		attacker:SetAttribute(
			PlayerAttributes.Knocks,
			(attacker:GetAttribute(PlayerAttributes.Knocks) or 0) + 1
		)
	end
	-- Structured kill-feed line (killer, weapon, headshot) from the server's own
	-- damage record; replaces the old "<A> knocked <B>" text line.
	self.match:_killFeed(combatant, true, false)
	-- Squadmates are told by the HUD (reads DriftlineDowned); nothing more to send.
end

-- Clears downed attributes and the prompt, ends any revive in progress.
function DownedService:_clearDowned(combatant)
	local state = self.states[combatant]
	if state then
		if state.prompt then
			state.prompt:Destroy()
		end
		self:_cancelRevive(combatant, true)
		self.states[combatant] = nil
	end
	local character = combatant.model
	if character and character.Parent then
		character:SetAttribute(CharacterAttributes.Downed, false)
		character:SetAttribute(CharacterAttributes.ReviveProgress, 0)
		character:SetAttribute(CharacterAttributes.DownEndsAt, 0)
	end
	combatant.downed = false
end

-- ─── Revive ────────────────────────────────────────────────────────────────

function DownedService:_createRevivePrompt(combatant)
	local root = rootOf(combatant.model)
	local state = self.states[combatant]
	if not root or not state then
		return
	end
	local config = DownedConfig.Revive
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = DownedShared.RevivePromptName
	prompt.ActionText = "Revive"
	prompt.ObjectText = combatant.name
	prompt.HoldDuration = config.HoldSeconds
	prompt.MaxActivationDistance = config.Range
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.ClickablePrompt = true
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("DriftlineSquadId", combatant.squad.id)
	prompt.Parent = root
	state.prompt = prompt

	Holds.bind(prompt, {
		began = function(player)
			self:_beginRevive(combatant, player)
		end,
		ended = function(player)
			local reviver = self.match.roster and self.match.roster:get(player)
			local current = self.states[combatant]
			if reviver and current and current.reviver == reviver then
				self:_cancelRevive(combatant, false)
			end
		end,
		triggered = function(player, heldFor)
			self:_completeRevive(combatant, player, heldFor)
		end,
	})
end

-- Why this player may not revive the target, or nil if they may.
function DownedService:_reviveBlock(target, reviver): string?
	if not self:isLive() then
		return "match not running"
	end
	if not target.alive or not target.downed or not self.states[target] then
		return "target is not downed"
	end
	if not reviver or not reviver.alive or reviver.downed or reviver == target then
		return "reviver cannot act"
	end
	if reviver.squad ~= target.squad then
		return "not on the same squad"
	end
	local character = reviver.model
	if not character or not Combat.isAlive(character) or MovementHandoff.isSuspended(character) then
		return "reviver cannot act"
	end
	local root = rootOf(target.model)
	if not root or not self:inRange(reviver, root.Position, DownedConfig.Revive.Range) then
		return "out of range"
	end
	return nil
end

function DownedService:_beginRevive(target, player: Player)
	local roster = self.match.roster
	local reviver = roster and roster:get(player)
	local state = self.states[target]
	if not reviver or not state or state.reviver then
		return -- only the first reviver counts
	end
	if self:_reviveBlock(target, reviver) then
		return
	end
	for _, other in self.states do
		if other.reviver == reviver then
			return -- one revive at a time
		end
	end
	state.reviver = reviver
	state.reviveStart = os.clock()
	if reviver.model then
		reviver.model:SetAttribute(CharacterAttributes.Reviving, true)
	end
	if target.model then
		target.model:SetAttribute(CharacterAttributes.ReviveProgress, 0)
	end
end

function DownedService:_cancelRevive(target, silent: boolean)
	local state = self.states[target]
	if not state or not state.reviver then
		return
	end
	local reviver = state.reviver
	state.reviver = nil
	if reviver.model and reviver.model.Parent then
		reviver.model:SetAttribute(CharacterAttributes.Reviving, false)
	end
	if target.model and target.model.Parent and not silent then
		target.model:SetAttribute(CharacterAttributes.ReviveProgress, 0)
	end
end

function DownedService:_completeRevive(target, player: Player, heldFor: number)
	local roster = self.match.roster
	local reviver = roster and roster:get(player)
	local state = self.states[target]
	if not reviver or not state then
		return
	end
	if state.reviver ~= reviver then
		RemoteGuard.reject(player, "DownedRevive", "completed without holding")
		return
	end
	local block = self:_reviveBlock(target, reviver)
	if block then
		self:_cancelRevive(target, false)
		RemoteGuard.reject(player, "DownedRevive", block)
		return
	end
	if
		not DownedMath.holdComplete(
			0,
			heldFor,
			DownedConfig.Revive.HoldSeconds,
			DownedConfig.Revive.EarlyTolerance
		)
	then
		RemoteGuard.reject(player, "DownedRevive", "completed too early")
		self:_cancelRevive(target, false)
		return
	end
	self:standUp(target, DownedConfig.Revive.HealthAfter)
	player:SetAttribute(PlayerAttributes.Revives, (player:GetAttribute(PlayerAttributes.Revives) or 0) + 1)
	self:feed(reviver.name .. " revived " .. target.name)
end

-- Brings a downed combatant back on their feet with the given health.
function DownedService:standUp(combatant, health: number)
	if not combatant.alive or not combatant.downed then
		return false
	end
	local character = combatant.model
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	self:_clearDowned(combatant)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(health, humanoid.MaxHealth)
	end
	return true
end

-- ─── Death and wipe ─────────────────────────────────────────────────────────

-- Kills a downed (or any) combatant through the normal damage path.
function DownedService:kill(combatant, source: string)
	local character = combatant.model
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	local result = Combat.applyDamage(character, 100000, { source = source, bypassShield = true })
	if not result and humanoid.Health > 0 then
		humanoid.Health = 0
	end
end

--[[
	Called by MatchService when a combatant's Humanoid dies. Returns true when the
	combatant stays in the match as "dead but recoverable" (a banner was dropped);
	false when they are out for good (squad wiped, no banners, or none left to respawn).
]]
function DownedService:onDied(combatant): boolean
	local position = rootOf(combatant.model)
	position = if position then position.Position else nil
	self:_clearDowned(combatant)
	if not self:isLive() or not DownedConfig.Banner.Enabled then
		return false
	end
	local roster = self.match.roster
	if roster:standingCount(combatant.squad, combatant) < 1 then
		return false
	end
	if not DownedMath.canRespawn(combatant.respawns, DownedConfig.MaxRespawnsPerPlayer) then
		return false
	end
	roster:markRecoverable(combatant)
	self.banners:dropCarried(combatant, position)
	local player = combatant.player
	if player then
		player:SetAttribute(MatchPlayerAttributes.MatchAlive, false)
		player:SetAttribute(PlayerAttributes.DeadRecoverable, true)
		player:SetAttribute(PlayerAttributes.AwaitingRespawn, true)
	end
	local banner = self.banners:create(combatant, position or Vector3.zero)
	self.onDeathBox(combatant, position)
	self:feed(combatant.name .. " is out, banner dropped")
	if player then
		self.match:_banner(
			player,
			string.format("Your squad has %d s to bring you back", DownedConfig.Banner.WindowSeconds),
			"downed"
		)
	end
	return banner ~= nil
end

-- A combatant leaves the game: their banners go on the ground, their downed state ends.
function DownedService:onLeft(combatant)
	local root = rootOf(combatant.model)
	self.banners:dropCarried(combatant, if root then root.Position else nil)
	self:_clearDowned(combatant)
	self.banners:destroyOwnedBy(combatant)
end

-- A downed squadmate dies because nobody on the squad is standing any more.
function DownedService:killForWipe(combatant)
	self:_clearDowned(combatant)
	local humanoid = combatant.model and combatant.model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = 0
	end
end

-- A recoverable member is out for good (banner expired, left, squad wiped).
function DownedService:finalizeRecoverable(combatant)
	local roster = self.match.roster
	if not roster or not roster:finalizeRecoverable(combatant) then
		return false
	end
	self.banners:destroyOwnedBy(combatant)
	local player = combatant.player
	if player then
		player:SetAttribute(PlayerAttributes.DeadRecoverable, false)
		player:SetAttribute(PlayerAttributes.AwaitingRespawn, false)
		player:SetAttribute(PlayerAttributes.BannerEndsAt, 0)
	end
	return true
end

-- Squad is out: banners go, recoverable members are out for good.
function DownedService:onSquadOut(squad)
	self.banners:destroySquad(squad.id)
	for _, member in squad.members do
		if member.recoverable then
			self:finalizeRecoverable(member)
			self.match:_markOut(member)
		end
	end
end

-- ─── Respawn ────────────────────────────────────────────────────────────────

function DownedService:respawn(combatant, beaconPosition: Vector3): boolean
	local roster = self.match.roster
	if not roster or not self:isLive() or not roster:revive(combatant) then
		return false
	end
	local player = combatant.player
	combatant.respawning = true
	local character: Model?
	if player then
		pcall(function()
			player:LoadCharacter()
		end)
		character = player.Character
		local deadline = os.clock() + 5
		-- GunplayServer registers the new character (shield, hitboxes) when it is added.
		while
			player.Parent == Players
			and (not character or not character:GetAttribute("MaxShield") or not rootOf(character))
			and os.clock() < deadline
		do
			task.wait(0.1)
			character = player.Character
		end
		combatant.model = character
		player:SetAttribute(MatchPlayerAttributes.MatchAlive, true)
		player:SetAttribute(PlayerAttributes.DeadRecoverable, false)
		player:SetAttribute(PlayerAttributes.AwaitingRespawn, false)
		player:SetAttribute(PlayerAttributes.BannerEndsAt, 0)
		player:SetAttribute(PlayerAttributes.Respawns, combatant.respawns)
	else
		character = combatant.model -- dummies are reset in place with a fresh Humanoid
		if character then
			Dummies.freshHumanoid(character)
			Combat.setupCharacter(character, 0)
		end
	end
	combatant.respawning = false
	if not character or not rootOf(character) then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.MaxHealth = math.max(humanoid.MaxHealth, DownedConfig.RespawnHealth)
		humanoid.Health = DownedConfig.RespawnHealth
	end
	self.match:_watchCombatant(combatant)
	self.match:_updateCounts()
	self:feed(combatant.name .. " was respawned")
	Pod.drop(character, beaconPosition, combatant.player == nil)
	return true
end

-- ─── Tick ───────────────────────────────────────────────────────────────────

function DownedService:_tick(elapsed: number)
	if not self.match.roster then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for combatant, state in self.states do
		local character = combatant.model
		if not character or not character.Parent or not combatant.alive then
			self.states[combatant] = nil
			continue
		end
		local reviver = state.reviver
		if reviver then
			local block = self:_reviveBlock(combatant, reviver)
			if block then
				self:_cancelRevive(combatant, false)
			else
				-- Bleedout is paused while someone revives.
				local endsAt = character:GetAttribute(CharacterAttributes.DownEndsAt)
				if type(endsAt) == "number" then
					character:SetAttribute(
						CharacterAttributes.DownEndsAt,
						DownedMath.extendEnd(endsAt, elapsed)
					)
				end
				local progress =
					DownedMath.holdProgress(state.reviveStart, os.clock(), DownedConfig.Revive.HoldSeconds)
				character:SetAttribute(CharacterAttributes.ReviveProgress, progress)
			end
		else
			local endsAt = character:GetAttribute(CharacterAttributes.DownEndsAt)
			if type(endsAt) == "number" and DownedMath.remaining(endsAt, now) <= 0 then
				self:kill(combatant, "Bleedout")
			end
		end
	end
	for _, owner in self.banners:tick(now) do
		self.match:expireRecoverable(owner)
	end
	TestMode.tick(self)
end

return DownedService
