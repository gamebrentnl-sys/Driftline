-- Movement maths and config. Feel can only be judged in Studio; these tests
-- pin the maths so a refactor can't change it by accident.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

return function(t, place)
	local M = place.require(place.find("ReplicatedStorage.Shared.MovementMath"))
	local C = place.require(place.find("ReplicatedStorage.Shared.MovementConfig"))

	t.test("flatten, safeUnit, clampMagnitude", function()
		t.eq(M.flatten(Vector3.new(1, 5, 2)), Vector3.new(1, 0, 2))
		t.eq(M.safeUnit(Vector3.zero), Vector3.zero)
		t.near(M.safeUnit(Vector3.new(3, 0, 4)).Magnitude, 1, 1e-6)
		t.near(M.clampMagnitude(Vector3.new(30, 0, 40), 10).Magnitude, 10, 1e-5)
		t.eq(M.clampMagnitude(Vector3.new(1, 0, 0), 10), Vector3.new(1, 0, 0))
	end)

	t.test("groundStep accelerates to target without overshoot", function()
		local v = Vector3.zero
		local target = Vector3.new(C.SprintSpeed, 0, 0)
		for _ = 1, 600 do
			v = M.groundStep(
				v,
				target,
				C.GroundAcceleration,
				C.GroundDeceleration,
				C.GroundOverspeedDeceleration,
				1 / 60
			)
			t.ok(v.Magnitude <= C.SprintSpeed + 1e-4, "never above target")
		end
		t.near(v.X, C.SprintSpeed, 1e-4)
		-- Time to reach sprint speed from rest matches the configured acceleration.
		v = Vector3.zero
		local frames = 0
		while v.Magnitude < C.SprintSpeed - 1e-4 and frames < 1000 do
			v = M.groundStep(
				v,
				target,
				C.GroundAcceleration,
				C.GroundDeceleration,
				C.GroundOverspeedDeceleration,
				1 / 60
			)
			frames += 1
		end
		t.near(frames / 60, C.SprintSpeed / C.GroundAcceleration, 1 / 60 + 1e-6)
	end)

	t.test("groundStep sheds overspeed gently (landing keeps momentum)", function()
		local fast = Vector3.new(30, 0, 0)
		local target = Vector3.new(C.SprintSpeed, 0, 0)
		local after = M.groundStep(
			fast,
			target,
			C.GroundAcceleration,
			C.GroundDeceleration,
			C.GroundOverspeedDeceleration,
			0.1
		)
		t.near(after.X, 30 - C.GroundOverspeedDeceleration * 0.1, 1e-4)
	end)

	t.test("airStep: no input keeps velocity, softCap limits gains", function()
		local v = Vector3.new(10, 0, 0)
		t.eq(M.airStep(v, Vector3.zero, 20, 10, 25, 1 / 60), v)
		local sideways = v
		for _ = 1, 600 do
			sideways = M.airStep(sideways, Vector3.new(0, 0, 1), 20, 10, 25, 1 / 60)
		end
		t.ok(sideways.Magnitude <= math.max(25, 10) + 1e-4, "strafing never beats the soft cap")
		local alreadyFast = Vector3.new(40, 0, 0)
		local out = M.airStep(alreadyFast, Vector3.new(0, 0, 1), 20, 10, 25, 1 / 60)
		t.ok(out.Magnitude <= 40 + 1e-4, "air strafing never adds speed above current when over the cap")
	end)

	t.test("slope acceleration is g·sinθ downhill and zero on flat ground", function()
		t.near(M.slopeAcceleration(Vector3.yAxis, 100).Magnitude, 0, 1e-6)
		local theta = math.rad(30)
		local normal = Vector3.new(math.sin(theta), math.cos(theta), 0)
		local accel = M.slopeAcceleration(normal, 100)
		-- Horizontal part of g·sinθ along the slope = g·sinθ·cosθ.
		t.near(accel.Magnitude, 100 * math.sin(theta) * math.cos(theta), 1e-4)
		t.ok(accel.X > 0, "points downhill")
	end)

	t.test("surface following and slope fraction", function()
		local theta = math.rad(30)
		local normal = Vector3.new(math.sin(theta), math.cos(theta), 0)
		t.near(M.verticalSpeedOnSurface(Vector3.new(10, 0, 0), normal), -10 * math.tan(theta), 1e-4)
		t.eq(M.verticalSpeedOnSurface(Vector3.new(10, 0, 0), Vector3.xAxis), 0)
		t.near(M.horizontalFractionOnSlope(Vector3.new(1, 0, 0), normal), math.cos(theta), 1e-4)
		t.eq(M.horizontalFractionOnSlope(Vector3.new(1, 0, 0), Vector3.yAxis), 1)
	end)

	t.test("rotateToward keeps speed and limits the turn", function()
		local v = Vector3.new(10, 0, 0)
		local out = M.rotateToward(v, Vector3.new(0, 0, 1), math.rad(10))
		t.near(out.Magnitude, 10, 1e-4)
		local angle = math.deg(math.acos(out.Unit:Dot(Vector3.xAxis)))
		t.near(angle, 10, 1e-3)
		local full = M.rotateToward(v, Vector3.new(0, 0, -1), math.pi)
		t.near(full.Unit:Dot(Vector3.new(0, 0, -1)), 1, 1e-4)
	end)

	t.test("config speeds keep Apex ratios", function()
		t.ok(C.CrouchSpeed < C.WalkSpeed and C.WalkSpeed < C.SprintSpeed, "crouch < walk < sprint")
		t.ok(C.SlideMinStartSpeed <= C.SprintSpeed, "a sprint can start a slide")
		t.ok(C.SlideBoostMaxSpeed > C.SprintSpeed, "the slide boost can exceed sprint")
		t.ok(C.SlideEndSpeed < C.SlideMinStartSpeed)
		t.ok(C.MaxWalkableSlope > 0 and C.MaxWalkableSlope < 90)
		t.ok(C.Gravity > 0 and C.JumpHeight > 0)
		t.ok(C.CoyoteTime >= 0 and C.CoyoteTime < 0.5)
	end)
end
