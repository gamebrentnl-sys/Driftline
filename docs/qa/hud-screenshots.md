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

| Shot | 720p | 1080p | 1440p | Compact | Notes |
|---|---|---|---|---|---|
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |
| 4 | | | | | |
| 5 | | | | | |
| 6 | | | | | |
| 7 | | | | | |
| 8 | | | | | |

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
