--[[
	PropLibrary (server)

	Swaps a Part-built kit prop for its Blender mesh version once that mesh
	has been imported (tools/blender/build_props.py, docs/ASSET_IMPORT.md
	step F). Put the imported models here:

	  ReplicatedStorage
	    DriftlineAssets   (Folder)
	      Props           (Folder)
	        Reactor       (Model from the importer, markers included)
	        Crate
	        Console

	Mesh names are <Group>_<Look>:
	  Baked   keeps the importer's SurfaceAppearance (baked PBR set)
	  Glow    Neon in the prop's glow color
	  Glass   see-through glass
	  Accent  PaintedPanel library material tinted with the accent color
	Marker_Root/Front/Top give the prop's origin, forward and up, so the
	importer's scale and axis settings don't matter (same as the Kestrel).

	The Part version stays the source of truth for gameplay: swap() keeps its
	colliding parts as invisible collision and its lights, and removes the
	visual-only parts. Without an import nothing changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MaterialLibrary = require(ReplicatedStorage.Shared.Graphics.MaterialLibrary)

local PropLibrary = {}

export type Style = {
	glow: Color3?,
	accent: Color3?,
	-- swap only: parts with these names stay as they are (animated glows).
	keep: { [string]: boolean }?,
}

type Prepared = {
	frame: CFrame, -- design space inside the imported model
	scale: number, -- studs per design unit inside the imported model
	meshes: { BasePart },
}

local cache: { [string]: Prepared | false } = {}

local function prepare(name: string): Prepared?
	local cached = cache[name]
	if cached ~= nil then
		return cached or nil
	end
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local props = assets and assets:FindFirstChild("Props")
	local source = props and props:FindFirstChild(name)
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
		warn(
			`[Driftline] Prop '{name}' in DriftlineAssets.Props has no Marker_Root/Front/Top. Using the Part version.`
		)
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

function PropLibrary.has(name: string): boolean
	return prepare(name) ~= nil
end

local function style(part: BasePart, look: string, options: Style?)
	if look == "Glow" then
		part.Material = Enum.Material.Neon
		part.Color = (options and options.glow) or Color3.fromRGB(110, 190, 255)
		part.CastShadow = false
	elseif look == "Glass" then
		part.Material = Enum.Material.Glass
		part.Color = Color3.fromRGB(150, 200, 255)
		part.Transparency = 0.7
		part.Reflectance = 0.1
		part.CastShadow = false
	elseif look == "Accent" then
		-- PaintedPanel keeps the part color as its tint.
		part.Color = (options and options.accent) or Color3.fromRGB(255, 132, 36)
		MaterialLibrary.apply(part, "PaintedPanel", Enum.Material.SmoothPlastic)
	end
end

--[[
	Places the mesh version of `name` at `base` (floor point, -Z forward)
	inside `parent`. `scale` stretches it per axis (a 6-wide console from the
	5-wide mesh = Vector3.new(1.2, 1, 1)). Returns the model, or nil when
	the prop isn't imported.
]]
function PropLibrary.place(
	name: string,
	parent: Instance,
	base: CFrame,
	scale: Vector3?,
	options: Style?
): Model?
	local prepared = prepare(name)
	if not prepared then
		return nil
	end
	local s = scale or Vector3.one
	local model = Instance.new("Model")
	model.Name = name .. "Mesh"
	for _, source in prepared.meshes do
		local part = source:Clone()
		for _, child in part:GetChildren() do
			if not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		local offset = prepared.frame:ToObjectSpace(source.CFrame)
		local position = offset.Position * prepared.scale * s
		local rotation = offset.Rotation
		-- Per-axis stretch mapped into the part's own axes.
		local rx, ry, rz = rotation.RightVector, rotation.UpVector, -rotation.LookVector
		local function stretch(axis: Vector3): number
			return math.abs(axis.X) * s.X + math.abs(axis.Y) * s.Y + math.abs(axis.Z) * s.Z
		end
		part.Size = source.Size * prepared.scale * Vector3.new(stretch(rx), stretch(ry), stretch(rz))
		part.CFrame = base * CFrame.new(position) * rotation
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		local look = string.match(source.Name, "_(%w+)$") or "Baked"
		style(part, look, options)
		part.Parent = model
	end
	model.Parent = parent
	return model
end

--[[
	Replaces the visuals of a Part-built prop `built` with the mesh version.
	Colliding parts stay as invisible collision; parts holding lights stay
	(invisible) so the lighting is unchanged; every other part is removed.
	Returns true when the swap happened.
]]
function PropLibrary.swap(built: Model, name: string, base: CFrame, scale: Vector3?, options: Style?): boolean
	if not PropLibrary.has(name) then
		return false
	end
	local keep = options and options.keep or {}
	for _, d in built:GetDescendants() do
		if d:IsA("BasePart") and not keep[d.Name] then
			local holdsLight = d:FindFirstChildWhichIsA("Light") ~= nil
			if d.CanCollide or holdsLight then
				d.Transparency = 1
				d.CastShadow = false
				d:RemoveTag("DriftlineDecor")
			else
				d:Destroy()
			end
		end
	end
	return PropLibrary.place(name, built, base, scale, options) ~= nil
end

return PropLibrary
