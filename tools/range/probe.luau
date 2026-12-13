-- Opt-in instrumented local build only. No remotes or simulated outcomes.
local run = game:GetService("RunService")
if not run:IsStudio() then
	return
end
local player = game:GetService("Players").LocalPlayer
local stats = game:GetService("Stats")
local quality = require(game:GetService("ReplicatedStorage").Shared.Graphics.GraphicsQuality)
player:GetAttributeChangedSignal("DL_InPractice"):Connect(function()
	if player:GetAttribute("DL_InPractice") then
		player:SetAttribute(quality.ChoiceAttribute, "Ultra")
	end
end)
local gui = Instance.new("ScreenGui")
gui.Name = "RangeSample"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local text = Instance.new("TextLabel")
text.Size = UDim2.new(0.86, 0, 0, 29)
text.Position = UDim2.fromScale(0.07, 0.82)
text.BackgroundColor3 = Color3.fromRGB(25, 27, 29)
text.TextColor3 = Color3.new(1, 1, 1)
text.Font = Enum.Font.Code
text.TextSize = 14
text.Text = "Sampling"
text.Visible = false
text.Parent = gui
local points = {
	{ 16.5, -210, 16.5, -202, 4.2 },
	{ 14.25, -209, 14.25, -202, 4.2 },
	{ -41, -211, -41, -202, 4.4 },
	{ -47.6, -209, -47.6, -202, 4.2 },
	{ -38.4, -209, -38.4, -202, 4.2 },
	{ 32, -211, 32, -202, 4.2 },
	{ 12, -246, -20, -320, 9 },
	{ 84, -447, 85, -490, 6 },
	{ 97, -561, 98, -592, 5 },
	{ 0, -206, 0, -300, 5 },
}
local index = 0
local frames = {}
local time = 0
game:GetService("UserInputService").InputBegan:Connect(function(input, used)
	if used or not player:GetAttribute("DL_InPractice") or player:GetAttribute("DL_MenuOpen") then
		return
	end
	if input.KeyCode == Enum.KeyCode.Period then
		text.Visible = not text.Visible
	elseif input.KeyCode == Enum.KeyCode.Comma then
		index = index % #points + 1
		local t = points[index]
		local char = player.Character
		local dest = Vector3.new(t[1], 3.2, t[2])
		local look = Vector3.new(t[3], t[5], t[4])
		char:PivotTo(CFrame.lookAt(dest, Vector3.new(t[3], 3.2, t[4])))
		local untilTime = os.clock() + 0.4
		run:BindToRenderStep("QALook", Enum.RenderPriority.Camera.Value + 1, function()
			local cam = workspace.CurrentCamera
			cam.CFrame = CFrame.lookAt(cam.CFrame.Position, look)
			if os.clock() > untilTime then
				run:UnbindFromRenderStep("QALook")
			end
		end)
		table.clear(frames)
		time = 0
	end
end)
run.RenderStepped:Connect(function(dt)
	if not player:GetAttribute("DL_InPractice") then
		return
	end
	time += dt
	table.insert(frames, dt)
	if time >= 5 then
		table.sort(frames)
		local n = #frames
		local count = 0
		for _, p in game:GetService("CollectionService"):GetTagged("DriftlineLoot") do
			if p:FindFirstChild("Display") then
				count += 1
			end
		end
		text.Text = string.format(
			"%s  %.1f fps   p95 %.1f ms   max %.1f ms   %d MB   %d instances   %d displays   %.1f Kbps in",
			tostring(player:GetAttribute(quality.Attribute)),
			n / time,
			frames[math.ceil(0.95 * n)] * 1000,
			frames[n] * 1000,
			stats:GetTotalMemoryUsageMb(),
			stats.InstanceCount,
			count,
			stats.DataReceiveKbps
		)
		table.clear(frames)
		time = 0
	end
end)
