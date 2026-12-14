# Driftline development

## Official art direction

- The six images currently supplied in `C:/Users/Zeldr/Driftline/ArtDirection/`
  (`Driftline_ Kestrel at Sallow Coast-1.png`,
  `Driftline Kestrel Character Concept Sheet-2.png`,
  `DRIFTLINE_ Kestrel Character Design Board-3.png`,
  `Driftline_ Sallow Coast Lobby-4.png`,
  `DRIFTLINE Tactical Loot Collection-5.png`, and
  `Driftline Coastal Practice Range-6.png`) are the authoritative visual targets.
  Inspect the actual images before changing character, weapon, lobby, range,
  loot, or UI art.
  If they are absent, request them; do not infer their details from filenames.
- Match composition, anatomy, silhouette, geometry, material response, lighting,
  color distribution, equipment construction, and UI hierarchy as closely as
  Roblox permits. Incidental numbers and ability text in concept art do not
  override the game's existing configuration.
- Kestrel is the first production priority. Preserve her abilities and hitboxes.
  Build believable adult anatomy, real clothing and accessory geometry, UVs,
  and PBR textures. Do not replace a missing reference with a procedural humanoid.
- Avoid primitive weapon assemblies, generic glowing platforms, flat illustrated
  environments, overly saturated or plastic materials, gradient-heavy UI,
  excessive bloom, and unrelated procedural decoration.
- For each major art asset, inspect a Blender render, compare it with the matching
  reference, correct the largest visible mismatch, then inspect an actual Roblox
  screenshot. Keep the comparison and provenance with the asset. A passing build
  does not establish visual acceptance; the user decides when the art is ready.
- Use original or appropriately licensed free resources. Do not use ripped game
  assets, invent Roblox asset IDs, purchase resources, or upload private project
  files to external services without authorization.

- Keep movement, damage, cooldowns, networking and server collision authoritative. Cosmetic meshes are non-queryable, non-touching and non-colliding.
- Edit Rojo source under src. Preserve Studio-owned DriftlineAssets, Terrain, imports and animation IDs in a separate saved place. Check the place and branch before connecting. Never sync a review project to the production place.
- Use original or licensed art. Record provenance, scale, maps, budget, render and Studio status. Keep imported meshes ahead of previews. Do not copy other games' assets.
- Review Kelvin-9 at matched camera, FOV, quality and exposure. Compare plain and graded frames. Reject crushed shadows, clipping, indistinct silhouettes or unreadable UI. Gate wider rollout on a real Studio review.
- Keep local commits and backups. No uploads, publishing, live data writes, purchases, pushes or merges without authorization.
- Build with Rojo and run the Lune suite and security checks. Record gaps and next steps in docs/tracking/ASTRA.md.
- Keep development focused on Proving Yard until explicit user approval. Restrict experimental gameplay to training and preserve Battle Royale behavior. See docs/tracking/PRACTICE.md.
