# Art baseline and photo mode

Measured before the visual art pass (`docs/specs/visual-art-pass.md`, section 4.1) on the first
Studio screenshots of the Coil Station (2026-12-13).

| Shot / region | L* p50 | dark % (L*<20) | bright % (L*>80) | chroma mean | loud % (C*>45) |
|---|---|---|---|---|---|
| 1 reactor+AR / world | 58.1 | 16.7 | 28.7 | 33.9 | 20.8 |
| 2 wide / world | 61.2 | 13.8 | 30.9 | 47.8 | 41.8 (yellow door in foreground) |
| 1 / weapon | 5.5 | 67.3 | 3.6 | 22.5 | 22.6 |
| 2 / weapon | 26.2 | 43.3 | 2.6 | 30.1 | 25.1 |

## Targets (photo-mode shots, region `full`, High tier, 1920x1080)

| Metric | Interior target | Hard fail |
|---|---|---|
| L* p50 | 24-38 | > 45 or < 15 |
| L* p95 | >= 80 | < 70 |
| dark_share | 30-50 % | < 22 % or > 65 % |
| bright_share | 4-14 % | > 20 % |
| chroma_mean | <= 14 | > 20 |
| loud_share | <= 7 % (reactor shot <= 12 %) | > 15 % |

## How to take the 5 shots (Windows, Studio)

1. Press Play in Studio. Make the Studio window 1920x1080 if you can (View > Viewport size).
2. Set graphics to High (press `[` until the readout shows `Graphics: High`).
3. Walk onto the blue "TO COIL STATION" pad behind the spawn and wait until the hall has loaded.
4. Press `\` (backslash). The camera jumps to shot 1 (`corridor`), the HUD and weapon hide, and
   the shot name shows in the top right for 1 second. Wait for the name to fade.
5. Take a screenshot (Win+Shift+S, or Roblox's own screenshot button). Save it in a folder
   `shots` as `01_corridor.png`.
6. Press `\` again for the next shot: `hall_entry`, `reactor`, `catwalk`, `control_room`. A sixth
   press returns to the normal camera.
7. Run the value checker (needs Python with Pillow and numpy: `pip install pillow numpy`):

```
python tools/art/screenshot_metrics.py shots/*.png --region=full
```

Compare the numbers with the targets above. Photo mode only exists in Studio (it is not
available on live servers). Shots are defined in `src/shared/Graphics/PhotoCams.luau`; a new
location adds its own set there.
