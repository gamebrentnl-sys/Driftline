--[[
	Motion

	Reduced-motion aware tweening for the HUD (spec 4.4). With
	GuiService.ReducedMotionEnabled or the player's DL_ReducedMotion the tween
	time is 0 (the end state is applied at once) and pulses do not start.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Motion = {}

function Motion.reduced(): boolean
	local ok, value = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	if ok and value == true then
		return true
	end
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("DL_ReducedMotion") == true
end

function Motion.reducedFlashes(): boolean
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("DL_ReducedFlashes") == true
end

-- Plays a tween, or applies the goal immediately when motion is reduced.
-- Returns the Tween (or nil when it snapped).
function Motion.tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween?
	if Motion.reduced() then
		for key, value in goal do
			(instance :: any)[key] = value
		end
		return nil
	end
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

-- A looping pulse (the info should repeat); nil when motion or flashes are reduced.
function Motion.pulse(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween?
	if Motion.reduced() or Motion.reducedFlashes() then
		return nil
	end
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

return Motion
