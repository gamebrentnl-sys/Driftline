--[[
	HeroArmor

	Dresses a player's R15 character as their legend, using meshes built by
	tools/blender/build_<hero>_character.py and imported in Studio to:

	  ReplicatedStorage
	    DriftlineAssets         (Folder)
	      Characters            (Folder)
	        Kestrel             (Model from the 3D Importer)

	Mesh names are <R15PartName>_<Look> (e.g. UpperTorso_Armor, Head_Visor).
	Each mesh is cloned, scaled per axis to the player's real part size, and
	welded to that body part, so it follows every existing animation.

	What stays untouched: body part sizes and CFrames, Hitboxes (separate parts
	made from the limbs), collisions, Humanoid settings, movement. Armor parts
	are Massless, CanCollide/CanQuery/CanTouch off, so bullets, mantles and
	slides never see them.

	When a hero model is found, the original body parts are made invisible
	(Transparency only; they keep colliding and animating), and accessories,
	clothing and the face decal are removed so they don't poke through. With no
	imported model nothing changes at all: the player's own avatar is shown.

	Lives in Shared so the UI can also call HeroArmor.apply on a dummy inside a
	ViewportFrame (character select preview). HeroArmor.start() is server-only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityConfig = require(ReplicatedStorage.Shared.Abilities.AbilityConfig)
local Study = require(ReplicatedStorage.Shared.Characters.KestrelStudy)
local HeroBody = require(ReplicatedStorage.Shared.Characters.HeroBody)
local HeroVisuals = require(ReplicatedStorage.Shared.Characters.HeroVisuals)
local ReferenceRig = require(ReplicatedStorage.Shared.Characters.ReferenceRig)

local ARMOR_FOLDER = "DriftlineArmor"
local HIDDEN_ATTR = "DriftlineHeroHidden" -- set on body parts we made invisible
local LEGEND_ATTR = AbilityConfig.Attr.Legend

local HeroArmor = {}
HeroArmor.FolderName = ARMOR_FOLDER

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[Driftline] " .. message)
	end
end

type Template = {
	part: string,
	source: BasePart,
	offset: CFrame, -- relative to the reference part centre, in design studs
	size: Vector3, -- design studs, in the mesh's own axes
	look: string,
}

local templateCache: { [string]: { Template }? } = {}

local function findSource(heroId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local folder = assets and assets:FindFirstChild("Characters")
	return folder and folder:FindFirstChild(heroId)
end

-- Reads an imported hero model into templates. Uses Marker_Root/Front/Top for
-- position, direction and scale, like ImportedViewmodel.
local function loadTemplates(heroId: string): { Template }?
	if templateCache[heroId] ~= nil then
		return templateCache[heroId] or nil
	end
	local source = findSource(heroId)
	if not source then
		return nil -- not cached: the model may be added later in Studio
	end

	local markers: { [string]: Vector3 } = {}
	local meshes: { BasePart } = {}
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") then
			local markerName = string.match(descendant.Name, "^Marker_(%w+)")
			if markerName then
				markers[markerName] = descendant.Position
			else
				table.insert(meshes, descendant)
			end
		end
	end
	local root, front, top = markers.Root, markers.Front, markers.Top
	if not (root and front and top) or (front - root).Magnitude < 1e-4 then
		warnOnce(
			heroId,
			`Character '{heroId}' in DriftlineAssets.Characters has no Marker_Root/Front/Top. Import the whole FBX.`
		)
		templateCache[heroId] = false :: any
		return nil
	end

	local backAxis = (root - front).Unit
	local upAxis = (top - root).Unit
	local rightAxis = upAxis:Cross(backAxis).Unit
	upAxis = backAxis:Cross(rightAxis).Unit
	local frame = CFrame.fromMatrix(root, rightAxis, upAxis, backAxis)
	local scale = 1 / (front - root).Magnitude

	local templates: { Template } = {}
	for _, mesh in meshes do
		local partName, look = string.match(mesh.Name, "^(%w+)_(%w+)$")
		local ref = partName and ReferenceRig[partName]
		if ref and look then
			local design = frame:ToObjectSpace(mesh.CFrame)
			local offset = CFrame.new(design.Position * scale - ref.center) * design.Rotation
			table.insert(templates, {
				part = partName :: string,
				source = mesh,
				offset = offset,
				size = mesh.Size * scale,
				look = look :: string,
			})
		end
	end
	templateCache[heroId] = templates
	return templates
end

-- Per-axis scale of a direction (in the body part's axes) for a part ratio.
local function axisRatio(direction: Vector3, ratio: Vector3): number
	local d = Vector3.new(math.abs(direction.X), math.abs(direction.Y), math.abs(direction.Z))
	local total = d.X + d.Y + d.Z
	if total < 1e-6 then
		return 1
	end
	return (d.X * ratio.X + d.Y * ratio.Y + d.Z * ratio.Z) / total
end

local function material(name: string): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else Enum.Material.SmoothPlastic
end

local function setBodyHidden(character: Model, hidden: boolean)
	for _, child in character:GetChildren() do
		if child:IsA("BasePart") and ReferenceRig[child.Name] then
			if hidden then
				if child:GetAttribute(HIDDEN_ATTR) == nil then
					child:SetAttribute(HIDDEN_ATTR, child.Transparency)
				end
				child.Transparency = 1
			else
				local original = child:GetAttribute(HIDDEN_ATTR)
				if type(original) == "number" then
					child.Transparency = original
					child:SetAttribute(HIDDEN_ATTR, nil)
				end
			end
		end
	end
end

local function stripAvatar(character: Model)
	for _, child in character:GetChildren() do
		if
			child:IsA("Accessory")
			or child:IsA("Shirt")
			or child:IsA("Pants")
			or child:IsA("ShirtGraphic")
		then
			child:Destroy()
		end
	end
	local head = character:FindFirstChild("Head")
	if head then
		for _, child in head:GetChildren() do
			if child:IsA("Decal") then
				child:Destroy()
			end
		end
	end
end

function HeroArmor.remove(character: Model)
	local folder = character:FindFirstChild(ARMOR_FOLDER)
	if folder then
		folder:Destroy()
	end
	HeroBody.remove(character)
	setBodyHidden(character, false)
end

-- Dresses `character` as `heroId`. Returns true if armor was applied.
function HeroArmor.apply(character: Model, heroId: string, reviewEligible: boolean?): boolean
	HeroArmor.remove(character)

	-- Skinned body (spec 10 C2) first; the rigid <R15Part>_<Look> meshes below
	-- are the fallback when only the v2 character is imported. The (empty)
	-- folder keeps the "which hero is worn" contract of refresh() and TrainingFrame.
	local review = if reviewEligible and heroId == "Kestrel" then Study.source() else nil
	if HeroBody.apply(character, heroId, review) then
		local marker = Instance.new("Model")
		marker.Name = ARMOR_FOLDER
		marker:SetAttribute("Hero", heroId)
		marker:SetAttribute("Skinned", true)
		marker:SetAttribute("Review", review ~= nil)
		stripAvatar(character)
		setBodyHidden(character, true)
		marker.Parent = character
		return true
	end

	local templates = loadTemplates(heroId)
	if not templates or #templates == 0 then
		return false
	end
	local hero = HeroVisuals.get(heroId)

	local folder = Instance.new("Model")
	folder.Name = ARMOR_FOLDER
	folder:SetAttribute("Hero", heroId)

	for _, template in templates do
		local limb = character:FindFirstChild(template.part)
		local ref = ReferenceRig[template.part]
		if limb and limb:IsA("BasePart") and ref then
			local ratio = limb.Size / ref.size
			local rot = template.offset
			local part = template.source:Clone()
			for _, child in part:GetChildren() do
				if not child:IsA("SurfaceAppearance") then
					child:Destroy()
				end
			end
			part.Size = Vector3.new(
				template.size.X * axisRatio(rot.RightVector, ratio),
				template.size.Y * axisRatio(rot.UpVector, ratio),
				template.size.Z * axisRatio(-rot.LookVector, ratio)
			)
			if hero and not part:FindFirstChildOfClass("SurfaceAppearance") then
				local look = hero.looks[template.look] or hero.looks.Armor
				part.Color = look.Color
				part.Material = material(look.Material)
				part.Reflectance = look.Reflectance or 0
			end
			part.Name = template.source.Name
			part.Anchored = false
			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = template.look ~= "Energy"
			part:SetAttribute("BodyPart", template.part)

			local offset = CFrame.new(template.offset.Position * ratio) * template.offset.Rotation
			part.CFrame = limb.CFrame * offset
			local weld = Instance.new("Weld")
			weld.Part0 = limb
			weld.Part1 = part
			weld.C0 = offset
			weld.Parent = part
			part.Parent = folder
		end
	end

	stripAvatar(character)
	setBodyHidden(character, true)
	folder.Parent = character
	return true
end

local function refresh(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local heroId = player:GetAttribute(LEGEND_ATTR)
	if type(heroId) ~= "string" then
		heroId = AbilityConfig.DefaultLegend
	end
	local current = character:FindFirstChild(ARMOR_FOLDER)
	local eligible = heroId == "Kestrel" and player:GetAttribute("DL_InPractice") == true and Study.enabled()
	if
		current
		and current:GetAttribute("Hero") == heroId
		and (current:GetAttribute("Review") == true) == eligible
	then
		return
	end
	HeroArmor.apply(character, heroId :: string, eligible)
end

function HeroArmor.start()
	local function onPlayer(player: Player)
		if Study.enabled() then
			player:GetAttributeChangedSignal("DL_InPractice"):Connect(function()
				refresh(player)
			end)
		end
		player.CharacterAppearanceLoaded:Connect(function()
			refresh(player)
		end)
		player:GetAttributeChangedSignal(LEGEND_ATTR):Connect(function()
			refresh(player)
		end)
		if player.Character then
			task.defer(refresh, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return HeroArmor
