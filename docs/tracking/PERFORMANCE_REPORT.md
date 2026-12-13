# Performance report

**No in-engine measurements yet.** This environment can't run Roblox Studio, so there are no
frame times, memory numbers or MicroProfiler captures here. Everything below is a budget or a
count taken from the code (the Coil Station numbers come from the Luau smoke test in
`tools/luau-smoke/`, which builds the interior on a mock of the Roblox API and counts what it made).
Nothing on this page should be read as "runs at X fps".

## Budgets per graphics preset

| Preset | Shadow-casting local lights (nearest to camera) | Effect particles | Casings / scorch marks | Decor parts | Clouds |
|---|---|---|---|---|---|
| Low | 0 | ×0.4 | 12 / 24 | hidden | off |
| Medium | 6 | ×0.7 | 21 / 42 | shown | on |
| High | 14 | ×1.0 | 30 / 60 | shown | on |
| Ultra | 24 | ×1.3 | 39 / 78 | shown | on |
| Cinematic | 40 | ×1.5 | 45 / 90 | shown | on |

- **Shadow budget** (PR 39, `src/client/Rendering/ShadowBudget.luau`): only lights that were built
  with shadows are managed; every 0.5 s the nearest N keep shadows, the rest lose them on this
  client only. Brightness and range never change. Trade-off to know: on Low, local lights cast no
  shadows at all, so a player's shadow from an interior lamp isn't visible there (sun shadows
  are Roblox's own and are not touched).
- Shield break bursts and hit sparks on players always show at full count on every preset,
  because they are gameplay information.
- Roblox itself lowers shadow distance, draw distance and lighting detail with the player's
  graphics level; we don't override that.

## Counts

| Area | Count | Notes |
|---|---|---|
| Coil Station (smoke test) | 1,936 parts: 385 collide, 564 decor (hidden on Low), 194 neon | Detail parts have CanCollide/CanQuery/CastShadow off |
| Coil Station lights | 62 lights, 32 built with shadows | Shadow budget then caps how many are live at once |
| Coil Station with Blender props imported | Reactor mesh 9.0k tris baked + 3.7k tris glow/glass; crate 0.8k; console 0.3k | Part visuals removed, Part collision kept invisible |
| Kestrel viewmodel | 14 meshes, ~15.6k tris | BulkMoveTo each frame |
| Weapon VFX | 1 emitter host, scorch marks and casings capped per preset (above) | |
| Ability deployables (PR 39) | Gate 12 parts, Breakwall ~12–14, Sonar Dart / Anchor Post 8 | 1 shadowless PointLight each (gate: 2) |
| Lighting zones | 1 box test per zone every 0.15 s | 3 zones in the Coil Station |
| Audio (sound thread, PR 34) | 56 pooled voices created once, ≤ 6 occlusion rays per frame, remote footsteps 20 Hz for the nearest 24 | Reported by the sound thread |

## Known risks (unmeasured)

- The Coil Station is ~1.9k Parts. That's fine for one POI; a full map built the same way would
  need instancing via meshes (PropLibrary is the first step) or StreamingEnabled tuning.
- Neon parts with bloom on Ultra/Cinematic may look heavy in the Coil Station; bloom scales
  per preset, not per area.
- `ShadowBudget.start()` scans Workspace once at startup; on a large map that's a one-time
  hitch of unknown size.

## To measure (person, in Studio)

1. **View → Performance stats** (Ctrl+Shift+F1) and the **MicroProfiler** (Ctrl+Alt+F6).
2. Stand in the Coil Station hall, then in the corridor, then outside, on High and on Low
   (`[` cycles presets). Note FPS, frame ms and "Render" ms for each spot here.
3. Fire a full Kestrel magazine at a wall on Ultra and note the worst frame.
