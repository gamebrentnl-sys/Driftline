# Hero assets: quality gate

The art reset (2026-12-13) allows three hero assets before any kit grows again:
an industrial wall module, a rebuilt Kestrel AR and first-person gloves/hands.
Each one passes this gate before it counts as done:
neutral render, close-up, wireframe, UV layout, texture maps, triangle count,
material breakdown, Roblox import status and an in-engine screenshot.

## 1. WallHero: industrial wall module

| Gate item | Status |
|---|---|
| Neutral render | [corridor](hero/wall_01_corridor.jpg), [front](hero/wall_02_front.jpg) (Cycles, 2 area lights, AgX, no bloom/grade) |
| Close-ups | [vent + pipes](hero/wall_03_closeup_vent_pipes.jpg), [plinth](hero/wall_04_closeup_base.jpg) |
| Wireframe | [front + three-quarter](hero/wall_05_wireframe.jpg) |
| UV layout + maps | [sheet](hero/wall_uv_and_maps.jpg) |
| Triangles | 3,693 (PaintWhite 481, PaintDark 608, PaintAccent 154, Metal 2,328, Rubber 98, Glow 24) |
| Maps | 2048 Color (albedo × AO^1.4) + Normal + Roughness per material, Metalness 64 px constant; embedded in the FBX |
| Import status | FBX in `assets/models/hero/WallHero.fbx`; **not imported in Studio yet** (ASSET_IMPORT step K3) |
| In-engine screenshot | **missing**, comes after step K3 |

Size: 8 studs wide (tiles at pitch 8), 14 studs tall, 1.4 deep. Left pilaster belongs to the module.

### Materials

| Mesh | Look | Source |
|---|---|---|
| PaintWhite_Baked | light grey paint, rough 0.40-0.62 | Poly Haven `blue_metal_plate` (CC0) luminance and roughness, re-coloured |
| PaintDark_Baked | blue-grey dark paint, rough 0.36-0.56 | same scan |
| PaintAccent_Baked | signal orange (pilaster collar only) | same scan |
| Metal_Baked | brushed steel, rough 0.26-0.40, metal 1 | procedural (stretched noise) |
| Rubber_Baked | kick strip, rough 0.84-0.95 | Poly Haven `rubber_tiles` (CC0) |
| White_Glow | header light slot + status lamp | Neon in game (KitLibrary GlowColors.White) |

Edge wear comes from Cycles pointiness (only the outer bevels lighten). Back faces against the wall
and bottoms on the floor are deleted before UV packing, so the atlas holds only visible surfaces.

### How it is built

Hand-placed profiles in `tools/hero/wall_hero.py` (prisms with chamfers, two booleans, Bevel with
hardened normals + Weighted Normal), joined per material. `tools/hero/bake_hero.py` makes a Tile UV
(box projection at real scale) for the scan look and an Atlas UV for the bake, then bakes on the
art PC's GPU. `tools/hero/export_hero.py` writes the FBX and gate images. The scripts run inside the
PC's Blender through Blender MCP: `python tools/hero/send.py` prints the payload.

### Known gaps (honest)

- The painted panels still show faint vertical streaks from the scan; they read as wear at a
  distance but repeat if you look along a long wall.
- Normal maps carry only the scan micro-detail; all larger detail is real geometry.
- No decals yet (stencils, warning stripes, grime); that is the next layer once the base passes in Studio.
- Not seen in the Roblox renderer yet, so tint, roughness and the Glow colour are unverified there.
