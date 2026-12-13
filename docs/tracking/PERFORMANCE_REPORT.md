# Performance report

No in-engine measurements yet: this environment can't run Roblox Studio. Numbers below are
budgets and counts from the code, not measured frame times.

| Area | Budget / count | Notes |
|---|---|---|
| Kestrel viewmodel | 14 meshes, largest ~2.5k tris | BulkMoveTo each frame |
| Weapon VFX | ≤ 60 scorch marks, ≤ 30 casings, 1 emitter host | Particle counts scale with preset |
| Coil Station | ~2.5k parts, ~40 lights | Strip lights only every 3rd panel; decor parts hidden on Low |
| Lighting zones | 1 box test per zone every 0.15 s | Cheap |

**To measure (person, in Studio):** View → Performance stats (Ctrl+Shift+F1) and MicroProfiler
(Ctrl+Alt+F6) in the Coil Station and in the arena on High and Low; note FPS and frame ms here.
