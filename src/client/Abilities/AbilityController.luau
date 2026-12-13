--[[
	AbilityController (client)

	Turns key presses into predicted ability casts:
	  1. Check locally with the same AbilityState maths the server uses
	     (charges, ultimate meter, not mid-cast, alive, not mantling).
	  2. Run the client kit right away (dash, ghost copy, wind-up ring), so the
	     ability feels instant even with ping.
	  3. Send the request. The HUD shows the charge as spent while we wait.
	  4. Server says yes: the replicated attributes take over (matched through
	     the Uses counter). Server says no: undo the visuals and show why.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared.Abilities
local AbilityConfig = require(Shared.AbilityConfig)
local AbilityRemotes = require(Shared.AbilityRemotes)
local AbilityState = require(Shared.AbilityState)
local Classes = require(Shared.Classes)
local Legends = require(Shared.Legends)
local Targets = require(Shared.Targets)
local MovementLink = require(ReplicatedStorage.Shared.MovementLink)
local AudioEvents = require(ReplicatedStorage.Shared.Audio.AudioEvents)

local AbilityEffects = require(script.Parent.AbilityEffects)
local AbilityHud = require(script.Parent.AbilityHud)
local AbilityInput = require(script.Parent.AbilityInput)
local LegendSelect = require(script.Parent.LegendSelect)

local Attr = AbilityConfig.Attr

type Pending = {
	id: number,
	slot: string,
	expectedUses: number,
	castAt: number,
	sentAt: number,
	accepted: boolean,
	rollback: (() -> ())?,
}

local USES_ATTR = { Tactical = Attr.TacUses, Ultimate = Attr.UltUses }

local AbilityController = {}
AbilityController.__index = AbilityController

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

function AbilityController.new(player: Player)
	local self = setmetatable({}, AbilityController)
	self._player = player
	self._pending = {} :: { Pending }
	self._nextRequestId = 0
	self._localCastUntil = 0
	self._kits = {} :: { [string]: any }
	return self
end

function AbilityController:start()
	for _, module in script.Parent.Kits:GetChildren() do
		if module:IsA("ModuleScript") then
			self._kits[module.Name] = require(module) :: any
		end
	end

	self._remotes = AbilityRemotes.get()
	self._effects = AbilityEffects.new(self._player)
	self._effects:start()
	self._hud = AbilityHud.new(self._player)
	self._menu = LegendSelect.new(self._player)
	self._input = AbilityInput.new({
		onTactical = function()
			self:tryCast("Tactical")
		end,
		onUltimate = function()
			self:tryCast("Ultimate")
		end,
		onPickup = function()
			self:tryPickup()
		end,
		onMenu = function()
			self._menu:toggle()
		end,
	})

	self._remotes.Result.OnClientEvent:Connect(function(requestId, ok, reason)
		self:_onResult(requestId, ok, reason)
	end)
	-- New legend: predictions for the old one no longer mean anything.
	self._player:GetAttributeChangedSignal(Attr.Legend):Connect(function()
		for _, entry in self._pending do
			if entry.rollback then
				entry.rollback()
			end
		end
		table.clear(self._pending)
		self._localCastUntil = 0
	end)

	RunService.RenderStepped:Connect(function()
		self:_prunePending()
		self._hud:update(self:_view())
	end)
end

-- ── State (attributes + predictions) ────────────────────────────────────────

function AbilityController:_legend()
	return Legends.get(self._player:GetAttribute(Attr.Legend))
end

-- Is this prediction already reflected in the replicated attributes?
function AbilityController:_reflected(entry: Pending): boolean
	local uses = self._player:GetAttribute(USES_ATTR[entry.slot]) or 0
	return uses >= entry.expectedUses
end

-- Tactical charges and next-charge time, with not-yet-confirmed casts applied.
function AbilityController:_tactical(legend, now: number): (number, number)
	local def = legend.tactical
	local maxCharges = def.charges or 1
	local cooldown = def.cooldown or 0
	local charges = self._player:GetAttribute(Attr.TacCharges) or maxCharges
	local nextAt = self._player:GetAttribute(Attr.TacNextAt) or 0
	for _, entry in self._pending do
		if entry.slot == "Tactical" and not self:_reflected(entry) then
			local c, n =
				AbilityState.consume(charges, nextAt, maxCharges, cooldown, entry.castAt, def.cooldownDelay)
			if c then
				charges, nextAt = c, n :: number
			end
		end
	end
	return AbilityState.chargesAt(charges, nextAt, maxCharges, cooldown, now)
end

function AbilityController:_ultimate(legend, now: number): number
	for _, entry in self._pending do
		if entry.slot == "Ultimate" and not self:_reflected(entry) then
			return AbilityState.ultAt(0, entry.castAt, legend.ultimate.chargeTime or 1, now)
		end
	end
	local base = self._player:GetAttribute(Attr.UltBase) or 0
	local stamp = self._player:GetAttribute(Attr.UltStamp) or now
	return AbilityState.ultAt(base, stamp, legend.ultimate.chargeTime or 1, now)
end

function AbilityController:_prunePending()
	local clock = os.clock()
	for index = #self._pending, 1, -1 do
		local entry = self._pending[index]
		if entry.accepted and self:_reflected(entry) then
			table.remove(self._pending, index)
		elseif clock - entry.sentAt > AbilityConfig.PredictionTimeout then
			-- No answer in time: assume it was lost.
			if not entry.accepted and entry.rollback then
				entry.rollback()
			end
			table.remove(self._pending, index)
		end
	end
end

-- ── Casting ─────────────────────────────────────────────────────────────────

function AbilityController:_character(): (Model?, Humanoid?, BasePart?)
	local character = self._player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function worldParams(): RaycastParams
	local exclude = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	for _, model in CollectionService:GetTagged(AbilityConfig.Tags.Target) do
		table.insert(exclude, model)
	end
	for _, model in CollectionService:GetTagged(AbilityConfig.Tags.Deployable) do
		table.insert(exclude, model)
	end
	local effects = workspace:FindFirstChild("AbilityEffects")
	if effects then
		table.insert(exclude, effects)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

function AbilityController:tryCast(slot: string)
	if self._menu:isOpen() then
		return
	end
	local legend = self:_legend()
	if not legend then
		return
	end
	local def = Legends.ability(legend, slot)
	local kit = def and self._kits[def.id]
	local character, humanoid, root = self:_character()
	local camera = workspace.CurrentCamera
	if not def or not character or not humanoid or not root or not camera then
		return
	end

	local now = serverNow()
	if now < self._localCastUntil then
		self._hud:toast("Busy")
		return
	end
	if MovementLink.getState() == "Mantle" then
		self._hud:toast("Can't while climbing")
		return
	end
	if slot == "Tactical" then
		local charges = self:_tactical(legend, now)
		if charges < 1 then
			self._hud:toast(def.name .. " is recharging")
			return
		end
	elseif self:_ultimate(legend, now) < 0.999 then
		self._hud:toast(def.name .. " is not ready")
		return
	end

	local aimDirection = camera.CFrame.LookVector
	local moveDirection = self._input:getMoveDirection(camera)
	if moveDirection.Magnitude < 0.1 then
		local flat = Vector3.new(aimDirection.X, 0, aimDirection.Z)
		moveDirection = if flat.Magnitude > 1e-3 then flat.Unit else root.CFrame.LookVector
	else
		moveDirection = moveDirection.Unit
	end
	local ctx = {
		player = self._player,
		character = character,
		humanoid = humanoid,
		root = root,
		feet = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0),
		legend = legend,
		def = def,
		params = def.params,
		aimOrigin = camera.CFrame.Position,
		aimDirection = aimDirection,
		moveDirection = moveDirection,
		worldParams = worldParams(),
		effects = self._effects,
		data = {},
	}
	if kit and kit.precheck then
		local ok, reason = kit.precheck(ctx)
		if not ok then
			self._hud:toast(reason or "Can't use that here")
			return
		end
	end

	-- Expected Uses count once the server accepts this one.
	local uses = self._player:GetAttribute(USES_ATTR[slot]) or 0
	for _, entry in self._pending do
		if entry.slot == slot and not self:_reflected(entry) then
			uses = math.max(uses, entry.expectedUses)
		end
	end

	local rollback = nil
	if kit and kit.cast then
		local ok, result = pcall(kit.cast, ctx)
		if ok then
			rollback = result
		else
			warn(string.format("[Driftline] client %s failed: %s", def.id, tostring(result)))
		end
	end

	AudioEvents.emit("AbilityCast", { slot = slot, abilityId = def.id, legendId = legend.id })

	self._nextRequestId += 1
	local entry: Pending = {
		id = self._nextRequestId,
		slot = slot,
		expectedUses = uses + 1,
		castAt = now,
		sentAt = os.clock(),
		accepted = false,
		rollback = rollback,
	}
	table.insert(self._pending, entry)
	self._localCastUntil = now + (def.castTime or 0)
	self._remotes.Request:FireServer(slot, entry.id, {
		origin = ctx.aimOrigin,
		direction = aimDirection,
		move = moveDirection,
	})
end

-- Controller perk: pick up your own deployable that you're aiming at.
function AbilityController:tryPickup()
	if self._menu:isOpen() then
		return
	end
	local legend = self:_legend()
	local _, _, root = self:_character()
	local camera = workspace.CurrentCamera
	if not legend or not root or not camera or legend.class ~= "Controller" then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { self._player.Character :: Model }
	local range = legend.tactical.params.pickupRange or 250
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * range, params)
	local model = hit and hit.Instance:FindFirstAncestorWhichIsA("Model")
	if not model or model:GetAttribute(Attr.OwnerUserId) ~= self._player.UserId then
		self._hud:toast("Aim at one of your " .. legend.tactical.name .. "s")
		return
	end
	self._nextRequestId += 1
	self._remotes.Request:FireServer("Pickup", self._nextRequestId, {
		origin = camera.CFrame.Position,
		direction = camera.CFrame.LookVector,
	})
end

function AbilityController:_onResult(requestId: any, ok: any, reason: any)
	for index, entry in self._pending do
		if entry.id == requestId then
			if ok then
				entry.accepted = true
			else
				if entry.rollback then
					entry.rollback()
				end
				table.remove(self._pending, index)
				self._localCastUntil = 0
				self._hud:toast(if type(reason) == "string" then reason else "Refused")
			end
			return
		end
	end
	-- Pickup answers (not predicted).
	if not ok and type(reason) == "string" then
		self._hud:toast(reason)
	end
end

-- ── HUD view ────────────────────────────────────────────────────────────────

-- Lumen's Lateral Line: screen angles of fast-moving enemies nearby.
function AbilityController:_passiveMarks(legend, root: BasePart): { number }
	local marks = {}
	if legend.passive.id ~= "LateralLine" then
		return marks
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return marks
	end
	local p = legend.passive.params
	local squad = Targets.squadOfPlayer(self._player)
	for _, model in Targets.enemiesInRadius(squad, root.Position, p.radius) do
		local enemyRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if enemyRoot then
			local v = enemyRoot.AssemblyLinearVelocity
			if Vector3.new(v.X, 0, v.Z).Magnitude >= p.minSpeed then
				local offset = camera.CFrame:PointToObjectSpace(enemyRoot.Position)
				table.insert(marks, math.atan2(offset.X, -offset.Z))
			end
		end
	end
	return marks
end

function AbilityController:_view(): AbilityHud.View?
	local legend = self:_legend()
	if not legend then
		return nil
	end
	local now = serverNow()
	local class = Classes[legend.class]
	local charges, nextAt = self:_tactical(legend, now)
	local _, _, root = self:_character()
	return {
		legendName = legend.displayName,
		className = class.displayName,
		classColor = legend.color,
		passiveName = legend.passive.name,
		passiveId = legend.passive.id,
		tacticalName = legend.tactical.name,
		tacticalId = legend.tactical.id,
		tacticalCharges = charges,
		tacticalMaxCharges = legend.tactical.charges or 1,
		tacticalTimeLeft = AbilityState.timeToNextCharge(nextAt, now),
		tacticalCooldown = legend.tactical.cooldown or 1,
		ultimateName = legend.ultimate.name,
		ultimateId = legend.ultimate.id,
		ultimateCharge = self:_ultimate(legend, now),
		casting = now < self._localCastUntil,
		marks = if root then self:_passiveMarks(legend, root) else {},
	}
end

return AbilityController
