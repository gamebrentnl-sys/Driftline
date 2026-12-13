--[[
	DropShip (server)

	Flies the drop ship along a random straight line across the map, carries the
	players, and launches them into the skydive.

	- The ship itself is drawn by each client from attributes (start, end, launch
	  time, duration), so it moves perfectly smoothly. The server only parks each
	  passenger's anchored character inside the hull every frame.
	- One player per squad is the jumpmaster. When the jumpmaster jumps, every
	  squadmate still linked jumps too and follows them down. A squadmate can
	  jump alone (which breaks the link) or break off later during the skydive.
	- Anyone still aboard at the end of the line is thrown out.
	- The character is handed to the skydive through MovementHandoff and the
	  DriftlineSkydiving attribute. The client reports when it has landed; the
	  server also ends a skydive itself when the character is on the ground or
	  after MaxSkydiveTime.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)
local ShipRules = require(ReplicatedStorage.Shared.Match.ShipRules)

local PlayerAttributes = MatchShared.PlayerAttributes
local CharacterAttributes = MatchShared.CharacterAttributes

local SEAT_SPACING = 3 -- studs between parked passengers inside the hull
local EJECT_DROP = 14 -- studs below the ship where jumpers appear
local LANDED_CHECK_INTERVAL = 0.5

local DropShip = {}
DropShip.__index = DropShip

type Passenger = {
	player: Player,
	character: Model,
	root: BasePart,
	squadId: number,
	seat: number,
}

type Skydiver = {
	player: Player,
	character: Model,
	root: BasePart,
	startedAt: number,
	overSince: number?, -- when this follower first strayed too far from its leader
}

function DropShip.new(folder: Folder, rng: Random, flightTime: number)
	local self = setmetatable({}, DropShip)
	self._folder = folder
	self._rng = rng
	self._flightTime = flightTime
	self._passengers = {} :: { [Player]: Passenger }
	self._skydivers = {} :: { [Player]: Skydiver }
	self._jumpmasters = {} :: { [number]: Player }
	self._connection = nil :: RBXScriptConnection?
	self._lastLandedCheck = 0
	self._finished = false
	self._lastHandOff = {} :: { [number]: number } -- squadId -> time of the last hand-off
	self.onLanded = nil :: ((Player) -> ())?
	self.onJumpmasterChanged = nil :: ((number, Player) -> ())? -- (squadId, new jumpmaster)
	self.onFormationLost = nil :: ((Player) -> ())? -- a follower was cut loose by the server
	return self
end

-- Picks a random line across the map and publishes it.
function DropShip:_planPath()
	local map = MatchConfig.Map
	local ship = MatchConfig.Ship
	local size = MatchConfig.studs(map.SizeMeters)
	local half = size / 2
	local angle = self._rng:NextNumber(0, math.pi * 2)
	local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local side = Vector3.new(-direction.Z, 0, direction.X)
	local offset = side * self._rng:NextNumber(-1, 1) * ship.MaxCenterOffset * half
	local halfLength = half * math.sqrt(2) * 0.85 + size * ship.Overhang
	local altitude = Vector3.new(0, MatchConfig.studs(ship.AltitudeMeters), 0)
	local center = map.Center + offset + altitude

	self.startPosition = center - direction * halfLength
	self.endPosition = center + direction * halfLength
	self.launchTime = Workspace:GetServerTimeNow()
	self.doorsOpenAt = self.launchTime + ship.DoorOpenDelay

	-- Auto-drop where the line leaves the map (with a margin), not at the far end of the
	-- overhang: a jump out there lands outside the map and the skydive is cut short.
	local limit = half * 0.92
	local lastInside = 0
	for step = 0, 200 do
		local alpha = step / 200
		local p = self.startPosition:Lerp(self.endPosition, alpha)
		if math.abs(p.X - map.Center.X) <= limit and math.abs(p.Z - map.Center.Z) <= limit then
			lastInside = alpha
		end
	end
	self.autoDropAt = self.launchTime + self._flightTime * lastInside

	local folder = self._folder
	folder:SetAttribute("ShipStart", self.startPosition)
	folder:SetAttribute("ShipEnd", self.endPosition)
	folder:SetAttribute("ShipLaunchTime", self.launchTime)
	folder:SetAttribute("ShipDuration", self._flightTime)
	folder:SetAttribute("ShipAutoDropAt", self.autoDropAt)
	folder:SetAttribute("ShipDoorsOpenAt", self.doorsOpenAt)
	folder:SetAttribute("ShipActive", true)
end

function DropShip:positionAt(now: number): CFrame
	local alpha = math.clamp((now - self.launchTime) / self._flightTime, 0, 1)
	local position = self.startPosition:Lerp(self.endPosition, alpha)
	return CFrame.lookAt(position, position + (self.endPosition - self.startPosition))
end

-- squads: list of { squadId, players }. The player flagged with the Jumpmaster
-- attribute (the last legend picker) leads; without a flag the first player does.
-- The jumpmaster is seated first.
function DropShip:launch(squads: { { squadId: number, players: { Player } } })
	self:_planPath()
	local seat = 0
	for _, squad in squads do
		for index, player in squad.players do
			if player:GetAttribute(PlayerAttributes.Jumpmaster) == true then
				table.remove(squad.players, index)
				table.insert(squad.players, 1, player)
				break
			end
		end
		for index, player in squad.players do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if character and root and root:IsA("BasePart") then
				seat += 1
				root.Anchored = true
				character:SetAttribute(CharacterAttributes.InShip, true)
				MovementHandoff.set(character, "Ship")
				player:SetAttribute(PlayerAttributes.Jumpmaster, index == 1)
				self._passengers[player] = {
					player = player,
					character = character,
					root = root,
					squadId = squad.squadId,
					seat = seat,
				}
				if index == 1 then
					self._jumpmasters[squad.squadId] = player
				end
			end
		end
		-- Everyone else follows their jumpmaster by default.
		local jumpmaster = self._jumpmasters[squad.squadId]
		for _, player in squad.players do
			local leader = if jumpmaster and player ~= jumpmaster then jumpmaster.UserId else 0
			player:SetAttribute(PlayerAttributes.FollowLeader, leader)
		end
	end

	self._connection = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

function DropShip:_step()
	local now = Workspace:GetServerTimeNow()
	local shipCFrame = self:positionAt(now)

	-- Park passengers inside the hull.
	local parts, cframes = {}, {}
	for _, passenger in self._passengers do
		if passenger.root.Parent then
			local x = ((passenger.seat - 1) % 6 - 2.5) * SEAT_SPACING
			local z = (((passenger.seat - 1) // 6) % 8 - 3.5) * SEAT_SPACING
			table.insert(parts, passenger.root)
			table.insert(cframes, shipCFrame * CFrame.new(x, 0, z))
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- End of the line: everyone out.
	if now >= self.autoDropAt then
		-- (the ship itself keeps flying to the end of its line)
		for player in self._passengers do
			self:_eject(player, now)
		end
		self._folder:SetAttribute("ShipActive", false)
	end

	if now - self._lastLandedCheck >= LANDED_CHECK_INTERVAL then
		self._lastLandedCheck = now
		self:_checkSkydivers(now)
	end

	if next(self._passengers) == nil and next(self._skydivers) == nil and now >= self.launchTime then
		self._finished = true
	end
end

function DropShip:_eject(player: Player, now: number)
	local passenger = self._passengers[player]
	if not passenger then
		return
	end
	self._passengers[player] = nil
	local character = passenger.character
	local root = passenger.root
	if not root.Parent then
		return
	end

	local shipCFrame = self:positionAt(now)
	local spread = Vector3.new(self._rng:NextNumber(-4, 4), 0, self._rng:NextNumber(-4, 4))
	root.CFrame = CFrame.new(shipCFrame.Position + Vector3.new(0, -EJECT_DROP, 0) + spread)
		* shipCFrame.Rotation
	root.Anchored = false
	local shipVelocity = (self.endPosition - self.startPosition) / self._flightTime
	root.AssemblyLinearVelocity = shipVelocity * 0.5
	pcall(function()
		root:SetNetworkOwner(player)
	end)

	character:SetAttribute(CharacterAttributes.InShip, false)
	character:SetAttribute(CharacterAttributes.Skydiving, true)
	MovementHandoff.set(character, "Skydive")
	self._skydivers[player] = { player = player, character = character, root = root, startedAt = now }
end

-- Ends a skydive and hands the character back to the movement controller.
function DropShip:finishSkydive(player: Player)
	local skydiver = self._skydivers[player]
	if not skydiver then
		return
	end
	self._skydivers[player] = nil
	local character = skydiver.character
	if character.Parent then
		character:SetAttribute(CharacterAttributes.Skydiving, false)
		MovementHandoff.set(character, nil)
	end
	player:SetAttribute(PlayerAttributes.FollowLeader, 0)
	if self.onLanded then
		self.onLanded(player)
	end
end

function DropShip:_checkSkydivers(now: number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local maxTime = MatchConfig.Skydive.MaxSkydiveTime
	for player, skydiver in self._skydivers do
		local root = skydiver.root
		if not root.Parent or player.Parent ~= Players then
			self._skydivers[player] = nil
			continue
		end
		params.FilterDescendantsInstances = { skydiver.character }
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params)
		local settled = hit ~= nil and math.abs(root.AssemblyLinearVelocity.Y) < 4
		if settled or now - skydiver.startedAt > maxTime then
			self:finishSkydive(player)
		else
			self:_checkFormation(skydiver, now)
		end
	end
end

-- A follower that stays too far from its leader is cut loose (stuck formation after lag).
function DropShip:_checkFormation(skydiver: Skydiver, now: number)
	local player = skydiver.player
	local leaderId = player:GetAttribute(PlayerAttributes.FollowLeader)
	if type(leaderId) ~= "number" or leaderId == 0 then
		skydiver.overSince = nil
		return
	end
	local leader = Players:GetPlayerByUserId(leaderId)
	local leaderDiver = leader and self._skydivers[leader]
	if not leaderDiver or not leaderDiver.root.Parent then
		skydiver.overSince = nil -- leader has landed: the formation target is frozen, nothing to check
		return
	end
	local skydive = MatchConfig.Skydive
	local gap = (skydiver.root.Position - leaderDiver.root.Position).Magnitude * MatchConfig.MetersPerStud
	local unlink, since = ShipRules.shouldUnlink(
		gap,
		skydiver.overSince,
		now,
		skydive.MaxFollowGapMeters,
		skydive.FollowGapGrace
	)
	skydiver.overSince = since
	if unlink then
		player:SetAttribute(PlayerAttributes.FollowLeader, 0)
		skydiver.overSince = nil
		if self.onFormationLost then
			self.onFormationLost(player)
		end
	end
end

-- ─── Requests from clients ─────────────────────────────────────────────────

function DropShip:requestJump(player: Player)
	local passenger = self._passengers[player]
	local now = Workspace:GetServerTimeNow()
	if not passenger or now < self.doorsOpenAt then
		return
	end
	local squadId = passenger.squadId
	if self._jumpmasters[squadId] == player then
		-- The jumpmaster takes every linked squadmate along.
		for other, otherPassenger in self._passengers do
			local linked = other:GetAttribute(PlayerAttributes.FollowLeader) == player.UserId
			if otherPassenger.squadId == squadId and (other == player or linked) then
				self:_eject(other, now)
			end
		end
	else
		player:SetAttribute(PlayerAttributes.FollowLeader, 0)
		self:_eject(player, now)
	end
end

function DropShip:requestHandOff(player: Player)
	local passenger = self._passengers[player]
	if not passenger or self._jumpmasters[passenger.squadId] ~= player then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now - (self._lastHandOff[passenger.squadId] or -math.huge) < MatchConfig.Ship.HandOffCooldown then
		return
	end
	-- Pass to the next squadmate (by squad slot) still aboard and linked.
	local linked = {}
	for other, otherPassenger in self._passengers do
		if
			other ~= player
			and otherPassenger.squadId == passenger.squadId
			and other:GetAttribute(PlayerAttributes.FollowLeader) == player.UserId
		then
			table.insert(
				linked,
				{ userId = other.UserId, slot = other:GetAttribute(PlayerAttributes.SquadSlot) or 0 }
			)
		end
	end
	local target = ShipRules.nextJumpmaster(linked, player:GetAttribute(PlayerAttributes.SquadSlot) or 0)
	local newLeader = target and Players:GetPlayerByUserId(target)
	if newLeader then
		self._lastHandOff[passenger.squadId] = now
		self:_setJumpmaster(passenger.squadId, newLeader)
	end
end

function DropShip:_setJumpmaster(squadId: number, newLeader: Player)
	local oldLeader = self._jumpmasters[squadId]
	self._jumpmasters[squadId] = newLeader
	newLeader:SetAttribute(PlayerAttributes.Jumpmaster, true)
	newLeader:SetAttribute(PlayerAttributes.FollowLeader, 0)
	for other, passenger in self._passengers do
		if passenger.squadId == squadId and other ~= newLeader then
			local wasLinked = oldLeader ~= nil
				and other:GetAttribute(PlayerAttributes.FollowLeader) == oldLeader.UserId
			if other == oldLeader or wasLinked then
				other:SetAttribute(PlayerAttributes.FollowLeader, newLeader.UserId)
			end
			if other == oldLeader then
				other:SetAttribute(PlayerAttributes.Jumpmaster, false)
			end
		end
	end
	if self.onJumpmasterChanged then
		self.onJumpmasterChanged(squadId, newLeader)
	end
end

function DropShip:requestBreakOff(player: Player)
	if player:GetAttribute(PlayerAttributes.Jumpmaster) == true then
		return
	end
	player:SetAttribute(PlayerAttributes.FollowLeader, 0)
end

-- A player left or died: if they were jumpmaster, pass the role on.
function DropShip:removePlayer(player: Player)
	local passenger = self._passengers[player]
	self._passengers[player] = nil
	self._skydivers[player] = nil
	if passenger and self._jumpmasters[passenger.squadId] == player then
		self._jumpmasters[passenger.squadId] = nil
		for other, otherPassenger in self._passengers do
			if otherPassenger.squadId == passenger.squadId then
				self:_setJumpmaster(passenger.squadId, other)
				break
			end
		end
	end
end

function DropShip:isFinished(): boolean
	return self._finished
end

function DropShip:destroy()
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for player in self._skydivers do
		self:finishSkydive(player)
	end
	self._passengers = {}
	self._folder:SetAttribute("ShipActive", false)
end

return DropShip
