# Ping system

Built from `docs/specs/ping-system.md`. One button tells your squad everything. The server validates
each ping and sends it **only to your squad**. Original icons, lines and sounds; the mechanic is the
one EA put into its royalty-free Accessibility Patent Pledge.

## Controls (player)

| Input | Tap | Double-tap | Hold |
|---|---|---|---|
| Mouse | Middle button | Middle button twice | Hold, move the mouse, release on a sector |
| Keyboard | `G` | `G` twice | Hold `G` |
| Gamepad | RB (ignored while LB is held: LB+RB is the ultimate) | RB twice | Hold RB, right stick selects |
| Touch | PING button above jump | tap twice | press and drag |

- **Tap** pings what you look at: ground = "heading here", enemy = red diamond, loot/box/door = the item with its name.
- **Double-tap** makes it an enemy ping (the first marker turns red).
- **Hold** opens the wheel (8 sectors on the ground, 4 while skydiving, 4 while downed). Releasing in the middle cancels.
- Ping a squadmate's marker to answer it ("on my way" / "dibs" / "seen"); ping your own marker to remove it.
- Settings (Settings > Communication): marker size, voice lines, text feed, light beam. Hide one squadmate's pings by
  setting the player attribute `DL_PingMuted_<userId>` = true (the squad panel UI for it comes with the squads spec).

## Where things are

| Layer | Files |
|---|---|
| Shared pure logic (Lune tested) | `src/shared/Ping/`: `PingConfig` (all numbers), `PingKinds`, `PingMath`, `PingGesture`, `PingSlots`, `PingLines` |
| Server | `src/server/Ping/`: `PingService` (state, remotes, expiry), `PingValidation` (pure checks), `PingTestObjects` (Studio only); entry `PingMain.server.luau` |
| Client | `src/client/Ping/`: `PingClient` (prediction + API), `PingInput`, `PingTarget`, `PingWheel`, `PingMarkers`, `PingFeed`, `PingVoice`, `PingColors`; entry `PingMain.client.luau` |
| Hooks into other files | `Hud/Icons` (Ping* icons), `Hud/Minimap` (`pings` in `Data`), `Hud/Compass` (`setMarkers`), `Match/MatchHud`, `Menu/Settings`, `Security/SelfTest`, `SecurityProbe` |

## Server rules

Remotes `ReplicatedStorage.DriftlinePing.PingRequest` (client to server) and `PingEvent` (server to client), both reliable.

- `PingRequest` payloads: `Place { kind, pos, target?, wheel, clientId }`, `Reply { id }`, `Cancel { id }` (`id < 0` = my prediction with `clientId = -id`).
- Checked: payload shape, kind exists and is allowed for the player's state (downed / skydiving / ground), finite position, distance
  from the server's head position (2000 studs + 60 slack, 3500 skydiving), target carries tag `DriftlinePingable`, its `PingKind`
  matches the kind and it lies within 12 studs of `pos`, living or downed player, squad (or Studio solo), match not ending.
- Label, item id, rarity and category come **from the target instance**, never from the client.
- Rate limit 2.5/s, burst 6 for `Place`; 5/s, burst 10 for replies and cancels. Spam damping marks bursts as `quiet`.
- Enemy pings are static positions (no live tracker). Only squad members receive `PingEvent`; a solo Studio ping goes to the pinger only.
- Pings expire (sweep every 0.25 s), vanish when the target is destroyed or gets `PingHidden = true`, and clear on match reset or when the
  player leaves or changes squad.
- Server API: `PingService.placeSystemPing(squadId, kind, pos, opts)`, `removePing(id, reason)`, `pingsForSquad(squadId)`.

## Contract for pingable objects

Tag `DriftlinePingable` plus attributes `PingKind` (`Item`, `DeathBox`, `Door`, `Bin`, `Banner`, `Beacon`), `PingLabel`, optional
`PingItemId`, `PingRarity`, `PingCategory` (when missing the category is derived from `Shared.Loot.ItemCatalog`), `PingHidden`.
Loot (`LootRegistry`), banners and beacons already follow it.

## Studio test mode

Set the Workspace boolean attribute `DriftlinePingTest = true` to spawn a row of tagged test objects (four item rarities, death box,
door, bin) at about (-22, 0, 118), next to the greybox spawn. Pings work solo in Studio because `MatchConfig.isDebug()` allows
squadless pings. Live servers never allow squadless pings and ignore the test objects. Checklist: `docs/qa/STUDIO_TEST_CHECKLIST.md`, section "Ping".

## Deviations from the spec

See the PR description. Short list: `PingGesture.release` returns `"DoubleTap"` instead of a separate `isSecondTap` dance; test objects are spawned
by `PingTestObjects` instead of tagging Coil Station doors; extra kinds `Bin`, `Banner`, `Beacon` (loot/downed already tag objects with
these); loot rarity is 1-4 (white, blue, purple, gold) so colours come from `ItemCatalog.rarityColor`; dedicated ping sounds do not exist
yet, `PingConfig.Sounds` maps them to existing UI sounds; the mute-a-squadmate toggle has no UI yet.
