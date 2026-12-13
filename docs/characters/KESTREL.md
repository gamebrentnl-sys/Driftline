# Kestrel - hero production sheet

| | |
| --- | --- |
| Callsign | Crosswind |
| Role / class | Mobility / Skirmisher (`Shared.Abilities.Legends.Kestrel`) |
| Status | **Playable.** Third-person **body v3** (skinned, on the CC0 human base, spec 10 task C1) built: `assets/models/KestrelBody.fbx`; the runtime that uses it is task C2. The v2 rigid armour set (`KestrelCharacter.fbx`, `HeroArmor`) stays the fallback. First-person: viewmodel gloves exist (Kestrel AR FBX); skinned arms v3 are task H2. |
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

## Body v3: skinned body on the human base (spec 10, task C1)

Built by `python tools/blender/build_kestrel_body.py` (about 10 min on 4 CPUs: build, PBR bake,
export, renders). Review renders: `assets/renders/characters/kestrel_body_*.png` (front, 3q, side,
back, head, back detail, emitter, a running stride to check the skinning, and a 64 px silhouette
strip next to v2). Numbers: `assets/models/KestrelBody_report.txt`.

**How it is made.** The MakeHuman/MPFB2 CC0 body (`human_base.py`, H1) with leaner macros
(gender 0.5, muscle 0.62, weight 0.38, proportions 0.6), re-posed to the natural R15 rest pose,
fingers in a relaxed curl, re-bound to joints named like the R15 parts. Then:

- **Suit** = the skin itself (head above the collar and feet inside the boots removed), with
  procedural seams baked in (centre zip, side and yoke seams, grey piping along arms and legs),
  gloves split into a warm-grey back and a dark palm, rubberised cuffs, ribbed side panels,
  calf and inner-arm panels. Colours follow spec 5.3 (suit = first-person sleeve navy `#24324F`,
  glove `#4E4A45` / `#2A2A2C`, piping `#9AA0A8`) so first and third person match.
- **Armour** = shells cut from the body's own surface with clean plane cuts, relaxed, pushed out
  and given thickness and a bevel: two pec plates, abdominal plate, back plate, collar, belt,
  pauldrons, bracers, elbow guards, knuckle guards, thigh plates, knee caps, shins, boots
  (hull of the foot, so no toes; the cuff follows the ankle).
- **Kit** = the v2 shapes rebuilt at human scale: helmet (dome, mask, grilles, fins, ear pods,
  visor, gold crest 1.35x the v2 size so it survives the 64 px silhouette), Tailwind pack with
  two nozzles and fins, Slipstream core, buckle, hip pouches, tassets, left Crosswind Gate
  emitter, heel jets.

**Meshes and skinning** (all on 16 joints named `HumanoidRootPart`, `LowerTorso`, ...,
`RightFoot`, rest rotation identity, joint positions = the standard body table in
[HUMAN_BASE.md](HUMAN_BASE.md)):

| Mesh | Content | Texture set | Skinning |
|---|---|---|---|
| `Body_Suit` | suit, gloves, panels, cuffs | `KestrelBody_Suit_*` 1024 | CC0 weights summed into R15 joints, up to 4 per vertex (deforms smoothly) |
| `Body_Armor` | armour, boots, belt, helmet shell, pack, metal | `KestrelBody_Armor_*` 1024 | rigid, 100 % on one joint (except the boot cuffs, which follow the ankle with skin weights) |
| `Body_Accent` | gold crest, chevron, pauldron/knee lines, pack stripe, buckle, emitter tip | `KestrelBody_Accent_*` 512, **baked light neutral** | rigid |
| `Body_Energy` | visor line, ear pod rings, core, nozzle flames, pack slits, emitter slot, LED, heel jets | none (Neon; the game drives colour) | rigid |
| `Body_Visor` | visor | none (Glass) | rigid |

Runtime contract for C2: `Body_Accent` gets `SurfaceAppearance.Color = Kestrel Gold #F0B03C`
(training frames: the tier colour); `Body_Energy` = Neon in `HeroVisuals.Kestrel.energy`;
`Body_Visor` = Glass, `#0B1220`. Triangles and influence stats are in the report (each mesh is
under Roblox's 20k limit).

**Deviations from spec 10 (reported, not guessed).**
1. Joints are the **natural** standard-body table, not the ReferenceRig block joints (spec 7.1);
   coordinator decision 2026-12-13, see HUMAN_BASE.md. The fitted joints of this leaner body are
   at most 0.015 stud from that table; the FBX uses the table exactly.
2. Height is **6.0 studs** (sole -3.31 on the reference floor, helmet top +2.7), not the 5.2-5.4
   of spec 5.4: the natural fit keeps the R15 rig's own floor and head height (the block rig is
   5.9 studs tall too). Shoulder width incl. pauldrons 1.77 studs (spec: <= 1.9).
3. Armour plates on the arms and legs are rigid per joint, like the spec says; the boot cuff is
   skinned so the ankle bends without a gap.
4. Not checked in Studio yet: an FBX with **five** skinned meshes on one armature. H0 proved one
   mesh (Bones inside the MeshPart). C2 (`HeroBody.luau`) handles both layouts: if only one mesh
   holds the Bones they are cloned into the others. ASSET_IMPORT step I has the command-bar check.
5. **Height decision (C2, 2026-12-13):** not rescaled. The "6.0 vs 5.2-5.4" gap comes from the
   spec number, not the body: the repo's own `ReferenceRig` (the real R15 rig, scale 1) spans
   sole -3.31 to head top +2.6 = 5.9 studs, and the body is 6.0 including the helmet fin.
   Scaling it to 5.3 would put the head 0.6 stud below the real head, the hands off the Motor6D
   joints and the armour inside the hitboxes. Spec 5.4's 5.2-5.4 should read "5.9 (rig height)".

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

## Third-person weapon hold (C4)

- Server: `Characters/WeaponMirror` mirrors `ledger.equipped` onto the character attribute
  `DLWeapon` (polled 5x per second instead of hooked into each equip path; empty while downed,
  reviving, in the ship or skydiving).
- Client: `Characters/WeaponHold` attaches the viewmodel's Gun/Guard/Mag blocks (scale 0.85) to
  `RightHand` for the 24 nearest characters within 150 studs, and `CharacterPresentation` writes
  two-bone IK targets (`Shared/Characters/ArmIK`) to shoulder, elbow and wrist. Tuning lives in
  `Shared/Characters/WeaponHoldConfig` (first guess, tune in Studio). Sprint lowers the gun 35
  degrees and turns it 25 degrees. The world LOD (`DriftlineAssets.WorldWeapons.<Weapon>`,
  weapon-models W5) replaces the blocks later (`WeaponHold.findWorldModel`).
- Hitboxes are untouched (cosmetic parts are non-queryable); matrix cases S21/S22.

## Training frame with the skinned body (C5)

`TrainingFrame.dress` keeps its API and palette. With the skinned Kestrel body imported, `HeroArmor`
puts the `Body_*` meshes into the dummy and `TrainingFrame` tints them: `Body_Armor` frame grey,
`Body_Suit` and `Body_Accent` dark, `Body_Visor` and `Body_Energy` in the tier colour (these two carry
`TrainingTierPart`, so `setTier` recolours only them). Tints go through `SurfaceAppearance.Color`, so the
baked maps stay. Not done: switching the energy glow off (spec 7.4 says "energy off", FR-B's palette
says tier colour; the tier colour was kept, one line to change in `recolorSkinned`). Without the
imported body the rigid or simple frame is used as before.

## Chest plates as own shapes (C2 follow-up)

The pec and abdomen plates are no longer cut from the skin: `chest_plate()` in
`build_kestrel_body.py` samples the skin's front surface, fits a quadratic (no anatomy bumps),
builds a rounded super-ellipse patch on it, then solidifies and bevels it. The collar got more
relax passes. Body_Armor is 19,374 tris (limit 20k; 14x14 grids were 21.8k, so the plates use 9x9).

## Facing, import Motor6Ds, held-gun arms (PR after Studio test of 157)

- The imported KestrelBody faces +Z in its RootPart frame (the RootPart itself is yawed 45 degrees by
  the importer). `HeroBody` now detects this from the `Body_Visor` mesh (visor behind the spine axis
  after placement) and turns the whole body 180 degrees about the HumanoidRootPart's Y axis. Set the
  attribute `FaceFlip` (bool) on the imported model to force either way. Re-exporting with -Z forward
  would also work but is not needed.
- The importer's `Body_*Motor6D` instances are removed from the clones (the weld and the character's
  own Motor6Ds drive the body).
- `WeaponHold` no longer builds the viewmodel's `LeftArm_*`/`RightArm_*` parts (white tubes) on the
  third-person gun.
- Crouch and slide: `PresentationConfig.FullBodyStances` is now true and the server lowers the head, torso
  and arm hitboxes with the visible body (see below). Knee and elbow bending come from the character's
  animations through the Bones; check after the flip.

## Crouch and slide hitboxes (Apex feel)

- Visible crouch/slide poses are on (`PresentationConfig.FullBodyStances = true`).
- `Shared/Characters/StanceHitboxes.dropFor(pose, speed)`: Crouch lowers head, torso and arm hitboxes by
  `Crouch.RootDrop` (0.9 studs), Slide by `Slide.RootDrop` (1.7). Legs stay. The pose is the client-reported
  `DLPose`, believed only at a fitting speed (crouch <= 1.4 x crouch speed, slide >= 0.6 x slide end speed),
  so a fake "Crouch" while sprinting does nothing.
- `server/Characters/StanceService` applies it 10 times a second through `Hitboxes.setStance` (hitboxes are
  now `Weld`s with a `C0` offset, was `WeldConstraint`). Lag compensation (`Hitboxes.zoneBounds`) reads the
  boxes' current place, so validation uses the same crouched boxes. Limits: the stance used is the current
  one, not the stance at the shot's timestamp; the slide's backward lean and a crouch's forward hunch are not
  modelled in the boxes (only the drop). Turn off with `StanceHitboxes.Enabled = false` and
  `FullBodyStances = false`.

## Bone frames and facing in the FBX (v3b)

Studio showed (PR 160): facing fixed by the runtime turn, but knees bent backward and elbows forward,
because the bone local frames stay as imported (the turn only moves meshes). `_roblox_axes()` in
`build_kestrel_body.py` therefore changes the exported data (and restores it afterwards for the
renders): body turned 180 degrees about the vertical axis, all bones with the armature's own frame
(point along +Y, roll 0, tail 0.05 from the head, not connected). The script asserts the bone frames and
the visor side before exporting. This follows from how Blender's FBX axis conversion and the Roblox
importer behave as measured in Studio; confirm with the command-bar check in ASSET_IMPORT step I.

## Open: third-person gun while sprinting

Reported in Studio: while sprinting, the held gun sits at the back of the shoulder, pointing backward.
Not reproduced in maths (the sprint pose is a pitch of -35 and a yaw of 25 degrees about the right hand;
the Lune test only covers lengths and pole side). To diagnose, in the command bar while sprinting, with
a character selected: print `RightHand.CFrame` relative to `UpperTorso`, and the same for `RightLowerArm`
and `RightUpperArm`, plus the `DriftlineHeldWeapon` first part's look vector relative to `UpperTorso`.

## v3c: bone frames with the Y-up conversion

Studio result for v3b: bending correct (knees and elbows), visor in front, but every bone frame read
look (0,1,0) / up (0,0,1) in RootPart space, a +90 degree turn about X: the importer keeps the bone frames
in Blender's Z-up axes and only the meshes get the Y-up conversion. v3c exports the bones pointing along
-Z with roll 0, i.e. Rx(-90 degrees) in Blender, which should read as the identity in Roblox (asserted in
`_roblox_axes`). The RootPart's own 45 degree yaw is the importer's and is cancelled by `HeroBody`
(`hrp * RootPart^-1 * mesh`). Re-import and run the step I check; local X was already right, so only twists
about Y and Z of hips and shoulders change.

## v3d: bone frames Rx(+90)

Measured in Studio, bone frame in Blender -> frame in RootPart space: identity (v3b) -> Rx(+90);
Rx(-90) (v3c) -> Rx(180) (look (0,0,1), up (0,-1,0)). That fits result = Rx(+90) * frame^-1, so v3d
exports the bones pointing along +Z with roll 0 (Rx(+90) in Blender), expected to read look (0,0,-1),
up (0,1,0). Knees and elbows already bent correctly in v3b and v3c (rotation about X is the same for
every variant); only the Y/Z twists change. If the check still is not identity, send the new numbers:
two more data points pin the relation down exactly.
