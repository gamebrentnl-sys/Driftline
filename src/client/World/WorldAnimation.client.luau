--[[
	WorldAnimation (client)

	Cosmetic life in the authored locations (server builds them with
	src/server/World/WorldKit.luau and tags the pieces):

	  DriftlineSpin      Model: fans, rotors, anemometers turn around their
	                     pivot's Axis attribute at Speed rad/s.
	  DriftlineBeacon    Part: warning beacons turn (their SpotLight sweeps).
	  DriftlinePulse     Neon part: status lights fade in and out (Period s).
	  DriftlineAutoDoor  Model: leaves slide open when any character is near.
	  DriftlineScreen    SurfaceGui: status bars drift.

	Everything here is local and visual. None of these parts collide or block
	queries, so the server never needs to know where they are. Only things
	within ANIMATE_DISTANCE of the camera are updated; on the Low preset the
	distance is shorter and screens don't animate.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)

local player = Players.LocalPlayer

local ANIMATE_DISTANCE = 320
local LOW_DISTANCE = 140
local DOOR_SPEED = 3 -- open fraction per second
local SCREEN_INTERVAL = 0.12

type Spinner = { model: Model, base: CFrame, axis: Vector3, speed: number, angle: number }
type Beacon = { part: BasePart, base: CFrame, angle: number }
type Pulse = { part: BasePart, period: number, phase: number }
type DoorLeaf = { part: BasePart, base: CFrame, side: number }
type Door = {
	model: Model,
	leaves: { DoorLeaf },
	center: Vector3,
	width: number,
	radius: number,
	open: number,
	signal: BasePart?,
}

local spinners: { [Instance]: Spinner } = {}
local beacons: { [Instance]: Beacon } = {}
local pulses: { [Instance]: Pulse } = {}
local doors: { [Instance]: Door } = {}
local screens: { [Instance]: boolean } = {}

local function track<T>(tag: string, store: { [Instance]: T }, make: (Instance) -> T?)
	local function added(instance: Instance)
		local entry = make(instance)
		if entry then
			store[instance] = entry
		end
	end
	for _, instance in CollectionService:GetTagged(tag) do
		task.spawn(added, instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		store[instance] = nil
	end)
end

track("DriftlineSpin", spinners, function(instance): Spinner?
	if not instance:IsA("Model") then
		return nil
	end
	local axis = instance:GetAttribute("Axis")
	return {
		model = instance,
		base = instance:GetPivot(),
		axis = if typeof(axis) == "Vector3" then axis.Unit else Vector3.xAxis,
		speed = instance:GetAttribute("Speed") or 1,
		angle = math.random() * math.pi * 2,
	}
end)

track("DriftlineBeacon", beacons, function(instance): Beacon?
	if not instance:IsA("BasePart") then
		return nil
	end
	return { part = instance, base = instance.CFrame, angle = math.random() * math.pi * 2 }
end)

track("DriftlinePulse", pulses, function(instance): Pulse?
	if not instance:IsA("BasePart") then
		return nil
	end
	return { part = instance, period = instance:GetAttribute("Period") or 2, phase = math.random() * 10 }
end)

track("DriftlineAutoDoor", doors, function(instance): Door?
	if not instance:IsA("Model") then
		return nil
	end
	local leaves = {}
	-- Streaming can deliver leaves a little after the model.
	task.wait(1)
	for _, child in instance:GetChildren() do
		local side = child:GetAttribute("Side")
		if child:IsA("BasePart") and side then
			table.insert(leaves, { part = child, base = child.CFrame, side = side })
		end
	end
	local signal = instance:FindFirstChild("Signal")
	return {
		model = instance,
		leaves = leaves,
		center = instance:GetPivot().Position,
		width = instance:GetAttribute("Width") or 6,
		radius = instance:GetAttribute("Radius") or 16,
		open = 0,
		signal = if signal and signal:IsA("BasePart") then signal else nil,
	}
end)

track("DriftlineScreen", screens, function(instance): boolean?
	return if instance:IsA("SurfaceGui") then true else nil
end)

local function quality(): string
	return player:GetAttribute(GraphicsQuality.Attribute) or "High"
end

-- Character root positions, refreshed a few times per second.
local roots: { Vector3 } = {}
local rootsAge = 0
local function refreshRoots()
	table.clear(roots)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(roots, root.Position)
		end
	end
end

local screenAge = 0
local clock = 0

RunService.Heartbeat:Connect(function(dt)
	clock += dt
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local low = quality() == "Low"
	local range = if low then LOW_DISTANCE else ANIMATE_DISTANCE

	for _, s in spinners do
		if s.model.Parent and (s.base.Position - eye).Magnitude < range then
			s.angle = (s.angle + s.speed * dt) % (math.pi * 2)
			s.model:PivotTo(s.base * CFrame.fromAxisAngle(s.axis, s.angle))
		end
	end

	for _, b in beacons do
		if b.part.Parent and (b.base.Position - eye).Magnitude < range * 2 then
			b.angle = (b.angle + 3.2 * dt) % (math.pi * 2)
			b.part.CFrame = b.base * CFrame.Angles(0, b.angle, 0)
		end
	end

	for _, p in pulses do
		if p.part.Parent and (p.part.Position - eye).Magnitude < range then
			local wave = 0.5 + 0.5 * math.sin((clock + p.phase) * math.pi * 2 / p.period)
			p.part.Transparency = 0.6 * (1 - wave)
		end
	end

	rootsAge += dt
	if rootsAge > 0.2 then
		rootsAge = 0
		refreshRoots()
	end
	for _, d in doors do
		if d.model.Parent and (d.center - eye).Magnitude < range then
			local want = 0
			for _, position in roots do
				if (position - d.center).Magnitude < d.radius then
					want = 1
					break
				end
			end
			if d.open ~= want then
				local step = DOOR_SPEED * dt
				d.open = if want > d.open
					then math.min(want, d.open + step)
					else math.max(want, d.open - step)
				local eased = d.open * d.open * (3 - 2 * d.open)
				for _, leaf in d.leaves do
					if leaf.part.Parent then
						leaf.part.CFrame = leaf.base
							* CFrame.new(leaf.side * eased * (d.width / 2 - 0.3), 0, 0)
					end
				end
				if d.signal then
					d.signal.Color = if want == 1
						then Color3.fromRGB(80, 220, 150)
						else Color3.fromRGB(255, 150, 60)
				end
			end
		end
	end

	screenAge += dt
	if not low and screenAge > SCREEN_INTERVAL then
		screenAge = 0
		for gui in screens do
			local adornee = gui.Parent
			if adornee and adornee:IsA("BasePart") and (adornee.Position - eye).Magnitude < 90 then
				for _, row in gui:GetChildren() do
					local bar = row:FindFirstChild("Bar")
					if bar and bar:IsA("Frame") then
						local seed = bar:GetAttribute("Seed") or 1
						local fill = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(clock * 0.6 + seed * 2.3))
						bar.Size = UDim2.fromScale(fill, 1)
					end
				end
			end
		end
	end
end)
