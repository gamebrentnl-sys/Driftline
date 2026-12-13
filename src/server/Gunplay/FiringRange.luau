--[[
	FiringRange

	Builds a shooting range behind the spawn (turn around after spawning) with
	target dummies at 10, 25, 50, 75 and 100 m, each wearing a different shield
	tier, plus one dummy that strafes left and right at sprint speed so you can
	practise leading moving targets with projectile bullets.

	Dummies refill their shield and health a few seconds after the last hit, and
	stand back up shortly after being "eliminated". Everything is rebuilt on Play.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local Combat = require(script.Parent.Combat)

local FOLDER_NAME = "DriftlineFiringRange"
local RANGE = GunplayConfig.Range
local METER = GunplayConfig.Units.Meter

local FiringRange = {}

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeBillboard(adornee: BasePart, size: UDim2, offset: Vector3): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Size = size
	billboard.StudsOffsetWorldSpace = offset
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = 600
	billboard.Adornee = adornee
	billboard.Parent = adornee
	return billboard
end

local function makeText(parent: Instance, text: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = parent
	return label
end

-- Shield (top) and health (bottom) bars over a dummy's head.
local function attachBars(character: Model, head: BasePart)
	local billboard = makeBillboard(head, UDim2.fromOffset(110, 22), Vector3.new(0, 2.2, 0))
	billboard.Name = "Bars"

	local function bar(y: number, height: number, color: Color3): Frame
		local back = Instance.new("Frame")
		back.Position = UDim2.new(0, 0, 0, y)
		back.Size = UDim2.new(1, 0, 0, height)
		back.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		back.BackgroundTransparency = 0.3
		back.BorderSizePixel = 0
		back.Parent = billboard
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		fill.Parent = back
		return fill
	end

	local tier = character:GetAttribute("ShieldTier") or 0
	local shieldFill = bar(0, 9, GunplayConfig.ShieldTiers[tier].Color)
	local healthFill = bar(12, 8, Color3.fromRGB(235, 235, 235))
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid

	local function refresh()
		local shield, maxShield = Combat.getShield(character)
		shieldFill.Size = UDim2.fromScale(if maxShield > 0 then shield / maxShield else 0, 1)
		shieldFill.Parent.Visible = maxShield > 0
		healthFill.Size = UDim2.fromScale(math.max(0, humanoid.Health / humanoid.MaxHealth), 1)
	end
	character:GetAttributeChangedSignal("Shield"):Connect(refresh)
	humanoid.HealthChanged:Connect(refresh)
	refresh()
end

local function setDowned(character: Model, downed: boolean)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Parent == character then
			part.Transparency = if downed then 0.75 else 0
		end
	end
end

local function makeDummy(
	parent: Instance,
	name: string,
	position: Vector3,
	facing: Vector3,
	tier: number
): Model
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = Color3.fromRGB(200, 200, 205)
	description.TorsoColor = Color3.fromRGB(90, 95, 110)
	description.LeftArmColor = Color3.fromRGB(200, 200, 205)
	description.RightArmColor = Color3.fromRGB(200, 200, 205)
	description.LeftLegColor = Color3.fromRGB(60, 64, 74)
	description.RightLegColor = Color3.fromRGB(60, 64, 74)
	local dummy = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	dummy.Name = name
	dummy:SetAttribute("DriftlineDummy", true)

	local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	local root = dummy:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = humanoid.HipHeight + root.Size.Y / 2
	dummy:PivotTo(
		CFrame.lookAt(position + Vector3.new(0, height, 0), position + Vector3.new(0, height, 0) + facing)
	)
	dummy.Parent = parent
	root:SetNetworkOwner(nil)
	return dummy
end

local function makeLabel(parent: Instance, text: string, position: Vector3, color: Color3)
	local anchor = makePart(parent, "Label", Vector3.new(0.2, 0.2, 0.2), CFrame.new(position), color)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	local billboard = makeBillboard(anchor, UDim2.fromOffset(200, 36), Vector3.zero)
	makeText(billboard, text, color)
end

function FiringRange.build(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled then
		return
	end
	local old = Workspace:FindFirstChild(FOLDER_NAME)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace

	local origin = RANGE.Origin
	local maxDistance = 0
	for _, meters in RANGE.DummyDistancesMeters do
		maxDistance = math.max(maxDistance, meters * METER)
	end
	local length = maxDistance + 40

	-- Floor and lane.
	makePart(
		folder,
		"RangeFloor",
		Vector3.new(120, 2, length),
		-- 0.05 above the greybox ground so the two floors don't flicker where they overlap.
		CFrame.new(origin.X, origin.Y - 0.95, origin.Z - length / 2),
		Color3.fromRGB(105, 108, 114)
	)
	makeLabel(folder, "FIRING RANGE", origin + Vector3.new(0, 9, -4), Color3.new(1, 1, 1))

	-- Distance lines every 10 m.
	for meters = 10, math.floor(maxDistance / METER), 10 do
		local z = origin.Z - meters * METER
		makePart(
			folder,
			"DistanceLine",
			Vector3.new(120, 0.12, 0.6),
			CFrame.new(origin.X, origin.Y + 0.11, z),
			Color3.fromRGB(150, 155, 162)
		)
	end

	-- Static dummies with shield tiers.
	local spacing = 12
	local count = #RANGE.DummyDistancesMeters
	for i, meters in RANGE.DummyDistancesMeters do
		local tier = RANGE.DummyShieldTiers[i] or 0
		local tierInfo = GunplayConfig.ShieldTiers[tier]
		local x = origin.X + (i - (count + 1) / 2) * spacing
		local z = origin.Z - meters * METER
		local position = Vector3.new(x, origin.Y + 0.05, z)
		-- A small backstop so misses show impacts.
		makePart(
			folder,
			"Backstop",
			Vector3.new(8, 10, 1),
			CFrame.new(x, origin.Y + 5, z - 6),
			Color3.fromRGB(70, 74, 82)
		)
		local dummy =
			makeDummy(folder, string.format("Dummy%dm", meters), position, Vector3.new(0, 0, 1), tier)
		registerCharacter(dummy, tier)
		local label = string.format("%d m · %s %d", meters, tierInfo.Name, tierInfo.Capacity)
		makeLabel(folder, label, position + Vector3.new(0, 9, 0), tierInfo.Color)
	end

	-- The strafing dummy.
	local strafeZ = origin.Z - RANGE.StrafeDummyDistanceMeters * METER
	local strafeTier = 3
	local strafer = makeDummy(
		folder,
		"StrafeDummy",
		Vector3.new(origin.X + 40, origin.Y + 0.05, strafeZ),
		Vector3.new(0, 0, 1),
		strafeTier
	)
	registerCharacter(strafer, strafeTier)
	makeLabel(
		folder,
		string.format("%d m · moving target", RANGE.StrafeDummyDistanceMeters),
		Vector3.new(origin.X + 40, origin.Y + 9, strafeZ),
		Color3.fromRGB(255, 205, 50)
	)

	-- Behaviour: bars, regen, down/up, strafing.
	local dummies = {}
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("DriftlineDummy") then
			local head = child:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				attachBars(child, head)
			end
			table.insert(dummies, { model = child, downUntil = 0, tier = child:GetAttribute("ShieldTier") })
		end
	end

	local strafeDir = 1
	local nextTurn = 0
	local random = Random.new()
	RunService.Heartbeat:Connect(function()
		local t = Workspace:GetServerTimeNow()
		for _, entry in dummies do
			local model = entry.model
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if not humanoid or not model.Parent then
				continue
			end
			if entry.downUntil > 0 then
				if t >= entry.downUntil then
					entry.downUntil = 0
					setDowned(model, false)
					Combat.setupCharacter(model, entry.tier)
				end
			elseif humanoid.Health <= 0 then
				entry.downUntil = t + RANGE.DummyRespawnTime
				setDowned(model, true)
			else
				local lastDamaged = model:GetAttribute("LastDamaged") or 0
				local shield, maxShield = Combat.getShield(model)
				if
					t - lastDamaged > RANGE.DummyRegenDelay
					and (shield < maxShield or humanoid.Health < humanoid.MaxHealth)
				then
					Combat.setupCharacter(model, entry.tier)
				end
			end
		end

		-- Strafe: random left/right changes, like a player dodging (A-D strafing).
		local humanoid = strafer:FindFirstChildOfClass("Humanoid")
		local root = strafer:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid and root then
			local offset = root.Position.X - (origin.X + 40)
			if t >= nextTurn or math.abs(offset) > RANGE.StrafeWidth / 2 then
				if math.abs(offset) > RANGE.StrafeWidth / 2 then
					strafeDir = -math.sign(offset)
				else
					strafeDir = -strafeDir
				end
				nextTurn = t + random:NextNumber(0.45, 1.3)
			end
			humanoid.WalkSpeed = RANGE.StrafeDummySpeed
			humanoid:Move(Vector3.new(strafeDir, 0, 0), false)
		end
	end)
end

return FiringRange
