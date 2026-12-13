--[[
	GunplayServer

	Server side of gunplay:
	- tracks each player's equipped weapon, ammo and reloads (the client can't
	  give itself ammo or fire faster than the gun allows)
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
local Combat = require(script.Parent.Combat)
local Hitboxes = require(script.Parent.Hitboxes)
local LagCompensation = require(script.Parent.LagCompensation)
local Deployables = require(script.Parent.Parent.Abilities.Deployables)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)

local LAG = GunplayConfig.LagCompensation
local MAX_HITS_PER_BATCH = 48
local WALL_STEP = 1 / 60 -- seconds per segment when re-tracing a bullet for the wall check

type ShotRecord = {
	weaponId: string,
	origin: Vector3,
	directions: { Vector3 },
	fireTime: number,
	expires: number,
	usedPellets: { [number]: boolean },
}

type PlayerState = {
	equipped: string,
	ammo: { [string]: number },
	reloadWeapon: string?,
	reloadReadyAt: number,
	drawReadyAt: number,
	recentShots: { number },
	shots: { [number]: ShotRecord },
}

local GunplayServer = {}

local states: { [Player]: PlayerState } = {}
local remotes

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function reject(player: Player, reason: string)
	if GunplayConfig.Debug.LogRejectedHits then
		warn(string.format("[Gunplay] rejected %s: %s", player.Name, reason))
	end
end

local function freshState(): PlayerState
	local ammo = {}
	for _, weaponId in GunplayConfig.Loadout do
		ammo[weaponId] = GunplayConfig.Weapons[weaponId].MagSize
	end
	return {
		equipped = GunplayConfig.Loadout[1],
		ammo = ammo,
		reloadWeapon = nil,
		reloadReadyAt = 0,
		drawReadyAt = 0,
		recentShots = {},
		shots = {},
	}
end

local function ping(player: Player): number
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	return if ok and type(value) == "number" then math.clamp(value, 0, 1) else 0.1
end

local function isVector(value: any): boolean
	return typeof(value) == "Vector3" and value == value -- rejects NaN
end

local function finishReloadIfDone(state: PlayerState)
	if state.reloadWeapon and now() >= state.reloadReadyAt then
		local weapon = GunplayConfig.Weapons[state.reloadWeapon]
		state.ammo[state.reloadWeapon] = weapon.MagSize
		state.reloadWeapon = nil
	end
end

local function correctAmmo(player: Player, state: PlayerState, weaponId: string)
	remotes.AmmoCorrected:FireClient(player, weaponId, state.ammo[weaponId])
end

-- ─── Equip / reload ─────────────────────────────────────────────────────────
local function onEquip(player: Player, weaponId: any)
	local state = states[player]
	if not state or type(weaponId) ~= "string" or not state.ammo[weaponId] then
		return
	end
	finishReloadIfDone(state)
	state.reloadWeapon = nil -- swapping cancels a reload, like Apex
	state.equipped = weaponId
	local weapon = GunplayConfig.Weapons[weaponId]
	state.drawReadyAt = now() + weapon.DrawTime - LAG.FireTimeTolerance - ping(player)
end

local function onReload(player: Player, weaponId: any)
	local state = states[player]
	if not state or weaponId ~= state.equipped then
		return
	end
	finishReloadIfDone(state)
	local weapon = GunplayConfig.Weapons[weaponId]
	local ammo = state.ammo[weaponId]
	if state.reloadWeapon or ammo >= weapon.MagSize then
		return
	end
	local duration = if ammo > 0 then weapon.TacticalReload else weapon.EmptyReload
	state.reloadWeapon = weaponId
	state.reloadReadyAt = now() + duration * weapon.ReloadAmmoAt - LAG.FireTimeTolerance - ping(player)
end

-- ─── Fire ───────────────────────────────────────────────────────────────────
local function onFire(player: Player, weaponId: any, shotId: any, fireTime: any, origin: any, directions: any)
	local state = states[player]
	if not state then
		return
	end
	if type(weaponId) ~= "string" or type(shotId) ~= "number" or type(fireTime) ~= "number" then
		return
	end
	local weapon = GunplayConfig.Weapons[weaponId]
	if not weapon or not isVector(origin) or type(directions) ~= "table" then
		return
	end
	if #directions ~= weapon.Pellets then
		return reject(player, "wrong pellet count")
	end
	for _, direction in directions do
		if not isVector(direction) or math.abs(direction.Magnitude - 1) > 0.01 then
			return reject(player, "bad direction")
		end
	end
	if weaponId ~= state.equipped then
		return reject(player, "fired a weapon that isn't equipped")
	end

	local t = now()
	local playerPing = ping(player)
	if fireTime > t + LAG.FireTimeTolerance or fireTime < t - playerPing - 1 - LAG.FireTimeTolerance then
		return reject(player, string.format("fire time off by %.2fs", t - fireTime))
	end
	if t < state.drawReadyAt then
		return reject(player, "fired while still drawing")
	end

	finishReloadIfDone(state)
	if state.reloadWeapon == weaponId then
		correctAmmo(player, state, weaponId)
		return reject(player, "fired while reloading")
	end
	if state.ammo[weaponId] <= 0 then
		correctAmmo(player, state, weaponId)
		return reject(player, "fired with an empty magazine")
	end

	-- Fire rate: count shots received in the last second.
	local recent = state.recentShots
	while #recent > 0 and t - recent[1] > 1 do
		table.remove(recent, 1)
	end
	local allowed = math.floor(weapon.RPM / 60 * LAG.FireRateTolerance) + 2
	if #recent >= allowed then
		return reject(player, "fire rate too high")
	end

	-- The muzzle must be near the shooter's head.
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not head or not root or not Combat.isAlive(character) then
		return
	end
	local speed = (root :: BasePart).AssemblyLinearVelocity.Magnitude
	local allowedOffset = LAG.MuzzleTolerance + speed * (playerPing + 0.1)
	if (origin - (head :: BasePart).Position).Magnitude > allowedOffset then
		return reject(player, "muzzle too far from the player")
	end

	if state.shots[shotId] then
		return reject(player, "duplicate shot id")
	end

	table.insert(recent, t)
	state.ammo[weaponId] -= 1
	state.shots[shotId] = {
		weaponId = weaponId,
		origin = origin,
		directions = directions,
		fireTime = fireTime,
		expires = t + LAG.ShotRecordLifetime,
		usedPellets = {},
	}

	-- Other players draw the tracers.
	for _, other in Players:GetPlayers() do
		if other ~= player then
			remotes.ShotFired:FireClient(other, player, weaponId, origin, directions)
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
	local weapon = GunplayConfig.Weapons[record.weaponId]
	local gravity = Ballistics.gravityFor(GunplayConfig, weapon)
	local velocity = record.directions[pellet] * weapon.ProjectileSpeed
	local expected = Ballistics.positionAt(record.origin, velocity, gravity, flightTime)
	if (expected - hitPosition).Magnitude > LAG.PathTolerance then
		reject(player, "deployable hit is off the bullet path")
		return nil, nil
	end
	local boxCFrame, boxSize = deployable:GetBoundingBox()
	local localHit = boxCFrame:PointToObjectSpace(hitPosition)
	local half = boxSize / 2 + Vector3.one * LAG.HitTolerance
	if math.abs(localHit.X) > half.X or math.abs(localHit.Y) > half.Y or math.abs(localHit.Z) > half.Z then
		reject(player, "deployable was not at the hit point")
		return nil, nil
	end
	worldParams.FilterDescendantsInstances = { player.Character :: Model, deployable }
	if blockedByWorld(record.origin, velocity, gravity, flightTime) then
		reject(player, "a wall blocks the shot")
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
	if type(shotId) ~= "number" or type(pellet) ~= "number" or type(flightTime) ~= "number" then
		return nil, nil
	end
	if not isVector(hitPosition) then
		return nil, nil
	end
	local record = state.shots[shotId]
	if not record then
		reject(player, "hit for an unknown shot")
		return nil, nil
	end
	if pellet < 1 or pellet > #record.directions or pellet % 1 ~= 0 or record.usedPellets[pellet] then
		reject(player, "bad or reused pellet")
		return nil, nil
	end
	if flightTime < 0 or flightTime > GunplayConfig.ProjectileMaxLifetime then
		reject(player, "bad flight time")
		return nil, nil
	end

	local zone, target = Hitboxes.resolve(hitPart)
	if not zone or not target then
		local deployable = Deployables.fromPart(hitPart)
		if deployable then
			return validateDeployableHit(player, record, pellet, deployable, hitPosition, flightTime)
		end
		reject(player, "hit part is not a hitbox")
		return nil, nil
	end
	if target == player.Character or not Combat.isAlive(target) then
		return nil, nil
	end

	local weapon = GunplayConfig.Weapons[record.weaponId]
	local gravity = Ballistics.gravityFor(GunplayConfig, weapon)
	local velocity = record.directions[pellet] * weapon.ProjectileSpeed

	-- 1. The bullet's path at that flight time must pass the hit point.
	local expected = Ballistics.positionAt(record.origin, velocity, gravity, flightTime)
	local pathError = (expected - hitPosition).Magnitude
	if pathError > LAG.PathTolerance then
		reject(player, string.format("hit is %.1f studs off the bullet path", pathError))
		return nil, nil
	end

	-- 2. No wall in between.
	worldParams.FilterDescendantsInstances = { player.Character :: Model, target }
	if blockedByWorld(record.origin, velocity, gravity, flightTime) then
		reject(player, "a wall blocks the shot")
		return nil, nil
	end

	-- 3. The target was really there when the shooter saw it.
	local targetPlayer = Players:GetPlayerFromCharacter(target)
	local window = ping(player)
		+ (if targetPlayer then ping(targetPlayer) * 0.5 else 0)
		+ LAG.InterpolationDelay
		+ LAG.ExtraRewindMargin
	window = math.min(window, LAG.MaxRewind)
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
			string.format("target was not at the hit point (%s, rewind %.0f ms)", zone, window * 1000)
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

function GunplayServer.start()
	Hitboxes.setupCollisionGroups()
	LagCompensation.start(GunplayConfig)
	remotes = GunplayNet.get()

	remotes.Equip.OnServerEvent:Connect(onEquip)
	remotes.Reload.OnServerEvent:Connect(onReload)
	remotes.Fire.OnServerEvent:Connect(onFire)
	remotes.Hit.OnServerEvent:Connect(onHit)

	local function onPlayer(player: Player)
		states[player] = freshState()
		local function onCharacter(character: Model)
			states[player] = freshState()
			character:WaitForChild("HumanoidRootPart")
			character:WaitForChild("Humanoid")
			GunplayServer.registerCharacter(character, GunplayConfig.PlayerStartShieldTier)
		end
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
		player.CharacterAdded:Connect(onCharacter)
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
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
