--[[
	PingValidation

	Pure checks for what a client sends to PingRequest (no engine state read
	here: the service passes everything it knows in `ctx`). Returns the cleaned
	request, or nil and a short reason (for RemoteGuard.reject).

	Place  { op, kind, pos, normal?, target?, wheel?, clientId }
	Reply  { op, id }
	Cancel { op, id }   -- id < 0 means "my prediction with clientId = -id"

	ctx for validatePlace:
	  alive, downed, skydiving, matchEnding : boolean
	  squadId : number
	  allowSolo : boolean
	  headPos : Vector3
	  resolveTarget : (Instance) -> { pos: Vector3, pingKind: string }?
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)
local RemoteGuard = require(script.Parent.Parent.Security.RemoteGuard)

local PingValidation = {}

local OPS = { Place = true, Reply = true, Cancel = true }
local MAX_KEYS = 10

local function keysOk(payload: any): boolean
	local count = 0
	for key in payload do
		count += 1
		if count > MAX_KEYS or type(key) ~= "string" then
			return false
		end
	end
	return true
end

-- Shared first step: payload is a small table with a known op. Returns op or nil, reason.
function PingValidation.opOf(payload: any): (string?, string?)
	if type(payload) ~= "table" or not keysOk(payload) then
		return nil, "payload shape"
	end
	local op = payload.op
	if type(op) ~= "string" or not OPS[op] then
		return nil, "unknown op"
	end
	return op, nil
end

export type Place = {
	kind: string,
	pos: Vector3,
	clientId: number,
	target: Instance?,
	targetInfo: any?,
	wheel: boolean,
}

function PingValidation.validatePlace(payload: any, ctx: any): (Place?, string?)
	if not RemoteGuard.isInteger(payload.clientId, 1, 2 ^ 31) then
		return nil, "clientId"
	end
	if not RemoteGuard.isShortString(payload.kind, 24) or not PingKinds.isClientKind(payload.kind) then
		return nil, "unknown kind"
	end
	local kind = PingKinds.get(payload.kind) :: PingKinds.Kind
	if not RemoteGuard.isFiniteVector(payload.pos, 1e5) then
		return nil, "position"
	end
	if payload.wheel ~= nil and type(payload.wheel) ~= "boolean" then
		return nil, "wheel flag"
	end
	if payload.normal ~= nil and not RemoteGuard.isFiniteVector(payload.normal, 10) then
		return nil, "normal"
	end
	if payload.target ~= nil and typeof(payload.target) ~= "Instance" then
		return nil, "target type"
	end

	-- Player state
	if ctx.matchEnding then
		return nil, "match ending"
	end
	if not ctx.alive and not ctx.downed then
		return nil, "not alive"
	end
	if ctx.squadId == 0 and not ctx.allowSolo then
		return nil, "no squad"
	end

	-- The kind must belong to the player's current wheel context.
	local context = PingKinds.contextFor(ctx.downed, ctx.skydiving)
	if not kind.contexts[context] then
		-- Taps on the ground are allowed while skydiving? No: only the skydive wheel kinds.
		return nil, "kind not allowed in " .. context
	end

	-- Distance from the server's view of the player's head.
	if not kind.atOwner then
		local limit = (if ctx.skydiving then PingConfig.MaxDistanceSkydive else PingConfig.MaxDistance)
			+ PingConfig.PositionSlack
		if (payload.pos - ctx.headPos).Magnitude > limit then
			return nil, "too far"
		end
	end

	-- Targets: object kinds need a tagged object near the position; its own attributes decide everything.
	local targetInfo = nil
	if kind.target then
		if payload.target == nil then
			return nil, "missing target"
		end
		targetInfo = ctx.resolveTarget(payload.target)
		if not targetInfo then
			return nil, "target not pingable"
		end
		if PingKinds.ForTargetKind[targetInfo.pingKind] ~= kind.id then
			return nil, "target kind mismatch"
		end
		if (targetInfo.pos - payload.pos).Magnitude > PingConfig.TargetSlack then
			return nil, "target far from position"
		end
		if (targetInfo.pos - ctx.headPos).Magnitude > PingConfig.MaxDistance + PingConfig.PositionSlack then
			return nil, "target too far"
		end
	end

	return {
		kind = kind.id,
		pos = payload.pos,
		clientId = payload.clientId,
		target = if kind.target then payload.target else nil,
		targetInfo = targetInfo,
		wheel = payload.wheel == true,
	},
		nil
end

-- Reply: { op, id } for a ping of the same squad that is not the player's own and not expired.
function PingValidation.validateReply(payload: any, ctx: any): (number?, string?)
	if not RemoteGuard.isInteger(payload.id, 1, 2 ^ 31) then
		return nil, "id"
	end
	local ping = ctx.getPing(payload.id)
	if not ping then
		return nil, "unknown ping"
	end
	if ping.expiresAt <= ctx.now then
		return nil, "expired"
	end
	if ctx.squadId == 0 or ping.squadId ~= ctx.squadId then
		return nil, "other squad"
	end
	if ping.ownerUserId == ctx.userId then
		return nil, "own ping"
	end
	if not ctx.alive and not ctx.downed then
		-- Spectators receive pings but may not answer them.
		return nil, "not alive"
	end
	return payload.id, nil
end

-- Cancel: only the owner can cancel. id < 0 refers to a prediction by client id.
function PingValidation.validateCancel(payload: any, ctx: any): (number?, string?)
	if not RemoteGuard.isInteger(payload.id, -(2 ^ 31), 2 ^ 31) or payload.id == 0 then
		return nil, "id"
	end
	local id = payload.id
	if id < 0 then
		local real = ctx.byClientId(-id)
		if not real then
			return nil, "unknown prediction"
		end
		id = real
	end
	local ping = ctx.getPing(id)
	if not ping then
		return nil, "unknown ping"
	end
	if ping.ownerUserId ~= ctx.userId then
		return nil, "not owner"
	end
	return id, nil
end

return PingValidation
