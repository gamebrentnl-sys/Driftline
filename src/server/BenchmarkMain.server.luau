--[[
	Benchmark (server)

	Builds AAA_VisualBenchmark (Benchmark/Builder.luau) far from everything
	else. Step on the "TO AAA BENCHMARK" pad behind the spawn to go there, and
	on the pad at the corridor's back wall to come back. The "TO CALIBRATION
	ROOM" pad next to it leads to the neutral renderer calibration room.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Layout = require(ReplicatedStorage.Shared.Benchmark.Layout)
local Builder = require(script.Parent.Benchmark.Builder)
local CalibrationRoom = require(script.Parent.Benchmark.CalibrationRoom)

local COURSE_RETURN = Vector3.new(0, 4, -10)

local function pad(parent: Instance, name: string, cframe: CFrame, text: string, destination: CFrame)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = Vector3.new(6, 0.3, 6)
	p.CFrame = cframe
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 150, 40)
	p.CanCollide = false
	p.CanTouch = true
	p.CanQuery = false
	p.CastShadow = false
	p:SetAttribute("WorldSignText", text)
	p:AddTag("DriftlineWorldSign")
	local cooldown: { [Player]: number } = {}
	p.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end
		local now = os.clock()
		if (cooldown[player] or 0) > now then
			return
		end
		cooldown[player] = now + 3
		pcall(function()
			player:RequestStreamAroundAsync(destination.Position, 5)
		end)
		if character.Parent then
			character:PivotTo(destination)
			-- The client turns its camera to face the arrival direction
			-- (client/Rendering/ArrivalFacing): the first-person camera keeps its
			-- old yaw otherwise and turns the character straight back.
			player:SetAttribute("DL_ArrivalLook", destination.LookVector)
			player:SetAttribute("DL_ArrivalSeq", (player:GetAttribute("DL_ArrivalSeq") or 0) + 1)
		end
	end)
	p.Parent = parent
	return p
end

local existing = Workspace:FindFirstChild(Builder.ModelName)
if existing then
	existing:Destroy()
end

local started = os.clock()
local model = Builder.build(Workspace)
local origin = Layout.Origin
-- Arrival: the hero camera spot, facing down the corridor (-Z).
local hero = Layout.Cameras.Hero
local arrival = origin * CFrame.lookAt(Layout.Spawn, Vector3.new(hero.look.X, Layout.Spawn.Y, hero.look.Z))
pad(model, "PadBackToCourse", origin * CFrame.new(4, 0.16, 6.2), "BACK TO COURSE", CFrame.new(COURSE_RETURN))
pad(Workspace, "PadToBenchmark", CFrame.new(-30, 0.2, -24), "TO AAA BENCHMARK", arrival)

-- Renderer calibration room (docs/benchmark/CALIBRATION.md).
local oldRoom = Workspace:FindFirstChild(CalibrationRoom.ModelName)
if oldRoom then
	oldRoom:Destroy()
end
local room = CalibrationRoom.build(Workspace)
local roomAt = CalibrationRoom.Origin
local roomArrival = roomAt
	* CFrame.lookAt(CalibrationRoom.Arrival, Vector3.new(0, CalibrationRoom.Arrival.Y, 0))
pad(room, "PadRoomBack", roomAt * CFrame.new(-6, 0.16, -17), "BACK TO COURSE", CFrame.new(COURSE_RETURN))
pad(Workspace, "PadToCalibration", CFrame.new(-30, 0.2, -32), "TO CALIBRATION ROOM", roomArrival)
print(string.format("[Benchmark] AAA_VisualBenchmark built in %.2f s", os.clock() - started))
