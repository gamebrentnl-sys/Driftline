--[[
	FiringRange

	Builds a shooting range behind the spawn (turn around after spawning) with
	target dummies at 10, 25, 50, 75 and 100 m, each wearing a different shield
	tier, plus moving dummies (walk and sprint speed, random A-D strafes) at
	15, 30 and 60 m to practise leading projectile bullets.

	The same dummies also stand inside the Coil Station interior (vertical
	slice), so shots and hit feedback can be judged under its lighting.

	Every dummy shows its shield and health, and the time to kill of the last
	elimination (from the first hit on a full dummy to the knock). Dummies
	refill a few seconds after the last hit and stand back up shortly after
	being eliminated. Everything is rebuilt on Play.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local RangeLayout = require(ReplicatedStorage.Shared.Range.RangeLayout)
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
		back.Position = UDim2.fromOffset(0, y)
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

type DummyEntry = {
	model: Model,
	tier: number,
	downUntil: number,
	firstHitAt: number?,
	ttkLabel: TextLabel?,
	strafe: { center: Vector3, axis: Vector3, width: number, speed: number, dir: number, nextTurn: number }?,
}

local dummies: { DummyEntry } = {}
local heartbeat: RBXScriptConnection? = nil
local random = Random.new()

local function makeDummy(parent: Instance, name: string, position: Vector3, facing: Vector3): Model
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
	dummy.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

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

-- Adds a dummy with a shield tier, bars and a time-to-kill readout. Moving
-- dummies strafe along `strafeAxis` around their spawn point.
local function addDummy(
	folder: Instance,
	registerCharacter: (Model, number) -> (),
	name: string,
	position: Vector3,
	facing: Vector3,
	tier: number,
	strafe: { axis: Vector3, width: number, speed: number }?
): DummyEntry
	local dummy = makeDummy(folder, name, position, facing)
	registerCharacter(dummy, tier)
	local entry: DummyEntry = { model = dummy, tier = tier, downUntil = 0 }
	local head = dummy:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		attachBars(dummy, head)
		local billboard = makeBillboard(head, UDim2.fromOffset(120, 18), Vector3.new(0, 3.6, 0))
		billboard.Name = "TimeToKill"
		local label = makeText(billboard, "", Color3.fromRGB(255, 225, 140))
		entry.ttkLabel = label
	end
	if strafe then
		entry.strafe = {
			center = position,
			axis = strafe.axis.Unit,
			width = strafe.width,
			speed = strafe.speed,
			dir = 1,
			nextTurn = 0,
		}
	end
	table.insert(dummies, entry)
	return entry
end

local function stepDummy(entry: DummyEntry, t: number)
	local model = entry.model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or not model.Parent then
		return
	end
	local lastDamaged = model:GetAttribute("LastDamaged") or 0
	if entry.downUntil > 0 then
		humanoid:Move(Vector3.zero, false)
		if t >= entry.downUntil then
			entry.downUntil = 0
			entry.firstHitAt = nil
			setDowned(model, false)
			Combat.setupCharacter(model, entry.tier)
		end
		return
	end
	-- Time to kill: from the first hit on a full dummy to the knock.
	if not entry.firstHitAt and lastDamaged > 0 and t - lastDamaged < 0.5 then
		entry.firstHitAt = lastDamaged
	end
	if humanoid.Health <= 0 then
		entry.downUntil = t + RANGE.DummyRespawnTime
		setDowned(model, true)
		if entry.firstHitAt and entry.ttkLabel then
			entry.ttkLabel.Text = string.format("TTK %.2f s", math.max(0, lastDamaged - entry.firstHitAt))
		end
		return
	end
	local shield, maxShield = Combat.getShield(model)
	if t - lastDamaged > RANGE.DummyRegenDelay then
		entry.firstHitAt = nil
		if shield < maxShield or humanoid.Health < humanoid.MaxHealth then
			Combat.setupCharacter(model, entry.tier)
		end
	end

	-- Strafe: random left/right changes, like a player dodging (A-D strafing).
	local strafe = entry.strafe
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if strafe and root then
		local offset = (root.Position - strafe.center):Dot(strafe.axis)
		local outside = math.abs(offset) > strafe.width / 2
		if t >= strafe.nextTurn or outside then
			strafe.dir = if outside then -math.sign(offset) else -strafe.dir
			strafe.nextTurn = t + random:NextNumber(0.45, 1.3)
		end
		humanoid.WalkSpeed = strafe.speed
		humanoid:Move(strafe.axis * strafe.dir, false)
	end
end

local function startBehaviour()
	if heartbeat then
		return
	end
	heartbeat = RunService.Heartbeat:Connect(function()
		local t = Workspace:GetServerTimeNow()
		for _, entry in dummies do
			stepDummy(entry, t)
		end
	end)
end

--[[
	Proving Yard path (docs/specs/firing-range.md): the environment comes from
	Range/RangeBuilder, the dummies stand on the lane pads and in the yard
	pens from RangeLayout. FR-B replaces the dummy code with Range/RangeDummies.
]]
local function buildProvingYard(registerCharacter: (Model, number) -> ())
	local RangeBuilder = require(script.Parent.Parent.Range.RangeBuilder)
	local RangeSpawn = require(script.Parent.Parent.Range.RangeSpawn)
	local yard = RangeBuilder.build()
	RangeSpawn.start(yard)

	local old = Workspace:FindFirstChild("DriftlineRangeDummies")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "DriftlineRangeDummies"
	folder.Parent = Workspace
	local forward = Vector3.new(0, 0, 1)

	for i, lane in RangeLayout.LaneDummies do
		local tier = RANGE.DummyShieldTiers[i] or lane.tier
		addDummy(
			folder,
			registerCharacter,
			string.format("Dummy%dm", lane.meters),
			RangeLayout.laneDummyPosition(lane),
			forward,
			tier
		)
	end

	-- Moving dummies strafe inside the yard pens (same distances as the old range).
	local moving = {
		{ Meters = RANGE.StrafeDummyDistanceMeters, Speed = RANGE.StrafeDummySpeed, Tier = 3 },
	}
	for _, spec in RANGE.MovingDummies or {} do
		table.insert(moving, spec)
	end
	for _, spec in moving do
		for _, pen in RangeLayout.YardPens do
			if pen.meters == spec.Meters then
				addDummy(
					folder,
					registerCharacter,
					string.format("StrafeDummy%dm", spec.Meters),
					RangeLayout.yardPenPosition(pen),
					forward,
					spec.Tier or pen.tier,
					{ axis = Vector3.xAxis, width = pen.width, speed = spec.Speed }
				)
			end
		end
	end
	startBehaviour()
end

function FiringRange.build(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled then
		return
	end
	if RANGE.UseProvingYard then
		buildProvingYard(registerCharacter)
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
	local forward = Vector3.new(0, 0, 1)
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
		addDummy(folder, registerCharacter, string.format("Dummy%dm", meters), position, forward, tier)
		local label = string.format("%d m · %s %d", meters, tierInfo.Name, tierInfo.Capacity)
		makeLabel(folder, label, position + Vector3.new(0, 9, 0), tierInfo.Color)
	end

	-- Moving dummies, to the right of the static lane.
	local moving = {
		{
			Meters = RANGE.StrafeDummyDistanceMeters,
			Speed = RANGE.StrafeDummySpeed,
			Width = RANGE.StrafeWidth,
			Tier = 3,
		},
	}
	for _, spec in RANGE.MovingDummies or {} do
		table.insert(moving, spec)
	end
	for _, spec in moving do
		local z = origin.Z - spec.Meters * METER
		local center = Vector3.new(origin.X + 40, origin.Y + 0.05, z)
		addDummy(
			folder,
			registerCharacter,
			string.format("StrafeDummy%dm", spec.Meters),
			center,
			forward,
			spec.Tier,
			{ axis = Vector3.xAxis, width = spec.Width, speed = spec.Speed }
		)
		local speedName = if spec.Speed >= 18 then "sprint" else "walk"
		makeLabel(
			folder,
			string.format("%d m · moving (%s)", spec.Meters, speedName),
			center + Vector3.new(0, 9, 0),
			Color3.fromRGB(255, 205, 50)
		)
	end

	startBehaviour()
end

--[[
	Dummies inside the Coil Station interior (built by InteriorPoi, which
	marks its folder with the CoilStationOrigin attribute). Waits for the
	interior; does nothing if it isn't in the place.
]]
function FiringRange.buildCoilStation(registerCharacter: (Model, number) -> ())
	if not RANGE.Enabled or not RANGE.CoilStationDummies then
		return
	end
	task.spawn(function()
		local interior = Workspace:WaitForChild("DriftlineInterior", 30)
		if not interior then
			return
		end
		local origin = interior:GetAttribute("CoilStationOrigin")
		if typeof(origin) ~= "CFrame" then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "CoilStationDummies"
		folder.Parent = interior
		-- Face the front door (-Z in hall space).
		local facing = origin:VectorToWorldSpace(Vector3.new(0, 0, -1))
		for i, spec in RANGE.CoilStationDummies do
			local position = origin:PointToWorldSpace(spec.Position + Vector3.new(0, 0.05, 0))
			addDummy(folder, registerCharacter, string.format("CoilDummy%d", i), position, facing, spec.Tier)
		end
		local strafer = RANGE.CoilStationStrafer
		if strafer then
			addDummy(
				folder,
				registerCharacter,
				"CoilStrafeDummy",
				origin:PointToWorldSpace(strafer.Position + Vector3.new(0, 0.05, 0)),
				facing,
				strafer.Tier,
				{
					axis = origin:VectorToWorldSpace(Vector3.xAxis),
					width = strafer.Width,
					speed = strafer.Speed,
				}
			)
		end
		startBehaviour()
	end)
end

return FiringRange
