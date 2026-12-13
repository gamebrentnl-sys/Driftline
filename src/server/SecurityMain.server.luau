--[[
	Security entry point: starts the movement monitor, clears per-player
	security state when players leave, and runs the security self-test in
	Studio when Workspace has the attribute DriftlineSecurityTests = true.
	Remote handlers use Server.Security.RemoteGuard directly.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MovementMonitor = require(script.Parent.Security.MovementMonitor)
local RemoteGuard = require(script.Parent.Security.RemoteGuard)

MovementMonitor.start()

Players.PlayerRemoving:Connect(function(player)
	RemoteGuard.forgetPlayer(player)
end)

if RunService:IsStudio() and Workspace:GetAttribute("DriftlineSecurityTests") == true then
	task.spawn(function()
		require(script.Parent.Security.SelfTest).run()
	end)
end
