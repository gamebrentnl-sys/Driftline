-- Smoke-runs the first-person viewmodel (Viewmodel + ViewmodelLooks +
-- ImportedViewmodel + WeaponModels) on the mock, through every movement and
-- action state, and checks:
--   * no runtime errors, every part CFrame stays finite
--   * frame-rate independence: the same scenario at 30, 60 and 144 FPS ends
--     in (nearly) the same pose
--   * the imported-model path (markers, groups, glow parts, ammo screen)
-- Usage: luaurun tools/luau-smoke/smoke_viewmodel.luau  (from the repo root)
local root = "."
local mock = loadsource(readfile(root .. "/tools/luau-smoke/roblox_mock.luau"), "roblox_mock")
mock(root)

-- ── Mock extensions the viewmodel needs ─────────────────────────────────────
local CF = getmetatable(CFrame.new())
local oldCFIndex = CF.__index
CF.__index = function(c, k)
	if k == "ToObjectSpace" then
		return function(a, b)
			return a:Inverse() * b
		end
	elseif k == "VectorToObjectSpace" then
		return function(a, v)
			return (a.Rotation:Inverse() * CFrame.new(v.X, v.Y, v.Z)).Position
		end
	elseif k == "PointToObjectSpace" then
		return function(a, v)
			return (a:Inverse() * CFrame.new(v.X, v.Y, v.Z)).Position
		end
	elseif k == "VectorToWorldSpace" then
		return function(a, v)
			return a.Rotation * v
		end
	elseif k == "FuzzyEq" then
		return function(a, b)
			return (a.Position - b.Position).Magnitude < 1e-4
		end
	elseif k == "ToAxisAngle" then
		return function(a)
			local m = rawget(a, "r")
			local cosA = math.clamp((m[1] + m[5] + m[9] - 1) / 2, -1, 1)
			local angle = math.acos(cosA)
			local ax = Vector3.new(m[8] - m[6], m[3] - m[7], m[4] - m[2])
			if ax.Magnitude < 1e-9 then
				return Vector3.new(0, 1, 0), 0
			end
			return ax.Unit, angle
		end
	elseif k == "Lerp" then
		-- The base mock jumps straight to b's rotation; blends need the real thing.
		return function(a, b, t)
			local delta = a.Rotation:Inverse() * b.Rotation
			local axis, angle = delta:ToAxisAngle()
			local p = a.Position + (b.Position - a.Position) * t
			local rotation = a.Rotation
			if angle > 1e-9 then
				rotation = rotation * CFrame.fromAxisAngle(axis, angle * t)
			end
			return CFrame.new(p.X, p.Y, p.Z) * rotation
		end
	elseif k == "ToEulerAnglesYXZ" then
		return function(a)
			local m = rawget(a, "r")
			local x = math.asin(math.clamp(-m[6], -1, 1))
			local y = math.atan2(m[3], m[9])
			local z = math.atan2(m[4], m[5])
			return x, y, z
		end
	end
	return oldCFIndex(c, k)
end
-- CFrame.new(x, y, z, qx, qy, qz, qw): quaternion constructor (the mock ignores the extra numbers).
local plainNew = CFrame.new
CFrame.new = function(x, y, z, qx, qy, qz, qw)
	if qw ~= nil then
		local angle = 2 * math.acos(math.clamp(qw, -1, 1))
		local axis = Vector3.new(qx, qy, qz)
		local base = plainNew(x, y, z)
		if axis.Magnitude < 1e-9 or angle < 1e-9 then
			return base
		end
		return base * CFrame.fromAxisAngle(axis.Unit, angle)
	end
	return plainNew(x, y, z)
end
Vector2 = {
	new = function(x, y)
		return { X = x or 0, Y = y or 0 }
	end,
}
Vector2.zero = Vector2.new(0, 0)

local probe = Instance.new("Part")
local Inst = getmetatable(probe)
local oldNewIndex = Inst.__newindex
Inst.__newindex = function(self, k, v)
	if k == "Face" then
		rawget(self, "_props").Face = v
		return
	end
	return oldNewIndex(self, k, v)
end
local oldInstIndex = Inst.__index
Inst.__index = function(self, k)
	if k == "Clone" then
		local function clone(src)
			local copy = Instance.new(src.ClassName)
			for key, value in rawget(src, "_props") do
				if key ~= "Parent" then
					rawget(copy, "_props")[key] = value
				end
			end
			for _, child in src:GetChildren() do
				clone(child).Parent = copy
			end
			return copy
		end
		return clone
	elseif k == "FindFirstChildWhichIsA" then
		return function(src, class, recursive)
			local list = if recursive then src:GetDescendants() else src:GetChildren()
			for _, c in list do
				if c:IsA(class) then
					return c
				end
			end
			return nil
		end
	elseif k == "ScaleTo" then
		return function(src, scale)
			rawget(src, "_props").Scale = scale
		end
	elseif k == "GetAttributeChangedSignal" then
		return function()
			return {
				Connect = function()
					return { Disconnect = function() end }
				end,
			}
		end
	elseif k == "BulkMoveTo" then
		return function(_, parts, cframes)
			for i, part in parts do
				rawget(part, "_props").CFrame = cframes[i]
			end
		end
	end
	return oldInstIndex(self, k)
end

local Workspace = game:GetService("Workspace")
local camera = Instance.new("Camera")
camera.CFrame = CFrame.new(0, 5, 0)
camera.Parent = Workspace
rawget(Workspace, "_props").CurrentCamera = camera

local Players = game:GetService("Players")
local player = Instance.new("Player")
player.Name = "Tester"
player:SetAttribute("Legend", "Kestrel")
local character = Instance.new("Model")
local hrp = Instance.new("Part")
hrp.Name = "HumanoidRootPart"
hrp.AssemblyLinearVelocity = Vector3.zero
hrp.Parent = character
rawget(player, "_props").Character = character
rawget(Players, "_props").LocalPlayer = player

-- Client module folder (Rojo: StarterPlayerScripts.Client.Gunplay).
local clientGunplay = Instance.new("Folder")
clientGunplay.Name = "Gunplay"
rawset(clientGunplay, "_dir", root .. "/src/client/Gunplay")

local GunplayConfig = require(game:GetService("ReplicatedStorage").Shared.Gunplay.GunplayConfig)
local Viewmodel = require(clientGunplay.Viewmodel)

-- ── Helpers ────────────────────────────────────────────────────────────────
local function finite(x)
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function checkParts(vm, label)
	for _, part in vm._built.parts do
		local cf = part.CFrame
		assert(cf, label .. ": part has no CFrame")
		local p = cf.Position
		assert(finite(p.X) and finite(p.Y) and finite(p.Z), label .. ": non-finite position on " .. part.Name)
	end
end

local function info(overrides)
	local t = {
		ads = 0,
		sprinting = false,
		lowered = false,
		moveSpeed = 0,
		grounded = true,
		drawProgress = 1,
		reloadProgress = nil,
		reloadEmpty = false,
		movementState = "Ground",
		velocity = Vector3.zero,
		crouching = false,
		ammo = 28,
		magSize = 28,
		firing = false,
	}
	for k, v in overrides do
		t[k] = v
	end
	return t
end

-- Scenario: walk, sprint, jump, fall, land hard, slide, ADS, fire, reload
-- (empty), inspect. Returns the final gun root position (camera space).
local function scenario(weaponId, fps)
	local vm = Viewmodel.new(nil)
	vm:setWeapon(weaponId, GunplayConfig.Weapons[weaponId])
	local dt = 1 / fps
	local t = 0
	local function run(seconds, make)
		local steps = math.floor(seconds * fps + 0.5)
		for _ = 1, steps do
			t += dt
			local i = make(t)
			vm:update(dt, camera, i)
		end
	end
	run(0.5, function()
		return info({ drawProgress = math.min(1, t / 0.5) })
	end)
	run(0.5, function()
		return info({ moveSpeed = 14, velocity = Vector3.new(0, 0, -14) })
	end)
	run(0.5, function()
		camera.CFrame = camera.CFrame * CFrame.Angles(0, 1.2 * dt, 0)
		return info({ sprinting = true, moveSpeed = 20, velocity = Vector3.new(0, 0, -20) })
	end)
	run(1 / 3, function()
		return info({ grounded = false, movementState = "Air", velocity = Vector3.new(0, -45, -18) })
	end)
	run(1 / 6, function()
		return info({
			movementState = "Slide",
			crouching = true,
			moveSpeed = 24,
			velocity = Vector3.new(4, 0, -24),
		})
	end)
	-- Mid-motion checkpoint (landing spring still moving): compared across FPS.
	local checkpoint = (camera.CFrame:Inverse() * vm._rootCFrame).Position
	run(0.5, function()
		return info({
			movementState = "Slide",
			crouching = true,
			moveSpeed = 24,
			velocity = Vector3.new(4, 0, -24),
		})
	end)
	run(0.4, function()
		vm:kick(1)
		vm:onShot({ weaponId = weaponId, shotIndex = 1, ammoLeft = 0, ads = 1 })
		return info({ ads = 1, firing = true, ammo = 0 })
	end)
	run(2.0, function()
		return info({ reloadProgress = math.min(1, (t % 10) / 2), reloadEmpty = true, ammo = 0 })
	end)
	run(2.5, function()
		return info({ inspectProgress = math.min(1, (t % 10) / 2.5) })
	end)
	run(1.5, function()
		return info({})
	end)
	checkParts(vm, weaponId .. " @" .. fps)
	vm:destroy()
	camera.CFrame = CFrame.new(0, 5, 0)
	return checkpoint
end

-- ── 1. Placeholder models, every weapon, several frame rates ───────────────
for _, weaponId in { "Kestrel", "Wisp", "Breaker" } do
	local results = {}
	for _, fps in { 30, 60, 144 } do
		results[fps] = scenario(weaponId, fps)
	end
	local d1 = (results[30] - results[144]).Magnitude
	local d2 = (results[60] - results[144]).Magnitude
	print(
		string.format(
			"%-8s placeholder OK  mid-landing pose drift 30 vs 144 FPS: %.5f studs, 60 vs 144: %.5f",
			weaponId,
			d1,
			d2
		)
	)
	assert(d1 < 0.01 and d2 < 0.01, weaponId .. ": pose depends on frame rate")
end

-- ── 2. Imported model path ────────────────────────────────────────────────
local RS = game:GetService("ReplicatedStorage")
local assets = Instance.new("Folder")
assets.Name = "DriftlineAssets"
assets.Parent = RS
local viewmodels = Instance.new("Folder")
viewmodels.Name = "Viewmodels"
viewmodels.Parent = assets
local model = Instance.new("Model")
model.Name = "Kestrel"
model.Parent = viewmodels
local function meshPart(name, position)
	local part = Instance.new("MeshPart")
	part.Name = name
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Position = position
	part.CFrame = CFrame.new(position.X, position.Y, position.Z)
	part.Parent = model
end
-- Imported at 0.5 scale and offset, to check the marker frame maths.
local origin = Vector3.new(10, 2, -3)
local function at(x, y, z)
	return origin + Vector3.new(x, y, z) * 0.5
end
for _, name in
	{
		"Gun_Body",
		"Gun_Glow",
		"Gun_Dark",
		"Mag_Polymer",
		"Mag_Glow",
		"Bolt_Metal",
		"Charge_Accent",
		"Trigger_Accent",
		"LeftArm_Glove",
		"RightArm_Sleeve",
	}
do
	meshPart(name, at(0, 0, -0.5))
end
for name, p in
	{
		Root = { 0, 0, 0 },
		Front = { 0, 0, -1 },
		Top = { 0, 1, 0 },
		Aim = { 0, 0.355, 0 },
		Muzzle = { 0, 0.04, -2.24 },
		MagGrab = { -0.02, -0.62, -0.62 },
		LeftHand = { -0.02, -0.24, -1.34 },
		Counter = { -0.148, 0, 0.09 },
		Charge = { -0.18, 0.15, -0.64 },
		Trigger = { 0, -0.26, -0.09 },
	}
do
	meshPart("Marker_" .. name, at(p[1], p[2], p[3]))
end

local vm = Viewmodel.new(nil)
vm:setWeapon("Kestrel", GunplayConfig.Weapons.Kestrel)
local built = vm._built
assert(built.imported, "imported model not used")
assert(math.abs(built.aim.Y - 0.355) < 1e-6, "aim marker scale wrong: " .. built.aim.Y)
assert(built.counterLabel, "ammo screen not created")
assert(#built.coilParts == 1 and #built.magGlowParts == 1, "glow parts not found")
for fps = 1, 120 do
	vm:update(1 / 60, camera, info({ ammo = 28 - math.floor(fps / 5), firing = true }))
	if fps % 5 == 0 then
		vm:kick(0)
	end
end
checkParts(vm, "imported")
assert(built.counterLabel.Text == "04", "ammo screen shows " .. tostring(built.counterLabel.Text))
vm:destroy()
print("Imported  OK  parts:", #built.parts, " ammo screen:", built.counterLabel.Text)

-- ── 3. Hero arm meshes replace the weapon's arms ───────────────────────────
local armsFolder = Instance.new("Folder")
armsFolder.Name = "Arms"
armsFolder.Parent = assets
local heroArms = Instance.new("Model")
heroArms.Name = "Kestrel"
heroArms.Parent = armsFolder
local function heroPart(name, x, y, z)
	local part = Instance.new("MeshPart")
	part.Name = name
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Position = Vector3.new(x, y, z)
	part.CFrame = CFrame.new(x, y, z)
	part.Parent = heroArms
end
heroPart("RightHand_Glove", 0, -0.25, 0.11)
heroPart("RightForearm_Sleeve", 0.3, -0.6, 0.7)
heroPart("LeftHand_Glove", -0.02, -0.24, 0)
heroPart("LeftForearm_Energy", -0.3, -0.6, 0.5)
heroPart("Marker_Root", 0, 0, 0)
heroPart("Marker_Front", 0, 0, -1)
heroPart("Marker_Top", 0, 1, 0)
heroPart("Marker_LeftPalm", -0.02, -0.24, 0)

local vm2 = Viewmodel.new(nil)
vm2:setWeapon("Kestrel", GunplayConfig.Weapons.Kestrel)
local b2 = vm2._built
assert(b2.heroArms == "Kestrel", "hero arms not applied")
local names, leftHandOffset = {}, nil
for i, part in b2.parts do
	names[part.Name] = b2.groups[i]
	if part.Name == "LeftHand_Glove" then
		leftHandOffset = b2.offsets[i].Position
	end
end
assert(names.LeftArm_Glove == nil and names.RightArm_Sleeve == nil, "weapon arms not removed")
assert(names.RightHand_Glove == "RightArm" and names.LeftHand_Glove == "LeftArm", "hero arm groups wrong")
assert(
	(leftHandOffset - Vector3.new(-0.02, -0.24, -1.34)).Magnitude < 1e-6,
	"left hand not moved to Marker_LeftHand"
)
for _ = 1, 30 do
	vm2:update(1 / 60, camera, info({ reloadProgress = 0.4 }))
end
checkParts(vm2, "hero arms")
vm2:destroy()
print("HeroArms  OK  left hand at", leftHandOffset.X, leftHandOffset.Y, leftHandOffset.Z)

-- ── 4. Skinned arms (v3): bones, IK on the support hand, finger poses ──────
local skinnedFolder = Instance.new("Folder")
skinnedFolder.Name = "Arms"
local skinnedRoot = Instance.new("Model")
skinnedRoot.Name = "Kestrel"
-- Replace the rigid hero arms from section 3 with the skinned rig.
armsFolder:FindFirstChild("Kestrel").Parent = nil
skinnedRoot.Parent = armsFolder
local function skinnedMesh(name)
	local part = Instance.new("MeshPart")
	part.Name = name
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Position = Vector3.zero
	part.CFrame = CFrame.new(0, 0, 0)
	part.Parent = skinnedRoot
	local function bone(boneName, parent, position)
		local b = Instance.new("Bone")
		b.Name = boneName
		b.CFrame = CFrame.new(position.X, position.Y, position.Z)
		b.Transform = CFrame.new()
		b.Parent = parent
		return b
	end
	local root = bone("Root", part, Vector3.zero)
	for _, side in { "l", "r" } do
		local sign = if side == "l" then -1 else 1
		local up = bone("upperarm_" .. side, root, Vector3.new(0.5 * sign, -0.5, 1.9))
		local low = bone("lowerarm_" .. side, up, Vector3.new(0, -0.3, -0.8))
		bone("lowerarm_twist_" .. side, low, Vector3.new(0, 0, -0.4))
		local hand = bone("hand_" .. side, low, Vector3.new(0, 0, -0.7))
		for _, finger in { "thumb", "index", "middle", "ring", "pinky" } do
			local f1 = bone(finger .. "_01_" .. side, hand, Vector3.new(0, 0, -0.1))
			local f2 = bone(finger .. "_02_" .. side, f1, Vector3.new(0, 0, -0.1))
			bone(finger .. "_03_" .. side, f2, Vector3.new(0, 0, -0.1))
		end
	end
	return part
end
skinnedMesh("Arms_Glove")
skinnedMesh("Arms_Sleeve")
local function marker(name, x, y, z)
	local part = Instance.new("MeshPart")
	part.Name = "Marker_" .. name
	part.Size = Vector3.new(0.1, 0.1, 0.1)
	part.Position = Vector3.new(x, y, z)
	part.CFrame = CFrame.new(x, y, z)
	part.Parent = skinnedRoot
end
marker("Root", 0, 0, 0)
marker("Front", 0, 0, -1)
marker("Top", 0, 1, 0)
marker("LeftPalm", -0.006, -0.186, -1.317)
marker("LeftShoulder", -0.556, -0.978, 0.286)
marker("LeftElbow", -0.469, -0.629, -0.5)
marker("LeftWrist", -0.17, -0.245, -1.2)
marker("RightShoulder", 0.507, -0.471, 1.899)
marker("RightElbow", 0.376, -0.775, 1.1)
marker("RightWrist", 0.13, -0.31, 0.43)

local vm3 = Viewmodel.new(nil)
vm3:setWeapon("Kestrel", GunplayConfig.Weapons.Kestrel)
local b3 = vm3._built
assert(b3.skinned, "skinned arms not applied")
local skinnedParts = 0
for i, part in b3.parts do
	if b3.groups[i] == "Skinned" then
		skinnedParts += 1
	end
	assert(part.Name ~= "LeftArm_Glove" and part.Name ~= "RightArm_Sleeve", "weapon arms not removed")
end
assert(skinnedParts == 2, "expected 2 skinned parts, got " .. skinnedParts)
local function transformOf(partIndex, boneName)
	local entry = b3.skinned.parts[partIndex]
	return entry.bones[boneName].bone.Transform
end
for step = 1, 90 do
	vm3:update(
		1 / 60,
		camera,
		info({ reloadProgress = step / 90, reloadEmpty = true, firing = step % 20 < 10 })
	)
end
checkParts(vm3, "skinned arms")
local leftUpper = transformOf(1, "upperarm_l").Rotation
local rightUpper = transformOf(1, "upperarm_r").Rotation
local function angleOf(cf)
	local _, angle = cf:ToAxisAngle()
	return angle
end
assert(angleOf(rightUpper) < 1e-6, "right arm must stay in the bind pose")
local moved = false
for step = 1, 60 do
	vm3:update(1 / 60, camera, info({ reloadProgress = 0.2 }))
	if angleOf(transformOf(1, "upperarm_l").Rotation) > 1e-3 then
		moved = true
	end
end
assert(moved, "left arm did not follow the reload reach")
assert(
	angleOf(transformOf(2, "upperarm_l").Rotation) == angleOf(transformOf(1, "upperarm_l").Rotation),
	"parts differ"
)
local ratio = rawget(b3.skinned.model, "_props").Scale
assert(
	ratio and math.abs(ratio - b3.skinned.importScale * vm3._scale) < 1e-9,
	"arms model not scaled with the FOV"
)
assert(math.abs(vm3._scale - math.tan(math.rad(40)) / math.tan(math.rad(35))) < 1e-6, "fov scale wrong")
-- Interruption: a reload cancelled halfway eases back (gun and arm bones), it never snaps.
for _ = 1, 60 do
	vm3:update(1 / 60, camera, info({}))
end
local restRoot = vm3._rootCFrame
for step = 1, 40 do
	vm3:update(1 / 60, camera, info({ reloadProgress = 0.3 + step * 0.002 }))
end
local midRoot, midBone = vm3._rootCFrame, transformOf(1, "upperarm_l")
local offRest = math.deg(angleOf(restRoot:ToObjectSpace(midRoot)))
assert(offRest > 10, "reload pose should be well away from rest, got " .. offRest)
vm3:update(1 / 60, camera, info({}))
local rootJump = math.deg(angleOf(midRoot:ToObjectSpace(vm3._rootCFrame)))
local boneJump = math.deg(angleOf(midBone:ToObjectSpace(transformOf(1, "upperarm_l"))))
assert(rootJump < 3, "cancelled reload: gun snapped " .. rootJump .. " degrees in one frame")
assert(boneJump < 3, "cancelled reload: arm snapped " .. boneJump .. " degrees in one frame")
for _ = 1, 30 do
	vm3:update(1 / 60, camera, info({}))
end
local settled = math.deg(angleOf(restRoot:ToObjectSpace(vm3._rootCFrame)))
assert(settled < 2, "cancelled reload: gun did not return to rest, off by " .. settled)
assert(b3.skinned.fadeFrom == nil and next(b3.skinned.shown) == nil, "arm fade did not finish")
print("Interrupt OK  one-frame jump gun", rootJump, "arm", boneJump, "(pose was", offRest, "deg from rest)")
vm3:destroy()
-- Raw import layout: bones live under a separate "RootPart", the skin meshes carry none.
for _, meshName in { "Arms_Glove", "Arms_Sleeve" } do
	local mesh = skinnedRoot:FindFirstChild(meshName)
	for _, child in mesh:GetChildren() do
		if child:IsA("Bone") then
			child.Parent = nil
		end
	end
end
skinnedMesh("RootPart")
local vm4 = Viewmodel.new(nil)
vm4:setWeapon("Kestrel", GunplayConfig.Weapons.Kestrel)
local b4 = vm4._built
assert(b4.skinned, "raw layout not accepted")
local rawParts = 0
for i in b4.parts do
	if b4.groups[i] == "Skinned" then
		rawParts += 1
	end
end
assert(rawParts == 2, "raw layout: expected 2 skinned parts, got " .. rawParts)
for step = 1, 30 do
	vm4:update(1 / 60, camera, info({ reloadProgress = step / 30 }))
end
assert(b4.skinned.parts[1].bones["upperarm_l"], "raw layout: bones not grafted")
vm4:destroy()
print("RawImport OK  grafted bones into", rawParts, "meshes")
print(
	"Skinned   OK  fov scale",
	vm3._scale,
	" left upper arm turned",
	angleOf(transformOf(1, "upperarm_l").Rotation)
)
print("smoke_viewmodel: all checks passed")
