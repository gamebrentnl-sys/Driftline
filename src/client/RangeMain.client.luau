--[[
	Client entry for the Proving Yard (docs/specs/firing-range.md). FR-B starts
	the dummy bars; the range console, stats strip and targets join it in the
	later tasks.
]]

local DummyBars = require(script.Parent.Range.DummyBars)

DummyBars.start()
