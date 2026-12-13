# 12 · HUD and interface: an AAA-grade design system

Status: ready for builders · Author: spec thread (Opus) · Written 2026-12-13 from `main` at `f0017a9`
Builders: Sonnet, one thread per task in section 12. Builders follow this spec and report
deviations in their PR instead of guessing.
Depends on: nothing new. Coordinates with spec 08 firing range (PR 77, range labels and the range
stats strip) and the main-lobby spec thread (reuses the tokens defined here).

---

## 0. TL;DR for builders

The HUD has the right pieces in roughly the right corners, but it reads as a prototype. The
person's Studio screenshot (1480 × 780 window, 13 Dec) shows why:

1. **Everything is too small.** All HUD ScreenGuis scale by `viewportHeight / 1080`. In a 780 px
   window that is 0.72, so the 11-13 px captions the code uses become 8-9 px on screen. Unreadable.
2. **No hierarchy.** About 20 different text sizes (11 to 76) with no scale behind them, one font
   (Titillium Web) for numbers, labels and names alike, mostly in a dim grey.
3. **Weak backing.** Panels are 62 % transparent; over a bright sky the dim text has a contrast
   of about 2:1.
4. **Roblox core UI collides with ours.** The top-bar buttons cover the top-left status panel;
   the Roblox capture buttons float on the right; Tab also opens the Roblox player list.
5. **Debug text in the world.** Server-made BillboardGuis ("50 m · Blue 75", "LOOKDEV AREA",
   "STAND HERE ...") are always on, overlap each other and sit on top of the HUD.
6. **Flat elements.** Shield/health bars without a backing plate, highlight or capacity outline;
   tiny ability icons; an always-on grey hint line; counters showing without numbers in the lobby.

This spec gives Driftline one design system (tokens, fonts, safe area, scaling, plates, icons,
motion), then specifies every HUD element with exact layout, states and animation, and splits the
work into nine PR-sized tasks with ready-to-paste build prompts (section 13).

**Build order:** U0 (quick wins, alone) → U1 (foundation) and U2 (icon pipeline) in parallel →
U3, U4, U5, U6 (corners; two at a time) → U7 (settings + accessibility) → U8 (screenshot QA).
U9 (full-screen menus) is listed but optional for v1.

---

## 1. Goal and feel

The player should read their state in a glance without looking away from the crosshair, exactly
like the reference game: **corners hold state, the centre holds feedback, the top holds the
world.** Everything is quiet until something changes, then it moves once, clearly, and settles.

Feel words: *dense, crisp, confident, quiet.* Dark translucent plates with hard edges, one
condensed numeral face, uppercase labels, colour only where it means something (shield tier,
rarity, ammo type, squad slot, danger). No glow on text, no rounded pills, no bouncy motion.

Original content only (project rule 3): Driftline names, our own icons, our own fonts (Roblox
library fonts), our own palette. The **information design** (what sits where, what the bars
mean) follows the genre and the reference; the **artwork** does not copy it.

---

## 2. Research: how the reference HUD works

Confidence: **S** = sourced, **O** = observed in play (well known, stable across seasons; no single
citable page), **I** = inference. Do not commit reference screenshots (project rule from the art
pass); the person may compare locally.

### 2.1 Layout per region

| Region | Reference behaviour | Conf. | Driftline decision |
|---|---|---|---|
| Top left | Square minimap that rotates with the player; ring status (round, "ring closing" timer with a thin progress bar) directly under it. The map is large; players complain it takes space ([EA forum][ea-hudsize]). | O / S | Keep minimap top left, 240 px; ring panel under it; **below the Roblox top bar** (sec. 5.3). |
| Top centre | Heading compass with degree numbers, cardinal letters, a heading readout, and ping markers on the tape. | O | Compass 600 px, ping icons on the tape, ring-direction marker when you are outside. |
| Centre-top | Big centred announcements: ring closing, kill leader, champion squad. Players argue both ways about their size ([EA forum][ea-ring]). | S | Banner zone under the compass, max 2 lines, 2.6 s, smaller than the reference. |
| Top right | Squads-left counter with your kill count; kill-leader marker; the kill feed ("obituaries") under it, which can be turned off ([EA accessibility][ea-able]). | S / O | Counter chips + kill feed; setting `DL_KillFeed`. |
| Bottom left | Your squad mates (name, small shield and health bars, status) stacked above your own block: portrait, name, segmented shield bar over a health bar; tactical ability icon next to it; heal item and skill icons sit next to the bars ([gamepressure][gp]). | S / O | Same structure (sec. 7.4-7.6). |
| Bottom centre | Ultimate icon with percentage charge, READY state. | O | Ultimate block, ring-style charge (sec. 7.7). |
| Bottom right | Equipped weapons (active one large, with attachments) and ammo; grenade slot next to the weapon bar ([gamepressure][gp]). | S | Weapon card + slot tabs + ordnance and consumable slots (sec. 7.8). |
| Centre | Crosshair, hitmarkers, damage numbers at the target, shield-break icon in the crosshair, incoming-damage indicators, interaction prompts below centre. | S / O | Kept in GunplayHud, restyled with tokens (sec. 7.9). |

### 2.2 Combat feedback facts

| Fact | Source | Use |
|---|---|---|
| Damage numbers: **Stacking** (one running total, default), **Floating** (one per hit), **Both**, **Off**. | [EA accessibility][ea-able], [HyperX][hx] (the two disagree on which is default; EA's own page says Stacking) | Setting `DL_DamageNumbers` with these four values, default Stacking. GunplayHud already stacks. |
| Number colour = target's armor tier; headshots always gold-yellow; red once you hit health. | [HyperX][hx] | Same rule, our tier colours (sec. 4.2). Headshot = `Warn` + 2 px larger. |
| Crosshair damage feedback: default = X plus a shield-level icon; options X only, off. | [EA accessibility][ea-able] | Shield-break glyph in the crosshair (tier colour); setting later if asked. |
| Incoming damage feedback: 3D (default), 2D, both. | [EA accessibility][ea-able] | We have 2D arcs; 3D is out of scope. |
| Interact prompt style: Default or Compact. Button hints on/off. Ping opacity: default or Faded. | [EA accessibility][ea-able] | `DL_ButtonHints` (on), `DL_PromptStyle` (Default/Compact). Ping opacity already exists as `DL_PingScale`-style settings in the ping system; not repeated. |
| Colour-blind modes: protanopia, deuteranopia, tritanopia (friend/foe colours). | [EA accessibility][ea-able] | `DL_ColorblindMode` (sec. 9); shapes back up every colour. |
| No HUD scale option in the reference; players ask for one. | [EA forum][ea-hudsize] | We keep `DL_UiScale` (0.8-1.25). |

### 2.3 Shields, tiers and gear (information the HUD must carry)

- Body shield tiers absorb 50 / 75 / 100 / 100 (+perk) / 125; tiers named Common, Rare, Epic,
  Legendary, Mythic ([wiki: Gear][wiki-gear]). Evo levels 50 → 75 → 100 → 125 by damage dealt
  ([wiki: Evo Shield][wiki-evo]). Driftline uses `GunplayConfig.ShieldTiers` 0-5 with the same
  capacities; the bar is drawn as **25-point cells**, so cell count = capacity / 25 (2-5 cells).
- Backpack levels change slot count (12/14/16) and knockdown shields exist in the reference; in
  Driftline only armor and backpack exist (`ItemCatalog.Kinds`). The HUD shows armor tier on
  the bar; backpack lives in the inventory screen only.

### 2.4 Readability research

| Fact | Source | Rule we take |
|---|---|---|
| Minimum text height (ascender to descender) at 1080p: **18 px on PC**, 26 px on console/TV; 36/52 at 4K. | [XAG 101][xag101] | Nothing a player must read below design size 15 (Roblox `TextSize` is the line box; Teko/Rajdhani caps at 15 measure ~11 px cap height). Primary readouts ≥ 18. TV (`ViewportDisplaySize.Large`) multiplies by 1.25. |
| Players can raise Roblox's text size (Medium → Largest); it rescales every non-`TextScaled` label; layouts with fixed boxes break. `UITextSizeConstraint` caps it; `TextScaled` ignores it. | [Roblox accessibility][rbx-a11y], [DevForum][rbx-textscale] | Labels use `AutomaticSize`; only numerals in fixed boxes get a `UITextSizeConstraint` (max = 1.15 × design size). Never `TextScaled` in the HUD. |
| `GuiService.PreferredTransparency` (0-1): multiply every background transparency by it. `GuiService.ReducedMotionEnabled`. | [Roblox accessibility][rbx-a11y], [GuiService][rbx-gs] | Plate builder multiplies; motion helper snaps when either Roblox's or our `DL_ReducedMotion` is on. |
| > 5 % of players are colour blind; never use colour alone. | [Roblox accessibility][rbx-a11y] | Every colour-coded state also has a shape or glyph (tier pips, ammo glyph, rarity corner). |

### 2.5 Roblox engine facts used (checked 2026-12-13)

| Fact | Source | Consequence |
|---|---|---|
| `ScreenGui.ScreenInsets`: `None`, `DeviceSafeInsets` (notches), `CoreUISafeInsets` (notches + Roblox UI), `TopbarSafeInsets`. | [ScreenInsets][rbx-insets] | HUD ScreenGuis use `DeviceSafeInsets` + our own top-bar rule; full-screen menus use `CoreUISafeInsets`. |
| `GuiService.TopbarInset` (Rect, dynamic): the free area between Roblox's left controls and the safe-area edge; listen to its change signal. `GetGuiInset()` can return 0,0 on the first frame. | [GuiService][rbx-gs], [DevForum][rbx-inset0] | `SafeArea` reads `TopbarInset` and re-lays out on change; never hard-code 36 or 58. |
| `StarterGui:SetCoreGuiEnabled` types: PlayerList, Health, Backpack, Chat, EmotesMenu, SelfView, **Captures** (the button on the right edge), AvatarSwitcher, ExperienceShop. | [CoreGuiType][rbx-core] | Turn off PlayerList (Tab conflict), Health, Backpack, EmotesMenu, SelfView, Captures, AvatarSwitcher during play. Keep Chat. |
| Fonts: built-in `Enum.Font` includes TitilliumWeb, RobotoCondensed, Michroma, Oswald, Sarpanch, Jura, BuilderSans; Creator Marketplace fonts include **Barlow (12187372847), Rajdhani (12187375422), Teko (12187376174)**, used via `Font.fromId(id)` / `Font.new("rbxassetid://id", weight)`. No custom TTF upload. | [Enum.Font][rbx-fontenum], [Fonts in Marketplace][rbx-fonts], [DevForum][rbx-ttf] | Type system in sec. 4.1 uses Teko / Rajdhani / Barlow with Titillium Web fallback. |
| `UIStroke` now has `BorderStrokePosition` (Inner/Center/Outer), `BorderOffset`, `StrokeSizingMode`, `LineJoinMode` (Miter for hard corners), `ZIndex`. Some need the Improved UIStrokes beta. | [UIStroke][rbx-stroke] | Plates use 1 px `Inner` stroke, `Miter` joins. Code must pcall the newer properties. |
| `Path2D` (full release June 2024): 2D splines under a ScreenGui; does not clip with other UI (wrap in a CanvasGroup if needed). | [Path2D][rbx-path2d] | Used for the ultimate charge ring and the tactical cooldown sweep, with a Frame fallback. |
| CanvasGroups cost texture memory; staff advise about **10 active at once**; past the limit they render as a solid block. | [DevForum][rbx-canvas] | At most 4 CanvasGroups in the whole HUD (kill feed fade, banner, prompt, damage-number layer). |
| EditableImage: 1024² max, strict client memory budget, needs "Allow Mesh / Image APIs" in experience settings. | [EditableImage][rbx-ei] | Not used for icons. Minimap keeps its existing P0-D path. |
| Open Cloud Assets API: `POST https://apis.roblox.com/assets/v1/assets`, image types png/jpeg/bmp/tga < 8000² and 20 MB, API key with asset read+write; images cannot be updated (upload a new one). | [Open Cloud assets][rbx-oc] | One icon atlas PNG, uploaded once with the person's key or by hand (sec. 6). |

---

## 3. Scope

**In scope (v1):** design tokens and fonts; one scale and safe-area system for every HUD
ScreenGui; Roblox core UI switched off where it collides; every in-play HUD element (sec. 7);
world debug text policy; icon atlas pipeline with fallback; HUD settings and accessibility hooks;
Lune layout and contrast tests; a Studio screenshot pass.

**Out of scope (v1):** full-screen screens beyond a token pass (inventory, legend select, end
screen, settings menu get new tokens only in U9); a full-screen map (M) and touch controls
(later spec); voice-chat UI; 3D incoming-damage indicators; spectator HUD redesign; saved
settings (no DataStore yet); range-specific panels and labels (spec 08 owns them).

---

## 4. Design tokens (`src/shared/Ui/UiTheme.luau`)

A pure module (no engine calls besides `Color3`, `Font`, `Enum`, `TweenInfo`), so Lune can test it.
All sizes are **design pixels on a 1920 × 1080 canvas** (sec. 5.1 scales them).

### 4.1 Typography

Three faces, each with one job. All are Roblox library fonts.

| Face key | Family | Why | Fallback |
|---|---|---|---|
| `Font.Numeral` | **Teko** (`rbxassetid://12187376174`) SemiBold 600 / Bold 700 | Very condensed, tall numerals: big ammo and counters stay narrow, the genre look | `Enum.Font.RobotoCondensed` Bold |
| `Font.Label` | **Rajdhani** (`rbxassetid://12187375422`) Bold 700 / SemiBold 600 | Squared, technical, condensed: uppercase labels, keys, weapon names | Titillium Web Bold |
| `Font.Body` | **Barlow** (`rbxassetid://12187372847`) Medium 500 / SemiBold 600 | Highly legible grotesque for player names, feed lines, descriptions | Titillium Web SemiBold |

`UiTheme.font(face, weight)` returns a `Font`. Builders verify in Studio that each weight
renders (Marketplace families may lack a weight; then use the nearest and report).
`UiTheme.FallbackFonts = false` switches the whole HUD back to the fallbacks (one flag, for
testing and in case a family fails to load). Michroma stays the **wordmark only** (Brand).

**Type scale** (design px at 1080p; physical px = size × scale):

| Token | Size | Face / weight | Case, tracking | Use |
|---|---|---|---|---|
| `Type.Display` | 64 | Numeral Bold | – | end-screen placement, big countdowns |
| `Type.NumeralXL` | 56 | Numeral SemiBold | – | magazine count |
| `Type.NumeralL` | 34 | Numeral SemiBold | – | squads left, kills, ring timer big |
| `Type.NumeralM` | 26 | Numeral SemiBold | – | reserve ammo, ultimate %, ring timer |
| `Type.NumeralS` | 20 | Numeral SemiBold | – | cooldown seconds, counts, distances |
| `Type.Title` | 28 | Label Bold | UPPER | banners, "ENTERING" area name |
| `Type.Heading` | 22 | Label Bold | UPPER | legend name, weapon name |
| `Type.Label` | 18 | Label Bold | UPPER | ring state, prompt action, status lines |
| `Type.Body` | 18 | Body SemiBold | Sentence | player names, feed lines |
| `Type.BodySmall` | 16 | Body Medium | Sentence | secondary lines, prompt object text |
| `Type.Caption` | 15 | Label SemiBold | UPPER | captions under numbers, compass degrees, tabs |
| `Type.KeyCap` | 15 | Label Bold | UPPER | key chips ("Q", "Z", "4") |

Rules: nothing a player reads is under 15; nothing reads in combat under 18 unless it is a
caption under a bigger number. Uppercase strings are written uppercase in code (Roblox has no
text-transform). Letter spacing: Roblox has no tracking property; Rajdhani caps are already open
enough; do not fake tracking with spaces except the existing `·` separators.
All text gets either a plate behind it or a `UIStroke` (Contextual, Ink, 1.5 px, transparency
0.35). `TextStrokeTransparency` (the legacy stroke) is not used in new code.

### 4.2 Colour

Matches `Brand.luau` and the art-pass world palette (dark neutral world, accents ≤ 8 % of the
frame): the HUD stays neutral dark and white, accent only where it means something.

| Token | sRGB | Hex | Use |
|---|---|---|---|
| `Color.Ink` | 11,14,19 | #0B0E13 | deepest plate, text stroke |
| `Color.Plate` | 18,22,29 | #12161D | default HUD plate (transparency 0.20) |
| `Color.PlateRaised` | 27,33,43 | #1B212B | active tab, hovered row, key chip |
| `Color.Track` | 6,8,11 | #06080B | empty bar track (transparency 0.35) |
| `Color.Stroke` | 255,255,255 | #FFFFFF | 1 px plate stroke at transparency 0.88 |
| `Color.TextPrimary` | 242,244,247 | #F2F4F7 | main text, health fill |
| `Color.TextSecondary` | 188,196,207 | #BCC4CF | captions, secondary lines |
| `Color.TextDisabled` | 124,134,150 | #7C8696 | unavailable, cooldown icon |
| `Color.Accent` | 72,221,244 | #48DDF4 | you, friendly, interactive, ready |
| `Color.Warn` | 255,192,74 | #FFC04A | headshot, low ammo, attention |
| `Color.Danger` | 237,69,69 | #ED4545 | fills, edges and icons for damage, downed, out of ammo |
| `Color.DangerText` | 255,96,90 | #FF605A | danger **text** (brighter, so it passes 3:1 on a plate over white) |
| `Color.Success` | 91,224,140 | #5BE08C | heal, revive complete |
| `Color.Ring` | 190,140,255 | #BE8CFF | ring line, ring timer, out-of-ring tint |
| `Color.HealthChip` | 255,120,110 | #FF786E | trailing damage chip on health |
| `Color.Squad[1..3]` | cyan 72,221,244 · amber 255,192,74 · green 150,230,120 | | squad slot colours (unchanged) |
| `Color.ShieldTier[0..5]` | from `GunplayConfig.ShieldTiers` | | single source of truth; UiTheme reads it |
| `Color.Rarity[1..4]` | from `ItemCatalog.Rarities` | | single source of truth |
| `Color.Ammo.Light/Heavy/Energy/Shell/Long` | 227,160,74 · 63,184,166 · 182,216,74 · 224,89,75 · 126,140,240 | #E3A04A #3FB8A6 #B6D84A #E0594B #7E8CF0 | ammo stripe and glyph; each also has its own glyph shape |

**Contrast rule (tested):** with the plate composited over the **worst case (pure white)** behind
it, `TextPrimary` ≥ 7:1, `TextSecondary` ≥ 4.5:1, `Accent`/`Warn`/`DangerText`/`Ring` text ≥ 3:1
(only used at ≥ 18 px bold), `TextDisabled` ≥ 2:1. Computed (WCAG luminance, compositing in sRGB
space as Roblox's 2D UI blends, I) with `Plate` at transparency **0.20**: plate over white =
65,69,74; primary 8.8, secondary 5.5, accent 6.0, warn 5.9, DangerText 3.3, ring 3.9, disabled
2.6. At transparency 0.25 secondary drops to 4.6 and `Danger` (237,69,69) as text to 2.1, which
is why text uses `DangerText`. If a builder changes plate transparency or a text colour, the Lune
test in sec. 11 must still pass. U8 confirms the blending assumption with a Studio screenshot of
a plate over the sky (measured plate colour within ±6 of the computed one).

### 4.3 Spacing, sizes, shapes

- Grid: 4 px. `Space.S1 = 4, S2 = 8, S3 = 12, S4 = 16, S6 = 24, S8 = 32`. `Space.Edge = 32`
  (screen-edge margin inside the safe area).
- Shapes: hard corners. The house shape is a **cut corner**: one 8 px 45° cut on the top-right
  corner of plates and ability frames (drawn as a rotated Ink square overlapping the corner, or
  a 9-slice image from the atlas once U2 lands). Bars use the existing 12° slant
  (`HudStyle.slant`). No `UICorner` anywhere in the HUD.
- Strokes: 1 px, `BorderStrokePosition = Inner`, `LineJoinMode = Miter` (pcall the new properties).
- Plate styles (`UiTheme.Plate`):

| Style | Background | Transparency | Stroke | Extra |
|---|---|---|---|---|
| `Hud` | Plate | 0.20 | Stroke @ 0.88 | vertical `UIGradient` 1.0 → 0.85 brightness |
| `Solid` | Ink | 0.08 | Stroke @ 0.85 | for full-screen panels |
| `Chip` | PlateRaised | 0.15 | none | key chips, tags |
| `Glass` | Plate | 0.45 | Stroke @ 0.9 | large backdrops (inventory); never behind small text |

  All transparencies are multiplied by `GuiService.PreferredTransparency`.
- Accent edge: plates that belong to a category get a 3 px left edge in the category colour
  (ammo type, ring, squad slot).

### 4.4 Motion

| Token | TweenInfo | Use |
|---|---|---|
| `Motion.Fast` | 0.12 s Quad Out | state flips, colour changes |
| `Motion.Normal` | 0.22 s Quart Out | slide-ins, prompt appear |
| `Motion.Slow` | 0.45 s Quart Out | banners, feed fade |
| `Motion.Pulse` | 1.2 s Sine InOut, repeat | READY pulse, low-health edge (off with reduced flashes) |

Rules: an element enters by fading 0 → 1 and moving at most 12 px; exits by fading only. Numbers
never tween their value except the health/shield chip trail and the ultimate %. With reduced
motion (`GuiService.ReducedMotionEnabled` or `DL_ReducedMotion`) every tween time becomes 0 and
pulses stop. With reduced flashes (`DL_ReducedFlashes`) no pulse goes above 50 % opacity change.

### 4.5 Layers (DisplayOrder table, one place)

`UiTheme.Layer`: `World = 1` (screen-space world markers: pings, nameplates projected),
`Hud = 3` (all corner HUD), `HudFront = 5` (crosshair, hitmarkers, damage numbers, real pixels),
`Prompts = 6`, `Toasts = 7`, `Overlay = 20` (inventory, menu), `Modal = 40` (legend select,
downed), `Loading = 100`, `Debug = 200`, `Photo = 1000`. Builders replace the literal numbers in
`HudStyle.screenGui(...)` calls with these names (behaviour stays the same where the order was
already right; report any change).

---

## 5. Scaling and safe area

### 5.1 One scale for every HUD ScreenGui (`src/client/Ui/UiScale.luau`)

```
base   = min(viewport.X / 1920, viewport.Y / 1080)
preset = Desktop | Compact (phone/tablet: ViewportDisplaySize == Small, or touch-only)
           | TenFoot (ViewportDisplaySize == Large)
scale  = clamp(base, 0.80, 2.0) * user        -- Desktop / TenFoot (TenFoot also × 1.25 on Type)
scale  = clamp(base, 0.55, 1.0) * user        -- Compact, with the compact layout (5.4)
user   = DL_UiScale clamped to 0.8 .. 1.25
```

Why: the current `viewport.Y / 1080` with a 0.55 floor makes a 780 px Studio window 0.72 and the
captions 8-9 px. Using `min(x, y)` keeps ultra-wide screens from blowing the HUD up, and the
0.80 floor keeps a 720p window readable (15 × 0.8 = 12 px, the smallest physical text).
Physical sizes at common resolutions (Desktop, user 1.0):

| Viewport | scale | Caption 15 → | Label 18 → | Mag count 56 → |
|---|---|---|---|---|
| 1280 × 720 | 0.80 (floor) | 12 px | 14 px | 45 px |
| 1480 × 780 (person's Studio) | 0.80 (floor) | 12 px | 14 px | 45 px |
| 1920 × 1080 | 1.00 | 15 | 18 | 56 |
| 2560 × 1440 | 1.33 | 20 | 24 | 75 |
| 3440 × 1440 | 1.33 | 20 | 24 | 75 |
| 3840 × 2160 | 2.00 | 30 | 36 | 112 |

The scale is published as `UiScale.get()` and `UiScale.Changed`; `HudStyle.screenGui(..., true)`
uses it (one `UIScale` per ScreenGui, same value everywhere). Real-pixel layers (crosshair,
hitmarkers) stay unscaled as today, but read `UiScale.get()` for stroke widths and the
damage-number size.

### 5.2 Design canvas

Every scaled ScreenGui lays out on a **canvas** = `viewport / scale` (e.g. 1850 × 975 at the
person's window). Corner clusters anchor to canvas corners; centre elements to the canvas centre.
Because of the 0.80 floor, the canvas is never smaller than 1600 × 900 on Desktop, and the
layout in sec. 7 is designed to fit 1600 × 900 without overlaps (tested in Lune, sec. 11).

### 5.3 Safe area and Roblox's top bar (`src/client/Ui/SafeArea.luau`)

- HUD ScreenGuis: `IgnoreGuiInset = true`, `ScreenInsets = DeviceSafeInsets` (keeps notches
  clear, covers the full screen otherwise).
- `SafeArea.get()` returns `{ top, left, right, bottom, topbar = { left, right, bottom } }` in
  **canvas pixels**: `Edge` margins, plus the top-bar band from `GuiService.TopbarInset`
  (Roblox controls occupy `x < TopbarInset.Min.X` and `y < TopbarInset.Max.Y`; and anything
  right of `TopbarInset.Max.X`). Re-evaluates on `TopbarInset`, `ViewportSize`, scale changes
  and on the first non-zero value (the inset can be 0 on the first frame).
- **Rule:** an element whose rect intersects the top-bar band vertically must lie horizontally
  inside `[TopbarInset.Min.X + S3, TopbarInset.Max.X - S3]`; otherwise it starts at
  `topbar.bottom + S3`. In practice: the whole **top-left column** (minimap, ring panel, lobby
  status) starts below the top bar; the compass and the top-right column stay at `Edge` unless
  Roblox ever puts controls there (then the rule moves them automatically).
- `HudLayout` (sec. 7.1) takes the safe area as input, so the Lune test can run it with a fake
  top bar of 58 px × 170 px (today's typical size) and with none.

### 5.4 Compact preset (phones, small tablets)

Not a full mobile HUD (touch controls are a later spec), but nothing may overlap or be
unreadable: minimap 176 px, compass 360 px wide with 90° visible, kill feed 3 lines, squad cards
without distance, weapon card 280 × 80, ultimate 64 px, consumables hidden (inventory only),
key chips hidden (touch), ping/comms feed 2 lines. Elements that clash with Roblox's touch
thumbstick (bottom-left 300 × 300 canvas px) and jump button (bottom-right 220 × 220) move up
by that height. Studio's Device emulator (iPhone 14 landscape, 844 × 390) is the test target.

### 5.5 Roblox core UI (`src/client/Ui/CoreUi.luau`)

On client start (retry with `pcall` until `SetCoreGuiEnabled` stops erroring, max 10 tries over
5 s, as Roblox requires):
`PlayerList false` (Tab is our inventory), `Health false`, `Backpack false`, `EmotesMenu false`,
`SelfView false`, `Captures false` (the floating capture buttons in the screenshot),
`AvatarSwitcher false`. Chat stays. The Roblox menu and chat buttons in the top bar stay (they
cannot and should not be removed); our layout avoids them (5.3).

---

## 6. Icons (`src/client/Ui/Icon.luau`, atlas pipeline)

### 6.1 Decision

Author **original SVG icons in the repo**, rasterise them into **one 1024 × 1024 PNG atlas**
(white glyphs on transparent, 16 × 16 cells of 64 px, tinted in Roblox with `ImageColor3`), upload
it **once**, and draw icons with `ImageLabel.ImageRectOffset/ImageRectSize`. Until the atlas id
exists, `Icon.new` falls back to today's Frame line-art (`Hud/Icons.luau`), so nothing waits on
the upload. Why not the alternatives: Frame line-art cannot do fills or curves and reads as
"programmer art"; EditableImage needs an experience setting and a memory budget per icon;
Path2D cannot fill. One atlas costs one upload (of the person's monthly allowance) and one
texture.

### 6.2 Style rules (original)

- 64-unit grid, 4-unit safe padding, live area 56. Strokes 5 units, square caps, miter joins;
  fills allowed for silhouettes (weapons, items). One 45° cut as a recurring motif.
- Readable at 20 px. Each icon checked on a 24 px contact sheet (U2 renders it).
- No shapes traced or copied from any other game; weapon silhouettes come from **our** Blender
  weapon models (side orthographic render → traced outline), so they match Kestrel AR, Wisp SMG,
  Breaker SG.

### 6.3 Icon list (v1, 64 icons; ids are the file names)

| Group | Ids |
|---|---|
| Abilities (from `Hud/Icons` DEFINITIONS; one per existing ability id) | all current ability ids + `ability_unknown` |
| Weapons (silhouettes) | `weapon_kestrel_ar`, `weapon_wisp_smg`, `weapon_breaker_sg`, `weapon_fists`, `weapon_unknown` |
| Ammo | `ammo_light` (single round), `ammo_heavy` (round with band), `ammo_energy` (cell bolt), `ammo_shell` (shell), `ammo_long` (long round with tip mark) |
| Consumables | `heal_patch`, `heal_fieldkit`, `shield_cell`, `shield_battery`, `grenade_frag`, `grenade_generic` |
| Gear | `armor`, `backpack`, `tier_pip` (small diamond used 1-5 times) |
| Status | `kill`, `knock`, `skull_squad`, `downed`, `revive`, `banner`, `beacon`, `disconnected`, `ult_ready`, `shield_break`, `heal_incoming` |
| Match | `squads`, `players`, `ring`, `ring_closing`, `ring_damage`, `dropship`, `jumpmaster`, `kill_leader` |
| Pings | `ping_location`, `ping_enemy`, `ping_loot`, `ping_danger`, `ping_going`, `ping_defend`, `ping_watch`, `ping_ack` (match existing ping kinds in `PingConfig`; add any missing kind and report) |
| Input | `mouse_left`, `mouse_right`, `mouse_middle`, `mouse_wheel` (gamepad glyphs come from `UserInputService:GetImageForKeyCode`) |
| UI | `chevron`, `caret_down`, `close`, `check`, `lock`, `cut_corner_9slice` |

### 6.4 Pipeline (U2)

```
assets/ui/icons/<id>.svg                 authored SVGs (source of truth)
tools/ui/build_icon_atlas.py             SVG → 64 px cells → assets/ui/build/hud_icons.png (1024²)
                                         + src/shared/Ui/IconAtlas.luau (id → cell index, AtlasId = "")
                                         + assets/ui/build/contact_sheet.png (24 px and 64 px, on dark
                                           and on bright backgrounds, for review)
tools/ui/upload_image.py                 optional: Open Cloud upload with ROBLOX_API_KEY + creator id
                                         (env vars, never committed), prints the asset id
```

Rasteriser: Python 3 with `cairosvg` (`pip install cairosvg`) or, if Cairo is missing, Inkscape /
`rsvg-convert`; ImageMagick `convert` is present in the container as a last resort. Each cell gets
a 1 px transparent gutter (no bleeding with `ResampleMode.Default`).

**Upload (person, one time, 2 minutes):** Studio → Asset Manager → Import → pick
`assets/ui/build/hud_icons.png` → right-click → Copy ID → paste into `IconAtlas.AtlasId` (or tell
Claude the number). Or with an Open Cloud key: `python tools/ui/upload_image.py` (the key needs
*Assets: read + write*). Re-upload only when icons change (images cannot be updated in place;
each upload is a new id).

`Icon.new(parent, id, sizePx, color) -> GuiObject` returns an `ImageLabel` cell when the atlas id
is set, else the Frame fallback; `Icon.setColor`, `Icon.setTransparency`. Unknown id → `ability_unknown`.

---

## 7. Every HUD element

### 7.1 Layout engine (`src/shared/Ui/HudLayout.luau`, pure)

`HudLayout.compute(canvas: Vector2, safe: SafeAreaData, preset: string, state: LayoutState) ->
{ [ElementId]: Rect }` where `Rect = { x, y, w, h }` in canvas px. All modules position their root
frame from this table (once per layout change, not per frame). `LayoutState` holds the things that
move elements: `inMatch`, `mapShown`, `squadCount`, `hasConsumables`, `skydiving`. This makes the
layout testable in Lune (no overlaps, inside the safe area, never in the top-bar band) and keeps
all numbers in one file. `L`, `R`, `T`, `B` below are the safe-area edges after 5.3
(`T` for the top-left column = `max(Edge, topbar.bottom + S3)`, `T` elsewhere = `Edge`).

### 7.2 Top left: minimap, ring panel, area

| Element | Rect (Desktop) | Content and style |
|---|---|---|
| `Minimap` | (L, Tleft, 240, 240) | Square map (existing renderer, P0-D) inside a `Hud` plate; 1 px stroke; corner ticks (existing brackets) in TextSecondary @ 0.5. North marker "N" (`Caption`, Accent) on the rim when rotating. Your arrow 18 px Accent with a 60° view cone (Accent @ 0.85). Squad mates: 14 px arrows in their slot colour with a dark 1 px outline. Pings: atlas icons 16 px. Ring: 2 px `Ring` line; next ring: 1.5 px dashed white @ 0.4 (dashes = 24 short frames, existing). Outside the current ring: a `Ring` tint at 0.8 transparency over the map outside the circle (existing if present; else a ring-coloured border pulse). Scale text: none. |
| `RingPanel` | (L, minimap.bottom + S2, 240, 56) | `Hud` plate, 3 px `Ring` left edge. Row 1: `ring` icon 20 px + `Label` "RING 2 CLOSING" / "RING 2" + right-aligned `NumeralM` timer "1:24". Row 2: 4 px progress track (Track) with fill (Ring while closing, TextSecondary while waiting); right of it `Caption` "2 DMG/TICK" when ring damage is known. When outside the ring: plate edge turns Danger and text DangerText, row 2 caption "OUTSIDE RING · 34 m" (distance to the ring edge). |
| `AreaLine` | (L, ringPanel.bottom + S1, 240, 20) | `Caption` TextSecondary, the current area name ("TIDEWALL"). Hidden when unknown. |
| `LobbyStatus` | (L, Tleft, 300, 56) only when `not inMatch` | `Hud` plate, Accent edge. `Label` "WAITING FOR PLAYERS" + `NumeralM` "1/2" right; row 2 `BodySmall` "Practise in the lobby · F6 debug match (Studio)". Replaces today's status panel that hid under the top bar. |

Visibility: minimap and ring panel only in a match or inside a minimap zone (existing
`MapZones`); lobby status only outside a match; never both.

### 7.3 Top centre: compass and banners

| Element | Rect | Content and style |
|---|---|---|
| `Compass` | centred, y = Edge, 600 × 44 | No plate; a 600 × 30 tape with a horizontal `UIGradient` transparency (edges 1 → centre 0.15) over a Track band @ 0.55. Ticks: 1 px every 5° (12 px tall, TextSecondary @ 0.4), 2 px every 15° (16 px, TextSecondary). Degree numbers every 15° (`Caption`, TextSecondary); cardinals N/E/S/W `Label` 20 TextPrimary (N in Accent), intercardinals `Label` 16. 150° visible (`HudConfig.Compass.DegreesVisible`). Centre caret 10 px Accent above the tape. Heading readout under the caret: `Chip` 56 × 24, `NumeralS` "245". Ping icons on the tape (16 px atlas icon in the pinger's slot colour, distance `Caption` under it when ≥ 50 m). When outside the ring: a `ring` chevron in `Ring` at the bearing to the nearest safe point, with distance. Clamp markers at the tape edges with a small arrow. |
| `Banner` | centred, y = compass.bottom + S6, 720 × 72 | Two lines: `Caption` kicker in its colour ("RING", "SQUAD", "AREA") and `Title` text ("RING CLOSING", "SQUAD ELIMINATED", area name for "ENTERING"). Thin 1 px rules left and right of the kicker grow from 0 to 120 px. Enter 0.22 s (fade + 8 px down), hold 2.6 s, exit 0.45 s fade. Queue: max 1 visible, next waits; area entries are dropped if anything else is queued. One `CanvasGroup` for the fade. |
| `SkydiveReadout` | centred, y = canvas.bottom - 260 | while skydiving: `NumeralM` altitude "412 m" and speed "38 m/s" in two `Chip`s with `Caption` labels; replaces the text readout. |

### 7.4 Top right: counters and kill feed

| Element | Rect | Content and style |
|---|---|---|
| `Counters` | right-aligned at (R, Edge), height 44 | Row of two `Hud` plates, gap S2, only `inMatch`: **Squads**: `squads` icon 20 + `NumeralL` "12" + `Caption` "SQUADS LEFT". **Kills**: `kill` icon 20 + `NumeralL` your kills (from `StatKills`). Optional third plate **Alive** (`players` icon + number) behind `HudConfig.Counters.ShowAlive` (default false: the reference shows squads, not players). Numbers change with a 0.12 s scale punch 1.15 → 1 (none with reduced motion). Kill leader (if a later system sets `KillLeaderUserId`): `kill_leader` icon in Warn left of the squads plate. |
| `KillFeed` | right-aligned at (R, counters.bottom + S2), 460 × 5 rows of 30 | Each line a `Hud` plate sized to content: `Body` killer name, 22 px icon (weapon silhouette, or `knock` for a knock, `kill` for finishing a downed player, `ring_damage` for the ring), `Body` victim name. Names: you = Accent bold, your squad = their slot colour, others TextPrimary; knocks dim the victim to TextSecondary. New lines enter at the top, slide the others down 30 px (0.22 s); each fades after 6 s over 0.45 s. Max 5. Setting `DL_KillFeed` (default on). Source: existing `MatchHud:addFeed` text; U5 adds a structured `addKill({ killer, victim, weaponId, kind })` and keeps `addFeed(text)` for plain lines. |
| `RangeStatsStrip` | right-aligned under `Counters` slot when not in a match | Owned by spec 08 (firing range); uses `Chip` style and `Caption`/`NumeralS`. Listed here so HudLayout reserves the space. |

### 7.5 Bottom left: own vitals

Origin: bottom-left corner (L, B). Desktop sizes:

| Element | Rect (relative to (L, B), y up) | Content and style |
|---|---|---|
| `Portrait` | (0, 0) to (64, 64) | `Hud` plate with cut corner; legend glyph 40 px (atlas `legend_<id>` added when legends get original portraits; until then the passive ability icon) in TextPrimary; 3 px bottom edge in the legend's class colour; armor tier pips (1-5 `tier_pip` icons, 8 px, tier colour) along the bottom inside the plate. |
| `NameRow` | x 76, y 64 - 22 → 22 high | `Heading` legend name (e.g. "KESTREL") + `Chip` class tag (`Caption`, Ink text on class colour) + right-aligned `BodySmall` player display name in TextSecondary. |
| `ShieldBar` | x 76, y 26, 300 × 14 | 12° slant (existing `HudStyle.slant`). Cells: capacity / 25 cells, 3 px gaps. Filled cells: tier colour with a top highlight (`UIGradient` brightness 1.25 → 1.0 over the top 40 %). Empty cells: Track @ 0.35 with a 1 px inner outline in the tier colour @ 0.6 (you see capacity). Tier 0: no cells, just a 1 px dashed outline and a tiny `Caption` "NO ARMOR". Shield break: the whole bar flashes white 0.1 s then the cells drop out right to left (0.12 s). Regen/charge: the cell being filled pulses at 50 % (Pulse). |
| `HealthBar` | x 76, y 8, 300 × 12 | Same slant. Track @ 0.35; fill TextPrimary with top highlight; chip trail HealthChip (existing chip logic: 0.45 s delay, 0.9 / s drain). Incoming heal preview: the amount a running heal will add shows as a TextPrimary @ 0.6 segment beyond the fill, pulsing (Success outline 1 px). Below 30 %: fill turns Danger and the low-health edge appears (existing). |
| `VitalsNumbers` | right of bars, 64 wide | `NumeralS` "100" over "75" (health, shield) in TextSecondary; only if `DL_VitalsNumbers` (default **off**, the reference has none). |
| `Tactical` | x 76 + 300 + S4 = 392, y 0, 64 × 64 | `Hud` plate with cut corner. Icon 40 px. Key chip top-left (`KeyCap`, `Chip`, 22 × 20) when `DL_ButtonHints`. Charge pips (one 10 × 4 bar per charge, Accent when full, Track when empty) above the plate. Cooling down: icon TextDisabled; a `Path2D` sweep (or Frame fallback: rising Accent @ 0.8 fill from the bottom) shows progress; `NumeralS` seconds centred over the icon. Ready: icon TextPrimary; on becoming ready a 0.3 s white outline flash (once). Casting: Accent outline. Refused cast: plate shakes 4 px (0.18 s) and the toast (7.9) says why. |
| `SquadCards` | stacked above Portrait: y = 64 + S4, each 280 × 46, gap S2 | Card: `Hud` plate, 4 px slot-colour left edge. Row 1: `Body` name, right `Caption` distance "84 m" (hidden < 15 m), state icon 16 px (`downed` Danger, `banner` Warn, `beacon`, `disconnected`, `jumpmaster`). Row 2: mini shield cells (6 px tall, same tier rules) over a 4 px health bar, both 200 wide; `ult_ready` diamond 10 px Accent at the right when their ultimate is ready. Downed: whole card tints Danger @ 0.85, bars replaced by a bleed-out bar. Eliminated: card at 50 % opacity with a `skull_squad` icon; dropped after their banner expires. Data source: existing `SquadCards` (unchanged). |
| `CommsFeed` | above the squad cards, 420 × 4 lines of 24 | Existing `PingFeed`: `Body` "<Name>: <line>" with the name in slot colour, no plate per line but a 1.5 px Ink stroke; fades after 6 s. |

Mutual layout: own block height 64; squad cards above; comms feed above the cards. With zero
mates the comms feed sits directly above the own block. All are fed by `HudLayout`.

### 7.6 Bottom centre: ultimate and toasts

| Element | Rect | Content and style |
|---|---|---|
| `Ultimate` | centred, bottom = B, 80 × 80 | A square `Hud` plate rotated 0° with cut corner; icon 48 px. A **charge ring** around it: `Path2D` circle (r = 46, thickness 3) drawn from 12 o'clock clockwise to `charge %` in Accent, the rest in Track @ 0.3 (fallback: 40 short frames around the circle, lit by percent). Under the plate: `NumeralM` "73%" while charging; at 100 % the text becomes `Label` "READY" in Accent, the ring turns solid Accent and pulses (Motion.Pulse, ≤ 30 % brightness change; off with reduced flashes), plus a one-time 0.35 s outward ring burst. Key chip "Z" top-left. Casting/active: Accent outline + `Caption` "ACTIVE" with remaining seconds. |
| `Toast` | centred, y = Ultimate.top - S6 - 32 | `Hud` plate, 3 px Danger (refusal) or Accent (info) edge, `Label` text ("RECHARGING", "NO ROOM TO DEPLOY", "INVENTORY FULL"). Enter 0.12 s, hold 1.6 s, exit 0.22 s. One at a time; same text re-triggers the hold instead of stacking. Replaces the AbilityHud toast and the loot "Inventory full" toast (one component, `src/client/Ui/Toast.luau`). |
| hint line | removed | The permanent "Q TACTICAL · Z ULTIMATE · E PICK UP · L LEGENDS" line goes. Key chips on the elements replace it (`DL_ButtonHints`). The lobby shows a one-line hint chip row above the ultimate only outside a match: "L LEGENDS · P SETTINGS · N RANGE BENCH · F6 DEBUG MATCH" (Studio adds F6). |

### 7.7 Bottom right: weapons, ordnance, consumables

Origin: bottom-right (R, B), building leftwards.

| Element | Rect (right-anchored) | Content and style |
|---|---|---|
| `WeaponCard` | (R - 340, B - 92, 340, 92) | `Hud` plate, cut corner top-right, 4 px left edge in the **ammo-type colour**. Left column (x 16): `Heading` weapon name "KESTREL AR"; under it fire-mode `Chip` ("AUTO", "SINGLE", "BURST") + key hint "B" when it can toggle; under that the ammo glyph 18 px in ammo colour + `NumeralS` reserve "120" (TextSecondary; "∞" in range/infinite). Right column: `NumeralXL` magazine count, right-aligned at x 340 - 16, with a fixed-width box sized for "888" (no jitter). Bottom: magazine bar 3 px, full width - 32, TextPrimary fill. **Low ammo** (≤ 25 % mag): count Warn. **Empty**: count DangerText, `Label` "RELOAD" (key chip "R") replaces the fire-mode chip, a single 0.3 s pulse. **Reloading**: the bar becomes an Accent progress fill over the reload time and `Caption` "RELOADING". **No reserve**: reserve shows "0" in DangerText. Attachments (when the loot spec adds them): 4 small 14 px slot squares under the name, filled with rarity colour. |
| `WeaponTabs` | above the card, right-aligned, height 28, gap S1 | One `Chip` tab per slot (2 in matches, 3 in the training loadout): `KeyCap` number + `Caption` name ("1 KESTREL AR"). Active tab: PlateRaised + 2 px Accent underline + TextPrimary; inactive: TextSecondary @ 0.2 plate; empty slot: "2 EMPTY" in TextDisabled. Switching: the new active tab's underline slides (0.12 s). |
| `Ordnance` | left of the card, (R - 340 - S2 - 56, B - 56, 56 × 56) | `Hud` plate, grenade icon 32 px, `NumeralS` count bottom-right, key chip with the key the loot spec assigns to grenades (G is ping, so not G); if no key exists, hide the chip and report. Hidden when the inventory has no grenade kinds. |
| `Consumables` | left of `Ordnance`, 4 × (48 × 48), gap S1 | Moves the existing `InventoryHud` consumable bar here (from above the vitals). Each: icon 28 px (`heal_patch`, `heal_fieldkit`, `shield_cell`, `shield_battery`), `NumeralS` count bottom-right, `KeyCap` 4-7 top-left. Zero count: icon TextDisabled @ 0.5. In use: the active slot gets an Accent outline and the use bar (7.9) runs. |
| `PickupFeed` | above `WeaponTabs`, right-aligned, 3 lines of 24 | Existing loot pickup feed ("+60 LIGHT AMMO"): ammo/item icon + `Label` text in rarity or ammo colour; fades after 2.5 s. |

### 7.8 Centre: crosshair layer (real pixels; owner GunplayHud)

Keep the behaviour; change only the look:
- Crosshair ticks: TextPrimary with a 1 px Ink outline (`UIStroke` @ 0.4) so they stay visible on
  bright sky (they vanish in the screenshot). Thickness `max(2, round(2 × UiScale))`.
- Hitmarker: body TextPrimary, head Warn, shield break: hitmarker in the broken tier colour plus
  the `shield_break` icon (24 px) 0.5 s above the crosshair; elimination: Danger, slightly larger.
- Damage numbers: `Numeral` face, 22 design px (scaled), 2 px Ink stroke @ 0.3; colour per 2.2;
  headshot +2 px and Warn. Setting `DL_DamageNumbers`: `Stacking` (default; existing behaviour),
  `Floating` (one per hit, rising 24 px and fading over 0.7 s), `Both`, `Off`. If spec 08 FR-C
  already added the setting, reuse it.
- Incoming damage arcs: unchanged geometry; colour Danger on health, the shield tier colour while
  shields absorb.

### 7.9 Centre: prompts, progress, world markers

| Element | Rect | Content and style |
|---|---|---|
| `Prompt` | centred, y = canvas centre + 110 | One component for ProximityPrompts (`Hud/Prompts`) and the loot scanner (`LootScanner`): `Chip` key cap (or gamepad glyph from `GetImageForKeyCode`) + `Label` action ("PICK UP", "REVIVE", "OPEN") + `BodySmall` object ("Field kit", "Ash"). Loot adds the item icon 28 px and a 3 px rarity left edge, and the rarity name in `Caption` rarity colour. Hold prompts: a 3 px Accent bar under the plate fills over the hold time. Compact style (`DL_PromptStyle = Compact`): key + action only. Enter: fade + 6 px up, 0.12 s. |
| `UseBar` | centred, y = canvas centre + 160, 240 × 6 | Healing, reviving, being revived, opening: `Label` verb + `NumeralS` remaining seconds above a Track bar with Success (heal), Accent (revive) or TextPrimary fill. Cancel: bar flashes Danger and fades. Replaces the two separate bars in `InventoryHud` and `DownedHud` (one component, `src/client/Ui/ProgressBar.luau`). |
| World markers | screen-projected | Ping markers (existing `PingMarkers`), squad nameplates (`Nameplates`), downed markers (`DownedHud`): restyle text to `Caption`/`Body` with Ink stroke, distance in `NumeralS`, icons from the atlas. Nameplates stay squad-only (no enemy names). |

### 7.10 Low health and screen edges

Unchanged logic (Vitals edges); colours from tokens; strength capped at 0.35 with reduced
flashes; no pulse with reduced motion.

### 7.11 Visibility rules (`src/client/Ui/HudVisibility.luau`)

The whole HUD (all `Layer.Hud`, `HudFront`, `Prompts`, `Toasts` ScreenGuis) hides when any of:
`PresentationGate.active`, `DL_PhotoMode`, `DL_MenuOpen` (only HudFront and Prompts hide; corners
stay visible behind menus at 40 % opacity), loading not done (`DL_LoadingDone ~= true`), the
frontend end screen (`DL_FrontendEndScreen`). One module, one place; every HUD ScreenGui
registers with `HudVisibility.register(gui, layer)`. Replaces the scattered
`hideDuringPresentation` calls (keep that function as a wrapper).

---

## 8. World text and debug labels

**Policy:** no BillboardGui with debug or developer text exists unless a developer turns it on.
Wayfinding text that players need (teleport pads, area signs) is styled and short-range.

| Source | Today | Change | Task |
|---|---|---|---|
| `server/Gunplay/FiringRange.luau` (distance/tier/TTK labels, dummy bars), `server/Abilities/TestRange.luau`, `server/Greybox.luau` runway labels | always-on server billboards | **Spec 08 owns it** (FR-A/FR-B/FR-C: client-side `RangeDebug`, bars only after you hit). HUD builders do not touch these files. | spec 08 |
| `server/Lookdev.luau` ("LOOKDEV AREA ...", "STAND HERE: dummies at 25-400 studs" and others via `makeLabel`) | server billboards, `TextScaled`, Gotham | `makeLabel` creates an invisible anchor part with attributes `DebugLabelText` (string) and `DebugLabelRange` (number) and the tag `DriftlineDebugLabel`; **no BillboardGui on the server**. | U0 |
| `server/InteriorPoi.server.luau`, `server/MapSlice/Pois.luau` (teleport/area labels) | server billboards, `AlwaysOnTop`, `TextScaled`, GothamBlack, 150 studs | These are wayfinding: tag the anchor `DriftlineWorldSign` with `WorldSignText`; the client renders a styled sign (sec. below). `AlwaysOnTop = false`, max distance 60 studs. | U0 |
| Client renderer `src/client/Ui/WorldText.luau` | – | Renders `DriftlineWorldSign` always (styled) and `DriftlineDebugLabel` only when `DL_DebugLabels == true`. `DL_DebugLabels` is toggled by **F4** (new key, Studio, place owner or `DriftlineDeveloper` only, same gate as F3) and shown in the F3 overlay. Default off. | U0 |

World sign style: BillboardGui `Size` in offsets (240 × 40), `LightInfluence 0`, a `Chip` plate with
`Label` text and a 3 px Accent left edge, `MaxDistance` 60, fade with distance from 40 to 60 studs
(per frame for ≤ 20 signs; skip signs further than 80 studs). Debug label style: plain `Caption`
in Warn with Ink stroke, prefixed "DEV ·", so nobody mistakes it for game UI.

---

## 9. Settings and accessibility (U7)

New LocalPlayer attributes (session-only like the others; menu rows in `Menu/Settings.luau`):

| Attribute | Values | Default | Effect |
|---|---|---|---|
| `DL_UiScale` (exists) | 0.8 - 1.25 (was 0.7 - 1.3) | 1.0 | user factor in 5.1 |
| `DL_DamageNumbers` | Stacking, Floating, Both, Off | Stacking | 7.8 (reuse if spec 08 added it) |
| `DL_KillFeed` | bool | true | 7.4 |
| `DL_ButtonHints` | bool | true | key chips on elements |
| `DL_PromptStyle` | Default, Compact | Default | 7.9 |
| `DL_VitalsNumbers` | bool | false | 7.5 |
| `DL_HudOpacity` | 0.6 - 1.0 | 1.0 | multiplies plate opacity (on top of PreferredTransparency) |
| `DL_ColorblindMode` | Off, Protanopia, Deuteranopia, Tritanopia | Off | swaps `Color.Squad`, `Danger`/`Success`, ping enemy colour and `Ammo` colours to a CVD-safe set (table in `UiTheme.Colorblind[mode]`); shapes already disambiguate |
| `DL_DebugLabels` | bool | false | sec. 8, developer only, not shown in the menu for players |

Roblox player settings honoured automatically: `PreferredTextSize` (labels grow; numerals capped
at 1.15×), `PreferredTransparency`, `ReducedMotionEnabled`.

CVD-safe set (I, based on common deuteranopia/protanopia-safe pairs; builder may tune with a
simulator and report): Squad = blue 80,150,255 · orange 255,160,40 · white 235,235,235;
Danger = orange-red 255,110,40; Success = blue-cyan 70,200,255. Tritanopia: Squad = red 240,80,80 ·
cyan 72,221,244 · white; Ammo Energy → 230,230,120.

---

## 10. Acceptance criteria

### 10.1 Automated (Lune, CI)

1. `UiTheme` contrast: for every declared text/plate pair (sec. 4.2), worst-case contrast over a
   white and a black background meets the thresholds.
2. `HudLayout` at canvases 1600 × 900, 1920 × 1080, 2560 × 1440 (= 1920 × 1080 canvas at scale
   1.33), 3440 × 1440 (2580 × 1080 canvas), Compact 844 × 390 (scale 0.55 → 1535 × 709) and
   TenFoot: every element rect lies inside the safe area; no two elements overlap (allowed
   overlaps listed explicitly, e.g. `Prompt` over nothing); with a fake top bar of 170 × 58 px no
   element is inside the band left of `TopbarInset.Min.X`.
3. Minimum physical text: for every element at every test resolution, `size × scale ≥ 12`
   (Desktop) and `≥ 11` (Compact).
4. `IconAtlas`: every icon id used in code exists; every cell index < 256; `AtlasId` is "" or an
   `rbxassetid://` string.
5. No server script creates a `BillboardGui` whose text is not a world sign, outside the files
   spec 08 owns (static test greps `src/server` for `Instance.new("BillboardGui")` and allows a
   list).
6. Existing tests still pass (Hud.spec, Ping, Downed, Loot, Squads...).

### 10.2 Studio screenshots (U8, judged by the person and by `tools/art/screenshot_metrics.py
--region=hud`)

Shots, each at 1280 × 720, 1920 × 1080 and 2560 × 1440 (Studio Device emulator custom
resolutions; Studio MCP or the person), plus 844 × 390 Compact for shots 1 and 3:

1. Lobby, standing in the firing range facing the bright sky (the person's screenshot).
2. Coil Station control room, purple shield, Kestrel AR, half magazine.
3. F6 debug match in progress: minimap, ring panel, compass with two pings, counters, kill feed
   with 3 lines, two squad cards (debug squad).
4. Taking damage: shield break + health chip visible; damage numbers on a dummy.
5. Ultimate READY + tactical cooling down with seconds.
6. Empty magazine (RELOAD) and low reserve.
7. Loot prompt on an Epic item, then a heal in progress (use bar).
8. Downed self (bleed-out) and a downed squad mate card.

Pass when, in every shot: (a) nothing overlaps Roblox's top-bar buttons or another HUD element;
(b) every word is readable at 100 % zoom on the person's monitor (person confirms 1 and 3);
(c) no debug text is visible with defaults; (d) no empty boxes (every plate has content or is
hidden); (e) shield, health, ammo and ultimate state can be read in under one second (person's
judgement); (f) at 1080p the HUD covers at most 18 % of screen pixels (corners only, the
centre third empty apart from the crosshair), and measured cap height is ≥ 11 px for captions
and ≥ 13 px for labels.

### 10.3 Performance

HUD per-frame script time ≤ 0.6 ms on the person's PC (MicroProfiler `RenderStepped` HUD labels)
during shot 3; no per-frame instance creation; layout recomputed only on viewport, inset, scale,
setting or `LayoutState` change.

---

## 11. Tests and Studio checklist

Lune specs (new): `tests/specs/UiTheme.spec.luau` (tokens present, fonts constructible, contrast
math, colour-blind tables complete), `tests/specs/HudLayout.spec.luau` (10.1 items 2-3),
`tests/specs/IconAtlas.spec.luau` (10.1 item 4), additions to `Hud.spec.luau` (scale formula:
1480 × 780 → 0.80, 2560 × 1440 → 1.333, 844 × 390 Compact → 0.55; debug labels off by default).
Contrast helper: WCAG relative luminance, `(L1 + 0.05) / (L2 + 0.05)`, plate composited as
`c = (1 - t) * plate + t * background` in linear light.

Studio checklist for the person (Dutch in the PR description; Windows, PowerShell):
1. `git pull`, Rojo sync, Play.
2. Lobby: top left shows "WAITING FOR PLAYERS" **below** the Roblox buttons; no floating debug
   text; no capture buttons on the right; Tab opens our inventory, not the player list.
3. Text is readable in a small Studio window and at full screen.
4. F4 (Studio) shows "DEV ·" labels; F4 again hides them.
5. F6 debug match: counters show numbers; kill feed lines appear; ring panel counts down.
6. Settings (P): the new rows exist and change the HUD live.

---

## 12. Task breakdown (PR-sized)

| Task | What | Depends on | Files (new / edited) | Size |
|---|---|---|---|---|
| **U0** Quick wins | CoreUi off-switches; lobby status panel below the top bar (minimal `TopbarInset` read in MatchHud); counters hidden in the lobby and numbers verified; scale floor 0.80 with `min(x/1920, y/1080)` in `HudStyle.scaleFor`; remove the permanent hint line; world text policy (sec. 8) for Lookdev, InteriorPoi, MapSlice/Pois with `WorldText.luau` + F4 | none | new `Ui/CoreUi.luau`, `Ui/WorldText.luau`; edit `HudStyle`, `HudConfig`, `MatchHud`, `AbilityHud` (hint), `Lookdev`, `InteriorPoi`, `MapSlice/Pois`, `DebugHud` (F4 line) | S |
| **U1** Foundation | `UiTheme`, `UiScale`, `SafeArea`, `Plate`, `HudLayout` (pure), `HudVisibility`, `Toast`, `ProgressBar`; `HudStyle` and `Brand` become wrappers reading UiTheme (same exported names); fonts with fallback; Layer table applied to every `screenGui` call; tests 10.1 1-3 | U0 merged | new `src/shared/Ui/*`, `src/client/Ui/*`; edit `HudStyle`, `Brand`, all `screenGui(...)` callers (DisplayOrder only) | M |
| **U2** Icons | 64 SVGs, `build_icon_atlas.py`, contact sheet, `IconAtlas.luau`, `Icon.luau` with fallback, `upload_image.py`; contact sheet copied to the project files for the person | none (parallel with U1) | `assets/ui/**`, `tools/ui/**`, `src/shared/Ui/IconAtlas.luau`, `src/client/Ui/Icon.luau` | M |
| **U3** Bottom left + centre | Vitals, Portrait, Tactical, Ultimate (Path2D ring + fallback), SquadCards restyle, CommsFeed placement, toasts wired | U1 (U2 optional: icons fall back) | `Hud/Vitals`, `Abilities/AbilityHud`, `Hud/SquadCards`, `Ping/PingFeed` | M |
| **U4** Bottom right + crosshair | WeaponCard, WeaponTabs, Ordnance, Consumables (moved from InventoryHud), PickupFeed, crosshair outline, hitmarker/damage-number styling, `DL_DamageNumbers` | U1 | `Hud/WeaponPanel`, `Loot/InventoryHud`, `Gunplay/GunplayHud` | M |
| **U5** Top | Minimap frame + RingPanel + AreaLine + LobbyStatus, Compass restyle + ring marker, Counters, KillFeed (`addKill`), Banner queue, SkydiveReadout | U1 | `Match/MatchHud`, `Hud/Compass`, `Hud/Minimap` (frame/markers only, not the renderer), `Match/RingClient` (if ring damage/outside distance needed) | M |
| **U6** Prompts + world markers | Prompt component (ProximityPrompt + loot), UseBar, nameplates/ping/downed marker restyle | U1 | `Hud/Prompts`, `Loot/LootScanner`, `Loot/InventoryHud` (use bar only), `Downed/DownedHud`, `Hud/Nameplates`, `Ping/PingMarkers` (style only) | M |
| **U7** Settings + accessibility | Sec. 9 attributes + menu rows; colour-blind tables; PreferredTextSize caps; HudOpacity | U3-U6 | `Menu/Settings`, `UiTheme` (Colorblind), `Hud/HudConfig` | S |
| **U8** Screenshot QA | Sec. 10.2 shot list via Studio MCP (Remote Control on the person's PC) or the person; fix list as small PRs | U3-U7 | `docs/qa/hud-screenshots.md` + fixes | S |
| U9 (optional) | Token pass on Inventory screen, Menu, LegendSelect, DownedHud full-screen parts, Spectate, MatchEnd | U1 | those files | M |

**Parallelism:** U0 alone first (it touches shared files). Then U1 ‖ U2. Then two of U3/U4/U5/U6 at
a time (they touch different files; `HudLayout` entries are all defined in U1, so a builder only
changes its own entries and reports if another's must move). U7 after them, U8 last.

---

## 13. Build prompts (paste one per builder thread, Sonnet)

Common preamble for every prompt (include it):

> You are a builder for Driftline (repo gamebrentnl-sys/Driftline, Roblox, Rojo, Luau). Read
> `docs/specs/README.md` (shared rules) and `docs/specs/hud-interface.md` in full before coding;
> it is the source of truth. Follow it exactly; where it is wrong or impossible, do the closest
> thing and list the deviation in the PR. Original content only. Keep every existing public
> function name working. CI must be green (stylua twice on new files, selene with
> `UDim2.fromOffset/fromScale`, rojo build, `lune run tests/run`, luau-lsp). Merge into `main`
> once CI is green. Update `docs/HUD.md`, `CHANGELOG.md` and `docs/tracking/MASTER_BACKLOG.md`.
> Report to the person in Dutch with a short Studio test list.

**U0 · HUD quick wins**
> Do task U0 of `docs/specs/hud-interface.md` (sections 5.1 formula only, 5.3 rule for the
> top-left column only, 5.5, 7.2 `LobbyStatus` placement, 7.4 counters visibility, 7.6 hint line
> removal, 8). Add `src/client/Ui/CoreUi.luau` (retrying `SetCoreGuiEnabled`) and
> `src/client/Ui/WorldText.luau` (world signs + F4 developer debug labels, same gate as F3's
> `DebugHud`). Change `HudStyle.scaleFor` to `clamp(min(x/1920, y/1080), 0.80, 2.0)` and
> `HudConfig.MinScale` to 0.80, `MaxScale` to 2.0. In MatchHud, place the status panel at
> `max(Margin, GuiService.TopbarInset.Max.Y + 12)` and re-place it on the inset's change signal;
> counters only in a match; find out why the screenshot shows "SQUADS LEFT"/"ALIVE" without
> numbers and fix it. Convert `server/Lookdev.luau` labels to `DriftlineDebugLabel` anchors and
> `InteriorPoi` / `MapSlice/Pois` labels to `DriftlineWorldSign` anchors (no server
> BillboardGuis). Do **not** touch FiringRange, TestRange or Greybox (spec 08 owns them). Add
> the static test from 10.1 item 5 with those files allow-listed.

**U1 · UI foundation**
> Do task U1 (sections 4, 5, 7.1, 7.11, Toast and ProgressBar components from 7.6/7.9). Create
> `src/shared/Ui/UiTheme.luau` and `HudLayout.luau` as pure modules, `src/client/Ui/UiScale.luau`,
> `SafeArea.luau`, `Plate.luau`, `HudVisibility.luau`, `Toast.luau`, `ProgressBar.luau`. Make
> `HudStyle` and `Shared/Brand/Brand` read their colours and fonts from UiTheme without
> renaming any exported field. Fonts: Teko/Rajdhani/Barlow via `Font.new("rbxassetid://<id>",
> weight)`, `UiTheme.FallbackFonts` flag; verify weights in a Studio note or say you could not.
> Replace DisplayOrder literals with `UiTheme.Layer`. Do not restyle elements yet (U3-U6 do);
> the only visible changes are fonts, scale and plate opacity. Write the Lune tests in 10.1
> items 1-3 and the scale cases in section 11.

**U2 · Icon atlas**
> Do task U2 (section 6). Author the 64 icons in 6.3 as original SVGs under `assets/ui/icons/`
> following 6.2 (trace weapon silhouettes from our own Blender weapon renders in
> `docs/renders` or the weapon build scripts; never from another game). Write
> `tools/ui/build_icon_atlas.py` (cairosvg, fallback rsvg-convert/ImageMagick), generate
> `assets/ui/build/hud_icons.png`, the contact sheet, and `src/shared/Ui/IconAtlas.luau`
> (`AtlasId = ""`). Write `src/client/Ui/Icon.luau` with the Frame fallback through
> `Hud/Icons.luau`, and `tools/ui/upload_image.py` (Open Cloud Assets API, key from env). Copy
> the contact sheet to `/mnt/project-files/hud/icons_contact_sheet.png` and attach it in your
> report, with the two-minute upload steps in Dutch. Add the IconAtlas Lune test.

**U3 · Bottom left and bottom centre**
> Do task U3 (sections 7.5 and 7.6) on top of U1 (and U2 icons if merged; otherwise use
> `Icon.new`, which falls back). Restyle `Hud/Vitals` (shield cells with capacity outline, top
> highlight, break and regen animations, heal preview, optional numbers), add the Portrait and
> NameRow, restyle Tactical and Ultimate in `Abilities/AbilityHud` (Path2D charge ring with the
> 40-segment Frame fallback, READY pulse respecting reduced motion/flashes), restyle
> `Hud/SquadCards` (states, ult-ready diamond), move `Ping/PingFeed` to the CommsFeed rect, wire
> AbilityHud refusals to `Ui/Toast`. All positions from `HudLayout`.

**U4 · Bottom right and crosshair**
> Do task U4 (sections 7.7 and 7.8). Rebuild `Hud/WeaponPanel` as WeaponCard + WeaponTabs with
> ammo-type colour edge and states (low, empty/RELOAD, reloading, no reserve, infinite), add
> Ordnance and move the consumable bar from `Loot/InventoryHud` into the Consumables rect (keys
> 4-7 unchanged), restyle the pickup feed, and in `Gunplay/GunplayHud` add the crosshair
> outline, hitmarker colours, `shield_break` icon and `DL_DamageNumbers` (reuse if spec 08 added
> it). Keep GunplayHud's public functions and the reload/spread behaviour unchanged.

**U5 · Top of the screen**
> Do task U5 (sections 7.2, 7.3, 7.4). In `Match/MatchHud`: RingPanel (ring number, state,
> timer, progress, damage, outside-ring distance), AreaLine, LobbyStatus, Counters (squads,
> kills, optional alive, number punch), KillFeed with `addKill({killer, victim, weaponId, kind})`
> while keeping `addFeed(text)`, Banner queue in one CanvasGroup, SkydiveReadout chips. Restyle
> `Hud/Compass` (gradient tape, ticks, cardinals, heading chip, ping icons with distance,
> ring-direction marker). Minimap: only the frame, markers and ring styling; do not change the
> P0-D renderer. Find where eliminations are announced today and feed `addKill` from there; if a
> weapon id is not available, use `weapon_unknown` and report.

**U6 · Prompts, progress, world markers**
> Do task U6 (section 7.9). One Prompt component used by `Hud/Prompts` (all ProximityPrompts)
> and `Loot/LootScanner` (rarity edge, item icon, hold bar, Compact style); one UseBar via
> `Ui/ProgressBar` used by `Loot/InventoryHud` (heals) and `Downed/DownedHud` (revive, being
> revived); restyle `Hud/Nameplates`, `Ping/PingMarkers` and DownedHud world markers to tokens
> and atlas icons. Behaviour, keys and server calls stay the same.

**U7 · Settings and accessibility**
> Do task U7 (section 9). Add the attributes and rows in `Menu/Settings.luau` (follow the
> existing row style), the colour-blind tables in UiTheme, the numeral `UITextSizeConstraint`
> caps, `DL_HudOpacity`, and make every HUD module react live to its setting. Extend the
> UiTheme Lune test so every colour-blind table is complete.

**U8 · Screenshot QA**
> Do task U8 (section 10.2). Using the Studio MCP on the person's PC (ask the coordinator for a
> Remote Control session; Claude cannot play Studio from the cloud), capture the shot list at
> the listed resolutions, run `tools/art/screenshot_metrics.py --region=hud`, write
> `docs/qa/hud-screenshots.md` with pass/fail per criterion, attach the shots to the project
> files (not the repo), and fix small failures in follow-up PRs. Ask the person to confirm
> readability for shots 1 and 3.

---

## 14. Open questions and risks

| # | Item | Default if unanswered |
|---|---|---|
| Q1 | Upload the icon atlas (1 image of the monthly upload allowance)? | Yes; until then fallbacks render. Coordinator asks the person when U2 lands. |
| Q2 | Marketplace font weights: Rajdhani/Teko may ship without some weights on Roblox. | Use nearest weight, report; fallback flag exists. |
| Q3 | `Path2D` arc API details (control point tangents) must be verified in Studio. | Frame-segment fallback is part of U3 either way. |
| Q4 | Kill feed needs the killer's weapon id; Combat may not pass it today. | `weapon_unknown` icon; follow-up in gunplay. |
| R1 | Studio's own window chrome makes the viewport smaller than the screen; the 0.80 floor means the canvas can be 1600 × 900 there. | Layout is tested at 1600 × 900. |
| R2 | Many HUD ScreenGuis (≈ 20) across threads. | Layers + HudVisibility make them behave as one; merging them is not required. |

---

## Sources

[ea-able]: https://ea.com/able/resources/apex-legends/pc/features
[hx]: https://blog.hyperx.com/article/7152/how-to-read-damage-numbers-in-apex-legends
[gp]: https://www.gamepressure.com/apex-legends/interface/z0bdee
[ea-hudsize]: https://forums.ea.com/discussions/apex-legends-feedback-en/re-reduce-hud-size/8528972
[ea-ring]: https://forums.ea.com/discussions/apex-legends-feedback-en/better-kill-leader-and-ring-closing-ui-animations/8713920
[wiki-gear]: https://apexlegends.wiki.gg/wiki/Gear
[wiki-evo]: https://apexlegends.wiki.gg/wiki/Evo_Shield
[xag101]: https://devdocs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-101-text-display.md
[rbx-a11y]: https://create.roblox.com/docs/production/publishing/accessibility
[rbx-textscale]: https://devforum.roblox.com/t/preferred-text-scaling-needs-to-be-reverted-abrupt-release-with-no-concerns-addressed-are-disruptive/3911199
[rbx-gs]: https://create.roblox.com/docs/reference/engine/classes/GuiService
[rbx-inset0]: https://devforum.roblox.com/t/guiservicegetguiinset-returns-0-0-0-0-for-the-first-frame-of-the-game-with-new-topbar-ui/2973508
[rbx-insets]: https://create.roblox.com/docs/reference/engine/enums/ScreenInsets
[rbx-core]: https://create.roblox.com/docs/reference/engine/enums/CoreGuiType
[rbx-fontenum]: https://create.roblox.com/docs/reference/engine/enums/Font
[rbx-fonts]: https://devforum.roblox.com/t/fonts-in-creator-marketplace-81-new-fonts/2164977
[rbx-ttf]: https://devforum.roblox.com/t/can-we-upload-custom-fonts/3634261
[rbx-stroke]: https://create.roblox.com/docs/reference/engine/classes/UIStroke
[rbx-path2d]: https://devforum.roblox.com/t/path2d-full-release/3027288
[rbx-canvas]: https://devforum.roblox.com/t/having-several-canvasgroup-objects-active-at-once-breaks-rendering-with-no-real-defined-limit/3930525
[rbx-ei]: https://create.roblox.com/docs/reference/engine/classes/EditableImage
[rbx-oc]: https://create.roblox.com/docs/cloud/guides/usage-assets
