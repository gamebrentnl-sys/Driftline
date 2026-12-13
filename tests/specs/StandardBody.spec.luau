-- Standard Driftline body (decision D1): equal hitbox sizes for every avatar.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local StandardBody = place.require(place.find("ReplicatedStorage.Shared.Characters.StandardBody"))
	local ReferenceRig = place.require(place.find("ReplicatedStorage.Shared.Characters.ReferenceRig"))
	local Config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

	-- Two mock avatars: a default one and a tall, wide, long-limbed one.
	local function avatar(factor: Vector3)
		local limbs = {}
		for name, ref in ReferenceRig do
			limbs[name] = ref.size * factor
		end
		return limbs
	end
	local normal = avatar(Vector3.new(1, 1, 1))
	local huge = avatar(Vector3.new(1.3, 1.25, 1.2))

	t.test("hitbox sizes are identical for two different avatars", function()
		for name in ReferenceRig do
			local a = StandardBody.hitboxSize(name, normal[name], Config.HitboxPadding)
			local b = StandardBody.hitboxSize(name, huge[name], Config.HitboxPadding)
			t.near(a.X, b.X, 1e-6, name .. " X")
			t.near(a.Y, b.Y, 1e-6, name .. " Y")
			t.near(a.Z, b.Z, 1e-6, name .. " Z")
		end
	end)

	t.test("hitbox size is the standard limb plus padding", function()
		local size = StandardBody.hitboxSize("Head", Vector3.new(9, 9, 9), Config.HitboxPadding)
		local ref = ReferenceRig.Head.size
		t.near(size.X, ref.X * (1 + Config.HitboxPadding), 1e-6)
		t.near(size.Y, ref.Y * (1 + Config.HitboxPadding), 1e-6)
	end)

	t.test("parts outside the standard rig keep their own size", function()
		local size = StandardBody.hitboxSize("Torso", Vector3.new(2, 2, 1), 0.5)
		t.near(size.X, 3, 1e-6)
		t.near(size.Y, 3, 1e-6)
		t.near(size.Z, 1.5, 1e-6)
	end)

	t.test("every zone limb in the config is a standard R15 limb or an R6 part", function()
		local r15 = 0
		for limb in Config.ZoneByLimb do
			if StandardBody.limbSize(limb) then
				r15 += 1
			end
		end
		t.eq(r15, 15)
	end)

	t.test("standard scales are the default R15 body", function()
		t.eq(StandardBody.Scales.BodyHeightScale, 1)
		t.eq(StandardBody.Scales.BodyWidthScale, 1)
		t.eq(StandardBody.Scales.BodyDepthScale, 1)
		t.eq(StandardBody.Scales.HeadScale, 1)
		t.eq(StandardBody.Scales.BodyTypeScale, 0)
		t.eq(StandardBody.Scales.BodyProportionScale, 0)
	end)

	t.test("isStandard detects a stretched avatar", function()
		t.ok(StandardBody.isStandard({ BodyHeightScale = 1, BodyWidthScale = 1 }))
		t.ok(not StandardBody.isStandard({ BodyHeightScale = 1.05 }))
		t.ok(not StandardBody.isStandard({ BodyProportionScale = 0.5 }))
	end)
end
