# Architecture

How Driftline's code is put together, read from the actual source on `main` (commit `6835e30`,
2026-12-13). About 42,700 lines of Luau in 184 files, plus headless tests in `tests/`. Newer
subsystem docs: [AUDIO.md](../AUDIO.md), [WORLD.md](../WORLD.md), [NETWORK_SECURITY.md](../NETWORK_SECURITY.md),
`docs/FRONTEND.md`, `docs/characters/`, `docs/weapons/`. Subsystem details live in the docs next to
this folder: [GRAPHICS.md](../GRAPHICS.md), [MAP.md](../MAP.md),
[legends-and-abilities.md](../legends-and-abilities.md), [match-loop.md](../match-loop.md),
[ASSET_IMPORT.md](../ASSET_IMPORT.md), [HUD.md](../HUD.md), and the README (movement and gunplay).

## Workflow

- **Rojo 7.7** maps `src/` into the place (`default.project.json`):
  `src/shared` → `ReplicatedStorage.Shared`, `src/server` → `ServerScriptService.Server`,
  `src/client` → `StarterPlayer.StarterPlayerScripts.Client`, `Packages` → `ReplicatedStorage.Packages`
  (Wally, currently empty).
- **Everything in the world is built by code on Play.** Nothing in `Workspace` is saved in the
  place file, so the repo is the source of truth. Exception: imported meshes, which live in the
  place under `ReplicatedStorage.DriftlineAssets` (see ASSET_IMPORT.md).
- **CI** (`.github/workflows/ci.yml`): job 1 `stylua --check src tests`, `selene src` (warnings fail
  too), `rojo build`; job 2 builds the place and runs `lune run tests/run` (unit specs in
  `tests/specs/`), `tests/run_security_tests.luau` and `tests/static/analyze.sh`.
- **Headless smoke test**: `tools/luau-smoke/` builds the Coil Station with a Roblox mock and dumps
  it, so world code can be checked without Studio.
- **Blender**: `tools/blender/` scripts build meshes headlessly; FBX goes to `assets/models/`.

## Entry points (scripts that run on their own)

| Script | Side | Starts |
|---|---|---|
| `Main.server` | server | Gravity from MovementConfig, greybox movement course (the lobby/spawn), `GunplayServer`, firing range |
| `MapSliceMain.server` | server | Map slice (terrain + 3 POIs) at (2600, 0, 300) and the TO MAP SLICE pad |
| `MatchMain.server` | server | Greybox arena at (0, 0, 9000) and the battle royale loop (`MatchService`) |
| `AbilitiesMain.server` | server | `AbilityService` and the ability test range |
| `Graphics.server` | server | Applies the default lighting preset; builds the lookdev area |
| `InteriorPoi.server` | server | Coil Station interior at (-1500, 40, 200) and its pad |
| `Main.client` | client | `MovementController`, then `GunplayController` (gets the movement controller) |
| `MatchMain.client` | client | Drop ship view, skydive, ring, match HUD |
| `AbilitiesMain.client` | client | `AbilityController` (input, prediction, HUD, legend select) |
| `Graphics.client` | client | Quality tier, preset re-apply, decor hiding, zone lighting, FPS watchdog, `[`/`]` test keys |
| `MenuMain.client` | client | In-game menu (P / Select): Legends, Arsenal, Settings; styled interaction prompts |
| `AudioMain.client` / `Audio.server` | both | Audio engine, buses, footsteps, weapon/combat/ability/UI sounds, ambience zones, music |
| `Lobby/*` (shared `LobbyQueue`, `LobbyLayout`, `LobbyView`; server `LobbyService`; client `Lobby`, `SquadPanel`, `ChatLine`) | all | Main lobby: queue and ready rules, squad lineup UI (docs/LOBBY.md) |
| `FrontendMain.client` / `Frontend.server` | both | Loading screen (ReplicatedFirst), hangar main menu, Stage camera director, match intro, end screen; server builds the hangar and match stats |
| `CharactersMain.server` + `Characters/CharacterPresentation` | both | Dresses players in hero armor when imported; procedural third-person poses (`PoseRelay`) |
| `World/WorldAnimation.client` | client | Cosmetic machinery animation in authored locations |
| `DownedMain.client` | client | Crawl lock + camera, downed HUD, spectator view (the server side starts inside `MatchService`) |
| `SecurityMain.server` | server | Movement monitor, per-player security state cleanup, security self-test (Studio + attribute only) |
| `SecurityProbe.client` | client | Sends bad requests to our own remotes; runs **only** in Studio with `Workspace.DriftlineSecurityTests = true` |

Scripts start in no guaranteed order. Cross-system links therefore go through small shared
modules (below) or `WaitForChild`, never through globals.

## Subsystems

| Subsystem | Server | Client | Shared | Owner thread |
|---|---|---|---|---|
| Movement | (world gravity only) | `Movement/MovementController` (+ Input, Mantle, CameraEffects, DebugHud) | `MovementConfig`, `MovementMath` | movement (done) |
| Gunplay | `Gunplay/GunplayServer`, `Combat`, `Hitboxes`, `LagCompensation`, `FiringRange` | `Gunplay/GunplayController`, `Viewmodel`, `ImportedViewmodel`, `WeaponModels`, `Projectiles`, `WeaponEffects`, `GunplayHud` | `Gunplay/GunplayConfig`, `Ballistics`, `GunplayNet`, `Spring` | gun, weap, gfx (effects) |
| Abilities | `Abilities/AbilityService`, `Deployables`, `Reveal`, `TestRange`, `Kits/*` | `Abilities/AbilityController`, `AbilityInput`, `AbilityHud`, `AbilityEffects`, `LegendSelect`, `Kits/*` | `Abilities/Legends`, `Classes`, `AbilityConfig`, `AbilityState`, `Ballistics`, `Placement`, `Targets`, `KitModels`, `AbilityRemotes` | abilities (done) |
| Match loop | `Match/MatchService`, `Ring`, `DropShip`, `Roster`, `Arena`, `Dummies`, `DamageInterface` | `Match/DropClient`, `SkydiveClient`, `RingClient`, `OrbitCamera`, `MatchHud` | `Match/MatchConfig`, `MatchShared`, `RingMath`, `MovementHandoff` | match (done) |
| Downed / revive / respawn | `Downed/DownedService`, `Banners`, `Beacons`, `Pod`, `Holds`, `TestMode` | `Downed/DownedClient`, `DownedHud`, `Spectate` | `Downed/DownedConfig`, `DownedMath`, `DownedShared` | downed |
| Graphics | `Graphics.server`, `Lookdev` | `Graphics.client`, `Rendering/ZoneLighting` | `Graphics/LightingPresets`, `LightingApplier`, `LightingZones`, `GraphicsQuality` | gfx |
| World | `MapSlice/*`, `Interior/SciFiKit`, `Interior/CoilStation`, `Greybox` | — | — | world, gfx |
| HUD + menu | — | `Hud/HudStyle`, `Minimap`, `MapZones`, `Compass`, `Vitals`, `WeaponPanel`, `Icons`, `Locations`, `Prompts`; `Menu/Menu`, `MenuKit`, `Settings`; restyled `GunplayHud`, `AbilityHud`, `MatchHud`, `DebugHud` (F3) | `Hud/HudConfig` | hud |
| Loot + inventory | `Loot/Inventory`, `LootRegistry`, `LootSpawner`, `DeathBox`, `UseItems`, `LootService`, `TestRoom`, `LootMain.server` | (part D) | `Loot/ItemCatalog`, `LootConfig`, `InventoryMath`, `LootTables`, `LootNet`, `LedgerSync`, `LootBox` | loot |
| Ping | `Ping/PingService`, `PingValidation`, `PingTestObjects` | `Ping/PingClient`, `PingInput`, `PingTarget`, `PingWheel`, `PingMarkers`, `PingFeed`, `PingVoice`, `PingColors` | `Ping/PingConfig`, `PingKinds`, `PingMath`, `PingGesture`, `PingSlots`, `PingLines` | ping (docs/PING.md) |
| Security | `Security/RemoteGuard`, `SecurityConfig`, `MovementMonitor`, `MovementCheck`, `SelfTest`; `Gunplay/HitValidation` | `SecurityProbe` (Studio only) | — | net |
| Materials | — | — | `Graphics/MaterialLibrary` (uses MaterialVariants if imported, else built-in materials) | gfx |

## Cross-system interfaces (keep these stable)

| Interface | Writer → reader | What |
|---|---|---|
| `Shared.MovementModifiers` | gunplay → movement | `speedMultiplier` (ADS slow), `sprintBlocked` |
| `Shared.MovementLink` | abilities → movement | impulses (Tailwind dash, gate launch) and slows (Anchor Post) |
| `Shared.Match.MovementHandoff` | match → movement | pause/resume the controller during drop ship and skydive |
| `Shared.MovementModifiers.lock` | downed client → movement | `{ speedMultiplier, jumpBlocked, slideBlocked, crouchBlocked, sprintBlocked }` while downed/reviving |
| Character attribute `DriftlineDowned` (+ `DriftlineDownEndsAt`, `DriftlineReviveProgress`, `DriftlineReviving`, `DriftlineInvulnerable`) | DownedService → HUD, gunplay, abilities, ping | downed flag and timers |
| `Combat.setLethalInterceptor`, `Combat.Downed` | DownedService ↔ Combat | lethal damage downs instead of kills when a squadmate stands |
| `controller.state` / `.sprinting` / `.crouching` | movement → gunplay, abilities | public fields; names must not change |
| `Combat.applyDamage(character, amount, {attacker, bypassShield, source})` | ring, abilities → gunplay | the only place health and shields change |
| `Inventory.get(player)`, `Inventory.give`, `Inventory.takeAll`, player attributes `AmmoReserve<Type>` | loot → HUD, death box | inventory snapshot copy; give/take through `Inventory` only |
| `GunplayServer.getLedger(player)` | gunplay → loot | the AmmoLedger; rebuilt on every spawn, never cache it |
| Character attributes `Shield`, `MaxShield`, `ShieldTier` | Combat → HUDs | shield state; health is `Humanoid.Health` |
| Player attributes `SquadId`, `PartyId` | match → abilities (`Targets`) | who is an enemy |
| `ReplicatedStorage.DriftlineMatch` folder attributes | MatchService → match clients | `State`, `StateEndsAt`, ring phase (`RingPhase*`, `RingFrom*`, `RingTo*`), ship (`Ship*`), `PlayersLeft`, `SquadsLeft`, `Champion*`, `MapCenter` |
| `ReplicatedStorage.DriftlineAssets.Viewmodels.<WeaponId>` | person's Studio import → `ImportedViewmodel` | Blender viewmodels; falls back to block placeholders if missing |
| CollectionService tags | various | `DriftlineLoot` (floor items), `DriftlineLootSpot` (map-placed loot points), `DriftlinePingable`, `DriftlineDeployable` (bullets damage it), `DriftlineTarget` (abilities treat as enemy), `DriftlineDecor` (hidden on low presets), `DriftlineLightingZone` (interior lighting box) |

## Remotes (all `RemoteEvent`, created by the server)

| Folder | Client → server | Server → client |
|---|---|---|
| `ReplicatedStorage.GunplayRemotes` | `Equip`, `Reload`, `Fire`, `Hit` | `ShotFired`, `HitConfirmed`, `DamageTaken`, `AmmoCorrected` |
| ability remotes (`AbilityRemotes`) | `Request`, `Debug` (legend select + test cheats) | `Result`, `Reveal`, `Effect` |
| `ReplicatedStorage.DriftlineLoot` | `Pickup`, `Drop`, `Use`, `EquipSlot`, `BoxTake` | `InventorySnapshot`, `InventoryDiff`, `Feedback`, `LootNear` |
| `ReplicatedStorage.DriftlinePing` | `PingRequest` (`Place`, `Reply`, `Cancel`) | `PingEvent` (`Add`, `Update`, `Remove`, `Ack`), squad only |
| `ReplicatedStorage.DriftlineMatch.MatchRemote` | (see match-loop.md) | (see match-loop.md) |

No `RemoteFunction`s. Every client→server remote goes through `Security/RemoteGuard` (argument
types, ranges, rate limits); the full inventory is in [NETWORK_SECURITY.md](../NETWORK_SECURITY.md).

## Authority model

- **Movement**: client-owned. The client moves its own Humanoid; the server's `MovementMonitor`
  watches speeds with tolerances for slides and abilities and puts a player back to the last
  good position if they are impossible. `Workspace.AuthorityMode` must stay off until a Server Authority port (N-05).
- **Shooting**: client decides what it hit (so what you see is what you hit); the server checks
  ammo, fire rate, the bullet path, walls, and lag-compensated target position (≤ 0.45 s rewind)
  before `Combat.applyDamage`.
- **Abilities**: server validates charges, cooldowns and placement; client predicts the visuals;
  Tailwind's dash runs on the client because it owns its physics.
- **Match**: fully server-side; clients only read folder attributes.

## Shared-resource rules (to avoid systems fighting)

- **Lighting**: only `LightingApplier` writes Lighting properties. It deletes any Sky, Atmosphere
  or post effect under Lighting whose name doesn't start with `Driftline`. Other systems must name
  their effects `Driftline…` (e.g. `DriftlineRingTint`) or put per-player effects under the Camera.
- **Camera FOV**: `CameraEffects` (movement) and `GunplayController` (ADS) both write
  `Camera.FieldOfView`; ADS blends from the movement FOV. A new camera system (menus,
  cinematics) must restore `CameraType` and hand FOV back on exit.
- **ScreenGuis**: each system still makes its own (`GunplayHud`, `AbilityHud`, `MatchHud`, `DebugHud`,
  legend select, graphics toast), but they share one look through `client/Hud/HudStyle` and
  `shared/Hud/HudConfig` (PR 16). Player settings are `DL_*` attributes on the LocalPlayer.
- **Frontend Stage**: while a presentation owns the camera, `Shared.Frontend.PresentationGate.active`
  is true. Gunplay hides the viewmodel and won't fire, the HUD hides, and Stage sinks gameplay keys
  and anchors the character locally. Stage saves and restores the gameplay camera.
- **In-game menu**: frees the mouse with `Modal`. It sets `DL_MenuOpen` (and `DL_MenuClosedAt` on
  close) on the LocalPlayer; gameplay input handlers must ignore input while it is open
  (abilities, movement and gunplay all do).
  Keep `ResetOnSpawn = false`.
- **Minimap**: draws the footprint of every part under `Workspace.DriftlineArena`. Parts that
  shouldn't appear need `DriftlineMinimapIgnore = true` or the `DriftlineDecor` tag. Areas come
  from folders with `DriftlinePoi` / `DriftlinePoiPosition` attributes.
- **Collision groups**: `DriftlineCharacters`, `DriftlineHitboxes`, `DriftlineBullets`,
  `DriftlineWorldOnly`, `DriftlineEffects` (set up in `Hitboxes`). Decorative meshes should be
  `CanCollide=false, CanQuery=false` unless they are real cover.

## World layout (studs)

Everything is built in one place file, in separate areas so they never overlap:

| Area | Where | Size |
|---|---|---|
| Greybox movement course + spawn (lobby) | centred (0, 0, 150), spawn at origin facing +Z | 700 × 700 |
| Proving Yard (firing range) | behind the spawn: road (0, 0, -32..-200), armory shed z -200..-240, firing line z = -240, lanes to z -846, long field to -1160, backstop to -1200, x -170..170 (`Shared/Range/RangeLayout`). Pad "PROVING YARD" at (0, 0.2, -24); entry (0, 3, -206) | 340 wide, 1000 long |
| Lookdev area | around (190, 0, -110) (moved 2026-12-13, it used to sit inside the firing range) | ~110 × 60 |
| Ability test range | (-200, 0, -100) | 260 × 200 |
| Pads behind spawn | TO MAP SLICE (18, 0.2, -24), TO COIL STATION (-18, 0.2, -24) | — |
| Coil Station interior | (-1500, 40, 200) | — |
| Frontend hangar (main menu) | (-6000, 400, -6000) | ~1400 parts |
| Map slice (Saltworks, Hollow Rest, Relay Post) | centred (2600, 0, 300) | 1600 × 1600 |
| Match arena with authored Tidewall, Old Observatory, Glasshouse (World/) and greybox block areas for the rest | centred (0, 0, 9000) | ~4300 × 4300 |

**Decision (backlog W-14, 2026-12-13):** the real locations (Tidewall, Old Observatory, Glasshouse)
are built in the match arena at (0, 0, 9000), where matches are played and the minimap reads from.
The map slice at (2600, 0, 300) stays a test area.

## Adding a new system

1. Put tuning numbers in one `…Config` module under `src/shared`.
2. Start it from its own `*.server.luau` / `*.client.luau` entry script.
3. Talk to other systems only through the interfaces above, or add a new tiny shared module.
4. Build world content in its own area; add it to the layout table above.
5. Run `stylua src` (twice on new files) and `selene src` before pushing.
