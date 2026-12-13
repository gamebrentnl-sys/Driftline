--!strict
--[[
	SkinSpike (client, Studio only) - task H0 of docs/specs/hands-and-characters.md.

	Does nothing unless Workspace attribute DL_SkinSpike is true (set it in the
	Properties/Attributes panel or with the Studio MCP before pressing Play).
	Expects the two spike FBX files imported as models here:
	    ReplicatedStorage.DriftlineAssets.Spikes.SkinTestArms
	    ReplicatedStorage.DriftlineAssets.Spikes.SkinTestBody
	(assets/models/spikes/*.fbx, 3D Importer, rig type R15 first, then Custom if it fails).

	Checks (results are printed with the [SkinSpike] prefix and stored as
	Workspace attributes DL_SkinSpike_<check> = "PASS ..." / "FAIL ..." / "INFO ..."):
	    arms     skinned arms under the camera; Bone.Transform wave runs
	    scale    Model:ScaleTo(1.2) scales the bones (bone offset ratio 1.2)
	    body     skinned body inside the local character; legs/arms bones/parts move
	    viewport same body in a ViewportFrame WorldModel (bottom-left corner)
	Press F9/console to read the log. Visual judgement (does the mesh really bend?)
	is by screenshot: see section 14 of the spec.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end
if not workspace:GetAttribute("DL_SkinSpike") then
	return
end

local TAG = "[SkinSpike] "
local function report(check: string, text: string)
	print(TAG .. check .. ": " .. text)
	workspace:SetAttribute("DL_SkinSpike_" .. check, text)
end

local assets = ReplicatedStorage:WaitForChild("DriftlineAssets", 10)
local spikes = assets and assets:WaitForChild("Spikes", 10)
if not spikes then
	report("setup", "FAIL ReplicatedStorage.DriftlineAssets.Spikes missing (import the two FBX files)")
	return
end

local function describe(inst: Instance): string
	local lines = {}
	for _, d in inst:GetDescendants() do
		table.insert(lines, d.ClassName .. " " .. d:GetFullName():gsub("^.-Spikes%.", ""))
	end
	return table.concat(lines, "; ")
end

local function bonesOf(inst: Instance): { Bone }
	local out = {}
	for _, d in inst:GetDescendants() do
		if d:IsA("Bone") then
			table.insert(out, d)
		end
	end
	return out
end

local function meshParts(inst: Instance): { MeshPart }
	local out = {}
	for _, d in inst:GetDescendants() do
		if d:IsA("MeshPart") then
			table.insert(out, d)
		end
	end
	return out
end

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

---------------------------------------------------------------------------
-- (a) arms under the camera
---------------------------------------------------------------------------
local armsSrc = spikes:FindFirstChild("SkinTestArms")
local armsClone: Instance? = nil
local armBones: { Bone } = {}
local armParts: { MeshPart } = {}
if not armsSrc then
	report("arms", "FAIL SkinTestArms not found; children: " .. describe(spikes))
else
	local clone = armsSrc:Clone()
	armsClone = clone
	armParts = meshParts(clone)
	armBones = bonesOf(clone)
	report(
		"structure_arms",
		`INFO class={clone.ClassName} meshParts={#armParts} bones={#armBones} :: {describe(clone)}`
	)
	for _, p in armParts do
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	clone.Parent = camera
	if #armBones < 2 then
		report("arms", "FAIL fewer than 2 Bone instances found (importer produced no skinning bones)")
	end
end

-- Scale check (once, before animation): offset of bone B relative to A, then ScaleTo(1.2).
if armsClone and #armBones >= 2 and armsClone:IsA("Model") then
	local probe = armBones[#armBones]
	local before = probe.Position.Magnitude
	local model = armsClone :: Model
	local ok, err = pcall(function()
		model:ScaleTo(1.2)
	end)
	task.wait()
	local after = probe.Position.Magnitude
	if not ok then
		report("scale", "FAIL ScaleTo errored: " .. tostring(err))
	else
		local ratio = if before > 0 then after / before else 0
		local verdict = if math.abs(ratio - 1.2) < 0.02 then "PASS" else "FAIL"
		report("scale", `{verdict} bone {probe.Name} Position {before} -> {after} (ratio {ratio}, want 1.2)`)
		model:ScaleTo(1)
	end
elseif armsClone then
	report("scale", `FAIL import gave a {armsClone.ClassName}, not a Model (no ScaleTo) or too few bones`)
end

local t0 = os.clock()
local armsMoved = false
RunService.RenderStepped:Connect(function()
	if not armsClone then
		return
	end
	local t = os.clock() - t0
	local base = camera.CFrame * CFrame.new(0.6, -0.6, -1.5)
	for _, p in armParts do
		p.CFrame = base
	end
	for i, bone in armBones do
		-- wave: every bone bends about the local X axis
		bone.Transform = CFrame.Angles(math.sin(t * 2 + i) * 0.5, 0, 0)
	end
	if not armsMoved and #armBones > 0 and t > 1 then
		armsMoved = true
		local tr = armBones[1].Transform
		local verdict = if tr ~= CFrame.new() then "PASS" else "FAIL"
		report(
			"arms",
			`{verdict} Bone.Transform written every frame ({#armBones} bones); look at the arms: tube must bend in a wave`
		)
	end
end)

---------------------------------------------------------------------------
-- (b) body inside the character
---------------------------------------------------------------------------
local bodySrc = spikes:FindFirstChild("SkinTestBody")
if not bodySrc then
	report("body", "FAIL SkinTestBody not found; children: " .. describe(spikes))
	return
end
report(
	"structure_body",
	`INFO class={bodySrc.ClassName} meshParts={#meshParts(bodySrc)} bones={#bonesOf(bodySrc)} :: {describe(
		bodySrc
	)}`
)

local function setupBody(character: Model)
	local hrp = character:WaitForChild("HumanoidRootPart") :: BasePart
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	character:WaitForChild("LeftUpperLeg", 10)
	local hidden: { BasePart } = {}
	for _, d in character:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.Transparency = 1
			table.insert(hidden, d)
		end
	end
	local clone = bodySrc:Clone()
	clone.Name = "SkinSpikeBody"
	local parts = meshParts(clone)
	if #parts == 0 then
		report("body", "FAIL no MeshPart inside SkinTestBody")
		return
	end
	-- Meshes are modelled at the HumanoidRootPart centre in R15 rest pose.
	for _, p in parts do
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = hrp.CFrame
		p.Parent = character
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hrp
		weld.Part1 = p
		weld.Parent = p
	end
	local boneCount = 0
	for _, p in parts do
		boneCount += #bonesOf(p)
	end
	report("body_bones", `INFO bones inside meshes after parenting to character: {boneCount}`)

	-- Sample motor angles while the person walks/jumps; report max change.
	local leg = character:WaitForChild("LeftUpperLeg") :: BasePart
	local restRel = hrp.CFrame:ToObjectSpace(leg.CFrame)
	local maxDelta, maxJump = 0, 0
	local startY = hrp.Position.Y
	local conn: RBXScriptConnection
	local start = os.clock()
	conn = RunService.Heartbeat:Connect(function()
		local rel = hrp.CFrame:ToObjectSpace(leg.CFrame)
		local d = (rel.Position - restRel.Position).Magnitude
		maxDelta = math.max(maxDelta, d)
		maxJump = math.max(maxJump, hrp.Position.Y - startY)
		if os.clock() - start > 8 then
			conn:Disconnect()
			local verdict = if maxDelta > 0.15 and maxJump > 1 then "PASS" else "INFO"
			report(
				"body",
				`{verdict} (motion data only, confirm by screenshot) LeftUpperLeg moved {string.format(
					"%.2f",
					maxDelta
				)} studs vs rest, jump height {string.format("%.1f", maxJump)}. Walk and jump now if both are 0.`
			)
		end
	end)
	humanoid.Jump = false
end

if player.Character then
	task.spawn(setupBody, player.Character)
end
player.CharacterAdded:Connect(setupBody)

---------------------------------------------------------------------------
-- (c) same body in a ViewportFrame WorldModel
---------------------------------------------------------------------------
task.spawn(function()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SkinSpikeGui"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromOffset(240, 360)
	vp.Position = UDim2.new(0, 10, 1, -370)
	vp.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	vp.Parent = gui
	local world = Instance.new("WorldModel")
	world.Parent = vp
	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0, 9), Vector3.new(0, -0.5, 0))
	cam.FieldOfView = 40
	vp.CurrentCamera = cam
	cam.Parent = vp

	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok or not rig then
		report("viewport", "FAIL could not create an R15 rig for the viewport: " .. tostring(rig))
		return
	end
	local model = rig :: Model
	model.Parent = world
	model:PivotTo(CFrame.new(0, 0, 0))
	local hrp = model:WaitForChild("HumanoidRootPart") :: BasePart
	hrp.Anchored = true
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d ~= hrp then
			d.Transparency = 1
		end
	end
	local clone = bodySrc:Clone()
	local parts = meshParts(clone)
	for _, p in parts do
		p.CFrame = hrp.CFrame
		p.Anchored = false
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hrp
		weld.Part1 = p
		weld.Parent = p
	end
	local legPart = model:FindFirstChild("LeftUpperLeg")
	local armPart = model:FindFirstChild("LeftUpperArm")
	local hip = legPart and legPart:FindFirstChild("LeftHip") :: Motor6D?
	local shoulder = armPart and armPart:FindFirstChild("LeftShoulder") :: Motor6D?
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		t += dt
		if hip then
			hip.Transform = CFrame.Angles(math.sin(t * 3) * 0.7, 0, 0)
		end
		if shoulder then
			shoulder.Transform = CFrame.Angles(0, 0, math.sin(t * 2) * 1.0)
		end
	end)
	report(
		"viewport",
		`INFO built; bottom-left corner shows the body with legs swinging and the left arm raising. Skinned mesh must follow (screenshot). hip={hip ~= nil} shoulder={shoulder ~= nil}`
	)
end)
