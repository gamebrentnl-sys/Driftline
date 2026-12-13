--[[
	Map (server)
	Builds the first map slice (terrain, points of interest, cover) far from
	the movement course. Takes a few seconds after pressing Play; the teal
	"TO MAP SLICE" pad behind the spawn appears when it's ready.
]]

local MapSlice = require(script.Parent.MapSlice)

local started = os.clock()
MapSlice.build()
print(string.format("[Map] Map slice built in %.1f s", os.clock() - started))
