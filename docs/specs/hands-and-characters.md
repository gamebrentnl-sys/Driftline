# Spec: First-person hands and third-person characters ("from toy to grounded")

Spec 10 · Status: ready for builders · Author: spec thread (Opus) · Date: 2026-12-13 · Base: `main` at `dd3bc37`
Builders follow this spec and **report deviations back instead of guessing**.

Sibling specs: weapon meshes/materials belong to [weapon-models.md](weapon-models.md) (spec 09);
the interior look belongs to [visual-art-pass.md](visual-art-pass.md). This spec owns: viewmodel
FOV and framing, arm meshes and their rig, glove/sleeve looks, hand poses, first-person animation
layering, third-person hero bodies, the third-person held weapon pose, and training the skinned body option for training dummies (the dummies themselves belong to
[firing-range.md](firing-range.md) FR-B).

---

## 0. TL;DR for the coordinator and builders

The person's first-person screenshot (2026-12-13) shows the problem: the hand is a blocky black
shape with sausage fingers, forearms are rigid tubes, the gun is drawn at the full world FOV (80°
vertical, about 110° horizontal) so it stretches towards the screen edge, and enemies are default
Roblox avatars holding nothing. **This is a geometry, rig and animation problem, not a texture
problem.** Today every hand is built from primitives in `tools/blender/viewmodel_arms.py` /
`build_kestrel_arms.py` with rigid fingers and no bones; nothing can bend.

The fix, in one line: **build hands and bodies from a CC0 anatomical base mesh with a real
53-bone game rig (3 bones per finger), skin it, drive the bones from Luau, and draw the
viewmodel as if it had its own FOV.** A headless spike in this container already proved the base
mesh loads, skins and poses in bpy 5 (section 3.4, render in
`docs/renders/hands/spike_cc0_base_hand.png`).

Build order (each task is its own PR, merge when CI is green):

| # | Task | Model | Depends on | Person in Studio? |
|---|---|---|---|---|
| H0 | Engine spike: skinned arms under the camera + skinned hero body bound to R15 parts by name | Sonnet | – | **yes, 10 min** (via the Studio import thread) |
| H1 | `human_base.py`: CC0 base loader, body shaping, R15 re-bind, review rig | **Opus** (hard Blender scripting) | – (parallel with H0) | no |
| H2 | Kestrel first-person arms v3 (glove + sleeve + emitter on the anatomical base, skinned, baked PBR) + hand pose library | **Opus** | H1 | import 1 FBX |
| H3 | Runtime: `SkinnedArms` (pose blend, two-bone IK, finger poses) + FOV compensation + framing retune | Sonnet | H0 result, H2 | re-import nothing |
| H4 | Clip system: Blender action → Luau data → `ClipPlayer`; first clips for Kestrel AR (equip, reload, reload empty, inspect) | Sonnet | H3 | no |
| C1 | Kestrel third-person body v3 (anatomical suit + rebuilt armour, skinned to R15 part names) | **Opus** | H1, H0 result | import 1 FBX |
| C2 | Runtime: `HeroBody` (skinned body path in `HeroArmor`, preview, fallback) | Sonnet | C1 | no |
| C3 | Standard Driftline body (fixed R15 proportions for every player) | Sonnet | D1 = yes (decided) | no |
| C4 | Third-person held weapon + rifle-hold upper body (IK) for every character | Sonnet | C2 (works with fallback bodies too) | no |
| C5 | Skinned hero body inside firing-range FR-B's `TrainingFrame` | Sonnet | C2, FR-B | no |

Parallel lanes: **H0 ∥ H1** first; then **H2 ∥ C1**; then **H3 → H4** and **C2 → C4/C5** in
parallel; **C3** any time after D1. H1, H2, C1 are flagged **Opus** (per project rule, ask the
person before starting them on Opus; if declined, run on Sonnet with the prompt's checklists
followed strictly and expect one extra review round).

**Decided 2026-12-13 by the person:** D1 = yes (every player gets the standard Driftline body, section
7.3); H1, H2 and C1 run on Opus.

---

## 1. Goal and feel

Target: when the person compares a Driftline first-person screenshot with the reference game at
the same FOV, the **hands read as real gloved human hands** wrapped around a gun, the gun sits in
the lower right at a **natural, un-stretched size**, the arms **move like they belong to a body**
(weight, overlap, fingers that re-grip in reloads), and the colours are **grounded**: dark gun,
mid-value glove, one small identity accent. In third person, every enemy reads as **a specific
hero holding a weapon**, with human proportions and a clear silhouette at 50 m, never as a
Roblox avatar.

What "like the reference" means here (the qualities we copy, not the content):

- **Hands are characters.** Each hero has their own gloves and sleeves; the arms are the most
  seen piece of the hero. Skins change them.
- **Hand-made motion, procedural polish.** The reference team hand-keys all first-person
  animation for a "punchy and spirited" feel (section 3.1) and layers procedural sway/bob on top.
- **Readable values.** Weapon and glove sit in different value bands so the hand reads against the
  gun; accents are small.
- **Human proportions** in third person, with per-hero silhouettes (head/shoulder shape, back shape).

Keep it original: no reference-game names, models, textures, sounds or screenshots in the repo.
Kestrel stays Kestrel: navy/graphite, gold-yellow accents, cyan energy, left forearm gate emitter.

---

## 2. Diagnosis (what is wrong today, with code references)

| Symptom in the screenshot | Cause in code | Fix in this spec |
|---|---|---|
| Hand is a blocky black lump, fingers are sausages | `tools/blender/viewmodel_arms.py` and `build_kestrel_arms.py` build fingers from rounded boxes/cylinders, rigid, no bones (see `characters/KestrelArms_left.png` in project files) | Anatomical skinned hand (H1, H2) |
| Forearm is a straight tube, wrist bends nowhere | `docs/VIEWMODEL_ARMS.md` "Forearms are rigid; there is no IK" | 2-bone IK + twist bone (H3) |
| Gun looks huge and stretched towards the right edge | Viewmodel parts live under `Workspace.CurrentCamera` and are drawn at the world FOV (`MovementConfig.BaseFieldOfView = 80` vertical ≈ 110° horizontal at 16:9). Roblox has no separate viewmodel FOV | FOV compensation (section 5.1, H3) |
| Hand colour is pure black, gun is saturated royal blue + bright yellow | `HeroVisuals.Kestrel.looks.Glove = #2B2F36` on a near-black mesh; gun looks owned by the weapons spec | Glove/sleeve values (section 5.3); gun look in the weapons spec |
| Reload/inspect are pose tracks on rigid groups | `Viewmodel.luau` actions move `LeftArm`/`Mag` groups by offsets; no finger motion | Clip system with finger bones (H4) |
| Enemies are default Roblox avatars, hold nothing | `HeroArmor` only dresses when `DriftlineAssets.Characters.<Hero>` is imported and uses rigid welded plates on the player's own avatar; no third-person weapon exists anywhere in `src` | Skinned hero bodies (C1, C2), held weapon (C4) |
| Dummies are default avatars | `FiringRange.makeDummy`, `TestRange`, `Match/Dummies` use `CreateHumanoidModelFromDescription` | firing-range FR-B (TrainingFrame), then C5 adds the skinned body |
| Bodies stretch differently per player, hitboxes differ per avatar | `Hitboxes.luau` sizes hitboxes from each limb (`limb.Size * padding`) and players keep their own avatar scales | D1 standard body (C3) |

---

## 3. Research

### 3.1 The reference game's first-person presentation (sourced facts)

- **First-person animation is hand-keyed, never motion-captured.** Respawn's animation director
  said all first-person animation is hand-keyed because the team animates weapons "punchy and
  spirited" and mocap misses that ([80.lv](https://80.lv/articles/apex-legends-main-problem-at-launch-was-its-success)).
  Respawn hires dedicated **viewmodel animators** for this game (job listings for "Viewmodel
  Animator (Apex Legends)" and "Senior Viewmodel Animator", e.g.
  [showbizjobs](https://www.showbizjobs.com/jobs/respawn-senior-viewmodel-animator-apex-legends--in-vancouver/jid-eozj25)).
- **Viewmodels are their own asset.** Every weapon concept includes "a first person perspective
  camera view", and modelling includes a "fully unwrapped viewmodel (the model we use right in
  front of the camera)" ([Adobe Substance magazine, Apex texturing](https://www.adobe.com/products/substance3d/magazine/apex-legends-texturing-battle-royale-phenomenon-2019.html)).
- **Value control is enforced.** The art direction is "grit and glamour"; weathering is chosen by
  rarity; a custom PBR guide gives **weapons and characters a darker allowed range for black
  non-metal albedo than environments, for contrast**, and an in-game checker verifies PBR ranges
  (same source).
- **FOV.** The in-game FOV is a 4:3 horizontal value: actual H-FOV(4:3) = 70 × `cl_fovScale`; the
  slider shows (FOV − 70)/0.9625 + 70, e.g. actual 90 ≈ slider 91, actual 104 ≈ slider 105,
  actual 110 ≈ slider 112 ([mouse-sensitivity.com](https://mouse-sensitivity.com/forums/topic/8052-apex-legends-fov-issue)).
  For reference: 4:3-horizontal 90° = **73.7° vertical** = 106.3° horizontal at 16:9;
  4:3-horizontal 104° = **82.0° vertical**; 110° = **85.6° vertical**. Our Roblox default (80°
  vertical) therefore equals a 4:3-horizontal of ≈ 96°, inside the range players of the reference
  game use.
- **Viewmodel FOV is not exposed** to players there. Engines of this lineage draw the viewmodel in a
  separate pass with its own projection, so the gun does not stretch when the world FOV grows.
  The exact value is not public; we do not claim one. We pick our own (section 5.1) and tune it
  by screen coverage.

### 3.2 Observed conventions (our analysis of the genre, not quotes)

Reviewed by watching gameplay; nothing is copied into the repo.

1. **Framing at hip**: gun in the lower-right third, muzzle pointing slightly in toward the screen
   centre and a bit above the lower third; the support hand and part of the forearm are clearly
   visible lower centre-right; the firing hand is partly cut by the bottom edge. The gun is
   **not** foreshortened into a wedge: it reads at near-profile proportions.
2. **Gloves carry identity**: each hero has distinct gloves (material, cuff, one signature piece);
   sleeves end at mid-forearm or show a cuff, so the wrist is always readable.
3. **Fingers are always doing something**: index finger on the trigger guard or trigger, support
   fingers wrapped (not floating), thumbs over the top; during reloads the support hand opens,
   grabs, slaps; inspects turn the gun and show the hand.
4. **Idle is alive but small**: breathing and micro-motion; sprint lowers and rotates the gun with
   a strong arm pump; ADS brings the sight to the eye with almost no sway.
5. **Third person**: realistic heroic proportions, each hero holds the current weapon with both
   hands, upper body aims where the player aims, silhouettes differ per hero.

### 3.3 Roblox engine facts that shape the design (sourced, Dec 2026)

| Fact | Source | Consequence |
|---|---|---|
| A mesh may have at most **20,000 triangles**; a vertex at most **4 bone influences**; root bone at 0,0,0 with no influences; bones frozen (scale 1, rotation 0) | [Modeling specifications](https://create.roblox.com/docs/art/modeling/specifications) | Arms ≤ 20k tris per mesh; weight limiting to 4 in the exporter |
| Skinned meshes bind to **Bones with the same name** under the part, recursively, **and to bones/parts in the same Model connected by Motor6Ds/Welds**. "If no Bones are present, the mesh skins relative to a connected part with the matching name, using that part's joint data as if it held a Bone." Descendant Models are separate. | [Roblox skinning notes (avatar-evolution)](https://roblox.github.io/avatar-evolution/skinning) | **A hero mesh skinned to joints named `UpperTorso`, `LeftUpperArm`, … placed in the player's character is deformed by the existing R15 parts and Motor6D animation.** No bone driving needed in third person (verified in H0). |
| "S1" = one MeshPart skinned to standard R15 joint names; "S15" = fifteen skinned MeshParts | same source | We use S1-style meshes (several skinned MeshParts, each bound to R15 names) inside the existing character |
| R15 body spec: 15 `_Geo` parts, rig Root > HumanoidRootNode > LowerTorso…; Marketplace budgets (Head 4,000, Torso 1,750, each limb 1,248, total 10,742 tris); textures ≤ 2048 for Marketplace; Advanced R15 adds up to 37 optional bones incl. fingers (DigitsRigDescription) | [Character body specifications](https://create.roblox.com/docs/avatar/character-bodies/specifications) | Marketplace budgets don't bind in-experience assets; we stay well under the 20k-per-mesh limit. Finger bones in third person are possible later |
| `Bone.Transform` is a script-writable CFrame (not replicated) | [Bone API](https://create.roblox.com/docs/reference/engine/classes/Bone) | First-person bones can be driven from Luau each frame, locally |
| `IKControl` accepts a **Bone** or BasePart as ChainRoot/EndEffector | [Inverse kinematics](https://create.roblox.com/docs/en-us/animation/inverse-kinematics) | Option for third-person arms; we still write our own analytic 2-bone IK for the viewmodel (deterministic, testable in Lune) |
| `KeyframeSequenceProvider:RegisterKeyframeSequence` works **only in Studio**, not live games | [DevForum feature request, last reply Feb 2025](https://devforum.roblox.com/t/create-animations-from-keyframesequences-in-live-games/2222384) | Animations either get uploaded or are played by our own Luau sampler. We choose the **Luau sampler** (no uploads, version-controlled) |
| Open Cloud can upload **Animation** (`.rbxm/.rbxmx`) and **Model** (`.fbx/.gltf/.glb/.rbxm`) assets, 20 MB per call; legacy `UploadNewAnimation` is deprecated | [Usage guide for assets](https://create.roblox.com/docs/cloud/guides/usage-assets), [DevForum 2025-10-23](https://devforum.roblox.com/t/open-cloud-upload-support-for-more-asset-types/4022082) | Optional later route for uploaded animations; not needed by this spec |
| Avatar Auto-Setup is in production and can cage/rig a body | [DevForum release](https://devforum.roblox.com/t/avatar-auto-setup-production-release/3294214) | Not used: we produce the rig ourselves; it is a fallback if H0 shows our binding fails |
| Images above 1024 px are downscaled for in-experience textures (project experience: SurfaceAppearance maps imported at 1024) | `docs/ASSET_IMPORT.md` limits section | Arm texture set: one 1024² atlas per arm mesh group |

### 3.4 Spike done in this container (2026-12-13)

- Source: **MakeHuman/MPFB2 data, CC0 1.0** (`LICENSE.ASSETS.md` in
  [makehumancommunity/mpfb2](https://github.com/makehumancommunity/mpfb2); the project's license
  page says core assets are CC0 and no attribution is required:
  [makehumancommunity.org/about/license](https://static.makehumancommunity.org/about/license.html);
  MPFB 2 stable since early 2025, [CG Channel](https://www.cgchannel.com/2025/03/check-out-open-source-blender-character-generation-plugin-mpfb-2)).
  Cloned anonymously from GitHub at commit `0bf1118c5918b60c6f86c7ad7f05fa3cf1012613`
  (`makehumancommunity.org` hosts are blocked here; GitHub is not).
- Data used: `3dobjs/base.obj` (19,158 verts; group `body` only), `rigs/standard/rig.game_engine.json`
  (**53 bones**, UE-style names: `upperarm_r`, `lowerarm_r`, `hand_r`, `index_01_r…03`, `thumb_01_r…`,
  etc.), `weights.game_engine.json`, and `targets/` (shape morphs, 41 MB: macro, arms, hands, torso…).
- **No add-on needed**: `tools/blender/spikes/cc0_hand_proof.py` builds mesh, armature (default
  joint positions), vertex groups and an Armature modifier with plain bpy 5.0.1, cuts the right
  forearm+hand (3,878 tris before subdivision) and poses a grip. **Finger curl axis is the bone's
  local −X** on this rig (verified by rendering ±X/±Z).
- Result: `docs/renders/hands/spike_cc0_base_hand.png`: a real hand with knuckles, palm volume,
  thumb web and wrist that bends. Weights at the middle phalanges pinch above ~70° curl; H2 fixes
  with corrective smoothing and capped curls (section 6.3).

### 3.5 Routes to the target quality, honestly compared

| Route | What it reaches | Cost / risk | Verdict |
|---|---|---|---|
| A. Keep the current scripted-primitive pipeline, just add detail | Better bevels and colours, but fingers stay rigid boxes; no reload finger motion; still toy-like | Low | **Rejected**: cannot reach the target, the problem is topology and rig |
| B. **CC0 anatomical base + scripted gear + skinned rig + Luau-driven bones** (this spec) | Real hand anatomy, gloves/sleeves modelled on the skin (shrinkwrap + solidify + panel cuts + baked seams/stitching normals), finger poses per weapon, IK forearms, scripted clips; third-person human proportions bound to R15 so all existing animation and hitbox code keeps working | Medium: 3 Opus-grade Blender tasks; one engine spike in Studio; no money, no uploads beyond the usual FBX imports | **Recommended.** Gets ~80% of the way: anatomy, silhouette, values and posing at reference level; motion at "good indie" level |
| C. Free/licensed Creator Store or marketplace arms (e.g. $7 "hyper realistic viewmodel" packs, [BuiltByBit](https://builtbybit.com/resources/hyper-realistic-viewmodel-rigged.117042/)) | Quick decent hands, but generic, often attribution-required licences, inconsistent rigs, can't match our heroes' gear or third-person bodies | Licence/attribution review per asset; no per-hero identity; project rule "no purchases" | Not chosen. Acceptable only as a temporary visual stand-in if B stalls |
| D. Commission a character artist + viewmodel animator | The only way to the last 20%: hand-keyed "punchy" animation like the reference team and sculpted detail. Fiverr listings range from $5 to ~$195 "from" prices ([example](https://fiverr.com/arttie1/create-first-person-hand-and-arm-models-for-fps-games), [example](https://fiverr.com/nomnomshark/create-smooth-roblox-fps-animations-for-your-roblox-game)); a real hero set + 10-15 polished clips is realistically hundreds to low thousands of euros | Money (project rule: no purchases without the person), coordination | **Later, optional.** Route B's pipeline is built so an artist's Blender file (same 53-bone rig) or Studio Animation Editor clip drops straight in (section 8.4) |

What route B cannot do on its own: sculpted micro-detail (wrinkles, leather folds) beyond
procedural noise/normal bakes, and the timing nuance of a professional animator. Both are
upgradeable later without changing code.

---

## 4. Scope

In scope: Kestrel first-person arms v3 and third-person body v3; the reusable base pipeline so
Lumen and Halden follow with the same scripts (their tasks are written after Kestrel is approved
in Studio); viewmodel FOV compensation and framing; hand pose library; IK; clip system with four
Kestrel AR clips; held weapon in third person; standard body; dummy bodies.

Out of scope (owner): gun meshes, materials, sights, weapon markers (weapon-models spec); interior
lighting/grime (visual-art-pass); faces/facial animation (Kestrel wears a helmet; heroes with
faces need a separate head pass); full custom locomotion clips for third person (phase 2, C6 in
section 13); emotes, finishers, banners poses; mobile-specific LODs beyond Roblox automatic LOD;
uploading animations via Open Cloud.

---

## 5. Measurable targets

### 5.1 FOV and framing (viewmodel)

Roblox has one camera, so we **emulate a viewmodel FOV**. Projection maths: a point at camera
space (x, y, z) lands on screen at u = x / (−z · tan(F/2)). Drawing with world FOV `Fw` exactly
like a camera with `Fv` needs x' = x · s, y' = y · s, z' = z with **s = tan(Fw/2) / tan(Fv/2)**.

Implementation (cheap, good enough): when `s` changes by > 0.01, call `Model:ScaleTo(s)` on the
viewmodel (scales parts and bone/attachment offsets, verify in H0) and scale the hip anchor
`HipOffset.X/Y` by `s` (Z unchanged). Error vs the exact non-uniform scale: parts deeper than the
anchor appear slightly closer to the centre (≈ 10 % at the muzzle for s = 1.2); acceptable.

- `Fw` = the camera's **un-zoomed** FOV: `MovementConfig.BaseFieldOfView` plus the current
  sprint/slide kick (read from `CameraEffects`), but **not** the ADS zoom (ADS keeps the current
  behaviour: the sight centre is invariant under this scaling because x = y = 0 at the aim point).
- Config `GunplayConfig.Viewmodel.Fov = { Reference = 70, Compensate = true, RescaleStep = 0.01 }`.
  70° vertical is our choice (between the reference game's default 73.7° vertical and the
  narrower look of classic viewmodels); tune by the coverage target below, not by taste.
- If calling `ScaleTo` during sprint kicks costs > 0.3 ms (MicroProfiler), only rescale on the
  base FOV setting and accept mild stretch during kicks (report it).

Framing targets (16:9, 1920×1080, default FOV 80, Kestrel AR, hip, standing still):

| Measure | Target | How measured |
|---|---|---|
| Gun + hands screen coverage | **16-22 %** of the frame | `ViewmodelDebug.coverage()` (H3): projects every viewmodel part's 8 box corners with `Camera:WorldToViewportPoint`, rasterises their 2D hulls onto a 96×54 grid, returns the filled fraction. Also weapon-thread Blender review renders at 70° (alpha coverage) |
| Muzzle tip on screen | x 58-62 %, y 52-58 % (from top-left) | `Marker_Muzzle` projected |
| Support hand centre | x 60-72 %, y 70-85 % | `Marker_LeftHand` projected |
| Firing hand | partly cut by the bottom edge; ≥ 40 % of the hand visible | visual |
| Gun yaw toward centre | 2-5° (`HipRotation.Y`) | config |
| Visual change across FOV 70-100 setting | coverage stays within ±2 points | screenshots at FOV 70, 80, 90, 100 |

### 5.2 Geometry and rig budgets

| Asset | Triangles | Bones | Textures |
|---|---|---|---|
| First-person arms (both, all layers) | 10-16k total, each MeshPart ≤ 20k | 39: `Root`, per side `upperarm`, `lowerarm`, `lowerarm_twist`, `hand`, 15 finger bones | one 1024² PBR set (Color/Normal/Roughness/Metalness) shared by glove+sleeve; emitter uses a second 512² set if needed |
| Third-person hero (suit + armour) | ≤ 20k per MeshPart, 14-24k total | none of its own: binds to R15 part names | 1024² suit set + 1024² armour set |
| Training frame (dummy) | reuses hero meshes | – | recoloured |

Runtime cost targets (High tier, MicroProfiler in Studio): viewmodel bone update ≤ 0.15 ms/frame;
third-person upper-body IK for 20 visible characters ≤ 0.5 ms/frame; no new per-frame
allocations in hot loops.

### 5.3 Colour and value targets (Kestrel; sRGB, L\* = CIELAB lightness)

Principle (from 3.1): gun and glove sit in **different value bands**; accents small.
The weapon-models spec puts the Kestrel AR body in gunmetal around L\* 18-24.

| Arm part | Base colour (sRGB) | L\* | Roughness | Area of arm pixels |
|---|---|---|---|---|
| Glove back (technical fabric, slight warm grey) | `#4E4A45` (78,74,69) | ≈ 31 | 0.72 | 25-35 % |
| Palm, finger pads (synthetic suede, perforated) | `#2A2A2C` (42,42,44) | ≈ 17 | 0.85 | 10-15 % |
| Knuckle guard (segmented polymer, graphite) | `#3A3E45` (58,62,69) | ≈ 26 | 0.48 | 5-8 % |
| Index/thumb touch tips | `#5A5E66` (90,94,102) | ≈ 39 | 0.6 | ≤ 2 % |
| Sleeve (navy stretch fabric, ribbed top panel) | `#24324F` (36,50,79) | ≈ 21, C\* ≈ 18 | 0.8 | 30-40 % |
| Seam piping | `#9AA0A8` (154,160,168) | ≈ 66 | 0.6 | ≤ 2 % |
| Cuff pull tab (Kestrel gold, muted) | `#B98A3A` (185,138,58) | ≈ 61 | 0.5 | ≤ 3 % |
| Left gate emitter bracer (graphite) | `#30343A` | ≈ 21 | 0.42, metallic 0.6 | left arm only |
| Emitter slot light (cyan) | `#3FD8FF` Neon or emissive mask | – | – | ≤ 2 % |

Checks (H2 review renders, `tools/art/screenshot_metrics.py --region=weapon`): mean chroma of arm
pixels ≤ 12; glove back vs gun body ΔL\* ≥ 7; no arm pixel group brighter than L\* 70 except the
emitter light; pure black (L\* < 5) ≤ 1 % of arm pixels.

These replace the arm colour lines in art-pass T7 (`Glove` → mid grey, `Sleeve` → (0.10,0.11,0.13))
and the `Glove`/`Sleeve` entries of `HeroVisuals.Kestrel.looks` once H2 lands (baked textures win
anyway; the looks remain the fallback tint for weapon-built arms).

### 5.4 Third-person targets

- Proportions: ≈ 7 heads tall in concept (ART_BIBLE), in game on the standard R15 skeleton
  (5.2-5.4 studs). Limbs visibly narrower than Roblox blocks; shoulder width ≤ 1.9 studs incl. pads.
- Silhouette test: at 64 px tall (≈ 50 m at FOV 80, 1080p) Kestrel is identifiable by helmet fin +
  left emitter + back thruster pack (ART_BIBLE rule 1).
- Every armed character holds its weapon with both hands; aim pitch follows `DLAim` within ±5°.
- Zero default-avatar parts visible on any player or dummy when assets are imported.

---

## 6. First-person design

### 6.1 Rig (39 bones, all in weapon design space)

`Root` at the grip origin (weapon root), then per side: `upperarm_X` (stub, starts 0.4 stud
behind the camera plane so it never shows), `lowerarm_X`, `lowerarm_twist_X` (child of
lowerarm at 60 % length, takes 50 % of the hand's roll; sleeve weights blend 0.5 into it),
`hand_X`, fingers `thumb|index|middle|ring|pinky_01..03_X` (from the CC0 rig). X = `l` or `r`.
Names stay the CC0 game-engine names so artist files and retargeting tools work unchanged.

### 6.2 Meshes and layers (H2)

Built on the CC0 base's arm (cut above the elbow) re-posed to the rest grip pose:

1. **Skin** (hidden, kept for baking only).
2. **Glove**: skin surface offset 0.004-0.006 m equivalent (shrinkwrap + solidify), then panel
   cuts: knuckle guard (4 segments, 1.5 mm proud), palm suede panel, perforation pattern baked as
   normal/roughness only, finger-joint creases baked (curvature mask), cuff at the wrist with gold
   pull tab, index/thumb touch tips.
3. **Sleeve**: from mid-forearm to above the elbow, 0.01 m over the skin, diagonal ribbed panel on
   top (baked normal), seam piping (thin tube along a seam curve, real geometry), cuff overlapping
   the glove by 1 cm so no gap appears when the wrist bends.
4. **Signature**: left forearm gate emitter bracer (hard-surface, ≤ 2k tris, weighted 100 % to
   `lowerarm_l` / twist so it stays rigid), cyan slot as a separate `LeftEmitter_Energy` part;
   right forearm thin splint.

Mesh names: `Arms_Glove`, `Arms_Sleeve`, `Arms_Armor`, `Arms_Energy` (one skinned MeshPart per
look; all skinned to the same bone hierarchy inside the model). Markers as today: `Marker_Root`,
`Marker_Front`, `Marker_Top` plus `Marker_RightPalm`, `Marker_LeftPalm` (rest pose).

Exporter rules: limit to 4 influences per vertex, normalise; apply scale; bones with rotation 0 and
scale 1 in rest; root bone without influences; FBX `add_leaf_bones=False`,
`primary_bone_axis='Y'`, `secondary_bone_axis='X'`, `armature_nodetype='NULL'`, embedded textures
(as the weapon pipeline does). Report per-mesh triangles and influence stats in
`assets/models/KestrelArmsV3_report.txt`.

### 6.3 Hand pose library (H2 authors, H3 plays)

Poses are per-bone local rotations exported from Blender to a generated Luau module
`src/shared/Characters/HandPoses.luau` (do not hand-edit; header says which script made it):

| Pose | Hand | Use |
|---|---|---|
| `GripPistol` | right | every gun's pistol grip; index straight along the guard |
| `GripTrigger` | right | index on the trigger (blend 0→1 with `triggerPull`) |
| `Handguard` | left | wrap under a 0.30-0.40 wide guard, thumb along left side |
| `Narrow` | left | narrow shroud (Wisp), fingers closer |
| `Vertical` | left | vertical foregrip |
| `Pump` | left | pump guns |
| `MagGrab` | left | open-then-close on the mag in reloads |
| `Open` | both | relaxed open hand (ability gesture, slap) |
| `Fist` | both | test pose, curl limits |

Curl limits to avoid pinching: phalanx 1 ≤ 75°, phalanx 2 ≤ 90°, phalanx 3 ≤ 60°; add a
`CorrectiveSmooth` pass in Blender for the bake only. Weapons pick their support pose with
`GunplayConfig.Viewmodel.PerWeapon[<id>].LeftHandPose` (default `Handguard`). The weapon-models
builders report the value per weapon; this spec's builders write it into the config.

### 6.4 Runtime: `SkinnedArms` (H3)

New `src/client/Gunplay/SkinnedArms.luau` (engine glue) + pure maths in
`src/shared/Gunplay/ArmIK.luau` and `src/shared/Characters/PoseBlend.luau` (Lune-testable):

- On build: if `DriftlineAssets.Arms.<Legend>` contains skinned MeshParts with `Bone`s, clone it
  into the viewmodel model, align with markers, hide the weapon's own `LeftArm_*`/`RightArm_*`
  parts. Otherwise fall back to today's `HeroArms.apply` (rigid) and then to weapon-built arms.
- Each frame, after the gun pose is final:
  1. **Right hand target** = weapon root × rest offset (right hand never moves off the grip except
     in clips). **Left hand target** = `Marker_LeftHand` with orientation from
     `Marker_LeftHandFwd`/`Marker_LeftHandUp` (weapon-models spec adds them; fallback: gun axes),
     moved by the reload/mag offsets the viewmodel already computes (`leftArmOffset`).
  2. **Two-bone IK** per arm (`ArmIK.solve(shoulder, elbowLen, forearmLen, target, pole)`), shoulder
     points fixed in camera space (`ShoulderRight = (0.55, -0.9, 0.35)`,
     `ShoulderLeft = (-0.45, -0.95, 0.25)` studs, tune), pole vectors down-and-out so elbows never
     enter the view. Soft limit: if the target is out of reach by < 5 %, stretch the lowerarm
     (scale) instead of popping.
  3. **Wrist twist**: 50 % of hand roll to `lowerarm_twist`.
  4. **Fingers**: `PoseBlend.blend({pose = weight})` → per-bone rotations, written to
     `Bone.Transform`. Trigger finger blends `GripPistol`→`GripTrigger` by `triggerPull`.
- All writes use cached `Bone` references; no `FindFirstChild` per frame.
- Debug (Studio only, Workspace attribute `DL_ViewmodelDebug`): draw IK targets, print coverage
  and per-frame cost.

### 6.5 Animation layering (H3, H4)

Keep the existing procedural stack in `Viewmodel.luau` (base, stance, procedural, action, kick,
mechanisms; see `docs/weapons/VIEWMODEL.md`). Add a **clip layer** between "action" and
"procedural": `ClipPlayer` plays data clips on (a) the gun root offset, (b) groups (`Mag`,
`Charge`…) and (c) arm bones; procedural sway/bob/kick still multiply on top. When a clip has a
track for a bone, it overrides IK for that arm with a 0.08 s blend in and out.

Clips are authored in Blender on the same rig (keyframed by script for now, by an animator
later) and exported by `tools/blender/export_clips.py` to `src/shared/Gunplay/Clips/<Weapon>.luau`:
`{ fps = 30, length = s, tracks = { [name] = { times, rotations (quat xyzw), positions } }, events = { {t, "MagOut"}, … } }`.
Events drive sounds (`WeaponEvents`) and the gameplay-independent visuals; **gameplay timing stays
owned by the weapon state machine**: clips are time-scaled to `reloadProgress`.

First clip set (H4, Kestrel AR): `Equip` (0.5 s), `Reload` (tactical), `ReloadEmpty` (with charge
handle), `Inspect` (≈ 3.5 s: turn gun to show left side, thumb over the receiver, back). Keys per
clip ≥ 8, with anticipation, overshoot and settle; fingers re-grip on mag seat.

---

## 7. Third-person design

### 7.1 Hero body (C1, C2)

- Built by `tools/blender/build_kestrel_body.py` on `human_base.py`: CC0 base shaped with targets
  (athletic, light build, ART_BIBLE), **re-posed to the R15 rest pose** (arms straight down, as the
  R15 reference rig in `ReferenceRig.luau`) and scaled so joint positions match `ReferenceRig`
  (the standard body).
- Suit: offset shell over the skin with panelling, reinforcement panels at ribs/inner arms/knees,
  seams following muscle lines (ART_BIBLE "Clothing construction"); armour: rebuilt pieces from
  `build_kestrel_character.py` (helmet with fin and visor, chest plate with slipstream core, back
  thruster pack, left emitter bracer, knee/shin guards) as rigid pieces weighted 100 % to one joint.
- **Skinning to R15 part names**: weights from the CC0 game-engine rig are summed into R15 groups:
  `pelvis`→`LowerTorso`; `spine_01` 50/50 `LowerTorso`/`UpperTorso`; `spine_02/03`, `clavicle_*`
  →`UpperTorso`; `neck_01`,`head`→`Head`; `upperarm`→`*UpperArm`; `lowerarm`→`*LowerArm`; `hand` +
  fingers→`*Hand`; `thigh`→`*UpperLeg`; `calf`→`*LowerLeg`; `foot`,`ball`→`*Foot`; top 4,
  normalised. Joint (bone) names in the FBX are exactly the R15 part names; root `HumanoidRootPart`.
- Meshes: `Body_Suit`, `Body_Armor`, `Body_Accent`, `Body_Energy`, `Body_Visor` (each ≤ 20k tris).
- Runtime (`HeroArmor` gets a skinned path, new helper `HeroBody.luau` in `src/shared/Characters`):
  if the imported hero model contains skinned MeshParts named `Body_*`, clone them **into the
  character Model** (no sub-Model, which would break binding), weld each to `HumanoidRootPart`,
  set `CanCollide/CanQuery/CanTouch = false`, `Massless = true`, hide original parts and
  accessories exactly like today. Rigid `<R15Part>_<Look>` meshes stay as the fallback path.
- Preview: `HeroPreview` (ViewportFrame) must use a `WorldModel` so skinning updates; H0 checks it.

### 7.2 Held weapon and upper body (C4)

- Server mirrors `ledger.equipped` to character attribute **`DLWeapon`** (weapon id or `""`) on
  every change (`Loot/Inventory` and the ledger's equip path). Visual only.
- Every client, for every character in range (≤ 150 studs, max 24 nearest), attaches a third-person
  gun: `<Weapon>_World.fbx` world LOD (`World_<Look>` meshes, ≤ 3k tris, imported to
  `DriftlineAssets.WorldWeapons.<Weapon>`; weapon-models spec task W5) else the viewmodel's `Gun`/`Guard`/`Mag` parts, scaled ×0.85, welded to
  `RightHand` at the grip, non-colliding, non-queryable, `CastShadow` on High+ only.
- Upper-body hold pose in `CharacterPresentation` (new layer "WeaponHold"): Waist/Shoulders/Elbows/
  Wrists solved with a 2-bone IK per arm on Motor6D.Transform so the right hand sits on the grip and
  the left on `Marker_LeftHand`; gun held at chest height, pitched by `DLAim`; sprint pose = gun
  lowered 35° and rotated across the chest (like the first-person sprint pose); downed = no weapon.
  Legs keep the default locomotion. Blend 0.15 s on equip/holster.
- Hitboxes are welded to limbs and follow; arm hitboxes move slightly in front of the torso. This
  matches how the reference game's hitboxes follow animation; the Body zone damage is unchanged.
  Builder reports any hit-registration difference in `docs/COMBAT_TEST_MATRIX.md` cases.

### 7.3 Decision D1: standard Driftline body (C3)

Today players keep their avatar's body scales; hitboxes are sized from each limb
(`Hitboxes.luau`), so a large avatar has larger hitboxes, and skinned hero meshes would stretch
with each avatar's proportions. Recommended: **every player spawns with the standard R15 body
(scales 1.0, default proportions) when a match or the range loads**, set on the server
(`StarterPlayer.LoadCharacterAppearance = false` or a server-applied `HumanoidDescription` with
fixed scales). Effect: equal hitboxes for everyone, hero meshes fit exactly. The player's own
avatar clothes are not shown anyway once a hero is imported. **The person decides** (the
coordinator posts the card). **Decided: yes (person, 2026-12-13).** C3 can start any time.

### 7.4 Dummies (C5)

The firing-range spec (`firing-range.md` 7.2, task FR-B) owns `TrainingFrame.dress(model, tier)` /
`setTier` and its palette (frame grey armour, dark suit, **tier colour** on visor and chest plate,
tier 0 = hazard orange) and already absorbed art-pass T4. C5 only **adds a skinned path** to that
helper: if `DriftlineAssets.Characters.Kestrel` contains `Body_*` skinned meshes, dress with
`HeroBody` and recolour with FR-B's palette (`SurfaceAppearance.Color` tint, energy off); otherwise
FR-B's behaviour is untouched. C5 waits for FR-B and C2. Dummies never hold weapons.

---

## 8. Asset pipeline, import and upload steps

### 8.1 Scripts (all run in the container with `uv venv -p 3.11` + `uv pip install bpy`)

| Script | Output |
|---|---|
| `tools/blender/fetch_cc0_base.py` | clones MPFB2 at the pinned commit into `tools/blender/.cache/mpfb2` (git-ignored), checks `LICENSE.ASSETS.md` contains "CC0" |
| `tools/blender/human_base.py` | library: `load_base(targets: dict)`, `build_rig()`, `apply_targets()`, `repose(pose)`, `cut_region(bones, keep_threshold)`, `rebind_to_r15()`, `limit_weights(4)`, `export_skinned_fbx()` |
| `tools/blender/build_kestrel_arms_v3.py` | `assets/models/KestrelArmsV3.fbx`, report, renders in `assets/renders/hands/` (9 shots incl. 70° hip view with the Kestrel AR), `src/shared/Characters/HandPoses.luau` |
| `tools/blender/build_kestrel_body.py` | `assets/models/KestrelBody.fbx`, report, renders in `assets/renders/characters/` |
| `tools/blender/export_clips.py` | `src/shared/Gunplay/Clips/<Weapon>.luau` from actions in a `.blend` or from a script-defined key list |

Never commit the MPFB clone, `.blend` files over 20 MB, or reference-game images. Add
`tools/blender/.cache/` to `.gitignore`. Credit line in `docs/characters/ART_BIBLE.md`:
"Base anatomy from MakeHuman/MPFB2 assets, CC0" (not required by CC0, good practice).

### 8.2 Studio import steps for the person (added to `docs/ASSET_IMPORT.md`, Dutch summary in the PR)

The person has Studio MCP and a Remote Control import thread ("Import Driftline into Roblox
Studio"); builders hand these steps to that thread.

1. **Arms**: Import 3D → `assets/models/KestrelArmsV3.fbx`, *Rig General*: rig type **Custom**,
   keep bones; Merge Meshes **off**; Import Only As Model **on**. Rename the model `Kestrel` and
   place in `ReplicatedStorage.DriftlineAssets.Arms` (replacing the old one; keep the old one as
   `Kestrel_v2` in `ServerStorage` for rollback).
2. **Body**: Import 3D → `assets/models/KestrelBody.fbx`, rig type **R15**/Custom per H0 result,
   Merge Meshes off. Place as `ReplicatedStorage.DriftlineAssets.Characters.Kestrel` (old rigid set
   to `ServerStorage` as `Kestrel_v2`).
3. Play solo, take the screenshots of section 11. No uploads, no Open Cloud key needed.

### 8.3 Open Cloud (optional, not needed now)

If later we want uploaded animations instead of Luau clips, an Open Cloud API key with
`asset:write` lets a script upload `.rbxm` KeyframeSequences as Animation assets (20 MB/call). The
person creates the key; never commit it.

### 8.4 Upgrade path for real artists

An artist works in Blender on `KestrelArmsV3.blend`/`KestrelBody.blend` (same bone names), or in
Studio's Animation Editor on the imported arms rig; a Studio command-bar snippet (H4 writes it,
`tools/studio/keyframes_to_luau.lua`) prints a `KeyframeSequence` as the clip-module format so
hand-keyed clips land in the repo without uploads.

---

## 9. Server authority and security

Everything here is visual and client-side, except: (1) `DLWeapon` character attribute (server
writes, from the ledger; never trusted back), (2) standard body (server applies on spawn). No new
remotes. Visual parts never collide or get queried (`CanQuery = false`), so hit validation and
lag compensation (`HitValidation`, `LagCompensation`) are unchanged; hitboxes stay the separate
limb boxes.

---

## 10. Config (new and changed)

```lua
-- GunplayConfig.Viewmodel
Fov = { Reference = 70, Compensate = true, RescaleStep = 0.01 },
Ik = {
	ShoulderRight = Vector3.new(0.55, -0.9, 0.35),
	ShoulderLeft = Vector3.new(-0.45, -0.95, 0.25),
	PoleRight = Vector3.new(0.6, -1, 0.3), PoleLeft = Vector3.new(-0.6, -1, 0.2),
	MaxStretch = 0.05, ClipBlend = 0.08,
},
PerWeapon = { Kestrel = { LeftHandPose = "Handguard" }, Wisp = { LeftHandPose = "Narrow" }, Breaker = { LeftHandPose = "Pump" } },
-- HipOffset / HipRotation: retuned in H3 to meet section 5.1 (report final values)

-- PresentationConfig
WeaponHold = { Enabled = true, Range = 150, MaxCharacters = 24, BlendTime = 0.15, SprintLower = 35, GunScale = 0.85 },
```

---

## 11. Acceptance criteria (judged on Studio screenshots, 1920×1080, High tier)

Screenshots taken by the person (or the Studio import thread) with `PhotoCams` where possible:

1. **Hip, standing, Kestrel AR, FOV 80**: hands read as gloved human hands (knuckles, thumb, wrapped
   fingers visible); coverage 16-22 %; muzzle and support hand inside the 5.1 windows.
2. **Same at FOV 70 and 100**: coverage within ±2 points of shot 1; no visible stretch at 100.
3. **ADS**: sight centred, support hand visible below the sight, no arm intersecting the sight
   picture.
4. **Reload (mid, mag out)**: left hand open around the mag; fingers re-close on seat.
5. **Inspect**: gun turned, glove detail (knuckle guard, suede palm, gold tab, emitter) readable.
6. **Sprint**: gun lowered and rotated, arms pump, no forearm clipping into the camera.
7. **Value check**: `screenshot_metrics.py --region=weapon` on shot 1: arm chroma ≤ 12, glove vs gun
   ΔL\* ≥ 7 (measure on a crop if needed).
8. **Third person** (orbit camera / second Studio client): Kestrel shows as the skinned body, no
   default-avatar part visible, holds the AR with both hands, aims up/down with the player;
   sprinting lowers the gun.
9. **Silhouette**: a 64 px tall crop of Kestrel is identifiable (person's judgement).
10. **Dummies** in the firing range show the skinned training-frame body in FR-B's tier colours; damage,
    health bars, TTK readout unchanged.
11. **Fallbacks**: removing `DriftlineAssets.Arms.Kestrel` or `.Characters.Kestrel` brings back the
    previous look with no errors in the output window.
12. MicroProfiler: viewmodel ≤ 0.15 ms, WeaponHold ≤ 0.5 ms with 20 characters.

---

## 12. Test plan

Lune (`tests/specs/*.spec.luau`, pure modules only):

- `ArmIK.spec`: reachable target → hand within 1e-4 studs; unreachable by 3 % → stretch ≤
  `MaxStretch`; elbow always on the pole side; no NaN at zero-length or colinear input.
- `PoseBlend.spec`: weights normalise; single pose returns exact rotations; blend of identical poses
  is that pose; unknown bone names ignored.
- `ViewmodelFov.spec` (pure maths in `src/shared/Gunplay/ViewmodelFov.luau`): `scale(80, 70)` =
  tan 40°/tan 35° ≈ 1.198; screen position of a point equals the reference projection within 1e-6
  for x, y at the anchor depth; ADS aim point invariant.
- `ClipPlayer.spec`: sampling at keys returns keys; slerp midpoints unit-length; events fire once
  per crossing including when `dt` skips over them; time-scaling to `reloadProgress`.
- `Characters.spec` additions: `HeroBody.plan()` (pure part of the apply step) keeps body part
  sizes/CFrames/CanCollide/CanQuery unchanged and puts skinned parts directly under the character
  Model; `DLWeapon` attribute mirrors the ledger (server test with the mock).
- Coverage rasteriser (`ViewmodelDebug.coverage` maths in shared): a full-screen quad = 1.0, empty = 0,
  a quarter-screen box = 0.25 ± 0.02.

Smoke (`tools/luau-smoke`): extend `smoke_viewmodel.luau` so the skinned path runs every state at
30/60/144 FPS with identical bone transforms at the same timestamps.

Blender (container, in the PR): review renders + reports (triangles per mesh, bones, max influences
= 4, weight sums = 1 ± 1e-3, no unweighted vertices).

---

## 13. Tasks and build prompts (paste one per builder thread)

Common header for every prompt:

> You are a builder for Driftline (repo gamebrentnl-sys/Driftline). Read
> `docs/specs/hands-and-characters.md` fully, plus `docs/specs/README.md` (shared rules) and the
> files named in your task. Follow the spec; when reality differs (engine behaviour, missing
> markers, budgets), **stop and report the deviation in your thread instead of guessing**. One PR,
> CI green (stylua twice on new files, selene, rojo build, Lune tests, luau-lsp), then merge into
> main. Update `docs/specs/README.md` status, `docs/tracking/MASTER_BACKLOG.md`, `CHANGELOG.md`.
> Reply to the person in Dutch, short; put Studio steps in `docs/ASSET_IMPORT.md` and list them in
> your final message. Original content only.

**H0, engine spike (Sonnet).**
> Build two tiny FBX test assets with bpy in the container: (a) `assets/models/spikes/SkinTestArms.fbx`:
> a 3-bone bent tube (Root > a > b) skinned, and (b) `assets/models/spikes/SkinTestBody.fbx`: a
> body-shaped mesh skinned to joints named exactly `HumanoidRootPart, LowerTorso, UpperTorso, Head,
> LeftUpperArm, LeftLowerArm, LeftHand, RightUpperArm, RightLowerArm, RightHand, LeftUpperLeg,
> LeftLowerLeg, LeftFoot, RightUpperLeg, RightLowerLeg, RightFoot` in R15 rest positions from
> `ReferenceRig.luau`. Add a Studio-only test script `src/client/Dev/SkinSpike.client.luau`
> (Workspace attribute `DL_SkinSpike`): clones (a) under the camera and writes `Bone.Transform`
> every frame (wave); clones (b)'s skinned parts into the local character Model, welded to
> HumanoidRootPart, and checks that walking/jumping deform it; also calls `Model:ScaleTo(1.2)` on
> (a) and checks bones scale; also puts (b) in a ViewportFrame WorldModel. Write the person's
> 10-minute check in `docs/specs/hands-and-characters.md` section 14 (results table) and send the
> steps to the Studio import thread via the coordinator. Record results (works / fails + screenshot)
> in that table. This decides the import rig type for C1.

**H1, CC0 base pipeline (Opus recommended).**
> Write `tools/blender/fetch_cc0_base.py` and `tools/blender/human_base.py` (section 8.1). Start from
> `tools/blender/spikes/cc0_hand_proof.py`. Joint positions from the `joint-*` cube groups in
> base.obj (centroid; matches the MPFB `CUBE` strategy) with `default_position` as fallback; targets
> applied from `.target.gz` (index + delta lines, decimetres, Y-up; verify format against MPFB's
> `targetservice.py`). Provide: macro targets (gender 0.5, muscle 0.65, weight 0.45, height to the
> standard body), `repose()` to the R15 rest pose and to the first-person rest grip pose,
> `rebind_to_r15()` (mapping in 7.1), `limit_weights(4)`, skinned FBX export (6.2 rules). Deliver
> review renders of the full body (front/side/back, R15 rest) and of a posed fist + grip, and a
> report of joint positions vs `ReferenceRig.luau` (max error ≤ 0.02 stud after scaling).
> Pure-Python helpers must not need bpy so a `pytest`-free self-check can run with `python -I`.

**H2, Kestrel arms v3 + hand poses (Opus recommended).**
> Using `human_base.py`, build `tools/blender/build_kestrel_arms_v3.py` per section 6 (rig 6.1,
> layers 6.2, colours 5.3, poses 6.3) with the PBR bake pipeline (`driftline_pbr.py`). Generate
> `src/shared/Characters/HandPoses.luau`. Renders: 9 shots incl. a 70° vertical, 16:9 hip view
> holding the current Kestrel AR FBX (from `assets/models/Kestrel.fbx`), and close-ups of each pose.
> Run `tools/art/screenshot_metrics.py --region=weapon` on the hip render and report section 5.3
> checks. Update `docs/VIEWMODEL_ARMS.md` to v3 (skinned arms, bones, markers incl.
> `Marker_LeftHandFwd/Up` from the weapon FBX, LeftHandPose) and `docs/characters/GLOVES_AND_SLEEVES.md`
> Kestrel values. Add the Studio import step (8.2 step 1).

**H3, runtime arms + FOV (Sonnet).**
> Implement section 6.4 and 5.1: `src/shared/Gunplay/ArmIK.luau`, `src/shared/Characters/PoseBlend.luau`,
> `src/shared/Gunplay/ViewmodelFov.luau`, `src/client/Gunplay/SkinnedArms.luau`, debug coverage
> tool; integrate in `Viewmodel.luau`/`HeroArms.luau` keeping both fallbacks; config in section 10.
> Retune `HipOffset`/`HipRotation` per weapon so the 5.1 targets hold (use the coverage tool's maths
> in a Lune test with the Kestrel marker positions, and ask the person for the shot-1/2 screenshots
> at the end). Tests in section 12. Measure cost in the smoke runner and report.

**H4, clip system + first clips (Sonnet).**
> Implement `src/shared/Gunplay/ClipPlayer.luau` (pure sampler, quaternion slerp, events),
> `tools/blender/export_clips.py`, the clip layer in `Viewmodel.luau` (6.5) and
> `tools/studio/keyframes_to_luau.lua`. Author the Kestrel AR clips `Equip`, `Reload`, `ReloadEmpty`,
> `Inspect` as scripted keys in a `tools/blender/clips_kestrel_ar.py` (≥ 8 keys each, anticipation,
> overshoot, settle, finger re-grip), time-scaled to the state machine's reload progress. Render a
> contact sheet of each clip (6 frames) for review. Do not change gameplay timings.

**C1, Kestrel body v3 (Opus recommended).**
> Using `human_base.py`, build `tools/blender/build_kestrel_body.py` per section 7.1 (suit, rebuilt
> armour from `build_kestrel_character.py` shapes, R15-name skinning, `Body_*` meshes, PBR bake).
> Use the import rig type the H0 results table says. Renders: front/3-4/back/side + a 64 px
> silhouette strip next to the current rigid set. Report tris per mesh, influence stats, joint
> error vs ReferenceRig. Add the Studio import step (8.2 step 2).

**C2, HeroBody runtime (Sonnet).**
> Implement `src/shared/Characters/HeroBody.luau` and the skinned path in `HeroArmor.luau`
> (section 7.1), including `HeroPreview` WorldModel support; keep the rigid path as fallback. Tests
> in section 12. No change to body part sizes, hitboxes, collisions.

**C3, standard body (Sonnet, after decision D1).**
> Implement 7.3 on the server: every character spawns with the standard R15 body (scales 1.0);
> document in `docs/characters/ART_BIBLE.md`; Lune test that `Hitboxes` sizes are identical for two
> mock avatars after the change.

**C4, held weapon + WeaponHold (Sonnet).**
> Implement 7.2: server `DLWeapon` mirror from the ledger, client third-person gun (world LOD or
> viewmodel fallback), `WeaponHold` layer in `CharacterPresentation.luau` with 2-bone IK on
> Motor6D.Transform, sprint and downed handling, range/count limits. Update
> `docs/COMBAT_TEST_MATRIX.md` with a hit-registration check while holding.

**C5, skinned training frame (Sonnet, after FR-B and C2).**
> Implement 7.4: add the HeroBody path to `src/shared/Characters/TrainingFrame.luau` (built by
> firing-range FR-B) keeping its API (`dress(model, tier)`, `setTier`) and palette; FR-B's path stays
> the fallback. Tests: dressing changes no body part size, CFrame, CanCollide, CanQuery; setTier only
> recolours.

Phase 2 (not now, spec on request): **C6** custom third-person locomotion clips (rifle idle, walk,
run, sprint, crouch walk, slide, jump/fall/land) via `ClipPlayer` on Motor6D.Transform; **H5/C7**
Lumen and Halden arms/bodies from the same scripts; finger bones in third person (Advanced R15).

---

## 14. H0 results (filled in by the H0 builder)

**Test assets and script (on main):** `assets/models/spikes/SkinTestArms.fbx`, `SkinTestBody.fbx`
(built by `tools/blender/spikes/skin_spike.py`), `src/client/Dev/SkinSpike.client.luau`.
No Roblox upload is needed (local Studio import only).

**The 10-minute check (done by the Studio import thread via MCP):**

1. `git pull` main, `rojo build -o Driftline.rbxl` / sync, open the place in Studio.
2. Asset Manager > Bulk Import (or Home > Import 3D) both FBX files one at a time.
   First try rig type **R15** for SkinTestBody and **Custom** for SkinTestArms (else default).
   Put each resulting Model in `ReplicatedStorage.DriftlineAssets.Spikes` (create the folders)
   named exactly `SkinTestArms` and `SkinTestBody`.
   Note in the table what the importer produced (class tree, Bone count): the script prints
   `[SkinSpike] structure_*` lines.
3. Set attribute `DL_SkinSpike = true` on Workspace (Properties > Attributes, or MCP), press Play.
4. Wait 10 s without touching anything, then walk around and jump for 8 s. Read the Output window
   (`[SkinSpike]` lines) or the Workspace attributes `DL_SkinSpike_arms`, `_scale`, `_body`, `_viewport`.
5. Take screenshots: (a) arms in front of the camera while they wave (the tube must bend, not slide
   as a rigid block), (b) the character in third person (zoom out) mid-stride and mid-jump: the box
   body must follow the legs/arms (the default body is made invisible), (c) the bottom-left
   ViewportFrame (legs swing, left arm raises, the skinned body follows).
6. Fill the table below with PASS/FAIL, importer class tree, rig type, and link the screenshots.
   If the body does not follow in (b), retry the import with rig type **Custom**, then report to the
   coordinator: C1 then needs bones driven by script (fallback in section 7.1).

| Check | Result | Notes |
|---|---|---|
| Skinned arms under the camera deform with `Bone.Transform` | **PASS** | bones move every frame (Studio import thread, 2026-12-13) |
| `Model:ScaleTo` scales bones with the mesh | **PASS** | ratio exactly 1.2 |
| Body skinned to R15 names inside the character follows walk/jump | **PASS with rig type Custom**, FAIL with R15 | Custom: Model > MeshPart with 16 Bones inside + InitialPoses + AnimationController; the leg bone follows the hip Motor6D exactly; deleting the Bones was not needed. R15: the importer parents the bones under HumanoidRootPart, 0 bones reach the mesh, body stays rigid |
| Same body in a ViewportFrame WorldModel | **PASS** (Custom) | fails like the character with the R15 import |

**Decision for C1/C2:** import skinned bodies with rig type **Custom** and keep the Bones.

### 14b. H2 results (Kestrel arms v3, filled in by the H2 builder)

Built by `tools/blender/build_kestrel_arms_v3.py`; numbers in `assets/models/KestrelArmsV3_report.txt`,
renders in `assets/renders/hands/kestrel_v3_*.png`, conventions in `docs/VIEWMODEL_ARMS.md` (v3).

- Rig 39 bones as 6.1; meshes `Arms_Glove` / `Arms_Sleeve` / `Arms_Armor` / `Arms_Energy`, 15.9k
  tris total, max 4 influences, FBX round trip OK. Panel colours of the baked texture land on the
  5.3 table (median L* within the tolerance for every panel).
- Deviations, reported instead of guessed:
  1. **Bind pose = the Kestrel AR hold**, not a neutral hand: right `GripPistol`, left `Handguard`
     with the palm at Kestrel's `Marker_LeftHand`. `HandPoses` stores every pose relative to it
     (rest poses are identity), so the arms look right even before H3 drives fingers.
  2. **IK shoulder points in section 10 are unreachable** with anatomical arm lengths (left hand
     about 3.3 studs from `ShoulderLeft`, arm 1.71 studs long). H3 should derive the shoulder points
     from `Marker_<Side>Shoulder` (bind pose) through the hip pose instead of stretching.
  3. **Framing:** with today's `HipOffset (0.68, -0.66, -1.5)` gun + arms cover about 9 % at 70°.
     Proposal for H3: `HipOffset ≈ (0.95, -0.31, -1.10)` (HipRotation unchanged) gives about 19 %
     with the muzzle at 60 % / 55 %; the support hand then sits at about 64 % x / 65 % y, a bit above
     the 70-85 % y window, which H3 can settle with HipRotation pitch.
  4. **Glove vs gun ΔL\*:** measured against the current Kestrel v2 gun (blue body, L\* ≈ 25 in
     albedo) the glove back (L\* ≈ 31) is only ~6 above; W1's gunmetal body (L\* 18-24) restores
     ≥ 7. Arm chroma on the lit hip view ≈ 9.6 (≤ 12).
  5. Knuckle guards and the emitter bracer are rigid on `hand_X` / `lowerarm_twist_X`; the sleeve
     ends are closed above the elbow so no open tube shows if the IK brings the upper arm into view.
- Not verified in Studio yet (needs H3): that bone-local frames survive the Custom-rig import so the
  `HandPoses` quaternions apply as `Bone.Transform` unchanged (check with `Fist`).

### 14c. H3 results (skinned arms runtime, filled in by the H3 builder)

Code: `ArmIK`, `PoseBlend`, `ViewmodelFov`, `ViewCoverage` (shared, Lune-tested in
`tests/specs/ArmRuntime.spec.luau`), `SkinnedArms` + `ViewmodelDebug` (client), hooks in
`Viewmodel.luau`/`ViewmodelLooks.luau`. Studio checks: `docs/qa/STUDIO_TEST_CHECKLIST.md` section 13.

- Final `HipOffset (0.95, -0.40, -1.10)`, `HipRotation (1, 3, -3)` unchanged; numbers per FOV in
  `docs/VIEWMODEL_ARMS.md`. Silhouette coverage 17.1-18.6 % at FOV 70-100 (target 16-22, +-2 holds);
  muzzle x 58-60 / y 55-57 inside its window. **Deviation:** support hand y is 66-68 %, 2-3 points
  under the 70-85 % window: muzzle y <= 58 and support hand y >= 70 cannot both hold on this gun
  (the two points are 11 points apart), so the muzzle window won.
- Deviations from 6.4: (1) shoulders/elbows/wrists come from the arms' own markers, config has only
  pole fallbacks; (2) no stretching: an unreachable target stops short; (3) only rotations are
  written to `Bone.Transform`; (4) FOV kicks are not followed (`Fov.TrackKick`), spec fallback;
  (5) FOV scale is uniform about a pivot (not the spec's "scale about the root") to keep the depth error
  small; dynamic reload offsets are scaled by the same factor so the hand stays on the magazine.
- Not verified in Studio: bone-local frames after the Custom-rig import (Fist check), the Wisp/Breaker
  look with the new hip pose, cost of `ScaleTo` during FOV changes (settings only, no per-frame calls).
- Measured here: `tools/luau-smoke/smoke_viewmodel.luau` runs the skinned path (right arm identity,
  left arm moves on reload, FOV scale 1.198 at base FOV 80); `tools/blender/viewmodel_framing.py`
  reproduces the framing numbers on the real FBX meshes.

### 14d. H4 results (clip system, filled in by the H4 builder)

Code: `ClipPlayer` (pure, `tests/specs/Clips.spec.luau`), clip layer in `Viewmodel.luau`, bone override in
`SkinnedArms`, `Shared.Gunplay.Clips` registry + generated `Clips/KestrelAR.luau`; authoring
`tools/blender/clips_kestrel_ar.py` + `export_clips.py`, Studio converter `tools/studio/keyframes_to_luau.lua`.
Details: `docs/weapons/VIEWMODEL.md` section Clips. Contact sheets: `assets/renders/hands/clips/*.png`.

- Clips: Equip 0.5 s, Reload 2.3 s, ReloadEmpty 3.0 s, Inspect 3.5 s (= TacticalReload / EmptyReload of the
  Kestrel config); 8-18 authored keys each, baked at 30 fps and thinned. Anticipation (gun dips and the hand
  lets go of the guard before the reach), overshoot (equip rises past the hold, return settles), fingers
  open on the reach, close on the grab, re-grip after the seat; empty reload adds grab, pull and snap of the
  charging handle.
- Deviations: (1) the playhead is `progress * length` (spec: "time-scaled to reloadProgress"); (2) there is
  an extra `LeftHand` track (palm target) so rigid arms still follow the clip; (3) clip files are flat arrays
  (`positions = {x,y,z,..}`, `rotations = {x,y,z,w,..}`) instead of arrays of tables; (4) the magazine travels
  0.8 studs (procedural: 1.1) to stay in view with the new hip pose; (5) contact sheets show the bare skin
  arms (not the glove meshes); (6) events are only delivered to `Viewmodel.onClipEvent`, no sound is wired.
- Not verified in Studio: that bone-local frames match (Fist check first), how the clip arm looks with the
  real glove mesh, the equip against the lowered pose of other systems (mantle).

---

## 15. Open decisions

- **D1** standard body (7.3): **yes** (person, 2026-12-13).
- Opus for H1, H2, C1: **yes** (person, 2026-12-13).
- Commissioned artist/animator (route D): not now; revisit after Kestrel v3 is seen in Studio.

## Sources

- 80.lv, "Apex Legends' Main Problem at Launch Was Its Success" (first-person animation hand-keyed): https://80.lv/articles/apex-legends-main-problem-at-launch-was-its-success
- Adobe Substance 3D magazine, "Apex Legends – Texturing the Battle Royale Phenomenon of 2019": https://www.adobe.com/products/substance3d/magazine/apex-legends-texturing-battle-royale-phenomenon-2019.html
- Respawn viewmodel animator listing: https://www.showbizjobs.com/jobs/respawn-senior-viewmodel-animator-apex-legends--in-vancouver/jid-eozj25
- FOV conversion: https://mouse-sensitivity.com/forums/topic/8052-apex-legends-fov-issue
- Roblox modeling specifications: https://create.roblox.com/docs/art/modeling/specifications
- Roblox character body specifications: https://create.roblox.com/docs/avatar/character-bodies/specifications
- Roblox rigging and skinning: https://create.roblox.com/docs/art/modeling/rigging
- Roblox skinning (bone lookup rules): https://roblox.github.io/avatar-evolution/skinning
- Bone API: https://create.roblox.com/docs/reference/engine/classes/Bone
- Inverse kinematics / IKControl: https://create.roblox.com/docs/en-us/animation/inverse-kinematics
- KeyframeSequence in live games (Studio-only registration): https://devforum.roblox.com/t/create-animations-from-keyframesequences-in-live-games/2222384
- Open Cloud assets usage guide: https://create.roblox.com/docs/cloud/guides/usage-assets
- Open Cloud more asset types (2025-10-23): https://devforum.roblox.com/t/open-cloud-upload-support-for-more-asset-types/4022082
- Avatar Auto-Setup production release: https://devforum.roblox.com/t/avatar-auto-setup-production-release/3294214
- MPFB2 repository (CC0 assets): https://github.com/makehumancommunity/mpfb2
- MakeHuman licence page: https://static.makehumancommunity.org/about/license.html
- CG Channel on MPFB 2: https://www.cgchannel.com/2025/03/check-out-open-source-blender-character-generation-plugin-mpfb-2
- Marketplace viewmodel example: https://builtbybit.com/resources/hyper-realistic-viewmodel-rigged.117042/
- Fiverr examples: https://fiverr.com/arttie1/create-first-person-hand-and-arm-models-for-fps-games , https://fiverr.com/nomnomshark/create-smooth-roblox-fps-animations-for-your-roblox-game
