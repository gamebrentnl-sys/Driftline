local run = game:GetService("RunService")
if not run:IsStudio() then
	return
end
-- Review place only (lock.project.json). Never act inside the full game.
if script.Parent:FindFirstChild("Server") then
	return
end
local shared = game:GetService("ReplicatedStorage").Shared
require(shared.Graphics.LightingApplier).apply("Frontier", "High")
local builder = require(script.Parent.Benchmark.Builder)
builder.build(workspace, CFrame.identity)
local spawn = Instance.new("SpawnLocation")
spawn.Anchored = true
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Size = Vector3.new(4, 1, 4)
spawn.CFrame = CFrame.new(0, 1, -29)
spawn.Parent = workspace
