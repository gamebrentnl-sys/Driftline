--[[
	TrainingFrame

	Dresses a training dummy as a Directorate "training frame" instead of a
	default avatar (docs/specs/firing-range.md 7.2; this replaces visual-art-pass
	task T4). Used by the range dummies, the ability test range and the debug
	match dummies.

	  TrainingFrame.dress(model, tier)   once, when the dummy is made
	  TrainingFrame.setTier(model, tier) recolours the tier parts only

	With the imported Kestrel model (ReplicatedStorage.DriftlineAssets.Characters.Kestrel),
	skinned (Body_* meshes, HeroBody) or rigid, the frame is Kestrel's armor, recoloured: frame grey, dark suit, visor and
	energy parts in the tier colour. Without it the frame is built from simple
	parts: matte grey body, dark limbs, a chest plate and visor bar in the tier
	colour and an orange target ring on the chest.

	What never changes: body part sizes, CFrames, CanCollide, CanQuery, the
	Hitboxes folder. Everything added is welded, Massless and non-colliding,
	non-queryable, so shots and movement never see it.

	options.keepColors = true leaves the body colours alone (debug match
	dummies keep their squad colour) and only adds the tier parts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local HeroArmor = require(ReplicatedStorage.Shared.Characters.HeroArmor)
local HeroBody = require(ReplicatedStorage.Shared.Characters.HeroBody)
local MaterialLibrary = require(ReplicatedStorage.Shared.Graphics.MaterialLibrary)

local TrainingFrame = {}

TrainingFrame.FolderName = "TrainingFrame"
TrainingFrame.TierAttribute = "TrainingTier"
TrainingFrame.TierPartAttribute = "TrainingTierPart"

local HAZARD_ORANGE = Color3.fromRGB(204, 89, 20) -- tier 0 (no shield)
local BODY = Color3.fromRGB(92, 94, 98)
local LIMBS = Color3.fromRGB(44, 46, 50)
local FRAME_GREY = Color3.new(0.55, 0.57, 0.60) -- lighter than v1 (0.35): dummies read against dark cover
local SUIT = Color3.new(0.27, 0.29, 0.33)
local TORSO_PARTS = { Head = true, UpperTorso = true, LowerTorso = true, Torso = true }
local KESTREL = "Kestrel"

-- Tier colour, desaturated 20 %. Tier 0 is hazard orange.
function TrainingFrame.tierColor(tier: number): Color3
	if tier <= 0 then
		return HAZARD_ORANGE
	end
	local info = GunplayConfig.ShieldTiers[tier] or GunplayConfig.ShieldTiers[1]
	local h, s, v = info.Color:ToHSV()
	return Color3.fromHSV(h, s * 0.8, v)
end

local function stripAvatar(model: Model)
	for _, child in model:GetDescendants() do
		local isClothing = child:IsA("Accessory")
			or child:IsA("Shirt")
			or child:IsA("Pants")
			or child:IsA("ShirtGraphic")
			or child:IsA("BodyColors")
		if isClothing or (child:IsA("Decal") and child.Name == "face") then
			child:Destroy()
		end
	end
end

local function recolorBody(model: Model)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
			MaterialLibrary.apply(child, "PaintedPanel", Enum.Material.SmoothPlastic)
			child.Color = if TORSO_PARTS[child.Name] then BODY else LIMBS
		end
	end
end

-- Welds a decorative part to `limb` at `offset`. Never collides, never queried, never heavy.
local function attach(folder: Instance, limb: BasePart, part: BasePart, offset: CFrame)
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = limb.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = limb
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = folder
end

local function makePart(name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	return part
end

local function chestOf(model: Model): BasePart?
	for _, name in { "UpperTorso", "Torso", "HumanoidRootPart" } do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function addSimpleFrame(model: Model, folder: Instance, tier: number)
	local color = TrainingFrame.tierColor(tier)
	local chest = chestOf(model)
	if chest then
		local z = -(chest.Size.Z / 2 + 0.075)
		local plate = makePart("ChestPlate", Vector3.new(1.6, 1.2, 0.15), color)
		plate:SetAttribute(TrainingFrame.TierPartAttribute, true)
		attach(folder, chest, plate, CFrame.new(0, chest.Size.Y * 0.1, z))
		-- Orange target ring on the plate (a flat cylinder facing forward).
		local ring =
			makePart("TargetRing", Vector3.new(0.05, 0.6, 0.6), HAZARD_ORANGE, Enum.PartType.Cylinder)
		attach(
			folder,
			chest,
			ring,
			CFrame.new(0, chest.Size.Y * 0.1, z - 0.1) * CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local visor = makePart("Visor", Vector3.new(0.9, 0.25, 0.1), color)
		visor:SetAttribute(TrainingFrame.TierPartAttribute, true)
		attach(folder, head, visor, CFrame.new(0, 0.05, -(head.Size.Z / 2 + 0.05)))
	end
end

-- Sets a body mesh's colour: a baked SurfaceAppearance is tinted (its maps stay),
-- a mesh without one is coloured directly.
local function tint(part: BasePart, color: Color3)
	local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
	if appearance then
		appearance.Color = color
	else
		part.Color = color
	end
end

-- Skinned body (spec 10 C5): same palette as the rigid frame. Visor and energy
-- take the tier colour, armour is frame grey, suit and accent are dark.
local function recolorSkinned(model: Model, tier: number)
	local color = TrainingFrame.tierColor(tier)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute(HeroBody.MeshAttr) ~= nil then
			local look = HeroBody.lookOf(child.Name)
			if look == "Visor" or look == "Energy" then
				tint(child, color)
				child:SetAttribute(TrainingFrame.TierPartAttribute, true)
			elseif look == "Armor" then
				tint(child, FRAME_GREY)
			else
				tint(child, SUIT)
			end
		end
	end
end

-- Recolours the armor parts HeroArmor built (names are <R15Part>_<Look>).
local function recolorKestrel(model: Model, tier: number)
	if HeroBody.isWorn(model, KESTREL) then
		recolorSkinned(model, tier)
		return
	end
	local folder = model:FindFirstChild(HeroArmor.FolderName)
	if not folder then
		return
	end
	local color = TrainingFrame.tierColor(tier)
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") then
			local look = string.match(child.Name, "_(%w+)$") or "Armor"
			if look == "Visor" or look == "Energy" then
				child.Color = color
				child:SetAttribute(TrainingFrame.TierPartAttribute, true)
			elseif look == "Armor" then
				child.Color = FRAME_GREY
			else
				child.Color = SUIT
			end
		end
	end
end

local function hasKestrel(): boolean
	local assets = ReplicatedStorage:FindFirstChild("DriftlineAssets")
	local characters = assets and assets:FindFirstChild("Characters")
	return characters ~= nil and characters:FindFirstChild(KESTREL) ~= nil
end

function TrainingFrame.dress(model: Model, tier: number, options: { keepColors: boolean? }?)
	local keepColors = options ~= nil and options.keepColors == true
	local old = model:FindFirstChild(TrainingFrame.FolderName)
	if old then
		old:Destroy()
	end
	model:SetAttribute(TrainingFrame.TierAttribute, tier)

	if not keepColors and hasKestrel() and HeroArmor.apply(model, KESTREL) then
		recolorKestrel(model, tier)
		return
	end

	stripAvatar(model)
	if not keepColors then
		recolorBody(model)
	end
	local folder = Instance.new("Model")
	folder.Name = TrainingFrame.FolderName
	addSimpleFrame(model, folder, tier)
	folder.Parent = model
end

function TrainingFrame.setTier(model: Model, tier: number)
	model:SetAttribute(TrainingFrame.TierAttribute, tier)
	local color = TrainingFrame.tierColor(tier)
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") and child:GetAttribute(TrainingFrame.TierPartAttribute) then
			tint(child, color)
		end
	end
end

return TrainingFrame
