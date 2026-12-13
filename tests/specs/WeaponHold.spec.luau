-- Third-person weapon hold (spec 10 C4): the arm IK maths, the DLWeapon mirror
-- rules and the hold config. Pure data and maths; the live pose is checked in Studio.
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame = roblox.Instance, roblox.Vector3, roblox.CFrame

return function(t, place)
	local ArmIK = place.require(place.find("ReplicatedStorage.Shared.Characters.ArmIK"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Characters.WeaponHoldConfig"))
	local Mirror = place.require(place.find("ServerScriptService.Server.Characters.WeaponMirror"))
	local MatchShared = place.require(place.find("ReplicatedStorage.Shared.Match.MatchShared"))

	local function finite(v)
		return v.X == v.X
			and v.Y == v.Y
			and v.Z == v.Z
			and math.abs(v.X) < 1e6
			and math.abs(v.Y) < 1e6
			and math.abs(v.Z) < 1e6
	end

	-- Where a limb of length `len` and rotation q ends, starting at `from`.
	local function tip(from, len, q)
		return from + q:VectorToWorldSpace(Vector3.new(0, -len, 0))
	end

	t.test("fromTo maps a onto b, handles equal and opposite vectors", function()
		local a, b = Vector3.new(0, -1, 0), Vector3.new(0.3, 0.2, -0.9).Unit
		local q = ArmIK.fromTo(a, b)
		t.near((q:VectorToWorldSpace(a) - b).Magnitude, 0, 1e-5)
		t.near((ArmIK.fromTo(a, a):VectorToWorldSpace(a) - a).Magnitude, 0, 1e-6)
		local flip = ArmIK.fromTo(a, -a)
		t.near((flip:VectorToWorldSpace(a) + a).Magnitude, 0, 1e-5)
	end)

	t.test("solve reaches a reachable target with the right bone lengths", function()
		local shoulder = Vector3.new(1, 0.5, 0)
		local target = Vector3.new(0.2, 0.1, -1.2)
		local sol = ArmIK.solve(shoulder, target, 1.17, 1.05, Vector3.new(0.6, -1, 0.4), 0.999)
		t.eq(sol.stretched, false)
		t.near((sol.wrist - target).Magnitude, 0, 1e-4)
		t.near((sol.elbow - shoulder).Magnitude, 1.17, 1e-4)
		t.near((sol.wrist - sol.elbow).Magnitude, 1.05, 1e-4)
		-- The rotations rebuild the same joints.
		t.near((tip(shoulder, 1.17, sol.upperQ) - sol.elbow).Magnitude, 0, 1e-4)
		t.near((tip(sol.elbow, 1.05, sol.lowerQ) - sol.wrist).Magnitude, 0, 1e-4)
	end)

	t.test("unreachable target is clamped (MaxStretch) and flagged", function()
		local shoulder = Vector3.zero
		local sol = ArmIK.solve(shoulder, Vector3.new(0, 0, -10), 1, 1, Vector3.new(0, -1, 0), 0.9)
		t.eq(sol.stretched, true)
		t.near((sol.wrist - shoulder).Magnitude, 1.8, 1e-4)
		t.near((sol.elbow - shoulder).Magnitude, 1, 1e-4)
	end)

	t.test("the elbow bends toward the pole side", function()
		local shoulder = Vector3.zero
		local target = Vector3.new(0, 0, -1.5)
		local down = ArmIK.solve(shoulder, target, 1.2, 1.2, Vector3.new(0, -1, 0), 0.999)
		local up = ArmIK.solve(shoulder, target, 1.2, 1.2, Vector3.new(0, 1, 0), 0.999)
		local outward = ArmIK.solve(shoulder, target, 1.2, 1.2, Vector3.new(1, 0, 0), 0.999)
		t.ok(down.elbow.Y < -0.1, "pole down -> elbow below the line")
		t.ok(up.elbow.Y > 0.1, "pole up -> elbow above the line")
		t.ok(outward.elbow.X > 0.1, "pole right -> elbow to the right")
	end)

	t.test("degenerate input never gives NaN", function()
		local cases = {
			{ Vector3.zero, Vector3.zero, Vector3.new(0, -1, 0) }, -- zero length
			{ Vector3.zero, Vector3.new(0, -2, 0), Vector3.new(0, -1, 0) }, -- pole along the line, straight arm
			{ Vector3.zero, Vector3.new(0, -0.01, 0), Vector3.zero }, -- very close, no pole
			{ Vector3.zero, Vector3.new(0, 5, 0), Vector3.new(0, 1, 0) }, -- far, pole parallel
		}
		for index, c in cases do
			local sol = ArmIK.solve(c[1], c[2], 1.17, 1.05, c[3], 0.999)
			t.ok(finite(sol.elbow) and finite(sol.wrist), `case {index} finite`)
			local r = sol.upperQ:VectorToWorldSpace(Vector3.new(0, -1, 0))
			t.ok(finite(r) and math.abs(r.Magnitude - 1) < 1e-4, `case {index} unit rotation`)
		end
	end)

	t.test("transformFor is identity for a limb that stays in the rest pose", function()
		local c0 = CFrame.new(1, 0.5, 0)
		local c1 = CFrame.new(0, 0.4, 0)
		local tr = ArmIK.transformFor(CFrame.identity, CFrame.identity, c0, c1)
		t.near((tr.Position).Magnitude, 0, 1e-6)
		t.near(tr.LookVector:Dot(Vector3.new(0, 0, -1)), 1, 1e-6)
	end)

	t.test("hold config: gun and hands are reachable at the ready pose", function()
		local shoulder = Vector3.new(1, 0.5, 0) -- R15-sized
		t.ok((Config.RightHand - shoulder).Magnitude < 2.2, "right hand within arm reach")
		t.eq(Config.MaxHeld, 24)
		t.eq(Config.Range, 150)
		t.ok(Config.BlendTime > 0 and Config.GunScale > 0)
	end)

	t.test("DLWeapon follows the ledger and clears while downed, in the ship or skydiving", function()
		local character = Instance.new("Model")
		t.eq(Mirror.sync(character, "Kestrel"), true)
		t.eq(character:GetAttribute("DLWeapon"), "Kestrel")
		t.eq(Mirror.sync(character, "Kestrel"), false, "no change, no write")
		t.eq(Mirror.sync(character, "Wisp"), true)
		t.eq(character:GetAttribute("DLWeapon"), "Wisp")
		t.eq(Mirror.valueFor(character, nil), "")
		character:SetAttribute("DriftlineDowned", true)
		t.eq(Mirror.valueFor(character, "Wisp"), "")
		character:SetAttribute("DriftlineDowned", nil)
		character:SetAttribute(MatchShared.CharacterAttributes.InShip, true)
		t.eq(Mirror.valueFor(character, "Wisp"), "")
		character:SetAttribute(MatchShared.CharacterAttributes.InShip, nil)
		character:SetAttribute(MatchShared.CharacterAttributes.Skydiving, true)
		t.eq(Mirror.valueFor(character, "Wisp"), "")
		character:SetAttribute(MatchShared.CharacterAttributes.Skydiving, nil)
		character:SetAttribute("DriftlineReviving", true)
		t.eq(Mirror.valueFor(character, "Wisp"), "")
	end)
end
