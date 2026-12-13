# Frontend and presentation

Everything a player sees before and between matches: the loading screen, the main
menu in the operations hangar, legend and weapon staging, the match intro and the
end-of-match screen, plus the Driftline brand system they share.

## Flow

> The main menu's PLAY page is now the **main lobby** (squad lineup, queue, squad panel, chat): see
> docs/LOBBY.md. LEGENDS and ARSENAL are tabs of its tab bar; the end screen offers QUEUE AGAIN / LOBBY.

1. **Loading screen** (`src/first/Loading.client.luau`, ReplicatedFirst). Real steps only:
   connection, game data, match server, hangar, your character, asset queue (shows the
   real queued count, no percentage). After 25 s it offers *Continue anyway* and *Rejoin*
   (Rejoin only works in a live server, not in Studio; it says so). After 60 s it continues
   by itself. It sets `DL_LoadingDone`, then fades when the menu sets `DL_FrontendReady`.
2. **Main menu** (`src/client/Frontend/MainMenu.luau`). Short flythrough into the hangar
   (skipped with reduced cinematics / reduced motion). Buttons:
   - **Play**: back to the lobby. The match loop pulls everyone in, menu or not.
   - **Legends**: each legend on the platform with intro move, pose, lighting, biography,
     kit (real numbers from `Legends`) and class perks (marked when not in the game yet).
     *Select legend* sends the same server request as the old debug menu.
   - **Arsenal**: each weapon on the plinth. Drag to turn, wheel/pinch/triggers to zoom,
     close-ups (Overview, Muzzle, Magazine, Sights). Real numbers from `GunplayConfig`.
   - Back: Backspace or gamepad B. **M** in the lobby reopens the menu.
3. **Match intro** (`MatchIntro.luau`): when the match starts and you're in it, a lower
   band shows the location, the objective and your squad (legend, class, player). It
   plays over the ship while the doors are closed, input keeps working, any key dismisses
   it, and it removes itself after 5.5 s (2.2 s compact with reduced cinematics).
4. **End of match** (`MatchEnd.luau`): your squad lines up on the hangar platform
   (Victory pose for champions, Defeat otherwise), with the result (CHAMPIONS or #n of N),
   your stats and squad totals from the server, the real countdown and *Continue*. The
   HUD's own end screen hides while this shows (`DL_FrontendEndScreen`). Back in the
   lobby, the main menu opens again.

## Statistics (server)

`src/server/Match/MatchStats.luau` keeps `StatKills`, `StatDamage` and `StatSurvived`
(seconds) as Player attributes, reset when squads are formed. Kills come from
`Combat.Died`, damage from the new `Combat.Damaged` signal (fired for every hit that
dealt damage). Knockdowns, revives, assists and rewards don't exist yet, so they are
never shown.

## Stage (camera and 3D scene)

`src/client/Frontend/Stage.luau` is the only thing that moves the camera for menus.
API: `Stage.show("Hangar" | "Legend" {legendId} | "Weapon" {weaponId} | "Lineup" {players, pose})`,
`Stage.hide()`, `Stage.release()`, `Stage.isActive()`, `Stage.Changed`. The HUD menu
(L / P) calls `show`/`hide` too.

Safety rules it follows:
- Saves CameraType, CameraSubject, FOV and the mouse icon; restores them (Custom camera on
  the current character) on hide, unless the drop ship camera has the camera.
- Refuses to show while you're alive in a live match or the drop camera is active.
- Writes the camera last each frame, so head bob and recoil never leak into menu shots.
- Sets `Shared.Frontend.PresentationGate.active`: gunplay hides the viewmodel and won't
  fire; the character is anchored locally and gameplay keys are sunk while a menu is up.
- Removes every preview model, effect, light change, DOF effect, binding and connection
  on hide. The hangar's machinery only moves while the menu is open.
- Framing is solved from the screen's aspect ratio each frame (16:9, 21:9, 4:3, phones).
- Depth of field (camera-parented, menus only) is off on the Low preset and with reduced
  cinematics. It never exists during gameplay.

## The hangar

The whole hangar is one `Model` with `ModelStreamingMode = Persistent`. The map turns StreamingEnabled on, and the hangar is 6000+ studs from the character, so as a normal folder it was streamed out after about a second (the menu then stood in open sky). Persistent means it is sent on join and never removed. If you add parts to the hangar, put them inside it; anything outside it can stream out.

Built by the server (`src/server/Frontend/Hangar.luau`) from the sci-fi interior kit at
(-6000, 400, -6000), far from everything else: hall with ribbed walls and columns, window
wall over a coastal research/defence facility (blocks with lit windows, defence towers with
beacons, a turning radar, a launch gantry, harbour cranes, a storm front on the horizon),
hero platform with key/fill/two rim lights and visible light stands, a weapon plinth with
its own lights and an inspection arm, three wall screens (live server status, roster,
brand banner), a catwalk, an operators' mezzanine with consoles, a gantry crane, ceiling
fans, coils, crates, pipes and ducts. A lighting zone with the new `Presentation` profile
(`LightingZones`) gives it its own exposure, contrast and bloom.

## Legend presentation

`src/shared/Frontend/LegendPresentation.luau`: biography, pose, intro, effect, light colors
and camera framing per legend. Poses and intros are procedural (`HeroPoses.luau`), on
standard R15 joints, so they need no uploaded animations:
- Kestrel: *Poised* pose, *Dash* intro (crouch, spring, lean), thin wind ribbons.
- Lumen: *Listening* pose (wrist display), *Pulse* intro with a sonar ring on the floor.
- Halden: *Braced* pose, *Stomp* intro with a dust puff.

The preview is a copy of the player's avatar, dressed in the hero's imported armour via
`Shared.Characters.HeroArmor` when that hero is imported. Until then the menu labels it as
a stand-in.

## Brand

`src/shared/Brand/Brand.luau`: name, tagline, palette (matches the HUD), fonts (Titillium
Web for text, Michroma for the wordmark), the Driftline mark (three slanted drift lines,
the last one amber), role marks per class, manufacturer marks (Halvard Kinetics, Corvane
Arms, Brackwater Foundry), factions, tips, and UI helpers. All original; built from frames,
so no image uploads are needed.

## Accessibility

Read from LocalPlayer attributes written by the settings menu (P): `DL_ReducedMotion` (also
Roblox's own Reduced Motion setting), `DL_ReducedFlashes`, `DL_ReducedCinematics`,
`DL_UiScale`. Music and effects volume belong to the audio system. Nothing in navigation
needs an animation to finish.

## Testing in Studio

1. Play (F5). The loading screen ticks its steps, then the camera flies into the hangar.
2. Legends: hover/arrow through the three legends (intro plays once per legend), press
   Select legend, check the nameplate on the home page updates.
3. Arsenal: drag to turn, scroll to zoom, try the four close-ups, switch weapons.
4. Play: the camera returns to first person, the gun is back, you can move and shoot.
   Press M to return to the menu, then Play again (repeat a few times).
5. Wait for the debug match to start: the menu closes on its own if open, the intro band
   plays over the ship, the ship camera works.
6. Die or win: the lineup and stats show, Continue works, and after the countdown you're
   back in the lobby with the menu open.
7. Settings (P): turn on Reduced motion / flashes / cinematics, reopen the menu (M) and
   check the flythrough, turntable and depth of field are gone.
8. Change window size / use Studio's device emulator: the hero stays framed.

## Restoring the previous version

All of this arrived in one PR. Revert its merge commit on main (GitHub: open the PR, click
*Revert*), or in a terminal: `git revert -m 1 <merge commit>`. Nothing is stored between
sessions, so no data needs cleaning up.
