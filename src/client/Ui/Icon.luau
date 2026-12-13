--[[
	Icon

	Draws an icon from the HUD atlas (src/shared/Ui/IconAtlas.luau). While the
	atlas has not been uploaded (AtlasId is empty) it falls back to the Frame
	line art in Hud/Icons.luau, so nothing waits on the upload.

	  local icon = Icon.new(parent, "ammo_light", 20, UiTheme.Color.Ammo.Light)
	  Icon.setColor(icon, color, transparency)

	Unknown ids use "ability_unknown". Icons are white glyphs tinted with ImageColor3.
]]

local IconAtlas = require(game:GetService("ReplicatedStorage").Shared.Ui.IconAtlas)
local Icons = require(script.Parent.Parent.Hud.Icons)

local Icon = {}

Icon.UnknownId = "ability_unknown"

function Icon.hasAtlas(): boolean
	return IconAtlas.AtlasId ~= ""
end

local WEAPON_ICONS =
	{ Kestrel = "weapon_kestrel_ar", Wisp = "weapon_wisp_smg", Breaker = "weapon_breaker_sg" }

-- Atlas icon for a weapon id (Kestrel, Wisp, Breaker); unknown ids get the neutral weapon glyph.
function Icon.weapon(weaponId: string?): string
	return WEAPON_ICONS[weaponId or ""] or "weapon_unknown"
end

-- Resolves an id to one that exists in the atlas.
function Icon.resolve(id: string?): string
	if id ~= nil and IconAtlas.Cells[id] ~= nil then
		return id
	end
	return Icon.UnknownId
end

-- Pixel rectangle of an icon's cell inside the atlas (Vector2 offset, Vector2 size).
function Icon.cellRect(id: string): (Vector2, Vector2)
	local index = IconAtlas.Cells[Icon.resolve(id)]
	local size = IconAtlas.CellSize
	local column = index % IconAtlas.Columns
	local row = index // IconAtlas.Columns
	return Vector2.new(column * size, row * size), Vector2.new(size, size)
end

-- Ability ids that Hud/Icons already draws as line art keep doing so until the atlas exists.
-- `lineArt` names a Hud/Icons drawing to use while there is no atlas and `id` has none.
function Icon.new(parent: Instance?, id: string?, size: number, color: Color3?, lineArt: string?): GuiObject
	local resolved = Icon.resolve(id)
	local tint = color or Color3.new(1, 1, 1)
	if Icon.hasAtlas() then
		local offset, cell = Icon.cellRect(resolved)
		local image = Instance.new("ImageLabel")
		image.Name = "Icon"
		image.BackgroundTransparency = 1
		image.BorderSizePixel = 0
		image.Size = UDim2.fromOffset(size, size)
		image.Image = IconAtlas.AtlasId
		image.ImageRectOffset = offset
		image.ImageRectSize = cell
		image.ImageColor3 = tint
		image.ResampleMode = Enum.ResamplerMode.Default
		image.Parent = parent
		return image
	end
	local fallbackId = if id ~= nil and Icons.has(id)
		then id
		elseif lineArt ~= nil and Icons.has(lineArt) then lineArt
		else nil
	local holder = Icons.draw(parent :: any, fallbackId, size, tint)
	return holder
end

function Icon.setColor(icon: GuiObject, color: Color3, transparency: number?)
	if icon:IsA("ImageLabel") then
		icon.ImageColor3 = color
		if transparency then
			icon.ImageTransparency = transparency
		end
	else
		Icons.setColor(icon :: Frame, color, transparency)
	end
end

function Icon.setTransparency(icon: GuiObject, transparency: number)
	if icon:IsA("ImageLabel") then
		icon.ImageTransparency = transparency
	else
		for _, child in icon:GetChildren() do
			if child:IsA("Frame") then
				child.BackgroundTransparency = transparency
			end
		end
	end
end

return Icon
