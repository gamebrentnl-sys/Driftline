-- Crouch/slide hitboxes: the pure rules (speed gating) and the server side that
-- moves the boxes (Hitboxes.setStance, StanceService.update).
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame = roblox.Instance, roblox.Vector3, roblox.CFrame

return function(t, place)
	local Stance = place.require(place.find("ReplicatedStorage.Shared.Characters.StanceHitboxes"))
	local Presentation = place.require(place.find("ReplicatedStorage.Shared.Characters.PresentationConfig"))
	local Movement = place.require(place.find("ReplicatedStorage.Shared.MovementConfig"))
	local Hitboxes = place.require(place.find("ServerScriptService.Server.Gunplay.Hitboxes"))
	local StanceService = place.require(place.find("ServerScriptService.Server.Characters.StanceService"))

	t.test("a visible crouch or slide lowers the hitboxes by the same amount", function()
		t.eq(Stance.dropFor("Crouch", 0), Presentation.Crouch.RootDrop)
		t.eq(Stance.dropFor("Slide", 20), Presentation.Slide.RootDrop)
		t.eq(Stance.dropFor("Ground", 0), 0)
		t.eq(Stance.dropFor("Sprint", 0), 0)
		t.eq(Stance.dropFor(nil, 0), 0)
		t.eq(Stance.dropFor(5, 0), 0)
	end)

	t.test("a claimed stance is not believed at the wrong speed", function()
		t.eq(Stance.dropFor("Crouch", Movement.SprintSpeed or 20), 0, "crouch while sprinting")
		t.ok(Stance.dropFor("Crouch", Movement.CrouchSpeed) > 0, "crouch walk accepted")
		t.eq(Stance.dropFor("Slide", 0), 0, "slide while standing still")
		t.eq(Stance.dropFor("Crouch", 0 / 0), 0, "NaN speed")
	end)

	local LIMBS = { "Head", "UpperTorso", "LowerTorso", "RightUpperArm", "LeftFoot", "RightLowerLeg" }

	local function makeCharacter()
		local character = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = character
		local folder = Instance.new("Folder")
		folder.Name = "Hitboxes"
		for _, name in LIMBS do
			local limb = Instance.new("Part")
			limb.Name = name
			limb.CFrame = CFrame.new(0, 3, 0)
			limb.Parent = character
			local box = Instance.new("Part")
			box.Name = "Hitbox_" .. name
			box.Parent = folder
			local weld = Instance.new("Weld")
			weld.Name = "HitboxWeld"
			weld.Part0 = limb
			weld.Part1 = box
			weld.Parent = box
		end
		folder.Parent = character
		return character
	end

	local function weldOf(character, limb)
		return character.Hitboxes:FindFirstChild("Hitbox_" .. limb).HitboxWeld
	end

	t.test("setStance drops head, torso and arm boxes; legs stay; 0 restores", function()
		local character = makeCharacter()
		t.eq(Hitboxes.setStance(character, 0.9), true)
		for _, name in { "Head", "UpperTorso", "LowerTorso", "RightUpperArm" } do
			t.near(weldOf(character, name).C0.Position.Y, -0.9, 1e-4)
		end
		t.near(weldOf(character, "LeftFoot").C0.Position.Y, 0, 1e-6)
		t.near(weldOf(character, "RightLowerLeg").C0.Position.Y, 0, 1e-6)
		t.eq(Hitboxes.setStance(character, 0.9), false, "no change, no work")
		t.eq(Hitboxes.setStance(character, 0), true)
		t.near(weldOf(character, "Head").C0.Position.Y, 0, 1e-6)
	end)

	t.test("StanceService follows the reported pose and the real speed", function()
		local character = makeCharacter()
		local root = character.HumanoidRootPart
		character:SetAttribute("DLPose", "Crouch")
		root.AssemblyLinearVelocity = Vector3.zero
		t.eq(StanceService.update(character), Presentation.Crouch.RootDrop)
		t.near(weldOf(character, "Head").C0.Position.Y, -Presentation.Crouch.RootDrop, 1e-4)
		-- Claims a crouch but runs fast: back to standing.
		root.AssemblyLinearVelocity = Vector3.new(0, 0, 25)
		t.eq(StanceService.update(character), 0)
		t.near(weldOf(character, "Head").C0.Position.Y, 0, 1e-6)
		-- Standing pose: nothing.
		character:SetAttribute("DLPose", "Ground")
		root.AssemblyLinearVelocity = Vector3.zero
		t.eq(StanceService.update(character), 0)
	end)

	t.test("a character without hitboxes or root is left alone", function()
		t.eq(Hitboxes.setStance(Instance.new("Model"), 1), false)
		t.eq(StanceService.update(Instance.new("Model")), 0)
	end)
end
