--[[
	ImportedViewmodel

	Loads a first-person viewmodel that was built in Blender
	(tools/blender/build_<weapon>.py) and imported with Studio's 3D Importer.
	Put the imported model here (see docs/ASSET_IMPORT.md):

	  ReplicatedStorage
	    DriftlineAssets         (Folder)
	      Viewmodels            (Folder)
	        Kestrel             (Model from the importer)

	Mesh parts are named <Group>_<Look> (for example Gun_Body, Mag_Accent,
	LeftArm_Glove). Group decides how the part moves (Gun, Mag, Pump, LeftArm,
	RightArm); Look picks its color and material from GunplayConfig.Viewmodel.Looks.

	Parts named Marker_<Name> are tiny cubes from the Blender file. They tell us
	where the gun's root is and which way is forward and up, so the importer's
	unit scale and axis settings don't matter. Root, Front (1 stud ahead) and
	Top (1 stud up) are required; Aim, Muzzle, Eject, MagGrab, LeftHand, Charge
	(charging handle), Trigger (trigger pivot) and Counter (ammo screen) are
	optional points the animations and effects use. Markers are removed.

	Groups: Gun, Guard (both rigid), Mag, Pump, Bolt, Charge, Trigger, LeftArm,
	RightArm. Unknown groups move with the gun.

	Textures: if the importer created a SurfaceAppearance on a part (the FBX
	carries baked PBR maps), it is kept and the flat look color is skipped.

	If no imported model is found this returns nil and the block placeholders
	are used instead, so the game always runs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)

local ImportedViewmodel = {}

local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Driftline] " .. message)
	end
end

local function findSource(weaponId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	if not assets then
		return nil
	end
	local folder = assets:FindFirstChild("Viewmodels") or assets
	return folder:FindFirstChild(weaponId)
end

local function material(name: string?): Enum.Material
	if name then
		local ok, value = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		if ok and value then
			return value
		end
	end
	return Enum.Material.SmoothPlastic
end

local function lookFor(lookName: string, weapon)
	local looks = GunplayConfig.Viewmodel.Looks
	local look = looks[lookName] or looks.Body
	local color = look.Color
	if color == "Body" then
		color = weapon.Color
	elseif color == "Accent" then
		color = weapon.AccentColor
	elseif color == "Glow" then
		color = weapon.GlowColor or GunplayConfig.Viewmodel.DefaultGlowColor
	end
	return color :: Color3, material(look.Material), look.Reflectance or 0, look.Transparency or 0
end

--[[
	Returns the same shape as WeaponModels.build, or nil when there is no
	usable imported model for this weapon.
]]
function ImportedViewmodel.build(weaponId: string, weapon)
	local source = findSource(weaponId)
	if not source then
		return nil
	end

	local markers: { [string]: Vector3 } = {}
	local meshes: { BasePart } = {}
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") then
			local markerName = string.match(descendant.Name, "^Marker_(%w+)")
			if markerName then
				markers[markerName] = descendant.CFrame.Position
			else
				table.insert(meshes, descendant)
			end
		end
	end

	local root, front, top = markers.Root, markers.Front, markers.Top
	if not (root and front and top) then
		warnOnce(
			weaponId,
			`Viewmodel '{weaponId}' in DriftlineAssets has no Marker_Root/Marker_Front/Marker_Top parts. `
				.. "Import the whole FBX (markers included). Using the placeholder model."
		)
		return nil
	end
	local unit = (front - root).Magnitude
	if unit < 1e-4 or #meshes == 0 then
		return nil
	end

	-- Frame of the design space inside the imported model, and its scale.
	local backAxis = (root - front).Unit
	local upAxis = (top - root).Unit
	local rightAxis = upAxis:Cross(backAxis).Unit
	upAxis = backAxis:Cross(rightAxis).Unit
	local frame = CFrame.fromMatrix(root, rightAxis, upAxis, backAxis)
	local scale = 1 / unit
	local finishCount = 0
	for _, sourcePart in meshes do
		local group = string.match(sourcePart.Name, "^(%w+)_Finish_")
		if group == "Gun" or group == "Mag" or group == "Pump" then
			finishCount += 1
		end
	end
	local staticFinish = finishCount >= 4

	local function toDesign(point: Vector3?): Vector3?
		if not point then
			return nil
		end
		return frame:PointToObjectSpace(point) * scale
	end

	local model = Instance.new("Model")
	model.Name = "Viewmodel_" .. weaponId

	local built = {
		model = model,
		parts = {},
		offsets = {},
		groups = {},
		byName = {},
		aim = toDesign(markers.Aim) or Vector3.new(0, 0.36, 0),
		muzzle = toDesign(markers.Muzzle) or Vector3.new(0, 0.05, -2.2),
		eject = toDesign(markers.Eject),
		magGrab = toDesign(markers.MagGrab),
		leftHand = toDesign(markers.LeftHand),
		leftHandFwd = toDesign(markers.LeftHandFwd), -- support fingers' direction (weapon-models spec)
		leftHandUp = toDesign(markers.LeftHandUp), -- back of the support hand
		charge = toDesign(markers.Charge),
		counter = toDesign(markers.Counter),
		triggerPivot = toDesign(markers.Trigger),
		looks = {},
		imported = true,
		staticFinish = staticFinish,
	}

	for _, sourcePart in meshes do
		local part = sourcePart:Clone()
		for _, child in part:GetChildren() do
			if not child:IsA("SurfaceAppearance") and not child:IsA("SpecialMesh") then
				child:Destroy()
			end
		end
		local groupName, lookName = string.match(sourcePart.Name, "^(%w+)_(%w+)")
		groupName = groupName or "Gun"
		lookName = lookName or "Body"
		local offset = frame:ToObjectSpace(sourcePart.CFrame)
		-- The Solar FBX was imported facing the opposite way from the Hero
		-- marker frame. Turn its baked shells around the marker root, not around
		-- each mesh center, so the receiver and magazine sit on the original rig.
		if staticFinish and lookName == "Finish" then
			offset = CFrame.Angles(0, math.pi, 0) * offset
		end
		offset = CFrame.new(offset.Position * scale) * offset.Rotation
		part.Size = sourcePart.Size * scale
		-- A SurfaceAppearance (textures added in Studio) wins over the flat look.
		if not part:FindFirstChildOfClass("SurfaceAppearance") then
			local color, mat, reflectance, transparency = lookFor(lookName, weapon)
			part.Color = color
			part.Material = mat
			part.Reflectance = reflectance
			part.Transparency = transparency
		end
		-- The baked Solar shells include the receiver and magazine geometry. Keep
		-- the original moving parts and markers, but hide their duplicate surfaces.
		if
			staticFinish
			and (groupName == "Gun" or groupName == "Guard" or groupName == "Mag" or groupName == "Pump")
			and lookName ~= "Finish"
			and lookName ~= "Glow"
			and lookName ~= "Glass"
		then
			part.Transparency = 1
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.CollisionGroup = GunplayNet.CollisionGroups.Effects
		part.Parent = model

		table.insert(built.parts, part)
		table.insert(built.offsets, offset)
		table.insert(built.groups, groupName)
		table.insert(built.looks, lookName)
		built.byName[part.Name] = #built.parts
	end

	return built
end

return ImportedViewmodel
