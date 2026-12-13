--[[
	ViewmodelDebug

	Studio-only helper for framing the viewmodel (spec 10, section 5.1). Set the
	Workspace attribute DL_ViewmodelDebug = true and, every 2 seconds, the Output shows

	  [ViewmodelDebug] coverage 19.0 % | muzzle x 60 % y 55 % | support hand x 64 % y 66 % | fov scale 1.198 | ik clamped=false

	coverage = share of the screen covered by the 2D hulls of every viewmodel part's
	8 box corners (skinned arms: boxes around their bone positions) on a 96x54 grid.
	Also draws a small neon sphere at the support-hand IK target while it is on.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ViewCoverage = require(ReplicatedStorage.Shared.Gunplay.ViewCoverage)

local ViewmodelDebug = {}

local INTERVAL = 2
local lastPrint = 0

local function screenPoint(camera: Camera, world: Vector3, viewport: Vector2): { number }?
	local point, onScreen = camera:WorldToViewportPoint(world)
	if point.Z <= 0 then
		return nil
	end
	return { point.X / viewport.X, point.Y / viewport.Y }
end

local function boxPoints(
	camera: Camera,
	cframe: CFrame,
	size: Vector3,
	viewport: Vector2,
	into: { { number } }
)
	local half = size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local p = screenPoint(
					camera,
					(cframe * CFrame.new(half * Vector3.new(sx, sy, sz))).Position,
					viewport
				)
				if p then
					table.insert(into, p)
				end
			end
		end
	end
end

-- Fraction (0..1) of the screen covered by the viewmodel, plus the muzzle projected on screen.
function ViewmodelDebug.coverage(viewmodel, camera: Camera): (number, { number }?)
	local built = viewmodel._built
	if not built then
		return 0, nil
	end
	local viewport = camera.ViewportSize
	local sets = {}
	for i, part in built.parts do
		if part.Transparency < 1 then
			local set = {}
			if built.groups[i] == "Skinned" then
				-- A skinned mesh's box is the whole bind pose: use boxes around its bones instead.
				for _, position in built.skinned:boneWorldPositions() do
					boxPoints(
						camera,
						CFrame.new(position),
						Vector3.one * 0.16 * viewmodel._scale,
						viewport,
						set
					)
				end
			else
				boxPoints(camera, part.CFrame, part.Size, viewport, set)
			end
			table.insert(sets, set)
		end
	end
	local muzzle = viewmodel:muzzleCFrame()
	return ViewCoverage.fraction(sets, 96, 54),
		muzzle and screenPoint(camera, muzzle.Position, viewport) or nil
end

function ViewmodelDebug.update(viewmodel, camera: Camera, _dt: number)
	if not RunService:IsStudio() then
		return
	end
	local now = os.clock()
	if now - lastPrint < INTERVAL then
		return
	end
	lastPrint = now
	local coverage, muzzle = ViewmodelDebug.coverage(viewmodel, camera)
	local built = viewmodel._built
	local support = ""
	if built and built.leftHand and viewmodel._rootCFrame then
		local world = viewmodel._rootCFrame * CFrame.new(viewmodel:_map(built.leftHand))
		local p = screenPoint(camera, world.Position, camera.ViewportSize)
		if p then
			support = string.format(" | support hand x %.0f %% y %.0f %%", p[1] * 100, p[2] * 100)
		end
	end
	local muzzleText = if muzzle
		then string.format(" | muzzle x %.0f %% y %.0f %%", muzzle[1] * 100, muzzle[2] * 100)
		else ""
	local ik = if built and built.skinned
		then ` | ik clamped={built.skinned.clamped == true}`
		else " | rigid arms"
	print(
		string.format(
			"[ViewmodelDebug] coverage %.1f %%%s%s | fov scale %.3f%s",
			coverage * 100,
			muzzleText,
			support,
			viewmodel._scale,
			ik
		)
	)
end

return ViewmodelDebug
