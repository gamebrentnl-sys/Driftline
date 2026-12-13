--[[
	PhotoMode (client, Studio only)

	Key \ (backslash) cycles the fixed cameras in Shared.Graphics.PhotoCams,
	then returns to the normal camera. While active:
	  - the camera is Scriptable, FOV from PhotoCams
	  - the HUD and viewmodel are hidden (the PresentationGate flag does that)
	  - the player attribute DL_PhotoMode is true
	  - the shot name shows in the corner for PhotoCams.LabelSeconds, so
	    screenshots stay clean afterwards.
	Used to take comparable screenshots for tools/art/screenshot_metrics.py
	(see docs/art/BASELINE.md).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PhotoCams = require(ReplicatedStorage.Shared.Graphics.PhotoCams)
local PresentationGate = require(ReplicatedStorage.Shared.Frontend.PresentationGate)

local PhotoMode = {}

local STEP_NAME = "DriftlinePhotoMode"
local ATTRIBUTE = "DL_PhotoMode"

local player = Players.LocalPlayer
local index = 0 -- 0 = off
local savedType: Enum.CameraType? = nil
local savedFov: number? = nil
local stepBound = false
local label: TextLabel? = nil
local labelToken = 0

local function getLabel(): TextLabel
	if label then
		return label
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PhotoModeLabel"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1000
	gui.Parent = player:WaitForChild("PlayerGui")
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(1, 0)
	text.Position = UDim2.new(1, -12, 0, 12)
	text.Size = UDim2.fromOffset(320, 24)
	text.BackgroundTransparency = 1
	text.TextXAlignment = Enum.TextXAlignment.Right
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Font = Enum.Font.GothamBold
	text.TextSize = 16
	text.TextTransparency = 1
	text.TextStrokeTransparency = 1
	text.Parent = gui
	label = text
	return text
end

local function flashLabel(text: string)
	local l = getLabel()
	labelToken += 1
	local token = labelToken
	l.Text = text
	l.TextTransparency = 0
	l.TextStrokeTransparency = 0.4
	task.delay(PhotoCams.LabelSeconds, function()
		if token == labelToken then
			l.TextTransparency = 1
			l.TextStrokeTransparency = 1
		end
	end)
end

local function originFor(set: PhotoCams.Set): CFrame?
	local folder = Workspace:FindFirstChild(set.originFolder)
	local value = folder and folder:GetAttribute(set.originAttribute)
	if typeof(value) == "CFrame" then
		return value
	end
	return nil
end

local function leave()
	if stepBound then
		RunService:UnbindFromRenderStep(STEP_NAME)
		stepBound = false
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = savedType or Enum.CameraType.Custom
		if savedFov then
			camera.FieldOfView = savedFov
		end
	end
	savedType = nil
	savedFov = nil
	index = 0
	player:SetAttribute(ATTRIBUTE, nil)
	PresentationGate.set(false)
end

local function show(entry: { set: PhotoCams.Set, cam: PhotoCams.Cam }): boolean
	local camera = Workspace.CurrentCamera
	local origin = originFor(entry.set)
	if not camera or not origin then
		return false
	end
	if savedType == nil then
		savedType = if camera.CameraType == Enum.CameraType.Scriptable
			then Enum.CameraType.Custom
			else camera.CameraType
		savedFov = camera.FieldOfView
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = PhotoCams.FieldOfView
	camera.CFrame = PhotoCams.worldCFrame(origin, entry.cam)
	player:SetAttribute(ATTRIBUTE, true)
	PresentationGate.set(true)
	if not stepBound then
		stepBound = true
		RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 20, function()
			local current = PhotoCams.flatten()[index]
			local cam = Workspace.CurrentCamera
			local o = current and originFor(current.set)
			if cam and current and o then
				cam.CFrame = PhotoCams.worldCFrame(o, current.cam)
			end
		end)
	end
	return true
end

-- Next camera, or off after the last one. Returns the active shot name or nil.
function PhotoMode.cycle(): string?
	local list = PhotoCams.flatten()
	local nextIndex = index + 1
	while nextIndex <= #list do
		index = nextIndex
		if show(list[nextIndex]) then
			flashLabel(`{list[nextIndex].cam.name} ({nextIndex}/{#list})`)
			return list[nextIndex].cam.name
		end
		nextIndex += 1
	end
	leave()
	return nil
end

function PhotoMode.active(): boolean
	return index > 0
end

function PhotoMode.current(): (string?, number)
	local entry = PhotoCams.flatten()[index]
	return entry and entry.cam.name, index
end

function PhotoMode.start()
	if not RunService:IsStudio() then
		return
	end
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.BackSlash then
			PhotoMode.cycle()
		end
	end)
end

return PhotoMode
