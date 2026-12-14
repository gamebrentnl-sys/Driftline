-- Sample the live finger solver, separate from the camera, for an offline art check.
local args = require("@lune/process").args
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local place = require("../../tests/lib/Env").loadPlace(args[1])
local base = "StarterPlayer.StarterPlayerScripts.Client.Gunplay."
local motion = place.require(place.find(base .. "GloveMotion"))
local art = place.find(base .. "YardArt")
local chunks = {}
for i = 1, 8 do
	local chunk = art:FindFirstChild("Left" .. i)
	if not chunk then
		break
	end
	chunks[i] = place.require(chunk)
end
local data = serde.decode("json", table.concat(chunks))
local glove = motion.new(data, true)
local positions = {}
for i, row in data.v do
	positions[i] = { row[1], row[2], row[3] }
end
local function write(i, p)
	positions[i] = { p.X, p.Y, p.Z }
end
local frames = {}
for frame = 0, 72 do
	local info = { pose = "Handguard", draw = 1, gesture = frame / 48, reach = 0, pull = 0, weight = 0 }
	motion.step(glove, 1 / 60, info, write)
	if frame % 3 == 0 then
		table.insert(frames, table.clone(positions))
	end
end
fs.writeFile(
	args[2],
	serde.encode("json", { frames = frames, uv = data.uv, faces = data.f, vertices = data.v })
)
print(#frames, "sampled poses")
