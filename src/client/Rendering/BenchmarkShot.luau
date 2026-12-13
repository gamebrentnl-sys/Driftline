--[[
	BenchmarkShot (client, Studio only)

	Key - (minus) puts you on the AAA_VisualBenchmark lock camera with your
	weapon in hand: the character is moved so its eye is at Layout.Cameras.Hero
	and the camera looks at the hero target. Press it again for the next
	gameplay camera (Corridor, Reactor, Gallery, Door, Maintenance). Unlike
	PhotoMode (=), the HUD and first-person weapon stay visible: this is the
	"real gameplay frame" for the side-by-side with the reference.
	Docs: docs/benchmark/BENCHMARK.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Layout = require(ReplicatedStorage.Shared.Benchmark.Layout)

local BenchmarkShot = {}

local ORDER = { "Lock", "Hero", "Corridor", "Reactor", "Gallery", "Door", "Maintenance" }
local index = 0
local installing = false

local function go(name: string)
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local model = Workspace:FindFirstChild("AAA_VisualBenchmark")
	local origin = model and model:GetAttribute("BenchmarkOrigin")
	local cam = if name == "Lock"
		then { pos = Vector3.new(1, 5.2, -50), look = Vector3.new(-0.6, 5.4, -64) }
		else Layout.Cameras[name]
	if not (root and head and typeof(origin) == "CFrame" and cam) then
		return
	end
	if name == "Lock" and model and not installing then
		installing = true
		task.spawn(function()
			local ok, err = pcall(function()
				require(script.Parent.LockPreview).install(model)
			end)
			installing = false
			if not ok then
				warn(err)
			end
		end)
	end
	local eye = origin:PointToWorldSpace(cam.pos)
	local target = origin:PointToWorldSpace(cam.look)
	-- Eye height above the root, measured on the live rig.
	local rise = head.Position.Y - root.Position.Y + 0.4
	local feet = eye - Vector3.new(0, rise, 0)
	local flat = Vector3.new(target.X, feet.Y, target.Z)
	character:PivotTo(CFrame.lookAt(feet, flat))
	root.AssemblyLinearVelocity = Vector3.zero
	-- The default camera keeps its own yaw/pitch and would turn straight back
	-- after a single CFrame write (round 1: the Reactor frame showed a wall).
	-- Hold the look direction for half a second after the camera scripts run,
	-- so the camera module adopts it.
	local name_ = "DL_BenchmarkShot"
	local untilTime = os.clock() + 0.5
	RunService:UnbindFromRenderStep(name_)
	RunService:BindToRenderStep(name_, Enum.RenderPriority.Camera.Value + 1, function()
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CFrame = CFrame.lookAt(camera.CFrame.Position, target)
		end
		if os.clock() > untilTime then
			RunService:UnbindFromRenderStep(name_)
		end
	end)
	print(`[Benchmark] gameplay camera {name}`)
end

function BenchmarkShot.start()
	if not RunService:IsStudio() then
		return
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.Minus then
			return
		end
		index = index % #ORDER + 1
		go(ORDER[index])
	end)
end

return BenchmarkShot
