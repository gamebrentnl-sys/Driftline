# Driftline character art bible

All heroes are original. Apex Legends, Titanfall 2 and similar shooters are quality benchmarks
only: no characters, silhouettes, names, logos or ability looks are copied.

## World

**The Shoal Reach**, late 22nd century: a coastline of half-drowned industrial megastructures
(sea walls, tide turbines, container stacks, orbital-lift ruins) after the sea rose in the "Long
Tide". The **Driftline Circuit** is a broadcast salvage-combat league: squads fight over a
shrinking zone of reclaimed coast; sponsors and factions buy the right to field heroes.

**Technology level.** Practical, repaired, high-end where it matters. Compact fusion cells,
hard-light fields used sparingly (expensive, unstable), magnetics, sonar, drone thrusters,
smart textiles. No magic, no aliens, no full power armor. Tech is worn on the body as modules
that clip into a standard harness.

## Manufacturing standards (the shared visual language)

- **Harness standard (DLH-4)**: every hero wears a chest/back harness with the same strap width
  (0.22 studs) and square quick-release buckles. Modules clip to it. This is what makes nine
  very different people look like one universe.
- **Armor**: polymer-composite plates with bevelled edges (never razor sharp), 0.04-0.06 stud
  thick, separated by visible fabric gaps at every joint. Plates are rigid; fabric flexes.
- **Panel lines**: one recessed groove 0.01-0.02 wide, 0.03 in from plate edges.
- **Fasteners**: hex screws at plate corners on industrial heroes, hidden on premium ones.
- **Rubber**: straps, belts, soles, grips: always near-black, rough.
- **Metal**: only on functional parts (nozzles, coils, hinges, brass housings).

## Clothing construction

Undersuit (technical stretch fabric) -> reinforcement panels (rubberised, at ribs, inner arms,
knees) -> outer garment where the character has one (coat, canvas jacket, wetsuit) -> plates ->
harness and modules. Seams follow muscle lines, never straight across a joint.

## Proportions

Realistic heroic: ~7 heads tall on concept art. In game they are built on the R15 rig (about
5.4 studs), with visible segments narrower than Roblox blocks and helmets/heads ~1 stud tall.
Hitboxes stay the standard R15 limb boxes for every hero. Builds vary inside the silhouette:
light (Kestrel, Wren, Ottoline), medium (Lumen, Juno, Tamsin), heavy (Halden, Corvane, Garrow);
heavy heroes get bulk from armor and gear, not from bigger limbs.

Base anatomy from MakeHuman/MPFB2 assets, CC0 (`tools/blender/human_base.py`, see
[HUMAN_BASE.md](HUMAN_BASE.md)). CC0 needs no credit; we give it anyway.

## Silhouette principles

1. Each hero has one **head/shoulder shape** and one **back shape** that nobody else has
   (the squint test at 64 px tall must identify them).
2. Asymmetry is a tool: each hero has one asymmetric signature (Kestrel's left emitter,
   Halden's right winch arm, etc.).
3. Big-medium-small: one big shape (pack, coat, shield), a few medium (pauldrons, boots), many
   small details kept inside the outline.

## Readability at combat distance

- 0-20 m: everything. 20-60 m: silhouette + accent color. 60 m+: silhouette only.
- Accent color covers 4-8% of the visible surface; energy color under 2%.
- No hero uses red as the dominant color (enemy highlight and damage numbers own red).
- Value structure: dark armor, mid suit, light accent; never the same value for suit and armor.

## First-person identity

Hands are the most-viewed asset. Each hero's glove + sleeve must be identifiable without the HUD
(see `GLOVES_AND_SLEEVES.md`). Sleeves are tight, nothing hangs into the sight picture, emissive
stays off the top half of the forearm.

## Color and emissive conventions

- Every hero: one **suit**, one **armor**, one **accent**, one **energy** color (`HeroVisuals`).
- **Energy color = ability color**: the same hue drives the hero's ability VFX, HUD ability icon
  tint and in-world deployables, so players learn "cyan streaks = Kestrel".
- Emissive is used for status (ready, active), not decoration. Abilities on cooldown dim.
- Team/enemy colors are not baked into heroes; they come from highlights and outlines.

## Factions

| Faction | Heroes | Visual cue |
| --- | --- | --- |
| Meridian Courier Guild | Kestrel | gust-line circle, gold |
| Thalassic Survey Corps | Lumen | brass and teal, sonar rings |
| Brine Dockworkers' Compact | Halden | hazard stripes, diamond plate |
| Ninth Breach Battalion (disbanded) | Corvane | oxide red, stencilled numbers |
| Ashgrove Clinic Collective | Tamsin | linen white, green cross-free leaf mark |
| Castellan Security | Garrow | concrete grey, tower glyph |
| Free Signal | Juno | patches, hand-painted tags |
| The Quiet Office | Wren | none (they remove insignia) |
| Haas Magnetics | Ottoline | cobalt and cream, chrome badge |

## Material conventions (Roblox)

Until texture sets exist, looks map to built-in materials: Suit -> Fabric, Armor ->
SmoothPlastic/Metal/DiamondPlate per hero, Rubber -> Rubber, Energy -> Neon, Visor -> Glass. With
textures: SurfaceAppearance (Color, Normal, Roughness, Metalness), fabrics roughness 0.75-0.9
and metalness 0; skin never metallic; armor 0.35-0.5 roughness.

## Standard Driftline body (decision D1, task C3)

Every player has the same body: default R15 proportions, all Humanoid body scales fixed
(`BodyHeightScale/WidthScale/DepthScale/HeadScale = 1`, `BodyTypeScale/BodyProportionScale = 0`).
Hero meshes (`HeroBody`, `HeroArmor`) therefore fit exactly and hitboxes are equal for everyone.

- `Shared.Characters.StandardBody`: the fixed scales and `hitboxSize(limb, liveSize, padding)`.
- `Server.Characters.StandardBodyService`: on spawn and again on `CharacterAppearanceLoaded`
  (when the avatar's own scales land) sets the scale NumberValues to the standard. Server only.
- `Server.Gunplay.Hitboxes`: box sizes come from the standard limb size (ReferenceRig) times
  `HitboxPadding`, never from the player's live limbs, so even a failed or late enforcement cannot
  enlarge a hitbox. Dummies (empty HumanoidDescription) already match.
- Joint positions: the runtime keeps Roblox's own R15 joints; the natural-fit table in
  `docs/characters/HUMAN_BASE.md` is what the skinned `Body_*` meshes (C1/C2) are authored against.
- Only the scales are forced. Clothes and accessories stay (HeroArmor hides the avatar once a
  hero is imported). The lobby uses the same characters, so the lobby lineup is also standard
  scale but still avatar-dressed.
- Not covered: R6 avatars (set the place's Avatar Type to R15 in Studio game settings).
- Test: `tests/specs/StandardBody.spec.luau` (two mock avatars give identical hitbox sizes).
