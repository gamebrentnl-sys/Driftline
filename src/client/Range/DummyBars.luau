--[[
	DummyBars

	Shield and health bars over a range dummy, only on the shooter's own screen
	and only for a moment after they hit it (docs/specs/firing-range.md 7.1).
	Nothing is built on the server and nothing floats over dummies nobody is
	shooting at. The debug overlay (FR-C) can keep the bars on with
	DummyBars.setAlwaysOn(true).

	Style follows the HUD: shield cells (25 points each) in the shield tier
	colour above a slim white health bar.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local RangeConfig = require(ReplicatedStorage.Shared.Range.RangeConfig)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local WeaponEvents = require(script.Parent.Parent.Gunplay.WeaponEvents)

local CELL_POINTS = 25
local WIDTH, SHIELD_H, HEALTH_H = 96, 7, 5
local BACK = Color3.fromRGB(16, 18, 22)
local HEALTH = Color3.fromRGB(236, 236, 236)

local DummyBars = {}

type Bar = {
	gui: BillboardGui,
	cells: { Frame },
	shieldRow: Frame,
	healthFill: Frame,
	expiresAt: number,
	connections: { RBXScriptConnection },
}

local bars: { [Model]: Bar } = {}
local alwaysOn = false
local started = false
local loop: RBXScriptConnection? = nil

local function playerGui(): PlayerGui?
	return Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
end

local function refresh(model: Model, bar: Bar)
	local shield = model:GetAttribute("Shield") or 0
	local maxShield = model:GetAttribute("MaxShield") or 0
	local tier = model:GetAttribute("ShieldTier") or 0
	local info = GunplayConfig.ShieldTiers[tier] or GunplayConfig.ShieldTiers[0]
	local cells = math.ceil(maxShield / CELL_POINTS)
	bar.shieldRow.Visible = cells > 0
	for i, cell in bar.cells do
		local first = (i - 1) * CELL_POINTS
		local fill = cell:FindFirstChild("Fill") :: Frame?
		cell.Visible = i <= cells
		if fill then
			fill.BackgroundColor3 = info.Color
			fill.Size = UDim2.fromScale(math.clamp((shield - first) / CELL_POINTS, 0, 1), 1)
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		bar.healthFill.Size =
			UDim2.fromScale(math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1), 1)
	end
end

local function fill(parent: Instance, color: Color3, name: string?): Frame
	local f = Instance.new("Frame")
	f.Name = name or "Fill"
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = parent
	return f
end

local function build(model: Model): Bar?
	local head = model:FindFirstChild("Head")
	local gui = playerGui()
	if not head or not head:IsA("BasePart") or not gui then
		return nil
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DummyBars"
	billboard.Size = UDim2.fromOffset(WIDTH, SHIELD_H + HEALTH_H + 3)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = RangeConfig.Dummies.BarsMaxDistance
	billboard.Adornee = head
	billboard.Parent = gui

	local shieldRow = Instance.new("Frame")
	shieldRow.BackgroundTransparency = 1
	shieldRow.Size = UDim2.new(1, 0, 0, SHIELD_H)
	shieldRow.Parent = billboard
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 2)
	layout.Parent = shieldRow

	local maxCells = 0
	for _, tier in GunplayConfig.ShieldTiers do
		maxCells = math.max(maxCells, math.ceil(tier.Capacity / CELL_POINTS))
	end
	local cells: { Frame } = {}
	local cellWidth = (WIDTH - (maxCells - 1) * 2) / maxCells
	for i = 1, maxCells do
		local cell = Instance.new("Frame")
		cell.Name = "Cell" .. i
		cell.BackgroundColor3 = BACK
		cell.BackgroundTransparency = 0.25
		cell.BorderSizePixel = 0
		cell.Size = UDim2.fromOffset(cellWidth, SHIELD_H)
		cell.LayoutOrder = i
		cell.Parent = shieldRow
		fill(cell, Color3.new(1, 1, 1))
		cells[i] = cell
	end

	local healthBack = Instance.new("Frame")
	healthBack.BackgroundColor3 = BACK
	healthBack.BackgroundTransparency = 0.25
	healthBack.BorderSizePixel = 0
	healthBack.Position = UDim2.fromOffset(0, SHIELD_H + 3)
	healthBack.Size = UDim2.new(1, 0, 0, HEALTH_H)
	healthBack.Parent = billboard
	local healthFill = fill(healthBack, HEALTH)

	local bar: Bar = {
		gui = billboard,
		cells = cells,
		shieldRow = shieldRow,
		healthFill = healthFill,
		expiresAt = 0,
		connections = {},
	}
	local function update()
		refresh(model, bar)
	end
	for _, attribute in { "Shield", "MaxShield", "ShieldTier" } do
		table.insert(bar.connections, model:GetAttributeChangedSignal(attribute):Connect(update))
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(bar.connections, humanoid.HealthChanged:Connect(update))
	end
	refresh(model, bar)
	return bar
end

local function destroy(model: Model)
	local bar = bars[model]
	if not bar then
		return
	end
	bars[model] = nil
	for _, connection in bar.connections do
		connection:Disconnect()
	end
	bar.gui:Destroy()
end

local function stopLoopIfIdle()
	if loop and next(bars) == nil then
		loop:Disconnect()
		loop = nil
	end
end

local function startLoop()
	if loop then
		return
	end
	loop = RunService.Heartbeat:Connect(function()
		local now = Workspace:GetServerTimeNow()
		for model, bar in bars do
			local gone = not model.Parent or model:GetAttribute(RangeNet.Attributes.Down) == true
			if gone or (not alwaysOn and now >= bar.expiresAt) then
				destroy(model)
			end
		end
		stopLoopIfIdle()
	end)
end

-- Show (or keep showing) the bars of `model` for BarsShowSeconds.
function DummyBars.show(model: Model)
	if not model:HasTag(RangeNet.Tags.Dummy) then
		return
	end
	local bar = bars[model]
	if not bar then
		bar = build(model)
		if not bar then
			return
		end
		bars[model] = bar
	end
	bar.expiresAt = Workspace:GetServerTimeNow() + RangeConfig.Dummies.BarsShowSeconds
	startLoop()
end

-- Debug overlay: keep bars on every dummy that is streamed in.
function DummyBars.setAlwaysOn(on: boolean)
	alwaysOn = on
	if on then
		for _, model in CollectionService:GetTagged(RangeNet.Tags.Dummy) do
			if model:IsA("Model") then
				DummyBars.show(model)
			end
		end
	end
end

function DummyBars.start()
	if started then
		return
	end
	started = true
	WeaponEvents.connect("HitConfirmed", function(data)
		for _, confirm in data.confirms do
			local target = confirm.target
			if typeof(target) == "Instance" and target:IsA("Model") then
				DummyBars.show(target)
			end
		end
	end)
	CollectionService:GetInstanceRemovedSignal(RangeNet.Tags.Dummy):Connect(function(instance)
		if instance:IsA("Model") then
			destroy(instance)
		end
	end)
end

return DummyBars
