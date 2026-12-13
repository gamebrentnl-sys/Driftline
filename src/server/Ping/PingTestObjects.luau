--[[
	PingTestObjects

	Studio-only helper so one person can test item pings before the loot
	system's real objects are around: set the Workspace boolean attribute
	DriftlinePingTest = true and a row of tagged test parts appears in front of
	the greybox spawn (items of every rarity, a door, a bin). Set it back to
	false and they go away. Never runs in a live server and never when
	Workspace.DriftlineDisableCheats is true.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PingTestObjects = {}

local FLAG = "DriftlinePingTest"
local FOLDER = "DriftlinePingTestObjects"

local DEFINITIONS = {
	{
		kind = "Item",
		label = "Test patch",
		rarity = 0,
		category = "Heal",
		color = Color3.fromRGB(220, 224, 230),
	},
	{
		kind = "Item",
		label = "Test cell",
		rarity = 1,
		category = "Ammo",
		color = Color3.fromRGB(80, 160, 255),
	},
	{
		kind = "Item",
		label = "Test armor",
		rarity = 2,
		category = "Armor",
		color = Color3.fromRGB(175, 95, 255),
	},
	{
		kind = "Item",
		label = "Test rifle",
		rarity = 3,
		category = "Weapon",
		color = Color3.fromRGB(255, 200, 60),
	},
	{ kind = "DeathBox", label = "Test box", color = Color3.fromRGB(170, 176, 186) },
	{
		kind = "Door",
		label = "Test door",
		color = Color3.fromRGB(120, 140, 160),
		size = Vector3.new(6, 9, 1),
	},
	{ kind = "Bin", label = "Test bin", color = Color3.fromRGB(90, 110, 90), size = Vector3.new(4, 3, 3) },
}

local function enabled(): boolean
	return RunService:IsStudio()
		and Workspace:GetAttribute("DriftlineDisableCheats") ~= true
		and Workspace:GetAttribute(FLAG) == true
end

local function build()
	local existing = Workspace:FindFirstChild(FOLDER)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	folder.Parent = Workspace
	-- North of the greybox spawn (0, 0, 150), clear of the firing range lane.
	local origin = Vector3.new(-22, 0, 118)
	for index, definition in DEFINITIONS do
		local part = Instance.new("Part")
		part.Name = "PingTest_" .. definition.label
		part.Anchored = true
		part.CanCollide = false
		part.Size = definition.size or Vector3.new(1.4, 1.4, 1.4)
		part.Color = definition.color
		part.Material = Enum.Material.SmoothPlastic
		part.Position = origin + Vector3.new((index - 1) * 6, part.Size.Y / 2 + 0.2, 0)
		part:SetAttribute("PingKind", definition.kind)
		part:SetAttribute("PingLabel", definition.label)
		if definition.rarity then
			part:SetAttribute("PingRarity", definition.rarity)
		end
		if definition.category then
			part:SetAttribute("PingCategory", definition.category)
		end
		CollectionService:AddTag(part, "DriftlinePingable")
		part.Parent = folder
	end
end

function PingTestObjects.start()
	if not RunService:IsStudio() then
		return
	end
	local function refresh()
		if enabled() then
			build()
		else
			local existing = Workspace:FindFirstChild(FOLDER)
			if existing then
				existing:Destroy()
			end
		end
	end
	Workspace:GetAttributeChangedSignal(FLAG):Connect(refresh)
	refresh()
end

return PingTestObjects
