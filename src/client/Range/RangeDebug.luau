--[[
	RangeDebug

	The old range labels, now an opt-in overlay (docs/specs/firing-range.md 7.8):
	distance, shield tier, group and movement mode over every dummy, plus the
	dummies' bars. Built entirely on this client and destroyed when switched off,
	so the range stays clean by default. Allowed for Studio, the place owner and
	players with the attribute DriftlineDeveloper (same rule as the F3 overlay).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local RangeNet = require(ReplicatedStorage.Shared.Range.RangeNet)
local RangeSettings = require(ReplicatedStorage.Shared.Range.RangeSettings)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)
local DummyBars = require(script.Parent.DummyBars)

local RangeDebug = {}

local labels: { [Model]: BillboardGui } = {}
local on = false
local started = false

function RangeDebug.allowed(player: Player): boolean
	if HudConfig.Debug.AllowEveryone or RunService:IsStudio() then
		return true
	end
	if player:GetAttribute("DriftlineDeveloper") == true then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
end

local function modeText(model: Model): string
	local group = model:GetAttribute(RangeNet.Attributes.Group)
	local folder = ReplicatedStorage:FindFirstChild(RangeNet.FolderName)
	if group == "Lane" or group == "Yard" then
		local mode = folder and folder:GetAttribute(RangeSettings.sharedAttribute(group .. "Mode"))
		return string.format("%s · %s", group, tostring(mode or "?"))
	end
	return tostring(group or "?")
end

local function refresh(model: Model, gui: BillboardGui)
	local label = gui:FindFirstChild("Text") :: TextLabel?
	if not label then
		return
	end
	local tier = model:GetAttribute("ShieldTier") or 0
	local info = GunplayConfig.ShieldTiers[tier] or GunplayConfig.ShieldTiers[0]
	local meters = model:GetAttribute(RangeNet.Attributes.Distance)
	label.Text = string.format(
		"%s%s %d\n%s",
		if meters then string.format("%d m · ", meters) else "",
		info.Name,
		info.Capacity,
		modeText(model)
	)
	label.TextColor3 = info.Color
end

local function addLabel(model: Model)
	if labels[model] or not on then
		return
	end
	local head = model:FindFirstChild("Head")
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not head or not head:IsA("BasePart") or not playerGui then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "RangeDebugLabel"
	gui.Size = UDim2.fromOffset(180, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4.4, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Adornee = head
	gui.Parent = playerGui
	HudStyle.text(gui, { Name = "Text", Size = UDim2.fromScale(1, 1), TextSize = 14 })
	labels[model] = gui
	refresh(model, gui)
end

local function removeLabel(model: Model)
	local gui = labels[model]
	if gui then
		labels[model] = nil
		gui:Destroy()
	end
end

function RangeDebug.setEnabled(enabled: boolean)
	if enabled == on then
		return
	end
	on = enabled
	DummyBars.setAlwaysOn(enabled)
	if enabled then
		for _, model in CollectionService:GetTagged(RangeNet.Tags.Dummy) do
			if model:IsA("Model") then
				addLabel(model)
			end
		end
	else
		for model in labels do
			removeLabel(model)
		end
	end
end

function RangeDebug.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local attribute = RangeSettings.personalAttribute("DebugOverlay")
	local function sync()
		RangeDebug.setEnabled(player:GetAttribute(attribute) == "On" and RangeDebug.allowed(player))
	end
	player:GetAttributeChangedSignal(attribute):Connect(sync)
	CollectionService:GetInstanceAddedSignal(RangeNet.Tags.Dummy):Connect(function(instance)
		if instance:IsA("Model") then
			addLabel(instance)
		end
	end)
	CollectionService:GetInstanceRemovedSignal(RangeNet.Tags.Dummy):Connect(function(instance)
		if instance:IsA("Model") then
			removeLabel(instance)
		end
	end)
	-- Tier and mode change at runtime; refresh the visible labels twice a second.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if on then
				for model, gui in labels do
					refresh(model, gui)
				end
			end
		end
	end)
	sync()
end

return RangeDebug
