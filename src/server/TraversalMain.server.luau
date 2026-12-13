--[[
	Traversal (server): ziplines and storm-watch balloons.
	docs/specs/map/p0b-traversal.md, docs/TRAVERSAL.md.

	The long map lines and balloons are built by Arena (after the terrain and
	locations, see Match/Arena.luau). This script starts the service and
	builds the Studio test rig in the map slice, then registers anchor pairs
	that exist outside the arena.
]]

local Workspace = game:GetService("Workspace")

local TraversalService = require(script.Parent.Traversal.TraversalService)
local TestRig = require(script.Parent.Traversal.TestRig)

TraversalService.start()

-- The map slice builds in its own script; wait for it (it takes a few seconds).
task.spawn(function()
	local slice = Workspace:WaitForChild("DriftlineMapSlice", 120)
	if slice then
		TestRig.build()
	end
	TraversalService.scanAnchors()
	TraversalService.report()
end)
