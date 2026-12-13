--[[
	Traversal (server): ziplines and storm-watch balloons.
	docs/specs/map/p0b-traversal.md, docs/TRAVERSAL.md.

	The long map lines and balloons are built by Arena (after the terrain and
	locations, see Match/Arena.luau). This script starts the service and
	builds the Studio test rig in the map slice, then registers anchor pairs
	that exist outside the arena.
]]

local RunService = game:GetService("RunService")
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

-- Studio test commands without a keyboard. The command bar has its own module cache, so a
-- require() of TestRig there sees no cables; set this Workspace attribute instead:
--   workspace:SetAttribute("DriftlineTraversalTest", "tower")
-- Commands: see TestRig.command (tower, line, <cable id>, balloon U6, grab, jump, crouch,
-- detach, list). Add "#2", "#3"... to send the same command again.
if RunService:IsStudio() then
	Workspace:GetAttributeChangedSignal("DriftlineTraversalTest"):Connect(function()
		local value = Workspace:GetAttribute("DriftlineTraversalTest")
		if type(value) ~= "string" or value == "" then
			return
		end
		local command = string.split(value, "#")[1]
		print("[Traversal] test command:", command)
		if command == "list" then
			TestRig.list()
		else
			TestRig.command(command)
		end
	end)
end
