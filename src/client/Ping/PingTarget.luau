--[[
	PingTarget

	Works out what a ping should mean from what is under the crosshair
	(docs/specs/ping-system.md section 6):

	  enemy character           -> Enemy at the hit point
	  squadmate                 -> nothing (reserved by PingConfig.PingSquadmates)
	  tagged DriftlinePingable  -> Item / DeathBox / Door / Bin / Banner / Beacon
	  anything else             -> Going on the surface
	  sky                       -> Going on the ground below a point 400 studs ahead

	resolve() returns { kind, pos, target? } or nil plus a reason
	("squadmate", "nothing").
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PingConfig = require(ReplicatedStorage.Shared.Ping.PingConfig)
local PingKinds = require(ReplicatedStorage.Shared.Ping.PingKinds)

local player = Players.LocalPlayer

local PingTarget = {}

export type Result = { kind: string, pos: Vector3, target: Instance? }

local TAG = PingConfig.Attributes.Tag
local cache: { [Instance]: boolean } = {}
local cacheCount = 0
local started = false

function PingTarget.start()
	if started then
		return
	end
	started = true
	for _, instance in CollectionService:GetTagged(TAG) do
		cache[instance] = true
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance)
		cache[instance] = true
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		cache[instance] = nil
	end)
end

local function raycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignore: { Instance } = {}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(ignore, camera) -- viewmodel and arms live under the camera
	end
	for _, name in { "DriftlineClientFx", "DriftlineRingView" } do
		local node = Workspace:FindFirstChild(name)
		if node then
			table.insert(ignore, node)
		end
	end
	for _, decor in CollectionService:GetTagged("DriftlineDecor") do
		table.insert(ignore, decor)
	end
	params.FilterDescendantsInstances = ignore
	return params
end

local function pingableFor(instance: Instance): (Instance?, string?)
	local node: Instance? = instance
	for _ = 0, 6 do
		if not node or node == Workspace then
			return nil, nil
		end
		if CollectionService:HasTag(node, TAG) and node:IsA("PVInstance") then
			if node:GetAttribute(PingConfig.Attributes.Hidden) == true then
				return nil, nil
			end
			local kind = PingKinds.ForTargetKind[node:GetAttribute("PingKind")]
			if kind then
				return node, kind
			end
			return nil, nil
		end
		node = node.Parent
	end
	return nil, nil
end

local function characterModelOf(instance: Instance): Model?
	local node: Instance? = instance
	while node and node ~= Workspace do
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function squadOfPlayer(other: Player): number
	local value = other:GetAttribute("SquadId")
	return if type(value) == "number" then value else 0
end

-- "Enemy", "Squadmate" or nil (not a character we care about).
local function classify(model: Model): string?
	if model == player.Character then
		return nil
	end
	local mine = squadOfPlayer(player)
	local other = Players:GetPlayerFromCharacter(model)
	if other then
		local theirs = squadOfPlayer(other)
		if mine ~= 0 and theirs == mine then
			return "Squadmate"
		end
		if mine == 0 and theirs == 0 then
			return nil -- lobby: nobody is an enemy yet
		end
		return "Enemy"
	end
	-- Dummies and other non-player humanoids: enemy unless they carry our squad id.
	local attribute = model:GetAttribute("SquadId")
	if type(attribute) == "number" and attribute ~= 0 and attribute == mine then
		return "Squadmate"
	end
	return "Enemy"
end

-- A pingable object within ItemSnapRadius of `point`, near the camera.
local function snapToPingable(point: Vector3, cameraPos: Vector3): (Instance?, string?)
	local best, bestKind, bestDistance = nil, nil, PingConfig.ItemSnapRadius
	local checked = 0
	for instance in cache do
		checked += 1
		if checked > 256 then
			break
		end
		if instance:IsA("PVInstance") and instance:IsDescendantOf(Workspace) then
			local pivot = instance:GetPivot().Position
			if (pivot - cameraPos).Magnitude <= PingConfig.ItemSnapMaxCamera then
				local distance = (pivot - point).Magnitude
				if distance < bestDistance then
					local node, kind = pingableFor(instance)
					if node and kind then
						best, bestKind, bestDistance = node, kind, distance
					end
				end
			end
		end
	end
	return best, bestKind
end

local function fromHit(hit: RaycastResult, cameraPos: Vector3): (Result?, string?)
	local model = characterModelOf(hit.Instance)
	if model then
		local class = classify(model)
		if class == "Enemy" then
			return { kind = "Enemy", pos = hit.Position }, nil
		elseif class == "Squadmate" and not PingConfig.PingSquadmates then
			return nil, "squadmate"
		end
	end
	local node, kind = pingableFor(hit.Instance)
	if not node then
		node, kind = snapToPingable(hit.Position, cameraPos)
	end
	if node and kind then
		return { kind = kind, pos = node:GetPivot().Position, target = node }, nil
	end
	return { kind = "Going", pos = hit.Position + hit.Normal * 0.5 }, nil
end

function PingTarget.resolve(): (Result?, string?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil, "nothing"
	end
	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector
	local params = raycastParams()
	local hit = Workspace:Raycast(origin, direction * PingConfig.MaxDistance, params)
	if hit then
		return fromHit(hit, origin)
	end
	-- Sky: look at the ground below a point ahead.
	local ahead = origin + direction * PingConfig.SkyDistance
	local down = Workspace:Raycast(ahead, Vector3.new(0, -PingConfig.MaxDistance, 0), params)
	if down then
		return { kind = "Going", pos = down.Position + down.Normal * 0.5 }, nil
	end
	return nil, "nothing"
end

-- For a spot given by the map: a pingable object there, or Going on the spot.
function PingTarget.resolveAt(worldPos: Vector3): Result?
	local node, kind = snapToPingable(worldPos, worldPos)
	if node and kind then
		return { kind = kind, pos = node:GetPivot().Position, target = node }
	end
	return { kind = "Going", pos = worldPos }
end

return PingTarget
