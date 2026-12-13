# Luau smoke tests (outside Studio)

Runs code-built content (the Coil Station interior) on a small mock of the
Roblox API, so builder errors show up before anyone opens Studio. It is not
the engine: physics, rendering, replication and TweenService do nothing. It
catches runtime errors (nil members, bad arguments, negative part sizes) and
reports part and light counts.

Build the runner once (needs Rust; compiles Luau from source via `mlua`):

    cargo build --release --manifest-path tools/luau-smoke/runner/Cargo.toml

Run from the repo root:

    tools/luau-smoke/runner/target/release/luaurun tools/luau-smoke/smoke_interior.luau

`dump_interior.luau` prints every part and light; `tools/blender/render_interior.py`
turns that into Cycles review renders (see docs/GRAPHICS.md).

Files: `roblox_mock.luau` (Vector3, CFrame, Color3, Enum, Instance tree, services,
require of `src/` modules the way Rojo maps them), `smoke_interior.luau`,
`dump_interior.luau`.
