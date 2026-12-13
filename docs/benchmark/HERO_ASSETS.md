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

### v4 (this PR, from the round 3 in-engine read)

Convex-edge wear mask (Cycles AO inside mode, 6 cm) broken up by noise reveals bare steel on panel
edges, a height grime gradient darkens the lower third, chips drop roughness to 0.3, metal parts are
metallic 0.8, and the plinth is now light paint instead of dark. Renders above are v4. Needs a
re-import (step K3) and a new in-engine read.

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
| Import status | v1 imported in round 4 as asset 138802070489030 (step K4, old gun kept as Kestrel_W1); **v2 (this file) not imported yet** |
| In-engine screenshot | round 4 (v1, PC): hip coverage 14.6 %, muzzle 58/56, support hand 62/67, ADS aligned, no warnings; reads as a hand-built rifle but almost black (benchmark weapon p50 4.7, calibration p50 12.5). v2 raises base colours, see below |

Meshes: Gun_Body, Guard_Body, Mag_Body, Bolt_Metal, Charge_Body, Trigger_Body (baked) plus
Gun_Glow and Guard_Glow (Neon, game colour). The markers keep the v3 values (hands/IK contract),
including LeftHandFwd and LeftHandUp.

### Materials (procedural, values from spec 09 section 7)

Gunmetal (anodised, sRGB 96/100/106, metal 0.35), Polymer (black, stipple bump), Steel (bare, metal 1), VantaNavy paint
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

### v2 (this PR, from the round 4 in-engine read)

- Brighter base colours: Gunmetal 96/100/106 (was much darker), Polymer 46/47/50, Steel 160/162/166,
  Navy 44/58/88, Gold 200/154/56; anodised parts less metallic so they do not go black without a
  bright environment; navy wear lowered to 0.3.
- Exporter fixes: `apply_scale_options="FBX_SCALE_ALL"` (v1 arrived 100x too large) and
  `mesh_smooth_type="OFF"`; `markers()` deletes stale markers first so names never get `.001`.
- Seen in round 4 but not an asset problem: during Inspect the left hand floats above the
  handguard (clip/IK side, hands thread).

### Known gaps (honest)

- The VantaNavy handguard panels still show cloudy wear patches on large flat areas; the chip mask
  needs a tighter threshold there.
- Large flat faces (receiver sides, handguard) are still mostly plain: no secondary panel lines or
  machining marks yet, so it reads cleaner and simpler than a reference shooter weapon.
- The rear sight tower is a plain block from the shooter's view.
- Not checked in the game's viewmodel framing or in Roblox lighting yet.

## 3. GloveHero: Kestrel first-person gloves

| Gate item | Status |
|---|---|
| Neutral render | [three-quarter](hero/glove_03_three_quarter.jpg), [underside](hero/glove_07_under.jpg) |
| First person | [hip at 70 degrees](hero/glove_04_hip70.jpg) (Blender camera at the proposed HipOffset, not the game) |
| Close-ups | [right hand on the grip](hero/glove_01_grip_close.jpg), [left hand under the guard](hero/glove_02_support_close.jpg), [bracer](hero/glove_08_bracer.jpg) |
| Hand poses | [all 9 poses](hero/glove_06_poses.jpg) (HandPoses unchanged) |
| Wireframe | [right hand + full arms, FBX bind pose](hero/glove_05_wireframe.jpg) |
| UV layout + maps | [sheet](hero/glove_uv_and_maps.jpg); one shared 2048 set, gloves weighted 2.1x in the atlas |
| Triangles | 20,014 total: Glove 11,141, Armor 5,308, Sleeve 2,873 (+ piping), Energy 60. Over the old 16k arms budget because of the new pads; every mesh is under Roblox's 20k |
| Maps | Color, Normal, Roughness, Metalness at 2048 (v3 had 1024), embedded |
| Import status | `assets/models/hero/GloveHero.fbx`; **not imported yet** (step K5) |
| In-engine screenshot | **missing**, after step K5 |

Rig, 39 bones, markers and hand poses are the v3 ones, so `SkinnedArms`, `HandPoses` and the Kestrel
clips run on it unchanged. The left palm in the rest pose now sits exactly on the hero Kestrel's
`Marker_LeftHand` (the hero handguard is 5 cm lower than the old gun's; v3 put the fingers inside it).

### What changed from v3

`tools/hero/glove_hero.py` reuses the v3 builder (`tools/blender/build_kestrel_arms_v3.py`) and adds:
- a moulded knuckle plate per hand: a thin base that follows the glove with four raised, domed pads
  (instead of four loose boxes);
- a domed back-of-hand panel over the metacarpals, tapered toward the wrist;
- a raised pad on every proximal phalanx and the thumb, each rigid to its own finger bone;
- a wrap-around wrist strap under the gold pull tab;
- colours lifted one step (glove back L* 36, knuckles 33, palm 21) because Roblox rendered the v3
  values almost black.

### Known gaps (honest)

- Colour check against spec 5.3: the glove is now darker than the hero gun (dL* -8 lit, spec wants the
  glove at least 7 L* lighter). The hero gun got much brighter in v2; one of the two must move once we
  see both in Studio.
- The back panel and pads are clean moulded shapes; no stitching on them, no scuffs, no logo.
- Fingers are still the inflated CC0 skin, so finger seams and creases come from the texture only.
- Triangles are about 4k over the old arms budget.
- Not seen in Roblox yet.
