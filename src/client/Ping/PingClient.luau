--[[
	PingClient

	Owns the client's view of all pings: prediction for your own, the server's
	confirmed records, replies, expiry and the public API other systems use.

	  PingClient.request(kind, pos, target?, wheel?) -> record?   place a ping (predicted at once)
	  PingClient.reply(record)                                    answer a squadmate's ping
	  PingClient.cancel(record)                                   remove your own ping
	  PingClient.requestAt(worldPos)                              future big-map: resolve Going/Item at a spot
	  PingClient.requestSystemLocal(kind, pos, label?)            local-only marker (tutorials, range)
	  PingClient.active() -> { Record }                           for minimap, compass, markers
	  PingClient.events.added / replied / removed / denied        signals (see makeSignal)
	  PingClient.changed                                          fires on any add / remove / update

	A record: { id, kind, pos, ownerUserId, squadId, createdAt, expiresAt, label?,
	itemId?, rarity?, category?, targetId?, replies = { [userIdText] = replyKind },
	quiet?, clientId?, predicted? }
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local PingSlots = require(ReplicatedStorage.Shared.Ping.PingSlots)

local player = Players.LocalPlayer

local function makeSignal()
	local listeners: { (...any) -> () } = {}
	return {
		Connect = function(_, callback: (...any) -> ())
			table.insert(listeners, callback)
			return {
				Disconnect = function()
					local index = table.find(listeners, callback)
					if index then
						table.remove(listeners, index)
					end
				end,
			}
		end,
		Fire = function(_, ...: any)
			for _, callback in table.clone(listeners) do
				task.spawn(callback, ...)
			end
		end,
	}
end

local PingClient = {}

PingClient.records = {} :: { [number]: any }
PingClient.changed = makeSignal()
PingClient.events = {
	added = makeSignal(), -- (record, isLocalPrediction)
	replied = makeSignal(), -- (record, replyUserId, replyKind)
	removed = makeSignal(), -- (record, reason)
	denied = makeSignal(), -- ()
}

local slots = PingSlots.new(PingConfig.Slots)
local clientCounter = 0
local localCounter = 0
local requestRemote: RemoteEvent? = nil
local started = false

local function now(): number
	return Workspace:GetServerTimeNow()
end

function PingClient.setting(name: string, default: any): any
	local value = player:GetAttribute(name)
	if value == nil then
		return default
	end
	return value
end

function PingClient.isMuted(userId: number): boolean
	return userId ~= player.UserId and player:GetAttribute(PingConfig.Settings.MutedPrefix .. userId) == true
end

function PingClient.active(): { any }
	local list = {}
	for _, record in PingClient.records do
		if not PingClient.isMuted(record.ownerUserId) then
			table.insert(list, record)
		end
	end
	table.sort(list, function(a, b)
		return a.createdAt < b.createdAt
	end)
	return list
end

local function drop(record: any, reason: string)
	if PingClient.records[record.id] ~= record then
		return
	end
	PingClient.records[record.id] = nil
	slots:remove(record.id)
	PingClient.events.removed:Fire(record, reason)
	PingClient.changed:Fire()
end

local function insert(record: any, isPrediction: boolean, silent: boolean?)
	PingClient.records[record.id] = record
	local kind = PingKinds.List[record.kind]
	if kind then
		for _, oldId in slots:add(record.ownerUserId, kind.slot, record.id) do
			local old = PingClient.records[oldId]
			if old then
				drop(old, "Replaced")
			end
		end
	end
	if not silent then
		PingClient.events.added:Fire(record, isPrediction)
	end
	PingClient.changed:Fire()
end

-- The predicted record for one of our client ids, if still waiting for the server.
local function predictedFor(clientId: number): any?
	for _, record in PingClient.records do
		if record.predicted and record.clientId == clientId then
			return record
		end
	end
	return nil
end

-- ─── Placing ────────────────────────────────────────────────────────────────

local function targetFacts(target: Instance?)
	if not target then
		return nil, nil, nil, nil
	end
	local label = target:GetAttribute("PingLabel")
	local rarity = target:GetAttribute("PingRarity")
	local category = target:GetAttribute("PingCategory")
	local itemId = target:GetAttribute("PingItemId")
	return if type(label) == "string" then label else nil,
		if type(rarity) == "number" then rarity else nil,
		if type(category) == "string" then category else nil,
		if type(itemId) == "string" then itemId else nil
end

function PingClient.request(kindId: string, pos: Vector3, target: Instance?, wheel: boolean?): any?
	local kind = PingKinds.get(kindId)
	if not kind or not requestRemote then
		return nil
	end
	clientCounter += 1
	local t = now()
	local label, rarity, category, itemId = targetFacts(if kind.target then target else nil)
	local record = {
		id = -clientCounter,
		kind = kind.id,
		pos = pos,
		ownerUserId = player.UserId,
		squadId = player:GetAttribute("SquadId") or 0,
		createdAt = t,
		expiresAt = t + kind.lifetime,
		label = label,
		rarity = rarity,
		category = category,
		itemId = itemId,
		replies = {},
		clientId = clientCounter,
		predicted = true,
		predictedAt = os.clock(),
	}
	insert(record, true)
	local payload: { [string]: any } = {
		op = "Place",
		kind = kind.id,
		pos = pos,
		wheel = wheel == true,
		clientId = clientCounter,
	}
	if kind.target and target then
		payload.target = target
	end
	requestRemote:FireServer(payload)
	return record
end

function PingClient.reply(record: any)
	if not requestRemote or record.id <= 0 or record.ownerUserId == player.UserId then
		return
	end
	requestRemote:FireServer({ op = "Reply", id = record.id })
end

function PingClient.cancel(record: any)
	if record.ownerUserId ~= player.UserId then
		return
	end
	if requestRemote and record.clientId then
		requestRemote:FireServer({ op = "Cancel", id = -record.clientId })
	end
	drop(record, "Cancelled")
end

function PingClient.requestSystemLocal(kindId: string, pos: Vector3, label: string?): any?
	local kind = PingKinds.get(kindId) or PingKinds.List.System
	localCounter += 1
	local t = now()
	local record = {
		id = -1000000 - localCounter,
		kind = kind.id,
		pos = pos,
		ownerUserId = 0,
		squadId = 0,
		createdAt = t,
		expiresAt = t + kind.lifetime,
		label = label,
		replies = {},
		localOnly = true,
	}
	insert(record, false)
	return record
end

function PingClient.requestAt(worldPos: Vector3): any?
	local PingTarget = require(script.Parent.PingTarget)
	local result = PingTarget.resolveAt(worldPos)
	if not result then
		return nil
	end
	return PingClient.request(result.kind, result.pos, result.target, false)
end

-- ─── Server events ──────────────────────────────────────────────────────────

local function onAdd(ping: any)
	if type(ping) ~= "table" or type(ping.id) ~= "number" then
		return
	end
	ping.replies = ping.replies or {}
	local existing = PingClient.records[ping.id]
	if existing then
		existing.replies = ping.replies
		existing.expiresAt = ping.expiresAt
		PingClient.changed:Fire()
		return
	end
	if ping.ownerUserId == player.UserId and ping.clientId then
		local predicted = predictedFor(ping.clientId)
		if predicted then
			-- Swap the prediction for the confirmed record without any sound or line.
			PingClient.records[predicted.id] = nil
			slots:remove(predicted.id)
			insert(ping, false, true)
			return
		end
		-- Our own record with no prediction (cancelled meanwhile, or squad refresh): keep quiet.
		insert(ping, false, true)
		return
	end
	insert(ping, false)
end

local function onUpdate(payload: any)
	local record = PingClient.records[payload.id]
	if not record then
		return
	end
	record.replies = payload.replies or record.replies
	record.expiresAt = payload.expiresAt or record.expiresAt
	local by = payload.replyBy
	if type(by) == "number" then
		local kind = record.replies[tostring(by)]
		PingClient.events.replied:Fire(record, by, kind)
	end
	PingClient.changed:Fire()
end

local function onRemove(payload: any)
	local record = PingClient.records[payload.id]
	if record then
		drop(record, payload.reason or "Removed")
	end
end

local function onAck(payload: any)
	if payload.id == nil and type(payload.clientId) == "number" then
		local record = predictedFor(payload.clientId)
		if record then
			drop(record, "Rejected")
			PingClient.events.denied:Fire()
		end
	end
end

local function onEvent(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.op == "Add" then
		onAdd(payload.ping)
	elseif payload.op == "Update" then
		onUpdate(payload)
	elseif payload.op == "Remove" then
		onRemove(payload)
	elseif payload.op == "Ack" then
		onAck(payload)
	end
end

function PingClient.start()
	if started then
		return
	end
	started = true
	local folder = ReplicatedStorage:WaitForChild(PingConfig.Remotes.Folder, 30)
	if not folder then
		warn("[Ping] remotes never appeared; pings are off")
		return
	end
	requestRemote = folder:WaitForChild(PingConfig.Remotes.Request) :: RemoteEvent
	local events = folder:WaitForChild(PingConfig.Remotes.Event) :: RemoteEvent
	events.OnClientEvent:Connect(onEvent)

	-- Hide markers at expiry even if a packet was lost; drop predictions nobody answered.
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.25 then
			return
		end
		accumulator = 0
		local t = now()
		local clock = os.clock()
		for _, record in table.clone(PingClient.records) do
			if record.expiresAt <= t then
				drop(record, "Expired")
			elseif record.predicted and clock - record.predictedAt > PingConfig.PredictionTimeout then
				drop(record, "Rejected")
			end
		end
	end)
end

PingClient.isReady = function(): boolean
	return requestRemote ~= nil
end

return PingClient
