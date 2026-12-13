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

- Glove: graphite `#2B2F36` technical fabric, synthetic-suede palm with perforated grip pads;
  segmented low-profile knuckle guard in graphite polymer `#2E3238`; gold `#F0B03C` pull tab at the
  cuff. Index and thumb tips thin touch-sensitive (slightly lighter `#3A3F47`).
- Sleeve: navy `#1B2A4A` stretch fabric, tight cut, diagonal ribbed panel on the top of the
  forearm (airflow motif), seam piping in bone `#D9DEE5`.
- Armor / signature: **left forearm "gate emitter"**, a slim graphite bracer with a swept-back
  fin and a cyan `#3FD8FF` slot light (it projects Crosswind Gate). Right forearm: a thin
  aerodynamic splint only, so the right side stays clean.
- Mesh: third-person bracers built (see `KESTREL.md`); first-person arm meshes: planned.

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
