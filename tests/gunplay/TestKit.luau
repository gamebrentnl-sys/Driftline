--[[
	Tiny test helper for headless Luau runs of pure gunplay modules.
	Run with any Luau runner that provides require_file(path), from the repo root:
	  luaurunner tests/gunplay/run.luau
]]
local TestKit = { passed = 0, failed = 0, failures = {} }

function TestKit.test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		TestKit.passed += 1
	else
		TestKit.failed += 1
		table.insert(TestKit.failures, name .. ": " .. tostring(err))
	end
end

function TestKit.eq(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(string.format("%s expected %s, got %s", label or "", tostring(expected), tostring(actual)), 2)
	end
end

function TestKit.near(actual: number, expected: number, eps: number, label: string?)
	if math.abs(actual - expected) > eps then
		error(string.format("%s expected ~%s, got %s", label or "", tostring(expected), tostring(actual)), 2)
	end
end

function TestKit.truthy(value: any, label: string?)
	if not value then
		error((label or "value") .. " expected truthy", 2)
	end
end

function TestKit.report(): boolean
	print(string.format("%d passed, %d failed", TestKit.passed, TestKit.failed))
	for _, failure in TestKit.failures do
		print("  FAIL " .. failure)
	end
	return TestKit.failed == 0
end

return TestKit
