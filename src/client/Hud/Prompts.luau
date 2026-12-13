--[[
	Prompts

	Interaction prompts (ProximityPrompt) in the Driftline style: a key chip,
	the action and object text, and a fill for hold-to-use prompts. Any prompt
	in the game uses this look automatically; a prompt that should keep the
	default Roblox look can set the attribute DriftlineDefaultPrompt = true.

	Input stays Roblox's own (keyboard, gamepad); on touch screens the chip is
	a button that holds the prompt, like the default one.
]]

local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HudStyle = require(script.Parent.HudStyle)

local COLORS = HudStyle.Colors

local Prompts = {}

local GAMEPAD_NAMES = {
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD_NAMES[prompt.GamepadKeyCode] or prompt.GamepadKeyCode.Name
	elseif inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	end
	local name = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	if name == "" then
		name = prompt.KeyboardKeyCode.Name
	end
	return string.upper(name)
end

local function build(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType, parent: Instance)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DriftlinePrompt"
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Size = UDim2.fromOffset(240, 48)
	billboard.SizeOffset = Vector2.new(0.5 - 22 / 240, 0)
	billboard.Adornee = prompt.Parent :: any
	billboard.Active = inputType == Enum.ProximityPromptInputType.Touch
	billboard.ResetOnSpawn = false

	local connections = {}

	-- Key chip (a button on touch screens).
	local chip = Instance.new("TextButton")
	chip.Name = "Key"
	chip.AutoButtonColor = false
	chip.BorderSizePixel = 0
	chip.Size = UDim2.fromOffset(44, 44)
	chip.Position = UDim2.fromOffset(0, 2)
	chip.BackgroundColor3 = COLORS.Panel
	chip.BackgroundTransparency = 0.15
	chip.Text = ""
	chip.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.Line
	stroke.Transparency = 0.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = chip
	local fill = HudStyle.frame(chip, {
		Name = "Hold",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = COLORS.Accent,
		BackgroundTransparency = 0.35,
	})
	HudStyle.text(chip, {
		Size = UDim2.fromScale(1, 1),
		TextSize = 18,
		Text = keyText(prompt, inputType),
		ZIndex = 2,
	})

	-- Action and object text in a panel to the right.
	local panel = HudStyle.panel(billboard, {
		Position = UDim2.fromOffset(50, 6),
		Size = UDim2.fromOffset(186, 36),
	})
	HudStyle.frame(panel, { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = COLORS.Amber })
	local action = HudStyle.text(panel, {
		Position = UDim2.fromOffset(10, 1),
		Size = UDim2.new(1, -14, 0, 20),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local object = HudStyle.text(panel, {
		Position = UDim2.fromOffset(10, 19),
		Size = UDim2.new(1, -14, 0, 15),
		TextSize = 12,
		FontFace = HudStyle.font(Enum.FontWeight.SemiBold),
		TextColor3 = COLORS.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local function refresh()
		action.Text = string.upper(prompt.ActionText)
		object.Text = prompt.ObjectText
		action.Size = if prompt.ObjectText == "" then UDim2.new(1, -14, 1, 0) else UDim2.new(1, -14, 0, 20)
	end
	refresh()
	table.insert(connections, prompt:GetPropertyChangedSignal("ActionText"):Connect(refresh))
	table.insert(connections, prompt:GetPropertyChangedSignal("ObjectText"):Connect(refresh))

	-- Hold progress.
	local holdTween: Tween? = nil
	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			if prompt.HoldDuration > 0 then
				fill.Size = UDim2.fromScale(1, 0)
				holdTween =
					TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), {
						Size = UDim2.fromScale(1, 1),
					});
				(holdTween :: Tween):Play()
			end
		end)
	)
	table.insert(
		connections,
		prompt.PromptButtonHoldEnded:Connect(function()
			if holdTween then
				holdTween:Cancel()
			end
			fill.Size = UDim2.fromScale(1, 0)
		end)
	)
	table.insert(
		connections,
		prompt.Triggered:Connect(function()
			stroke.Color = COLORS.Accent
			stroke.Transparency = 0
			task.delay(0.15, function()
				stroke.Color = COLORS.Line
				stroke.Transparency = 0.5
			end)
		end)
	)

	-- Touch: the chip holds the prompt.
	if inputType == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt then
		table.insert(
			connections,
			chip.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			connections,
			chip.InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldEnd()
				end
			end)
		)
	end

	billboard.Parent = parent
	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		billboard:Destroy()
	end
end

function Prompts.start(player: Player)
	local playerGui = player:WaitForChild("PlayerGui")
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt:GetAttribute("DriftlineDefaultPrompt") == true then
			return
		end
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			-- Client-side only: switches this prompt to our look for this player.
			prompt.Style = Enum.ProximityPromptStyle.Custom
		end
		local cleanup = build(prompt, inputType, playerGui)
		prompt.PromptHidden:Once(cleanup)
	end)
end

return Prompts
