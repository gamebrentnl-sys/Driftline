--[[
	PingService

	Server authority for pings (docs/specs/ping-system.md section 7, docs/PING.md).

	Clients send PingRequest { op = "Place" | "Reply" | "Cancel", ... }; every
	field is validated (PingValidation), the server assigns an id and an expiry
	and sends the ping ONLY to the pinger's squad through PingEvent. Enemy
	pings are static positions (never attached to a character). Label, item id,
	rarity and category are read from the server's own instance, never from
	the client.

	API for other server systems:
	  PingService.placeSystemPing(squadId, kind, pos, opts?) -> id
	  PingService.removePing(id, reason)
	  PingService.pingsForSquad(squadId) -> { Record }
	  PingService.start()
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local PingLines = require(ReplicatedStorage.Shared.Ping.PingLines)
local PingSlots = require(ReplicatedStorage.Shared.Ping.PingSlots)
local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local MatchShared = require(ReplicatedStorage.Shared.Match.MatchShared)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)
local PingValidation = require(script.Parent.PingValidation)

local PlayerAttributes = MatchShared.PlayerAttributes

export type Record = {
	id: number,
	kind: string,
	pos: Vector3,
	ownerUserId: number,
	squadId: number,
	createdAt: number,
	expiresAt: number,
	label: string?,
	itemId: string?,
	rarity: number?,
	category: string?,
	targetId: number?,
	replies: { [string]: string }, -- userId (as text) -> reply kind
	quiet: boolean?,
	clientId: number?,
	extended: boolean?,
}

local PingService = {}

local pings: { [number]: Record } = {}
local targets: { [number]: Instance } = {} -- ping id -> target (server only)
local connections: { [number]: { RBXScriptConnection } } = {}
local slots = PingSlots.new(PingConfig.Slots)
local byClient: { [number]: { [number]: number } } = {} -- userId -> clientId -> id
local clientOrder: { [number]: { number } } = {}
local placeLimiter = RemoteGuard.newLimiter(PingConfig.Rate.PerSecond, PingConfig.Rate.Burst)
local replyLimiter = RemoteGuard.newLimiter(PingConfig.Rate.ReplyPerSecond, PingConfig.Rate.ReplyBurst)
local recentPlaces: { [number]: { number } } = {}
local quietUntil: { [number]: number } = {}
local nextId = 0
local nextTargetId = 0
local requestRemote: RemoteEvent
local eventRemote: RemoteEvent
local started = false

-- ─── Helpers ────────────────────────────────────────────────────────────────

local function squadOf(player: Player): number
	local value = player:GetAttribute(PlayerAttributes.SquadId)
	return if type(value) == "number" then value else 0
end

local function allowSolo(): boolean
	if PingConfig.AllowSoloPings ~= nil then
		return PingConfig.AllowSoloPings
	end
	return MatchConfig.isDebug()
end

-- Everyone who may see pings of this squad. Squad 0 (debug solo) never shares.
local function recipients(squadId: number, owner: Player?): { Player }
	local list = {}
	if squadId == 0 then
		if owner then
			table.insert(list, owner)
		end
		return list
	end
	for _, player in Players:GetPlayers() do
		if squadOf(player) == squadId then
			table.insert(list, player)
		end
	end
	return list
end

local function send(list: { Player }, payload: any)
	for _, player in list do
		eventRemote:FireClient(player, payload)
	end
end

local function ownerPlayer(record: Record): Player?
	return Players:GetPlayerByUserId(record.ownerUserId)
end

local function recipientsOf(record: Record): { Player }
	return recipients(record.squadId, ownerPlayer(record))
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function playerFacts(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local downed = character ~= nil and character:GetAttribute(PingConfig.Attributes.Downed) == true
	local alive = humanoid ~= nil and humanoid.Health > 0
	local skydiving = character ~= nil
		and (
			character:GetAttribute(PingConfig.Attributes.Skydiving) == true
			or character:GetAttribute(PingConfig.Attributes.InShip) == true
		)
	local rootPos = if root and root:IsA("BasePart") then root.Position else nil
	return {
		character = character,
		alive = alive,
		downed = downed,
		skydiving = skydiving,
		rootPos = rootPos,
		headPos = if rootPos then rootPos + Vector3.new(0, 1.5, 0) else nil,
	}
end

-- A match that is over accepts no new pings.
local function matchEnding(): boolean
	local folder = ReplicatedStorage:FindFirstChild(MatchShared.FOLDER_NAME)
	return folder ~= nil and folder:GetAttribute("State") == MatchShared.States.Ending
end

-- ─── Targets ────────────────────────────────────────────────────────────────

-- The nearest tagged ancestor (max 6 levels, including the instance itself).
local function taggedAncestor(instance: Instance): Instance?
	local node: Instance? = instance
	for _ = 0, 6 do
		if not node or node == Workspace then
			return nil
		end
		if CollectionService:HasTag(node, PingConfig.Attributes.Tag) then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function resolveTarget(instance: Instance): { pos: Vector3, pingKind: string, instance: Instance }?
	if not instance:IsDescendantOf(Workspace) then
		return nil
	end
	local tagged = taggedAncestor(instance)
	if not tagged or not tagged:IsA("PVInstance") then
		return nil
	end
	if tagged:GetAttribute(PingConfig.Attributes.Hidden) == true then
		return nil
	end
	local kind = tagged:GetAttribute("PingKind")
	if type(kind) ~= "string" then
		return nil
	end
	return { pos = tagged:GetPivot().Position, pingKind = kind, instance = tagged }
end

-- The loot catalogue knows what an item is; used when the object has no PingCategory.
local CATEGORY_OF_KIND = {
	Weapon = "Weapon",
	Ammo = "Ammo",
	Heal = "Heal",
	Shield = "Armor",
	Armor = "Armor",
	Backpack = "Armor",
	Attachment = "Attachment",
}

local function categoryOfItem(itemId: string): string?
	local catalog = ReplicatedStorage.Shared:FindFirstChild("Loot")
	local module = catalog and catalog:FindFirstChild("ItemCatalog")
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, ItemCatalog = pcall(require, module)
	if not ok or type(ItemCatalog) ~= "table" or not ItemCatalog.Items then
		return nil
	end
	local def = ItemCatalog.Items[itemId]
	return if def then (CATEGORY_OF_KIND[def.Kind] or "Other") else nil
end

-- ─── Records ────────────────────────────────────────────────────────────────

local function dropConnections(id: number)
	local list = connections[id]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		connections[id] = nil
	end
end

function PingService.removePing(id: number, reason: string)
	local record = pings[id]
	if not record then
		return
	end
	local list = recipientsOf(record)
	pings[id] = nil
	targets[id] = nil
	slots:remove(id)
	dropConnections(id)
	local perPlayer = byClient[record.ownerUserId]
	if perPlayer and record.clientId and perPlayer[record.clientId] == id then
		perPlayer[record.clientId] = nil
	end
	send(list, { op = "Remove", id = id, reason = reason })
end

local function addRecord(record: Record, target: Instance?)
	pings[record.id] = record
	local evicted = slots:add(record.ownerUserId, PingKinds.List[record.kind].slot, record.id)
	for _, oldId in evicted do
		PingService.removePing(oldId, "Replaced")
	end
	if target then
		targets[record.id] = target
		local id = record.id
		local list = {}
		table.insert(
			list,
			target.AncestryChanged:Connect(function()
				if not target:IsDescendantOf(Workspace) then
					PingService.removePing(id, "ItemGone")
				end
			end)
		)
		table.insert(
			list,
			target:GetAttributeChangedSignal(PingConfig.Attributes.Hidden):Connect(function()
				if target:GetAttribute(PingConfig.Attributes.Hidden) == true then
					PingService.removePing(id, "ItemGone")
				end
			end)
		)
		connections[id] = list
	end
	send(recipientsOf(record), { op = "Add", ping = record })
end

local function newId(): number
	nextId += 1
	return nextId
end

local function rememberClientId(userId: number, clientId: number, id: number)
	local map = byClient[userId]
	if not map then
		map = {}
		byClient[userId] = map
		clientOrder[userId] = {}
	end
	map[clientId] = id
	local order = clientOrder[userId]
	table.insert(order, clientId)
	while #order > PingConfig.MaxClientIds do
		map[table.remove(order, 1) :: number] = nil
	end
end

-- Pings placed in a burst past PingConfig.Spam get `quiet` (no voice, soft click).
local function isQuiet(userId: number, t: number): boolean
	local list = recentPlaces[userId]
	if not list then
		list = {}
		recentPlaces[userId] = list
	end
	table.insert(list, t)
	local spam = PingConfig.Spam
	while #list > 0 and t - list[1] > spam.Window do
		table.remove(list, 1)
	end
	if #list > spam.Count then
		quietUntil[userId] = t + spam.QuietFor
	end
	return (quietUntil[userId] or 0) > t
end

-- ─── Requests ───────────────────────────────────────────────────────────────

local function handlePlace(player: Player, payload: any)
	if not placeLimiter:allow(player) then
		RemoteGuard.reject(player, "PingRequest", "rate")
		eventRemote:FireClient(
			player,
			{ op = "Ack", clientId = if type(payload.clientId) == "number" then payload.clientId else 0 }
		)
		return
	end
	local facts = playerFacts(player)
	local clientId = if type(payload.clientId) == "number" then payload.clientId else 0
	if not facts.headPos then
		RemoteGuard.reject(player, "PingRequest", "no character")
		eventRemote:FireClient(player, { op = "Ack", clientId = clientId })
		return
	end
	local ctx = {
		alive = facts.alive,
		downed = facts.downed,
		skydiving = facts.skydiving,
		matchEnding = matchEnding(),
		squadId = squadOf(player),
		allowSolo = allowSolo(),
		headPos = facts.headPos,
		resolveTarget = resolveTarget,
	}
	local clean, reason = PingValidation.validatePlace(payload, ctx)
	if not clean then
		RemoteGuard.reject(player, "PingRequest", reason or "invalid")
		eventRemote:FireClient(player, { op = "Ack", clientId = clientId })
		return
	end

	local kind = PingKinds.List[clean.kind]
	local t = now()
	local record: Record = {
		id = newId(),
		kind = kind.id,
		pos = if kind.atOwner then facts.rootPos :: Vector3 else clean.pos,
		ownerUserId = player.UserId,
		squadId = ctx.squadId,
		createdAt = t,
		expiresAt = t + kind.lifetime,
		replies = {},
		quiet = isQuiet(player.UserId, t),
		clientId = clean.clientId,
	}
	local target = nil
	if clean.targetInfo then
		target = clean.targetInfo.instance :: Instance
		local info = target :: Instance
		local label = info:GetAttribute("PingLabel")
		record.label = PingLines.sanitize(label, PingConfig.LabelMaxLength)
		local itemId = info:GetAttribute("PingItemId")
		record.itemId = if type(itemId) == "string" then string.sub(itemId, 1, 48) else nil
		local rarity = info:GetAttribute("PingRarity")
		record.rarity = if type(rarity) == "number" then math.clamp(math.floor(rarity), 0, 4) else nil
		local category = info:GetAttribute("PingCategory")
		record.category = if type(category) == "string" then string.sub(category, 1, 16) else nil
		if not record.category and record.itemId then
			record.category = categoryOfItem(record.itemId)
		end
		record.pos = clean.targetInfo.pos
		-- Clients find the object by this number (attribute on the target).
		local targetId = info:GetAttribute(PingConfig.Attributes.TargetId)
		if type(targetId) ~= "number" then
			nextTargetId += 1
			targetId = nextTargetId
			info:SetAttribute(PingConfig.Attributes.TargetId, targetId)
		end
		record.targetId = targetId
	end
	rememberClientId(player.UserId, clean.clientId, record.id)
	addRecord(record, target)
	eventRemote:FireClient(player, { op = "Ack", clientId = clean.clientId, id = record.id })
end

local function handleReply(player: Player, payload: any)
	if not replyLimiter:allow(player) then
		RemoteGuard.reject(player, "PingRequest", "reply rate")
		return
	end
	local facts = playerFacts(player)
	local id, reason = PingValidation.validateReply(payload, {
		getPing = function(pingId)
			return pings[pingId]
		end,
		now = now(),
		squadId = squadOf(player),
		userId = player.UserId,
		alive = facts.alive,
		downed = facts.downed,
	})
	if not id then
		RemoteGuard.reject(player, "PingRequest", reason or "reply")
		return
	end
	local record = pings[id]
	record.replies[tostring(player.UserId)] = PingKinds.ReplyFor[record.kind] or "OnIt"
	if not record.extended then
		record.extended = true
		record.expiresAt += PingConfig.ReplyExtend
	end
	send(recipientsOf(record), {
		op = "Update",
		id = id,
		replies = record.replies,
		expiresAt = record.expiresAt,
		replyBy = player.UserId,
	})
end

local function handleCancel(player: Player, payload: any)
	if not replyLimiter:allow(player) then
		RemoteGuard.reject(player, "PingRequest", "cancel rate")
		return
	end
	local id, reason = PingValidation.validateCancel(payload, {
		getPing = function(pingId)
			return pings[pingId]
		end,
		byClientId = function(clientId)
			local map = byClient[player.UserId]
			return if map then map[clientId] else nil
		end,
		userId = player.UserId,
	})
	if not id then
		RemoteGuard.reject(player, "PingRequest", reason or "cancel")
		return
	end
	PingService.removePing(id, "Cancelled")
end

local function onRequest(player: Player, payload: any)
	local op, reason = PingValidation.opOf(payload)
	if not op then
		RemoteGuard.reject(player, "PingRequest", reason or "invalid")
		return
	end
	if op == "Place" then
		handlePlace(player, payload)
	elseif op == "Reply" then
		handleReply(player, payload)
	else
		handleCancel(player, payload)
	end
end

-- ─── Public API ─────────────────────────────────────────────────────────────

function PingService.pingsForSquad(squadId: number): { Record }
	local list = {}
	for _, record in pings do
		if record.squadId == squadId then
			table.insert(list, record)
		end
	end
	return list
end

function PingService.placeSystemPing(
	squadId: number,
	kind: string,
	pos: Vector3,
	opts: { label: string?, lifetime: number?, ownerUserId: number? }?
): number
	local definition = PingKinds.get(kind) or PingKinds.List.System
	local t = now()
	local options = opts or {}
	local record: Record = {
		id = newId(),
		kind = definition.id,
		pos = pos,
		ownerUserId = options.ownerUserId or 0,
		squadId = squadId,
		createdAt = t,
		expiresAt = t + (options.lifetime or definition.lifetime),
		label = if options.label then PingLines.sanitize(options.label, PingConfig.LabelMaxLength) else nil,
		replies = {},
	}
	addRecord(record, nil)
	return record.id
end

-- ─── Lifecycle ──────────────────────────────────────────────────────────────

local function sendSquadPings(player: Player)
	local squadId = squadOf(player)
	if squadId == 0 then
		return
	end
	for _, record in PingService.pingsForSquad(squadId) do
		eventRemote:FireClient(player, { op = "Add", ping = record })
	end
end

local function removeAllOf(userId: number, reason: string)
	for _, id in slots:idsOf(userId) do
		PingService.removePing(id, reason)
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal(PlayerAttributes.SquadId):Connect(function()
		-- Squad changes happen in the lobby: nothing carries over.
		removeAllOf(player.UserId, "Reset")
		sendSquadPings(player)
	end)
	player:GetAttributeChangedSignal(PlayerAttributes.MatchAlive):Connect(function()
		-- Became a spectator: refresh the list of markers of the squad.
		if player:GetAttribute(PlayerAttributes.MatchAlive) == false then
			sendSquadPings(player)
		end
	end)
	sendSquadPings(player)
end

local function clearAll()
	for id in table.clone(pings) do
		PingService.removePing(id, "Reset")
	end
	table.clear(recentPlaces)
	table.clear(quietUntil)
end

local function sweep()
	local t = now()
	for id, record in table.clone(pings) do
		if record.expiresAt <= t then
			PingService.removePing(id, "Expired")
		end
	end
end

function PingService.start()
	if started then
		return
	end
	started = true

	local folder = ReplicatedStorage:FindFirstChild(PingConfig.Remotes.Folder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = PingConfig.Remotes.Folder
		folder.Parent = ReplicatedStorage
	end
	requestRemote = Instance.new("RemoteEvent")
	requestRemote.Name = PingConfig.Remotes.Request
	requestRemote.Parent = folder
	eventRemote = Instance.new("RemoteEvent")
	eventRemote.Name = PingConfig.Remotes.Event
	eventRemote.Parent = folder

	requestRemote.OnServerEvent:Connect(onRequest)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		removeAllOf(player.UserId, "Cancelled")
		slots:forgetOwner(player.UserId)
		placeLimiter:forget(player)
		replyLimiter:forget(player)
		byClient[player.UserId] = nil
		clientOrder[player.UserId] = nil
		recentPlaces[player.UserId] = nil
		quietUntil[player.UserId] = nil
		RemoteGuard.forgetPlayer(player)
	end)

	task.spawn(function()
		while true do
			task.wait(PingConfig.SweepInterval)
			sweep()
		end
	end)

	-- Match reset (back to Waiting) clears every ping.
	task.spawn(function()
		local matchFolder = ReplicatedStorage:WaitForChild(MatchShared.FOLDER_NAME, 60)
		if not matchFolder then
			return
		end
		local last = matchFolder:GetAttribute("State")
		matchFolder:GetAttributeChangedSignal("State"):Connect(function()
			local state = matchFolder:GetAttribute("State")
			if state == MatchShared.States.Waiting and last ~= state then
				clearAll()
			end
			last = state
		end)
	end)
end

-- Exposed for tests and the security self-test.
PingService._onRequest = onRequest

return PingService
