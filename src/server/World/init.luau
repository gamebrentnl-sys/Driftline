--[[
	World

	Authored locations that replace the greybox block clusters in the match
	arena (Match/Arena.luau). Each location module exposes:

	  Name      the area name used in Arena's AREAS list
	  Radius    random greybox hills/rocks are not placed within this distance
	  build(structure, detail, origin)
	  probes    validation routes (see Validator.luau)

	`structure` is the arena's persistent model (silhouettes the drop ship
	must see from far away); `detail` is a separate streamed model, so phones
	only load the detail of places near them.

	Art bible and status: docs/WORLD.md.
]]

local Backdrop = require(script.Backdrop)
local BasaltCut = require(script.BasaltCut)
local CinderYard = require(script.CinderYard)
local Copperline = require(script.Copperline)
local FerrousQuay = require(script.FerrousQuay)
local LowLineStation = require(script.LowLineStation)
local Pumpline = require(script.Pumpline)
local GannetPoint = require(script.GannetPoint)
local GaleRow = require(script.GaleRow)
local Glasshouse = require(script.Glasshouse)
local Highstep = require(script.Highstep)
local Observatory = require(script.Observatory)
local RelayRidge = require(script.RelayRidge)
local Saltworks = require(script.Saltworks)
local Tidewall = require(script.Tidewall)

local World = {}

World.Locations = {
	Tidewall = Tidewall,
	Glasshouse = Glasshouse,
	["Old Observatory"] = Observatory,
	["Cinder Yard"] = CinderYard,
	["Ferrous Quay"] = FerrousQuay,
	["Pumpline"] = Pumpline,
	Highstep = Highstep,
	Saltworks = Saltworks,
	["Basalt Cut"] = BasaltCut,
	["Low Line Station"] = LowLineStation,
	["Gannet Point"] = GannetPoint,
	["Relay Ridge"] = RelayRidge,
	Copperline = Copperline,
	["Gale Row"] = GaleRow,
}

World.DetailModelName = "DriftlineWorldDetail"

-- Distant scenery outside the arena (see Backdrop.luau).
World.Backdrop = Backdrop

function World.get(name: string)
	return World.Locations[name]
end

return World
