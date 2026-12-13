--[[
	Range settings entry point: starts RangeService (leader, shared settings,
	remotes, console prompt). The range itself is built by Main.server through
	FiringRange.
]]

local RangeService = require(script.Parent.Range.RangeService)

RangeService.start()
