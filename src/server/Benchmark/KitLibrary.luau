--!strict
--[[
	KitLibrary (server)

	Places the AAA_VisualBenchmark kit modules (Blender meshes with baked PBR,
	tools/benchmark/modules.py, imported in Studio per docs/ASSET_IMPORT.md
	step K) from:

	  ReplicatedStorage
	    DriftlineAssets   (Folder)
	      Benchmark       (Folder)
	        WallA         (Model from the 3D Importer, markers included)
	        ...

	Mesh names are <Group>_<Look>:
	  Body_Baked, Body2_Baked  keep the importer's SurfaceAppearance (baked maps)
	  <Colour>_Glow            Neon; the group names the colour (Cool, White, ...)
	  Window_Glass             glass
	Marker_Root/Front/Top give the module's origin, forward (-Z) and up, so the
	importer's scale and axis settings don't matter (same as PropLibrary).

	The meshes are visual only (no collision, no queries): the benchmark's
	collision is the simple boxes in Shared/Benchmark/Layout.luau.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitLibrary = {}

-- Neon brightness follows its colour, so these are the emissive levels.
-- Studio round 1 (full-brightness colours on 326 Neon parts) clipped every
-- strip and flooded the bloom; these sit about 1.5 stops lower and less
-- saturated, so emitters read as lamps without washing the room.
KitLibrary.GlowColors = {
	Cool = Color3.fromRGB(46, 108, 140),
	White = Color3.fromRGB(128, 126, 120),
	Warm = Color3.fromRGB(140, 92, 50),
	Red = Color3.fromRGB(140, 26, 20),
	Amber = Color3.fromRGB(140, 84, 24),
	Screen = Color3.fromRGB(28, 80, 100),
} :: { [string]: Color3 }

-- Tint on the baked SurfaceAppearances of benchmark modules: the v1 kit's
-- white paint is baked at sRGB ~204 (linear 0.60), too bright to keep
-- shading; x0.86 brings it to ~176 (linear 0.43) without a re-import.
-- Not applied to the calibration board (its maps are already calibrated).
KitLibrary.BakedTint = Color3.fromRGB(220, 220, 220)
local UNTINTED = { CalibrationBoard = true, WallHero = true }

type Prepared = {
	frame: CFrame,
	scale: number,
	meshes: { BasePart },
}

local cache: { [string]: Prepared | false } = {}

local function folder(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	return assets and assets:FindFirstChild("Benchmark")
end

local function prepare(name: string): Prepared?
	local cached = cache[name]
	if cached == false then
		return nil
	elseif cached then
		return cached
	end
	local kit = folder()
	local source = kit and kit:FindFirstChild(name)
	if not source then
		cache[name] = false
		return nil
	end
	local markers: { [string]: Vector3 } = {}
	local meshes: { BasePart } = {}
	for _, d in source:GetDescendants() do
		if d:IsA("BasePart") then
			local marker = string.match(d.Name, "^Marker_(%w+)")
			if marker then
				markers[marker] = d.Position
			else
				table.insert(meshes, d)
			end
		end
	end
	local root, front, top = markers.Root, markers.Front, markers.Top
	if not (root and front and top) or #meshes == 0 or (front - root).Magnitude < 1e-4 then
		warn(`[Benchmark] Module '{name}' has no Marker_Root/Front/Top; skipped.`)
		cache[name] = false
		return nil
	end
	local back = (root - front).Unit
	local up = (top - root).Unit
	local right = up:Cross(back).Unit
	up = back:Cross(right).Unit
	local prepared = {
		frame = CFrame.fromMatrix(root, right, up, back),
		scale = 1 / (front - root).Magnitude,
		meshes = meshes,
	}
	cache[name] = prepared
	return prepared
end

function KitLibrary.has(name: string): boolean
	return prepare(name) ~= nil
end

-- True when at least one module has been imported.
function KitLibrary.anyImported(): boolean
	local kit = folder()
	return kit ~= nil and #kit:GetChildren() > 0
end

local function style(part: BasePart, name: string, module: string)
	local group, look = string.match(name, "^(%w+)_(%w+)$")
	if look == "Glow" then
		part.Material = Enum.Material.Neon
		part.Color = KitLibrary.GlowColors[group or ""] or KitLibrary.GlowColors.Cool
		part.CastShadow = false
	elseif look == "Glass" then
		part.Material = Enum.Material.Glass
		part.Color = Color3.fromRGB(140, 190, 230)
		part.Transparency = 0.6
		part.Reflectance = 0.08
		part.CastShadow = false
	else
		part.CastShadow = true
		local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
		if appearance and not UNTINTED[module] then
			pcall(function()
				(appearance :: any).Color = KitLibrary.BakedTint
			end)
		end
	end
end

--[[
	Places module `name` with its origin at `base` (its -Z front along
	base.LookVector). `scale` stretches per module axis. Returns the model, or
	nil when the module isn't imported.
]]
function KitLibrary.place(name: string, parent: Instance, base: CFrame, scale: Vector3?): Model?
	local prepared = prepare(name)
	if not prepared then
		return nil
	end
	local s = scale or Vector3.one
	local model = Instance.new("Model")
	model.Name = name
	for _, source in prepared.meshes do
		local part = source:Clone()
		for _, child in part:GetChildren() do
			if not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		local offset = prepared.frame:ToObjectSpace(source.CFrame)
		local rotation = offset.Rotation
		local rx, ry, rz = rotation.RightVector, rotation.UpVector, -rotation.LookVector
		local function stretch(axis: Vector3): number
			return math.abs(axis.X) * s.X + math.abs(axis.Y) * s.Y + math.abs(axis.Z) * s.Z
		end
		part.Size = source.Size * prepared.scale * Vector3.new(stretch(rx), stretch(ry), stretch(rz))
		part.CFrame = base * CFrame.new(offset.Position * prepared.scale * s) * rotation
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Locked = true
		style(part, source.Name, name)
		part.Parent = model
	end
	model.Parent = parent
	return model
end

return KitLibrary
