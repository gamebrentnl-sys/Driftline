# First-person gloves and sleeves, per hero

Status: **design spec**. Colors and materials are live data in
`src/shared/Characters/HeroVisuals.luau` (`looks.Glove`, `looks.Sleeve`, `looks.Armor`), so the
viewmodel can re-skin today. Character-specific hand/forearm *meshes* exist only where this
page says "mesh: built".

## Shared rules (all heroes)

- The hands are the most-looked-at asset in the game. Keep them readable against every map palette:
  gloves are never the same value as the weapon body; a contrast step of at least ~25% luminance.
- Glove = hand and wrist cuff. Sleeve = forearm fabric up to the elbow. Armor = rigid parts on the
  forearm (bracer, emitter, wrist computer). The viewmodel looks `Glove`, `Sleeve`, `Armor` map 1:1.
- Silhouette over detail: each hero gets one unmistakable forearm feature visible at hip fire
  (listed as "signature" below), so you know who you play from the arms alone.
- No fingerless gloves on the trigger hand (index finger reads poorly at 70-90 FOV).
- Emissive (Neon) parts on the arms stay under ~3% of screen area at hip fire and never sit in
  the sight line, so they don't bloom over the reticle.
- Mesh convention (agreed with the weapons thread, see `docs/VIEWMODEL_ARMS.md` when it lands):
  Model `ReplicatedStorage.DriftlineAssets.Arms.<LegendId>` with MeshParts `RightHand_*`,
  `RightForearm_*`, `LeftHand_*`, `LeftForearm_*` and markers `Marker_RightPalm`,
  `Marker_RightPalmFwd`, `Marker_RightPalmUp` (same for Left). Neutral rifle grip pose.

## Kestrel (Crosswind) - Mobility / Skirmisher

Values from spec 10 section 5.3 (arms v3; gun and glove in different value bands, accents small).
Baked into `assets/models/KestrelArmsV3.fbx` by `tools/blender/build_kestrel_arms_v3.py`; measured
per panel in `assets/models/KestrelArmsV3_report.txt`.

| Part | Colour (sRGB) | L* | Roughness |
| --- | --- | --- | --- |
| Glove back: technical fabric, slight warm grey, fine weave | `#4E4A45` | ~31 | 0.72 |
| Palm and finger pads: synthetic suede, perforated grip pads | `#2A2A2C` | ~17 | 0.85 |
| Knuckle guard: 4 segmented graphite polymer plates | `#3A3E45` | ~26 | 0.48 |
| Index and thumb touch tips | `#5A5E66` | ~39 | 0.6 |
| Cuff band (neoprene, under the sleeve hem) | `#3A3E45` | ~26 | 0.62 |
| Sleeve: navy stretch fabric, diagonal ribbed top panel | `#24324F` | ~21 | 0.8 |
| Seam piping along the ribbed panel | `#9AA0A8` | ~66 | 0.6 |
| Cuff pull tab and emitter fin (Kestrel gold, muted) | `#B98A3A` | ~61 | 0.5 |
| Left gate-emitter bracer (graphite, part metal) | `#30343A` | ~21 | 0.42, metallic 0.6 |
| Emitter slot light | `#3FD8FF` Neon | - | - |

- Signature: **left forearm "gate emitter"**, a slim graphite bracer on the side the player sees,
  with a swept gold fin on its outer edge and a cyan slot light (it projects Crosswind Gate).
  Right forearm: a thin aerodynamic splint only, so the right side stays clean.
- Mesh: third-person bracers built (see `KESTREL.md`); first-person arms **v3 built** (skinned,
  finger bones, `docs/VIEWMODEL_ARMS.md`). The v2 rigid set (`KestrelArms.fbx`) stays as fallback.

## Lumen (Fathom) - Recon

- Glove: black neoprene `#121619`, rubber, wrist seal ring in brass `#B98A4B`, webbed-looking
  reinforcement lines between fingers (no actual webbing).
- Sleeve: abyss teal `#0E3B45` wetsuit sleeve with taped seams.
- Signature: right wrist **sonar puck**, a round brass housing with a biolume `#6FFFE0` ring
  that pulses when Sonar Dart is ready.

## Halden (Drydock) - Controller

- Glove: oiled brown leather `#5B4A3A` work glove, reinforced palm patch, visible stitching,
  hazard amber `#F2A93B` tag on the cuff.
- Sleeve: canvas `#8C7B62` rolled once at the elbow, frayed edge.
- Signature: left forearm **anchor winch**, a chunky plum `#4A3A5C` diamond-plate gauntlet with a
  violet `#AA78DC` coil.

## Concept heroes (not playable)

| Hero | Glove | Sleeve | Signature forearm piece |
| --- | --- | --- | --- |
| Corvane (Breachline) | Gunmetal `#3A3D42` leather with steel knuckle bar | Olive `#4B4F3A` ripstop | Right wrist charge-launcher rail, ember `#FF7A3D` igniter light |
| Tamsin (Suture) | Linen-white `#E6E1D6` nitrile-look glove | Slate `#2F3A40` | Left forearm injector cartridge carousel, mint `#9CFFC0` vials |
| Garrow (Pavise) | Iron `#24272B` heavy padded glove | Tan `#A88B64` | Thick bastion bracer `#3C4A5A` with amber `#FFB547` warning strip |
| Juno (Patchwork) | Charcoal `#202226`, mismatched fingertips (one hi-vis `#D8F23A`) | Denim `#2C3E66` with sewn patches `#C75B2A` | Wrist deck with a fold-out magenta `#E4409B` screen |
| Wren (Hollow) | Pitch `#111317` thin leather, matte | Bruise `#3B2A44` | Hidden-blade-free (no knives); a slim mirrored cuff `#8A8F96` that shimmers `#C9D6FF` while masked |
| Ottoline (Lodestar) | Walnut `#5A3B26` leather driving glove | Cream `#EFE6D2` | Cobalt `#2450B8` magnet coil gauntlet with orange `#FF5A2E` coil windings |
