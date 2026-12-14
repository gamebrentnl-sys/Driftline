--!strict
--[[
	HeroBody

	The skinned third-person hero body (spec 10, task C2). Counterpart of the
	rigid HeroArmor path: when the imported hero model

	  ReplicatedStorage.DriftlineAssets.Characters.<Hero>

	contains skinned MeshParts named Body_<Look> (Body_Suit, Body_Armor,
	Body_Accent, Body_Energy, Body_Visor, built by
	tools/blender/build_kestrel_body.py), they are cloned straight into the
	character Model (never a sub-Model: that would break the binding between the
	Bones and the R15 parts) and welded to HumanoidRootPart. The bones carry the
	R15 part names, so the mesh bends with every Motor6D animation.

	The meshes are modelled with the HumanoidRootPart centre at the origin in
	the R15 rest pose (spike H0), so a clone is placed at HumanoidRootPart's
	CFrame. Body part sizes, Hitboxes and collisions are never touched; the
	clones are Massless, CanCollide/CanQuery/CanTouch off.

	Import with rig type Custom and keep the Bones (docs/ASSET_IMPORT.md step I).
	Two layouts are handled:
	  - Bones inside the MeshParts (spike H0): meshes sit at the origin; if only
	    one mesh has them they are copied into the others.
	  - Bones under a separate Part (the 5-mesh KestrelBody import: a "RootPart"
	    holds the whole bone tree and the meshes have none, and sit away from the
	    origin): each clone is placed at hrp * RootPart^-1 * mesh, and the bone
	    tree is copied into every mesh with its top bones re-based to that mesh.

	HeroBody.apply returns false (changing nothing) when no skinned body is
	imported, so HeroArmor falls back to the rigid <R15Part>_<Look> meshes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeroVisuals = require(ReplicatedStorage.Shared.Characters.HeroVisuals)

local BODY_PREFIX = "Body_"
local TAG_ATTR = "DriftlineBodyMesh" -- set on every mesh this module puts into a character
local TINTED_ATTR = "DriftlineBodyTinted"

local HeroBody = {}
HeroBody.MeshAttr = TAG_ATTR

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Driftline] " .. message)
	end
end

-- Class names that never belong on a clone put into a live character.
local STRIP_CLASSES = { Script = true, LocalScript = true, ModuleScript = true, Sound = true }

local function findSource(heroId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local folder = assets and assets:FindFirstChild("Characters")
	return folder and folder:FindFirstChild(heroId)
end

-- Look name of a Body_<Look> mesh ("Suit" for "Body_Suit"), or nil.
function HeroBody.lookOf(meshName: string): string?
	local look = string.match(meshName, "^" .. BODY_PREFIX .. "(%w+)$")
	return look
end

-- The Body_* MeshParts of an imported hero model (empty when it has none).
function HeroBody.findMeshes(source: Instance): { MeshPart }
	local meshes: { MeshPart } = {}
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("MeshPart") and HeroBody.lookOf(descendant.Name) then
			table.insert(meshes, descendant)
		end
	end
	table.sort(meshes, function(a, b)
		return a.Name < b.Name
	end)
	return meshes
end

-- True when `heroId` has an imported skinned body.
function HeroBody.isAvailable(heroId: string): boolean
	local source = findSource(heroId)
	return source ~= nil and #HeroBody.findMeshes(source) > 0
end

local function bonesOf(mesh: Instance): { Bone }
	local bones = {}
	for _, child in mesh:GetChildren() do
		if child:IsA("Bone") then
			table.insert(bones, child)
		end
	end
	return bones
end

-- Bones that sit under a plain Part of the imported model (not inside a
-- MeshPart): that Part and its top-level Bones. nil for the other layout.
local function findBoneRoot(source: Instance): (BasePart?, { Bone })
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") and not HeroBody.lookOf(descendant.Name) then
			local bones = bonesOf(descendant)
			if #bones > 0 then
				return descendant, bones
			end
		end
	end
	return nil, {}
end

-- Copies the bone tree held by `boneRoot` into a mesh clone, re-basing each top
-- bone: its CFrame is relative to its parent, which is now the mesh, so it must
-- keep the same place in model space (mesh:ToObjectSpace(root * top)).
local function copyRootBones(mesh: MeshPart, sourceMesh: BasePart, boneRoot: BasePart, tops: { Bone })
	for _, top in tops do
		local bone = top:Clone()
		bone.CFrame = sourceMesh.CFrame:ToObjectSpace(boneRoot.CFrame * top.CFrame)
		bone.Parent = mesh
	end
end

-- The 3D Importer may put the Bones in one MeshPart only. Roblox skins a mesh
-- only with Bones inside that mesh, so copy them into the meshes that have none.
local function shareBones(clones: { MeshPart }, heroId: string)
	local donor: MeshPart? = nil
	for _, mesh in clones do
		if #bonesOf(mesh) > 0 then
			donor = mesh
			break
		end
	end
	if not donor then
		warnOnce(
			heroId .. "_bones",
			`Skinned body '{heroId}' has no Bone instances; import with rig type Custom and keep the Bones (ASSET_IMPORT step I).`
		)
		return
	end
	for _, mesh in clones do
		if mesh ~= donor and #bonesOf(mesh) == 0 then
			for _, bone in bonesOf(donor) do
				bone:Clone().Parent = mesh
			end
		end
	end
end

local function material(name: string): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else Enum.Material.SmoothPlastic
end

-- Hero colour: a SurfaceAppearance keeps its baked maps and is only tinted
-- (Body_Accent is baked neutral so it can be gold, white, ...); a mesh without
-- one gets the look's colour and material.
local function dress(mesh: MeshPart, lookName: string, heroId: string)
	local hero = HeroVisuals.get(heroId)
	local look = hero and (hero.looks[lookName] or hero.looks.Armor)
	if not look then
		return
	end
	local appearance = mesh:FindFirstChildOfClass("SurfaceAppearance")
	if appearance then
		if lookName == "Accent" then
			appearance.Color = look.Color
			mesh:SetAttribute(TINTED_ATTR, true)
		end
	else
		mesh.Color = look.Color
		mesh.Material = material(look.Material)
		mesh.Reflectance = look.Reflectance or 0
	end
end

-- Removes the skinned body from `character` (does nothing when there is none).
function HeroBody.remove(character: Instance)
	for _, child in character:GetChildren() do
		if child:GetAttribute(TAG_ATTR) ~= nil then
			child:Destroy()
		end
	end
end

-- True when `character` currently wears a skinned body (of `heroId` if given).
function HeroBody.isWorn(character: Instance, heroId: string?): boolean
	for _, child in character:GetChildren() do
		local worn = child:GetAttribute(TAG_ATTR)
		if worn ~= nil and (heroId == nil or worn == heroId) then
			return true
		end
	end
	return false
end

-- True when the body's front (the Body_Visor mesh) ends up behind the spine
-- axis (HumanoidRootPart-local +Z). A source attribute `FaceFlip` (bool) overrides
-- the detection by hand. Pure on its inputs, so it is testable.
function HeroBody.facesBackwards(clones: { MeshPart }, placements: { CFrame }, source: Instance): boolean
	local override = source:GetAttribute("FaceFlip")
	if type(override) == "boolean" then
		return override
	end
	for index, clone in clones do
		if HeroBody.lookOf(clone.Name) == "Visor" then
			return placements[index].Position.Z > 0.05
		end
	end
	return false
end

-- Puts the hero's skinned body into `character`. Returns true if applied.
-- Hiding the original R15 parts and stripping the avatar stays with HeroArmor.
function HeroBody.apply(character: Model, heroId: string, review: Model?): boolean
	HeroBody.remove(character)
	local source = review or findSource(heroId)
	if not source then
		return false
	end
	local meshes = HeroBody.findMeshes(source)
	if #meshes == 0 then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end

	local boneRoot, topBones = findBoneRoot(source)
	local clones: { MeshPart } = {}
	local placements: { CFrame } = {} -- where each clone goes relative to HumanoidRootPart
	for _, mesh in meshes do
		local clone = mesh:Clone()
		for _, descendant in clone:GetDescendants() do
			-- The importer adds a Motor6D per mesh (Part0 = its own RootPart); here the
			-- weld and the character's Motor6Ds do the driving.
			if STRIP_CLASSES[descendant.ClassName] or descendant:IsA("Motor6D") then
				descendant:Destroy()
			end
		end
		clone.Anchored = false
		clone.Massless = true
		clone.CanCollide = false
		clone.CanQuery = false
		clone.CanTouch = false
		clone.CastShadow = HeroBody.lookOf(clone.Name) ~= "Energy"
		clone:SetAttribute(TAG_ATTR, heroId)
		if not review then
			dress(clone, HeroBody.lookOf(clone.Name) :: string, heroId)
		else
			clone.Color = Color3.new(1, 1, 1)
		end
		if boneRoot and #bonesOf(clone) == 0 then
			copyRootBones(clone, mesh, boneRoot, topBones)
		end
		table.insert(clones, clone)
		table.insert(
			placements,
			if boneRoot then boneRoot.CFrame:Inverse() * mesh.CFrame else CFrame.identity
		)
	end
	if not boneRoot then
		shareBones(clones, heroId)
	elseif HeroBody.facesBackwards(clones, placements, source) then
		-- The importer's axis conversion can leave the model facing +Z (the visor
		-- behind the spine axis). Turn the whole body half a turn about the
		-- HumanoidRootPart's vertical axis; it stays a proper rotation, so left and
		-- right stay where they belong.
		local turn = CFrame.Angles(0, math.pi, 0)
		for index, placement in placements do
			placements[index] = turn * placement
		end
	end

	for index, clone in clones do
		clone.CFrame = root.CFrame * placements[index]
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = clone
		weld.Parent = clone
		clone.Parent = character
	end
	return true
end

return HeroBody
