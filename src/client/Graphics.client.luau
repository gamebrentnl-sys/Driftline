--[[
	Graphics (client)

	- Picks this device's quality tier (see GraphicsQuality) and re-applies
	  the server's lighting preset with it. Changes here are local: they only
	  affect this player's screen.
	- Steps down a tier if the frame rate stays low.
	- Test keys in Play mode (your screen only):
	    ]   cycle lighting preset (Canyon, Glacier, Coast)
	    [   cycle quality preset (Ultra, High, Medium, Low, Cinematic)
	- Publishes the preset as an attribute on the local player so effects can
	  scale their particle counts, and hides "DriftlineDecor" parts on Low.
	- Follows the preset picked in the settings menu (player attribute
	  "DL_GraphicsQuality": "Auto" or a preset name).
	- Runs ShadowBudget: only the nearest N local lights cast shadows (N per preset).
	- Runs ZoneLighting: interiors get their own light profile.
	- Studio only: \ cycles fixed photo cameras (Rendering/PhotoMode).
	- Studio only: - puts you on the AAA_VisualBenchmark gameplay cameras (Rendering/BenchmarkShot).
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GraphicsQuality = require(ReplicatedStorage.Shared.Graphics.GraphicsQuality)
local LightingApplier = require(ReplicatedStorage.Shared.Graphics.LightingApplier)
local LightingPresets = require(ReplicatedStorage.Shared.Graphics.LightingPresets)
local PhotoMode = require(script.Parent.Rendering.PhotoMode)
local BenchmarkShot = require(script.Parent.Rendering.BenchmarkShot)
local ShadowBudget = require(script.Parent.Rendering.ShadowBudget)
local ZoneLighting = require(script.Parent.Rendering.ZoneLighting)
local ArrivalFacing = require(script.Parent.Rendering.ArrivalFacing)

local player = Players.LocalPlayer

local function isPhoneOrTablet(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Reads the player's graphics slider. Returns nil when it's on Automatic.
local function readSavedQualityLevel(): number?
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel
	end)
	if not ok or level == Enum.SavedQualitySetting.Automatic then
		return nil
	end
	return level.Value
end

local function pickStartingTier(): GraphicsQuality.Tier
	local level = readSavedQualityLevel()
	if level then
		return GraphicsQuality.tierFromLevel(level)
	end
	return if isPhoneOrTablet() then "Medium" else "High"
end

local currentTier: GraphicsQuality.Tier = pickStartingTier()
local currentPreset: string = LightingPresets.Default
local manualTier = false -- Set once the player picks a tier with [; auto-downgrade then stops.

-- Small text in the bottom-left that shows the current preset and tier for a moment.
local statusLabel: TextLabel
do
	local gui = Instance.new("ScreenGui")
	gui.Name = "GraphicsStatus"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	statusLabel = Instance.new("TextLabel")
	statusLabel.AnchorPoint = Vector2.new(0, 1)
	statusLabel.Position = UDim2.new(0, 12, 1, -12)
	statusLabel.Size = UDim2.fromOffset(520, 40)
	statusLabel.BackgroundTransparency = 1
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextColor3 = Color3.new(1, 1, 1)
	statusLabel.TextStrokeTransparency = 0.4
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 14
	statusLabel.TextYAlignment = Enum.TextYAlignment.Bottom
	statusLabel.TextTransparency = 1
	statusLabel.TextStrokeTransparency = 1
	statusLabel.Parent = gui
end

local statusToken = 0
local function statusText(): string
	local preset = LightingPresets.get(currentPreset)
	local text = `Lighting: {preset.DisplayName}   Graphics: {currentTier}   (] lighting, [ graphics)`
	if RunService:IsStudio() then
		local lights, shadowed = ShadowBudget.stats()
		local zone = ZoneLighting.currentZone() or "outdoor"
		text ..= `\nZone: {zone}   shadows {shadowed}/{lights} lights (cap {GraphicsQuality.Tiers[currentTier].ShadowLights})`
	end
	return text
end

-- Hidden unless the F3 debug labels are on, photo mode is on, or a test key forced it.
local function showStatus(seconds: number?, forced: boolean?)
	-- Never over a screenshot: photo mode hides this label even when a key forced it.
	if PhotoMode.active() then
		return
	end
	if not forced and player:GetAttribute("DL_DebugLabels") ~= true then
		return
	end
	statusToken += 1
	local token = statusToken
	statusLabel.Text = statusText()
	statusLabel.TextTransparency = 0
	statusLabel.TextStrokeTransparency = 0.4
	task.delay(seconds or 4, function()
		if token == statusToken and not PhotoMode.active() then
			statusLabel.TextTransparency = 1
			statusLabel.TextStrokeTransparency = 1
		end
	end)
end

-- Decorative parts: hidden locally on presets without Decor.
local decorVisible = true
local function setDecorVisible(visible: boolean)
	decorVisible = visible
	for _, part in CollectionService:GetTagged(GraphicsQuality.DecorTag) do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end
CollectionService:GetInstanceAddedSignal(GraphicsQuality.DecorTag):Connect(function(part)
	if not decorVisible and part:IsA("BasePart") then
		part.LocalTransparencyModifier = 1
	end
end)

local function applyCurrent()
	LightingApplier.apply(currentPreset, currentTier)
	ZoneLighting.setBase(currentPreset, currentTier)
	player:SetAttribute(GraphicsQuality.Attribute, currentTier)
	ShadowBudget.setLimit(GraphicsQuality.Tiers[currentTier].ShadowLights)
	local decor = GraphicsQuality.Tiers[currentTier].Decor
	if decor ~= decorVisible then
		setDecorVisible(decor)
	end
end

-- Wait for the server to apply its preset, so our local changes land on top of it.
local serverPreset = Lighting:GetAttribute(LightingApplier.PresetAttribute)
while serverPreset == nil do
	Lighting:GetAttributeChangedSignal(LightingApplier.PresetAttribute):Wait()
	serverPreset = Lighting:GetAttribute(LightingApplier.PresetAttribute)
end
currentPreset = serverPreset
ShadowBudget.start()
PhotoMode.start()
BenchmarkShot.start()
ArrivalFacing.start()
applyCurrent()

-- If the server switches preset (e.g. a future day/night or map change), follow it.
Lighting:GetAttributeChangedSignal(LightingApplier.PresetAttribute):Connect(function()
	local name = Lighting:GetAttribute(LightingApplier.PresetAttribute)
	if typeof(name) == "string" then
		currentPreset = name
		applyCurrent()
	end
end)

-- If the player moves the graphics slider during play, follow it.
pcall(function()
	local gameSettings = UserSettings():GetService("UserGameSettings")
	gameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(function()
		if manualTier then
			return
		end
		local level = readSavedQualityLevel()
		if level then
			currentTier = GraphicsQuality.tierFromLevel(level)
			applyCurrent()
		end
	end)
end)

-- Preset picked in the settings menu (player attribute, see GraphicsQuality.ChoiceAttribute).
local function applyChoice()
	local choice = player:GetAttribute(GraphicsQuality.ChoiceAttribute)
	if choice == nil then
		return
	end
	if choice == "Auto" then
		manualTier = false
		currentTier = pickStartingTier()
	elseif typeof(choice) == "string" and GraphicsQuality.Tiers[choice] then
		manualTier = true
		currentTier = choice :: GraphicsQuality.Tier
	else
		return
	end
	applyCurrent()
	showStatus()
end
player:GetAttributeChangedSignal(GraphicsQuality.ChoiceAttribute):Connect(applyChoice)
applyChoice()

-- Studio readout: show the active zone for 3 s after every zone change; keep it
-- on screen (and current) the whole time photo mode is on.
if RunService:IsStudio() then
	ZoneLighting.ZoneChanged:Connect(function()
		if ZoneLighting.currentZone() == "Yard" or ZoneLighting.currentZone() == "Shed" then
			return
		end
		showStatus(3)
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if PhotoMode.active() then
				showStatus(1)
			end
		end
	end)
end

-- Test keys.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.RightBracket then
		local order = LightingPresets.Order
		local index = table.find(order, currentPreset) or 0
		currentPreset = order[index % #order + 1]
		applyCurrent()
		showStatus(nil, true)
	elseif input.KeyCode == Enum.KeyCode.LeftBracket then
		manualTier = true
		currentTier = GraphicsQuality.next(currentTier)
		applyCurrent()
		showStatus(nil, true)
	end
end)

-- Frame-rate watchdog: step down a tier if the game stays slow.
do
	local elapsed = 0
	local slowFor = 0
	local windowTime = 0
	local windowFrames = 0
	RunService.Heartbeat:Connect(function(dt)
		ZoneLighting.step(dt)
		ShadowBudget.step(dt)
		elapsed += dt
		if manualTier or currentTier == "Low" or elapsed < GraphicsQuality.WarmupSeconds then
			return
		end
		windowTime += dt
		windowFrames += 1
		if windowTime < 1 then
			return
		end
		local fps = windowFrames / windowTime
		windowTime = 0
		windowFrames = 0
		if fps < GraphicsQuality.LowFpsThreshold then
			slowFor += 1
		else
			slowFor = 0
		end
		if slowFor >= GraphicsQuality.LowFpsSeconds then
			slowFor = 0
			currentTier = GraphicsQuality.lower(currentTier)
			applyCurrent()
		end
	end)
end

showStatus()
