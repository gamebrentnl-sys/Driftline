local run = game:GetService("RunService")
if not run:IsStudio() then
	return
end
local plr = game:GetService("Players").LocalPlayer
local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = plr:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.fromScale(0.5, 0.99)
label.Size = UDim2.new(0.92, 0, 0, 34)
label.BackgroundColor3 = Color3.fromRGB(21, 29, 34)
label.TextColor3 = Color3.new(1, 1, 1)
label.TextSize = 15
label.Font = Enum.Font.Code
label.TextWrapped = true
label.Text = "Loading Kelvin-9"
label.Parent = gui
local ok, err = pcall(function()
	local model = workspace:WaitForChild("AAA_VisualBenchmark", 15)
	assert(model, "Benchmark unavailable")
	local rendering = assert(
		game:GetService("ReplicatedStorage"):WaitForChild("ReviewRendering", 15),
		"ReviewRendering missing"
	)
	local zone = require(rendering:WaitForChild("ZoneLighting"))
	zone.setBase("Frontier", "High")
	local shots = {
		{ Vector3.new(1, 5.2, -50), Vector3.new(-0.6, 5.4, -64) },
		{ Vector3.new(-2, 5.2, -55), Vector3.new(-7, 6, -59) },
		{ Vector3.new(2.4, 5.2, -55), Vector3.new(6, 5.8, -62) },
	}
	local index = 1
	local visible, post = true, true
	local stat = ""
	local timer, frames = 0, 0
	local camera = workspace.CurrentCamera
	run:BindToRenderStep("LockReview", Enum.RenderPriority.Last.Value, function(dt)
		if index <= #shots then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.FieldOfView = 70
			camera.CFrame = CFrame.lookAt(shots[index][1], shots[index][2])
			camera.Focus = CFrame.new(shots[index][2])
		end
		zone.step(dt)
		timer += dt
		frames += 1
		if timer > 2 then
			stat = string.format(
				"%.1f ms mean  %d fps  %d MB",
				timer * 1000 / frames,
				math.floor(frames / timer + 0.5),
				game:GetService("Stats"):GetTotalMemoryUsageMb()
			)
			timer, frames = 0, 0
		end
	end)
	label.Text = "Loading PBR"
	local set, note = require(rendering:WaitForChild("LockPreview")).install(model)
	assert(set, note)
	game:GetService("UserInputService").InputBegan:Connect(function(input, used)
		if used then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			visible = not visible
			set(visible)
		elseif input.KeyCode == Enum.KeyCode.N then
			index = index % 4 + 1
			if index == 4 then
				camera.CameraType = Enum.CameraType.Custom
			end
		elseif input.KeyCode == Enum.KeyCode.P then
			post = not post
			for _, e in game:GetService("Lighting"):GetChildren() do
				if e:IsA("PostEffect") and e.Name:match("^Driftline") then
					if not post then
						e:SetAttribute("Previous", e.Enabled)
					end
					e.Enabled = post and e:GetAttribute("Previous") == true
				end
			end
		end
	end)
	while task.wait(0.3) do
		label.Text = string.format(
			"B  %s    N  %s    P  %s    %s    %s",
			if visible then note else "Original",
			if index == 4 then "Walk" else "View " .. index,
			if post then "Graded" else "Raw",
			zone.currentZone() or "Outdoor",
			stat
		)
	end
end)
if not ok then
	label.Text = tostring(err)
	warn(err)
end
