# HUD and interface

All HUD code lives in `src/client/Hud/` plus the three system HUDs that use it:
`Gunplay/GunplayHud.luau`, `Abilities/AbilityHud.luau`, `Match/MatchHud.luau`.
Tunables: `src/shared/Hud/HudConfig.luau`.

## Layout (1080p design, scales with screen height)

| Where | What | File |
| --- | --- | --- |
| Top left | Minimap (real map, turns with you), ring status, current area | `Hud/Minimap`, `Match/MatchHud` |
| Top centre | Compass with heading, "entering <area>" banner | `Hud/Compass`, `Match/MatchHud` |
| Top right | Squads left, players alive, feed | `Match/MatchHud` |
| Bottom left | Legend name, class, passive; shield cells and health bar | `Abilities/AbilityHud`, `Hud/Vitals` |
| Bottom centre | Tactical (Q) and ultimate (Z) with icons, charges, cooldowns | `Abilities/AbilityHud`, `Hud/Icons` |
| Bottom right | Weapon slots, magazine / reserve, fire mode | `Hud/WeaponPanel` |
| Centre | Crosshair, hitmarkers, damage arcs, reload, kill text | `Gunplay/GunplayHud` |
| F3 | Developer overlay (movement, FPS, frame time, ping) | `Movement/DebugHud` |

## How the minimap works

The client reads every part inside `Workspace.DriftlineArena` once and draws its
top-down footprint as a flat frame, shaded by height (ground dark, hills mid,
buildings light). Each frame only the whole map layer is moved and turned, so it is
cheap and copies nothing from the 3D scene. It rebuilds itself 2 s after parts are
added or removed. Leave a part off the map with the attribute
`DriftlineMinimapIgnore = true` or the CollectionService tag `DriftlineDecor`.

Outside the match map the minimap switches to a **zone** when you stand in one
(`HudConfig.Minimap.Zones`: Coil Station at a closer zoom with roofs left out, and the
map slice). Anywhere else (the lobby course) it hides.

Area names come from folders with the attributes `DriftlinePoi` (name) and
`DriftlinePoiPosition` (Vector3), set by `server/Match/Arena.luau`.

The minimap only shows what the old one did: you, your squad, the ring, the next ring
and the drop ship. Enemies are never drawn.

## Player settings (LocalPlayer attributes)

| Attribute | Type | Effect |
| --- | --- | --- |
| `DL_UiScale` | number (0.7-1.3) | HUD size |
| `DL_ReducedFlashes` | bool | calmer hit flashes, no low-health pulse, no ready pulse |
| `DL_MinimapRotate` | bool | false = north-up minimap |
| `DL_ShowCompass` | bool | false hides the compass |
| `DL_FrontendEndScreen` | bool | set by the frontend while its own end screen shows |

## Engine notes

- Slanted bars and the turning minimap rely on Roblox clipping rotated descendants
  (live since 2026, `StarterGui.ClipsDescendantsSupportsRotation`). If a place turns
  that off, bars fall back to rectangles and the minimap stays north-up.
- Icons are drawn from thin frames (no uploaded images), so no asset IDs are needed.

## Menu (L = legends, P = settings)

`src/client/Menu/`: `Menu.luau` (one shared menu with LEGENDS, ARSENAL and SETTINGS
tabs), `MenuKit.luau` (buttons, toggles, sliders, pickers; mouse, touch and gamepad),
`Settings.luau` (every setting, its default and what it changes). `MenuMain.client.luau`
binds P / gamepad Select; L and D-pad up still open LEGENDS through the ability system.

- LEGENDS: legend list, passive / tactical / ultimate with icons, cooldowns and class
  perks, and Play (same server request as the old debug screen). Studio-only test
  tools (ultimate accelerant, reset cooldowns) stay at the bottom of the list.
- ARSENAL: the three loadout weapons with stat bars (damage, fire rate, damage per
  second, magazine, reload, headshot) compared with each other.
- SETTINGS: HUD size, rotating minimap, compass, field of view (applied to
  `MovementConfig.BaseFieldOfView`, used by the camera and aiming), reduce flashes,
  reduce camera motion (head bob / tilt / landing dip at 20%), reduce cinematic
  cameras. Audio volumes appear when `Shared.Audio.AudioSettings` exists; a graphics
  preset picker appears when `Shared.Graphics.GraphicsQuality.SupportsPlayerChoice` is
  true. Settings last for the session; they are not saved between visits yet.
- When the frontend's `Frontend/Stage` module exists, browsing a legend shows it on
  the 3D stage and ARSENAL gets an Inspect button.

## U0 quick wins (spec 12)

- Scale is `clamp(min(x / 1920, y / 1080), 0.80, 2.0)` (`HudStyle.scaleFor`, `HudConfig.MinScale/MaxScale`).
- `Ui/CoreUi` switches off the Roblox player list, health, backpack, emotes, self view, capture buttons and
  avatar switcher (chat stays), retrying until the core scripts are ready.
- The top-left column (minimap, status panel, area label) starts below the Roblox top bar
  (`GuiService.TopbarInset`), see `MatchHud.columnTop`.
- Counters (squads left / alive) show only in a match once the server has published the numbers.
- The permanent hint line in `AbilityHud` is gone (context hints in `MatchHud` stay).
- World text: the server no longer makes BillboardGuis for Lookdev, InteriorPoi or MapSlice POIs. It tags
  anchors `DriftlineWorldSign` (attr `WorldSignText`) or `DriftlineDebugLabel` (attrs `DebugLabelText`,
  `DebugLabelRange`); `Ui/WorldText` draws them. Debug labels are off by default; F4 (Studio, place owner or
  `DriftlineDeveloper`) toggles `DL_DebugLabels`. FiringRange, TestRange and Greybox still own their labels (spec 08).

## U1 foundation (spec 12)

Shared design system, used by every later HUD task and the main lobby:

- `src/shared/Ui/UiTheme.luau`: type scale (Teko/Rajdhani/Barlow via `UiTheme.font`, `FallbackFonts` flag), colours, spacing, plate styles, motion, `Layer` (DisplayOrder) table, contrast helpers.
- `src/shared/Ui/HudLayout.luau`: pure layout (`compute`, `validate`); tested at 1600x900 to 3440x1440, Compact and TenFoot.
- `src/client/Ui/`: `UiScale` (one scale), `SafeArea` (top bar band), `Plate`, `HudVisibility` (one place that hides the HUD), `Motion` (reduced-motion aware), `Toast`, `ProgressBar`.
- `HudStyle` and `Brand` keep their exported names but read from UiTheme. `HudStyle.screenGui` uses UiScale, `DeviceSafeInsets` and registers HUD layers with HudVisibility. Callers pass `UiTheme.Layer.*`.

## U2 icons (spec 12)

- 66 original SVGs in `assets/ui/icons/` (written by `tools/ui/make_icon_svgs.py`; weapon silhouettes are drawn by hand, not traced).
- `python3 tools/ui/build_icon_atlas.py` builds `assets/ui/build/hud_icons.png` (1024x1024, 16x16 cells), `contact_sheet.png` and `src/shared/Ui/IconAtlas.luau` (keeps `AtlasId`).
- `Ui/Icon.new(parent, id, size, color)` draws an atlas cell, or the Frame line art from `Hud/Icons` while `IconAtlas.AtlasId` is empty.
- Upload (one time): Studio, Asset Manager, Import `assets/ui/build/hud_icons.png`, Copy ID, set `IconAtlas.AtlasId = "rbxassetid://<id>"`. Or `tools/ui/upload_image.py` with `ROBLOX_API_KEY` + `ROBLOX_USER_ID` in the environment.

## U3 bottom left and centre (spec 12)

- `Ui/HudRects` is the live layout (HudLayout over the current canvas, safe area, preset and LayoutState); modules call `HudRects.get(id)`, `HudRects.setState`, `HudRects.Changed`.
- Vitals: 300 px bars with 12 degree slant, 3 px cell gaps, capacity outline in tier colour, top highlight, NO ARMOR caption, white shield-break flash, optional numbers (`DL_VitalsNumbers`).
- AbilityHud: Portrait (passive icon, class edge, armor tier pips), name row, Tactical and Ultimate plates with cut corner, key chips (`DL_ButtonHints`), 40-segment charge ring, READY/ACTIVE text, shake on refusal; refusals use `Ui/Toast`.
- SquadCards: 280 x 46 cards, mini shield cells, state icons, downed tint, ult-ready diamond. PingFeed uses the CommsFeed rect.
- Not done in U3: heal preview segment on the health bar (needs the heal system's timing), Path2D ring (segment ring used), weapons/consumables (U4).

## U4 bottom right and crosshair (spec 12)

- `Hud/WeaponPanel`: WeaponCard (ammo-type edge, fire-mode chip + key, ammo glyph and reserve, fixed-width magazine count, magazine bar; low/empty/reloading/no-reserve/infinite states) and WeaponTabs.
- `Loot/InventoryHud`: consumables (keys 4-7) moved to the Consumables rect as 48 px plates with icon, key chip and count; Ordnance plate (Frag count, no key yet since G is ping); pickup feed in the PickupFeed rect; loot toasts use `Ui/Toast`.
- `Gunplay/GunplayHud`: tick thickness follows the UI scale, hitmarker colours from UiTheme (body TextPrimary, head Warn, kill Danger), `shield_break` glyph above the crosshair, damage numbers in the Numeral face with an Ink stroke, `DL_DamageNumbers` = Stacking (default) / Floating / Both / Off. The centre "[R] RELOAD" text is gone (the WeaponCard shows RELOAD); the reload progress bar under the crosshair stays.

## U5 top of the screen (spec 12)

- `Match/MatchHud`: RingPanel (ring state + timer, progress bar, damage per tick, outside-ring distance with Danger edge), AreaLine, LobbyStatus (lobby only), Counters (squads left, your kills, number punch), KillFeed (`addKill({ killer, victim, weaponId, kind })`, plain `addFeed(text)` kept; "was eliminated"/"was taken by the ring" lines are turned into kill lines), one banner at a time with a queue (area entries are dropped when anything else waits), SkydiveReadout chips. Everything is placed from `HudRects` and `HudRects.setState({ inMatch, mapShown, skydiving })`.
- `Hud/Compass`: gradient tape, 5/15 degree ticks, cardinals (N in Accent), Accent caret and heading chip, ping icons with distance, clamped to the tape edge; ring chevron to the nearest safe point (`setRingMarker`). The width follows the layout (`resize`).
- `Hud/Minimap`: frame, ticks, N marker and your arrow use the new tokens; the renderer is untouched.
- Setting: `DL_KillFeed` (false hides the feed).

## U6 centre: prompts, use bar, world markers (spec 12, 7.9)
- `Ui/Prompt.luau` is the one interaction prompt: key cap, action (`Label`), object (`BodySmall`), optional item icon, 3 px rarity edge and rarity name, hold bar (3 px Accent). `DL_PromptStyle = Compact` shows key + action only (setting row comes in U7). `Hud/Prompts` (every ProximityPrompt, in a BillboardGui) and `Loot/LootScanner` (placed at the `Prompt` rect, centre + 110) both build it. Behaviour, keys and server calls are unchanged.
- `Ui/ProgressBar.luau` is the one use bar. `set(verb, kind, fraction, secondsLeft)` / `hide()` drive it by hand: `InventoryHud` (heals and shields: Success, others TextPrimary) and `DownedHud` (reviving and being revived: Accent). A use that ends early flashes Danger and fades.
- World markers: `Nameplates` (Caption name with Ink stroke, `caret_down` icon, distance in `NumeralS`), `PingMarkers` (atlas icons via `Icon.new(parent, atlasId, size, color, lineArtId)`, Caption label, `NumeralS` distance) and the `DownedHud` markers (Caption, token colours).
- Item to icon mapping for the loot prompt lives in `LootScanner.iconFor`. Attachments use `tier_pip` until they have an icon.

## U7 settings and accessibility (spec 12, section 9)
- New menu rows (Interface and Accessibility sections of `Menu/Settings.luau`): HUD size 80-125 %, `DL_HudOpacity` 60-100 %, `DL_ButtonHints`, `DL_VitalsNumbers`, `DL_KillFeed`, `DL_DamageNumbers` (Stacking/Floating/Both/Off), `DL_PromptStyle` (Default/Compact), `DL_ColorblindMode` (Off/Protanopia/Deuteranopia/Tritanopia). `DL_DebugLabels` stays out of the menu (F4, developer only).
- `UiTheme.Colorblind[mode]` holds the sets (Squad, Danger, DangerText, Success, Ammo); `UiTheme.applyColorblind(mode)` swaps them in place. `UiMain.client` applies it on start and when the attribute changes. Modules that read `UiTheme.Color` while drawing (nameplates, squad cards, ammo colours on the next weapon change) pick it up on their next draw; a few cached colours only change after the element is rebuilt (known limit).
- `DL_HudOpacity` is live: every `Plate` carries the tag `DriftlinePlate` and `Plate.refreshAll()` runs when the attribute changes.
- Numerals (`NumeralS` to `Display`) get a `UITextSizeConstraint` named `NumeralCap` at 1.15x so a large Roblox text size preference cannot blow them up.
- Not done: ping enemy colour in the colour-blind set (ping system owns `PingColors`), key chips on elements other than the ability plates honour `DL_ButtonHints` only partly (AbilityHud).

## Layout fixes (2026-12-14)

Found in a 1473 x 785 Studio window, in the dropship as jumpmaster. Causes and rules that came out of it:

- **Everything on screen has a rect in `HudLayout`.** The drop panel, the bleed-out panel, the ship / skydive hint and the Studio debug hint (F6 / F7) used to place themselves with their own offsets, so the layout could not keep them apart. They are now `DropPanel`, `Bleedout`, `ContextHint` and `DebugHint`, driven by the layout state keys `dropRows`, `downed` and `debugHint`.
- **Bottom centre is one stack**, built upwards: `UltimateLabel`, `Ultimate` (plus the space the charge ring needs, `HudLayout.Bleed`), `Toast`, `HintRow`, `Bleedout`, `DropPanel`, `ContextHint`, `SkydiveReadout`. The ultimate percentage used to hang below the safe area.
- **Never build an offset from `TextBounds` or `AbsoluteSize`.** Those are screen pixels, offsets are canvas pixels; they only agree at scale 1. That is what put the class tag over the legend name. Use a `UIListLayout` (name row, fire-mode chip and its key).
- **Small windows shrink the HUD instead of colliding.** `UiScale.compute` lowers the scale (to `HudConfig.FitFloorScale` at most) when the window cannot give the layout a 1600 x 900 canvas.
- Fists: the weapon card hides the ammo number, glyph and bar and shows a MELEE chip. Consumable cells are 56 px (`HudLayout.ConsumableCell`).
- `tests/specs/HudLayout.spec.luau` checks every state at twelve window sizes, three user scales and both top-bar cases.
