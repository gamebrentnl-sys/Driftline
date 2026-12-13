--[[
	Test: a tiny test API. A spec module returns function(t, place).
	  t.test(name, fn)          registers a test
	  t.eq(actual, expected, label?)
	  t.near(actual, expected, tolerance?, label?)
	  t.ok(value, label?)
	  t.fails(fn, label?)        expects fn to throw
]]

local Test = {}

local function fmt(v): string
	if type(v) == "string" then
		return `"{v}"`
	end
	return tostring(v)
end

function Test.new()
	local t = { tests = {} }

	function t.test(name: string, fn: () -> ())
		table.insert(t.tests, { name = name, fn = fn })
	end

	function t.eq(actual, expected, label: string?)
		if actual ~= expected then
			error(`{label or "eq"}: expected {fmt(expected)}, got {fmt(actual)}`, 2)
		end
	end

	function t.near(actual: number, expected: number, tolerance: number?, label: string?)
		local tol = tolerance or 1e-6
		if type(actual) ~= "number" or math.abs(actual - expected) > tol then
			error(`{label or "near"}: expected {expected} ± {tol}, got {fmt(actual)}`, 2)
		end
	end

	function t.ok(value, label: string?)
		if not value then
			error(`{label or "ok"}: expected a truthy value, got {fmt(value)}`, 2)
		end
	end

	function t.fails(fn: () -> (), label: string?)
		if pcall(fn) then
			error(`{label or "fails"}: expected an error, none was thrown`, 2)
		end
	end

	return t
end

return Test
