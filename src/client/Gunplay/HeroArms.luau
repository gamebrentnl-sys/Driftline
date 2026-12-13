--[[
	HeroArms

	Swaps a weapon's built-in first-person arms for the selected hero's own arm
	meshes when they have been imported:

	  ReplicatedStorage
	    DriftlineAssets
	      Arms
	        <LegendId>      (Model from the 3D Importer, e.g. KestrelArms.fbx
	                         renamed to "Kestrel")

	Convention (shared with the characters thread, see docs/VIEWMODEL_ARMS.md):
	hands are authored in weapon design space on the shared furniture every
	Driftline gun uses: the right hand around the standard pistol grip (grip top
	at the origin), the left hand cupping a handguard with its palm at
	Marker_LeftPalm (default (-0.02, -0.24, 0)). Mesh names start with RightHand,
	RightForearm, LeftHand or LeftForearm, then _<Look>. Markers Root/Front/Top
	give position, direction and scale like the weapon files.

	The right set is used as authored (every gun has the same grip). The left set
	is moved so its palm sits on the weapon's Marker_LeftHand; on pump guns it
	joins the Pump group so it rides the pump.

	If the hero has no imported arms, nothing changes: the weapon's own arms stay
	and get the hero's colors (ViewmodelLooks).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)

local HeroArms = {}

local ARM_LOOKS = { Glove = true, Sleeve = true, Armor = true }
local DEFAULT_LEFT_PALM = Vector3.new(-0.02, -0.24, 0)

function HeroArms.findSource(legend: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local folder = assets and assets:FindFirstChild("Arms")
	return folder and folder:FindFirstChild(legend)
end

-- Removes the weapon's own gloves and sleeves (the hero's arms take over).
function HeroArms.dropWeaponArms(built)
	for i = #built.parts, 1, -1 do
		local group = built.groups[i]
		local look = built.looks and built.looks[i]
		local isArm = group == "LeftArm"
			or group == "RightArm"
			or (group == "Pump" and look and ARM_LOOKS[look])
		if isArm then
			built.parts[i]:Destroy()
			table.remove(built.parts, i)
			table.remove(built.offsets, i)
			table.remove(built.groups, i)
			if built.looks then
				table.remove(built.looks, i)
			end
		end
	end
end

-- Which group carries the weapon's support hand (LeftArm, or Pump on pump guns)?
function HeroArms.leftGroupOf(built): string
	for i, group in built.groups do
		if group == "Pump" and built.looks and ARM_LOOKS[built.looks[i]] then
			return "Pump"
		end
	end
	return "LeftArm"
end

-- Returns true when the hero's arms replaced the weapon's own.
function HeroArms.apply(built, player: Player?): boolean
	if not built.imported or not player then
		return false
	end
	local legend = player:GetAttribute("Legend")
	if type(legend) ~= "string" then
		return false
	end
	local source = HeroArms.findSource(legend)
	if not source or source:FindFirstChildWhichIsA("Bone", true) then
		return false -- skinned v3 arms belong to SkinnedArms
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
	if not (root and front and top) or #meshes == 0 then
		return false
	end
	local unit = (front - root).Magnitude
	if unit < 1e-4 then
		return false
	end
	local backAxis = (root - front).Unit
	local upAxis = (top - root).Unit
	local rightAxis = upAxis:Cross(backAxis).Unit
	upAxis = backAxis:Cross(rightAxis).Unit
	local frame = CFrame.fromMatrix(root, rightAxis, upAxis, backAxis)
	local scale = 1 / unit

	local leftPalm = DEFAULT_LEFT_PALM
	if markers.LeftPalm then
		leftPalm = frame:PointToObjectSpace(markers.LeftPalm) * scale
	end
	local leftShift = if built.leftHand then built.leftHand - leftPalm else Vector3.zero

	-- Which group carries the weapon's support hand (LeftArm, or Pump on pump guns)?
	local leftGroup = HeroArms.leftGroupOf(built)

	HeroArms.dropWeaponArms(built)
	built.leftGroup = leftGroup
	built.sleeves = {}
	built.joints = {}
	for _, side in { "Left", "Right" } do
		local wrist, elbow = markers[side .. "Wrist"], markers[side .. "Elbow"]
		if wrist and elbow then
			local shift = if side == "Left" then leftShift else Vector3.zero
			built.joints[side] = {
				wrist = frame:PointToObjectSpace(wrist) * scale + shift,
				elbow = frame:PointToObjectSpace(elbow) * scale + shift,
			}
		end
	end

	for _, sourcePart in meshes do
		local prefix, lookName = string.match(sourcePart.Name, "^(%a+)_(%w+)")
		if prefix then
			local isLeft = string.sub(prefix, 1, 4) == "Left"
			local part = sourcePart:Clone()
			for _, child in part:GetChildren() do
				if not child:IsA("SurfaceAppearance") then
					child:Destroy()
				end
			end
			local offset = frame:ToObjectSpace(sourcePart.CFrame)
			offset = CFrame.new(offset.Position * scale + (if isLeft then leftShift else Vector3.zero))
				* offset.Rotation
			part.Size = sourcePart.Size * scale
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Massless = true
			part.CollisionGroup = GunplayNet.CollisionGroups.Effects
			part:SetAttribute("HeroArm", true)
			part.Parent = built.model
			table.insert(built.parts, part)
			if prefix == "LeftForearm" or prefix == "RightForearm" then
				built.sleeves[#built.parts] = if isLeft then "Left" else "Right"
			end
			table.insert(built.offsets, offset)
			table.insert(built.groups, if isLeft then leftGroup else "RightArm")
			if built.looks then
				table.insert(built.looks, lookName)
			end
		end
	end
	built.heroArms = legend
	return true
end

return HeroArms
