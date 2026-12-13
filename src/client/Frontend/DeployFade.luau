--[[
	DeployFade

	The full-screen cover between the lobby and a match or the Proving Yard (spec 11, 6.6): an Ink
	fade (0.35 s in) with "DEPLOYING · <PLACE>" in the middle, held for a moment, then faded out.
	Local and purely visual; with reduced motion it cuts instead of fading.

	  DeployFade.play("DEPLOYING · SALLOW COAST", 1.2)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local FrontendSettings = require(script.Parent.FrontendSettings)

local DeployFade = {}

local FADE_IN = 0.35
local FADE_OUT = 0.5

local current: ScreenGui? = nil

-- text: shown in the middle. hold: seconds fully covered before it fades out.
function DeployFade.play(text: string, hold: number?)
	if current then
		current:Destroy()
		current = nil
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DriftlineDeployFade"
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local cover = Brand.frame(gui, "Cover", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Brand.Colors.Ink,
		BackgroundTransparency = 1,
	})
	local label = Brand.text(cover, "Text", text, Brand.Fonts.Title, 34, Brand.Colors.Text, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(900, 50),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	current = gui

	local instant = FrontendSettings.reducedMotion()
	local function go(transparency: number, seconds: number)
		if instant then
			cover.BackgroundTransparency = transparency
			label.TextTransparency = transparency
			return
		end
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad)
		TweenService:Create(cover, info, { BackgroundTransparency = transparency }):Play()
		TweenService:Create(label, info, { TextTransparency = transparency }):Play()
	end
	go(0, FADE_IN)
	task.delay(FADE_IN + (hold or 1.2), function()
		if current ~= gui then
			return
		end
		go(1, FADE_OUT)
		task.delay(FADE_OUT + 0.05, function()
			if current == gui then
				current = nil
			end
			gui:Destroy()
		end)
	end)
end

return DeployFade
