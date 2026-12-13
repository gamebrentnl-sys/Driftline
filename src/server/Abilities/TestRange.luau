--[[
	TestRange

	A small ability test area behind the spawn and to the left of the firing
	range (turn around, then walk left to x = -200), so scans, slows and
	walls have something to work on. Four enemy dummies walk back and forth;
	one of them runs fast enough for Lumen's passive to hear it. Rebuilt on
	every Play, like the movement greybox.

	Dummies are tagged DriftlineTarget and belong to squad "dummies", so every
	player treats them as enemies. They read the same slow attributes players
	do (Anchor Post).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local Targets = require(ReplicatedStorage.Shared.Abilities.Targets)
local TrainingFrame = require(ReplicatedStorage.Shared.Characters.TrainingFrame)

local Attr = AbilityConfig.Attr

local TestRange = {}

local FOLDER_NAME = "DriftlineAbilityRange"
local CENTER = Vector3.new(-200, 0, -100)

local DUMMIES = {
	-- name, from, to, walk speed (studs/s)
	{ "Walker A", CENTER + Vector3.new(-30, 0, 30), CENTER + Vector3.new(30, 0, 30), 12 },
	{ "Walker B", CENTER + Vector3.new(-30, 0, -10), CENTER + Vector3.new(30, 0, -10), 10 },
	{ "Runner", CENTER + Vector3.new(-40, 0, -40), CENTER + Vector3.new(40, 0, -40), 20 },
	{ "Far", CENTER + Vector3.new(-100, 0, -70), CENTER + Vector3.new(-50, 0, -70), 12 },
}

local function makeLabel(parent: Instance, text: string, position: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "Label"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = parent
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 40)
	billboard.MaxDistance = 200
	billboard.LightInfluence = 0
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = billboard
end

-- Makes sure there is ground under the range (the movement greybox may not exist).
local function ensureFloor(folder: Folder)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(CENTER + Vector3.new(0, 20, 0), Vector3.new(0, -40, 0), params)
	if hit then
		return
	end
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(260, 2, 200)
	-- A hair below y = 0 so it never flickers against the greybox ground.
	floor.CFrame = CFrame.new(CENTER + Vector3.new(-20, -1.03, -20))
	floor.Color = Color3.fromRGB(120, 124, 130)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = folder
end

local function spawnDummy(folder: Folder, name: string, from: Vector3, to: Vector3, speed: number)
	local ok, model = pcall(function()
		local description = Instance.new("HumanoidDescription")
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[Driftline] Could not create a test dummy: " .. tostring(model))
		return
	end
	model.Name = name
	TrainingFrame.dress(model, 0)
	model:SetAttribute(Attr.SquadId, "dummies")
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayName = name
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	model:PivotTo(CFrame.new(from + Vector3.new(0, 4, 0)))
	model.Parent = folder
	root:SetNetworkOwner(nil) -- the server moves dummies
	CollectionService:AddTag(model, AbilityConfig.Tags.Target)

	-- Walk back and forth; slows from abilities apply.
	task.spawn(function()
		local goal = to
		while model.Parent and humanoid.Health > 0 do
			humanoid:MoveTo(goal)
			local arrived = false
			local connection = humanoid.MoveToFinished:Connect(function()
				arrived = true
			end)
			local started = os.clock()
			while not arrived and model.Parent and os.clock() - started < 15 do
				local multiplier = Targets.slowMultiplier(model, workspace:GetServerTimeNow())
				humanoid.WalkSpeed = speed * multiplier
				task.wait(0.1)
			end
			connection:Disconnect()
			goal = if goal == to then from else to
			task.wait(0.5)
		end
	end)
end

function TestRange.build()
	local old = workspace:FindFirstChild(FOLDER_NAME)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = workspace
	task.wait(1) -- let the movement greybox build its ground first
	ensureFloor(folder)
	makeLabel(folder, "ABILITY RANGE", CENTER + Vector3.new(0, 9, 60))
	for _, entry in DUMMIES do
		spawnDummy(folder, entry[1], entry[2], entry[3], entry[4])
	end
end

-- Builds the range in Studio only; live servers get it from the real map later.
function TestRange.start()
	if not RunService:IsStudio() then
		return
	end
	TestRange.build()
end

return TestRange
