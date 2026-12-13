# HUD screenshot QA (spec 12, task U8)

Status: **not run yet**. Needs Studio on the person's PC (Remote Control session with the Studio MCP). Claude cannot play Studio from the cloud.

## How to run
1. Open `C:\Users\Zeldr\Driftline\Driftline.rbxl` after syncing main (`rojo build`/serve as usual). Play (F5). Menu closed, defaults for all settings.
2. Resolutions (Studio Device emulator, custom size): 1280x720, 1920x1080, 2560x1440; shots 1 and 3 also at 844x390 (Compact).
3. Shots (spec 10.2): (1) range, bright sky; (2) Coil Station control room, purple shield, Kestrel half magazine; (3) F6 debug match: minimap, ring panel, compass with two pings, counters, kill feed 3 lines, two squad cards; (4) shield break + health chip, damage numbers on a dummy; (5) ultimate READY + tactical cooling; (6) empty magazine and low reserve; (7) loot prompt on an Epic item, then a heal (use bar); (8) downed self and downed squad card.
4. Save PNGs to `/mnt/project-files/hud/shots/<resolution>/shotN.png` (not into the repo).
5. Run `python tools/art/screenshot_metrics.py --region=hud <files> --json`.
6. Fill the table below. Ask the person to confirm readability for shots 1 and 3.

## Pass criteria
(a) no overlap with Roblox top-bar buttons or other HUD elements; (b) every word readable at 100 % zoom; (c) no debug text with defaults; (d) no empty boxes; (e) shield, health, ammo and ultimate readable in under a second; (f) HUD <= 18 % of pixels at 1080p, caption cap height >= 11 px, label >= 13 px.

Metrics (`--region=hud`; p50 / p95 / dark / bright / flat / chroma / loud), 2026-12-13, shots in `/mnt/project-files/hud_<res>_shotN.png`. Capture is capped at 1080p, so 1440p equals the 1080p layout.

| Shot | 720p | 1080p / 1440p | 844 Compact | Notes |
|---|---|---|---|---|
| 1 range, bright sky | 68.7/76.1/11.0/0.3/61.2/10.8/0 | about the same | 56.4/74.4/10.6/0.2/70.2/10.2/0.2 | person confirms readability |
| 2 Coil Station, purple shield | 21.1/94.9/48.4/8.0/14.9/13.1/8.1 | about the same | not taken | |
| 3 F6 debug match | 76.9/92.1/8.1/38.9/23.6/10.3/0 | not taken | 70.3/90.6/9.5/34.5/36.0/11.0/0.2 | incomplete (no counters/feed lines) |
| 4 damage | 56.9/67.5/12.3/0.1/72.3/36.7/23.5 | not taken | not taken | bug 1 below |
| 5 ultimate ready | 40.5/83.1/10.3/15.1/19.7/11.3/0 | not taken | not taken | |
| 6 empty mag | 15.5/76.9/56.5/1.7/10.4/7.4/0.4 | not taken | not taken | "server refused empty" fixed in PR 140 |
| 7 loot + heal | 35.6/97.1/27.7/11.3/26.3/30.3/20.2 | not taken | not taken | bug 2 below |
| 8 downed | missing (needs a squad) | | | |

## Bugs found and fixed (PR for this table)
1. Health bar looked full while health dropped (ring ticks): the damage chip hold was reset on every tick so it never drained and covered the fill. Now only the first hit of a burst holds the chip, and the chip drains faster the larger the gap (health and shield).
2. Field Kit use bar hidden under the loot prompt: the loot prompt hides while something is being used. Loot beams are less opaque (0.78) so the rarity glow is not as loud.
3. 844x390 consumable slots hidden: by design (touch has no keys 4-7, `Consumables` is not in the Compact layout). "KESTR" cut off was before PR 140/141; recheck in the next capture.
4. K console OFF button not taking clicks: range code (spec 08 builder), not touched here.

## Things to look at first (known risks)
- Fonts Teko/Rajdhani/Barlow: weights unverified in Studio (`UiTheme.FallbackFonts` flag if one fails to load).
- Icon atlas uploaded (rbxassetid://124410876102256, moderation "Reviewing" at upload): check that icons show and are not blank squares; set `IconAtlas.AtlasId = ""` to go back to line art.
- F4 debug labels off by default; kill feed killer/weapon/headshot (PR 117) only seen in a debug match.

## Early findings (Studio session, 2026-12-13) and fixes
- Capture is capped at 1920x1080: the "2560x1440" shots are the 1080p layout scaled.
- 844x390: thumbstick covered the vitals, jump button the weapon panel. Compact lift is now 90 px left / 130 px right (left limited by the squad cards vs the area line; a bigger lift needs the squad cards moved, follow-up).
- 1280x720: "KESTREL" under the class tag, "WAITING FOR PLAYERS" cut. Class tag placement uses TextBounds, player name hides without room, lobby status plate is 360 wide.
- "server refused 1 x empty" no longer shows (empty magazine is not a refusal).
- Follow-up: in Compact the squad cards and comms feed moved to the top, right of the minimap (below the lobby status in the lobby), and the vitals lift is 150 px so the thumbstick no longer covers them. PC layout unchanged.
