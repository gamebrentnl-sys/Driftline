--[[
	Deployables

	Server-owned objects that abilities leave in the world (gates, posts,
	darts, walls). Every deployable is a Model with:
	  - attributes DeployableKind, OwnerUserId, SquadId, Health, MaxHealth, ExpiresAt
	  - the CollectionService tag DriftlineDeployable
	so gunplay, scans and EMP-style abilities can find and damage them without
	knowing which legend made them.

	Gunplay hook: call Deployables.damage(model, amount) when a bullet hits a
	part inside a tagged model (or simply lower its Health attribute; both work).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local AbilityConfig = require(game:GetService("ReplicatedStorage").Shared.Abilities.AbilityConfig)

local Attr = AbilityConfig.Attr
local TAG = AbilityConfig.Tags.Deployable

local Deployables = {}

export type SpawnOptions = {
	owner: Player,
	squad: string,
	kind: string,
	model: Model,
	health: number,
	lifetime: number,
	maxActive: number?,
	onRemoved: ((reason: string) -> ())?,
}

type Entry = {
	model: Model,
	owner: Player,
	kind: string,
	spawnedAt: number,
	onRemoved: ((reason: string) -> ())?,
	connections: { RBXScriptConnection },
}

local entries: { [Model]: Entry } = {}

local folder: Folder? = nil
local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = workspace:FindFirstChild("DriftlineDeployables")
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "DriftlineDeployables"
	newFolder.Parent = workspace
	folder = newFolder
	return newFolder
end

function Deployables.remove(model: Model, reason: string)
	local entry = entries[model]
	if not entry then
		return
	end
	entries[model] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	if entry.onRemoved then
		task.spawn(entry.onRemoved, reason)
	end
	model:Destroy()
end

function Deployables.isAlive(model: Model): boolean
	return entries[model] ~= nil
end

function Deployables.getOwned(owner: Player, kind: string?): { Model }
	local list = {}
	for model, entry in entries do
		if entry.owner == owner and (kind == nil or entry.kind == kind) then
			table.insert(list, model)
		end
	end
	table.sort(list, function(a, b)
		return entries[a].spawnedAt < entries[b].spawnedAt
	end)
	return list
end

function Deployables.ownerOf(model: Model): Player?
	local entry = entries[model]
	return entry and entry.owner
end

-- The deployable model that `instance` belongs to, if any.
function Deployables.fromPart(instance: Instance?): Model?
	local current = instance
	while current and current ~= workspace do
		if current:IsA("Model") and entries[current :: Model] then
			return current :: Model
		end
		current = current.Parent
	end
	return nil
end

function Deployables.damage(model: Model, amount: number)
	if not entries[model] then
		return
	end
	local health = model:GetAttribute(Attr.Health)
	if type(health) == "number" then
		model:SetAttribute(Attr.Health, health - amount)
	end
end

function Deployables.spawn(options: SpawnOptions): Model
	local model = options.model
	local owner = options.owner

	-- Over the limit: the oldest one of this kind goes away (Apex behaviour).
	if options.maxActive then
		local owned = Deployables.getOwned(owner, options.kind)
		while #owned >= options.maxActive do
			Deployables.remove(table.remove(owned, 1) :: Model, "Replaced")
		end
	end

	model:SetAttribute(Attr.DeployableKind, options.kind)
	model:SetAttribute(Attr.OwnerUserId, owner.UserId)
	model:SetAttribute(Attr.SquadId, options.squad)
	model:SetAttribute(Attr.MaxHealth, options.health)
	model:SetAttribute(Attr.Health, options.health)
	model:SetAttribute(Attr.ExpiresAt, workspace:GetServerTimeNow() + options.lifetime)
	model.Parent = getFolder()
	CollectionService:AddTag(model, TAG)

	local entry: Entry = {
		model = model,
		owner = owner,
		kind = options.kind,
		spawnedAt = os.clock(),
		onRemoved = options.onRemoved,
		connections = {},
	}
	entries[model] = entry

	table.insert(
		entry.connections,
		model:GetAttributeChangedSignal(Attr.Health):Connect(function()
			local health = model:GetAttribute(Attr.Health)
			if type(health) == "number" and health <= 0 then
				Deployables.remove(model, "Destroyed")
			end
		end)
	)
	task.delay(options.lifetime, function()
		if entries[model] == entry then
			Deployables.remove(model, "Expired")
		end
	end)
	return model
end

-- Owner left the game: clean up their stuff.
Players.PlayerRemoving:Connect(function(player)
	for _, model in Deployables.getOwned(player) do
		Deployables.remove(model, "OwnerLeft")
	end
end)

return Deployables
