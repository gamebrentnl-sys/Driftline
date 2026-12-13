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
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Prompt = require(script.Parent.Parent.Ui.Prompt)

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
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DriftlinePrompt"
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Size = UDim2.fromOffset(Prompt.Width, Prompt.Height)
	billboard.SizeOffset = Vector2.new(0.5 - 28 / Prompt.Width, 0)
	billboard.Adornee = prompt.Parent :: any
	billboard.Active = touch
	billboard.ResetOnSpawn = false

	local connections = {}
	local view = Prompt.new(billboard, touch)
	local function refresh()
		view:set({
			key = keyText(prompt, inputType),
			action = prompt.ActionText,
			object = prompt.ObjectText,
		})
	end
	refresh()
	table.insert(connections, prompt:GetPropertyChangedSignal("ActionText"):Connect(refresh))
	table.insert(connections, prompt:GetPropertyChangedSignal("ObjectText"):Connect(refresh))

	-- Hold progress: the bar under the plate fills over the hold time.
	local holdConnection: RBXScriptConnection? = nil
	local function stopHold()
		if holdConnection then
			holdConnection:Disconnect()
			holdConnection = nil
		end
		view:setHold(nil)
	end
	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			if prompt.HoldDuration > 0 then
				stopHold()
				local started = os.clock()
				holdConnection = RunService.RenderStepped:Connect(function()
					view:setHold((os.clock() - started) / prompt.HoldDuration)
				end)
			end
		end)
	)
	table.insert(connections, prompt.PromptButtonHoldEnded:Connect(stopHold))
	table.insert(
		connections,
		prompt.Triggered:Connect(function()
			stopHold()
			view:flash()
		end)
	)

	-- Touch: the chip holds the prompt.
	if touch or prompt.ClickablePrompt then
		table.insert(
			connections,
			view.key.InputBegan:Connect(function(input)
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
			view.key.InputEnded:Connect(function(input)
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
	view:show()
	return function()
		stopHold()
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
