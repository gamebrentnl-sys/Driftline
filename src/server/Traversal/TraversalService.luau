--[[
	TraversalService (server)

	Server side of ziplines and storm-watch balloons
	(docs/specs/map/p0b-traversal.md section 7, full-map §12).

	Riding is simulated by the owning client like the rest of movement; the
	server decides whether you may attach, watches that you stay on the cable,
	and starts the balloon skydive itself (clients can't start one).

	Remote: ReplicatedStorage.TraversalRequest (RemoteEvent)
	  client -> server  ("Attach", cableId, t) | ("Detach") | ("Balloon", balloonId)
	  server -> client  ("Detach", reason)       you were refused or taken off

	Character attributes other systems can read while riding:
	  DriftlineTraversal = "Zipline" | "Balloon", DriftlineCable = cable id

	API:
	  TraversalService.start()                 remote, checks loop (once)
	  TraversalService.buildAll()              long lines + balloons (Arena, terrain map) + anchor pairs
	  TraversalService.scanAnchors()           anchor pairs only (idempotent)
	  TraversalService.checkAttach(...)        pure rule check, used by the handler and the tests
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cable = require(ReplicatedStorage.Shared.Traversal.Cable)
local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local MovementMonitor = require(script.Parent.Parent.Security.MovementMonitor)
local Ziplines = require(script.Parent.Ziplines)
local Balloons = require(script.Parent.Balloons)
local Redeploy = require(script.Parent.Redeploy)

local ZIP = TraversalConfig.Zipline
local BALLOON = TraversalConfig.Balloon
local SERVER = TraversalConfig.Server
local NAMES = TraversalConfig.Names
local REQUESTS = TraversalConfig.Requests

local PERSISTENT_NAME = "DriftlineTraversal"
local STREAMED_NAME = "DriftlineTraversalDetail"
local MAX_ID_LENGTH = 64
local GROUND_PROBE = 7 -- studs below the root that count as standing (attach counter reset)

local TraversalService = {}

type Ride = {
	mode: "Zipline" | "Balloon",
	cableId: string,
	balloonId: string?,
	startedAt: number,
	startY: number,
	strikes: number,
	leader: Player?,
}

local rides: { [Player]: Ride } = {}
local attachCount: { [Player]: number } = {}
local lastOffLine: { [Player]: number } = {}
local lastBalloon: { [Player]: number } = {}
local recentGrabs: { [string]: { { player: Player, at: number } } } = {}
local remote: RemoteEvent? = nil
local limiter = RemoteGuard.newLimiter(SERVER.RequestRate, SERVER.RequestBurst)
local started = false

-- ─── Models ─────────────────────────────────────────────────────────────────

local function models(): (Model, Model)
	local persistent = Workspace:FindFirstChild(PERSISTENT_NAME)
	if not persistent then
		persistent = Instance.new("Model")
		persistent.Name = PERSISTENT_NAME;
		(persistent :: Model).ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		persistent.Parent = Workspace
	end
	local streamed = Workspace:FindFirstChild(STREAMED_NAME)
	if not streamed then
		streamed = Instance.new("Model")
		streamed.Name = STREAMED_NAME
		streamed.Parent = Workspace
	end
	return persistent :: Model, streamed :: Model
end

-- ─── Pure rules (tested in Lune) ────────────────────────────────────────────

export type AttachContext = {
	rootPosition: Vector3, -- the reach point: root + ReachHeight
	t: any, -- what the client sent
	observedSpeed: number?, -- server-measured speed (MovementMonitor)
	blocked: string?, -- downed / skydiving / suspended / dead, or nil
	attachesUsed: number,
}

--[[
	Whether an attach request is acceptable. Returns (ok, reason).
	The root must be within ServerAttachRange of the cable point at the
	client's t (plus a little for the server's delayed view of a moving player).
]]
function TraversalService.checkAttach(cable: Cable.Cable, context: AttachContext): (boolean, string?)
	if context.blocked then
		return false, context.blocked
	end
	if not RemoteGuard.isNumberIn(context.t, 0, 1) then
		return false, "bad t"
	end
	if context.attachesUsed >= ZIP.AttachesPerAirtime then
		return false, "attach limit"
	end
	local slack = math.min(context.observedSpeed or 0, 60) * ZIP.ServerAttachLagSlack
	local range = ZIP.ServerAttachRange + slack
	local atT = Cable.point(cable, context.t :: number)
	if (atT - context.rootPosition).Magnitude > range then
		return false, "too far from the cable"
	end
	return true, nil
end

-- Whether a balloon grab is acceptable (ring distance and cooldown).
function TraversalService.checkBalloon(
	ring: Vector3,
	rootPosition: Vector3,
	observedSpeed: number?,
	sinceLast: number,
	blocked: string?
): (boolean, string?)
	if blocked then
		return false, blocked
	end
	if sinceLast < BALLOON.Cooldown then
		return false, "balloon cooldown"
	end
	local slack = math.min(observedSpeed or 0, 60) * ZIP.ServerAttachLagSlack
	-- Measured from the ring to the root (the root stands ~3 studs above the ring).
	local flat = Vector3.new(rootPosition.X - ring.X, 0, rootPosition.Z - ring.Z).Magnitude
	local up = rootPosition.Y - ring.Y
	if flat > BALLOON.GrabRange + slack or up < -2 or up > BALLOON.CableBottom + ZIP.AttachRange + slack then
		return false, "too far from the balloon"
	end
	return true, nil
end

-- Whether a balloon rider is rising as expected (elapsed seconds, height gained).
function TraversalService.risingOk(elapsed: number, gained: number, horizontalDrift: number): boolean
	if horizontalDrift > BALLOON.MaxHorizontalDrift then
		return false
	end
	local expected = BALLOON.MinRiseRate * math.max(elapsed - ZIP.MountTime - 0.25, 0)
	return gained >= expected - BALLOON.RiseSlack
end

-- ─── Helpers ────────────────────────────────────────────────────────────────

local function rootOf(player: Player): (Model?, BasePart?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and root and root:IsA("BasePart") then
		return character, root
	end
	return nil, nil
end

local function blockedReason(character: Model): string?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return "dead"
	end
	if character:GetAttribute(DownedShared.CharacterAttributes.Downed) == true then
		return "downed"
	end
	if character:GetAttribute(DownedShared.CharacterAttributes.InPod) == true then
		return "in drop pod"
	end
	if character:GetAttribute(MatchShared.CharacterAttributes.Skydiving) == true then
		return "skydiving"
	end
	if MovementHandoff.isSuspended(character) then
		return "movement suspended"
	end
	return nil
end

local function squadKey(player: Player): string?
	local squad = player:GetAttribute(MatchShared.PlayerAttributes.SquadId)
	if type(squad) == "number" and squad ~= 0 then
		return "M" .. squad
	end
	local lobby = player:GetAttribute(MatchShared.PlayerAttributes.LobbySquadId)
	if type(lobby) == "number" and lobby ~= 0 then
		return "L" .. lobby
	end
	return nil
end

local function standing(character: Model, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	return Workspace:Raycast(root.Position, Vector3.new(0, -GROUND_PROBE, 0), params) ~= nil
end

local function clearAttributes(player: Player)
	local character = player.Character
	if character then
		character:SetAttribute(NAMES.TraversalAttribute, nil)
		character:SetAttribute(NAMES.CableAttribute, nil)
	end
end

local function endRide(player: Player, tellClient: string?)
	local ride = rides[player]
	if not ride then
		return
	end
	rides[player] = nil
	lastOffLine[player] = os.clock()
	clearAttributes(player)
	if tellClient and remote then
		remote:FireClient(player, REQUESTS.Detach, tellClient, ride.cableId)
	end
end

-- Refuses a request; cableId (when known) lets the client ignore a late refusal for another line.
local function refuse(player: Player, reason: string, cableId: string?)
	RemoteGuard.reject(player, NAMES.Remote, reason)
	if remote then
		remote:FireClient(player, REQUESTS.Detach, reason, cableId)
	end
end

-- Attach counter: reset when standing or after AirtimeReset seconds off a line.
local function attachesUsed(player: Player, character: Model, root: BasePart): number
	local used = attachCount[player] or 0
	if standing(character, root) or os.clock() - (lastOffLine[player] or -math.huge) >= ZIP.AirtimeReset then
		used = 0
	end
	attachCount[player] = used
	return used
end

-- ─── Requests ───────────────────────────────────────────────────────────────

local function onAttach(player: Player, cableId: any, t: any)
	if not RemoteGuard.isShortString(cableId, MAX_ID_LENGTH) then
		refuse(player, "bad cable id")
		return
	end
	local entry = Ziplines.get(cableId)
	if not entry or entry.balloon then
		refuse(player, "unknown cable", cableId)
		return
	end
	local character, root = rootOf(player)
	if not character or not root then
		return
	end
	local ok, reason = TraversalService.checkAttach(entry.cable, {
		rootPosition = root.Position + Vector3.new(0, ZIP.ReachHeight, 0),
		t = t,
		observedSpeed = MovementMonitor.observedSpeed(player),
		blocked = blockedReason(character),
		attachesUsed = attachesUsed(player, character, root),
	})
	if not ok then
		refuse(player, reason or "refused", cableId)
		return
	end
	-- Switching lines mid-air replaces the old ride.
	rides[player] = {
		mode = "Zipline",
		cableId = cableId,
		startedAt = os.clock(),
		startY = root.Position.Y,
		strikes = 0,
	}
	attachCount[player] = (attachCount[player] or 0) + 1
	character:SetAttribute(NAMES.TraversalAttribute, "Zipline")
	character:SetAttribute(NAMES.CableAttribute, cableId)
end

local function onBalloon(player: Player, balloonId: any)
	if not RemoteGuard.isShortString(balloonId, MAX_ID_LENGTH) then
		refuse(player, "bad balloon id")
		return
	end
	local balloon = Balloons.get(balloonId)
	if not balloon then
		refuse(player, "unknown balloon")
		return
	end
	local character, root = rootOf(player)
	if not character or not root then
		return
	end
	local now = os.clock()
	local ok, reason = TraversalService.checkBalloon(
		balloon.ring,
		root.Position,
		MovementMonitor.observedSpeed(player),
		now - (lastBalloon[player] or -math.huge),
		blockedReason(character)
	)
	if not ok then
		refuse(player, reason or "refused", balloon.cableId)
		return
	end
	lastBalloon[player] = now

	-- Squadmates who grabbed this balloon in the last FollowWindow seconds: follow the first.
	local grabs = recentGrabs[balloonId] or {}
	recentGrabs[balloonId] = grabs
	for i = #grabs, 1, -1 do
		if now - grabs[i].at > BALLOON.FollowWindow or grabs[i].player.Parent ~= Players then
			table.remove(grabs, i)
		end
	end
	local leader: Player? = nil
	local key = squadKey(player)
	if key then
		for _, grab in grabs do
			if grab.player ~= player and squadKey(grab.player) == key then
				leader = grab.player
				break
			end
		end
	end
	table.insert(grabs, { player = player, at = now })

	rides[player] = {
		mode = "Balloon",
		cableId = balloon.cableId,
		balloonId = balloonId,
		startedAt = now,
		startY = root.Position.Y,
		strikes = 0,
		leader = leader,
	}
	character:SetAttribute(NAMES.TraversalAttribute, "Balloon")
	character:SetAttribute(NAMES.CableAttribute, balloon.cableId)
end

local function onRequest(player: Player, request: any, a: any, b: any)
	if not limiter:allow(player) then
		RemoteGuard.reject(player, NAMES.Remote, "too fast")
		return
	end
	if request == REQUESTS.Attach then
		onAttach(player, a, b)
	elseif request == REQUESTS.Balloon then
		if b ~= nil then
			refuse(player, "unexpected argument")
			return
		end
		onBalloon(player, a)
	elseif request == REQUESTS.Detach then
		endRide(player, nil)
	else
		RemoteGuard.reject(player, NAMES.Remote, "unknown request")
	end
end

-- ─── Riding checks ──────────────────────────────────────────────────────────

local function launch(player: Player, ride: Ride)
	local balloon = ride.balloonId and Balloons.get(ride.balloonId)
	endRide(player, nil)
	if not balloon then
		return
	end
	local leader = ride.leader
	if leader and not Redeploy.isActive(leader) then
		leader = nil
	end
	Redeploy.start(player, balloon.launch, leader)
end

local function checkRides()
	local now = os.clock()
	for player, ride in rides do
		local character, root = rootOf(player)
		if not character or not root or player.Parent ~= Players then
			rides[player] = nil
			continue
		end
		local blocked = blockedReason(character)
		if blocked then
			endRide(player, blocked)
			continue
		end
		local entry = Ziplines.get(ride.cableId)
		if not entry then
			endRide(player, "cable gone")
			continue
		end
		local position = root.Position
		if ride.mode == "Balloon" then
			local balloon = Balloons.get(ride.balloonId :: string)
			if not balloon then
				endRide(player, "balloon gone")
				continue
			end
			local elapsed = now - ride.startedAt
			local drift = Vector3.new(position.X - balloon.ring.X, 0, position.Z - balloon.ring.Z).Magnitude
			local atTop = position.Y >= balloon.launch.Y - 6
			if atTop or elapsed >= BALLOON.Timeout then
				launch(player, ride)
			elseif not TraversalService.risingOk(elapsed, position.Y - ride.startY, drift) then
				ride.strikes += 1
				if ride.strikes >= SERVER.OffCableStrikes then
					RemoteGuard.reject(player, "Movement", "balloon rise off cable")
					endRide(player, "off cable")
				end
			else
				ride.strikes = 0
			end
		else
			local _, _, distance = Cable.closest(entry.cable, position)
			if distance > ZIP.ServerOffCableRange then
				ride.strikes += 1
				if ride.strikes >= SERVER.OffCableStrikes then
					RemoteGuard.reject(player, "Movement", "zipline off cable")
					endRide(player, "off cable")
				end
			else
				ride.strikes = 0
			end
		end
	end
end

-- ─── Building ───────────────────────────────────────────────────────────────

function TraversalService.scanAnchors(): number
	local _, streamed = models()
	return Ziplines.scanAnchors(streamed)
end

-- Long lines and balloons from MapLayout (call after the map's terrain and locations).
function TraversalService.buildAll(): ()
	local MapLayout = require(ReplicatedStorage.Shared.Map.MapLayout)
	local MapHeight = require(ReplicatedStorage.Shared.Map.MapHeight)
	local persistent, streamed = models()

	Ziplines.buildLong(persistent, MapLayout.Ziplines, function(x, y, z)
		return MapLayout.toWorld(x, y, z) :: Vector3
	end, MapHeight.heightAt)

	for _, spec in MapLayout.Balloons do
		local layout = MapLayout.toWorld(spec.x, spec.groundY, spec.z) :: Vector3
		local groundY = Ziplines.groundY(layout.X, layout.Z, layout.Y, { persistent, streamed })
		Balloons.buildOne(spec.id, Vector3.new(layout.X, groundY, layout.Z), persistent, streamed)
	end

	TraversalService.scanAnchors()
	TraversalService.report()
end

function TraversalService.report()
	local lines, balloons = Ziplines.counts()
	local testOnly = 0
	for _, entry in Ziplines.all() do
		if entry.testOnly then
			testOnly += 1
		end
	end
	print(
		string.format(
			"[Traversal] %d ziplines, %d balloons (%d test-only lines, %d warnings)",
			lines,
			balloons,
			testOnly,
			#Ziplines.warnings()
		)
	)
end

-- ─── Start ──────────────────────────────────────────────────────────────────

function TraversalService.start()
	if started then
		return
	end
	started = true
	models()

	local event = ReplicatedStorage:FindFirstChild(NAMES.Remote)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = NAMES.Remote
		event.Parent = ReplicatedStorage
	end
	remote = event :: RemoteEvent
	(event :: RemoteEvent).OnServerEvent:Connect(onRequest)

	Redeploy.startLoop()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= SERVER.CheckInterval then
			elapsed = 0
			checkRides()
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		rides[player] = nil
		attachCount[player] = nil
		lastOffLine[player] = nil
		lastBalloon[player] = nil
		limiter:forget(player)
	end)
	-- A new character never inherits a ride.
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			rides[player] = nil
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			rides[player] = nil
		end)
	end
end

-- For tests.
function TraversalService._ridesFor(player: Player): any
	return rides[player]
end

TraversalService.Redeploy = Redeploy

return TraversalService
