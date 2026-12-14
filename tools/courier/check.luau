-- Validate actual client calls with a mesh sink and export neutral transforms for the render.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local r = require("@lune/roblox")
local args = require("@lune/process").args
local place = require("../../tests/lib/Env").loadPlace(args[1])
local function module(name)
	return place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Frontend." .. name))
end
local courier = module("Courier")
local data = serde.decode("json", fs.readFile(args[2]))
fs.writeFile(args[2] .. ".b64", module("CourierData"))
local frames = courier.frames(r.CFrame.identity, {}, {})
local export = {}
for key, frame in frames do
	export[key] = { frame:GetComponents() }
	local batch = data[key]
	local verts, colors, faces = {}, {}, 0
	local sink = {}
	function sink:AddVertex(p)
		table.insert(verts, p)
		return #verts
	end
	function sink:AddTriangle(a, b, c)
		assert(
			verts[a] and verts[b] and verts[c] and batch.c[a] == batch.c[b] and batch.c[b] == batch.c[c],
			"invalid triangle"
		)
		faces += 1
		return faces
	end
	function sink:AddColor(color, alpha)
		assert(alpha == 1, "unexpected alpha")
		table.insert(colors, color)
		return #colors
	end
	function sink:SetFaceColors(face, ids)
		assert(face == faces and colors[ids[1]] and ids[1] == ids[2] and ids[2] == ids[3], "invalid tint")
	end
	local center = courier.compose(sink, batch, function() end)
	for i, p in verts do
		assert((p + center - r.Vector3.new(table.unpack(batch.v[i]))).Magnitude < 0.00001, "offset drift")
	end
	assert(faces == #batch.f / 3 and faces < 20000 and #verts < 60000, "mesh limits")
	print(key, #verts, faces, #colors)
end
fs.writeFile(args[2] .. ".pose", serde.encode("json", export))
