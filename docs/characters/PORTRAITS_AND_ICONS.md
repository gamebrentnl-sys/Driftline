# Character select portraits, nameplates and ability icons (spec for the UI)

Status: **spec only**. No portrait or icon images exist yet; they need an artist or rendered
captures of the finished in-game models (renders of the real model, not paintovers that look
better than the game). Until then the UI should show the hero's name, role and `uiAccent` color
(`Shared.Characters.HeroVisuals`), never a fake image.

## Portraits

- **Full-body preview**: 3D, the actual in-game character model on a turntable in a ViewportFrame
  (when the hero's armor is imported, clone `DriftlineAssets.Characters.<Id>` onto an R15 dummy
  with `HeroArmor.apply`). Neutral studio light: cool key from front-left, warm rim from back-right.
- **Select portrait (2D)**: 512 x 640 px PNG, transparent background, bust from mid-chest up,
  three-quarter view, head at the upper third. One signature element may break the frame edge
  (Kestrel: crest fin; Lumen: sonar fan; Halden: winch arm).
- **Small icon**: 128 x 128 px, head and shoulders, same angle, readable as a silhouette.
- Lighting rule: the energy color lights the face/visor from below or the side; no colored rim
  light that changes the hero's palette.

## Nameplates

Angular plate, 7:2 ratio, dark `#0E1116` at 85% opacity, one slanted cut on the right edge. Hero
name in caps, callsign small above it, role icon left, `uiAccent` 3 px bar along the bottom.

## Role indicators

Five class marks, single-color, 64 px grid, 4 px stroke, square caps, 15-degree slants (the
house angle): Assault = forward chevron with a bar; Skirmisher = two offset gust strokes; Recon =
open eye arc with a dot; Support = two hands-free interlocking brackets; Controller = square with
an anchor notch. Color = class color from `Shared.Abilities.Classes`.

## Ability icons (all heroes)

- 128 x 128 px master, exported at 64 and 32; white on transparent (the UI tints them).
- Built on a 32-unit grid, 2-unit stroke at 32 px, no gradients, no text, no glow baked in.
- Passive in a hexagon-free **rounded-square outline**, tactical in a **square with one cut
  corner**, ultimate in a **diamond**, so the slot is readable from the frame shape.
- One idea per icon, readable at 32 px. Motifs per hero are listed in `ROSTER.md`.
- States the UI draws (not baked in the icon): ready (100% white), cooling down (35% white +
  radial wipe), active (tinted with the hero's energy color), unavailable (outline only).

## Bios

The text for each hero (personality, background, faction) is in `ROSTER.md`. For the UI use one
line tagline (from `Legends.tagline` for playable heroes) plus three short paragraphs at most.
