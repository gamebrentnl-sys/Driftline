--[[
	Dummies (debug only)

	Standing stand-in squads for the short-match debug mode, so one person can
	test a full match in Studio: the ring damages and eliminates them like
	players, which exercises placements and the champion screen.

	Each dummy is a simple anchored block figure with a Humanoid. They do not move
	or shoot.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MatchConfig = require(ReplicatedStorage.Shared.Match.MatchConfig)
local TrainingFrame = require(ReplicatedStorage.Shared.Characters.TrainingFrame)

local Dummies = {}

local FOLDER_NAME = "DriftlineDummies"
local SQUAD_COLORS = {
	Color3.fromRGB(220, 90, 80),
	Color3.fromRGB(80, 160, 220),
	Color3.fromRGB(230, 190, 70),
	Color3.fromRGB(150, 220, 110),
	Color3.fromRGB(190, 120, 220),
	Color3.fromRGB(240, 150, 70),
}

local function folder(): Folder
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = FOLDER_NAME
	newFolder.Parent = Workspace
	return newFolder
end

local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder() }
	local hit = Workspace:Raycast(position + Vector3.new(0, 600, 0), Vector3.new(0, -1200, 0), params)
	return if hit then hit.Position else position
end

local function makeDummy(name: string, position: Vector3, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = name

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 5, 1.2)
	root.Anchored = true
	root.Color = color
	root.CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0))
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.4, 1.4, 1.4)
	head.Anchored = true
	head.Color = Color3.fromRGB(235, 220, 200)
	head.CFrame = root.CFrame * CFrame.new(0, 3.2, 0)
	head.Parent = model

	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model

	-- Chest plate and visor in training-frame style; the squad colour stays.
	TrainingFrame.dress(model, 0, { keepColors = true })

	model.PrimaryPart = root
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Parent = folder()
	return model
end

--[[
	Spawns `count` dummy squads at random spots inside the map.
	Returns a list of squads, each a list of dummy Models.
]]
function Dummies.spawn(count: number, squadSize: number, rng: Random): { { Model } }
	local map = MatchConfig.Map
	local half = MatchConfig.studs(map.SizeMeters) / 2
	local squads = {}
	for squadIndex = 1, count do
		local anchor = map.Center
			+ Vector3.new(rng:NextNumber(-half, half) * 0.85, 0, rng:NextNumber(-half, half) * 0.85)
		local color = SQUAD_COLORS[(squadIndex - 1) % #SQUAD_COLORS + 1]
		local members = {}
		for memberIndex = 1, squadSize do
			local offset = Vector3.new(rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12))
			local position = groundAt(anchor + offset)
			local name = string.format("Dummy %d-%d", squadIndex, memberIndex)
			table.insert(members, makeDummy(name, position, color))
		end
		table.insert(squads, members)
	end
	return squads
end

-- Dummy squadmates for the knockdown test mode: `count` dummies in a short row at `position`.
function Dummies.spawnNear(position: Vector3, count: number, color: Color3): { Model }
	local models = {}
	for index = 1, count do
		local offset = Vector3.new((index - (count + 1) / 2) * 5, 0, -8)
		local name = string.format("Squadmate %d", index)
		table.insert(models, makeDummy(name, groundAt(position + offset), color))
	end
	return models
end

-- A dead Humanoid never comes back, so respawning a dummy swaps in a fresh one.
function Dummies.freshHumanoid(model: Model): Humanoid
	local old = model:FindFirstChildOfClass("Humanoid")
	if old then
		old:Destroy()
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model
	return humanoid
end

function Dummies.clear()
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
end

return Dummies
