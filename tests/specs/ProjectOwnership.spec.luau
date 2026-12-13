-- Rojo owns every script container of the game. A tool script that leaks into
-- the place (the lock review viewer did: it locked the camera and left the
-- player stuck in the dropship) must be removed by the next Rojo sync, so the
-- script services may not ignore unknown instances.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local KEY = "$ignoreUnknownInstances"

return function(t, place)
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local tree = project.tree

	t.test("Rojo removes stray scripts from ServerScriptService", function()
		t.ok(tree.ServerScriptService[KEY] == false, `{KEY} is false`)
	end)

	t.test("Rojo removes stray scripts from StarterPlayerScripts", function()
		t.ok(tree.StarterPlayer.StarterPlayerScripts[KEY] == false, `{KEY} is false`)
	end)

	t.test("the game place holds only its own script roots", function()
		local server = place.find("ServerScriptService"):GetChildren()
		t.ok(#server == 1 and server[1].Name == "Server", "only Server")
		local client = place.find("StarterPlayer.StarterPlayerScripts"):GetChildren()
		t.ok(#client == 1 and client[1].Name == "Client", "only Client")
	end)

	t.test("review tool scripts refuse to run inside the full game", function()
		local view = fs.readFile("tools/lock/review/view.client.luau")
		local viewGuard = 'script.Parent:FindFirstChild("Client")'
		t.ok(string.find(view, viewGuard, 1, true) ~= nil, "viewer guard")
		local start = fs.readFile("tools/lock/review/start.server.luau")
		local startGuard = 'script.Parent:FindFirstChild("Server")'
		t.ok(string.find(start, startGuard, 1, true) ~= nil, "server guard")
	end)
end
