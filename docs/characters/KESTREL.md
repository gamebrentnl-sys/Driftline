# Kestrel - hero production sheet

| | |
| --- | --- |
| Callsign | Crosswind |
| Role / class | Mobility / Skirmisher (`Shared.Abilities.Legends.Kestrel`) |
| Status | **Playable.** Third-person armor set built (Blender, exported FBX), runtime integration in code, **not yet imported in Studio** (needs the steps in `docs/ASSET_IMPORT.md`). First-person: viewmodel gloves exist (Kestrel AR FBX); character-specific arm meshes planned. |
| Pronouns | they/them (change freely; nothing in the model depends on it) |

## Identity

**Personality.** Restless, dry, precise. Talks fast, plans faster, hates waiting. Treats every
route as a puzzle with a best time. Warm with the squad, cocky with enemies, never cruel.

**Background.** Grew up running sealed parcels between the flooded stack-towns of the Shoal Reach
for the Meridian Courier Guild, where pay is by minutes saved. Built their own wind-shear rig out
of salvaged drone thrusters after a Guild competitor cut them off at a broken bridge. Joined the
Driftline Circuit because it is the only place where the fastest line is also the one that wins.

**Faction.** Meridian Courier Guild (independent couriers; logo: a stylised gust line crossing a
circle).

## Gameplay (unchanged, from `Legends.luau`)

| Slot | Ability | What it does | The tech on the body |
| --- | --- | --- | --- |
| Passive | **Slipstream** | Faster than sprint (slide, dash): Tailwind recharges 2x | Chest **Slipstream core** (cyan disc) - planned: glow brightens while the passive is active |
| Tactical | **Tailwind** | Hop-dash, works in air, 2 charges, 9 s | **Back thruster pack** with two angled nozzles and heel jets |
| Ultimate | **Crosswind Gate** | Plants a 12 x 13 stud wind gate that flings anyone through it; 150 HP; 30 s | **Left forearm gate emitter** (bracer with fin and cyan slot) |

## Visual identity

Silhouette keys (readable at 50 m): swept **gold crest fin** past the back of the helmet; **twin
angled nozzles** on the back; **asymmetric left forearm emitter**; light, tapered limbs, no bulk
below the knee except slim boots.

**Body proportions.** Built on the R15 rig (scale 1, ~5.4 studs tall). Visible body is narrower
than Roblox blocks: chest 1.8 studs wide (block 2.0), limbs tapered capsules (upper arm Ø0.56,
forearm Ø0.48, thigh Ø0.76, calf Ø0.56), helmet ~1.0 stud tall instead of the 1.2 block head,
for a leaner, more realistic head-to-body ratio. Lithe runner's build.

**Armor construction (layers).**
1. Base body: hidden R15 parts (still animate, collide, carry hitboxes).
2. Technical undersuit: navy `Suit` segments per body part, closed solids that overlap at
   joints so rotations never open gaps.
3. Fabric reinforcement: rubberised side panels, bicep and thigh straps, belt.
4. Protective armor: graphite chest (two-layer pec plates), pauldrons, bracers, thigh plates,
   knee caps, shins, boots; all open shells 0.04-0.06 thick with bevels.
5. Utility: back pack, hip pouches, thigh pocket, tassets.
6. Character tech: Slipstream core, Tailwind nozzles and heel jets, Crosswind Gate emitter,
   helmet ear pods.
7. Identifiers: gold chevron, crest, pauldron and knee lines.

**Helmet.** Fully enclosed: dome swept back (1.12 depth ratio), wraparound smoked visor with a
thin cyan line beneath, faceted lower mask with two intake grilles, neck guard, side fins over
ear pods with cyan rings, gold crest fin trailing ~0.8 studs behind.

**Palette** (`HeroVisuals.Kestrel`): Navy `#1B2A4A` (suit), Graphite `#2E3238` (armor), Gold
`#F0B03C` (accents ~5% of surface), Cyan `#3FD8FF` (energy, <2%), Bone `#D9DEE5` (trim), Rubber
`#15171B`, Metal `#5A616B`, Visor `#0B1220` glass.

**Material breakdown.** Suit: technical stretch fabric (Roblox `Fabric`), rough 0.85, no metal.
Armor: matte-satin polymer composite (`SmoothPlastic`; PBR target: rough 0.4, metal 0.15, fine
orange-peel normal, edge wear to lighter graphite). Accent: painted gold (rough 0.38). Metal:
nozzles and pods, brushed titanium (rough 0.32, metal 0.9). Visor: smoked glass. Energy: Neon.

## What is built (honest status)

- `tools/blender/build_kestrel_character.py` -> `assets/models/KestrelCharacter.fbx` (+ .blend
  source, review renders in `assets/renders/`). 65 meshes, ~18,300 triangles total, biggest mesh
  well under Roblox's 20k-per-mesh limit. Report: `assets/models/KestrelCharacter_report.txt`.
- UVs: automatic smart-UV per mesh (no texture sets yet, colors come from `HeroVisuals` looks).
- Runtime: `src/shared/Characters/HeroArmor.luau` clones, scales and welds the meshes to the
  player's R15 parts; `src/client/Characters/CharacterPresentation.luau` adds procedural
  third-person layers. Untested in Studio until the FBX is imported.
- Not built: sculpted high-poly, baked normal/AO, painted PBR textures, a skinned (deforming)
  body mesh, authored animations, first-person arm meshes, portrait and icons (specs below).

## Production spec for a character artist (to reach final quality)

1. **Concept**: front/side/back/3-4 turnaround at 2048 px on neutral grey, plus neutral A-pose
   and a combat pose (low, weapon across body, left forearm raised showing the emitter). Use the
   renders in `assets/renders/KestrelCharacter_*.png` as the block-out to paint over.
2. **High poly** (ZBrush/Blender): fabric folds at elbows/knees/waist, stitching on suit panels,
   panel lines and screws on armor, nozzle internals, visor gasket.
3. **Game mesh**: keep the current part split (one MeshPart per R15 part per material is the
   Roblox-friendly unit), 15-25k tris total; each piece <10k.
4. **Option B, skinned body**: one skinned mesh on the R15 bone names (Roblox skinned
   MeshParts support up to 4 influences per vertex). Keeps all R15 animations. Then rigid armor
   still goes on through `HeroArmor`.
5. **UV/texel density**: 512 px per stud for helmet and forearms, 256 px per stud elsewhere;
   3-4 texture sets (helmet+torso, arms, legs, emissive mask).
6. **PBR**: ColorMap, NormalMap, RoughnessMap, MetalnessMap for SurfaceAppearance. No baked
   lighting. Wear on edges, scuffs on boots and knees, Guild stencil on the left pauldron.
7. Import with the 3D Importer, add SurfaceAppearance per MeshPart: `HeroArmor` keeps it and
   skips the flat look color.

## Animation requirements

Authored (Roblox animation assets, R15, to upload in Studio): idle (weight on back foot, fingers
flex), combat idle, walk, run, sprint (forward lean ~12°, arms tight), crouch idle/walk, slide
(left leg tucked, right leg extended, left hand trailing), slide-jump, jump, fall loop, light and
heavy land, mantle, Tailwind cast (short crouch-kick, both nozzles flare), Crosswind Gate cast
(left arm sweeps out, emitter opens), damage flinch (front/back/left/right), knocked crawl,
intro (lands on one knee, crest settles, looks up), victory (spins a coin from a courier tag).

Code layers already in place (all characters): aim pitch through waist+neck, speed and turn lean,
landing dip, air tuck, mantle reach, optional slide and crouch poses (off until hitboxes have
stances).

## Ability VFX

- Tailwind: two short cyan cone jets from the nozzles plus heel puffs; directional streak lines
  along the dash (2-3 thin ribbons, 0.25 s); dust ring if near ground.
- Slipstream: chest core and visor line brighten; faint streamers trail from the crest fin
  while above sprint speed.
- Crosswind Gate: two slim graphite posts with gold caps; between them a transparent sheet of
  horizontal airflow streaks moving in the boost direction; chevron arrows show direction to
  enemies too; on use, a burst of streaks follows the boosted player.

## Selection portrait and icons

See `PORTRAITS_AND_ICONS.md`. Kestrel's portrait: three-quarter bust, helmet on, visor catching
cyan, crest breaking the frame top-right. Icons: Slipstream = three stacked swept lines; Tailwind
= arrow made of two gust strokes; Crosswind Gate = two vertical bars with a chevron passing
through.

## Cosmetic skin ideas

"Night Route" (black and cyan, crest becomes a cyan light blade), "Guild Gold" (bone armor, gold
suit trim), "Storm Chaser" (weathered, taped repairs, orange accents), "Paper Plane" (folded
origami panel pattern, white and red; legendary).
