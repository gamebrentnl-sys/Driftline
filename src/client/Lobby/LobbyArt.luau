-- One decoded image per destination. A color ramp stays visible on low memory clients.
local Art = {}
local cache = {}
function Art.ramp(parent, first, last, angle)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(first, last)
	g.Rotation = angle
	g.Parent = parent
	return g
end
local function getImage(yard)
	local key = if yard then "YardSky" else "CoastSky"
	if cache[key] == nil then
		local ok, result = pcall(function()
			local encoding = game:GetService("EncodingService")
			local raw = encoding:Base64Decode(buffer.fromstring(require(script.Parent[key])))
			local pixels = encoding:DecompressBuffer(raw, Enum.CompressionAlgorithm.Zstd)
			local size = Vector2.new(1024, 512)
			local image = assert(
				game:GetService("AssetService"):CreateEditableImage({ Size = size }),
				"panorama allocation"
			)
			image:WritePixelsBuffer(Vector2.zero, size, pixels)
			return image
		end)
		cache[key] = if ok then result else false
		if not ok then
			warn("Lobby panorama unavailable: " .. tostring(result))
		end
	end
	return cache[key]
end
function Art.paint(parent, yard, z)
	local label = Instance.new("ImageLabel")
	label.Name = "Destination"
	label.BorderSizePixel = 0
	label.BackgroundColor3 = Color3.new(1, 1, 1)
	label.Size = UDim2.fromScale(1, 1)
	label.ScaleType = Enum.ScaleType.Crop
	label.ZIndex = z
	local image = getImage(yard)
	if image then
		label.ImageContent = Content.fromObject(image)
	else
		local g = Art.ramp(label, Color3.fromRGB(17, 30, 57), Color3.fromRGB(40, 53, 80), 90)
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(15, 28, 54)),
			ColorSequenceKeypoint.new(
				0.55,
				if yard then Color3.fromRGB(45, 161, 158) else Color3.fromRGB(246, 151, 108)
			),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(31, 43, 69)),
		})
	end
	label.Parent = parent
	return label
end
function Art.shade(parent, z)
	local f = Instance.new("Frame")
	f.Name = "Contrast"
	f.BorderSizePixel = 0
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(7, 15, 32)
	f.ZIndex = z
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.01),
		NumberSequenceKeypoint.new(0.52, 0.16),
		NumberSequenceKeypoint.new(1, 0.74),
	})
	g.Parent = f
	f.Parent = parent
end
return Art
