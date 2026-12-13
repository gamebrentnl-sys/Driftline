--[[
	ArrivalFacing (client)

	After a server teleport pad (BenchmarkMain) the player arrives facing the
	right way, but the camera keeps its old yaw and the first-person camera
	turns the character straight back. The server bumps the player attribute
	DL_ArrivalSeq and sets DL_ArrivalLook (a direction); this turns the camera
	to that direction on the next frames, keeping the camera's pitch flat.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArrivalFacing = {}

local FRAMES = 3 -- re-apply for a few frames: the camera module runs after a teleport

function ArrivalFacing.start()
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("DL_ArrivalSeq"):Connect(function()
		local look = player:GetAttribute("DL_ArrivalLook")
		if typeof(look) ~= "Vector3" then
			return
		end
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then
			return
		end
		flat = flat.Unit
		local left = FRAMES
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local camera = Workspace.CurrentCamera
			if camera then
				local position = camera.CFrame.Position
				camera.CFrame = CFrame.lookAt(position, position + flat)
			end
			left -= 1
			if left <= 0 and connection then
				connection:Disconnect()
			end
		end)
	end)
end

return ArrivalFacing
