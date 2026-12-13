--[[
	AbilityService

	The server side of legends and abilities. The server is the authority:
	it owns every legend's charges and ultimate meter (as Player attributes,
	which replicate to all clients for free), checks every cast request, spends
	the charge and runs the real effect. Clients predict a cast the instant the
	key is pressed and roll back if the server says no.

	Cast request flow:
	  1. Client sends Request(slot, requestId, { origin, direction, move }).
	  2. Server checks: rate limit, alive, legend, not mid-cast, a charge ready
	     (with a small time tolerance), sane aim, then the kit's own validate().
	  3. Server spends the charge, bumps the Uses counter, replies Result(ok).
	  4. After the ability's castTime the kit's cast() runs. If you die or switch
	     legend during the wind-up the cast is cancelled and the charge refunded.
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

local Deployables = require(script.Parent.Deployables)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local MovementMonitor = require(script.Parent.Parent.Security.MovementMonitor)
local SecurityConfig = require(script.Parent.Parent.Security.SecurityConfig)

local Attr = AbilityConfig.Attr
local TOLERANCE = AbilityConfig.ServerTimeTolerance
local PASSIVE_TICK = 0.1

local AbilityService = {}

local kits: { [string]: any } = {}
local requestBudget: { [Player]: { tokens: number, last: number } } = {}
local debugLimiter = RemoteGuard.newLimiter(
	SecurityConfig.RateLimits.AbilityDebug.rate,
	SecurityConfig.RateLimits.AbilityDebug.burst
)
local VALID_SLOTS = { Tactical = true, Ultimate = true, Pickup = true }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function cheatsAllowed(): boolean
	-- Workspace attribute DriftlineDisableCheats = true makes Studio behave like a
	-- live server, so the production checks can be tested in Studio.
	if workspace:GetAttribute("DriftlineDisableCheats") == true then
		return false
	end
	return RunService:IsStudio() or AbilityConfig.AllowDebugCheatsOutsideStudio
end

local function isFiniteVector(v: any): boolean
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function aliveCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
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

-- Raycast params for placing/throwing things: the world only, not people or deployables.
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
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

-- Simple token bucket so a client can't flood the server with requests.
local function allowRequest(player: Player): boolean
	local t = os.clock()
	local budget = requestBudget[player]
	if not budget then
		budget = { tokens = AbilityConfig.MaxRequestsPerSecond, last = t }
		requestBudget[player] = budget
	end
	budget.tokens = math.min(
		AbilityConfig.MaxRequestsPerSecond,
		budget.tokens + (t - budget.last) * AbilityConfig.MaxRequestsPerSecond
	)
	budget.last = t
	if budget.tokens < 1 then
		return false
	end
	budget.tokens -= 1
	return true
end

-- ── Passives ────────────────────────────────────────────────────────────────

-- Passives that change the character itself (applied on spawn and on legend change).
local function applyCharacterPassive(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local legend = Legends.get(player:GetAttribute(Attr.Legend))
	local isBallast = legend ~= nil and legend.passive.id == "Ballast"
	character:SetAttribute("Fortified", if isBallast then true else nil)
	character:SetAttribute(
		Attr.DamageTakenMultiplier,
		if isBallast and legend then legend.passive.params.damageTakenMultiplier else nil
	)
	if isBallast then
		-- Fortified: clear any slow already on you.
		character:SetAttribute(Attr.SlowUntil, nil)
		character:SetAttribute(Attr.SlowMultiplier, nil)
	end
end

-- Passives that tick over time.
local function tickPassives(dt: number)
	for _, player in Players:GetPlayers() do
		local legend = Legends.get(player:GetAttribute(Attr.Legend))
		if legend and legend.passive.id == "Slipstream" then
			local _, _, root = aliveCharacter(player)
			local nextAt = player:GetAttribute(Attr.TacNextAt)
			if root and type(nextAt) == "number" and nextAt > 0 then
				-- Use the speed the server measured from positions: the owning
				-- client reports AssemblyLinearVelocity and could fake it. Fall
				-- back to the reported velocity only while the monitor has no
				-- fresh sample (just spawned or teleported).
				local speed = MovementMonitor.observedSpeed(player)
				if speed == nil then
					local v = root.AssemblyLinearVelocity
					speed = Vector3.new(v.X, 0, v.Z).Magnitude
				end
				local params = legend.passive.params
				if speed > params.speedThreshold then
					-- Pull the next charge closer: recharging at `rechargeRate` x speed.
					player:SetAttribute(Attr.TacNextAt, nextAt - (params.rechargeRate - 1) * dt)
				end
			end
		end
	end
end

-- ── Legend state ────────────────────────────────────────────────────────────

function AbilityService.setLegend(player: Player, legendId: string): boolean
	local legend = Legends.get(legendId)
	if not legend then
		return false
	end
	for _, model in Deployables.getOwned(player) do
		Deployables.remove(model, "LegendChanged")
	end
	local t = now()
	player:SetAttribute(Attr.Legend, legend.id)
	player:SetAttribute(Attr.TacCharges, legend.tactical.charges or 1)
	player:SetAttribute(Attr.TacNextAt, 0)
	player:SetAttribute(Attr.UltBase, AbilityConfig.StartingUltCharge)
	player:SetAttribute(Attr.UltStamp, t)
	player:SetAttribute(Attr.CastUntil, 0)
	-- Uses counters are never reset: clients match predictions against them.
	if player:GetAttribute(Attr.TacUses) == nil then
		player:SetAttribute(Attr.TacUses, 0)
	end
	if player:GetAttribute(Attr.UltUses) == nil then
		player:SetAttribute(Attr.UltUses, 0)
	end
	applyCharacterPassive(player)
	return true
end

local function readTactical(player: Player, legend): (number, number, number, number)
	local def = legend.tactical
	local maxCharges = def.charges or 1
	local charges = player:GetAttribute(Attr.TacCharges) or maxCharges
	local nextAt = player:GetAttribute(Attr.TacNextAt) or 0
	return charges, nextAt, maxCharges, def.cooldown or 0
end

local function readUlt(player: Player, legend, t: number): number
	local base = player:GetAttribute(Attr.UltBase) or 0
	local stamp = player:GetAttribute(Attr.UltStamp) or t
	return AbilityState.ultAt(base, stamp, legend.ultimate.chargeTime or 1, t)
end

local function setUlt(player: Player, value: number, t: number)
	player:SetAttribute(Attr.UltBase, math.clamp(value, 0, 1))
	player:SetAttribute(Attr.UltStamp, t)
end

local function refundTactical(player: Player, legend)
	local charges, nextAt, maxCharges, cooldown = readTactical(player, legend)
	local c, n = AbilityState.refund(charges, nextAt, maxCharges, cooldown, now())
	player:SetAttribute(Attr.TacCharges, c)
	player:SetAttribute(Attr.TacNextAt, n)
end

-- ── Requests ────────────────────────────────────────────────────────────────

local function handlePickup(player: Player, legend, payload): (boolean, string?)
	if legend.class ~= "Controller" then
		return false, "Only Controllers can pick up from range"
	end
	local _, _, root = aliveCharacter(player)
	if not root then
		return false, "Dead"
	end
	local origin, direction = payload.origin, payload.direction
	if not isFiniteVector(origin) or not isFiniteVector(direction) or direction.Magnitude < 0.5 then
		return false, "Bad aim"
	end
	if (origin - root.Position).Magnitude > AbilityConfig.MaxAimOriginOffset then
		return false, "Bad aim"
	end
	local range = legend.tactical.params.pickupRange or 250
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model }
	local hit = workspace:Raycast(origin, direction.Unit * range, params)
	local model = hit and Deployables.fromPart(hit.Instance)
	if not model or Deployables.ownerOf(model) ~= player then
		return false, "Nothing of yours to pick up"
	end
	if model:GetAttribute(Attr.DeployableKind) ~= legend.tactical.id then
		return false, "Can't pick that up"
	end
	Deployables.remove(model, "PickedUp")
	refundTactical(player, legend)
	return true
end

local function onRequest(player: Player, slot: any, requestId: any, payload: any)
	if not RemoteGuard.isFiniteNumber(requestId) or not RemoteGuard.isOneOf(slot, VALID_SLOTS) then
		RemoteGuard.reject(player, "Ability.Request", "malformed request")
		return
	end
	if type(payload) ~= "table" then
		RemoteGuard.reject(player, "Ability.Request", "malformed payload")
		return
	end
	local remotes = AbilityRemotes.get()
	local function reply(ok: boolean, reason: string?)
		remotes.Result:FireClient(player, requestId, ok, reason)
	end
	if not allowRequest(player) then
		RemoteGuard.reject(player, "Ability.Request", "rate limit")
		reply(false, "Too fast")
		return
	end
	local legend = Legends.get(player:GetAttribute(Attr.Legend))
	if not legend then
		reply(false, "No legend")
		return
	end
	if slot == "Pickup" then
		reply(handlePickup(player, legend, payload))
		return
	end
	local def = Legends.ability(legend, slot)
	if not def then
		reply(false, "Unknown ability")
		return
	end
	local kit = kits[def.id]
	if not kit then
		reply(false, "Ability not built yet")
		return
	end
	local character, humanoid, root = aliveCharacter(player)
	if not character or not humanoid or not root then
		reply(false, "Dead")
		return
	end
	if
		character:GetAttribute("DriftlineDowned") == true
		or character:GetAttribute("DriftlineReviving") == true
	then
		reply(false, "Can't do that now")
		return
	end

	-- Aim sanity: the client sends where it aims from and to.
	local origin, direction, move = payload.origin, payload.direction, payload.move
	if not isFiniteVector(origin) or not isFiniteVector(direction) or direction.Magnitude < 0.5 then
		reply(false, "Bad aim")
		return
	end
	if (origin - root.Position).Magnitude > AbilityConfig.MaxAimOriginOffset then
		reply(false, "Bad aim")
		return
	end
	if not isFiniteVector(move) then
		move = Vector3.zero
	end
	move = Vector3.new(move.X, 0, move.Z)
	if move.Magnitude > 1 then
		move = move.Unit
	end

	local t = now()
	local castUntil = player:GetAttribute(Attr.CastUntil) or 0
	if t < castUntil - TOLERANCE then
		reply(false, "Busy")
		return
	end

	-- Is a charge ready?
	if slot == "Tactical" then
		local charges, nextAt, maxCharges, cooldown = readTactical(player, legend)
		local ready = AbilityState.chargesAt(charges, nextAt, maxCharges, cooldown, t + TOLERANCE)
		if ready < 1 then
			reply(false, "Recharging")
			return
		end
	else
		if readUlt(player, legend, t + TOLERANCE) < 0.999 then
			reply(false, "Ultimate not ready")
			return
		end
	end

	local hipHeight = humanoid.HipHeight + root.Size.Y / 2
	local ctx = {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		feet = root.Position - Vector3.new(0, hipHeight, 0),
		squad = Targets.squadOfPlayer(player),
		legend = legend,
		def = def,
		params = def.params,
		aimOrigin = origin,
		aimDirection = direction.Unit,
		moveDirection = if move.Magnitude > 0.1 then move.Unit else Vector3.zero,
		now = t,
		worldParams = worldParams(),
		data = {},
	}
	if kit.validate then
		local ok, reason = kit.validate(ctx)
		if not ok then
			reply(false, reason or "Can't use that here")
			return
		end
	end

	-- Spend it.
	local ultBefore = 0
	if slot == "Tactical" then
		local charges, nextAt, maxCharges, cooldown = readTactical(player, legend)
		local spendAt = t
		if AbilityState.chargesAt(charges, nextAt, maxCharges, cooldown, t) < 1 then
			spendAt = t + TOLERANCE
		end
		local c, n = AbilityState.consume(charges, nextAt, maxCharges, cooldown, spendAt, def.cooldownDelay)
		player:SetAttribute(Attr.TacCharges, c)
		player:SetAttribute(Attr.TacNextAt, n)
		player:SetAttribute(Attr.TacUses, (player:GetAttribute(Attr.TacUses) or 0) + 1)
	else
		ultBefore = readUlt(player, legend, t + TOLERANCE)
		setUlt(player, 0, t)
		player:SetAttribute(Attr.UltUses, (player:GetAttribute(Attr.UltUses) or 0) + 1)
	end
	local castTime = def.castTime or 0
	player:SetAttribute(Attr.CastUntil, t + castTime)
	reply(true)

	local function run()
		local ok, err = pcall(kit.cast, ctx)
		if not ok then
			warn(string.format("[Driftline] %s failed: %s", def.id, tostring(err)))
		end
	end
	if castTime <= 0 then
		task.spawn(run)
		return
	end
	task.delay(castTime, function()
		local stillAlive = aliveCharacter(player) == character
		local sameLegend = player:GetAttribute(Attr.Legend) == legend.id
		if player.Parent and stillAlive and sameLegend then
			run()
		elseif player.Parent and sameLegend then
			-- Interrupted during the wind-up: give it back.
			if slot == "Tactical" then
				refundTactical(player, legend)
			else
				setUlt(player, math.max(ultBefore, readUlt(player, legend, now())), now())
			end
			player:SetAttribute(Attr.CastUntil, 0)
		end
	end)
end

local function onDebug(player: Player, action: any, value: any)
	if not debugLimiter:allow(player) then
		RemoteGuard.reject(player, "Ability.Debug", "rate limit")
		return
	end
	if action == "SelectLegend" and RemoteGuard.isShortString(value, 32) then
		-- Picking a legend refills charges and resets the ultimate, so outside
		-- Studio it's only allowed while you're not in a live match, and picking
		-- the legend you already have does nothing (no free cooldown reset).
		if not cheatsAllowed() then
			if player:GetAttribute("MatchAlive") == true then
				RemoteGuard.reject(player, "Ability.Debug", "legend change during a match")
				return
			end
			if player:GetAttribute(Attr.Legend) == value then
				return
			end
		end
		AbilityService.setLegend(player, value)
		return
	end
	if not cheatsAllowed() then
		RemoteGuard.reject(player, "Ability.Debug", "cheat outside Studio")
		return
	end
	local legend = Legends.get(player:GetAttribute(Attr.Legend))
	if not legend then
		return
	end
	local t = now()
	if action == "UltAccelerant" then
		setUlt(player, readUlt(player, legend, t) + AbilityConfig.UltAccelerantAmount, t)
	elseif action == "ResetCooldowns" then
		player:SetAttribute(Attr.TacCharges, legend.tactical.charges or 1)
		player:SetAttribute(Attr.TacNextAt, 0)
		setUlt(player, 1, t)
		player:SetAttribute(Attr.CastUntil, 0)
	end
end

local function onPlayerAdded(player: Player)
	AbilityService.setLegend(player, AbilityConfig.DefaultLegend)
	player.CharacterAdded:Connect(function()
		player:SetAttribute(Attr.CastUntil, 0)
		applyCharacterPassive(player)
	end)
	if player.Character then
		applyCharacterPassive(player)
	end
end

function AbilityService.start()
	for _, module in script.Parent.Kits:GetChildren() do
		if module:IsA("ModuleScript") then
			kits[module.Name] = require(module) :: any
		end
	end
	-- Warn early about legends whose kits are missing.
	for _, legend in Legends.byId do
		if not Classes[legend.class] then
			warn(string.format("[Driftline] Legend %s has unknown class %s", legend.id, legend.class))
		end
		for _, def in { legend.tactical, legend.ultimate } do
			if not kits[def.id] then
				warn(string.format("[Driftline] No server kit for %s (%s)", def.id, legend.id))
			end
		end
	end

	local remotes = AbilityRemotes.get()
	remotes.Request.OnServerEvent:Connect(onRequest)
	remotes.Debug.OnServerEvent:Connect(onDebug)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		requestBudget[player] = nil
		debugLimiter:forget(player)
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= PASSIVE_TICK then
			tickPassives(elapsed)
			elapsed = 0
		end
	end)
end

return AbilityService
