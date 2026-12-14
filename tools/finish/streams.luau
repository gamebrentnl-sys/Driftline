-- Export the actual strings embedded in a review place, for check.py.
local fs = require("@lune/fs")
local args = require("@lune/process").args
local place = require("../../tests/lib/Env").loadPlace(args[1])
local folder = place.find("StarterPlayer.StarterPlayerScripts.Client.Gunplay." .. (args[3] or "FinishData"))
for name, count in place.require(folder.Index) do
	local chunks = {}
	for i = 1, count do
		chunks[i] = place.require(folder:FindFirstChild(name .. "_" .. i))
	end
	fs.writeFile(args[2] .. "/" .. name .. ".b64", table.concat(chunks))
end
