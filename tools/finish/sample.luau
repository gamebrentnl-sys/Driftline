-- Export an offline camera study using the simulated client transforms.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local r = require("@lune/roblox")
return function(vm, library, path)
	local function point(p)
		return { p.X, p.Y, p.Z }
	end
	local record = {
		scale = vm._scale,
		root = { (vm._rootCFrame * r.CFrame.new(vm:_map(r.Vector3.zero))):GetComponents() },
		parts = {},
	}
	for i, part in vm._built.parts do
		local name = part.Name
		local cf = vm._cframes[i]
		if
			name == "Yard_Left"
			or name == "Yard_Right"
			or name == "Yard_SleeveLeft"
			or name == "Yard_SleeveRight"
		then
			local mesh = library[name:sub(6)].mesh
			local v = {}
			for j, p in mesh.rest do
				v[j] = point(cf * ((mesh.posed[j] or p) * vm._scale))
			end
			record[name] = v
		elseif vm._built.sleeves[i] or name:find("Hand_") then
			local offset = vm._built.offsets[i]
			record.parts[name] = { cf:GetComponents() }
			record.parts[name .. "_bind"] = { offset:GetComponents() }
		end
	end
	fs.writeFile(path, serde.encode("json", record))
end
