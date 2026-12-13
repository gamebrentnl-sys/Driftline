-- Every ModuleScript in the game loads without a runtime error at require time.
-- Catches top-level typos, bad require paths, require cycles and modules that
-- crash on load. Scripts and LocalScripts are not run (they start game loops);
-- luau-lsp checks their syntax and requires instead.
local luau = require("@lune/luau")

local ROOTS = {
	"ReplicatedStorage.Shared",
	"ServerScriptService.Server",
	"StarterPlayer.StarterPlayerScripts.Client",
}

return function(t, place)
	for _, root in ROOTS do
		t.test(`all modules under {root} load`, function()
			local failures = {}
			local count = 0
			for _, instance in place.find(root):GetDescendants() do
				if instance:IsA("ModuleScript") then
					count += 1
					local ok, err = pcall(place.require, instance)
					if not ok then
						table.insert(
							failures,
							`{instance:GetFullName()}: {string.split(tostring(err), "\n")[1]}`
						)
					end
				end
			end
			t.ok(count > 0, `{root} has modules`)
			t.ok(
				#failures == 0,
				`{#failures} of {count} failed to load:\n          ` .. table.concat(failures, "\n          ")
			)
		end)
	end

	t.test("every Script and LocalScript compiles", function()
		local failures = {}
		for _, instance in place.game:GetDescendants() do
			if instance:IsA("LuaSourceContainer") and not instance:IsA("ModuleScript") then
				local ok, err = pcall(luau.compile, instance.Source)
				if not ok then
					table.insert(failures, `{instance:GetFullName()}: {err}`)
				end
			end
		end
		t.ok(#failures == 0, table.concat(failures, "\n"))
	end)
end
