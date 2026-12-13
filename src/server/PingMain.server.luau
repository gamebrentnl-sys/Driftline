--[[
	Ping server entry point. See Ping/PingService.luau and docs/PING.md.
]]

local PingService = require(script.Parent.Ping.PingService)
local PingTestObjects = require(script.Parent.Ping.PingTestObjects)

PingService.start()
PingTestObjects.start()
