# Driftline tests

Automated checks that run in CI on every pull request and on main. Nothing in
this folder ships in the game: `default.project.json` only maps `src/`.

## What runs

| Check | Command | Fails the build on |
|---|---|---|
| Unit tests (Lune) | `lune run tests/run Driftline.rbxl` | any failing test |
| Static analysis (luau-lsp) | `bash tests/static/analyze.sh globalTypes.d.luau` | syntax errors, unknown require paths, unknown globals |
| Format / lint / build | StyLua, Selene, Rojo (existing CI job) | as before |
| Interior smoke test (Roblox mock, graphics thread) | `tools/luau-smoke/runner/target/release/luaurun tools/luau-smoke/smoke_interior.luau` | the Coil Station builder erroring or a door leaf colliding |

The unit tests load the **real place built by Rojo**, so every module sits at
the same instance path as in Studio and `require(script.Parent.X)` resolves the
same way. Lune instances hold data only (no physics, rendering or events), so
these tests cover pure logic and config data. Feel, visuals and networking are
covered by the Studio checklist in `docs/qa/STUDIO_TEST_CHECKLIST.md`.

## Run locally (PowerShell or bash, from the repo root)

```
rokit install
rojo build default.project.json --output Driftline.rbxl
lune run tests/run Driftline.rbxl
```

Only run tests whose name contains a word: `lune run tests/run Driftline.rbxl Ring`.

## Adding a test

Create `tests/specs/<Name>.spec.luau`:

```lua
return function(t, place)
	local MyModule = place.require(place.find("ReplicatedStorage.Shared.MyModule"))
	t.test("does the thing", function()
		t.eq(MyModule.add(1, 2), 3)
	end)
end
```

Helpers: `t.eq`, `t.near`, `t.ok`, `t.fails`. Use `require("../lib/FakeRandom")`
for a seeded `Random`. Engine methods Lune lacks are stubbed in `lib/Env.luau`.
