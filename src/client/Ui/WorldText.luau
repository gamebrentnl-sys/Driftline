--[[
	WorldText

	Renders text that lives in the world, on the client only. The server never
	creates BillboardGuis for this; it tags an anchor part instead:

	  DriftlineWorldSign    attribute WorldSignText (string)
	      Wayfinding players need (teleport pads, area signs). Styled sign,
	      visible within 60 studs, fading from 40 studs.
	  DriftlineDebugLabel   attributes DebugLabelText (string), DebugLabelRange (number)
	      Developer text. Only drawn while LocalPlayer attribute DL_DebugLabels
	      is true. F4 toggles it (Studio, place owner or DriftlineDeveloper,
	      the same gate as the F3 overlay). Default off.

	Spec: docs/specs/hud-interface.md section 8.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudConfig = require(game:GetService("ReplicatedStorage").Shared.Hud.HudConfig)
local HudStyle = require(script.Parent.Parent.Hud.HudStyle)

local WorldText = {}

WorldText.SignTag = "DriftlineWorldSign"
WorldText.DebugTag = "DriftlineDebugLabel"
WorldText.SignMaxDistance = 60
WorldText.SignFadeStart = 40
WorldText.SignCullDistance = 80
WorldText.DebugAttribute = "DL_DebugLabels"

local COLORS = HudStyle.Colors
local INK = Color3.fromRGB(11, 14, 19)

type Entry = {
	anchor: BasePart,
	billboard: BillboardGui,
	fade: { GuiObject }?,
	kind: string,
}

local entries: { [Instance]: Entry } = {}
local fadingSigns: { Entry } = {}
local player: Player? = nil

-- Same gate as the F3 overlay.
local function allowed(plr: Player): boolean
	if HudConfig.Debug.AllowEveryone or RunService:IsStudio() then
		return true
	end
	if plr:GetAttribute("DriftlineDeveloper") == true then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == plr.UserId
end
WorldText.allowed = allowed

local function newBillboard(anchor: BasePart, size: UDim2): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WorldText"
	billboard.Size = size
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = false
	billboard.ResetOnSpawn = false
	billboard.Adornee = anchor
	billboard.Parent = anchor
	return billboard
end

local function buildSign(anchor: BasePart): Entry
	local billboard = newBillboard(anchor, UDim2.fromOffset(240, 40))
	billboard.StudsOffset = Vector3.new(0, 5, 0)
	billboard.MaxDistance = WorldText.SignMaxDistance

	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.BackgroundColor3 = Color3.fromRGB(27, 33, 43)
	plate.BackgroundTransparency = 0.15
	plate.BorderSizePixel = 0
	plate.Size = UDim2.fromScale(1, 1)
	plate.Parent = billboard

	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.BackgroundColor3 = COLORS.Accent
	edge.BorderSizePixel = 0
	edge.Size = UDim2.new(0, 3, 1, 0)
	edge.Parent = plate

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(14, 0)
	label.Size = UDim2.new(1, -22, 1, 0)
	label.FontFace = HudStyle.font(Enum.FontWeight.Bold)
	label.TextSize = 20
	label.TextColor3 = COLORS.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = string.upper(tostring(anchor:GetAttribute("WorldSignText") or ""))
	label.Parent = plate

	return { anchor = anchor, billboard = billboard, fade = { plate, edge, label }, kind = "sign" }
end

local function buildDebug(anchor: BasePart): Entry
	local billboard = newBillboard(anchor, UDim2.fromOffset(280, 24))
	billboard.MaxDistance = tonumber(anchor:GetAttribute("DebugLabelRange")) or 90
	billboard.Enabled = false
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = HudStyle.font(Enum.FontWeight.SemiBold)
	label.TextSize = 15
	label.TextColor3 = COLORS.Amber
	label.TextStrokeColor3 = INK
	label.TextStrokeTransparency = 0.35
	label.Text = "DEV · " .. tostring(anchor:GetAttribute("DebugLabelText") or "")
	label.Parent = billboard
	return { anchor = anchor, billboard = billboard, kind = "debug" }
end

local function debugOn(): boolean
	return player ~= nil and player:GetAttribute(WorldText.DebugAttribute) == true
end

local function onAdded(instance: Instance, kind: string)
	if not instance:IsA("BasePart") or entries[instance] then
		return
	end
	local entry = if kind == "sign" then buildSign(instance) else buildDebug(instance)
	if kind == "debug" then
		entry.billboard.Enabled = debugOn()
	else
		table.insert(fadingSigns, entry)
	end
	entries[instance] = entry
end

local function onRemoved(instance: Instance)
	local entry = entries[instance]
	if not entry then
		return
	end
	entries[instance] = nil
	local index = table.find(fadingSigns, entry)
	if index then
		table.remove(fadingSigns, index)
	end
	entry.billboard:Destroy()
end

local function refreshDebug()
	local on = debugOn()
	for _, entry in entries do
		if entry.kind == "debug" then
			entry.billboard.Enabled = on
		end
	end
end

-- Signs fade out between SignFadeStart and SignMaxDistance; far ones are skipped.
local function stepSigns()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local origin = camera.CFrame.Position
	local span = math.max(WorldText.SignMaxDistance - WorldText.SignFadeStart, 1)
	for _, entry in fadingSigns do
		local distance = (entry.anchor.Position - origin).Magnitude
		local visible = distance <= WorldText.SignCullDistance
		if entry.billboard.Enabled ~= visible then
			entry.billboard.Enabled = visible
		end
		if visible and entry.fade then
			local alpha = math.clamp((distance - WorldText.SignFadeStart) / span, 0, 1)
			for _, object in entry.fade do
				if object:IsA("TextLabel") then
					object.TextTransparency = alpha
				else
					object.BackgroundTransparency = 0.15 + 0.85 * alpha
				end
			end
		end
	end
end

function WorldText.start()
	if player then
		return
	end
	local localPlayer = Players.LocalPlayer
	player = localPlayer

	for _, spec in { { WorldText.SignTag, "sign" }, { WorldText.DebugTag, "debug" } } do
		local tag, kind = spec[1], spec[2]
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			onAdded(instance, kind)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(onRemoved)
		for _, instance in CollectionService:GetTagged(tag) do
			onAdded(instance, kind)
		end
	end

	localPlayer:GetAttributeChangedSignal(WorldText.DebugAttribute):Connect(refreshDebug)
	RunService.RenderStepped:Connect(stepSigns)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.F4 or not allowed(localPlayer) then
			return
		end
		localPlayer:SetAttribute(WorldText.DebugAttribute, not debugOn())
	end)
end

return WorldText
