--[[
	ViewmodelFov

	Roblox has one camera, so the viewmodel cannot have its own field of view. We
	emulate it (spec 10, section 5.1): a point at camera-space (x, y, z) drawn with
	world FOV Fw looks like it was drawn with FOV Fv when x and y are multiplied by

	    s = tan(Fw / 2) / tan(Fv / 2)         (z unchanged)

	The whole viewmodel is scaled uniformly by s instead (part sizes, bones and
	every offset), about a pivot in the middle of the gun and arms so the depth
	error stays small: a point p of the design space lands at  pivot + s * (p - pivot).
	The hip anchor is moved with hipOffset() so the pivot keeps its exact screen
	position. Pure maths, shared with the Lune tests.
]]

local ViewmodelFov = {}

-- Uniform scale that makes the viewmodel look like it was drawn with `reference`.
function ViewmodelFov.scaleFor(worldFov: number, referenceFov: number): number
	local sw = math.tan(math.rad(math.clamp(worldFov, 5, 170)) / 2)
	local sv = math.tan(math.rad(math.clamp(referenceFov, 5, 170)) / 2)
	return sw / sv
end

-- Design-space point after the scale about the pivot.
function ViewmodelFov.map(point: Vector3, s: number, pivot: Vector3): Vector3
	return pivot + (point - pivot) * s
end

-- Hip anchor (camera space) that keeps the pivot at its exact reference screen position.
function ViewmodelFov.hipOffset(offset: Vector3, s: number, pivot: Vector3): Vector3
	return Vector3.new(offset.X * s + (s - 1) * pivot.X, offset.Y * s + (s - 1) * pivot.Y, offset.Z)
end

-- True when the scale changed enough to be worth rescaling parts.
function ViewmodelFov.changed(previous: number?, current: number, step: number): boolean
	return previous == nil or math.abs(current - previous) >= step
end

return ViewmodelFov
