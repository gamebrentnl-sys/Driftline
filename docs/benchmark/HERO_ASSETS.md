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
| Import status | FBX in `assets/models/hero/WallHero.fbx`; imported (ASSET_IMPORT step K3) |
| In-engine screenshot | round 3 (2026-12-13, PC): imported as asset 127653784705228, 5 SurfaceAppearances; reads as real panels, but flat in value and wear (wide p50 20 / p95 49, plinth p50 13) |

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

### v4 to do (from the round 3 in-engine read)

More value separation between dark paint and metal, visible edge wear and roughness breakup
(port the Kestrel's convex-edge wear mask), and a lighter plinth.

## 2. KestrelHero: Kestrel AR (Vanta Arms KR-7)

| Gate item | Status |
|---|---|
| Neutral render | [left](hero/kestrel_01_side_left.jpg), [right](hero/kestrel_06_right_side.jpg), [three-quarter](hero/kestrel_02_three_quarter.jpg) |
| First person | [hip view](hero/kestrel_03_first_person.jpg) (Blender camera, not the game framing) |
| Close-ups | [receiver](hero/kestrel_04_closeup_receiver.jpg), [top + sights](hero/kestrel_05_closeup_top_sight.jpg), [handguard](hero/kestrel_07_closeup_handguard.jpg) |
| Wireframe | [left + three-quarter](hero/kestrel_08_wireframe.jpg) |
| UV layout + maps | [sheet](hero/kestrel_uv_and_maps.jpg); one shared atlas for all six baked meshes |
| Triangles | 26,436 in total (spec 09 target 18-28k); largest mesh Gun_Body 18,034 (limit 19,500) |
| Maps | Color (albedo x AO^1.25) + Normal 4096, Roughness + Metalness 2048, embedded |
| Import status | `assets/models/hero/KestrelHero.fbx`; **not imported yet** (step K4) |
| In-engine screenshot | **missing**, after step K4 |

Meshes: Gun_Body, Guard_Body, Mag_Body, Bolt_Metal, Charge_Body, Trigger_Body (baked) plus
Gun_Glow and Guard_Glow (Neon, game colour). The markers keep the v3 values (hands/IK contract),
including LeftHandFwd and LeftHandUp.

### Materials (procedural, values from spec 09 section 7)

Gunmetal (anodised, metal 0.55), Polymer (black, stipple bump), Steel (bare, metal 1), VantaNavy paint
(side plate, handguard panels, cheek riser), VantaGold (selector tip, charging handle tip, chevron,
mag band), Rubber (grip, butt pad), Stencil off-white (`KR-7`, `VANTA ARMS DL-0427`, `5.8 FLX`).
Edge wear comes from a convex-edge mask (Cycles AO in inside mode, 6 mm) broken up by noise: it
reveals bare metal under paint.

### How it is built

`tools/hero/kestrel_hero.py` builds every primary mass from two or three views (side profile
intersected with a section or top profile): upper with chamfered top and a forward step, lower with
lightening pockets and a flared mag well, an octagonal handguard that narrows 8 % toward the muzzle
with angled coil slits, flutes and two top grooves, a three-chamber brake, a skeleton stock and a
curved ribbed magazine. `tools/hero/bake_kestrel.py` merges per group, packs one atlas, bakes on the
PC's GPU and exports.

### Known gaps (honest)

- The VantaNavy handguard panels still show cloudy wear patches on large flat areas; the chip mask
  needs a tighter threshold there.
- Large flat faces (receiver sides, handguard) are still mostly plain: no secondary panel lines or
  machining marks yet, so it reads cleaner and simpler than a reference shooter weapon.
- The rear sight tower is a plain block from the shooter's view.
- Not checked in the game's viewmodel framing or in Roblox lighting yet.
