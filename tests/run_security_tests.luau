--[[
	Runs the server security self-test (src/server/Security/SelfTest.luau)
	outside Studio with Lune (https://lune-org.github.io/docs), so CI or a
	developer can check the pure logic without opening Roblox.

	  lune run tests/run_security_tests.luau

	It loads the modules from disk and swaps `require(script.Parent.X)` for a
	loader, and gives them Roblox's Vector3/CFrame from @lune/roblox.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local DIR = "src/server/Security/"
local loaded = {}

local function load(name: string): any
	if loaded[name] ~= nil then
		return loaded[name]
	end
	local source = fs.readFile(DIR .. name .. ".luau")
	source = string.gsub(source, "require%(script%.Parent%.(%w+)%)", 'loadModule("%1")')
	local env = setmetatable({
		loadModule = load,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		typeof = roblox.typeof or typeof,
		os = os,
	}, { __index = getfenv() })
	local chunk = luau.load(source, { debugName = name, environment = env })
	local result = chunk()
	loaded[name] = result
	return result
end

local _, failed = load("SelfTest").run()
process.exit(if failed > 0 then 1 else 0)
