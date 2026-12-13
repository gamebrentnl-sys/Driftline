--[[
	Hitboxes

	Sets up collision groups and gives every character invisible hitbox parts:
	one per limb, a little larger than the limb, tagged with a zone (Head, Body,
	Legs). Bullets only hit hitboxes and the world, never the visible body parts,
	so hit zones are exact and the same for every avatar: box sizes come from the
	standard body (Shared.Characters.StandardBody), never from a player's own scaled limbs.

	Hitboxes are welded to the limbs, so they follow animations.
]]

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunplayConfig = require(ReplicatedStorage.Shared.Gunplay.GunplayConfig)
local GunplayNet = require(ReplicatedStorage.Shared.Gunplay.GunplayNet)
local StandardBody = require(ReplicatedStorage.Shared.Characters.StandardBody)
local StanceHitboxes = require(ReplicatedStorage.Shared.Characters.StanceHitboxes)

local GROUPS = GunplayNet.CollisionGroups
local FOLDER_NAME = "Hitboxes"
local ZONE_ATTRIBUTE = "DriftlineZone"

local DEBUG_COLORS = {
	Head = Color3.fromRGB(255, 60, 60),
	Body = Color3.fromRGB(255, 210, 60),
	Legs = Color3.fromRGB(60, 140, 255),
}

local Hitboxes = {}
Hitboxes.ZoneAttribute = ZONE_ATTRIBUTE
Hitboxes.FolderName = FOLDER_NAME

function Hitboxes.setupCollisionGroups()
	for _, name in GROUPS do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	local function set(a: string, b: string, collide: boolean)
		PhysicsService:CollisionGroupSetCollidable(a, b, collide)
	end
	-- Bullet rays: world and hitboxes only.
	set(GROUPS.Bullets, GROUPS.Characters, false)
	set(GROUPS.Bullets, GROUPS.Effects, false)
	set(GROUPS.Bullets, GROUPS.Bullets, false)
	set(GROUPS.Bullets, GROUPS.WorldOnly, false)
	set(GROUPS.Bullets, GROUPS.Hitboxes, true)
	set(GROUPS.Bullets, "Default", true)
	-- Wall checks: world only.
	set(GROUPS.WorldOnly, GROUPS.Characters, false)
	set(GROUPS.WorldOnly, GROUPS.Hitboxes, false)
	set(GROUPS.WorldOnly, GROUPS.Effects, false)
	set(GROUPS.WorldOnly, GROUPS.WorldOnly, false)
	set(GROUPS.WorldOnly, "Default", true)
	-- Hitboxes never physically collide with anything.
	for _, other in { "Default", GROUPS.Characters, GROUPS.Hitboxes, GROUPS.Effects } do
		set(GROUPS.Hitboxes, other, false)
	end
	-- Effects (tracers, sparks) never collide.
	for _, other in { "Default", GROUPS.Characters, GROUPS.Effects } do
		set(GROUPS.Effects, other, false)
	end
end

local function isHitbox(part: Instance): boolean
	return part:GetAttribute(ZONE_ATTRIBUTE) ~= nil
end

local function setCharacterGroup(part: Instance)
	if part:IsA("BasePart") and not isHitbox(part) then
		part.CollisionGroup = GROUPS.Characters
	end
end

-- Gives a character its hitboxes. Safe to call again (old hitboxes are replaced).
function Hitboxes.attach(character: Model)
	local old = character:FindFirstChild(FOLDER_NAME)
	if old then
		old:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	for limbName, zone in GunplayConfig.ZoneByLimb do
		local limb = character:FindFirstChild(limbName)
		if limb and limb:IsA("BasePart") then
			local box = Instance.new("Part")
			box.Name = "Hitbox_" .. limbName
			box.Size = StandardBody.hitboxSize(limbName, limb.Size, GunplayConfig.HitboxPadding)
			box.CFrame = limb.CFrame
			box.Massless = true
			box.CanCollide = false
			box.CanTouch = false
			box.CanQuery = true
			box.CastShadow = false
			box.Anchored = false
			box.CollisionGroup = GROUPS.Hitboxes
			box:SetAttribute(ZONE_ATTRIBUTE, zone)
			if GunplayConfig.Debug.ShowHitboxes then
				box.Transparency = 0.75
				box.Color = DEBUG_COLORS[zone] or Color3.new(1, 1, 1)
				box.Material = Enum.Material.ForceField
			else
				box.Transparency = 1
			end

			-- A Weld (not WeldConstraint) so setStance can move the box by changing C0.
			local weld = Instance.new("Weld")
			weld.Name = "HitboxWeld"
			weld.Part0 = limb
			weld.Part1 = box
			weld.C0 = CFrame.identity
			weld.Parent = box
			box.Parent = folder
		end
	end
	folder.Parent = character

	for _, descendant in character:GetDescendants() do
		setCharacterGroup(descendant)
	end
	character.DescendantAdded:Connect(setCharacterGroup)
end

-- Lowers the head, torso and arm hitboxes by `drop` studs (0 = standing), for the
-- crouch and slide stances (see Shared.Characters.StanceHitboxes). Legs stay.
-- Returns true if anything moved.
function Hitboxes.setStance(character: Model, drop: number): boolean
	local folder = character:FindFirstChild(FOLDER_NAME)
	if not folder then
		return false
	end
	local moved = false
	for _, box in folder:GetChildren() do
		local limbName = string.gsub(box.Name, "^Hitbox_", "")
		local weld = box:FindFirstChild("HitboxWeld")
		local limb = character:FindFirstChild(limbName)
		if
			StanceHitboxes.LoweredLimbs[limbName]
			and weld
			and weld:IsA("Weld")
			and limb
			and limb:IsA("BasePart")
		then
			-- Straight down in the world, expressed in the limb's own axes.
			local offset = limb.CFrame:VectorToObjectSpace(Vector3.new(0, -drop, 0))
			if (weld.C0.Position - offset).Magnitude > 1e-3 then
				weld.C0 = CFrame.new(offset)
				moved = true
			end
		end
	end
	return moved
end

-- Returns the zone name if `part` is a hitbox, plus the character it belongs to.
function Hitboxes.resolve(part: Instance?): (string?, Model?)
	if typeof(part) ~= "Instance" or not (part :: Instance):IsA("BasePart") then
		return nil, nil
	end
	local zone = (part :: BasePart):GetAttribute(ZONE_ATTRIBUTE)
	if type(zone) ~= "string" then
		return nil, nil
	end
	local folder = (part :: BasePart).Parent
	local character = folder and folder.Parent
	if folder and folder.Name == FOLDER_NAME and character and character:IsA("Model") then
		return zone, character
	end
	return nil, nil
end

--[[
	The box (in the character root's space) that holds every hitbox of a zone,
	using the limbs' current pose. Used by lag compensation.
	Returns center and half-size, or nil.
]]
function Hitboxes.zoneBounds(character: Model, zone: string, root: BasePart): (Vector3?, Vector3?)
	local folder = character:FindFirstChild(FOLDER_NAME)
	if not folder then
		return nil, nil
	end
	local minV, maxV
	for _, box in folder:GetChildren() do
		if box:IsA("BasePart") and box:GetAttribute(ZONE_ATTRIBUTE) == zone then
			local relative = root.CFrame:ToObjectSpace(box.CFrame)
			local half = box.Size / 2
			-- Corners of the box in root space.
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local corner = relative * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
						minV = if minV then minV:Min(corner) else corner
						maxV = if maxV then maxV:Max(corner) else corner
					end
				end
			end
		end
	end
	if not minV then
		return nil, nil
	end
	return (minV + maxV) / 2, (maxV - minV) / 2
end

return Hitboxes
