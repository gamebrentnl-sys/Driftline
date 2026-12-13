# Art direction

**One line:** premium futuristic industrial sci-fi with grounded military tech, in the style of
the reference (Apex-like) but entirely our own content: no copied models, textures, characters,
names, icons or layouts.

## Look
- Stylized realism. Clean, chunky hard-surface shapes with lots of medium detail (panels, seams,
  bolts, trims, pipes, cables). No flat surface bigger than a few studs without a break.
- Materials read as real: painted steel (dielectric paint, metal only where worn), brushed
  aluminum, raw steel, polymer, rubber, concrete, fabric. Maintained but used: wear at edges,
  grime in seams, never dirt everywhere. TTK-level texture detail is the bar for close range.

## Color
(Rules from `docs/specs/visual-art-pass.md` section 5; values in `SciFiKit.Colors`.)
- Structure: at least 85 % of surfaces are near-neutral (chroma C* < 10): painted steel at L* 30-45,
  floors L* 22-24, concrete L* ~49. No blue-tinted floors, no checkerboard.
- Colour lives in light and in a few accents, not in surfaces. Accents together stay at 5-8 % of a
  frame: muted orange/rust (door-wall band, door trims, hazard stripes at the reactor), energy blue
  (reactor, coils, a few status lights). At most two loud accent colours visible in any shot.
- The loud kick-plate band is used on one wall per room (the door wall); other walls use `Steel`.
- Light colour: cool work light (~6500 K) for overhead pools, warm practicals (~3000 K) at doors,
  desks and under the catwalk, energy blue only from the reactor and coils (`SciFiKit.LightColors`).
- Signage panels (`OffWhite`) stay under 3 % of a frame. Glasshouse may still use green/cyan.

## Light
- Every light has a visible source (fixture, strip, coil, screen). A real light sits next to
  each glowing part. Few shadow-casting lights; most strip lights are fill.
- Bloom only on real emitters. Contrast, not darkness: shadows readable, never black.

## Readability rules
- Players must stand out from backgrounds on every preset. Combat feedback is identical on
  all presets. No depth of field in gameplay.
