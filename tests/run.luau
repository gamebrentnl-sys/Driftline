--[[
	Driftline test runner (Lune).

	  rojo build default.project.json --output Driftline.rbxl
	  lune run tests/run Driftline.rbxl [filter]

	Runs every tests/specs/*.spec.luau against the built place and exits with
	code 1 if any test fails. Test code never ships: the tests folder is not in
	default.project.json.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Env = require("./lib/Env")
local Test = require("./lib/Test")

local placePath = process.args[1] or "Driftline.rbxl"
local filter = process.args[2]

if not fs.isFile(placePath) then
	print(`Place file not found: {placePath}. Build it first with Rojo.`)
	process.exit(2)
end

local specDir = "tests/specs"
local names = {}
for _, name in fs.readDir(specDir) do
	if string.match(name, "%.spec%.luau$") then
		table.insert(names, name)
	end
end
table.sort(names)

local passed, failed = 0, 0
local failures = {}

for _, fileName in names do
	local specName = string.gsub(fileName, "%.luau$", "")
	local spec = require(`./specs/{specName}`)
	-- Every spec gets a freshly loaded place, so module state never leaks between specs.
	local place = Env.loadPlace(placePath)
	local t = Test.new()
	local ok, err = pcall(spec, t, place)
	if not ok then
		failed += 1
		table.insert(failures, `{specName}: setup failed: {err}`)
		print(`  FAIL  {specName} (setup): {err}`)
		continue
	end
	print(`{specName}`)
	for _, case in t.tests do
		local full = `{specName} > {case.name}`
		if filter and not string.find(full, filter, 1, true) then
			continue
		end
		local caseOk, caseErr = pcall(case.fn)
		if caseOk then
			passed += 1
			print(`  pass  {case.name}`)
		else
			failed += 1
			table.insert(failures, `{full}: {caseErr}`)
			print(`  FAIL  {case.name}\n        {caseErr}`)
		end
	end
end

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	print("\nFailures:")
	for _, line in failures do
		print(`  - {line}`)
	end
	process.exit(1)
end
