--[[
	Pod

	The drop pod that brings a respawned player back into the match. The server
	moves the (anchored) character down from DownedConfig.Pod.DropHeight above the
	beacon over FallSeconds, everybody sees the pod and its trail, and the
	player takes no damage until GraceSeconds after landing.

	The character is handed over with MovementHandoff ("Pod") while it falls, like
	the drop ship and skydive, so the client movement controller stays quiet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DownedConfig = require(ReplicatedStorage.Shared.Downed.DownedConfig)
local DownedShared = require(ReplicatedStorage.Shared.Downed.DownedShared)
local MovementHandoff = require(ReplicatedStorage.Shared.Match.MovementHandoff)

local CharacterAttributes = DownedShared.CharacterAttributes

local Pod = {}

local function groundAt(position: Vector3, ignore: Instance): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ignore }
	local hit = Workspace:Raycast(position + Vector3.new(0, 20, 0), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position else position
end

local function buildPod(): Part
	local pod = Instance.new("Part")
	pod.Name = "RespawnPod"
	pod.Shape = Enum.PartType.Ball
	pod.Size = Vector3.new(9, 9, 9)
	pod.Anchored = true
	pod.CanCollide = false
	pod.CanQuery = false
	pod.CanTouch = false
	pod.Material = Enum.Material.Neon
	pod.Color = Color3.fromRGB(120, 220, 255)
	pod.Transparency = 0.55
	local light = Instance.new("PointLight")
	light.Color = pod.Color
	light.Range = 40
	light.Brightness = 3
	light.Parent = pod
	if DownedConfig.Pod.ShowTrail then
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, 4, 0)
		top.Parent = pod
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, -4, 0)
		bottom.Parent = pod
		local trail = Instance.new("Trail")
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Lifetime = 1.2
		trail.Color = ColorSequence.new(pod.Color)
		trail.Transparency = NumberSequence.new(0.3, 1)
		trail.LightEmission = 1
		trail.Parent = pod
	end
	return pod
end

--[[
	Drops `character` onto the beacon. `instant` skips the pod (used for dummies,
	which are anchored models and cannot fall).
]]
function Pod.drop(character: Model, beaconPosition: Vector3, instant: boolean)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local landing = groundAt(beaconPosition + Vector3.new(0, 0, 6), character) + Vector3.new(0, 3.2, 0)
	if instant then
		character:PivotTo(CFrame.new(landing))
		return
	end

	local config = DownedConfig.Pod
	local start = landing + Vector3.new(0, config.DropHeight, 0)
	character:SetAttribute(CharacterAttributes.Invulnerable, true)
	character:SetAttribute(CharacterAttributes.InPod, true)
	MovementHandoff.set(character, "Pod")
	character:PivotTo(CFrame.new(start))
	root.Anchored = true

	local pod = buildPod()
	pod.CFrame = CFrame.new(start)
	pod.Parent = Workspace

	task.spawn(function()
		local startedAt = os.clock()
		while character.Parent do
			local alpha = math.clamp((os.clock() - startedAt) / config.FallSeconds, 0, 1)
			local eased = alpha * alpha * (3 - 2 * alpha) * 0.2 + alpha * 0.8 -- gentle start, steady fall
			local position = start:Lerp(landing, eased)
			character:PivotTo(CFrame.new(position))
			pod.CFrame = CFrame.new(position)
			if alpha >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		pod:Destroy()
		if not character.Parent then
			return
		end
		local landedRoot = character:FindFirstChild("HumanoidRootPart")
		if landedRoot and landedRoot:IsA("BasePart") then
			landedRoot.Anchored = false
			landedRoot.AssemblyLinearVelocity = Vector3.zero
		end
		MovementHandoff.set(character, nil)
		character:SetAttribute(CharacterAttributes.InPod, false)
		task.delay(config.GraceSeconds, function()
			if character.Parent then
				character:SetAttribute(CharacterAttributes.Invulnerable, false)
			end
		end)
	end)
end

return Pod
