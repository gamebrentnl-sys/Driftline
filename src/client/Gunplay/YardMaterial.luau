local assets = game:GetService("AssetService")
local Material = {}
function Material.decode(data, index, key)
	local encoding = game:GetService("EncodingService")
	local chunks = table.create(index[key])
	for i = 1, index[key] do
		chunks[i] = require(data:WaitForChild(key .. "_" .. i, 10))
	end
	local bytes = encoding:Base64Decode(buffer.fromstring(table.concat(chunks)))
	return encoding:DecompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd)
end

function Material.create(data, index)
	local images, maps = {}, {}
	local ok, template = pcall(function()
		local size = Vector2.new(1024, 1024)
		for _, key in { "Color", "Metalness", "Roughness", "Normal" } do
			local pixels = Material.decode(data, index, key)
			assert(buffer.len(pixels) == 4194304, "bad map size")
			local image = assert(assets:CreateEditableImage({ Size = size }), "texture allocation")
			table.insert(images, image)
			image:WritePixelsBuffer(Vector2.zero, size, pixels)
			maps[key .. "Map"] = Content.fromObject(image)
			task.wait()
		end
		return assert(assets:CreateSurfaceAppearanceAsync(maps), "surface allocation")
	end)
	if not ok then
		for _, image in images do
			image:Destroy()
		end
		error(template)
	end
	return { template = template, images = images }
end
return Material
