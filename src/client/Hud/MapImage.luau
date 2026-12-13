--[[
	MapImage

	The minimap's base layer for the terrain map: a picture of the whole square
	(height shading, water, roads, rail, location pads) drawn once per session
	from MapHeight, a few milliseconds per frame (see Shared/Map/MapShading).

	Preferred: an EditableImage 512 x 512 shown in an ImageLabel. Needs the game
	setting Security > "Enable Mesh / Image APIs". Fallback when that is
	unavailable (or HudConfig.Minimap.ForceFrameFallback is true): a 64 x 64 grid
	of Frames coloured the same way.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConfig = require(ReplicatedStorage.Shared.Hud.HudConfig)
local MapShading = require(ReplicatedStorage.Shared.Map.MapShading)

local CONFIG = HudConfig.Minimap

local MapImage = {}
MapImage.__index = MapImage

local IMAGE_SIZE = 512
local FRAME_GRID = 64
local FRAME_BUDGET = 0.004 -- seconds per frame

--[[
	parent: the frame to draw into (its top-left is the map's north-west corner).
	sizePx: the on-screen size of the whole square in pixels.
]]
function MapImage.new(parent: GuiObject, sizePx: number)
	local self = setmetatable({}, MapImage)
	self._parent = parent
	self._sizePx = sizePx
	self._useFrames = CONFIG.ForceFrameFallback == true
	self._job = MapShading.newJob(if self._useFrames then FRAME_GRID else IMAGE_SIZE)
	self.done = false
	self._image = nil :: any
	return self
end

function MapImage:_finishWithImage(): boolean
	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(IMAGE_SIZE, IMAGE_SIZE) })
	end)
	if not ok or not image then
		return false
	end
	local contentApi = (getfenv(0) :: any).Content
	if not contentApi then
		image:Destroy()
		return false
	end
	local written = pcall(function()
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(IMAGE_SIZE, IMAGE_SIZE), self._job.pixels)
		local label = Instance.new("ImageLabel")
		label.Name = "TerrainImage"
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Size = UDim2.fromOffset(self._sizePx, self._sizePx)
		label.ZIndex = 0
		(label :: any).ImageContent = contentApi.fromObject(image)
		label.Parent = self._parent
	end)
	if not written then
		image:Destroy()
		return false
	end
	self._image = image
	return true
end

function MapImage:_finishWithFrames()
	-- A 64 x 64 job gives the colours; draw one Frame per cell.
	local job = self._job
	local n = job.size
	local cellPx = self._sizePx / n
	local holder = Instance.new("Frame")
	holder.Name = "TerrainFrames"
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(self._sizePx, self._sizePx)
	holder.ZIndex = 0
	for row = 0, n - 1 do
		for col = 0, n - 1 do
			local offset = (row * n + col) * 4
			local cell = Instance.new("Frame")
			cell.BorderSizePixel = 0
			cell.BackgroundColor3 = Color3.fromRGB(
				buffer.readu8(job.pixels, offset),
				buffer.readu8(job.pixels, offset + 1),
				buffer.readu8(job.pixels, offset + 2)
			)
			cell.Position = UDim2.fromOffset(math.floor(col * cellPx), math.floor(row * cellPx))
			cell.Size = UDim2.fromOffset(math.ceil(cellPx) + 1, math.ceil(cellPx) + 1)
			cell.ZIndex = 0
			cell.Parent = holder
		end
	end
	holder.Parent = self._parent
end

-- Call every frame until it returns true. Never takes more than a few milliseconds.
function MapImage:step(): boolean
	if self.done then
		return true
	end
	if not self._job:step(FRAME_BUDGET) then
		return false
	end
	if self._useFrames or not self:_finishWithImage() then
		if not self._useFrames then
			-- The image path is unavailable: redo the picture at the coarse size for the frame grid.
			self._useFrames = true
			self._job = MapShading.newJob(FRAME_GRID)
			return false
		end
		self:_finishWithFrames()
	end
	self.done = true
	return true
end

function MapImage:destroy()
	if self._image then
		self._image:Destroy()
		self._image = nil
	end
end

return MapImage
