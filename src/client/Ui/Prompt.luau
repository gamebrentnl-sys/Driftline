--[[
	Prompt

	The one interaction prompt (spec 7.9), used by Hud/Prompts (every
	ProximityPrompt) and Loot/LootScanner (floor items, boxes):

	  [KEY]  ACTION               <- Chip key cap + Label action
	         Object name          <- BodySmall object
	  loot adds: item icon, 3 px rarity edge, rarity name in rarity colour
	  hold prompts: 3 px Accent bar under the plate that fills over the hold time

	DL_PromptStyle = "Compact" shows key + action only.

	  local prompt = Prompt.new(parent)
	  prompt:set({ key = "F", action = "PICK UP", object = "Field kit", icon = "heal_fieldkit",
	               edge = rarityColor, rarity = "Rare", rarityColor = color })
	  prompt:setHold(0.4)   -- 0..1, nil hides the bar
	  prompt:show() / prompt:hide()
	  prompt.root           -- the Frame, size Prompt.Width x Prompt.Height
]]

local Players = game:GetService("Players")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Ui.UiTheme)
local Icon = require(script.Parent.Icon)
local Motion = require(script.Parent.Motion)
local Plate = require(script.Parent.Plate)

local Prompt = {}
Prompt.__index = Prompt

Prompt.Width = 300
Prompt.Height = 56

export type Info = {
	key: string?,
	action: string?,
	object: string?,
	icon: string?,
	edge: Color3?,
	rarity: string?,
	rarityColor: Color3?,
	touch: boolean?,
}

function Prompt.compact(): boolean
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("DL_PromptStyle") == "Compact"
end

local function label(parent: Instance, name: string, token: string, color: Color3): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextColor3 = color
	text.TextStrokeColor3 = UiTheme.Color.Ink
	text.TextStrokeTransparency = 0.6
	text.TextTruncate = Enum.TextTruncate.AtEnd
	UiTheme.applyType(text, token)
	text.Parent = parent
	return text
end

function Prompt.new(parent: Instance?, touch: boolean?)
	local self = setmetatable({}, Prompt)

	local root = Plate.new(parent, {
		style = "Hud",
		name = "Prompt",
		size = UDim2.fromOffset(Prompt.Width, Prompt.Height),
		edge = UiTheme.Color.TextPrimary,
	})
	self.root = root
	self._basePosition = root.Position

	-- Key cap (a button on touch screens so it can hold the prompt).
	local key = Instance.new(if touch then "TextButton" else "TextLabel")
	key.Name = "Key"
	key.BorderSizePixel = 0
	key.BackgroundColor3 = UiTheme.Color.PlateRaised
	key.BackgroundTransparency = 0.05
	key.Position = UDim2.fromOffset(12, 12)
	key.Size = UDim2.fromOffset(32, 32)
	key.TextColor3 = UiTheme.Color.TextPrimary
	key.Text = ""
	UiTheme.applyType(key :: any, "KeyCap")
	key.ZIndex = 3
	key.Parent = root
	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = UiTheme.Color.Stroke
	keyStroke.Transparency = 0.7
	keyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	keyStroke.Parent = key
	self.key = key
	self._keyStroke = keyStroke

	self._iconHolder = Instance.new("Frame")
	self._iconHolder.Name = "IconHolder"
	self._iconHolder.BackgroundTransparency = 1
	self._iconHolder.Position = UDim2.fromOffset(54, 14)
	self._iconHolder.Size = UDim2.fromOffset(28, 28)
	self._iconHolder.Parent = root
	self._icon = nil :: GuiObject?
	self._iconId = nil :: string?

	self._action = label(root, "Action", "Label", UiTheme.Color.TextPrimary)
	self._object = label(root, "Object", "BodySmall", UiTheme.Color.TextSecondary)
	self._rarity = label(root, "Rarity", "Caption", UiTheme.Color.TextPrimary)
	self._rarity.TextXAlignment = Enum.TextXAlignment.Right

	-- Hold bar under the plate.
	local holdTrack = Instance.new("Frame")
	holdTrack.Name = "HoldTrack"
	holdTrack.BorderSizePixel = 0
	holdTrack.BackgroundColor3 = UiTheme.Color.Track
	holdTrack.BackgroundTransparency = 0.35
	holdTrack.AnchorPoint = Vector2.new(0, 1)
	holdTrack.Position = UDim2.fromScale(0, 1)
	holdTrack.Size = UDim2.new(1, 0, 0, 3)
	holdTrack.Visible = false
	holdTrack.ZIndex = 4
	holdTrack.Parent = root
	local holdFill = Instance.new("Frame")
	holdFill.Name = "Fill"
	holdFill.BorderSizePixel = 0
	holdFill.BackgroundColor3 = UiTheme.Color.Accent
	holdFill.Size = UDim2.fromScale(0, 1)
	holdFill.Parent = holdTrack
	self._holdTrack = holdTrack
	self._holdFill = holdFill

	self:set({})
	return self
end

function Prompt:set(info: Info)
	local compact = Prompt.compact()
	local hasIcon = info.icon ~= nil and not compact
	local hasObject = info.object ~= nil and info.object ~= "" and not compact
	local hasRarity = info.rarity ~= nil and not compact

	self.key.Text = info.key or ""
	self._keyStroke.Transparency = 0.7

	local edge = self.root:FindFirstChild("Edge")
	if edge and edge:IsA("Frame") then
		edge.BackgroundColor3 = info.edge or UiTheme.Color.TextPrimary
	end

	-- Icon (rebuilt only when it changes).
	if self._iconId ~= (if hasIcon then info.icon else nil) then
		if self._icon then
			self._icon:Destroy()
			self._icon = nil
		end
		self._iconId = if hasIcon then info.icon else nil
		if hasIcon then
			self._icon = Icon.new(self._iconHolder, info.icon, 28, info.edge or UiTheme.Color.TextPrimary)
		end
	end
	self._iconHolder.Visible = hasIcon

	local textX = if hasIcon then 92 else 54
	local width = if compact then 150 else Prompt.Width
	self.root.Size = UDim2.fromOffset(width, if compact then 44 else Prompt.Height)
	self.key.Position = UDim2.fromOffset(12, if compact then 6 else 12)
	self._action.Text = string.upper(info.action or "")
	self._object.Text = info.object or ""
	self._object.Visible = hasObject
	if hasObject then
		self._action.Position = UDim2.fromOffset(textX, 6)
		self._action.Size = UDim2.new(1, -textX - 8, 0, 24)
		self._object.Position = UDim2.fromOffset(textX, 28)
		self._object.Size = UDim2.new(1, -textX - (if hasRarity then 88 else 8), 0, 22)
	else
		self._action.Position = UDim2.fromOffset(textX, 0)
		self._action.Size = UDim2.new(1, -textX - 8, 1, 0)
	end
	self._rarity.Visible = hasRarity
	if hasRarity then
		self._rarity.Text = string.upper(info.rarity :: string)
		self._rarity.TextColor3 = info.rarityColor or UiTheme.Color.TextPrimary
		self._rarity.AnchorPoint = Vector2.new(1, 0)
		self._rarity.Position = UDim2.new(1, -10, 0, 30)
		self._rarity.Size = UDim2.fromOffset(80, 20)
	end
end

-- 0..1 fills the hold bar; nil hides it.
function Prompt:setHold(fraction: number?)
	self._holdTrack.Visible = fraction ~= nil
	if fraction then
		self._holdFill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	end
end

-- Brief outline when the prompt fires.
function Prompt:flash()
	self._keyStroke.Color = UiTheme.Color.Accent
	self._keyStroke.Transparency = 0
	task.delay(0.15, function()
		if self.key.Parent then
			self._keyStroke.Color = UiTheme.Color.Stroke
			self._keyStroke.Transparency = 0.7
		end
	end)
end

-- Fade in and rise 6 px (0.12 s). Reduced motion: just appear.
function Prompt:show()
	local root: Frame = self.root
	local target = self._basePosition
	root.Visible = true
	if Motion.reduced() then
		root.Position = target
		return
	end
	root.Position = target + UDim2.fromOffset(0, 6)
	Motion.tween(root, UiTheme.Motion.Fast, { Position = target })
end

function Prompt:hide()
	self.root.Visible = false
end

function Prompt:setBasePosition(position: UDim2)
	self._basePosition = position
	self.root.Position = position
end

function Prompt:destroy()
	self.root:Destroy()
end

return Prompt
