--[[
	GunplayServer

	Server side of gunplay:
	- tracks each player's equipped weapon, ammo and reloads in an AmmoLedger
	  (shared, unit-tested): the client can't give itself ammo, fire while
	  drawing or reloading, or fire faster than the gun allows
	- owns each player's attachments: the client asks, the server checks
	  (outside live matches only) and uses the same effective stats for
	  every check and every damage number
	- tells the shooter, in one batched message per frame, which shots or hits
	  it refused (Rejected), so the client never shows damage the server didn't give
	- records every shot and relays it to other players for tracers
	- validates every claimed hit (see GunplayConfig.LagCompensation for the steps)
	  and applies damage through Combat
	- confirms hits back to the shooter (hitmarkers, damage numbers) and tells the
	  victim they were hit
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local Ballistics = require(ReplicatedStorage.Shared.Gunplay.Ballistics)
local Attachments = require(ReplicatedStorage.Shared.Gunplay.Attachments)
local AmmoLedger = require(ReplicatedStorage.Shared.Gunplay.AmmoLedger)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local Combat = require(script.Parent.Combat)
local Hitboxes = require(script.Parent.Hitboxes)
local LagCompensation = require(script.Parent.LagCompensation)
local HitValidation = require(script.Parent.HitValidation)
local MovementMonitor = require(script.Parent.Parent.Security.MovementMonitor)
local Deployables = require(script.Parent.Parent.Abilities.Deployables)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local LAG = GunplayConfig.LagCompensation
local MAX_HITS_PER_BATCH = 48
local TRACER_RANGE_METERS = 600 -- players farther away don't get tracer messages
local WALL_STEP = 1 / 60 -- seconds per segment when re-tracing a bullet for the wall check

type ShotRecord = {
	weaponId: string,
	stats: any, -- effective stats when fired (attachments can't change mid-flight)
	origin: Vector3,
	directions: { Vector3 },
	fireTime: number,
	expires: number,
	usedPellets: { [number]: boolean },
}

type PlayerState = {
	ledger: any, -- AmmoLedger
	attachments: { [string]: { [string]: string } },
	stats: { [string]: any }, -- effective stats per weapon (base + attachments)
	shots: { [number]: ShotRecord },
	rejected: { [string]: { weaponId: string?, count: number } },
}

local GunplayServer = {}

local states: { [Player]: PlayerState } = {}
local remotes

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- Short reason codes the client gets back (the detailed text is only logged).
local function reject(player: Player, reason: string, code: string?, weaponId: string?)
	if GunplayConfig.Debug.LogRejectedHits then
		warn(string.format("[Gunplay] rejected %s: %s", player.Name, reason))
	end
	local state = states[player]
	if state and code then
		local entry = state.rejected[code] or { weaponId = weaponId, count = 0 }
		entry.count += 1
		state.rejected[code] = entry
	end
end

local function effectiveStats(state: PlayerState, weaponId: string)
	local stats = state.stats[weaponId]
	if not stats then
		local base = GunplayConfig.Weapons[weaponId]
		if not base then
			return nil
		end
		stats = Attachments.resolve(weaponId, base, state.attachments[weaponId])
		state.stats[weaponId] = stats
	end
	return stats
end

-- A new life: full mags, first weapon. Attachments carry over between lives
-- (they can only be picked outside matches, see onSetAttachments).
local function freshState(previous: PlayerState?): PlayerState
	local state = {
		attachments = if previous then previous.attachments else {},
		stats = {},
		shots = {},
		rejected = {},
	} :: any
	state.ledger = AmmoLedger.new(function(weaponId)
		return effectiveStats(state, weaponId)
	end, GunplayConfig.Loadout, LAG.FireTimeTolerance, LAG.FireRateTolerance)
	return state
end

local function ping(player: Player): number
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	return if ok and type(value) == "number" then math.clamp(value, 0, 1) else 0.1
end

-- Firing is off while riding the drop ship or skydiving (match loop flags).
local function inNoFireState(character: Model): boolean
	local flags = MatchShared.CharacterAttributes
	return character:GetAttribute(flags.InShip) == true
		or character:GetAttribute(flags.Skydiving) == true
		or character:GetAttribute("DriftlineDowned") == true
		or character:GetAttribute("DriftlineReviving") == true
end

local function correctAmmo(player: Player, state: PlayerState, weaponId: string)
	remotes.AmmoCorrected:FireClient(player, weaponId, state.ledger.ammo[weaponId])
end

-- ─── Equip / reload ─────────────────────────────────────────────────────────
local function onEquip(player: Player, weaponId: any)
	local state = states[player]
	if not state or type(weaponId) ~= "string" then
		return
	end
	if player.Character and inNoFireState(player.Character) then
		return
	end
	-- Swapping cancels a reload that hasn't reached MagIn, like Apex.
	state.ledger:equip(weaponId, now(), ping(player))
end

local function onReload(player: Player, weaponId: any)
	local state = states[player]
	if not state or type(weaponId) ~= "string" then
		return
	end
	if player.Character and inNoFireState(player.Character) then
		return
	end
	-- Twice, with a full mag, or for a weapon not in hand: ignored.
	state.ledger:reload(weaponId, now(), ping(player))
end

-- ─── Attachments ────────────────────────────────────────────────────────────
-- Only outside a live match (training range, lobby, Studio), unless
-- Attachments.AllowInMatches is turned on after play-testing.
local function attachmentsAllowed(player: Player): boolean
	return Attachments.AllowInMatches or player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) ~= true
end

local function applyAttachments(
	player: Player,
	state: PlayerState,
	weaponId: string,
	selection: { [string]: string }
)
	state.attachments[weaponId] = selection
	state.stats[weaponId] = nil
	state.ledger:clampToMag(weaponId)
	remotes.AttachmentsApplied:FireClient(player, weaponId, selection, state.ledger.ammo[weaponId])
end

local function onSetAttachments(player: Player, weaponId: any, selection: any)
	local state = states[player]
	if not state or type(weaponId) ~= "string" or not GunplayConfig.Weapons[weaponId] then
		return
	end
	if not attachmentsAllowed(player) then
		-- Answer with what they really have, so the client stays in sync.
		remotes.AttachmentsApplied:FireClient(
			player,
			weaponId,
			state.attachments[weaponId] or {},
			state.ledger.ammo[weaponId]
		)
		return reject(player, "attachments can't change during a match", "attachments locked", weaponId)
	end
	applyAttachments(player, state, weaponId, Attachments.sanitize(weaponId, selection))
end

-- Entering a live match strips range attachments (unless allowed in matches).
local function clearAttachments(player: Player)
	local state = states[player]
	if not state or Attachments.AllowInMatches then
		return
	end
	for weaponId, selection in state.attachments do
		if next(selection) then
			applyAttachments(player, state, weaponId, {})
		end
	end
end

-- ─── Fire ───────────────────────────────────────────────────────────────────
local function onFire(player: Player, weaponId: any, shotId: any, fireTime: any, origin: any, directions: any)
	local state = states[player]
	if not state then
		return
	end
	if type(weaponId) ~= "string" then
		return
	end
	local weapon = effectiveStats(state, weaponId)
	if not weapon then
		return
	end
	local argsOk, argsCode, argsDetail =
		HitValidation.fireArgs(shotId, fireTime, origin, directions, weapon.Pellets)
	if not argsOk then
		return reject(player, argsDetail or "bad fire", argsCode, weaponId)
	end
	local t = now()
	local playerPing = ping(player)
	-- Old timestamps are clamped so the rewind can't reach past MaxRewind (B5).
	local timeOk, recordedFireTime, timeCode, timeDetail =
		HitValidation.fireTime(fireTime, t, playerPing, LAG)
	if not timeOk then
		return reject(player, timeDetail or "bad fire time", timeCode, weaponId)
	end
	if state.shots[shotId] then
		return reject(player, "duplicate shot id", "duplicate", weaponId)
	end

	-- The muzzle must be near the shooter's head.
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not head or not root or not Combat.isAlive(character) then
		return
	end
	if inNoFireState(character :: Model) then
		return reject(player, "fired in the ship or while skydiving", "invalid", weaponId)
	end
	-- Speed measured by the server (G4); the client's own velocity only as a
	-- clamped fallback right after a spawn or teleport.
	local speed = MovementMonitor.observedSpeed(player)
		or math.min((root :: BasePart).AssemblyLinearVelocity.Magnitude, 100)
	local allowedOffset = HitValidation.muzzleAllowance(LAG.MuzzleTolerance, speed, playerPing)
	if (origin - (head :: BasePart).Position).Magnitude > allowedOffset then
		return reject(player, "muzzle too far from the player", "position", weaponId)
	end

	-- Equipped, drawn, not reloading, a round in the mag, fire rate (AmmoLedger).
	local ok, reason = state.ledger:fire(weaponId, t)
	if not ok then
		if reason == "reloading" or reason == "empty" or reason == "not equipped" then
			correctAmmo(player, state, weaponId)
		end
		return reject(player, "shot refused: " .. tostring(reason), reason, weaponId)
	end
	state.shots[shotId] = {
		weaponId = weaponId,
		stats = weapon,
		origin = origin,
		directions = directions,
		fireTime = recordedFireTime,
		expires = t + LAG.ShotRecordLifetime,
		usedPellets = {},
	}

	-- Other players nearby draw the tracers (G6: unreliable, distance-filtered).
	local tracerRange = TRACER_RANGE_METERS * GunplayConfig.Units.Meter
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local otherRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			local near = not otherRoot or ((otherRoot :: BasePart).Position - origin).Magnitude <= tracerRange
			if near then
				remotes.ShotFired:FireClient(other, player, weaponId, origin, directions)
			end
		end
	end
end

-- ─── Hit validation ─────────────────────────────────────────────────────────
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.CollisionGroup = GunplayNet.CollisionGroups.WorldOnly

-- Re-traces the bullet against world geometry only. True if a wall blocks it
-- clearly before the claimed hit point.
local function blockedByWorld(
	origin: Vector3,
	velocity: Vector3,
	gravity: number,
	flightTime: number
): boolean
	local previous = origin
	local t = 0
	local pathLength = 0
	local totalLength = 0
	-- Total path length (approximate) for the comparison below.
	do
		local p = origin
		local s = 0
		while s < flightTime do
			local nextS = math.min(s + WALL_STEP, flightTime)
			local q = Ballistics.positionAt(origin, velocity, gravity, nextS)
			totalLength += (q - p).Magnitude
			p = q
			s = nextS
		end
	end
	while t < flightTime do
		local nextT = math.min(t + WALL_STEP, flightTime)
		local position = Ballistics.positionAt(origin, velocity, gravity, nextT)
		local segment = position - previous
		local result = Workspace:Raycast(previous, segment, worldParams)
		if result then
			local hitAlong = pathLength + (result.Position - previous).Magnitude
			-- Allow a little slack near the target (bullet grazing a cover edge).
			return hitAlong < totalLength - 1.5
		end
		pathLength += segment.Magnitude
		previous = position
		t = nextT
	end
	return false
end

type Confirm = {
	target: Model,
	position: Vector3,
	damage: number,
	shieldDamage: number,
	healthDamage: number,
	headshot: boolean,
	shieldBroken: boolean,
	killed: boolean,
	tierBefore: number,
	shieldLeft: number,
	healthLeft: number,
	deployable: boolean?,
}

-- Bullets can break enemy ability deployables (gates, posts, walls). They don't
-- move once placed, so the check is the bullet path, walls, and the model's box.
local function validateDeployableHit(
	player: Player,
	record: ShotRecord,
	pellet: number,
	deployable: Model,
	hitPosition: Vector3,
	flightTime: number
): (Confirm?, Model?)
	if not Deployables.isAlive(deployable) then
		return nil, nil
	end
	if Targets.squadOfTagged(deployable) == Targets.squadOfPlayer(player) then
		return nil, nil -- your own squad's deployables can't be shot
	end
	local weapon = record.stats
	local gravity = Ballistics.gravityFor(GunplayConfig, weapon)
	local velocity = record.directions[pellet] * weapon.ProjectileSpeed
	if
		HitValidation.pathError(record.origin, velocity, gravity, flightTime, hitPosition) > LAG.PathTolerance
	then
		reject(player, "deployable hit is off the bullet path", "path", record.weaponId)
		return nil, nil
	end
	local boxCFrame, boxSize = deployable:GetBoundingBox()
	local localHit = boxCFrame:PointToObjectSpace(hitPosition)
	local half = boxSize / 2 + Vector3.one * LAG.HitTolerance
	if math.abs(localHit.X) > half.X or math.abs(localHit.Y) > half.Y or math.abs(localHit.Z) > half.Z then
		reject(player, "deployable was not at the hit point", "target moved", record.weaponId)
		return nil, nil
	end
	worldParams.FilterDescendantsInstances = { player.Character :: Model, deployable }
	if blockedByWorld(record.origin, velocity, gravity, flightTime) then
		reject(player, "a wall blocks the shot", "wall", record.weaponId)
		return nil, nil
	end

	record.usedPellets[pellet] = true
	local before = deployable:GetAttribute("Health")
	local damage = weapon.Damage
	Deployables.damage(deployable, damage)
	local after = deployable:GetAttribute("Health")
	local destroyed = type(after) == "number" and after <= 0
	return {
		target = deployable,
		position = hitPosition,
		damage = if type(before) == "number" then math.min(damage, math.max(before, 0)) else damage,
		shieldDamage = 0,
		healthDamage = damage,
		headshot = false,
		shieldBroken = false,
		killed = destroyed,
		tierBefore = 0,
		shieldLeft = 0,
		healthLeft = if type(after) == "number" then math.max(after, 0) else 0,
		deployable = true,
	},
		deployable
end

local function validateHit(player: Player, state: PlayerState, hit: any): (Confirm?, Model?)
	if type(hit) ~= "table" then
		return nil, nil
	end
	local shotId, pellet, hitPart, hitPosition, flightTime = hit[1], hit[2], hit[3], hit[4], hit[5]
	if not HitValidation.isFinite(shotId) then
		return nil, nil
	end
	-- One bad entry must not break the rest of the batch (G7).
	if typeof(hitPart) ~= "Instance" or not hitPart:IsA("BasePart") then
		return nil, nil
	end
	local record = state.shots[shotId]
	if not record then
		reject(player, "hit for an unknown shot", "unknown shot")
		return nil, nil
	end
	local argsOk, argsCode, argsDetail = HitValidation.hitArgs(
		hit,
		#record.directions,
		record.usedPellets,
		GunplayConfig.ProjectileMaxLifetime
	)
	if not argsOk then
		reject(player, argsDetail or "bad hit", argsCode, record.weaponId)
		return nil, nil
	end

	local zone, target = Hitboxes.resolve(hitPart)
	if not zone or not target then
		local deployable = Deployables.fromPart(hitPart)
		if deployable then
			return validateDeployableHit(player, record, pellet, deployable, hitPosition, flightTime)
		end
		reject(player, "hit part is not a hitbox", "invalid", record.weaponId)
		return nil, nil
	end
	if target == player.Character or not Combat.isAlive(target) then
		return nil, nil
	end

	local weapon = record.stats
	local gravity = Ballistics.gravityFor(GunplayConfig, weapon)
	local velocity = record.directions[pellet] * weapon.ProjectileSpeed

	-- 1. The bullet's path at that flight time must pass the hit point.
	local pathError = HitValidation.pathError(record.origin, velocity, gravity, flightTime, hitPosition)
	if pathError > LAG.PathTolerance then
		reject(
			player,
			string.format("hit is %.1f studs off the bullet path", pathError),
			"path",
			record.weaponId
		)
		return nil, nil
	end

	-- 2. No wall in between.
	worldParams.FilterDescendantsInstances = { player.Character :: Model, target }
	if blockedByWorld(record.origin, velocity, gravity, flightTime) then
		reject(player, "a wall blocks the shot", "wall", record.weaponId)
		return nil, nil
	end

	-- 3. The target was really there when the shooter saw it.
	local targetPlayer = Players:GetPlayerFromCharacter(target)
	local window =
		HitValidation.rewindWindow(ping(player), if targetPlayer then ping(targetPlayer) else nil, LAG)
	local hitTime = record.fireTime + flightTime
	local inside = LagCompensation.wasInside(
		target,
		zone,
		hitPosition,
		hitTime - window,
		hitTime + 0.05,
		LAG.HitTolerance
	)
	if not inside then
		reject(
			player,
			string.format("target was not at the hit point (%s, rewind %.0f ms)", zone, window * 1000),
			"target moved",
			record.weaponId
		)
		return nil, nil
	end

	-- Valid: damage.
	record.usedPellets[pellet] = true
	local distance = (hitPosition - record.origin).Magnitude
	local damage, headshot = Ballistics.damageFor(weapon, zone, distance)
	local result = Combat.applyDamage(target, damage, {
		attacker = player,
		weaponId = record.weaponId,
		zone = zone,
		headshot = headshot,
		source = "Weapon",
	})
	if not result then
		return nil, nil
	end
	return {
		target = target,
		position = hitPosition,
		damage = result.damage,
		shieldDamage = result.shieldDamage,
		healthDamage = result.healthDamage,
		headshot = headshot,
		shieldBroken = result.shieldBroken,
		killed = result.killed,
		tierBefore = result.tierBefore,
		shieldLeft = result.shieldLeft,
		healthLeft = result.healthLeft,
	},
		target
end

local function onHit(player: Player, batch: any)
	local state = states[player]
	if not state or type(batch) ~= "table" then
		return
	end
	local confirms = {}
	local victims: { [Player]: { amount: number, from: Vector3, shieldBroken: boolean } } = {}
	for i, hit in batch do
		if i > MAX_HITS_PER_BATCH then
			break
		end
		local confirm, target = validateHit(player, state, hit)
		if confirm and target then
			table.insert(confirms, confirm)
			local victim = Players:GetPlayerFromCharacter(target)
			if victim then
				local entry = victims[victim] or { amount = 0, from = Vector3.zero, shieldBroken = false }
				entry.amount += confirm.damage
				entry.shieldBroken = entry.shieldBroken or confirm.shieldBroken
				local shooterRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				entry.from = if shooterRoot then (shooterRoot :: BasePart).Position else confirm.position
				victims[victim] = entry
			end
		end
	end
	if #confirms > 0 then
		remotes.HitConfirmed:FireClient(player, confirms)
	end
	for victim, entry in victims do
		remotes.DamageTaken:FireClient(victim, entry.amount, entry.from, entry.shieldBroken)
	end
end

-- ─── Setup ──────────────────────────────────────────────────────────────────
-- Gives any character (player or dummy) hitboxes, history and a shield.
function GunplayServer.registerCharacter(character: Model, shieldTier: number)
	Hitboxes.attach(character)
	LagCompensation.track(character)
	Combat.setupCharacter(character, shieldTier)
end

-- The player's AmmoLedger (nil before their first spawn). The loot Inventory reads and
-- writes it; never keep the result across respawns, a new life builds a new ledger.
function GunplayServer.getLedger(player: Player): any?
	local state = states[player]
	return if state then state.ledger else nil
end

-- Tells the client the server's magazine count for a weapon.
function GunplayServer.sendAmmo(player: Player, weaponId: string)
	local state = states[player]
	if state and remotes and state.ledger.ammo[weaponId] ~= nil then
		correctAmmo(player, state, weaponId)
	end
end

function GunplayServer.start()
	Hitboxes.setupCollisionGroups()
	LagCompensation.start(GunplayConfig)
	remotes = GunplayNet.get()

	remotes.Equip.OnServerEvent:Connect(onEquip)
	remotes.Reload.OnServerEvent:Connect(onReload)
	remotes.Fire.OnServerEvent:Connect(onFire)
	remotes.Hit.OnServerEvent:Connect(onHit)
	remotes.SetAttachments.OnServerEvent:Connect(onSetAttachments)

	local function onPlayer(player: Player)
		states[player] = freshState(nil)
		local function onCharacter(character: Model)
			states[player] = freshState(states[player])
			character:WaitForChild("HumanoidRootPart")
			character:WaitForChild("Humanoid")
			GunplayServer.registerCharacter(character, GunplayConfig.PlayerStartShieldTier)
		end
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
		player.CharacterAdded:Connect(onCharacter)
		player:GetAttributeChangedSignal(MatchShared.PlayerAttributes.MatchAlive):Connect(function()
			if player:GetAttribute(MatchShared.PlayerAttributes.MatchAlive) == true then
				clearAttachments(player)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	-- Tell shooters what was refused, at most a few times a second (batched).
	task.spawn(function()
		while true do
			task.wait(0.2)
			for player, state in states do
				if next(state.rejected) then
					for code, entry in state.rejected do
						remotes.Rejected:FireClient(player, entry.weaponId, code, entry.count)
					end
					state.rejected = {}
				end
			end
		end
	end)

	-- Forget old shots.
	task.spawn(function()
		while true do
			task.wait(1)
			local t = now()
			for _, state in states do
				for shotId, record in state.shots do
					if t > record.expires then
						state.shots[shotId] = nil
					end
				end
			end
		end
	end)
end

return GunplayServer
